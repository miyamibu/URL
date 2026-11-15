package jp.mimac.urlsaver

import jp.mimac.urlsaver.data.ChatGptExportPreview
import jp.mimac.urlsaver.data.ChatGptExportPreviewEntry
import jp.mimac.urlsaver.data.ChatGptExportFormat
import jp.mimac.urlsaver.data.ExportOutputFormat
import jp.mimac.urlsaver.data.ExportRepository
import jp.mimac.urlsaver.data.ExportRequest
import jp.mimac.urlsaver.data.ExportTagOption
import jp.mimac.urlsaver.data.PreparedExportArchive
import jp.mimac.urlsaver.domain.SharedTagScope
import jp.mimac.urlsaver.ui.ExportViewModel
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.async
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.withContext
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.io.File

@OptIn(ExperimentalCoroutinesApi::class)
class ExportViewModelTest {

    @get:Rule
    val mainDispatcherRule = MainDispatcherRule()

    @Test
    fun chatGptTagChange_cancelsPreparationAndNeverAcceptsStaleArchive() = runTest {
        val staleArchiveDeferred = CompletableDeferred<PreparedExportArchive>()
        val repository = FakeExportRepository(
            previews = mapOf(
                setOf(1L) to preview("snapshot-one", setOf(1L)),
                setOf(1L, 2L) to preview("snapshot-two", setOf(1L, 2L)),
            ),
            prepareBlock = { _, _ ->
                withContext(NonCancellable) { staleArchiveDeferred.await() }
            },
        )
        val viewModel = ExportViewModel(repository)

        viewModel.toggleChatGptTagSelection(1L)
        advanceUntilIdle()
        viewModel.requestCurrentPreviewSend()
        assertTrue(viewModel.chatGptUiState.value.isArchivePreparing)

        viewModel.toggleChatGptTagSelection(2L)
        advanceUntilIdle()
        val staleArchive = archive("stale.zip", "snapshot-one")
        staleArchiveDeferred.complete(staleArchive)
        advanceUntilIdle()

        val state = viewModel.chatGptUiState.value
        assertEquals(setOf(1L, 2L), state.selectedTagIds)
        assertEquals("snapshot-two", state.preview?.snapshotToken)
        assertFalse(state.isArchivePreparing)
        assertNull(state.preparedArchive)
        assertNull(state.archiveSuccessMessage)
        assertEquals(listOf(setOf(1L) to "snapshot-one"), repository.prepareRequests)
        assertEquals(listOf(staleArchive), repository.releasedArchives)
    }

    @Test
    fun chatGptSend_rejectsDisplayedSnapshotThatIsNoLongerCurrent() = runTest {
        val repository = FakeExportRepository(
            previews = mapOf(setOf(1L) to preview("snapshot-one", setOf(1L))),
        )
        val viewModel = ExportViewModel(repository)

        viewModel.toggleChatGptTagSelection(1L)
        advanceUntilIdle()
        viewModel.requestChatGptSend(
            displayedTagIds = setOf(1L),
            displayedSnapshotToken = "stale-snapshot",
            displayedTargetCount = 1,
        )
        advanceUntilIdle()

        val state = viewModel.chatGptUiState.value
        assertFalse(state.isArchivePreparing)
        assertNull(state.preparedArchive)
        assertNull(state.archiveSuccessMessage)
        assertTrue(state.archiveError.orEmpty().contains("対象が変わりました"))
        assertTrue(repository.prepareRequests.isEmpty())
    }

    @Test
    fun chatGptSend_ignoresSecondRequestWhilePreparationIsRunning() = runTest {
        val archiveDeferred = CompletableDeferred<PreparedExportArchive>()
        val repository = FakeExportRepository(
            previews = mapOf(setOf(1L) to preview("snapshot-one", setOf(1L))),
            prepareBlock = { _, _ -> archiveDeferred.await() },
        )
        val viewModel = ExportViewModel(repository)
        viewModel.toggleChatGptTagSelection(1L)
        advanceUntilIdle()

        viewModel.requestCurrentPreviewSend()
        runCurrent()
        assertTrue(viewModel.chatGptUiState.value.isArchivePreparing)
        viewModel.requestCurrentPreviewSend()
        assertTrue(viewModel.chatGptUiState.value.isArchivePreparing)
        assertEquals(1, repository.prepareRequests.size)

        archiveDeferred.complete(archive("prepared.zip", "snapshot-one"))
        advanceUntilIdle()
        assertTrue(viewModel.chatGptUiState.value.preparedArchive != null)
        assertEquals(1, repository.prepareRequests.size)
    }

    @Test
    fun chatGptTagSelectionAba_neverAcceptsOldJobWithSameSelectionAndSnapshot() = runTest {
        val staleArchiveDeferred = CompletableDeferred<PreparedExportArchive>()
        val repository = FakeExportRepository(
            previews = mapOf(
                setOf(1L) to preview("snapshot-one", setOf(1L)),
                setOf(1L, 2L) to preview("snapshot-two", setOf(1L, 2L)),
            ),
            prepareBlock = { _, _ ->
                withContext(NonCancellable) { staleArchiveDeferred.await() }
            },
        )
        val viewModel = ExportViewModel(repository)

        viewModel.toggleChatGptTagSelection(1L)
        advanceUntilIdle()
        viewModel.requestCurrentPreviewSend()

        viewModel.toggleChatGptTagSelection(2L)
        advanceUntilIdle()
        viewModel.toggleChatGptTagSelection(2L)
        advanceUntilIdle()
        assertEquals(setOf(1L), viewModel.chatGptUiState.value.selectedTagIds)
        assertEquals("snapshot-one", viewModel.chatGptUiState.value.preview?.snapshotToken)

        val abaArchive = archive("aba.zip", "snapshot-one")
        staleArchiveDeferred.complete(abaArchive)
        advanceUntilIdle()

        val state = viewModel.chatGptUiState.value
        assertFalse(state.isArchivePreparing)
        assertNull(state.preparedArchive)
        assertNull(state.archiveSuccessMessage)
        assertEquals(listOf(abaArchive), repository.releasedArchives)
    }

    @Test
    fun chatGptPreviewRefresh_replacesSnapshotAndClearsPreparedArchive() = runTest {
        var previewCallCount = 0
        val repository = FakeExportRepository(
            previewBlock = {
                previewCallCount += 1
                preview("snapshot-$previewCallCount", setOf(1L))
            },
        )
        val viewModel = ExportViewModel(repository)

        viewModel.toggleChatGptTagSelection(1L)
        advanceUntilIdle()
        viewModel.requestCurrentPreviewSend()
        advanceUntilIdle()
        assertTrue(viewModel.chatGptUiState.value.preparedArchive != null)

        viewModel.retryChatGptPreview()
        advanceUntilIdle()

        assertEquals("snapshot-2", viewModel.chatGptUiState.value.preview?.snapshotToken)
        assertNull(viewModel.chatGptUiState.value.preparedArchive)
    }

    @Test
    fun chatGptEntryExclusion_updatesEffectiveTargetCountAndInvalidatesPreparedArchive() = runTest {
        var prepareCallCount = 0
        val repository = FakeExportRepository(
            previews = mapOf(setOf(1L) to preview("snapshot-one", setOf(1L))),
            prepareBlock = { _, _ ->
                prepareCallCount += 1
                archive("prepared-$prepareCallCount.zip", "snapshot-one")
            },
        )
        val viewModel = ExportViewModel(repository)
        viewModel.toggleChatGptTagSelection(1L)
        advanceUntilIdle()
        viewModel.requestCurrentPreviewSend()
        advanceUntilIdle()
        assertTrue(viewModel.chatGptUiState.value.preparedArchive != null)
        assertEquals(1, prepareCallCount)

        val targetPublicSafeId = viewModel.chatGptUiState.value.preview?.entries?.single()?.publicSafeId
        requireNotNull(targetPublicSafeId)
        viewModel.toggleChatGptEntryExclusion(targetPublicSafeId)
        advanceUntilIdle()

        val state = viewModel.chatGptUiState.value
        assertNull(state.preparedArchive)
        assertEquals(setOf(targetPublicSafeId), state.excludedPublicIds)

        // すべての項目のチェックが外れた状態では送信を拒否する（prepareを呼ばない）
        viewModel.requestChatGptSend(
            displayedTagIds = state.selectedTagIds,
            displayedSnapshotToken = state.preview?.snapshotToken.orEmpty(),
            displayedTargetCount = 0,
            displayedExcludedCount = 1,
        )
        advanceUntilIdle()
        assertTrue(
            viewModel.chatGptUiState.value.archiveError.orEmpty().contains("対象が変わりました"),
        )
        assertEquals(1, prepareCallCount)
    }

    @Test
    fun chatGptIncludeArchivedToggle_refreshesPreviewWithNewSnapshot() = runTest {
        var includeArchivedSeen: Boolean? = null
        var previewCallCount = 0
        val repository = FakeExportRepository(
            previewBlock = { _ ->
                previewCallCount += 1
                preview("snapshot-$previewCallCount", setOf(1L))
            },
        )
        // 項目7で追加した引数付きオーバーロードを記録するよう拡張
        val recordingRepository = object : ExportRepository by repository {
            override suspend fun loadChatGptExportPreview(
                selectedTagIds: Set<Long>,
                includeArchived: Boolean,
            ): ChatGptExportPreview {
                includeArchivedSeen = includeArchived
                return repository.loadChatGptExportPreview(selectedTagIds)
            }
        }
        val viewModel = ExportViewModel(recordingRepository)

        viewModel.toggleChatGptTagSelection(1L)
        advanceUntilIdle()
        viewModel.setChatGptIncludeArchived(true)
        advanceUntilIdle()

        assertEquals(true, viewModel.chatGptUiState.value.includeArchived)
        assertEquals(true, includeArchivedSeen)
        assertEquals(2, previewCallCount)
    }

    @Test
    fun chatGptFormatSwitch_invalidatesPreparedArchiveAndPassesFormatToRepository() = runTest {
        var prepareCallCount = 0
        var requestedFormat: ChatGptExportFormat? = null
        val repository = FakeExportRepository(
            previews = mapOf(setOf(1L) to preview("snapshot-one", setOf(1L))),
            prepareBlock = { _, _ ->
                prepareCallCount += 1
                archive("prepared-$prepareCallCount.zip", "snapshot-one")
            },
        )
        // 項目4: 形式引数付きオーバーロードを記録するよう拡張
        val recordingRepository = object : ExportRepository by repository {
            override suspend fun prepareChatGptExport(
                selectedTagIds: Set<Long>,
                expectedSnapshotToken: String,
                includeArchived: Boolean,
                excludedPublicIds: Set<String>,
                outputFormat: ChatGptExportFormat,
            ): PreparedExportArchive {
                requestedFormat = outputFormat
                return repository.prepareChatGptExport(selectedTagIds, expectedSnapshotToken)
            }
        }
        val viewModel = ExportViewModel(recordingRepository)
        viewModel.toggleChatGptTagSelection(1L)
        advanceUntilIdle()
        viewModel.requestCurrentPreviewSend()
        advanceUntilIdle()
        val firstArchive = requireNotNull(viewModel.chatGptUiState.value.preparedArchive)
        assertEquals(ChatGptExportFormat.ZIP, requestedFormat)

        // 形式を単一Markdownへ切り替えると準備済みアーカイブは無効化される
        viewModel.selectChatGptFormat(ChatGptExportFormat.SINGLE_MARKDOWN)
        advanceUntilIdle()
        assertNull(viewModel.chatGptUiState.value.preparedArchive)
        assertEquals(ChatGptExportFormat.SINGLE_MARKDOWN, viewModel.chatGptUiState.value.selectedFormat)
        assertEquals(listOf(firstArchive), repository.releasedArchives)

        // 送信時は表示中の形式と一致するか検証され、形式はそのままRepositoryへ渡る
        viewModel.requestCurrentPreviewSend()
        advanceUntilIdle()
        assertTrue(viewModel.chatGptUiState.value.preparedArchive != null)
        assertEquals(ChatGptExportFormat.SINGLE_MARKDOWN, requestedFormat)
    }

    @Test
    fun chatGptSend_rejectsDisplayedFormatThatIsNoLongerCurrent() = runTest {
        val repository = FakeExportRepository(
            previews = mapOf(setOf(1L) to preview("snapshot-one", setOf(1L))),
        )
        val viewModel = ExportViewModel(repository)
        viewModel.toggleChatGptTagSelection(1L)
        advanceUntilIdle()

        viewModel.requestChatGptSend(
            displayedTagIds = setOf(1L),
            displayedSnapshotToken = "snapshot-one",
            displayedTargetCount = 1,
            displayedFormat = ChatGptExportFormat.SINGLE_MARKDOWN,
        )
        advanceUntilIdle()

        // 現在の形式（ZIP既定）と表示形式（単一Markdown）が食い違う場合は準備を始めない
        assertTrue(repository.prepareRequests.isEmpty())
        assertNull(viewModel.chatGptUiState.value.preparedArchive)
        assertTrue(
            viewModel.chatGptUiState.value.archiveError.orEmpty().contains("対象が変わりました"),
        )
    }

    @Test
    fun chatGptFullCopySelection_guardsByEntryAndCharacterThresholds() = runTest {
        val repository = FakeExportRepository(
            previews = mapOf(setOf(1L) to preview("snapshot-one", setOf(1L))),
        )
        val viewModel = ExportViewModel(repository)
        viewModel.toggleChatGptTagSelection(1L)
        advanceUntilIdle()

        // 1件・短いJSONなら全文コピーを選べる
        assertTrue(viewModel.isChatGptFullCopyAvailable())
        viewModel.selectChatGptFormat(ChatGptExportFormat.FULL_COPY)
        assertEquals(ChatGptExportFormat.FULL_COPY, viewModel.chatGptUiState.value.selectedFormat)
        assertNull(viewModel.chatGptUiState.value.archiveError)

        // 大量エントリのプレビューでは選択が拒否され、エラーが出る
        val largePreview = ChatGptExportPreview(
            selectedTagNames = listOf("tag-1"),
            entries = (1..25).map { index ->
                ChatGptExportPreviewEntry(
                    publicSafeId = "public-$index",
                    effectiveTitle = "Title $index",
                    normalizedUrl = "https://example.com/$index",
                    localTagNames = listOf("tag-1"),
                    archiveEntryJson = "{\"publicSafeId\":\"public-$index\",\"memo\":\"${"m".repeat(1200)}\"}",
                )
            },
            excludedCount = 0,
            exclusionsByReason = emptyMap(),
            snapshotToken = "snapshot-large",
        )
        val largeRepository = FakeExportRepository(
            previewBlock = { largePreview },
        )
        val largeViewModel = ExportViewModel(largeRepository)
        largeViewModel.toggleChatGptTagSelection(1L)
        advanceUntilIdle()

        assertFalse(largeViewModel.isChatGptFullCopyAvailable())
        largeViewModel.selectChatGptFormat(ChatGptExportFormat.FULL_COPY)
        assertEquals(ChatGptExportFormat.ZIP, largeViewModel.chatGptUiState.value.selectedFormat)
        assertTrue(
            largeViewModel.chatGptUiState.value.archiveError.orEmpty().contains("全文コピーは件数が少ない場合"),
        )
    }

    @Test
    fun chatGptPreviewRetry_neverLetsOlderResponseOverwriteNewSnapshot() = runTest {
        val oldPreviewDeferred = CompletableDeferred<ChatGptExportPreview>()
        var previewCallCount = 0
        val repository = FakeExportRepository(
            previewBlock = {
                previewCallCount += 1
                if (previewCallCount == 1) {
                    withContext(NonCancellable) { oldPreviewDeferred.await() }
                } else {
                    preview("new-snapshot", setOf(1L))
                }
            },
        )
        val viewModel = ExportViewModel(repository)

        viewModel.toggleChatGptTagSelection(1L)
        assertTrue(viewModel.chatGptUiState.value.isPreviewLoading)
        viewModel.retryChatGptPreview()
        advanceUntilIdle()
        assertEquals("new-snapshot", viewModel.chatGptUiState.value.preview?.snapshotToken)

        oldPreviewDeferred.complete(preview("old-snapshot", setOf(1L)))
        advanceUntilIdle()

        assertEquals("new-snapshot", viewModel.chatGptUiState.value.preview?.snapshotToken)
    }

    @Test
    fun chatGptUnexpectedPrepareFailure_neverExposesRawExceptionMessage() = runTest {
        val repository = FakeExportRepository(
            previews = mapOf(setOf(1L) to preview("snapshot", setOf(1L))),
            prepareBlock = { _, _ -> error("database-path=/Users/private raw-secret") },
        )
        val viewModel = ExportViewModel(repository)
        viewModel.toggleChatGptTagSelection(1L)
        advanceUntilIdle()
        viewModel.requestCurrentPreviewSend()
        advanceUntilIdle()

        val error = viewModel.chatGptUiState.value.archiveError.orEmpty()
        assertTrue(error.contains("ChatGPT用ZIPを作成できません"))
        assertFalse(error.contains("raw-secret"))
        assertFalse(error.contains("/Users/"))
    }

    @Test
    fun chatGptSend_withMismatchedDisplayedCountNeverCallsRepository() = runTest {
        val repository = FakeExportRepository(
            previews = mapOf(setOf(1L) to preview("snapshot", setOf(1L))),
        )
        val viewModel = ExportViewModel(repository)
        viewModel.toggleChatGptTagSelection(1L)
        advanceUntilIdle()

        viewModel.requestChatGptSend(
            displayedTagIds = setOf(1L),
            displayedSnapshotToken = "snapshot",
            displayedTargetCount = 2,
        )
        advanceUntilIdle()

        assertTrue(repository.prepareRequests.isEmpty())
        assertNull(viewModel.chatGptUiState.value.preparedArchive)
        assertTrue(viewModel.chatGptUiState.value.archiveError.orEmpty().contains("対象が変わりました"))
    }

    @Test
    fun chatGptRegenerationAndScreenDisposeReleaseEveryReplacedArchive() = runTest {
        val repository = FakeExportRepository(
            previews = mapOf(setOf(1L) to preview("snapshot", setOf(1L))),
        )
        val viewModel = ExportViewModel(repository)
        viewModel.toggleChatGptTagSelection(1L)
        advanceUntilIdle()
        viewModel.requestCurrentPreviewSend()
        advanceUntilIdle()
        val firstArchive = requireNotNull(viewModel.chatGptUiState.value.preparedArchive)

        viewModel.requestCurrentPreviewSend()
        advanceUntilIdle()
        val secondArchive = requireNotNull(viewModel.chatGptUiState.value.preparedArchive)
        assertTrue(firstArchive != secondArchive)
        assertEquals(listOf(firstArchive), repository.releasedArchives)

        viewModel.clearPreparedChatGptArchive()
        assertNull(viewModel.chatGptUiState.value.preparedArchive)
        assertEquals(listOf(firstArchive, secondArchive), repository.releasedArchives)
    }

    @Test
    fun standardArchiveReleaseAndCancelledReturnAreBothReclaimed() = runTest {
        val deferredArchive = CompletableDeferred<PreparedExportArchive>()
        var prepareCount = 0
        val repository = FakeExportRepository(
            standardPrepareBlock = {
                prepareCount += 1
                if (prepareCount == 1) {
                    archive("standard.zip", "standard")
                } else {
                    withContext(NonCancellable) { deferredArchive.await() }
                }
            },
        )
        val viewModel = ExportViewModel(repository)

        val firstArchive = viewModel.prepareExport(ExportOutputFormat.ZIP).getOrThrow()
        viewModel.releaseAllStandardPreparedArchives()
        assertEquals(listOf(firstArchive), repository.releasedArchives)

        val cancelledResult = async { viewModel.prepareExport(ExportOutputFormat.ZIP) }
        runCurrent()
        cancelledResult.cancel()
        val lateArchive = archive("late-standard.zip", "late-standard")
        deferredArchive.complete(lateArchive)
        assertTrue(runCatching { cancelledResult.await() }.isFailure)
        assertEquals(listOf(firstArchive, lateArchive), repository.releasedArchives)
    }

    private fun ExportViewModel.requestCurrentPreviewSend() {
        val state = chatGptUiState.value
        val preview = requireNotNull(state.preview)
        requestChatGptSend(
            displayedTagIds = state.selectedTagIds,
            displayedSnapshotToken = preview.snapshotToken,
            displayedTargetCount = preview.entries.size,
            displayedFormat = state.selectedFormat,
        )
    }

    private fun archive(fileName: String, token: String): PreparedExportArchive {
        val file = preparedFile(byteArrayOf(1))
        return PreparedExportArchive(
            fileName = fileName,
            file = file,
            byteCount = file.length(),
            entryCount = 1,
            mimeType = ExportOutputFormat.ZIP.mimeType,
            chatGptPreview = preview(token, setOf(1L)),
        )
    }

    private class FakeExportRepository(
        private val previews: Map<Set<Long>, ChatGptExportPreview> = emptyMap(),
        private val previewBlock: (suspend (Set<Long>) -> ChatGptExportPreview)? = null,
        private val standardPrepareBlock: suspend (ExportRequest) -> PreparedExportArchive = {
            error("standard export is not used")
        },
        private val prepareBlock: suspend (Set<Long>, String) -> PreparedExportArchive = { _, token ->
            val file = preparedFile(byteArrayOf(1))
            PreparedExportArchive(
                fileName = "prepared.zip",
                file = file,
                byteCount = file.length(),
                entryCount = 1,
                mimeType = ExportOutputFormat.ZIP.mimeType,
                chatGptPreview = preview(token, setOf(1L)),
            )
        },
    ) : ExportRepository {
        private val tags = listOf(
            ExportTagOption(1L, "tag-1", SharedTagScope.LOCAL_ONLY, 1),
            ExportTagOption(2L, "tag-2", SharedTagScope.LOCAL_ONLY, 1),
        )
        private val tagsFlow = MutableStateFlow(tags)
        val prepareRequests = mutableListOf<Pair<Set<Long>, String>>()
        val releasedArchives = mutableListOf<PreparedExportArchive>()

        override suspend fun loadAvailableTags(): List<ExportTagOption> = tags

        override fun observeAvailableTags(): Flow<List<ExportTagOption>> = tagsFlow

        override suspend fun prepareExport(request: ExportRequest): PreparedExportArchive {
            return standardPrepareBlock(request)
        }

        override suspend fun loadChatGptExportPreview(selectedTagIds: Set<Long>): ChatGptExportPreview {
            return previewBlock?.invoke(selectedTagIds) ?: requireNotNull(previews[selectedTagIds])
        }

        override suspend fun prepareChatGptExport(
            selectedTagIds: Set<Long>,
            expectedSnapshotToken: String,
        ): PreparedExportArchive {
            prepareRequests += selectedTagIds to expectedSnapshotToken
            return prepareBlock(selectedTagIds, expectedSnapshotToken)
        }

        override fun releasePreparedArchive(archive: PreparedExportArchive): Boolean {
            releasedArchives += archive
            return true
        }
    }

    private companion object {
        fun preparedFile(bytes: ByteArray): File {
            return File.createTempFile("rinbam-export-view-model", ".tmp").apply {
                writeBytes(bytes)
                deleteOnExit()
            }
        }

        fun preview(token: String, selectedTagIds: Set<Long>): ChatGptExportPreview {
            return ChatGptExportPreview(
                selectedTagNames = selectedTagIds.sorted().map { "tag-$it" },
                entries = listOf(
                    ChatGptExportPreviewEntry(
                        publicSafeId = "public-$token",
                        effectiveTitle = "Title",
                        normalizedUrl = "https://example.com/$token",
                        localTagNames = selectedTagIds.sorted().map { "tag-$it" },
                        archiveEntryJson = "{\"publicSafeId\":\"public-$token\"}",
                    ),
                ),
                excludedCount = 0,
                exclusionsByReason = emptyMap(),
                snapshotToken = token,
            )
        }
    }
}
