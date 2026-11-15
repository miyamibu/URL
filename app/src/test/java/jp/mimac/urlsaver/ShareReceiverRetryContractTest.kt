package jp.mimac.urlsaver

import androidx.lifecycle.SavedStateHandle
import jp.mimac.urlsaver.domain.AssignTagResult
import jp.mimac.urlsaver.domain.CreateTagResult
import jp.mimac.urlsaver.domain.SaveResult
import jp.mimac.urlsaver.data.SaveMemoResult
import jp.mimac.urlsaver.domain.ShareSaveResult
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import java.io.File

class ShareReceiverRetryContractTest {
    @get:Rule
    val mainDispatcherRule = MainDispatcherRule()

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun activityRecreationRestoresTagsAndRetriesURLAndTagOnlyFailuresWithoutDuplicateSave() = runTest {
        val firstURL = "https://example.com/tag-only"
        val secondURL = "https://example.com/save-retry"
        val payload = ShareReceiverPayload.Pending(
            urls = listOf(firstURL, secondURL),
            isBatch = true,
            memo = "共有メモ",
            degradationNotice = null,
        )
        val savedStateHandle = SavedStateHandle()
        val operations = FakeShareReceiverOperations().apply {
            enqueueSave(firstURL, SaveResult(ShareSaveResult.CREATED, entryId = 101L))
            enqueueSave(secondURL, SaveResult(ShareSaveResult.SAVE_FAILED))
            enqueueAssign(101L, 7L, AssignTagResult.Failed)
        }
        val first = ShareReceiverViewModel(operations, savedStateHandle)
        first.initialize(payload)
        first.toggleLocalTag(7L)

        first.savePendingShare()
        advanceUntilIdle()

        assertEquals(setOf(7L), first.uiState.value.selectedLocalTagIds)
        assertTrue(first.uiState.value.isTagSelectionLocked)
        assertEquals(2, first.uiState.value.pendingCount)
        assertTrue(first.uiState.value.retryMessage.orEmpty().contains("タグ付けが未完了"))

        first.toggleLocalTag(7L)
        first.toggleLocalTag(8L)
        first.updateNewTagName("後から追加")
        first.createLocalTag()
        advanceUntilIdle()
        assertEquals(setOf(7L), first.uiState.value.selectedLocalTagIds)
        assertEquals("", first.uiState.value.newTagName)
        assertTrue(operations.createTagCalls.isEmpty())

        val restored = ShareReceiverViewModel(operations, savedStateHandle)
        restored.initialize(payload)
        assertEquals(setOf(7L), restored.uiState.value.selectedLocalTagIds)
        assertTrue(restored.uiState.value.isTagSelectionLocked)
        assertEquals(2, restored.uiState.value.pendingCount)

        operations.enqueueAssign(101L, 7L, AssignTagResult.Success)
        operations.enqueueSave(secondURL, SaveResult(ShareSaveResult.CREATED, entryId = 202L))
        operations.enqueueAssign(202L, 7L, AssignTagResult.Success)
        restored.savePendingShare()
        advanceUntilIdle()

        assertFalse(restored.uiState.value.hasPendingShare)
        assertNotNull(restored.uiState.value.resultMessage)
        assertEquals(listOf(firstURL, secondURL, secondURL), operations.saveCalls)
        assertEquals(listOf(101L to 7L, 101L to 7L, 202L to 7L), operations.assignCalls)
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun operationStartFreezesTagSelectionForEveryItemBeforeFirstSaveRuns() = runTest {
        val firstURL = "https://example.com/frozen-first"
        val secondURL = "https://example.com/frozen-second"
        val operations = FakeShareReceiverOperations().apply {
            enqueueSave(firstURL, SaveResult(ShareSaveResult.CREATED, entryId = 401L))
            enqueueSave(secondURL, SaveResult(ShareSaveResult.CREATED, entryId = 402L))
            enqueueAssign(401L, 7L, AssignTagResult.Success)
            enqueueAssign(402L, 7L, AssignTagResult.Success)
        }
        val viewModel = ShareReceiverViewModel(operations, SavedStateHandle())
        viewModel.initialize(
            ShareReceiverPayload.Pending(
                urls = listOf(firstURL, secondURL),
                isBatch = true,
                degradationNotice = null,
            ),
        )
        viewModel.toggleLocalTag(7L)

        viewModel.savePendingShare()
        viewModel.toggleLocalTag(8L)
        viewModel.toggleLocalTag(7L)
        viewModel.updateNewTagName("処理中の変更")

        assertTrue(viewModel.uiState.value.isTagSelectionLocked)
        assertEquals(setOf(7L), viewModel.uiState.value.selectedLocalTagIds)
        assertEquals("", viewModel.uiState.value.newTagName)

        advanceUntilIdle()

        assertEquals(listOf(401L to 7L, 402L to 7L), operations.assignCalls)
        assertFalse(viewModel.uiState.value.hasPendingShare)
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun tagCreationBlocksSaveAndDuplicateCreationUntilCreatedTagIsSelected() = runTest {
        val url = "https://example.com/create-tag-race"
        val creation = CompletableDeferred<CreateTagResult>()
        val operations = FakeShareReceiverOperations().apply {
            createTagResult = creation
            enqueueSave(url, SaveResult(ShareSaveResult.CREATED, entryId = 501L))
            enqueueAssign(501L, 9L, AssignTagResult.Success)
        }
        val viewModel = ShareReceiverViewModel(operations, SavedStateHandle())
        viewModel.initialize(
            ShareReceiverPayload.Pending(
                urls = listOf(url),
                isBatch = false,
                degradationNotice = null,
            ),
        )
        viewModel.updateNewTagName("旅行")

        viewModel.createLocalTag()
        viewModel.createLocalTag()
        viewModel.toggleLocalTag(7L)
        viewModel.savePendingShare()

        assertTrue(viewModel.uiState.value.isCreatingTag)
        assertFalse(viewModel.uiState.value.isTagSelectionLocked)
        assertTrue(operations.saveCalls.isEmpty())
        assertEquals(setOf<Long>(), viewModel.uiState.value.selectedLocalTagIds)
        advanceUntilIdle()
        assertEquals(listOf("旅行"), operations.createTagCalls)

        creation.complete(CreateTagResult.Success(tagId = 9L))
        advanceUntilIdle()

        assertFalse(viewModel.uiState.value.isCreatingTag)
        assertEquals(setOf(9L), viewModel.uiState.value.selectedLocalTagIds)
        assertEquals("", viewModel.uiState.value.newTagName)

        viewModel.savePendingShare()
        advanceUntilIdle()
        assertEquals(listOf(url), operations.saveCalls)
        assertEquals(listOf(501L to 9L), operations.assignCalls)
    }

    @Test
    fun shareReceiverUiDisablesTagEditingAndSaveDuringCreationOrFrozenRetry() {
        val source = File("src/main/java/jp/mimac/urlsaver/ShareReceiverActivity.kt").readText()

        assertTrue(source.contains("val isTagEditingEnabled = !isTagSelectionLocked && !isCreatingTag"))
        assertTrue(source.contains("enabled = isTagEditingEnabled"))
        assertTrue(source.contains("enabled = !isSaving && !isCreatingTag"))
        assertTrue(source.contains("タグを作成しています。完了後に保存できます。"))
        assertTrue(source.contains("保存処理を開始したため、この操作が完了するまでタグ選択は変更できません。"))
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun repeatedSaveTapWhileOperationIsRunningDoesNotSubmitTwice() = runTest {
        val url = "https://example.com/one-submit"
        val operations = FakeShareReceiverOperations().apply {
            enqueueSave(url, SaveResult(ShareSaveResult.CREATED, entryId = 301L))
        }
        val viewModel = ShareReceiverViewModel(operations, SavedStateHandle())
        viewModel.initialize(
            ShareReceiverPayload.Pending(
                urls = listOf(url),
                isBatch = false,
                degradationNotice = null,
            ),
        )

        viewModel.savePendingShare()
        viewModel.savePendingShare()
        advanceUntilIdle()

        assertEquals(listOf(url), operations.saveCalls)
        assertFalse(viewModel.uiState.value.hasPendingShare)
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun sharedFailureSurvivesRecreationAndRetriesOnlySharedAssignment() = runTest {
        val url = "https://example.com/shared-retry"
        val handle = SavedStateHandle()
        val operations = FakeShareReceiverOperations().apply {
            eligibleSharedTags += 8L
            enqueueSave(url, SaveResult(ShareSaveResult.CREATED, entryId = 601L))
            enqueueAssign(601L, 7L, AssignTagResult.Success)
            enqueueAssign(601L, 8L, AssignTagResult.Failed)
        }
        val payload = ShareReceiverPayload.Pending(listOf(url), isBatch = false, degradationNotice = null)
        val first = ShareReceiverViewModel(operations, handle)
        first.initialize(payload)
        first.toggleLocalTag(7L)
        first.toggleSharedTag(8L)
        advanceUntilIdle()
        first.savePendingShare()
        advanceUntilIdle()
        assertEquals(1, first.uiState.value.pendingCount)
        assertEquals(setOf(8L), first.uiState.value.selectedSharedTagIds)
        first.toggleSharedTag(8L)
        advanceUntilIdle()
        assertEquals(setOf(8L), first.uiState.value.selectedSharedTagIds)

        val restored = ShareReceiverViewModel(operations, handle)
        restored.initialize(payload)
        assertEquals(setOf(8L), restored.uiState.value.selectedSharedTagIds)
        operations.enqueueAssign(601L, 8L, AssignTagResult.AlreadyAssigned)
        restored.savePendingShare()
        advanceUntilIdle()
        assertFalse(restored.uiState.value.hasPendingShare)
        assertEquals(listOf(url), operations.saveCalls)
        assertEquals(listOf(601L to 7L, 601L to 8L, 601L to 8L), operations.assignCalls)
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun sharedSelectionRejectsIneligibleTagsAndRechecksPermissionOnRetry() = runTest {
        val url = "https://example.com/permission"
        val operations = FakeShareReceiverOperations().apply {
            enqueueSave(url, SaveResult(ShareSaveResult.CREATED, entryId = 602L))
        }
        val viewModel = ShareReceiverViewModel(operations, SavedStateHandle())
        viewModel.initialize(ShareReceiverPayload.Pending(listOf(url), isBatch = false, degradationNotice = null))
        viewModel.toggleSharedTag(9L)
        advanceUntilIdle()
        assertTrue(viewModel.uiState.value.selectedSharedTagIds.isEmpty())
        assertNotNull(viewModel.uiState.value.tagCreateError)
        operations.eligibleSharedTags += 9L
        viewModel.toggleSharedTag(9L)
        advanceUntilIdle()
        operations.eligibleSharedTags.clear()
        viewModel.savePendingShare()
        advanceUntilIdle()
        assertTrue(operations.assignCalls.isEmpty())
        assertEquals(1, viewModel.uiState.value.pendingCount)
        operations.eligibleSharedTags += 9L
        operations.enqueueAssign(602L, 9L, AssignTagResult.Success)
        viewModel.savePendingShare()
        advanceUntilIdle()
        assertEquals(listOf(url), operations.saveCalls)
        assertEquals(listOf(602L to 9L), operations.assignCalls)
        assertFalse(viewModel.uiState.value.hasPendingShare)
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun localFailureDoesNotRepeatSuccessfulSharedAssignment() = runTest {
        val url = "https://example.com/local-retry"
        val operations = FakeShareReceiverOperations().apply {
            eligibleSharedTags += 9L
            enqueueSave(url, SaveResult(ShareSaveResult.DUPLICATE_ACTIVE, entryId = 603L))
            enqueueAssign(603L, 7L, AssignTagResult.Failed)
            enqueueAssign(603L, 9L, AssignTagResult.Success)
        }
        val viewModel = ShareReceiverViewModel(operations, SavedStateHandle())
        viewModel.initialize(ShareReceiverPayload.Pending(listOf(url), isBatch = false, degradationNotice = null))
        viewModel.toggleLocalTag(7L)
        viewModel.toggleSharedTag(9L)
        advanceUntilIdle()
        viewModel.savePendingShare()
        advanceUntilIdle()
        operations.enqueueAssign(603L, 7L, AssignTagResult.Success)
        viewModel.savePendingShare()
        advanceUntilIdle()
        assertEquals(listOf(603L to 7L, 603L to 9L, 603L to 7L), operations.assignCalls)
        assertEquals(listOf(url), operations.saveCalls)
        assertFalse(viewModel.uiState.value.hasPendingShare)
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun cancellationAfterLocalAssignmentPreservesSavedURLAndOnlyPendingSharedTag() = runTest {
        val url = "https://example.com/cancel-shared"
        val handle = SavedStateHandle()
        val operations = FakeShareReceiverOperations().apply {
            eligibleSharedTags += 9L
            enqueueSave(url, SaveResult(ShareSaveResult.CREATED, entryId = 604L))
            enqueueAssign(604L, 7L, AssignTagResult.Success)
            cancelledAssignments += 604L to 9L
        }
        val payload = ShareReceiverPayload.Pending(listOf(url), isBatch = false, degradationNotice = null)
        val first = ShareReceiverViewModel(operations, handle)
        first.initialize(payload)
        first.toggleLocalTag(7L)
        first.toggleSharedTag(9L)
        advanceUntilIdle()
        first.savePendingShare()
        advanceUntilIdle()
        assertEquals(1, first.uiState.value.pendingCount)
        val restored = ShareReceiverViewModel(operations, handle)
        restored.initialize(payload)
        operations.cancelledAssignments.clear()
        operations.enqueueAssign(604L, 9L, AssignTagResult.Success)
        restored.savePendingShare()
        advanceUntilIdle()
        assertFalse(restored.uiState.value.hasPendingShare)
        assertEquals(listOf(url), operations.saveCalls)
        assertEquals(listOf(604L to 7L, 604L to 9L, 604L to 9L), operations.assignCalls)
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun saveWaitsForSelectionPermissionCheckAndDiscardDoesNotResurrectSelection() = runTest {
        val operations = FakeShareReceiverOperations()
        val permission = CompletableDeferred<Boolean>()
        operations.permissionCheck = permission
        val viewModel = ShareReceiverViewModel(operations, SavedStateHandle())
        viewModel.initialize(ShareReceiverPayload.Pending(listOf("https://example.com/check"), isBatch = false, degradationNotice = null))
        viewModel.toggleSharedTag(9L)
        viewModel.savePendingShare()
        advanceUntilIdle()
        assertTrue(viewModel.uiState.value.isCheckingSharedTag)
        assertTrue(operations.saveCalls.isEmpty())
        viewModel.discard()
        permission.complete(true)
        advanceUntilIdle()
        assertTrue(viewModel.uiState.value.selectedSharedTagIds.isEmpty())
        assertFalse(viewModel.uiState.value.hasPendingShare)
        assertFalse(viewModel.uiState.value.isCheckingSharedTag)
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun quickMemoSavesOneLineForSingleCreatedURLAndPreseedsSharedMemo() = runTest {
        val url = "https://example.com/quick-memo"
        val operations = FakeShareReceiverOperations().apply {
            enqueueSave(url, SaveResult(ShareSaveResult.CREATED, entryId = 701L))
        }
        val viewModel = ShareReceiverViewModel(operations, SavedStateHandle())
        viewModel.initialize(
            ShareReceiverPayload.Pending(
                urls = listOf(url),
                isBatch = false,
                memo = "共有元の説明テキスト",
                degradationNotice = null,
            ),
        )

        viewModel.savePendingShare()
        advanceUntilIdle()

        val stateAfterSave = viewModel.uiState.value
        assertTrue(stateAfterSave.showQuickMemo)
        assertEquals("共有元の説明テキスト", stateAfterSave.quickMemo)
        assertTrue(operations.saveMemoCalls.isEmpty())

        viewModel.updateQuickMemo("共有元の説明テキスト あとで読む")
        viewModel.saveQuickMemo()
        advanceUntilIdle()

        assertEquals(listOf(701L to "共有元の説明テキスト あとで読む"), operations.saveMemoCalls)
        val savedState = viewModel.uiState.value
        assertTrue(savedState.quickMemoSaved)
        assertFalse(savedState.showQuickMemo)
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun quickMemoSkippedForDuplicateBatchAndEmptyMemo() = runTest {
        val duplicateURL = "https://example.com/duplicate"
        val operations = FakeShareReceiverOperations().apply {
            enqueueSave(duplicateURL, SaveResult(ShareSaveResult.DUPLICATE_ACTIVE, entryId = 801L))
        }
        val duplicateViewModel = ShareReceiverViewModel(operations, SavedStateHandle())
        duplicateViewModel.initialize(
            ShareReceiverPayload.Pending(listOf(duplicateURL), isBatch = false, degradationNotice = null),
        )
        duplicateViewModel.savePendingShare()
        advanceUntilIdle()
        assertFalse(duplicateViewModel.uiState.value.showQuickMemo)

        val firstURL = "https://example.com/batch-first"
        val secondURL = "https://example.com/batch-second"
        val batchOperations = FakeShareReceiverOperations().apply {
            enqueueSave(firstURL, SaveResult(ShareSaveResult.CREATED, entryId = 802L))
            enqueueSave(secondURL, SaveResult(ShareSaveResult.CREATED, entryId = 803L))
        }
        val batchViewModel = ShareReceiverViewModel(batchOperations, SavedStateHandle())
        batchViewModel.initialize(
            ShareReceiverPayload.Pending(
                urls = listOf(firstURL, secondURL),
                isBatch = true,
                memo = "共有メモ",
                degradationNotice = null,
            ),
        )
        batchViewModel.updateQuickMemo("バッチではメモ欄を出さない")
        batchViewModel.savePendingShare()
        advanceUntilIdle()
        assertFalse(batchViewModel.uiState.value.showQuickMemo)
        assertTrue(batchOperations.saveMemoCalls.isEmpty())

        val plainURL = "https://example.com/plain"
        val plainOperations = FakeShareReceiverOperations().apply {
            enqueueSave(plainURL, SaveResult(ShareSaveResult.CREATED, entryId = 804L))
        }
        val plainViewModel = ShareReceiverViewModel(plainOperations, SavedStateHandle())
        plainViewModel.initialize(
            ShareReceiverPayload.Pending(listOf(plainURL), isBatch = false, degradationNotice = null),
        )
        plainViewModel.savePendingShare()
        advanceUntilIdle()
        assertFalse(plainViewModel.uiState.value.showQuickMemo)
        assertTrue(plainOperations.saveMemoCalls.isEmpty())
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun quickMemoFailureKeepsInputAndSurvivesRecreation() = runTest {
        val url = "https://example.com/quick-memo-retry"
        val handle = SavedStateHandle()
        val operations = FakeShareReceiverOperations().apply {
            enqueueSave(url, SaveResult(ShareSaveResult.CREATED, entryId = 901L))
        }
        val payload = ShareReceiverPayload.Pending(
            urls = listOf(url),
            isBatch = false,
            memo = "最初のメモ",
            degradationNotice = null,
        )
        val viewModel = ShareReceiverViewModel(operations, handle)
        viewModel.initialize(payload)
        viewModel.savePendingShare()
        advanceUntilIdle()
        viewModel.updateQuickMemo("修正版メモ")
        operations.enqueueMemoResult(SaveMemoResult(success = false))
        viewModel.saveQuickMemo()
        advanceUntilIdle()

        val failedState = viewModel.uiState.value
        assertTrue(failedState.showQuickMemo)
        assertFalse(failedState.quickMemoSaved)
        assertNotNull(failedState.quickMemoSaveError)
        assertEquals("修正版メモ", failedState.quickMemo)

        val restored = ShareReceiverViewModel(operations, handle)
        restored.initialize(payload)
        val restoredState = restored.uiState.value
        assertTrue(restoredState.showQuickMemo)
        assertEquals("修正版メモ", restoredState.quickMemo)
        assertFalse(restoredState.quickMemoSaved)

        restored.saveQuickMemo()
        advanceUntilIdle()
        assertEquals(listOf(901L to "修正版メモ", 901L to "修正版メモ"), operations.saveMemoCalls)
        assertTrue(restored.uiState.value.quickMemoSaved)
        assertFalse(restored.uiState.value.showQuickMemo)
    }

    @Test
    @OptIn(ExperimentalCoroutinesApi::class)
    fun quickMemoOversizeInputIsRejectedByLengthGuard() = runTest {
        val url = "https://example.com/quick-memo-too-long"
        val operations = FakeShareReceiverOperations().apply {
            enqueueSave(url, SaveResult(ShareSaveResult.CREATED, entryId = 1001L))
        }
        val viewModel = ShareReceiverViewModel(operations, SavedStateHandle())
        viewModel.initialize(
            ShareReceiverPayload.Pending(
                urls = listOf(url),
                isBatch = false,
                memo = "共有メモ",
                degradationNotice = null,
            ),
        )
        viewModel.savePendingShare()
        advanceUntilIdle()

        viewModel.updateQuickMemo("あ".repeat(2001))
        viewModel.saveQuickMemo()
        advanceUntilIdle()

        assertTrue(operations.saveMemoCalls.isEmpty())
        assertTrue(viewModel.uiState.value.showQuickMemo)
        assertFalse(viewModel.uiState.value.quickMemoSaved)
    }

    @Test
    fun shareReceiverResultContentExposesQuickMemoWidgets() {
        val source = File("src/main/java/jp/mimac/urlsaver/ShareReceiverActivity.kt").readText()

        assertTrue(source.contains("showQuickMemo = receiverState.showQuickMemo"))
        assertTrue(source.contains("onMemoChange = viewModel::updateQuickMemo"))
        assertTrue(source.contains("onSaveMemo = viewModel::saveQuickMemo"))
        assertTrue(source.contains("share_receiver_quick_memo_input"))
        assertTrue(source.contains("share_receiver_quick_memo_save"))
        assertTrue(source.contains("メモを保存しました"))
        assertTrue(source.contains("保存しないで完了することもできます"))
    }

    private class FakeShareReceiverOperations : ShareReceiverOperations {
        private val saveResults = mutableMapOf<String, MutableList<SaveResult>>()
        private val assignResults = mutableMapOf<Pair<Long, Long>, MutableList<AssignTagResult>>()
        val eligibleSharedTags = mutableSetOf<Long>()
        val cancelledAssignments = mutableSetOf<Pair<Long, Long>>()
        var permissionCheck: CompletableDeferred<Boolean>? = null
        override suspend fun canAssignSharedTag(tagId: Long) = permissionCheck?.await() ?: (tagId in eligibleSharedTags)
        val saveCalls = mutableListOf<String>()
        val assignCalls = mutableListOf<Pair<Long, Long>>()
        val createTagCalls = mutableListOf<String>()
        val saveMemoCalls = mutableListOf<Pair<Long, String>>()
        val saveMemoResults = mutableListOf<SaveMemoResult>()
        var createTagResult: CompletableDeferred<CreateTagResult>? = null

        fun enqueueSave(url: String, result: SaveResult) {
            saveResults.getOrPut(url) { mutableListOf() } += result
        }

        fun enqueueAssign(entryId: Long, tagId: Long, result: AssignTagResult) {
            assignResults.getOrPut(entryId to tagId) { mutableListOf() } += result
        }

        override suspend fun saveURL(url: String, memo: String?): SaveResult {
            saveCalls += url
            return saveResults[url]?.removeFirstOrNull() ?: SaveResult(ShareSaveResult.SAVE_FAILED)
        }

        override suspend fun assignTag(entryId: Long, tagId: Long): AssignTagResult {
            assignCalls += entryId to tagId
            if ((entryId to tagId) in cancelledAssignments) throw CancellationException("test interrupted assignment")
            return assignResults[entryId to tagId]?.removeFirstOrNull() ?: AssignTagResult.Failed
        }

        override suspend fun createLocalTag(name: String): CreateTagResult {
            createTagCalls += name
            return createTagResult?.await() ?: CreateTagResult.Failed
        }

        override suspend fun findLocalTagIdByName(name: String): Long? = null

        override suspend fun saveMemo(entryId: Long, rawMemo: String): SaveMemoResult {
            saveMemoCalls += entryId to rawMemo
            return saveMemoResults.removeFirstOrNull() ?: SaveMemoResult(success = true)
        }

        fun enqueueMemoResult(result: SaveMemoResult) {
            saveMemoResults += result
        }
    }
}
