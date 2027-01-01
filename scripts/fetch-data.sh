#!/usr/bin/env bash
# Сваля големите архиви с данни (не са в git) от GitHub Releases.
# Списъкът с файлове, размери, sha256 и адреси е в data/manifest.json.
#
# Употреба:
#   scripts/fetch-data.sh                 сваля липсващите и ги слага на всички места
#   scripts/fetch-data.sh --force         сваля наново всичко
#   scripts/fetch-data.sh --to DIR        слага копия и в DIR (напр. dist папка)
#   scripts/fetch-data.sh besedi_sqlite.zip   само избрани файлове
#
# Изисква: curl, python3. Работи на macOS (bash 3.2) и Linux.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MANIFEST="$ROOT/data/manifest.json"
CACHE="$ROOT/.data-cache"

FORCE=0
TO=""
ONLY=""

usage() {
    sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'
}

while [ $# -gt 0 ]; do
    case "$1" in
        --force) FORCE=1 ;;
        --to)
            shift
            TO="${1:-}"
            if [ -z "$TO" ]; then echo "--to иска папка" >&2; exit 2; fi
            ;;
        -h|--help) usage; exit 0 ;;
        -*) echo "Непозната опция: $1" >&2; usage >&2; exit 2 ;;
        *) ONLY="$ONLY $1" ;;
    esac
    shift
done

for tool in curl python3; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "Липсва $tool — инсталирай го и опитай пак." >&2
        exit 1
    fi
done

if [ ! -f "$MANIFEST" ]; then
    echo "Няма $MANIFEST" >&2
    exit 1
fi

sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    else
        shasum -a 256 "$1" | awk '{print $1}'
    fi
}

wanted() {
    [ -z "$ONLY" ] && return 0
    for n in $ONLY; do
        [ "$n" = "$1" ] && return 0
    done
    return 1
}

mkdir -p "$CACHE"
LIST="$(mktemp)"
trap 'rm -f "$LIST"' EXIT

# Един ред на файл: име <TAB> размер <TAB> sha256 <TAB> url <TAB> папки (разделени със запетая)
python3 - "$MANIFEST" > "$LIST" <<'PY'
import json, sys
with open(sys.argv[1], encoding="utf-8") as fh:
    m = json.load(fh)
for f in m.get("files", []):
    print("\t".join([f["name"], str(f["size"]), f["sha256"], f["url"], ",".join(f.get("targets", []))]))
PY

while IFS="$(printf '\t')" read -r name size sha url targets; do
    [ -n "$name" ] || continue
    if ! wanted "$name"; then
        continue
    fi

    file="$CACHE/$name"
    need_download=0
    if [ "$FORCE" = "1" ] || [ ! -f "$file" ]; then
        need_download=1
    else
        have="$(sha256_of "$file")"
        if [ "$have" != "$sha" ]; then
            echo "! $name: различава се от manifest (очаквано ${sha}, налично ${have}) — свалям наново"
            need_download=1
        fi
    fi

    if [ "$need_download" = "1" ]; then
        echo "→ Свалям $name ($((size / 1024 / 1024)) MB) от GitHub Releases…"
        # -C - продължава прекъснато сваляне; .part се мести само след успех
        curl -sS -fL --retry 3 --retry-delay 3 -C - -o "$file.part" "$url"
        actual="$(sha256_of "$file.part")"
        if [ "$actual" != "$sha" ]; then
            rm -f "$file.part"
            echo "! $name: sha256 не съвпада (${actual}) — файлът е изтрит, опитай пак" >&2
            exit 1
        fi
        mv -f "$file.part" "$file"
        echo "✓ $name — свален и проверен"
    else
        echo "✓ $name — вече е налице (sha256 съвпада)"
    fi

    place() {
        dest_dir="$1"
        mkdir -p "$dest_dir"
        if [ "$(cd "$dest_dir" && pwd)" = "$CACHE" ]; then
            return 0
        fi
        # hardlink, ако е на същата файлова система; иначе копие
        rm -f "$dest_dir/$name"
        ln "$file" "$dest_dir/$name" 2>/dev/null || cp -f "$file" "$dest_dir/$name"
    }

    if [ -n "$TO" ]; then
        place "$TO"
        echo "  → $TO/$name"
    else
        IFS=',' read -r -a dirs <<< "$targets"
        for rel in "${dirs[@]}"; do
            place "$ROOT/$rel"
            echo "  → $rel/$name"
        done
    fi
done < "$LIST"

echo "Готово. Данните са на местата си."
