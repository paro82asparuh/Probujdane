package bg.uzunov.probujdane.ui.besedi

import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.paging.Pager
import androidx.paging.PagingConfig
import androidx.paging.PagingData
import androidx.paging.PagingSource
import androidx.paging.PagingState
import androidx.paging.cachedIn
import androidx.navigation.toRoute
import bg.uzunov.probujdane.data.BesediRepository
import bg.uzunov.probujdane.data.model.BesedaSummary
import bg.uzunov.probujdane.data.model.BesediType
import bg.uzunov.probujdane.ui.BesediListRoute
import dagger.hilt.android.lifecycle.HiltViewModel
import kotlinx.coroutines.flow.Flow
import javax.inject.Inject

@HiltViewModel
class BesediListViewModel @Inject constructor(
    savedStateHandle: SavedStateHandle,
    private val repository: BesediRepository,
) : ViewModel() {

    private val route = savedStateHandle.toRoute<BesediListRoute>()

    val type: BesediType = BesediType.of(route.type)

    val title: String = route.title.ifBlank { type.title }

    private val filtered: List<BesedaSummary>? =
        if (route.onlyIds.isEmpty()) null
        else runCatching { repository.listByIds(type, route.onlyIds) }.getOrDefault(emptyList())

    val total: Int = filtered?.size ?: runCatching { repository.count(type) }.getOrDefault(0)

    val items: Flow<PagingData<BesedaSummary>> =
        if (filtered != null) {
            Pager(
                config = PagingConfig(pageSize = 60, enablePlaceholders = false),
                pagingSourceFactory = { StaticBesediPagingSource(filtered) },
            ).flow.cachedIn(viewModelScope)
        } else {
            Pager(
                config = PagingConfig(pageSize = 60, initialLoadSize = 120, enablePlaceholders = false),
                pagingSourceFactory = { BesediPagingSource(repository, type) },
            ).flow.cachedIn(viewModelScope)
        }
}

class BesediPagingSource(
    private val repository: BesediRepository,
    private val type: BesediType,
) : PagingSource<Int, BesedaSummary>() {

    override suspend fun load(params: LoadParams<Int>): LoadResult<Int, BesedaSummary> {
        val offset = params.key ?: 0
        return try {
            val data = repository.list(type, params.loadSize, offset)
            LoadResult.Page(
                data = data,
                prevKey = if (offset == 0) null else (offset - params.loadSize).coerceAtLeast(0),
                nextKey = if (data.isEmpty()) null else offset + data.size,
            )
        } catch (e: Throwable) {
            LoadResult.Error(e)
        }
    }

    override fun getRefreshKey(state: PagingState<Int, BesedaSummary>): Int? = null
}

class StaticBesediPagingSource(private val list: List<BesedaSummary>) : PagingSource<Int, BesedaSummary>() {
    override suspend fun load(params: LoadParams<Int>): LoadResult<Int, BesedaSummary> {
        val offset = params.key ?: 0
        val data = list.drop(offset).take(params.loadSize)
        return LoadResult.Page(
            data = data,
            prevKey = if (offset == 0) null else (offset - params.loadSize).coerceAtLeast(0),
            nextKey = if (offset + data.size >= list.size) null else offset + data.size,
        )
    }

    override fun getRefreshKey(state: PagingState<Int, BesedaSummary>): Int? = null
}
