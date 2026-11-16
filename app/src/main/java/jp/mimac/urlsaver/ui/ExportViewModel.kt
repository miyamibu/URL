package jp.mimac.urlsaver.ui

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import jp.mimac.urlsaver.data.BackupRepository
import jp.mimac.urlsaver.data.BackupRestoreResult
import jp.mimac.urlsaver.data.ChatGptExportException
import jp.mimac.urlsaver.data.ChatGptExportFailureReason
import jp.mimac.urlsaver.data.ChatGptExportFormat
import jp.mimac.urlsaver.data.ChatGptExportPreview
import jp.mimac.urlsaver.data.ExportRecordStateFilter
import jp.mimac.urlsaver.data.ExportRepository
import jp.mimac.urlsaver.data.ExportRequest
import jp.mimac.urlsaver.data.ExportScope
import jp.mimac.urlsaver.data.ExportTagOption
import jp.mimac.urlsaver.data.ExportOutputFormat
import jp.mimac.urlsaver.data.PreparedExportArchive
import jp.mimac.urlsaver.domain.ServiceType
import jp.mimac.urlsaver.domain.SharedTagScope
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.Job
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch
import java.time.LocalDate

data class ExportUiState(
    val scope: ExportScope = ExportScope.ALL,
    val selectedTagIds: Set<Long> = emptySet(),
    val recordStateFilter: ExportRecordStateFilter = ExportRecordStateFilter.BOTH,
    val serviceType: ServiceType? = null,
    val onlyWithMemo: Boolean = false,
    val dateFromInput: String = "",
    val dateToInput: String = "",
)

enum class AiPromptPreset(val label: String) {
    SUMMARIZE("標準（要約と整理）"),
    COMPARE("比較（複数URLの比較表）"),
    PLAN("計画（保存URL群から行動計画）"),
}

/**
 * 項目A: バックアップ／復元のUI状態。
 * バックアップは個人データを丸ごと含むため、文言は常に [BackupRepository.BACKUP_PERSONAL_DATA_WARNING]
 * を使う（UI側で独自の言い換えをしない）。
 */
data class BackupUiState(
    val isPreparingBackup: Boolean = false,
    val isRestoring: Boolean = false,
    val preparedBackupArchive: PreparedExportArchive? = null,
    val backupError: String? = null,
    val backupSuccessMessage: String? = null,
    val lastRestoreResult: BackupRestoreResult? = null,
) {
    val isBackupBusy: Boolean
        get() = isPreparingBackup || isRestoring || preparedBackupArchive != null
}

data class ChatGptExportUiState(
    val selectedTagIds: Set<Long> = emptySet(),
    val preview: ChatGptExportPreview? = null,
    val isPreviewLoading: Boolean = false,
    val previewError: String? = null,
    val preparedArchive: PreparedExportArchive? = null,
    val isArchivePreparing: Boolean = false,
    val archiveError: String? = null,
    val archiveSuccessMessage: String? = null,
    val selectedPreset: AiPromptPreset = AiPromptPreset.SUMMARIZE,
    // 項目7: アーカイブ除外トグル（既定false=現行どおり自動除外）
    val includeArchived: Boolean = false,
    // 項目7: プレビューで個別チェックを外した項目の publicSafeId
    val excludedPublicIds: Set<String> = emptySet(),
    // 項目4: 書き出し形式スイッチ（既定ZIP=現行どおり）
    val selectedFormat: ChatGptExportFormat = ChatGptExportFormat.ZIP,
)

class ExportViewModel(
    private val exportRepository: ExportRepository,
    private val backupRepository: BackupRepository? = null,
) : ViewModel() {

    private val uiStateFlow = MutableStateFlow(ExportUiState())
    val uiState: StateFlow<ExportUiState> = uiStateFlow.asStateFlow()

    private val availableTagsFlow = MutableStateFlow<List<ExportTagOption>>(emptyList())
    val availableTags: StateFlow<List<ExportTagOption>> = availableTagsFlow.asStateFlow()

    private val availableChatGptTagsFlow = MutableStateFlow<List<ExportTagOption>>(emptyList())
    val availableChatGptTags: StateFlow<List<ExportTagOption>> = availableChatGptTagsFlow.asStateFlow()

    private val chatGptUiStateFlow = MutableStateFlow(ChatGptExportUiState())
    val chatGptUiState: StateFlow<ChatGptExportUiState> = chatGptUiStateFlow.asStateFlow()

    private val backupUiStateFlow = MutableStateFlow(BackupUiState())
    val backupUiState: StateFlow<BackupUiState> = backupUiStateFlow.asStateFlow()

    private var backupPrepareJob: Job? = null

    private var chatGptPreviewJob: Job? = null
    private var chatGptPrepareJob: Job? = null
    private var chatGptPreviewGeneration: Long = 0L
    private var chatGptPrepareGeneration: Long = 0L
    private val standardPreparedArchives = mutableSetOf<PreparedExportArchive>()

    init {
        viewModelScope.launch {
            exportRepository.observeAvailableTags().collectLatest { tags ->
                availableTagsFlow.value = tags
                removeUnavailableSelectedTags(tags)
                val localTags = tags.filter { tag -> tag.scope == SharedTagScope.LOCAL_ONLY }
                availableChatGptTagsFlow.value = localTags
                removeUnavailableChatGptTags(localTags)
            }
        }
    }

    fun selectScope(scope: ExportScope) {
        uiStateFlow.value = uiStateFlow.value.copy(
            scope = scope,
            selectedTagIds = when (scope) {
                ExportScope.ALL, ExportScope.SHARED_TAGS_ONLY -> emptySet()
                ExportScope.SINGLE_TAG -> uiStateFlow.value.selectedTagIds.take(1).toSet()
                ExportScope.MULTIPLE_TAGS -> uiStateFlow.value.selectedTagIds
            },
        )
    }

    fun toggleTagSelection(tagId: Long) {
        val current = uiStateFlow.value
        val next = when (current.scope) {
            ExportScope.SINGLE_TAG -> {
                if (tagId in current.selectedTagIds) emptySet() else setOf(tagId)
            }
            ExportScope.MULTIPLE_TAGS -> {
                current.selectedTagIds.toMutableSet().apply {
                    if (!add(tagId)) remove(tagId)
                }
            }
            ExportScope.ALL, ExportScope.SHARED_TAGS_ONLY -> current.selectedTagIds
        }
        uiStateFlow.value = current.copy(selectedTagIds = next)
    }

    fun selectRecordStateFilter(filter: ExportRecordStateFilter) {
        uiStateFlow.value = uiStateFlow.value.copy(recordStateFilter = filter)
    }

    fun selectServiceType(serviceType: ServiceType?) {
        uiStateFlow.value = uiStateFlow.value.copy(serviceType = serviceType)
    }

    fun setOnlyWithMemo(enabled: Boolean) {
        uiStateFlow.value = uiStateFlow.value.copy(onlyWithMemo = enabled)
    }

    fun setDateFromInput(value: String) {
        uiStateFlow.value = uiStateFlow.value.copy(dateFromInput = value)
    }

    fun setDateToInput(value: String) {
        uiStateFlow.value = uiStateFlow.value.copy(dateToInput = value)
    }

    suspend fun prepareExport(outputFormat: ExportOutputFormat): Result<PreparedExportArchive> {
        return try {
            val archive = exportRepository.prepareExport(
                ExportRequest(
                    scope = uiStateFlow.value.scope,
                    selectedTagIds = uiStateFlow.value.selectedTagIds,
                    recordStateFilter = uiStateFlow.value.recordStateFilter,
                    serviceType = uiStateFlow.value.serviceType,
                    onlyWithMemo = uiStateFlow.value.onlyWithMemo,
                    dateFrom = parseDate(uiStateFlow.value.dateFromInput),
                    dateTo = parseDate(uiStateFlow.value.dateToInput),
                    outputFormat = outputFormat,
                ),
            )
            try {
                currentCoroutineContext().ensureActive()
            } catch (cancellation: CancellationException) {
                exportRepository.releasePreparedArchive(archive)
                throw cancellation
            }
            standardPreparedArchives += archive
            Result.success(archive)
        } catch (cancellation: CancellationException) {
            throw cancellation
        } catch (error: Exception) {
            Result.failure(error)
        }
    }

    fun releaseStandardPreparedArchive(archive: PreparedExportArchive) {
        standardPreparedArchives.remove(archive)
        exportRepository.releasePreparedArchive(archive)
    }

    fun releaseAllStandardPreparedArchives() {
        standardPreparedArchives.toList().forEach(::releaseStandardPreparedArchive)
    }

    /**
     * 項目A: バックアップZIPを準備する。個人データ警告の表示はUI側の責務。
     * 成功したら [releasePreparedBackupArchive] が呼ばれるまで準備済みアーカイブを保持する。
     */
    fun requestBackup() {
        val repository = backupRepository ?: return
        if (backupUiStateFlow.value.isBackupBusy) return
        backupPrepareJob?.cancel()
        backupUiStateFlow.value = backupUiStateFlow.value.copy(
            isPreparingBackup = true,
            backupError = null,
            backupSuccessMessage = null,
            preparedBackupArchive = null,
        )
        backupPrepareJob = viewModelScope.launch {
            try {
                val archive = repository.prepareBackup()
                backupUiStateFlow.value = backupUiStateFlow.value.copy(
                    isPreparingBackup = false,
                    preparedBackupArchive = archive,
                )
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (error: Exception) {
                backupUiStateFlow.value = backupUiStateFlow.value.copy(
                    isPreparingBackup = false,
                    preparedBackupArchive = null,
                    backupError = error.message ?: BACKUP_PREPARE_FAILED_MESSAGE,
                )
            }
        }
    }

    /** 項目A: 準備済みバックアップアーカイブを破棄する（保存完了・キャンセル・画面破棄の全経路で呼ぶ）。 */
    fun releasePreparedBackupArchive(archive: PreparedExportArchive) {
        backupRepository ?: return
        if (backupUiStateFlow.value.preparedBackupArchive == archive) {
            backupUiStateFlow.value = backupUiStateFlow.value.copy(
                preparedBackupArchive = null,
                isPreparingBackup = false,
            )
        }
        backupRepository.releasePreparedArchive(archive)
    }

    /** 項目A: 準備済みバックアップの保存が完了したときの成功文言。 */
    fun markBackupSaved(archive: PreparedExportArchive) {
        backupUiStateFlow.value = backupUiStateFlow.value.copy(
            backupSuccessMessage = "${archive.fileName} を保存しました",
            backupError = null,
        )
        releasePreparedBackupArchive(archive)
    }

    /** 項目A: バックアップファイルから現在のデータへマージ復元する。 */
    fun restoreBackup(input: java.io.InputStream, onFinished: () -> Unit = {}) {
        val repository = backupRepository ?: return
        if (backupUiStateFlow.value.isBackupBusy) return
        backupPrepareJob?.cancel()
        backupUiStateFlow.value = backupUiStateFlow.value.copy(
            isRestoring = true,
            backupError = null,
            backupSuccessMessage = null,
        )
        viewModelScope.launch {
            try {
                val result = repository.restoreBackup(input)
                backupUiStateFlow.value = backupUiStateFlow.value.copy(
                    isRestoring = false,
                    lastRestoreResult = result,
                )
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (error: Exception) {
                backupUiStateFlow.value = backupUiStateFlow.value.copy(
                    isRestoring = false,
                    backupError = error.message ?: BACKUP_RESTORE_FAILED_MESSAGE,
                )
            } finally {
                onFinished()
            }
        }
    }

    /** 項目A: 復元結果の文言（追加／更新／スキップ／失敗）。表示はUI側でこの文字列を使う。 */
    fun backupRestoreResultMessage(result: BackupRestoreResult): String =
        "復元しました：追加${result.added}件・更新${result.merged}件・スキップ${result.skipped}件・失敗${result.failed}件"

    fun clearBackupMessages() {
        backupUiStateFlow.value = backupUiStateFlow.value.copy(
            backupError = null,
            backupSuccessMessage = null,
        )
    }

    fun toggleChatGptTagSelection(tagId: Long) {
        invalidatePreparedChatGptArchive()
        val selectedTagIds = chatGptUiStateFlow.value.selectedTagIds.toMutableSet().apply {
            if (!add(tagId)) remove(tagId)
        }.toSet()
        chatGptUiStateFlow.value = chatGptUiStateFlow.value.copy(selectedTagIds = selectedTagIds)
        refreshChatGptPreview()
    }

    fun selectChatGptPreset(preset: AiPromptPreset) {
        chatGptUiStateFlow.value = chatGptUiStateFlow.value.copy(selectedPreset = preset)
    }

    /**
     * 項目4: 書き出し形式スイッチ。切り替えで準備済みアーカイブを無効化する。
     * 形式はアーカイブのレンダリング方法であり、対象集合（タグ選択・プレビュー・
     * チェック外し）には影響しないためプレビューは作り直さない。
     * FULL_COPY は件数・文字数しきい値を満たす場合のみ選択できる。
     */
    fun selectChatGptFormat(format: ChatGptExportFormat) {
        if (!isChatGptFullCopyAvailable() && format == ChatGptExportFormat.FULL_COPY) {
            chatGptUiStateFlow.value = chatGptUiStateFlow.value.copy(
                archiveError = CHATGPT_FULL_COPY_UNAVAILABLE_MESSAGE,
                archiveSuccessMessage = null,
            )
            return
        }
        if (chatGptUiStateFlow.value.selectedFormat == format) return
        invalidatePreparedChatGptArchive()
        // invalidate後の最新状態を読み直してから形式を置く（prepareの再開を許す）
        chatGptUiStateFlow.value = chatGptUiStateFlow.value.copy(selectedFormat = format)
    }

    /**
     * 項目4: FULL_COPY（全文コピー）の選択可否。
     * 対象20件以下 かつ 推定30,000字以下（=1回の貼り付けで扱いやすい分量）のときのみ許可する。
     */
    fun isChatGptFullCopyAvailable(): Boolean {
        val preview = chatGptUiStateFlow.value.preview ?: return false
        val included = preview.entries
            .filter { entry -> entry.publicSafeId !in chatGptUiStateFlow.value.excludedPublicIds }
        return included.size <= CHATGPT_FULL_COPY_MAX_ENTRIES &&
            included.sumOf { entry -> entry.archiveEntryJson.length } <= CHATGPT_FULL_COPY_MAX_CHARS
    }

    /**
     * 項目4: 全文コピー完了のフィードバック。準備済みアーカイブの無効化は
     * 呼び出し元（releasePreparedChatGptArchive）が行うため、ここでは成功メッセージのみ置く。
     */
    fun markChatGptFullCopyCompleted(entryCount: Int) {
        chatGptUiStateFlow.value = chatGptUiStateFlow.value.copy(
            archiveSuccessMessage = "${entryCount}件の全文をクリップボードにコピーしました",
            archiveError = null,
        )
    }

    /**
     * 項目7: アーカイブ除外トグル。切り替えでプレビューを作り直す。
     */
    fun setChatGptIncludeArchived(include: Boolean) {
        if (chatGptUiStateFlow.value.includeArchived == include) return
        invalidatePreparedChatGptArchive()
        chatGptUiStateFlow.value = chatGptUiStateFlow.value.copy(includeArchived = include)
        refreshChatGptPreview()
    }

    /**
     * 項目7: プレビューでの個別チェック外し/復帰。アーカイブの作り直しは不要だが
     * 送信時の対象整合のため準備済みアーカイブを無効化する。
     */
    fun toggleChatGptEntryExclusion(publicSafeId: String) {
        invalidatePreparedChatGptArchive()
        val current = chatGptUiStateFlow.value
        val next = current.excludedPublicIds.toMutableSet().apply {
            if (!add(publicSafeId)) remove(publicSafeId)
        }.toSet()
        chatGptUiStateFlow.value = current.copy(excludedPublicIds = next)
    }

    fun retryChatGptPreview() {
        invalidatePreparedChatGptArchive()
        refreshChatGptPreview()
    }

    fun requestChatGptSend(
        displayedTagIds: Set<Long>,
        displayedSnapshotToken: String,
        displayedTargetCount: Int,
        displayedExcludedCount: Int = 0,
        displayedFormat: ChatGptExportFormat = ChatGptExportFormat.ZIP,
    ) {
        val current = chatGptUiStateFlow.value
        if (current.isPreviewLoading || current.isArchivePreparing) return
        val preview = current.preview
        if (preview == null || preview.entries.isEmpty()) {
            current.preparedArchive?.let(exportRepository::releasePreparedArchive)
            chatGptUiStateFlow.value = current.copy(
                preparedArchive = null,
                isArchivePreparing = false,
                archiveError = CHATGPT_SEND_REQUIRES_CURRENT_PREVIEW_MESSAGE,
                archiveSuccessMessage = null,
            )
            return
        }
        val effectiveTargetCount = preview.entries.count { it.publicSafeId !in current.excludedPublicIds }
        if (
            current.selectedTagIds.isEmpty() ||
            effectiveTargetCount <= 0 ||
            current.selectedTagIds != displayedTagIds ||
            preview.snapshotToken != displayedSnapshotToken ||
            effectiveTargetCount != displayedTargetCount ||
            current.excludedPublicIds.size != displayedExcludedCount ||
            current.selectedFormat != displayedFormat
        ) {
            current.preparedArchive?.let(exportRepository::releasePreparedArchive)
            chatGptUiStateFlow.value = current.copy(
                preparedArchive = null,
                isArchivePreparing = false,
                archiveError = CHATGPT_SEND_REQUIRES_CURRENT_PREVIEW_MESSAGE,
                archiveSuccessMessage = null,
            )
            return
        }

        chatGptPrepareJob?.cancel()
        current.preparedArchive?.let(exportRepository::releasePreparedArchive)
        chatGptPrepareGeneration += 1L
        val request = ChatGptPrepareRequest(
            selectedTagIds = current.selectedTagIds,
            snapshotToken = preview.snapshotToken,
            generationId = chatGptPrepareGeneration,
            includeArchived = current.includeArchived,
            excludedPublicIds = current.excludedPublicIds,
            outputFormat = current.selectedFormat,
        )
        chatGptUiStateFlow.value = current.copy(
            preparedArchive = null,
            isArchivePreparing = true,
            archiveError = null,
            archiveSuccessMessage = null,
        )
        val includeArchived = current.includeArchived
        val excludedPublicIds = current.excludedPublicIds
        val prepareJob = viewModelScope.launch(start = CoroutineStart.LAZY) {
            val runningJob = coroutineContext.job
            try {
                val archive = exportRepository.prepareChatGptExport(
                    selectedTagIds = request.selectedTagIds,
                    expectedSnapshotToken = request.snapshotToken,
                    includeArchived = includeArchived,
                    excludedPublicIds = excludedPublicIds,
                    outputFormat = request.outputFormat,
                )
                if (isCurrentChatGptRequest(request, runningJob)) {
                    chatGptPrepareJob = null
                    chatGptUiStateFlow.value = chatGptUiStateFlow.value.copy(
                        preparedArchive = archive,
                        isArchivePreparing = false,
                        archiveError = null,
                        archiveSuccessMessage =
                            "${archive.entryCount}件の${request.outputFormat.displayName}形式の書き出しを作成しました",
                    )
                } else {
                    exportRepository.releasePreparedArchive(archive)
                }
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (error: ChatGptExportException) {
                if (isCurrentChatGptRequest(request, runningJob)) {
                    chatGptPrepareJob = null
                    if (error.reason == ChatGptExportFailureReason.SNAPSHOT_CHANGED) {
                        refreshChatGptPreview(
                            preservedArchiveError = error.userMessage,
                            cancelPreparation = false,
                        )
                    } else {
                        chatGptUiStateFlow.value = chatGptUiStateFlow.value.copy(
                            preparedArchive = null,
                            isArchivePreparing = false,
                            archiveError = error.userMessage,
                            archiveSuccessMessage = null,
                        )
                    }
                }
            } catch (_: Exception) {
                if (isCurrentChatGptRequest(request, runningJob)) {
                    chatGptPrepareJob = null
                    chatGptUiStateFlow.value = chatGptUiStateFlow.value.copy(
                        preparedArchive = null,
                        isArchivePreparing = false,
                        archiveError = CHATGPT_PREPARE_FAILED_MESSAGE,
                        archiveSuccessMessage = null,
                    )
                }
            }
        }
        chatGptPrepareJob = prepareJob
        prepareJob.start()
    }

    private fun parseDate(input: String): LocalDate? {
        val trimmed = input.trim()
        if (trimmed.isEmpty()) return null
        return LocalDate.parse(trimmed)
    }

    private fun removeUnavailableSelectedTags(tags: List<ExportTagOption>) {
        val availableIds = tags.mapTo(mutableSetOf()) { it.id }
        val current = uiStateFlow.value
        val selected = current.selectedTagIds.intersect(availableIds)
        if (selected != current.selectedTagIds) {
            uiStateFlow.value = current.copy(selectedTagIds = selected)
        }
    }

    private fun removeUnavailableChatGptTags(tags: List<ExportTagOption>) {
        val availableIds = tags.mapTo(mutableSetOf()) { tag -> tag.id }
        val current = chatGptUiStateFlow.value
        val selected = current.selectedTagIds.intersect(availableIds)
        if (selected != current.selectedTagIds) {
            invalidatePreparedChatGptArchive()
            chatGptUiStateFlow.value = chatGptUiStateFlow.value.copy(selectedTagIds = selected)
            refreshChatGptPreview()
        }
    }

    private fun refreshChatGptPreview(
        preservedArchiveError: String? = null,
        cancelPreparation: Boolean = true,
    ) {
        chatGptPreviewJob?.cancel()
        chatGptPreviewGeneration += 1L
        val previewGeneration = chatGptPreviewGeneration
        if (cancelPreparation) {
            chatGptPrepareGeneration += 1L
            chatGptPrepareJob?.cancel()
            chatGptPrepareJob = null
        }
        val selectedTagIds = chatGptUiStateFlow.value.selectedTagIds
        if (selectedTagIds.isEmpty()) {
            chatGptUiStateFlow.value = ChatGptExportUiState()
            return
        }
        val includeArchived = chatGptUiStateFlow.value.includeArchived

        chatGptUiStateFlow.value = chatGptUiStateFlow.value.copy(
            preview = null,
            isPreviewLoading = true,
            previewError = null,
            preparedArchive = null,
            isArchivePreparing = false,
            archiveError = preservedArchiveError,
            archiveSuccessMessage = null,
        )
        chatGptPreviewJob = viewModelScope.launch {
            try {
                val preview = exportRepository.loadChatGptExportPreview(
                    selectedTagIds = selectedTagIds,
                    includeArchived = includeArchived,
                )
                if (
                    chatGptPreviewGeneration == previewGeneration &&
                    chatGptUiStateFlow.value.selectedTagIds == selectedTagIds &&
                    chatGptUiStateFlow.value.includeArchived == includeArchived
                ) {
                    chatGptUiStateFlow.value = chatGptUiStateFlow.value.copy(
                        preview = preview,
                        isPreviewLoading = false,
                        previewError = null,
                    )
                }
            } catch (cancellation: CancellationException) {
                throw cancellation
            } catch (_: Exception) {
                if (
                    chatGptPreviewGeneration == previewGeneration &&
                    chatGptUiStateFlow.value.selectedTagIds == selectedTagIds &&
                    chatGptUiStateFlow.value.includeArchived == includeArchived
                ) {
                    chatGptUiStateFlow.value = chatGptUiStateFlow.value.copy(
                        preview = null,
                        isPreviewLoading = false,
                        previewError = CHATGPT_PREVIEW_FAILED_MESSAGE,
                    )
                }
            }
        }
    }

    private fun invalidatePreparedChatGptArchive() {
        chatGptPrepareGeneration += 1L
        chatGptPrepareJob?.cancel()
        chatGptPrepareJob = null
        chatGptUiStateFlow.value.preparedArchive?.let(exportRepository::releasePreparedArchive)
        chatGptUiStateFlow.value = chatGptUiStateFlow.value.copy(
            preparedArchive = null,
            isArchivePreparing = false,
            archiveError = null,
            archiveSuccessMessage = null,
        )
    }

    fun releasePreparedChatGptArchive(archive: PreparedExportArchive) {
        if (chatGptUiStateFlow.value.preparedArchive == archive) {
            invalidatePreparedChatGptArchive()
        } else {
            exportRepository.releasePreparedArchive(archive)
        }
    }

    fun clearPreparedChatGptArchive() {
        invalidatePreparedChatGptArchive()
    }

    override fun onCleared() {
        chatGptPreviewGeneration += 1L
        chatGptPrepareGeneration += 1L
        chatGptPreviewJob?.cancel()
        chatGptPrepareJob?.cancel()
        chatGptPreviewJob = null
        chatGptPrepareJob = null
        chatGptUiStateFlow.value.preparedArchive?.let(exportRepository::releasePreparedArchive)
        // 項目A: 準備済みバックアップの一時ファイルも確実に破棄する。
        backupPrepareJob?.cancel()
        backupPrepareJob = null
        backupUiStateFlow.value.preparedBackupArchive?.let { archive ->
            backupUiStateFlow.value = backupUiStateFlow.value.copy(preparedBackupArchive = null)
            backupRepository?.releasePreparedArchive(archive)
        }
        releaseAllStandardPreparedArchives()
        super.onCleared()
    }

    private fun isCurrentChatGptRequest(request: ChatGptPrepareRequest, runningJob: Job): Boolean {
        val current = chatGptUiStateFlow.value
        return chatGptPrepareGeneration == request.generationId &&
            chatGptPrepareJob === runningJob &&
            current.isArchivePreparing &&
            current.selectedTagIds == request.selectedTagIds &&
            current.includeArchived == request.includeArchived &&
            current.excludedPublicIds == request.excludedPublicIds &&
            current.selectedFormat == request.outputFormat &&
            current.preview?.snapshotToken == request.snapshotToken
    }

    private data class ChatGptPrepareRequest(
        val selectedTagIds: Set<Long>,
        val snapshotToken: String,
        val generationId: Long,
        val includeArchived: Boolean = false,
        val excludedPublicIds: Set<String> = emptySet(),
        val outputFormat: ChatGptExportFormat = ChatGptExportFormat.ZIP,
    )

    private companion object {
        const val CHATGPT_PREVIEW_FAILED_MESSAGE =
            "対象URLを確認できませんでした。時間をおいてもう一度お試しください。"
        const val CHATGPT_SEND_REQUIRES_CURRENT_PREVIEW_MESSAGE =
            "対象が変わりました。表示された件数をもう一度確認してください。"
        const val CHATGPT_PREPARE_FAILED_MESSAGE =
            "ChatGPT用ZIPを作成できませんでした。もう一度お試しください。"
        // 項目4: FULL_COPY の選択しきい値（対象20件以下 かつ 推定30,000字以下）
        const val CHATGPT_FULL_COPY_MAX_ENTRIES = 20
        const val CHATGPT_FULL_COPY_MAX_CHARS = 30_000
        const val CHATGPT_FULL_COPY_UNAVAILABLE_MESSAGE =
            "全文コピーは件数が少ない場合（20件以下・推定30,000字以下）のみ使えます。ZIPまたは単一Markdownを選んでください。"
        const val BACKUP_PREPARE_FAILED_MESSAGE =
            "バックアップを作成できませんでした。もう一度お試しください。"
        const val BACKUP_RESTORE_FAILED_MESSAGE =
            "バックアップを復元できませんでした。"
    }
}
