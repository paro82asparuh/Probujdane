import Foundation
import AVFoundation
import MediaPlayer
import Combine
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Плейър за музиката: локални mp3 файлове от Application Support/Probujdane/{Pesni,Panevritmia}.
@MainActor
final class AudioPlayer: NSObject, ObservableObject {

    @Published private(set) var currentSong: Song?
    @Published private(set) var isPlaying = false
    @Published private(set) var currentTime: Double = 0
    @Published private(set) var duration: Double = 0
    @Published private(set) var queue: [Song] = []
    @Published private(set) var queueIndex: Int = 0
    /// Сваляне на липсващ mp3 преди пускане (песните в архива са само част).
    @Published private(set) var isLoading = false
    @Published private(set) var loadProgress: Double = 0
    @Published private(set) var loadError: String?

    private var player: AVAudioPlayer?
    private var timer: Timer?
    private var dataDirectory: URL
    private var downloader: FileDownloader?
    private var loadTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()
    private var wasPlayingBeforeInterruption = false

    init(dataDirectory: URL) {
        self.dataDirectory = dataDirectory
        super.init()
        configureSession()
        configureInterruptions()
        configureRemoteCommands()
    }

    // MARK: - Сесия

    private func configureSession() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        #endif
    }

    private func activateSession() {
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
    }

    // MARK: - Прекъсвания (обаждане, слушалки)

    private func configureInterruptions() {
        #if os(iOS)
        NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
            .sink { [weak self] note in
                Task { @MainActor in self?.handleInterruption(note) }
            }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)
            .sink { [weak self] note in
                Task { @MainActor in self?.handleRouteChange(note) }
            }
            .store(in: &cancellables)
        #endif
    }

    private func handleInterruption(_ note: Notification) {
        #if os(iOS)
        guard let info = note.userInfo,
              let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            wasPlayingBeforeInterruption = isPlaying
            if isPlaying {
                player?.pause()
                isPlaying = false
                updateNowPlaying()
            }
        case .ended:
            let optionsRaw = (info[AVAudioSessionInterruptionOptionKey] as? UInt) ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
            if options.contains(.shouldResume), wasPlayingBeforeInterruption {
                resume()
            }
            wasPlayingBeforeInterruption = false
        @unknown default:
            break
        }
        #endif
    }

    private func handleRouteChange(_ note: Notification) {
        #if os(iOS)
        guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        // Изключени слушалки — пауза (като системния плейър).
        if reason == .oldDeviceUnavailable, isPlaying {
            pause()
        }
        #endif
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let e = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in self?.seek(to: e.positionTime) }
            return .success
        }
    }

    // MARK: - Публични действия

    func fileURL(for song: Song) -> URL {
        dataDirectory
            .appendingPathComponent(song.folder, isDirectory: true)
            .appendingPathComponent(song.currentFileName)
    }

    /// Пуска една песен (не пипа опашката).
    func play(song: Song) {
        queue = [song]
        queueIndex = 0
        playCurrent()
    }

    /// Пуска опашка (плейлист) от дадена позиция.
    func play(queue: [Song], startAt index: Int) {
        guard !queue.isEmpty else { return }
        self.queue = queue
        queueIndex = max(0, min(index, queue.count - 1))
        playCurrent()
    }

    private func playCurrent() {
        cancelLoading()
        guard queue.indices.contains(queueIndex) else { return }
        let song = queue[queueIndex]
        let url = fileURL(for: song)
        if FileManager.default.fileExists(atPath: url.path) {
            startPlayback(url: url, song: song)
            return
        }
        // Липсващ файл — сваляме го от Dropbox линка (ако има такъв).
        if !song.currentLink.isEmpty, let link = URL(string: song.currentLink),
           !song.currentFileName.isEmpty {
            downloadThenPlay(song: song, link: link, destination: url)
        } else {
            skipMissing()
        }
    }

    /// Преминава към следващата песен, ако текущата няма файл и не може да се свали.
    private func skipMissing() {
        if queueIndex + 1 < queue.count {
            queueIndex += 1
            playCurrent()
        } else {
            currentSong = nil
            isPlaying = false
        }
    }

    private func cancelLoading() {
        loadTask?.cancel()
        loadTask = nil
        downloader?.cancel()
        downloader = nil
        isLoading = false
        loadProgress = 0
    }

    /// Сваля mp3 към папката на песента и после я пуска.
    private func downloadThenPlay(song: Song, link: URL, destination: URL) {
        cancelLoading()
        loadError = nil
        isLoading = true
        loadProgress = 0
        isPlaying = false
        currentSong = song
        duration = 0
        currentTime = 0
        stopTimer()
        updateNowPlaying()

        let dir = destination.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let dl = FileDownloader { [weak self] written, expected in
            Task { @MainActor in
                guard let self, self.isLoading else { return }
                self.loadProgress = expected > 0 ? min(max(Double(written) / Double(expected), 0), 1) : 0
            }
        }
        downloader = dl
        let songID = song.id
        loadTask = Task { @MainActor [weak self] in
            do {
                _ = try await dl.download(from: link, to: destination)
                guard let self else { return }
                self.downloader = nil
                self.isLoading = false
                self.loadProgress = 0
                guard self.queue.indices.contains(self.queueIndex),
                      self.queue[self.queueIndex].id == songID else { return }
                let current = self.queue[self.queueIndex]
                let url = self.fileURL(for: current)
                if FileManager.default.fileExists(atPath: url.path) {
                    self.startPlayback(url: url, song: current)
                } else {
                    self.skipMissing()
                }
            } catch {
                guard let self else { return }
                self.downloader = nil
                self.isLoading = false
                self.loadProgress = 0
                if Task.isCancelled || (error as? URLError)?.code == .cancelled { return }
                self.loadError = "Неуспешно сваляне: \(error.localizedDescription)"
                self.skipMissing()
            }
        }
    }

    private func startPlayback(url: URL, song: Song) {
        do {
            activateSession()
            let p = try AVAudioPlayer(contentsOf: url)
            p.delegate = self
            p.prepareToPlay()
            p.play()
            player = p
            currentSong = song
            isPlaying = true
            duration = p.duration
            currentTime = 0
            updateNowPlaying()
            startTimer()
        } catch {
            isPlaying = false
            loadError = "Не мога да пусна \(song.title): \(error.localizedDescription)"
        }
    }

    func pause() {
        player?.pause()
        isPlaying = false
        updateNowPlaying()
    }

    func resume() {
        guard let player else { return }
        activateSession()
        player.play()
        isPlaying = true
        updateNowPlaying()
    }

    func togglePlayPause() {
        guard player != nil else { return }
        if isPlaying { pause() } else { resume() }
    }

    func stop() {
        cancelLoading()
        player?.stop()
        player = nil
        isPlaying = false
        currentSong = nil
        loadError = nil
        stopTimer()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    func next() {
        guard !queue.isEmpty else { return }
        if queueIndex + 1 < queue.count {
            queueIndex += 1
        } else {
            queueIndex = 0 // повторение отначало
        }
        playCurrent()
    }

    func previous() {
        guard !queue.isEmpty else { return }
        if currentTime > 3 {
            seek(to: 0)
            return
        }
        if queueIndex > 0 { queueIndex -= 1 } else { queueIndex = queue.count - 1 }
        playCurrent()
    }

    func seek(to time: Double) {
        guard let player else { return }
        player.currentTime = max(0, min(time, player.duration))
        currentTime = player.currentTime
        updateNowPlaying()
    }

    /// Сменя режима (вокал/инструментал) на текущото място.
    func switchPlayType(_ type: PlayType) {
        guard var song = currentSong else { return }
        let position = currentTime
        let wasPlaying = isPlaying
        song.playType = type
        if queue.indices.contains(queueIndex) { queue[queueIndex] = song }
        let url = fileURL(for: song)
        if FileManager.default.fileExists(atPath: url.path) {
            guard let p = try? AVAudioPlayer(contentsOf: url) else { return }
            p.delegate = self
            p.prepareToPlay()
            p.currentTime = min(position, p.duration)
            player = p
            currentSong = song
            duration = p.duration
            if wasPlaying { p.play(); isPlaying = true } else { isPlaying = false }
            updateNowPlaying()
        } else if !song.currentLink.isEmpty, let link = URL(string: song.currentLink),
                  !song.currentFileName.isEmpty {
            // Другата версия още не е свалена — сваляме я и пускаме отначало.
            downloadThenPlay(song: song, link: link, destination: url)
        }
    }

    // MARK: - Таймер

    private func startTimer() {
        stopTimer()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let p = self.player else { return }
                self.currentTime = p.currentTime
                if self.duration == 0 { self.duration = p.duration }
            }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: - Now Playing

    private func updateNowPlaying() {
        guard let song = currentSong else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: "Пробуждане",
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0
        ]
        info[MPNowPlayingInfoPropertyPlaybackQueueIndex] = queueIndex
        info[MPNowPlayingInfoPropertyPlaybackQueueCount] = queue.count
        #if os(iOS)
        if let image = UIImage(named: "BeinsaDouno") {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        #else
        if let image = NSImage(named: "BeinsaDouno") {
            info[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        }
        #endif
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    static func timeString(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

extension AudioPlayer: @preconcurrency AVAudioPlayerDelegate {
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            if self.queueIndex + 1 < self.queue.count {
                self.queueIndex += 1
                self.playCurrent()
            } else {
                self.isPlaying = false
                self.currentTime = 0
                self.player?.currentTime = 0
                self.updateNowPlaying()
            }
        }
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor [weak self] in
            self?.isPlaying = false
        }
    }
}
