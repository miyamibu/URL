package jp.mimac.urlsaver

import androidx.lifecycle.SavedStateHandle
import jp.mimac.urlsaver.data.MainListRepository
import jp.mimac.urlsaver.data.EntryCardDisplayModeStore
import jp.mimac.urlsaver.data.LocalTagEntryRef
import jp.mimac.urlsaver.data.UrlEntryEntity
import jp.mimac.urlsaver.domain.ContentContext
import jp.mimac.urlsaver.domain.EntryCardDisplayMode
import jp.mimac.urlsaver.domain.MetadataState
import jp.mimac.urlsaver.domain.RecordState
import jp.mimac.urlsaver.domain.SaveResult
import jp.mimac.urlsaver.domain.ServiceType
import jp.mimac.urlsaver.domain.ShareSaveResult
import jp.mimac.urlsaver.domain.TagWithCount
import jp.mimac.urlsaver.ui.filterEntriesBySearch
import jp.mimac.urlsaver.ui.filterHomeEntriesByTag
import jp.mimac.urlsaver.ui.ListFilterLoadState
import jp.mimac.urlsaver.ui.MainListViewModel
import jp.mimac.urlsaver.ui.ManualInputUiState
import jp.mimac.urlsaver.ui.restoreManualInputUiState
import jp.mimac.urlsaver.ui.SEARCH_DEBOUNCE_MILLIS
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.async
import kotlinx.coroutines.launch
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test

class MainListViewModelTest {

    @get:Rule
    val mainDispatcherRule = MainDispatcherRule()

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun homeGrid_preferencesSurviveLayoutChangesWithoutMutatingListImagesSortOrEntries() = runTest {
        val repository = FakeRepository()
        val snapshot = listOf(entry(id = 1, serviceType = ServiceType.WEB, collectionId = 1))
        repository.activeEntries.value = snapshot
        val store = FakeDisplayModeStore()
        store.setDisplayMode(EntryCardDisplayMode.COMPACT)
        val viewModel = MainListViewModel(repository, store)
        advanceUntilIdle()
        viewModel.setListSortKey(jp.mimac.urlsaver.domain.EntryListSortKey.TITLE)
        viewModel.toggleListSortDirection()
        advanceUntilIdle()
        val sortBefore = viewModel.listSortOrder.value
        viewModel.toggleHomeLayout()
        advanceUntilIdle()
        assertEquals(jp.mimac.urlsaver.domain.HomeEntryLayout.THUMBNAILS, viewModel.homeDisplayPreferences.value.layout)
        assertTrue(viewModel.homeDisplayPreferences.value.gridShowsInfo)
        assertEquals(EntryCardDisplayMode.COMPACT, viewModel.entryCardDisplayMode.value)
        viewModel.toggleHomeGridInfo()
        advanceUntilIdle()
        assertEquals(false, viewModel.homeDisplayPreferences.value.gridShowsInfo)
        viewModel.toggleHomeLayout()
        advanceUntilIdle()
        viewModel.toggleHomeLayout()
        advanceUntilIdle()
        val recreated = MainListViewModel(repository, store)
        advanceUntilIdle()
        assertEquals(viewModel.homeDisplayPreferences.value, recreated.homeDisplayPreferences.value)
        assertEquals(false, recreated.homeDisplayPreferences.value.gridShowsInfo)
        assertEquals(EntryCardDisplayMode.COMPACT, recreated.entryCardDisplayMode.value)
        assertEquals(sortBefore, recreated.listSortOrder.value)
        assertEquals(snapshot, repository.activeEntries.value)
        assertEquals(listOf(EntryCardDisplayMode.COMPACT), store.setCalls)
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun listSort_updatesEntriesAndRestoresOrderWithoutChangingImageMode() = runTest {
        val repository = FakeRepository()
        repository.activeEntries.value = listOf(
            entry(id = 1, serviceType = ServiceType.WEB, collectionId = 1).copy(userTitle = "Beta"),
            entry(id = 2, serviceType = ServiceType.WEB, collectionId = 1).copy(userTitle = "Alpha"),
        )
        val store = FakeDisplayModeStore()
        val viewModel = MainListViewModel(repository, store)
        advanceUntilIdle()
        viewModel.setListSortKey(jp.mimac.urlsaver.domain.EntryListSortKey.TITLE)
        advanceUntilIdle()
        assertEquals(listOf(1L, 2L), viewModel.uiState.value.entries.map { it.id })
        viewModel.toggleListSortDirection()
        advanceUntilIdle()
        assertEquals(listOf(2L, 1L), viewModel.uiState.value.entries.map { it.id })
        val recreated = MainListViewModel(repository, store)
        advanceUntilIdle()
        assertEquals(viewModel.listSortOrder.value, recreated.listSortOrder.value)
        assertEquals(listOf(2L, 1L), recreated.uiState.value.entries.map { it.id })
        assertEquals(EntryCardDisplayMode.RICH, recreated.entryCardDisplayMode.value)
        assertTrue(store.setCalls.isEmpty())
    }

    @Test
    fun archiveEntry_delegatesToRepository() = runTest {
        val repository = FakeRepository().apply {
            archiveResult = true
        }
        val viewModel = MainListViewModel(repository, FakeDisplayModeStore())

        val result = viewModel.archiveEntry(42L)

        assertTrue(result)
        assertEquals(listOf(42L), repository.archiveCalls)
    }

    @Test
    fun markPendingDelete_delegatesToRepository() = runTest {
        val repository = FakeRepository().apply {
            pendingDeleteResult = 5_000L
        }
        val viewModel = MainListViewModel(repository, FakeDisplayModeStore())

        val pendingUntil = viewModel.markPendingDelete(99L)

        assertEquals(5_000L, pendingUntil)
        assertEquals(listOf(99L), repository.pendingDeleteCalls)
    }

    @Test
    fun markPendingDelete_whenRepositoryRejects_returnsNull() = runTest {
        val repository = FakeRepository().apply {
            pendingDeleteResult = null
        }
        val viewModel = MainListViewModel(repository, FakeDisplayModeStore())

        val pendingUntil = viewModel.markPendingDelete(7L)

        assertNull(pendingUntil)
        assertEquals(listOf(7L), repository.pendingDeleteCalls)
    }

    @Test
    fun archiveEntries_returnsOnlySuccessfulIds() = runTest {
        val repository = FakeRepository().apply {
            archiveResultsById[1L] = true
            archiveResultsById[2L] = false
            archiveResultsById[3L] = true
        }
        val viewModel = MainListViewModel(repository, FakeDisplayModeStore())

        val archivedIds = viewModel.archiveEntries(listOf(1L, 2L, 3L))

        assertEquals(listOf(1L, 3L), archivedIds)
        assertEquals(listOf(1L, 2L, 3L), repository.archiveCalls)
    }

    @Test
    fun markPendingDeleteEntries_returnsOnlySuccessfulPendingDeletes() = runTest {
        val repository = FakeRepository().apply {
            pendingDeleteResultsById[1L] = 1_001L
            pendingDeleteResultsById[2L] = null
            pendingDeleteResultsById[3L] = 1_003L
        }
        val viewModel = MainListViewModel(repository, FakeDisplayModeStore())

        val pendingDeletions = viewModel.markPendingDeleteEntries(listOf(1L, 2L, 3L))

        assertEquals(mapOf(1L to 1_001L, 3L to 1_003L), pendingDeletions)
        assertEquals(listOf(1L, 2L, 3L), repository.pendingDeleteCalls)
    }

    @Test
    fun submitManualInput_delegatesToRepository() = runTest {
        val repository = FakeRepository().apply {
            manualSaveResult = SaveResult(ShareSaveResult.CREATED, entryId = 33L)
        }
        val viewModel = MainListViewModel(repository, FakeDisplayModeStore())

        val result = viewModel.submitManualInput(" https://example.com ")

        assertEquals(ShareSaveResult.CREATED, result.saveResult)
        assertEquals(33L, result.entryId)
        assertEquals(0, result.failedTagAssignmentCount)
        assertEquals(listOf(" https://example.com "), repository.manualInputCalls)
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun manualInput_failedSaveRestoresSheetInputTagsAndErrorFromSavedState() = runTest {
        val savedStateHandle = SavedStateHandle()
        val repository = FakeRepository().apply {
            manualSaveResult = SaveResult(ShareSaveResult.SAVE_FAILED)
        }
        val first = MainListViewModel(
            repository = repository,
            displayModeStore = FakeDisplayModeStore(),
            savedStateHandle = savedStateHandle,
        )

        first.openManualInput()
        first.updateManualInputText("https://example.com/restored-manual")
        first.selectManualInputTag(17L)
        first.selectManualInputTag(23L)
        first.submitCurrentManualInput()
        advanceUntilIdle()

        val restored = MainListViewModel(
            repository = repository,
            displayModeStore = FakeDisplayModeStore(),
            savedStateHandle = savedStateHandle,
        ).manualInputState.value

        assertTrue(restored.visible)
        assertEquals("https://example.com/restored-manual", restored.inputText)
        assertEquals(setOf(17L, 23L), restored.selectedLocalTagIds)
        assertEquals(ShareSaveResult.SAVE_FAILED, restored.inputError)
        assertTrue(!restored.isSaving)
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun manualInput_successClearsDurableDraftOnlyAfterRepositorySucceeds() = runTest {
        val savedStateHandle = SavedStateHandle()
        val repository = FakeRepository().apply {
            manualSaveResult = SaveResult(ShareSaveResult.CREATED, entryId = 44L)
        }
        val viewModel = MainListViewModel(
            repository = repository,
            displayModeStore = FakeDisplayModeStore(),
            savedStateHandle = savedStateHandle,
        )

        viewModel.openManualInput()
        viewModel.updateManualInputText("https://example.com/clear-on-success")
        viewModel.selectManualInputTag(31L)
        viewModel.submitCurrentManualInput()
        advanceUntilIdle()

        assertEquals(ManualInputUiState(), viewModel.manualInputState.value)
        assertEquals(ManualInputUiState(), restoreManualInputUiState(savedStateHandle))
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun manualInput_rapidSaveAndDismissKeepsOneSubmissionAndItsTagSnapshot() = runTest {
        val saveGate = CompletableDeferred<Unit>()
        val repository = FakeRepository().apply {
            manualSaveResult = SaveResult(ShareSaveResult.CREATED, entryId = 44L)
            manualSaveGate = saveGate
        }
        val viewModel = MainListViewModel(repository = repository)

        viewModel.openManualInput()
        viewModel.updateManualInputText("https://example.com/one-save")
        viewModel.selectManualInputTag(31L)
        viewModel.submitCurrentManualInput()
        viewModel.submitCurrentManualInput()
        viewModel.dismissManualInput()
        viewModel.updateManualInputText("https://example.com/changed")
        viewModel.toggleManualInputTag(32L)

        assertTrue(viewModel.manualInputState.value.isSaving)
        assertEquals("https://example.com/one-save", viewModel.manualInputState.value.inputText)
        assertEquals(setOf(31L), viewModel.manualInputState.value.selectedLocalTagIds)
        saveGate.complete(Unit)
        advanceUntilIdle()
        assertEquals(listOf("https://example.com/one-save"), repository.manualInputCalls)
        assertEquals(ManualInputUiState(), viewModel.manualInputState.value)
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun toggleEntryCardDisplayMode_updatesStore() = runTest {
        val store = FakeDisplayModeStore()
        val viewModel = MainListViewModel(FakeRepository(), store)

        viewModel.toggleEntryCardDisplayMode()
        advanceUntilIdle()

        assertEquals(EntryCardDisplayMode.COMPACT, viewModel.entryCardDisplayMode.value)
        assertEquals(listOf(EntryCardDisplayMode.COMPACT), store.setCalls)
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun searchEntryIdsDebounced_waitsForThresholdAndPreservesMatchingIds() = runTest {
        val repository = FakeRepository().apply {
            searchResults = setOf(4L, 9L)
        }
        val viewModel = MainListViewModel(repository, FakeDisplayModeStore())

        val result = async { viewModel.searchEntryIdsDebounced("research") }
        advanceTimeBy(SEARCH_DEBOUNCE_MILLIS - 1)
        runCurrent()
        assertEquals(emptyList<String>(), repository.searchQueries)

        advanceTimeBy(1)
        runCurrent()
        assertEquals(listOf("research"), repository.searchQueries)
        assertEquals(setOf(4L, 9L), result.await())
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun searchEntryIdsDebounced_tenQueryBurstRunsOnlyLatestQuery() = runTest {
        val repository = FakeRepository().apply {
            searchResults = setOf(10L)
        }
        val viewModel = MainListViewModel(repository, FakeDisplayModeStore())
        var activeSearch = launch { }

        repeat(10) { index ->
            activeSearch.cancel()
            activeSearch = launch {
                viewModel.searchEntryIdsDebounced("query-$index")
            }
            advanceTimeBy(SEARCH_DEBOUNCE_MILLIS - 1)
        }
        runCurrent()
        assertEquals(emptyList<String>(), repository.searchQueries)

        advanceTimeBy(1)
        activeSearch.join()
        assertEquals(listOf("query-9"), repository.searchQueries)
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun searchEntryIdsDebounced_blankQueriesBypassDelayAndRepository() = runTest {
        val repository = FakeRepository()
        val viewModel = MainListViewModel(repository, FakeDisplayModeStore())

        assertEquals(emptySet<Long>(), viewModel.searchEntryIdsDebounced(""))
        assertEquals(emptySet<Long>(), viewModel.searchEntryIdsDebounced("  \n\t"))
        assertEquals(emptyList<String>(), repository.searchQueries)
        assertEquals(0L, testScheduler.currentTime)
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun searchEntryIdsDebounced_cancellationDuringRepositorySearchDoesNotReturnFallbackResult() = runTest {
        val searchGate = CompletableDeferred<Unit>()
        val repository = FakeRepository().apply {
            searchResultGate = searchGate
            searchResults = setOf(7L)
        }
        val viewModel = MainListViewModel(repository, FakeDisplayModeStore())
        var completedResult: Set<Long>? = null
        val search = launch {
            completedResult = viewModel.searchEntryIdsDebounced("cancel-me")
        }

        advanceTimeBy(SEARCH_DEBOUNCE_MILLIS)
        runCurrent()
        assertEquals(listOf("cancel-me"), repository.searchQueries)
        search.cancel()
        search.join()

        assertTrue(search.isCancelled)
        assertNull(completedResult)
        searchGate.complete(Unit)
    }

    @Test
    fun filterEntriesBySearch_matchesOnlyEntryAssignedTagName() {
        val entries = listOf(
            entry(id = 1L, serviceType = ServiceType.WEB, collectionId = 1L),
            entry(id = 2L, serviceType = ServiceType.WEB, collectionId = 1L),
        )

        val result = filterEntriesBySearch(
            entries = entries,
            query = "旅行",
            tags = listOf(TagWithCount(id = 10L, name = "旅行", urlCount = 1)),
            localTagEntryRefs = listOf(LocalTagEntryRef(tagId = 10L, entryId = 2L)),
        )

        assertEquals(listOf(2L), result.map { it.id })
    }

    @Test
    fun filterEntriesBySearch_matchesCanonicalContentFields() {
        val bodyMatch = entry(
            id = 1L,
            serviceType = ServiceType.INSTAGRAM,
            collectionId = 1L,
            fetchedBody = "投稿内容に沖縄旅行の記録があります",
        )
        val memoMatch = entry(
            id = 2L,
            serviceType = ServiceType.WEB,
            collectionId = 1L,
            memo = "あとで精算する",
        )
        val authorMatch = entry(
            id = 3L,
            serviceType = ServiceType.TIKTOK,
            collectionId = 1L,
            fetchedAuthorName = "OpenAI Research",
        )
        val serviceMatch = entry(
            id = 4L,
            serviceType = ServiceType.YOUTUBE,
            collectionId = 1L,
        )
        val entries = listOf(bodyMatch, memoMatch, authorMatch, serviceMatch)

        assertEquals(
            listOf(1L),
            filterEntriesBySearch(entries, "沖縄旅行", emptyList(), emptyList()).map { it.id },
        )
        assertEquals(
            listOf(2L),
            filterEntriesBySearch(entries, "精算", emptyList(), emptyList()).map { it.id },
        )
        assertEquals(
            listOf(3L),
            filterEntriesBySearch(entries, "research", emptyList(), emptyList()).map { it.id },
        )
        assertEquals(
            listOf(4L),
            filterEntriesBySearch(entries, "youtube", emptyList(), emptyList()).map { it.id },
        )
    }

    @Test
    fun homeSharedTagFilter_intersectsSearchAndClears() {
        val entries = listOf(
            entry(id = 1L, serviceType = ServiceType.WEB, collectionId = 1L),
            entry(id = 2L, serviceType = ServiceType.WEB, collectionId = 1L),
        )
        val refs = listOf(LocalTagEntryRef(tagId = 20L, entryId = 2L), LocalTagEntryRef(tagId = 10L, entryId = 1L))
        val filtered = filterHomeEntriesByTag(entries, refs, 20L)
        assertEquals(listOf(2L), filtered.map { it.id })
        assertEquals(emptyList<Long>(), filterEntriesBySearch(filtered, "unknown-query-782", emptyList(), refs, setOf(1L)).map { it.id })
        assertEquals(entries, filterHomeEntriesByTag(entries, refs, null))
        assertTrue(filterHomeEntriesByTag(entries, refs, 99L).isEmpty())
    }

    @Test
    fun filterEntriesBySearch_matchesAssignedVisibleSharedTagName() {
        val entries = listOf(
            entry(id = 1L, serviceType = ServiceType.WEB, collectionId = 1L),
            entry(id = 2L, serviceType = ServiceType.WEB, collectionId = 1L),
        )

        val result = filterEntriesBySearch(
            entries = entries,
            query = "共有旅行",
            tags = listOf(TagWithCount(id = 20L, name = "共有旅行", urlCount = 1)),
            localTagEntryRefs = listOf(LocalTagEntryRef(tagId = 20L, entryId = 2L)),
        )

        assertEquals(listOf(2L), result.map { it.id })
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun activeEntries_errorPreservesCachedEntries_andRetryRecovers() = runTest {
        val cached = entry(id = 41L, serviceType = ServiceType.WEB, collectionId = 1L)
        val recovered = entry(id = 42L, serviceType = ServiceType.YOUTUBE, collectionId = 1L)
        val repository = FakeRepository().apply {
            activeEntries.value = listOf(cached)
        }
        val viewModel = MainListViewModel(repository, FakeDisplayModeStore())
        advanceUntilIdle()

        assertEquals(ListFilterLoadState.Content, viewModel.uiState.value.loadState)
        assertEquals(listOf(cached.id), viewModel.uiState.value.entries.map { it.id })

        repository.activeEntriesFlow = flow {
            emit(listOf(cached))
            throw IllegalStateException("test failure")
        }
        viewModel.retryLoading()
        advanceUntilIdle()

        assertTrue(viewModel.uiState.value.loadState is ListFilterLoadState.Error)
        assertEquals(listOf(cached.id), viewModel.uiState.value.entries.map { it.id })

        repository.activeEntriesFlow = flowOf(listOf(recovered))
        viewModel.retryLoading()
        advanceUntilIdle()

        assertEquals(ListFilterLoadState.Content, viewModel.uiState.value.loadState)
        assertEquals(listOf(recovered.id), viewModel.uiState.value.entries.map { it.id })
    }

    private class FakeRepository : MainListRepository {
        val archiveCalls = mutableListOf<Long>()
        val pendingDeleteCalls = mutableListOf<Long>()
        val manualInputCalls = mutableListOf<String>()
        val searchQueries = mutableListOf<String>()
        val activeEntries = MutableStateFlow<List<UrlEntryEntity>>(emptyList())
        var activeEntriesFlow: Flow<List<UrlEntryEntity>> = activeEntries
        val localTagEntryRefs = MutableStateFlow<List<LocalTagEntryRef>>(emptyList())
        val archiveResultsById = mutableMapOf<Long, Boolean>()
        val pendingDeleteResultsById = mutableMapOf<Long, Long?>()
        var archiveResult: Boolean = false
        var pendingDeleteResult: Long? = null
        var manualSaveResult: SaveResult = SaveResult(ShareSaveResult.SAVE_FAILED)
        var manualSaveGate: CompletableDeferred<Unit>? = null
        var searchResultGate: CompletableDeferred<Unit>? = null
        var searchResults: Set<Long> = emptySet()

        override fun observeActiveEntries(): Flow<List<UrlEntryEntity>> = activeEntriesFlow
        override fun observeLocalTagEntryRefs(): Flow<List<LocalTagEntryRef>> = localTagEntryRefs

        override suspend fun searchEntryIds(query: String, recordState: RecordState): Set<Long> {
            searchQueries += query
            searchResultGate?.await()
            return searchResults
        }

        override suspend fun saveFromManualInput(input: String): SaveResult {
            manualInputCalls += input
            manualSaveGate?.await()
            return manualSaveResult
        }

        override suspend fun archive(entryId: Long): Boolean {
            archiveCalls += entryId
            return archiveResultsById[entryId] ?: archiveResult
        }

        override suspend fun markPendingDelete(entryId: Long, gracePeriodMillis: Long): Long? {
            pendingDeleteCalls += entryId
            return if (pendingDeleteResultsById.containsKey(entryId)) {
                pendingDeleteResultsById[entryId]
            } else {
                pendingDeleteResult
            }
        }
    }

    private class FakeDisplayModeStore : EntryCardDisplayModeStore {
        private val displayMode = MutableStateFlow(EntryCardDisplayMode.RICH)
        val setCalls = mutableListOf<EntryCardDisplayMode>()
        private val homeDisplay = MutableStateFlow(jp.mimac.urlsaver.domain.HomeEntryDisplayPreferences())
        override fun observeHomeDisplayPreferences(): Flow<jp.mimac.urlsaver.domain.HomeEntryDisplayPreferences> = homeDisplay
        override suspend fun setHomeDisplayPreferences(value: jp.mimac.urlsaver.domain.HomeEntryDisplayPreferences) { homeDisplay.value = value }
        private val sortOrder = MutableStateFlow(jp.mimac.urlsaver.domain.EntryListSortOrder())
        override fun observeSortOrder(): Flow<jp.mimac.urlsaver.domain.EntryListSortOrder> = sortOrder
        override suspend fun setSortOrder(order: jp.mimac.urlsaver.domain.EntryListSortOrder) { sortOrder.value = order }


        override fun observeDisplayMode(): Flow<EntryCardDisplayMode> = displayMode

        override suspend fun setDisplayMode(mode: EntryCardDisplayMode) {
            setCalls += mode
            displayMode.value = mode
        }
    }

    private fun entry(
        id: Long,
        serviceType: ServiceType,
        collectionId: Long,
        fetchedAuthorName: String? = null,
        fetchedBody: String? = null,
        bodySummary: String? = null,
        description: String? = null,
        memo: String = "",
    ): UrlEntryEntity {
        return UrlEntryEntity(
            id = id,
            originalUrl = "https://example.com/$id",
            normalizedUrl = "https://example.com/$id",
            displayUrl = "example.com/$id",
            openUrl = "https://example.com/$id",
            normalizedHost = "example.com",
            rawSourceHost = "example.com",
            collectionId = collectionId,
            serviceType = serviceType,
            contentContext = ContentContext.STANDARD,
            fetchedAuthorName = fetchedAuthorName,
            fetchedBody = fetchedBody,
            bodySummary = bodySummary,
            description = description,
            memo = memo,
            metadataState = MetadataState.READY,
            recordState = RecordState.ACTIVE,
            createdAt = id,
            updatedAt = id,
        )
    }
}
