package jp.mimac.urlsaver.ui

import android.content.ClipData
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.Label
import androidx.compose.material.icons.outlined.Archive
import androidx.compose.material.icons.outlined.Check
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.Description
import androidx.compose.material.icons.outlined.Folder
import androidx.compose.material.icons.outlined.IosShare
import androidx.compose.material.icons.outlined.Tag
import androidx.compose.material.icons.outlined.Today
import androidx.compose.material3.Button
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ElevatedCard
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedCard
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import jp.mimac.urlsaver.R
import jp.mimac.urlsaver.data.BackupRepository
import jp.mimac.urlsaver.data.ExportRecordStateFilter
import jp.mimac.urlsaver.data.PreparedExportArchive
import jp.mimac.urlsaver.data.ExportScope
import jp.mimac.urlsaver.data.ExportTagOption
import jp.mimac.urlsaver.data.ExportOutputFormat
import jp.mimac.urlsaver.data.ChatGptExportFormat
import jp.mimac.urlsaver.domain.ServiceType
import jp.mimac.urlsaver.domain.SharedTagScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.io.OutputStream
import java.time.LocalDate
import java.util.UUID

internal fun exportTodayDateInput(today: LocalDate = LocalDate.now()): String = today.toString()

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ExportScreen(
    viewModel: ExportViewModel,
    onBack: () -> Unit,
    showSharedTagExportPreset: Boolean,
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val availableTags by viewModel.availableTags.collectAsStateWithLifecycle()
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) {
        pruneCachedExportArchives(context)
    }

    var isExporting by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var successMessage by remember { mutableStateOf<String?>(null) }
    var selectedFormat by remember { mutableStateOf(ExportOutputFormat.ZIP) }
    var selectedDestination by remember { mutableStateOf(ExportDestination.SHARE_SHEET) }
    var pendingFileArchive by remember { mutableStateOf<PreparedExportArchive?>(null) }
    val backupUiState by viewModel.backupUiState.collectAsStateWithLifecycle()
    DisposableEffect(viewModel) {
        onDispose {
            pendingFileArchive?.let(viewModel::releaseStandardPreparedArchive)
            pendingFileArchive = null
            viewModel.releaseAllStandardPreparedArchives()
        }
    }
    val zipDocumentLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.CreateDocument("application/zip"),
    ) { uri: Uri? ->
        val archive = pendingFileArchive
        pendingFileArchive = null
        if (archive == null) return@rememberLauncherForActivityResult
        if (uri == null) {
            viewModel.releaseStandardPreparedArchive(archive)
            return@rememberLauncherForActivityResult
        }
        scope.launch {
            try {
                writeExportArchiveToUri(context, uri, archive)
                successMessage = "${archive.fileName} を保存しました"
            } catch (throwable: Exception) {
                error = throwable.message ?: "ファイルに保存できませんでした"
            } finally {
                viewModel.releaseStandardPreparedArchive(archive)
            }
        }
    }
    val jsonDocumentLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.CreateDocument("application/json"),
    ) { uri: Uri? ->
        val archive = pendingFileArchive
        pendingFileArchive = null
        if (archive == null) return@rememberLauncherForActivityResult
        if (uri == null) {
            viewModel.releaseStandardPreparedArchive(archive)
            return@rememberLauncherForActivityResult
        }
        scope.launch {
            try {
                writeExportArchiveToUri(context, uri, archive)
                successMessage = "${archive.fileName} を保存しました"
            } catch (throwable: Exception) {
                error = throwable.message ?: "ファイルに保存できませんでした"
            } finally {
                viewModel.releaseStandardPreparedArchive(archive)
            }
        }
    }
    // 項目A: バックアップ保存用SAFランチャー。準備済みバックアップはViewModelが保持する。
    val backupDocumentLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.CreateDocument(BackupRepository.BACKUP_MIME_TYPE),
    ) { uri: Uri? ->
        val archive = backupUiState.preparedBackupArchive
        if (uri == null) {
            archive?.let(viewModel::releasePreparedBackupArchive)
            return@rememberLauncherForActivityResult
        }
        val prepared = archive ?: return@rememberLauncherForActivityResult
        scope.launch {
            try {
                writeExportArchiveToUri(context, uri, prepared)
                viewModel.markBackupSaved(prepared)
            } catch (throwable: Exception) {
                viewModel.clearBackupMessages()
                error = throwable.message ?: "バックアップを保存できませんでした"
            }
        }
    }
    // 項目A: 復元用SAFランチャー（application/zip を選ばせる）。
    val backupRestoreLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument(),
    ) { uri: Uri? ->
        if (uri == null) return@rememberLauncherForActivityResult
        scope.launch {
            error = null
            successMessage = null
            // 復元はViewModelのスコープで走るため、ここでは開いたstreamの閉じ管理を
            // 復元完了後にまとめて行う（useで包むと復元前に閉じてしまう）。
            val input = withContext(Dispatchers.IO) {
                runCatching { context.contentResolver.openInputStream(uri) }.getOrNull()
            }
            if (input == null) {
                error = "バックアップファイルを開けませんでした"
                return@launch
            }
            viewModel.restoreBackup(input, onFinished = { input.close() })
        }
    }
    val selectedItems = remember(uiState, availableTags) {
        buildSelectedExportItems(uiState.scope, uiState.selectedTagIds, availableTags, uiState.serviceType)
    }
    // 項目A: バックアップ準備が整ったら保存先選択（SAF）を開く。ユーザーがキャンセルしたら破棄する。
    LaunchedEffect(backupUiState.preparedBackupArchive) {
        val archive = backupUiState.preparedBackupArchive ?: return@LaunchedEffect
        backupDocumentLauncher.launch(archive.fileName)
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.export_title),
                        style = MaterialTheme.typography.titleLarge,
                        fontWeight = FontWeight.Bold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = Color.Transparent,
                    scrolledContainerColor = Color.Transparent,
                ),
                windowInsets = WindowInsets(0.dp),
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Outlined.ArrowBack, contentDescription = stringResource(R.string.common_back))
                    }
                },
            )
        },
        containerColor = Color.Transparent,
    ) { paddingValues ->
        Box(
            modifier = Modifier
                .padding(paddingValues)
                .fillMaxSize(),
            contentAlignment = Alignment.TopCenter,
        ) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .widthIn(max = 560.dp)
                    .verticalScroll(rememberScrollState())
                    .padding(start = 18.dp, top = 0.dp, end = 18.dp, bottom = 8.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp),
            ) {
                ExportSectionLabel(stringResource(R.string.export_selected_section))
                ExportChipRow {
                    selectedItems.forEach { item ->
                        SelectedExportChip(label = item.label) {
                            when (item.kind) {
                                SelectedExportItemKind.SCOPE -> {
                                    viewModel.selectScope(ExportScope.ALL)
                                }
                                SelectedExportItemKind.SERVICE -> {
                                    viewModel.selectServiceType(null)
                                }
                                SelectedExportItemKind.TAG -> {
                                    item.tagId?.let(viewModel::toggleTagSelection)
                                    if (uiState.selectedTagIds.size <= 1) {
                                        viewModel.selectScope(ExportScope.ALL)
                                    }
                                }
                            }
                        }
                    }
                }

                ExportSectionLabel(stringResource(R.string.export_quick_pick))
                ExportChipRow {
                    ExportPresetTile(stringResource(R.string.export_preset_all), Icons.Outlined.Archive, uiState.scope == ExportScope.ALL && uiState.serviceType == null) {
                        viewModel.selectScope(ExportScope.ALL)
                        viewModel.selectServiceType(null)
                    }
                    if (shouldShowSharedTagExportPreset(showSharedTagExportPreset)) {
                        ExportPresetTile(stringResource(R.string.export_preset_shared_tags_only), Icons.Outlined.IosShare, uiState.scope == ExportScope.SHARED_TAGS_ONLY) {
                            viewModel.selectScope(ExportScope.SHARED_TAGS_ONLY)
                        }
                    }
                    ExportPresetTile(stringResource(R.string.export_preset_today), Icons.Outlined.Today, false) {
                        val today = exportTodayDateInput()
                        viewModel.setDateFromInput(today)
                        viewModel.setDateToInput(today)
                    }
                    servicePresetOrder.forEach { serviceType ->
                        ExportPresetTile(serviceType.displayName, Icons.AutoMirrored.Outlined.Label, uiState.serviceType == serviceType) {
                            viewModel.selectScope(ExportScope.ALL)
                            viewModel.selectServiceType(serviceType)
                        }
                    }
                }

                ExportSectionLabel(stringResource(R.string.export_tag_pick))
                if (availableTags.isEmpty()) {
                    Text(
                        text = stringResource(R.string.export_no_tags_available),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                } else {
                    ExportTagGrid(
                        tags = availableTags,
                        selectedTagIds = uiState.selectedTagIds,
                        onToggle = { tag ->
                            if (uiState.scope != ExportScope.MULTIPLE_TAGS && uiState.scope != ExportScope.SINGLE_TAG) {
                                viewModel.selectScope(ExportScope.MULTIPLE_TAGS)
                            }
                            viewModel.toggleTagSelection(tag.id)
                        },
                    )
                }

                if (error != null) {
                    Text(
                        text = error.orEmpty(),
                        color = MaterialTheme.colorScheme.error,
                    )
                }
                if (successMessage != null) {
                    Text(
                        text = successMessage.orEmpty(),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }

                ExportSectionLabel("バックアップと復元")
                BackupRestoreSection(
                    state = backupUiState,
                    onRequestBackup = viewModel::requestBackup,
                    onRequestRestore = {
                        viewModel.clearBackupMessages()
                        backupRestoreLauncher.launch(arrayOf(BackupRepository.BACKUP_MIME_TYPE))
                    },
                )

                ExportActionSheet(
                    selectedFormat = selectedFormat,
                    onFormatSelected = { selectedFormat = it },
                    selectedDestination = selectedDestination,
                    onDestinationSelected = { selectedDestination = it },
                    isExporting = isExporting,
                    onExport = {
                        val destination = selectedDestination
                        scope.launch {
                            isExporting = true
                            error = null
                            successMessage = null
                            val result = viewModel.prepareExport(selectedFormat)
                            result.fold(
                                onSuccess = { archive ->
                                    when (destination) {
                                        ExportDestination.SHARE_SHEET -> {
                                            try {
                                                shareExportArchive(context, archive)
                                                successMessage = "${archive.entryCount}件を書き出しました"
                                            } catch (throwable: Exception) {
                                                error = throwable.message ?: "共有画面を開けませんでした"
                                            } finally {
                                                viewModel.releaseStandardPreparedArchive(archive)
                                            }
                                        }
                                        ExportDestination.FILE -> {
                                            pendingFileArchive = archive
                                            try {
                                                when (archive.mimeType) {
                                                    ExportOutputFormat.JSON.mimeType -> jsonDocumentLauncher.launch(archive.fileName)
                                                    else -> zipDocumentLauncher.launch(archive.fileName)
                                                }
                                            } catch (throwable: Exception) {
                                                pendingFileArchive = null
                                                viewModel.releaseStandardPreparedArchive(archive)
                                                error = throwable.message ?: "保存先を開けませんでした"
                                            }
                                        }
                                    }
                                },
                                onFailure = { throwable ->
                                    error = throwable.message ?: "エクスポートできませんでした"
                                },
                            )
                            isExporting = false
                        }
                    }
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ChatGptExportScreen(
    viewModel: ExportViewModel,
    onBack: () -> Unit,
    provider: AiHandoffProvider = AiHandoffProvider.CHAT_GPT,
) {
    val uiState by viewModel.chatGptUiState.collectAsStateWithLifecycle()
    val availableTags by viewModel.availableChatGptTags.collectAsStateWithLifecycle()
    val context = LocalContext.current
    var shareRequested by remember { mutableStateOf(false) }
    var shareError by remember { mutableStateOf<String?>(null) }
    val displayedPreview = uiState.preview
    val effectiveEntryCount = displayedPreview?.entries?.count { it.publicSafeId !in uiState.excludedPublicIds } ?: 0
    val sendEnabled = !shareRequested && uiState.preparedArchive == null && isAiSendEnabled(
        selectedTagCount = uiState.selectedTagIds.size,
        targetCount = effectiveEntryCount,
        isPreviewLoading = uiState.isPreviewLoading,
        isPreparingArchive = uiState.isArchivePreparing,
    )

    DisposableEffect(viewModel) {
        onDispose {
            viewModel.clearPreparedChatGptArchive()
        }
    }

    LaunchedEffect(Unit) {
        pruneCachedExportArchives(context)
    }
    LaunchedEffect(uiState.preparedArchive, shareRequested) {
        val archive = uiState.preparedArchive
        if (!shareRequested || archive == null) return@LaunchedEffect
        shareRequested = false
        try {
            if (uiState.selectedFormat == ChatGptExportFormat.FULL_COPY) {
                // 項目4: 全文コピーは共有シートを開かず、プロンプト＋本文をクリップボードへ
                copyFullTextExportToClipboard(context, archive, uiState.selectedPreset)
                viewModel.markChatGptFullCopyCompleted(archive.entryCount)
            } else {
                shareAiArchive(context, archive, provider, uiState.selectedPreset, uiState.selectedFormat)
            }
        } catch (throwable: Exception) {
            shareError = throwable.message
                ?: "コピーできませんでした。もう一度お試しください。"
        } finally {
            viewModel.releasePreparedChatGptArchive(archive)
        }
    }
    LaunchedEffect(uiState.archiveError, shareRequested) {
        if (shareRequested && uiState.archiveError != null) {
            shareRequested = false
        }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = provider.displayName,
                        style = MaterialTheme.typography.titleLarge,
                        fontWeight = FontWeight.Bold,
                    )
                },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Outlined.ArrowBack, contentDescription = stringResource(R.string.common_back))
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = Color.Transparent,
                    scrolledContainerColor = Color.Transparent,
                ),
                windowInsets = WindowInsets(0.dp),
            )
        },
        bottomBar = {
            Surface(
                color = MaterialTheme.colorScheme.surface,
                tonalElevation = 3.dp,
            ) {
                Button(
                    onClick = {
                        val preview = displayedPreview ?: return@Button
                        shareError = null
                        shareRequested = true
                        viewModel.requestChatGptSend(
                            displayedTagIds = uiState.selectedTagIds,
                            displayedSnapshotToken = preview.snapshotToken,
                            displayedTargetCount = effectiveEntryCount,
                            displayedExcludedCount = uiState.excludedPublicIds.size,
                            displayedFormat = uiState.selectedFormat,
                        )
                    },
                    enabled = sendEnabled,
                    modifier = Modifier
                        .navigationBarsPadding()
                        .padding(horizontal = 18.dp, vertical = 12.dp)
                        .fillMaxWidth()
                        .height(56.dp),
                ) {
                    if (uiState.isArchivePreparing) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(18.dp),
                            strokeWidth = 2.dp,
                        )
                        Text(stringResource(R.string.export_preparing), modifier = Modifier.padding(start = 10.dp))
                    } else {
                        Text(stringResource(R.string.export_send_to_ai, provider.displayName))
                    }
                }
            }
        },
        containerColor = Color.Transparent,
    ) { paddingValues ->
        Column(
            modifier = Modifier
                .padding(paddingValues)
                .fillMaxSize()
                .widthIn(max = 560.dp)
                .verticalScroll(rememberScrollState())
                .padding(start = 18.dp, top = 4.dp, end = 18.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            ChatGptExportContent(
                availableTags = availableTags,
                uiState = uiState,
                error = shareError ?: uiState.archiveError,
                providerDisplayName = provider.displayName,
                onToggleTag = { tagID ->
                    shareError = null
                    viewModel.toggleChatGptTagSelection(tagID)
                },
                onRetryPreview = viewModel::retryChatGptPreview,
                onSelectPreset = viewModel::selectChatGptPreset,
                onToggleIncludeArchived = { include ->
                    shareError = null
                    viewModel.setChatGptIncludeArchived(include)
                },
                onToggleEntryExclusion = { publicSafeId ->
                    shareError = null
                    viewModel.toggleChatGptEntryExclusion(publicSafeId)
                },
                onSelectFormat = { format ->
                    shareError = null
                    viewModel.selectChatGptFormat(format)
                },
                fullCopyAvailable = viewModel.isChatGptFullCopyAvailable(),
            )
        }
    }
}

internal fun shouldShowSharedTagExportPreset(isSharedTagCloudEnabled: Boolean): Boolean =
    isSharedTagCloudEnabled

internal fun isAiSendEnabled(
    selectedTagCount: Int,
    targetCount: Int,
    isPreviewLoading: Boolean,
    isPreparingArchive: Boolean,
): Boolean {
    return selectedTagCount > 0 &&
        targetCount > 0 &&
        !isPreviewLoading &&
        !isPreparingArchive
}

internal enum class ChatGptDirectShareOutcome {
    STARTED,
    ACTIVITY_NOT_FOUND,
    SECURITY_ERROR,
    OTHER_ERROR,
}

internal fun shouldFallbackToChatGptChooser(outcome: ChatGptDirectShareOutcome): Boolean {
    return outcome != ChatGptDirectShareOutcome.STARTED
}

@Composable
private fun ExportModeSelector(
    selectedMode: ExportMode,
    onModeSelected: (ExportMode) -> Unit,
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        ExportMode.entries.forEach { mode ->
            val selected = mode == selectedMode
            val selectedColor = exportSelectedColor()
            Surface(
                onClick = { onModeSelected(mode) },
                modifier = Modifier
                    .weight(1f)
                    .heightIn(min = 52.dp)
                    .semantics {
                        this.selected = selected
                        role = Role.Tab
                        stateDescription = if (selected) "選択中" else "未選択"
                    },
                shape = MaterialTheme.shapes.large,
                color = if (selected) {
                    exportSelectedBackground(0.18f)
                } else {
                    MaterialTheme.colorScheme.surface
                },
                border = BorderStroke(
                    width = if (selected) 1.6.dp else 1.dp,
                    color = if (selected) selectedColor else MaterialTheme.colorScheme.outlineVariant,
                ),
            ) {
                Box(
                    modifier = Modifier.padding(horizontal = 10.dp, vertical = 12.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = mode.label,
                        style = MaterialTheme.typography.labelLarge,
                        fontWeight = FontWeight.Bold,
                        color = if (selected) selectedColor else MaterialTheme.colorScheme.onSurface,
                        textAlign = TextAlign.Center,
                    )
                }
            }
        }
    }
}

@Composable
private fun ChatGptExportContent(
    availableTags: List<ExportTagOption>,
    uiState: ChatGptExportUiState,
    error: String?,
    providerDisplayName: String,
    onToggleTag: (Long) -> Unit,
    onRetryPreview: () -> Unit,
    onSelectPreset: (AiPromptPreset) -> Unit,
    onToggleIncludeArchived: (Boolean) -> Unit,
    onToggleEntryExclusion: (String) -> Unit,
    onSelectFormat: (ChatGptExportFormat) -> Unit,
    fullCopyAvailable: Boolean,
) {
    var explanationExpanded by remember { mutableStateOf(false) }
    val preview = uiState.preview

    ExportSectionLabel(stringResource(R.string.ai_tags_section))
    if (availableTags.isEmpty()) {
        Text(
            text = stringResource(R.string.ai_no_tags_with_urls),
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    } else {
        ExportTagGrid(
            tags = availableTags,
            selectedTagIds = uiState.selectedTagIds,
            onToggle = { tag -> onToggleTag(tag.id) },
        )
    }

    when {
        uiState.selectedTagIds.isEmpty() -> {
            Text(
                text = stringResource(R.string.ai_select_tag_hint),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        uiState.isPreviewLoading -> {
            Row(
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp)
                Text(stringResource(R.string.ai_checking_targets))
            }
        }
        uiState.previewError != null -> {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    text = uiState.previewError,
                    color = MaterialTheme.colorScheme.error,
                )
                OutlinedButton(onClick = onRetryPreview) {
                    Text(stringResource(R.string.ai_check_again))
                }
            }
        }
        preview != null -> {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                AiCountCard(label = stringResource(R.string.ai_count_targets), count = preview.entries.count { it.publicSafeId !in uiState.excludedPublicIds }, modifier = Modifier.weight(1f))
                AiCountCard(label = stringResource(R.string.ai_count_excluded), count = preview.excludedCount + uiState.excludedPublicIds.size, modifier = Modifier.weight(1f))
            }
            if (preview.entries.isNotEmpty()) {
                val estimatedChars = preview.entries
                    .filter { it.publicSafeId !in uiState.excludedPublicIds }
                    .sumOf { it.archiveEntryJson.length }
                val estimatedKiB = estimatedChars / 1024
                // 項目4: サイズ目安は選択中の形式に連動させる
                val estimatedLabel = when (uiState.selectedFormat) {
                    ChatGptExportFormat.ZIP -> "推定サイズ(ZIP): ${estimatedKiB}KB・文字数${estimatedChars}字"
                    ChatGptExportFormat.SINGLE_MARKDOWN,
                    ChatGptExportFormat.FULL_COPY,
                    -> "推定サイズ(単一Markdown): ${estimatedKiB}KB・文字数${estimatedChars}字"
                }
                Text(
                    text = estimatedLabel,
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            if (preview.entries.isEmpty()) {
                Text(
                    text = stringResource(R.string.ai_no_sendable_urls, providerDisplayName),
                    color = MaterialTheme.colorScheme.error,
                )
            }
            // 項目7: アーカイブ除外トグル（既定=除外のまま）
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                androidx.compose.material3.Checkbox(
                    checked = uiState.includeArchived,
                    onCheckedChange = onToggleIncludeArchived,
                )
                Text(
                    text = stringResource(R.string.ai_include_archived),
                    style = MaterialTheme.typography.bodyMedium,
                    modifier = Modifier.padding(start = 4.dp),
                )
            }
            // 項目7: プレビューでの個別チェック外し
            if (preview.entries.isNotEmpty()) {
                ExportSectionLabel(stringResource(R.string.ai_items_section))
                preview.entries.forEach { entry ->
                    val included = entry.publicSafeId !in uiState.excludedPublicIds
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { onToggleEntryExclusion(entry.publicSafeId) },
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        androidx.compose.material3.Checkbox(
                            checked = included,
                            onCheckedChange = { onToggleEntryExclusion(entry.publicSafeId) },
                        )
                        Column(modifier = Modifier.padding(start = 4.dp)) {
                            Text(
                                text = entry.effectiveTitle.ifBlank { "（タイトル未取得）" },
                                style = MaterialTheme.typography.bodyMedium,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = entry.normalizedUrl,
                                style = MaterialTheme.typography.labelSmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
            }
        }
    }

    if (error != null) {
        Text(text = error, color = MaterialTheme.colorScheme.error)
    }

    // プリセット選択
    if (preview != null && preview.entries.isNotEmpty()) {
        ExportSectionLabel(stringResource(R.string.ai_preset_section))
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            AiPromptPreset.values().forEach { preset ->
                val selected = uiState.selectedPreset == preset
                OutlinedButton(
                    onClick = { onSelectPreset(preset) },
                    modifier = Modifier.weight(1f),
                    border = if (selected) {
                        BorderStroke(2.dp, MaterialTheme.colorScheme.primary)
                    } else {
                        BorderStroke(1.dp, MaterialTheme.colorScheme.outline)
                    },
                ) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        if (selected) {
                            Icon(Icons.Outlined.Check, contentDescription = null, modifier = Modifier.size(16.dp))
                        }
                        Text(
                            preset.label,
                            style = MaterialTheme.typography.labelMedium,
                            textAlign = TextAlign.Center,
                        )
                    }
                }
            }
        }
    }

    // 項目4: 書き出し形式スイッチ（AI共有のみ。対象集合は形式によらず同一）
    if (preview != null && preview.entries.isNotEmpty()) {
        ExportSectionLabel("書き出し形式")
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            ChatGptExportFormat.entries.forEach { format ->
                val selected = uiState.selectedFormat == format
                val fullCopyUnavailable = format == ChatGptExportFormat.FULL_COPY &&
                    !fullCopyAvailable
                OutlinedButton(
                    onClick = { onSelectFormat(format) },
                    enabled = !fullCopyUnavailable,
                    modifier = Modifier.weight(1f),
                    border = if (selected) {
                        BorderStroke(2.dp, MaterialTheme.colorScheme.primary)
                    } else {
                        BorderStroke(1.dp, MaterialTheme.colorScheme.outline)
                    },
                ) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        if (selected) {
                            Icon(Icons.Outlined.Check, contentDescription = null, modifier = Modifier.size(16.dp))
                        }
                        Text(
                            text = format.displayName,
                            style = MaterialTheme.typography.labelMedium,
                            textAlign = TextAlign.Center,
                        )
                    }
                }
            }
        }
        if (uiState.selectedFormat == ChatGptExportFormat.FULL_COPY && !fullCopyAvailable) {
            Text(
                text = stringResource(R.string.ai_full_copy_limit),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }

    TextButton(onClick = { explanationExpanded = !explanationExpanded }) {
        Text(
            text = if (explanationExpanded) {
                stringResource(R.string.ai_explanation_hide)
            } else {
                stringResource(R.string.ai_explanation_show)
            },
        )
    }
    if (explanationExpanded) {
        Text(
            text = stringResource(R.string.ai_explanation_body, providerDisplayName),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        if (preview != null && preview.excludedCount > 0) {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                chatGptExclusionReasonOrder.forEach { reason ->
                    val count = preview.exclusionsByReason[reason].orZero()
                    if (count > 0) {
                        Text(
                            text = "・${chatGptExclusionReasonLabel(reason)}: ${count}件",
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun AiCountCard(
    label: String,
    count: Int,
    modifier: Modifier = Modifier,
) {
    OutlinedCard(
        modifier = modifier,
        colors = CardDefaults.outlinedCardColors(containerColor = MaterialTheme.colorScheme.surface),
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 14.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                text = label,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Text(
                text = "${count}件",
                style = MaterialTheme.typography.titleLarge,
                fontWeight = FontWeight.Bold,
            )
        }
    }
}

private fun Int?.orZero(): Int = this ?: 0

private fun chatGptExclusionReasonLabel(reason: String): String {
    return when (reason) {
        "pending_delete" -> "削除待ち"
        "archived_or_not_active" -> "アーカイブなど保存中ではないURL"
        "no_local_provenance" -> "この端末で保存した履歴なし"
        "shared_reference_or_tag_allocation" -> "共有参照または共有タグ割り当てあり"
        else -> "安全条件の対象外"
    }
}

private val chatGptExclusionReasonOrder = listOf(
    "pending_delete",
    "archived_or_not_active",
    "no_local_provenance",
    "shared_reference_or_tag_allocation",
)

@Composable
private fun ExportSectionLabel(text: String) {
    Text(
        text = text,
        style = MaterialTheme.typography.titleMedium,
    )
}

/**
 * 項目A: バックアップ／復元セクション。
 * - 常に個人データ警告を表示する（BackupRepository.BACKUP_PERSONAL_DATA_WARNING）。
 * - 書き出しは「バックアップを作成」。復元はSAFで選んだ rinbam-backup-*.zip を現在のデータへマージする。
 * - 復元結果は 追加／更新／スキップ／失敗 の件数で表示する。
 */
@Composable
private fun BackupRestoreSection(
    state: BackupUiState,
    onRequestBackup: () -> Unit,
    onRequestRestore: () -> Unit,
) {
    ElevatedCard(
        modifier = Modifier.fillMaxWidth(),
        shape = MaterialTheme.shapes.extraLarge,
        colors = CardDefaults.elevatedCardColors(containerColor = MaterialTheme.colorScheme.surface),
        elevation = CardDefaults.elevatedCardElevation(defaultElevation = 3.dp),
    ) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                text = BackupRepository.BACKUP_PERSONAL_DATA_WARNING,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            if (state.backupError != null) {
                Text(
                    text = state.backupError.orEmpty(),
                    color = MaterialTheme.colorScheme.error,
                    style = MaterialTheme.typography.bodyMedium,
                )
            }
            if (state.backupSuccessMessage != null) {
                Text(
                    text = state.backupSuccessMessage.orEmpty(),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodyMedium,
                )
            }
            state.lastRestoreResult?.let { result ->
                Text(
                    text = "復元しました：追加${result.added}件・更新${result.merged}件・" +
                        "スキップ${result.skipped}件・失敗${result.failed}件",
                    style = MaterialTheme.typography.bodyMedium,
                )
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(
                    onClick = onRequestBackup,
                    enabled = !state.isBackupBusy,
                    modifier = Modifier
                        .weight(1f)
                        .heightIn(min = 48.dp),
                ) {
                    if (state.isPreparingBackup) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(18.dp),
                            strokeWidth = 2.dp,
                        )
                        Text("準備しています", modifier = Modifier.padding(start = 10.dp))
                    } else {
                        Text("バックアップを作成")
                    }
                }
                OutlinedButton(
                    onClick = onRequestRestore,
                    enabled = !state.isBackupBusy,
                    modifier = Modifier
                        .weight(1f)
                        .heightIn(min = 48.dp),
                ) {
                    if (state.isRestoring) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(18.dp),
                            strokeWidth = 2.dp,
                        )
                        Text("復元しています", modifier = Modifier.padding(start = 10.dp))
                    } else {
                        Text("バックアップを復元")
                    }
                }
            }
        }
    }
}

@Composable
private fun ExportPresetTile(
    label: String,
    icon: ImageVector,
    selected: Boolean,
    onClick: () -> Unit,
) {
    val selectedColor = exportSelectedColor()
    Surface(
        onClick = onClick,
        shape = MaterialTheme.shapes.large,
        color = if (selected) exportSelectedBackground(0.18f) else MaterialTheme.colorScheme.surface,
        border = BorderStroke(
            width = 1.dp,
            color = if (selected) selectedColor else MaterialTheme.colorScheme.outlineVariant,
        ),
        tonalElevation = if (selected) 2.dp else 0.dp,
    ) {
        Row(
            modifier = Modifier
                .heightIn(min = 48.dp)
                .padding(horizontal = 12.dp, vertical = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(7.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(
                icon,
                contentDescription = null,
                modifier = Modifier.size(18.dp),
                tint = if (selected) selectedColor else MaterialTheme.colorScheme.onSurface,
            )
            Text(
                text = label,
                style = MaterialTheme.typography.labelLarge,
                color = if (selected) selectedColor else MaterialTheme.colorScheme.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
private fun SelectedExportChip(
    label: String,
    onRemove: () -> Unit,
) {
    val selectedColor = exportSelectedColor()
    Surface(
        shape = MaterialTheme.shapes.extraLarge,
        color = exportSelectedBackground(0.18f),
        border = BorderStroke(1.dp, selectedColor.copy(alpha = 0.45f)),
    ) {
        Row(
            modifier = Modifier.padding(start = 12.dp, end = 8.dp, top = 7.dp, bottom = 7.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = label,
                style = MaterialTheme.typography.labelLarge,
                color = selectedColor,
            )
            Icon(
                imageVector = Icons.Outlined.Close,
                contentDescription = stringResource(R.string.export_remove_chip, label),
                modifier = Modifier
                    .size(16.dp)
                    .clickable(onClick = onRemove),
                tint = selectedColor,
            )
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ExportTagGrid(
    tags: List<ExportTagOption>,
    selectedTagIds: Set<Long>,
    onToggle: (ExportTagOption) -> Unit,
) {
    FlowRow(
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        tags.forEach { tag ->
            ExportTagCell(
                tag = tag,
                selected = tag.id in selectedTagIds,
                onClick = { onToggle(tag) },
            )
        }
    }
}

@Composable
private fun ExportTagCell(
    tag: ExportTagOption,
    selected: Boolean,
    onClick: () -> Unit,
) {
    val selectedColor = exportSelectedColor()
    OutlinedCard(
        onClick = onClick,
        modifier = Modifier
            .heightIn(min = 48.dp)
            .widthIn(max = 280.dp)
            .semantics {
                this.selected = selected
                role = Role.Checkbox
                stateDescription = if (selected) "選択中" else "未選択"
            },
        colors = CardDefaults.outlinedCardColors(
            containerColor = if (selected) {
                exportSelectedBackground(0.14f)
            } else {
                MaterialTheme.colorScheme.surface
            },
        ),
        border = BorderStroke(
            width = if (selected) 1.6.dp else 1.dp,
            color = if (selected) selectedColor else MaterialTheme.colorScheme.outlineVariant,
        ),
    ) {
        Row(
            modifier = Modifier
                .heightIn(min = 48.dp)
                .padding(horizontal = 12.dp, vertical = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(
                imageVector = if (selected) Icons.Outlined.Check else Icons.Outlined.Tag,
                contentDescription = null,
                modifier = Modifier.size(18.dp),
                tint = if (selected) selectedColor else MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Text(
                text = tag.name,
                modifier = Modifier.widthIn(max = 220.dp),
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
private fun ExportActionSheet(
    selectedFormat: ExportOutputFormat,
    onFormatSelected: (ExportOutputFormat) -> Unit,
    selectedDestination: ExportDestination,
    onDestinationSelected: (ExportDestination) -> Unit,
    isExporting: Boolean,
    onExport: () -> Unit,
) {
    ElevatedCard(
        modifier = Modifier.fillMaxWidth(),
        shape = MaterialTheme.shapes.extraLarge,
        colors = CardDefaults.elevatedCardColors(containerColor = MaterialTheme.colorScheme.surface),
        elevation = CardDefaults.elevatedCardElevation(defaultElevation = 3.dp),
    ) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            ExportSectionLabel("書き出し形式")
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                ExportOutputFormat.entries.forEach { format ->
                    ExportFormatButton(
                        format = format,
                        selected = selectedFormat == format,
                        onClick = { onFormatSelected(format) },
                    )
                }
            }

            ExportSectionLabel(stringResource(R.string.export_destination_section))
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                ExportDestination.entries.forEach { destination ->
                    ExportDestinationRow(
                        destination = destination,
                        selected = selectedDestination == destination,
                        onClick = { onDestinationSelected(destination) },
                    )
                }
            }

            Button(
                onClick = onExport,
                enabled = !isExporting,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(56.dp),
            ) {
                if (isExporting) {
                    CircularProgressIndicator(
                        modifier = Modifier.height(18.dp),
                        strokeWidth = 2.dp,
                    )
                } else {
                    Text(stringResource(R.string.export_action))
                }
            }
        }
    }
}

@Composable
private fun RowScope.ExportFormatButton(
    format: ExportOutputFormat,
    selected: Boolean,
    onClick: () -> Unit,
) {
    val selectedColor = exportSelectedColor()
    Surface(
        onClick = onClick,
        modifier = Modifier
            .weight(1f)
            .height(68.dp),
        shape = MaterialTheme.shapes.large,
        color = if (selected) exportSelectedBackground(0.16f) else MaterialTheme.colorScheme.surfaceVariant,
        border = BorderStroke(
            width = if (selected) 1.6.dp else 1.dp,
            color = if (selected) selectedColor else MaterialTheme.colorScheme.outlineVariant,
        ),
    ) {
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
        ) {
            Icon(
                format.icon,
                contentDescription = null,
                modifier = Modifier.size(20.dp),
                tint = if (selected) selectedColor else MaterialTheme.colorScheme.onSurface,
            )
            Text(
                format.label,
                style = MaterialTheme.typography.labelLarge,
                fontWeight = FontWeight.Bold,
                color = if (selected) selectedColor else MaterialTheme.colorScheme.onSurface,
            )
        }
    }
}

@Composable
private fun ExportDestinationRow(
    destination: ExportDestination,
    selected: Boolean,
    onClick: () -> Unit,
) {
    val selectedColor = exportSelectedColor()
    Surface(
        onClick = onClick,
        shape = MaterialTheme.shapes.large,
        color = if (selected) exportSelectedBackground(0.14f) else MaterialTheme.colorScheme.surface,
        border = BorderStroke(1.dp, if (selected) selectedColor else MaterialTheme.colorScheme.outlineVariant),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(50.dp)
                .padding(horizontal = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Icon(
                destination.icon,
                contentDescription = null,
                modifier = Modifier.size(20.dp),
                tint = if (selected) selectedColor else MaterialTheme.colorScheme.onSurface,
            )
            Text(
                destination.label,
                modifier = Modifier.weight(1f),
                style = MaterialTheme.typography.bodyMedium,
                fontWeight = FontWeight.SemiBold,
                color = if (selected) selectedColor else MaterialTheme.colorScheme.onSurface,
            )
            if (selected) {
                Icon(
                    Icons.Outlined.Check,
                    contentDescription = stringResource(R.string.home_sort_selected),
                    modifier = Modifier.size(18.dp),
                    tint = selectedColor,
                )
            }
        }
    }
}

@Composable
private fun exportSelectedBackground(alpha: Float): Color = Color(0xFF65B0FF).copy(alpha = alpha)

@Composable
private fun exportSelectedColor(): Color = MaterialTheme.colorScheme.primary

@Composable
private fun ExportChipRow(
    content: @Composable () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        content()
    }
}

private enum class ExportDestination(val label: String, val icon: ImageVector) {
    SHARE_SHEET("共有シート", Icons.Outlined.IosShare),
    FILE("ファイルに保存", Icons.Outlined.Folder),
}

private enum class ExportMode(val label: String) {
    STANDARD("通常のエクスポート"),
    CHAT_GPT("ChatGPT"),
}

enum class AiHandoffProvider(
    val displayName: String,
    val officialDestination: String,
    val officialAssetAvailable: Boolean,
) {
    CHAT_GPT("ChatGPT", "https://chatgpt.com/", true),
    GEMINI("Gemini", "https://gemini.google.com/", false),
    CLAUDE("Claude", "https://claude.ai/new", true),
    DEEP_SEEK("DeepSeek", "https://chat.deepseek.com/", false),
    MUSE("Muse", "https://muse.ai/", true),
}

private val servicePresetOrder = listOf(
    ServiceType.TIKTOK,
    ServiceType.INSTAGRAM,
    ServiceType.YOUTUBE,
    ServiceType.X,
    ServiceType.WEB,
)

private data class SelectedExportItem(
    val label: String,
    val kind: SelectedExportItemKind,
    val tagId: Long? = null,
)

private enum class SelectedExportItemKind {
    SCOPE,
    SERVICE,
    TAG,
}

private fun buildSelectedExportItems(
    scope: ExportScope,
    selectedTagIds: Set<Long>,
    availableTags: List<ExportTagOption>,
    serviceType: ServiceType?,
): List<SelectedExportItem> {
    val items = mutableListOf<SelectedExportItem>()
    when (scope) {
        ExportScope.ALL -> if (serviceType == null && selectedTagIds.isEmpty()) {
            SelectedExportItem("すべて", SelectedExportItemKind.SCOPE)
        } else {
            null
        }
        ExportScope.SINGLE_TAG, ExportScope.MULTIPLE_TAGS -> null
        ExportScope.SHARED_TAGS_ONLY -> SelectedExportItem("共有タグ", SelectedExportItemKind.SCOPE)
    }?.let { items += it }
    serviceType?.let { items += SelectedExportItem(it.displayName, SelectedExportItemKind.SERVICE) }
    items += availableTags
        .filter { it.id in selectedTagIds }
        .map { SelectedExportItem(it.name, SelectedExportItemKind.TAG, tagId = it.id) }
    return items.distinctBy { "${it.kind}:${it.tagId}:${it.label}" }
}

private fun recordStateLabel(filter: ExportRecordStateFilter): String {
    return when (filter) {
        ExportRecordStateFilter.ACTIVE -> "保存中"
        ExportRecordStateFilter.ARCHIVED -> "アーカイブ"
        ExportRecordStateFilter.BOTH -> "両方"
    }
}

private fun exportScopeLabel(scope: ExportScope): String {
    return when (scope) {
        ExportScope.ALL -> "すべて"
        ExportScope.SINGLE_TAG -> "タグを1つ選択"
        ExportScope.MULTIPLE_TAGS -> "複数タグを選択"
        ExportScope.SHARED_TAGS_ONLY -> "共有タグのみ"
    }
}

private fun exportTagOptionLabel(tag: ExportTagOption): String {
    val scope = when (tag.scope) {
        SharedTagScope.LOCAL_ONLY -> "通常タグ"
        SharedTagScope.SYNCED -> "共有タグ"
    }
    return "${tag.name}・$scope"
}

private suspend fun shareExportArchive(
    context: Context,
    archive: PreparedExportArchive,
) {
    val uri = cacheExportArchive(context, archive)
    val shareIntent = buildArchiveShareIntent(context, archive, uri)
    context.startActivity(Intent.createChooser(shareIntent, "エクスポートを共有"))
}

private suspend fun shareChatGptArchive(
    context: Context,
    archive: PreparedExportArchive,
    preset: AiPromptPreset,
    outputFormat: ChatGptExportFormat = ChatGptExportFormat.ZIP,
) {
    copyPresetPromptToClipboard(context, preset, outputFormat)
    val uri = cacheExportArchive(context, archive)
    val directIntent = buildChatGptDirectShareIntent(context, archive, uri)
    val directOutcome = try {
        context.startActivity(directIntent)
        ChatGptDirectShareOutcome.STARTED
    } catch (_: ActivityNotFoundException) {
        ChatGptDirectShareOutcome.ACTIVITY_NOT_FOUND
    } catch (_: SecurityException) {
        ChatGptDirectShareOutcome.SECURITY_ERROR
    } catch (_: RuntimeException) {
        ChatGptDirectShareOutcome.OTHER_ERROR
    }
    if (!shouldFallbackToChatGptChooser(directOutcome)) return

    val fallbackIntent = buildArchiveShareIntent(context, archive, uri)
    val chooserTitle = if (outputFormat == ChatGptExportFormat.SINGLE_MARKDOWN) {
        "ChatGPT用Markdownを共有"
    } else {
        "ChatGPT用ZIPを共有"
    }
    val chooser = Intent.createChooser(fallbackIntent, chooserTitle).apply {
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
    context.startActivity(chooser)
}

private suspend fun shareAiArchive(
    context: Context,
    archive: PreparedExportArchive,
    provider: AiHandoffProvider,
    preset: AiPromptPreset = AiPromptPreset.SUMMARIZE,
    outputFormat: ChatGptExportFormat = ChatGptExportFormat.ZIP,
) {
    if (provider == AiHandoffProvider.CHAT_GPT) {
        shareChatGptArchive(context, archive, preset, outputFormat)
        return
    }

    copyPresetPromptToClipboard(context, preset, outputFormat)
    val uri = cacheExportArchive(context, archive)
    val shareIntent = buildArchiveShareIntent(context, archive, uri)
    val chooser = Intent.createChooser(shareIntent, "${provider.displayName}へ渡す書き出しを共有").apply {
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
    context.startActivity(chooser)
}

/**
 * 項目4: 全文コピー。準備済み rinbam.md の本文と形式別プロンプトを
 * 1つのクリップとしてクリップボードへコピーする（共有シートは開かない）。
 */
internal fun copyFullTextExportToClipboard(
    context: Context,
    archive: PreparedExportArchive,
    preset: AiPromptPreset,
) {
    val sourceFile = archive.file.canonicalFile
    require(sourceFile.isFile && sourceFile.length() == archive.byteCount) {
        "エクスポートファイルを確認できません。もう一度作成してください。"
    }
    val documentText = sourceFile.readText(Charsets.UTF_8)
    val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
    val combined = buildString {
        append(presetPromptText(preset, ChatGptExportFormat.FULL_COPY))
        append("\n\n---\n\n")
        append(documentText)
    }
    val clip = ClipData.newPlainText("rinbam-full-copy", combined)
    clipboard.setPrimaryClip(clip)
}

internal suspend fun cacheExportArchive(
    context: Context,
    archive: PreparedExportArchive,
): Uri {
    val appContext = context.applicationContext
    val targetFile = writeCachedExportArchive(appContext, archive)
    return FileProvider.getUriForFile(
        appContext,
        "${appContext.packageName}.fileprovider",
        targetFile,
    )
}

internal suspend fun writeExportArchiveToUri(
    context: Context,
    uri: Uri,
    archive: PreparedExportArchive,
) = withContext(Dispatchers.IO) {
    context.contentResolver.openOutputStream(uri)?.use { output ->
        copyPreparedExportArchive(archive, output)
    } ?: error("ファイルを開けませんでした")
}

internal suspend fun copyPreparedExportArchive(
    archive: PreparedExportArchive,
    output: OutputStream,
) {
    val sourceFile = archive.file.canonicalFile
    require(sourceFile.isFile && sourceFile.length() == archive.byteCount) {
        "エクスポートファイルを確認できません。もう一度作成してください。"
    }
    sourceFile.inputStream().buffered(EXPORT_COPY_BUFFER_BYTES).use { input ->
        val buffer = ByteArray(EXPORT_COPY_BUFFER_BYTES)
        var copiedBytes = 0L
        while (true) {
            currentCoroutineContext().ensureActive()
            val count = input.read(buffer)
            if (count < 0) break
            copiedBytes += count
            require(copiedBytes <= archive.byteCount) {
                "エクスポートファイルが生成後に変更されました。"
            }
            output.write(buffer, 0, count)
        }
        require(copiedBytes == archive.byteCount) {
            "エクスポートファイルを完全に読み込めませんでした。"
        }
    }
}

internal suspend fun writeCachedExportArchive(
    context: Context,
    archive: PreparedExportArchive,
): File {
    // 項目4: 単一Markdown・全文コピー（rinbam.md）もZIPと同じ上限検査の対象にする
    val isChatGptArchiveName = archive.fileName == "rinbam.zip" || archive.fileName == "rinbam.md"
    require(!isChatGptArchiveName || archive.byteCount <= MAX_CHATGPT_ARCHIVE_BYTES) {
        "ChatGPT用の書き出しが大きすぎます（上限 ${MAX_CHATGPT_ARCHIVE_BYTES / BYTES_PER_MIB} MiB）。タグを分けてお試しください。"
    }
    return withContext(Dispatchers.IO) {
        val exportDir = File(context.cacheDir, "exports").apply { mkdirs() }
        val safeArchiveName = File(archive.fileName).name
        val sourceFile = archive.file.canonicalFile
        require(sourceFile.isFile && sourceFile.length() == archive.byteCount) {
            "エクスポートファイルを確認できません。もう一度作成してください。"
        }
        val canonicalExportDir = exportDir.canonicalFile
        val sourceTopLevelName = sourceFile.relativeToOrNull(canonicalExportDir)
            ?.path
            ?.substringBefore(File.separatorChar)
        pruneCachedExportArchives(
            exportDir = exportDir,
            excludedNames = setOfNotNull(sourceTopLevelName),
        )
        val shareDirectory = File(exportDir, UUID.randomUUID().toString()).apply { mkdirs() }
        val targetFile = File(shareDirectory, safeArchiveName)
        try {
            targetFile.outputStream().buffered(EXPORT_COPY_BUFFER_BYTES).use { output ->
                copyPreparedExportArchive(archive, output)
            }
            targetFile
        } catch (error: Throwable) {
            shareDirectory.deleteRecursively()
            throw error
        }
    }
}

internal data class CachedExportFileInfo(
    val name: String,
    val lastModified: Long,
)

internal fun cachedExportFileNamesToPrune(
    files: List<CachedExportFileInfo>,
    nowEpochMillis: Long,
    maxAgeMillis: Long = CACHED_EXPORT_MAX_AGE_MILLIS,
    maxRetainedFiles: Int = CACHED_EXPORT_MAX_FILES - 1,
): Set<String> {
    val expiryBoundary = nowEpochMillis - maxAgeMillis
    val expired = files.filter { file -> file.lastModified < expiryBoundary }
    val retained = files.filterNot { file -> file in expired }
    val overflowCount = (retained.size - maxRetainedFiles).coerceAtLeast(0)
    val overflow = retained
        .sortedWith(compareBy<CachedExportFileInfo> { file -> file.lastModified }.thenBy { file -> file.name })
        .take(overflowCount)
    return (expired + overflow).mapTo(mutableSetOf()) { file -> file.name }
}

private fun pruneCachedExportArchives(
    exportDir: File,
    nowEpochMillis: Long = System.currentTimeMillis(),
    excludedNames: Set<String> = emptySet(),
) {
    val files = exportDir.listFiles()?.filterNot { it.name in excludedNames }.orEmpty()
    val namesToPrune = cachedExportFileNamesToPrune(
        files = files.map { file ->
            CachedExportFileInfo(name = file.name, lastModified = file.lastModified())
        },
        nowEpochMillis = nowEpochMillis,
    )
    files.filter { file -> file.name in namesToPrune }.forEach { file ->
        if (file.isDirectory) file.deleteRecursively() else file.delete()
    }
}

internal suspend fun pruneCachedExportArchives(context: Context) {
    withContext(Dispatchers.IO) {
        pruneCachedExportArchives(File(context.cacheDir, "exports"))
    }
}

internal fun buildArchiveShareIntent(
    context: Context,
    archive: PreparedExportArchive,
    uri: Uri,
): Intent {
    return Intent(Intent.ACTION_SEND).apply {
        type = archive.mimeType
        putExtra(Intent.EXTRA_STREAM, uri)
        putExtra(Intent.EXTRA_SUBJECT, archive.fileName)
        clipData = ClipData.newUri(context.contentResolver, archive.fileName, uri)
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }
}

internal fun buildChatGptDirectShareIntent(
    context: Context,
    archive: PreparedExportArchive,
    uri: Uri,
): Intent = buildArchiveShareIntent(context, archive, uri).apply {
    setPackage(CHATGPT_ANDROID_PACKAGE)
}

private const val CHATGPT_SUMMARIZE_PROMPT = """rinbam.zip を読み、00_README_FOR_AI.md の規則に従うこと。

保存されているURL群の全体像を把握し、以下の構成で要約・整理してください。
1. 全体の傾向（総件数、主なドメイン分布、保存内容のテーマ概観）
2. テーマ・用途別のグループ分け（各項目には必ず item ID を付記すること）
3. タイトル未取得やメモ不足など、確認・整理が必要な項目のリストアップ

ZIP内に存在する情報のみを根拠とし、未取得のタイトルや未記載のページ内容を推測で補完しないでください。"""

private const val CHATGPT_SUMMARIZE_PROMPT_MARKDOWN = """このあと貼り付ける rinbam.md（単一Markdown）を読み、冒頭の「00_README_FOR_AI.md」の規則に従うこと。

保存されているURL群の全体像を把握し、以下の構成で要約・整理してください。
1. 全体の傾向（総件数、主なドメイン分布、保存内容のテーマ概観）
2. テーマ・用途別のグループ分け（各項目には必ず item ID を付記すること）
3. タイトル未取得やメモ不足など、確認・整理が必要な項目のリストアップ

ファイル内に存在する情報のみを根拠とし、未取得のタイトルや未記載のページ内容を推測で補完しないでください。"""

private const val CHATGPT_COMPARE_PROMPT = """rinbam.zip を読み、00_README_FOR_AI.md の規則に従うこと。

保存されている複数のURLを比較・検討しやすい形式で整理してください。
1. 各項目を並べた比較表の作成（列：item ID / タイトル / ドメイン / 保存日時 / タグ・メモから読み取れる用途や特徴）
2. 比較表から読み取れる共通点、相違点、および重複・類似候補の整理
3. 目的別の使い分けや優先して確認すべき項目の提案

すべての項目に必ず item ID を引用し、タイトル未取得や詳細不明の項目は推測で埋めず「未取得」「記載なし」として扱ってください。"""

private const val CHATGPT_COMPARE_PROMPT_MARKDOWN = """このあと貼り付ける rinbam.md（単一Markdown）を読み、冒頭の「00_README_FOR_AI.md」の規則に従うこと。

保存されている複数のURLを比較・検討しやすい形式で整理してください。
1. 各項目を並べた比較表の作成（列：item ID / タイトル / ドメイン / 保存日時 / タグ・メモから読み取れる用途や特徴）
2. 比較表から読み取れる共通点、相違点、および重複・類似候補の整理
3. 目的別の使い分けや優先して確認すべき項目の提案

すべての項目に必ず item ID を引用し、タイトル未取得や詳細不明の項目は推測で埋めず「未取得」「記載なし」として扱ってください。"""

private const val CHATGPT_PLAN_PROMPT = """rinbam.zip を読み、00_README_FOR_AI.md の規則に従うこと。

保存されているURL群を消化・活用するための実践的な行動計画を作成してください。
1. テーマ・目的別の分類と、着手すべき優先順位（優先理由も明記）
2. 具体的なステップに分解した行動計画（最初に確認すべき項目、調査・比較すべき項目、実行に移す項目など）
3. 各ステップに対応する item ID の紐付けと、事前の確認事項（タイトル未取得やメモ欠損の確認など）

ZIP内の情報のみに基づいて計画を組み立て、提案するすべてのアクションに該当する item ID を明記してください。"""

private const val CHATGPT_PLAN_PROMPT_MARKDOWN = """このあと貼り付ける rinbam.md（単一Markdown）を読み、冒頭の「00_README_FOR_AI.md」の規則に従うこと。

保存されているURL群を消化・活用するための実践的な行動計画を作成してください。
1. テーマ・目的別の分類と、着手すべき優先順位（優先理由も明記）
2. 具体的なステップに分解した行動計画（最初に確認すべき項目、調査・比較すべき項目、実行に移す項目など）
3. 各ステップに対応する item ID の紐付けと、事前の確認事項（タイトル未取得やメモ欠損の確認など）

ファイル内の情報のみに基づいて計画を組み立て、提案するすべてのアクションに該当する item ID を明記してください。"""

internal fun presetPromptText(
    preset: AiPromptPreset,
    outputFormat: ChatGptExportFormat = ChatGptExportFormat.ZIP,
): String {
    val useMarkdownVariant = outputFormat != ChatGptExportFormat.ZIP
    return when (preset) {
        AiPromptPreset.SUMMARIZE ->
            if (useMarkdownVariant) CHATGPT_SUMMARIZE_PROMPT_MARKDOWN else CHATGPT_SUMMARIZE_PROMPT
        AiPromptPreset.COMPARE ->
            if (useMarkdownVariant) CHATGPT_COMPARE_PROMPT_MARKDOWN else CHATGPT_COMPARE_PROMPT
        AiPromptPreset.PLAN ->
            if (useMarkdownVariant) CHATGPT_PLAN_PROMPT_MARKDOWN else CHATGPT_PLAN_PROMPT
    }
}

internal fun copyPresetPromptToClipboard(
    context: Context,
    preset: AiPromptPreset,
    outputFormat: ChatGptExportFormat = ChatGptExportFormat.ZIP,
) {
    val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
    val clip = ClipData.newPlainText("rinbam-ai-prompt", presetPromptText(preset, outputFormat))
    clipboard.setPrimaryClip(clip)
}

internal const val CHATGPT_ANDROID_PACKAGE = "com.openai.chatgpt"
private const val CACHED_EXPORT_MAX_FILES = 64
private const val CACHED_EXPORT_MAX_AGE_MILLIS = 7L * 24L * 60L * 60L * 1_000L
internal const val BYTES_PER_MIB = 1024 * 1024
internal const val MAX_CHATGPT_ARCHIVE_BYTES = 25 * BYTES_PER_MIB
internal const val EXPORT_COPY_BUFFER_BYTES = 64 * 1024

private val ExportOutputFormat.label: String
    get() = when (this) {
        ExportOutputFormat.ZIP -> "ZIP"
        ExportOutputFormat.JSON -> "JSON"
    }

private val ExportOutputFormat.icon: ImageVector
    get() = when (this) {
        ExportOutputFormat.ZIP -> Icons.Outlined.Archive
        ExportOutputFormat.JSON -> Icons.Outlined.Description
    }
