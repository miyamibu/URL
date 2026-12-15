package jp.mimac.urlsaver

import android.content.Intent
import android.net.Uri
import androidx.core.content.IntentCompat
import androidx.test.core.app.ApplicationProvider
import jp.mimac.urlsaver.data.PreparedExportArchive
import jp.mimac.urlsaver.ui.AiHandoffProvider
import jp.mimac.urlsaver.ui.exportTodayDateInput
import jp.mimac.urlsaver.ui.ChatGptDirectShareOutcome
import jp.mimac.urlsaver.ui.CachedExportFileInfo
import jp.mimac.urlsaver.ui.MAX_CHATGPT_ARCHIVE_BYTES
import jp.mimac.urlsaver.ui.buildChatGptDirectShareIntent
import jp.mimac.urlsaver.ui.cacheExportArchive
import jp.mimac.urlsaver.ui.cachedExportFileNamesToPrune
import jp.mimac.urlsaver.ui.copyPreparedExportArchive
import jp.mimac.urlsaver.ui.isAiSendEnabled
import jp.mimac.urlsaver.ui.shouldFallbackToChatGptChooser
import jp.mimac.urlsaver.ui.shouldShowSharedTagExportPreset
import jp.mimac.urlsaver.ui.writeCachedExportArchive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.io.File
import java.io.ByteArrayOutputStream
import java.io.RandomAccessFile
import java.time.LocalDate
import kotlinx.coroutines.runBlocking

@RunWith(RobolectricTestRunner::class)
class ExportScreenTest {
    @Test
    fun aiHandoffProvider_keepsApprovedOrderAndDestinations() {
        assertEquals(
            listOf(
                AiHandoffProvider.CHAT_GPT,
                AiHandoffProvider.GEMINI,
                AiHandoffProvider.CLAUDE,
                AiHandoffProvider.DEEP_SEEK,
                AiHandoffProvider.MUSE,
            ),
            AiHandoffProvider.entries,
        )
        assertEquals("https://chatgpt.com/", AiHandoffProvider.CHAT_GPT.officialDestination)
        assertEquals("https://gemini.google.com/", AiHandoffProvider.GEMINI.officialDestination)
        assertEquals("https://claude.ai/new", AiHandoffProvider.CLAUDE.officialDestination)
        assertEquals("https://chat.deepseek.com/", AiHandoffProvider.DEEP_SEEK.officialDestination)
        assertEquals("https://muse.ai/", AiHandoffProvider.MUSE.officialDestination)
    }

    @Test
    fun exportTodayDateInput_formatsProvidedDateWithoutStaleFixtureDate() {
        assertEquals("2026-07-09", exportTodayDateInput(LocalDate.of(2026, 7, 9)))
    }

    @Test
    fun shouldShowSharedTagExportPreset_hidesPresetWhenCloudDisabled() {
        assertFalse(shouldShowSharedTagExportPreset(isSharedTagCloudEnabled = false))
    }

    @Test
    fun shouldShowSharedTagExportPreset_keepsPresetWhenCloudEnabled() {
        assertTrue(shouldShowSharedTagExportPreset(isSharedTagCloudEnabled = true))
    }

    @Test
    fun isAiSendEnabled_requiresSelectionAndEligibleTarget() {
        assertFalse(
            isAiSendEnabled(
                selectedTagCount = 0,
                targetCount = 1,
                isPreviewLoading = false,
                isPreparingArchive = false,
            ),
        )
        assertFalse(
            isAiSendEnabled(
                selectedTagCount = 1,
                targetCount = 0,
                isPreviewLoading = false,
                isPreparingArchive = false,
            ),
        )
        assertTrue(
            isAiSendEnabled(
                selectedTagCount = 2,
                targetCount = 3,
                isPreviewLoading = false,
                isPreparingArchive = false,
            ),
        )
    }

    @Test
    fun isAiSendEnabled_blocksWhilePreviewOrArchiveIsBusy() {
        assertFalse(
            isAiSendEnabled(
                selectedTagCount = 1,
                targetCount = 1,
                isPreviewLoading = true,
                isPreparingArchive = false,
            ),
        )
        assertFalse(
            isAiSendEnabled(
                selectedTagCount = 1,
                targetCount = 1,
                isPreviewLoading = false,
                isPreparingArchive = true,
            ),
        )
    }

    @Test
    fun shouldFallbackToChatGptChooser_onlySkipsChooserAfterDirectStart() {
        assertFalse(shouldFallbackToChatGptChooser(ChatGptDirectShareOutcome.STARTED))
        assertTrue(shouldFallbackToChatGptChooser(ChatGptDirectShareOutcome.ACTIVITY_NOT_FOUND))
        assertTrue(shouldFallbackToChatGptChooser(ChatGptDirectShareOutcome.SECURITY_ERROR))
        assertTrue(shouldFallbackToChatGptChooser(ChatGptDirectShareOutcome.OTHER_ERROR))
    }

    @Test
    fun chatGptShareIntent_containsOnlyZipAttachmentAndReadGrant() {
        val context = ApplicationProvider.getApplicationContext<android.content.Context>()
        val archive = preparedArchive("rinbam-chatgpt-test.zip", byteArrayOf(1, 2, 3))
        val uri = Uri.parse("content://${context.packageName}.fileprovider/exports/test.zip")

        val intent = buildChatGptDirectShareIntent(context, archive, uri)

        assertEquals(Intent.ACTION_SEND, intent.action)
        assertEquals("application/zip", intent.type)
        assertEquals("com.openai.chatgpt", intent.`package`)
        assertEquals(uri, IntentCompat.getParcelableExtra(intent, Intent.EXTRA_STREAM, Uri::class.java))
        assertEquals("rinbam-chatgpt-test.zip", intent.getStringExtra(Intent.EXTRA_SUBJECT))
        assertFalse(intent.hasExtra(Intent.EXTRA_TEXT))
        assertTrue(intent.flags and Intent.FLAG_GRANT_READ_URI_PERMISSION != 0)
        assertEquals(1, intent.clipData?.itemCount)
        assertEquals(uri, intent.clipData?.getItemAt(0)?.uri)
    }

    @Test
    fun writeCachedExportArchive_writesBytesOffUiContract() = runBlocking {
        val context = ApplicationProvider.getApplicationContext<android.content.Context>()
        val archive = preparedArchive("rinbam-chatgpt-test.zip", byteArrayOf(9, 8, 7))

        val targetFile = writeCachedExportArchive(context, archive)
        val copied = targetFile.readBytes()

        assertEquals(byteArrayOf(9, 8, 7).toList(), copied.toList())
        assertTrue(targetFile.absolutePath.contains("/cache/exports/"))
    }

    @Test
    fun preparedArchive_streamCopyPreservesContentAndRejectsByteCountDrift() = runBlocking {
        val archive = preparedArchive("rinbam-stream-copy.zip", byteArrayOf(4, 5, 6, 7))
        val output = ByteArrayOutputStream()

        copyPreparedExportArchive(archive, output)

        assertEquals(listOf(4, 5, 6, 7), output.toByteArray().map { it.toInt() })
        archive.file.appendBytes(byteArrayOf(8))
        assertTrue(runCatching { copyPreparedExportArchive(archive, ByteArrayOutputStream()) }.isFailure)
    }

    @Test
    fun cachePrune_neverRemovesCurrentFileBackedArchiveBeforeShare() = runBlocking {
        val context = ApplicationProvider.getApplicationContext<android.content.Context>()
        val exportRoot = File(context.cacheDir, "exports").apply { mkdirs() }
        val sourceDirectory = File(exportRoot, "current-source-${System.nanoTime()}").apply { mkdirs() }
        val sourceFile = File(sourceDirectory, "rinbam-current.zip").apply { writeBytes(byteArrayOf(1, 2, 3)) }
        val archive = PreparedExportArchive(
            fileName = sourceFile.name,
            file = sourceFile,
            byteCount = sourceFile.length(),
            entryCount = 1,
            mimeType = "application/zip",
        )
        val overflowDirectories = (0 until 70).map { index ->
            File(exportRoot, "overflow-${System.nanoTime()}-$index").apply {
                mkdirs()
                setLastModified(1L + index)
            }
        }

        val sharedFile = writeCachedExportArchive(context, archive)

        assertFalse(sourceFile.canonicalFile == sharedFile.canonicalFile)
        assertEquals(sourceFile.readBytes().toList(), sharedFile.readBytes().toList())
        assertTrue(sourceFile.isFile)
        sharedFile.parentFile?.deleteRecursively()
        overflowDirectories.forEach { it.deleteRecursively() }
        sourceDirectory.deleteRecursively()
        Unit
    }

    @Test
    fun exportScreenOwnsNormalCancellationFailureAndDisposeCleanupPaths() {
        val source = File("src/main/java/jp/mimac/urlsaver/ui/ExportScreen.kt").readText()

        assertTrue(source.contains("pendingFileArchive?.let(viewModel::releaseStandardPreparedArchive)"))
        assertTrue(source.contains("viewModel.releaseAllStandardPreparedArchives()"))
        assertTrue(source.contains("viewModel.releaseStandardPreparedArchive(archive)"))
        assertTrue(source.contains("viewModel.releasePreparedChatGptArchive(archive)"))
        assertTrue(source.contains("viewModel.clearPreparedChatGptArchive()"))
        assertTrue(source.contains("finally"))
    }

    @Test
    fun cacheExportArchive_rejectsOversizedChatGptArchive() = runBlocking {
        val context = ApplicationProvider.getApplicationContext<android.content.Context>()
        val oversizedFile = File.createTempFile("rinbam-chatgpt-too-large", ".zip").apply {
            RandomAccessFile(this, "rw").use { output ->
                output.setLength((MAX_CHATGPT_ARCHIVE_BYTES + 1).toLong())
            }
            deleteOnExit()
        }
        val archive = PreparedExportArchive(
            fileName = "rinbam.zip",
            file = oversizedFile,
            byteCount = oversizedFile.length(),
            entryCount = 1,
            mimeType = "application/zip",
        )

        var failed = false
        try {
            cacheExportArchive(context, archive)
        } catch (error: IllegalArgumentException) {
            failed = error.message?.contains("25 MiB") == true
        }
        assertTrue(failed)
    }

    @Test
    fun cacheExportArchive_rejectsOversizedSingleMarkdownArchive() = runBlocking {
        val context = ApplicationProvider.getApplicationContext<android.content.Context>()
        val oversizedFile = File.createTempFile("rinbam-chatgpt-too-large", ".md").apply {
            RandomAccessFile(this, "rw").use { output ->
                output.setLength((MAX_CHATGPT_ARCHIVE_BYTES + 1).toLong())
            }
            deleteOnExit()
        }
        val archive = PreparedExportArchive(
            fileName = "rinbam.md",
            file = oversizedFile,
            byteCount = oversizedFile.length(),
            entryCount = 1,
            mimeType = "text/markdown",
        )

        var failed = false
        try {
            cacheExportArchive(context, archive)
        } catch (error: IllegalArgumentException) {
            failed = error.message?.contains("25 MiB") == true
        }
        assertTrue(failed)
    }

    @Test
    fun chatGptExportScreenSource_keepsFormatSwitchWithinAiHandoffContract() {
        val source = File("src/main/java/jp/mimac/urlsaver/ui/ExportScreen.kt").readText()

        // 項目4: 形式スイッチUIはAI共有画面内にのみ存在し、対象集合は形式に依存しない
        assertTrue(source.contains("ExportSectionLabel(\"書き出し形式\")"))
        assertTrue(source.contains("onSelectFormat: (ChatGptExportFormat) -> Unit"))
        assertTrue(source.contains("viewModel.selectChatGptFormat(format)"))
        assertTrue(source.contains("fullCopyAvailable = viewModel.isChatGptFullCopyAvailable()"))
        assertTrue(source.contains("displayedFormat = uiState.selectedFormat"))
        // 全文コピーは共有シートを開かずクリップボードへ
        assertTrue(source.contains("copyFullTextExportToClipboard(context, archive, uiState.selectedPreset)"))
        assertTrue(source.contains("viewModel.markChatGptFullCopyCompleted(archive.entryCount)"))
        // サイズ目安は選択中の形式に連動
        assertTrue(source.contains("推定サイズ(ZIP): "))
        assertTrue(source.contains("推定サイズ(単一Markdown): "))
        // 既定の送信導線（ZIP共有）はそのまま維持する
        assertTrue(source.contains("ChatGPT用ZIPを共有"))
        assertTrue(source.contains("ChatGPT用Markdownを共有"))
    }

    @Test
    fun backupSectionSource_keepsBackupContractVisible() {
        val source = File("src/main/java/jp/mimac/urlsaver/ui/ExportScreen.kt").readText()

        // 項目A: バックアップUIは個人データ警告を常に表示し、専用のファイル名・MIMEでSAF保存する
        assertTrue(source.contains("BackupRepository.BACKUP_PERSONAL_DATA_WARNING"))
        assertTrue(source.contains("ExportSectionLabel(\"バックアップと復元\")"))
        assertTrue(source.contains("Text(\"バックアップを作成\")"))
        assertTrue(source.contains("Text(\"バックアップを復元\")"))
        // 復元結果は 追加／更新／スキップ／失敗 の件数表示
        assertTrue(source.contains("追加\${result.added}件・更新\${result.merged}件・"))
        assertTrue(source.contains("スキップ\${result.skipped}件・失敗\${result.failed}件"))
        // 準備済みバックアップはSAFの保存先選択を経由する
        assertTrue(source.contains("backupDocumentLauncher.launch(archive.fileName)"))
        assertTrue(source.contains("viewModel::releasePreparedBackupArchive"))
        // 復元はOpenDocumentで application/zip を選ばせる
        assertTrue(source.contains("ActivityResultContracts.OpenDocument()"))
        assertTrue(source.contains("backupRestoreLauncher.launch(arrayOf(BackupRepository.BACKUP_MIME_TYPE))"))
    }

    @Test
    fun backupViewModelSource_restoresWithResultCountsAndNeverLeaksPreparedArchive() {
        val source = File("src/main/java/jp/mimac/urlsaver/ui/ExportViewModel.kt").readText()

        // 項目A: 復元は件数を返し、準備済みアーカイブの破棄経路が揃っている
        assertTrue(source.contains("val backupRepository: BackupRepository? = null"))
        assertTrue(source.contains("fun requestBackup()"))
        assertTrue(source.contains("fun restoreBackup(input: java.io.InputStream"))
        assertTrue(source.contains("backupUiStateFlow.value.preparedBackupArchive?.let { archive ->"))
        assertTrue(source.contains("backupRepository?.releasePreparedArchive(archive)"))
    }

    private fun preparedArchive(fileName: String, bytes: ByteArray): PreparedExportArchive {
        val file = File.createTempFile("rinbam-export-screen", ".tmp").apply {
            writeBytes(bytes)
            deleteOnExit()
        }
        return PreparedExportArchive(
            fileName = fileName,
            file = file,
            byteCount = file.length(),
            entryCount = 1,
            mimeType = "application/zip",
        )
    }

    @Test
    fun cachedExportPruning_keepsRecentRecipientsAndRemovesOnlyExpiredOrOverflowFiles() {
        val files = listOf(
            CachedExportFileInfo(name = "expired.zip", lastModified = 1_000L),
            CachedExportFileInfo(name = "oldest-recent.zip", lastModified = 9_100L),
            CachedExportFileInfo(name = "recent.zip", lastModified = 9_500L),
            CachedExportFileInfo(name = "newest.zip", lastModified = 9_900L),
        )

        assertEquals(
            setOf("expired.zip", "oldest-recent.zip"),
            cachedExportFileNamesToPrune(
                files = files,
                nowEpochMillis = 10_000L,
                maxAgeMillis = 2_000L,
                maxRetainedFiles = 2,
            ),
        )
    }
}
