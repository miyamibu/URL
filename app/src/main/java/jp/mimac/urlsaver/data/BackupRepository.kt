package jp.mimac.urlsaver.data

import androidx.room.withTransaction
import jp.mimac.urlsaver.domain.ContentContext
import jp.mimac.urlsaver.domain.LimitResult
import jp.mimac.urlsaver.domain.MetadataBodyKind
import jp.mimac.urlsaver.domain.MetadataError
import jp.mimac.urlsaver.domain.MetadataState
import jp.mimac.urlsaver.domain.RecordState
import jp.mimac.urlsaver.domain.ServiceType
import jp.mimac.urlsaver.domain.SharedTagScope
import jp.mimac.urlsaver.domain.UrlRules
import jp.mimac.urlsaver.domain.normalizeSharedTagName
import jp.mimac.urlsaver.domain.validateSharedTagName
import jp.mimac.urlsaver.util.AppClock
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.io.BufferedOutputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.InputStream
import java.io.OutputStream
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.UUID
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream

/**
 * 項目A: 本物のバックアップ／復元。
 *
 * 既存のエクスポート（AI共有・移行用）とは異なり、バックアップは
 * 保存済みURL・タイトル・メモ・自作タグ・状態（アーカイブ含む）を
 * そのまま含む単一ZIPファイル（`rinbam-backup-<timestamp>.zip`）。
 * 個人データを含むため、UIは書き出し時に [BACKUP_PERSONAL_DATA_WARNING]
 * を必ず表示する。
 *
 * 復元は:
 * - 形式（`backup.json` の format/version）を検証してから読み込む
 * - `normalizedUrl`（+ 従来の https→http ペア）でマージする
 * - 既存データのユーザー編集（userTitle・memo）を優先し、黙って上書きしない
 * - 追加／更新／スキップ／失敗の件数を結果として返す
 */
data class BackupRestoreResult(
    val added: Int,
    val merged: Int,
    val skipped: Int,
    val failed: Int,
)

class BackupFormatException(
    val reason: BackupFormatFailureReason,
    message: String,
) : IllegalArgumentException(message)

enum class BackupFormatFailureReason {
    INVALID_FORMAT,
    UNSUPPORTED_VERSION,
    TOO_LARGE,
}

interface BackupRepository {
    /** 全エントリ（ローカル由来・アーカイブ済み含む）と自作タグのバックアップを作成する。 */
    suspend fun prepareBackup(): PreparedExportArchive

    /** バックアップを読み込んで現在のデータへマージする。形式不正は例外。 */
    suspend fun restoreBackup(input: InputStream): BackupRestoreResult

    fun releasePreparedArchive(archive: PreparedExportArchive): Boolean = false

    companion object {
        const val BACKUP_FORMAT = "rinbam-backup"
        const val BACKUP_VERSION = 1
        const val BACKUP_ENTRY_NAME = "backup.json"
        const val BACKUP_FILE_NAME_PREFIX = "rinbam-backup-"
        const val BACKUP_FILE_EXTENSION = "zip"
        const val BACKUP_MIME_TYPE = "application/zip"

        /** 復元で一度に受け付けるエントリ数の上限（異常なファイルからの保護）。 */
        const val BACKUP_MAX_ENTRY_COUNT = 100_000

        /** バックアップ書き出しのサイズ上限（圧縮後）。 */
        const val BACKUP_MAX_ARCHIVE_BYTES = 256L * 1024L * 1024L

        /** 復元時に許容する backup.json の展開サイズ上限。 */
        const val BACKUP_MAX_DECOMPRESSED_BYTES = 512L * 1024L * 1024L

        /** UIが書き出し時に必ず表示する個人データに関する注意文言。 */
        const val BACKUP_PERSONAL_DATA_WARNING =
            "バックアップには、保存したURL・タイトル・メモ・タグなどの個人データがすべて含まれます。大切に保管し、共有の範囲には十分注意してください。"

        const val BACKUP_INVALID_FORMAT_MESSAGE =
            "バックアップファイルを読み込めませんでした。このファイルはりんばむのバックアップ形式ではありません。"

        const val BACKUP_UNSUPPORTED_VERSION_MESSAGE =
            "このバックアップファイルの形式バージョンは対応していません。アプリを最新版に更新してからもう一度お試しください。"

        const val BACKUP_TOO_LARGE_MESSAGE =
            "バックアップファイルが大きすぎて読み込めませんでした。"
    }
}

class DefaultBackupRepository(
    private val database: AppDatabase,
    private val urlEntryDao: UrlEntryDao,
    private val tagDao: TagDao,
    private val clock: AppClock,
    private val appVersion: String,
    private val usageSummaryDataSource: UsageSummaryDataSource,
    private val scheduler: MetadataScheduler? = null,
    private val json: Json = Json {
        prettyPrint = true
        encodeDefaults = true
        ignoreUnknownKeys = true
    },
    private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
    private val computationDispatcher: CoroutineDispatcher = Dispatchers.Default,
    private val archiveDirectory: File = File(
        System.getProperty("java.io.tmpdir"),
        "rinbam-export-work",
    ),
    private val maximumBackupArchiveBytes: Long = BackupRepository.BACKUP_MAX_ARCHIVE_BYTES,
    private val archiveWriteCheckpoint: suspend () -> Unit = {
        currentCoroutineContext().ensureActive()
    },
    private val ownershipMarkerWriter: (File) -> Unit = { marker ->
        marker.writeText(BACKUP_OWNERSHIP_MARKER_CONTENT)
    },
) : BackupRepository {

    override suspend fun prepareBackup(): PreparedExportArchive {
        val snapshot = withContext(ioDispatcher) {
            database.withTransaction {
                val allEntries = urlEntryDao.loadAllEntries()
                    .filter { entry -> entry.localProvenanceCount > 0 }
                val localTagNamesById = tagDao.getVisibleTagsWithCount(null)
                    .filter { tag -> tag.scope == SharedTagScope.LOCAL_ONLY }
                    .associate { tag -> tag.id to tag.name }
                val tagNamesByEntryId = allEntries.map { it.id }
                    .chunked(BACKUP_QUERY_CHUNK_SIZE)
                    .flatMap { entryIds -> tagDao.getActiveLocalCrossRefsForEntries(entryIds) }
                    .groupBy { ref -> ref.entryId }
                    .mapValues { (_, refs) ->
                        refs.mapNotNull { ref -> localTagNamesById[ref.tagId] }
                            .distinct()
                            .sorted()
                    }
                BackupDatabaseSnapshot(
                    // 紐づきが無いタグも含めて自作タグ名を保全対象にする。
                    tagNames = localTagNamesById.values.distinct().sorted(),
                    entries = allEntries.map { entry ->
                        entry.toBackupEntryDocument(
                            tagNames = tagNamesByEntryId[entry.id].orEmpty(),
                        )
                    },
                )
            }
        }

        return withContext(computationDispatcher) {
            archiveWriteCheckpoint()
            val createdAt = clock.nowEpochMillis()
            val manifest = BackupManifestDocument(
                format = BackupRepository.BACKUP_FORMAT,
                version = BackupRepository.BACKUP_VERSION,
                generatedAt = Instant.ofEpochMilli(createdAt).toString(),
                appVersion = appVersion,
                entryCount = snapshot.entries.size,
                tagCount = snapshot.tagNames.size,
            )
            val document = BackupDocument(
                manifest = manifest,
                tags = snapshot.tagNames,
                entries = snapshot.entries,
            )
            val fileName = buildBackupFileName(createdAt)
            val archiveFile = writeBackupArchive(fileName) { output ->
                ZipOutputStream(output).use { zip ->
                    zip.putNextEntry(ZipEntry(BackupRepository.BACKUP_ENTRY_NAME))
                    zip.write(json.encodeToString(document).toByteArray(Charsets.UTF_8))
                    zip.closeEntry()
                }
                archiveWriteCheckpoint()
            }

            PreparedExportArchive(
                fileName = fileName,
                file = archiveFile,
                byteCount = archiveFile.length(),
                entryCount = snapshot.entries.size,
                mimeType = BackupRepository.BACKUP_MIME_TYPE,
            )
        }
    }

    override suspend fun restoreBackup(input: InputStream): BackupRestoreResult {
        val document = withContext(ioDispatcher) {
            parseBackupDocument(input)
        }
        return database.withTransaction {
            persistBackupDocument(document)
        }
    }

    override fun releasePreparedArchive(archive: PreparedExportArchive): Boolean {
        return runCatching {
            val canonicalRoot = archiveDirectory.canonicalFile
            val canonicalFile = archive.file.canonicalFile
            val operationDirectory = canonicalFile.parentFile?.canonicalFile ?: return false
            val operationId = runCatching { UUID.fromString(operationDirectory.name) }.getOrNull()
                ?: return false
            if (operationId.toString() != operationDirectory.name) return false
            if (operationDirectory.parentFile?.canonicalFile != canonicalRoot) return false
            val safeFileName = File(archive.fileName).name
            if (canonicalFile != File(operationDirectory, safeFileName).canonicalFile) return false
            val ownershipMarker = File(operationDirectory, BACKUP_OWNERSHIP_MARKER_FILE)
            if (!ownershipMarker.isFile || ownershipMarker.readText() != BACKUP_OWNERSHIP_MARKER_CONTENT) {
                return false
            }
            operationDirectory.deleteRecursively() && !operationDirectory.exists()
        }.getOrDefault(false)
    }

    private suspend fun parseBackupDocument(input: InputStream): BackupDocument {
        return withContext(ioDispatcher) {
            input.use { stream ->
                ZipInputStream(stream).use { zip ->
                    var document: BackupDocument? = null
                    val parseResult = runCatching {
                        while (true) {
                            val entry = zip.nextEntry ?: break
                            if (entry.name == BackupRepository.BACKUP_ENTRY_NAME && document == null) {
                                document = decodeBackupDocument(readBackupEntryBytes(zip))
                            }
                            zip.closeEntry()
                        }
                    }
                    when (val error = parseResult.exceptionOrNull()) {
                        null -> Unit
                        is BackupFormatException -> throw error
                        is CancellationException -> throw error
                        // ZIP破損・CRC不正などは「形式不正」に束ねる。
                        else -> throw backupFormatError(
                            reason = BackupFormatFailureReason.INVALID_FORMAT,
                            message = BackupRepository.BACKUP_INVALID_FORMAT_MESSAGE,
                        )
                    }
                    document ?: throw backupFormatError(
                        reason = BackupFormatFailureReason.INVALID_FORMAT,
                        message = BackupRepository.BACKUP_INVALID_FORMAT_MESSAGE,
                    )
                }
            }
        }
    }

    private fun readBackupEntryBytes(zip: InputStream): ByteArray {
        val output = ByteArrayOutputStream(BACKUP_INITIAL_ENTRY_BUFFER_BYTES)
        val buffer = ByteArray(BACKUP_READ_CHUNK_BYTES)
        var totalBytes = 0L
        while (true) {
            val count = zip.read(buffer)
            if (count < 0) break
            totalBytes += count
            if (totalBytes > BackupRepository.BACKUP_MAX_DECOMPRESSED_BYTES) {
                throw backupFormatError(
                    reason = BackupFormatFailureReason.TOO_LARGE,
                    message = BackupRepository.BACKUP_TOO_LARGE_MESSAGE,
                )
            }
            output.write(buffer, 0, count)
        }
        return output.toByteArray()
    }

    private fun decodeBackupDocument(bytes: ByteArray): BackupDocument {
        val document = runCatching {
            json.decodeFromString(BackupDocument.serializer(), bytes.toString(Charsets.UTF_8))
        }.getOrElse {
            throw backupFormatError(
                reason = BackupFormatFailureReason.INVALID_FORMAT,
                message = BackupRepository.BACKUP_INVALID_FORMAT_MESSAGE,
            )
        }
        if (document.manifest.format != BackupRepository.BACKUP_FORMAT) {
            throw backupFormatError(
                reason = BackupFormatFailureReason.INVALID_FORMAT,
                message = BackupRepository.BACKUP_INVALID_FORMAT_MESSAGE,
            )
        }
        if (document.manifest.version != BackupRepository.BACKUP_VERSION) {
            throw backupFormatError(
                reason = BackupFormatFailureReason.UNSUPPORTED_VERSION,
                message = BackupRepository.BACKUP_UNSUPPORTED_VERSION_MESSAGE,
            )
        }
        if (
            document.entries.size > BackupRepository.BACKUP_MAX_ENTRY_COUNT ||
            document.manifest.entryCount != document.entries.size
        ) {
            throw backupFormatError(
                reason = BackupFormatFailureReason.INVALID_FORMAT,
                message = BackupRepository.BACKUP_INVALID_FORMAT_MESSAGE,
            )
        }
        return document
    }

    private suspend fun persistBackupDocument(document: BackupDocument): BackupRestoreResult {
        val now = clock.nowEpochMillis()
        val tagIdsByName = mutableMapOf<String, Long>()
        // バックアップ内の重複行（同一 normalizedUrl）を検出するための記録。
        val seenNormalizedUrls = HashSet<String>()
        var added = 0
        var merged = 0
        var skipped = 0
        var failed = 0

        // 紐づきのない自作タグも復元対象として残す。
        document.tags.forEach { rawTagName ->
            resolveOrCreateLocalTag(rawTagName, tagIdsByName, now)
        }

        document.entries.forEach { entryDocument ->
            val entity = entryDocument.toRestorableEntity() ?: run {
                failed += 1
                return@forEach
            }
            if (seenNormalizedUrls.contains(entity.normalizedUrl)) {
                // バックアップ内で正規化URLが重複している行は失敗扱いにする（黙って上書きしない）。
                failed += 1
                return@forEach
            }
            seenNormalizedUrls.add(entity.normalizedUrl)
            when (val existing = findExistingEntry(entity.normalizedUrl)) {
                null -> {
                    val limitResult = usageSummaryDataSource.limitChecker
                        .checkCanSavePersonalUrl(usageSummaryDataSource.getUsageSummary())
                    if (limitResult is LimitResult.Blocked) {
                        failed += 1
                        return@forEach
                    }
                    val insertedId = urlEntryDao.insert(entity)
                    added += 1
                    assignLocalTags(
                        entryId = insertedId,
                        tagNames = entryDocument.tagNames,
                        tagIdsByName = tagIdsByName,
                        now = now,
                    )
                    maybeEnqueueMetadata(entity.copy(id = insertedId), now)
                }

                else -> {
                    var updated = existing
                    var changed = false
                    if (updated.localProvenanceCount <= 0) {
                        // 既存の保存契約（共有のみエントリの昇格）に従う。
                        val limitResult = usageSummaryDataSource.limitChecker
                            .checkCanSavePersonalUrl(usageSummaryDataSource.getUsageSummary())
                        if (limitResult is LimitResult.Blocked) {
                            failed += 1
                            return@forEach
                        }
                        updated = updated.copy(
                            localProvenanceCount = 1,
                            recordState = RecordState.ACTIVE,
                            archivedAt = null,
                            pendingDeletionUntil = null,
                            updatedAt = now,
                        )
                        changed = true
                    }
                    val backupUserTitle = UrlRules.normalizeUserTitle(entryDocument.userTitle)
                    if (updated.userTitle.isNullOrBlank() && backupUserTitle != null) {
                        updated = updated.copy(
                            userTitle = backupUserTitle,
                            updatedAt = now,
                        )
                        changed = true
                    }
                    val backupMemo = normalizeRestoredMemo(entryDocument.memo)
                    if (updated.memo.isBlank() && backupMemo.isNotBlank()) {
                        updated = updated.copy(
                            memo = backupMemo,
                            updatedAt = now,
                        )
                        changed = true
                    }
                    val existingTagIds = tagDao
                        .getActiveLocalCrossRefsForEntries(listOf(updated.id))
                        .mapTo(mutableSetOf()) { ref -> ref.tagId }
                    val newTagIds = entryDocument.tagNames
                        .mapNotNull { rawTagName ->
                            resolveOrCreateLocalTag(rawTagName, tagIdsByName, now)
                        }
                        .filterNot { tagId -> tagId in existingTagIds }
                    if (!changed && newTagIds.isEmpty()) {
                        skipped += 1
                        return@forEach
                    }
                    merged += 1
                    urlEntryDao.update(updated)
                    newTagIds.forEach { tagId ->
                        tagDao.insertCrossRef(
                            TagUrlCrossRef(
                                tagId = tagId,
                                entryId = updated.id,
                                createdAt = now,
                            ),
                        )
                    }
                    maybeEnqueueMetadata(updated, now)
                }
            }
        }

        return BackupRestoreResult(
            added = added,
            merged = merged,
            skipped = skipped,
            failed = failed,
        )
    }

    private suspend fun findExistingEntry(normalizedUrl: String): UrlEntryEntity? {
        urlEntryDao.findByNormalizedUrl(normalizedUrl)?.let { return it }
        val legacyHttpTwin = UrlRules.toLegacyHttpTwin(normalizedUrl) ?: return null
        return urlEntryDao.findByNormalizedUrl(legacyHttpTwin)
    }

    private suspend fun resolveOrCreateLocalTag(
        rawName: String,
        cache: MutableMap<String, Long>,
        now: Long,
    ): Long? {
        val normalized = normalizeSharedTagName(rawName)
        if (validateSharedTagName(normalized) != null) return null
        cache[normalized]?.let { return it }
        val existing = tagDao.findLocalTagByName(normalized)
        val tagId = existing?.id ?: tagDao.insertTag(
            TagEntity(
                name = normalized,
                createdAt = now,
            ),
        )
        cache[normalized] = tagId
        return tagId
    }

    private suspend fun assignLocalTags(
        entryId: Long,
        tagNames: List<String>,
        tagIdsByName: MutableMap<String, Long>,
        now: Long,
    ) {
        tagNames.forEach { rawTagName ->
            val tagId = resolveOrCreateLocalTag(rawTagName, tagIdsByName, now) ?: return@forEach
            tagDao.insertCrossRef(
                TagUrlCrossRef(
                    tagId = tagId,
                    entryId = entryId,
                    createdAt = now,
                ),
            )
        }
    }

    private suspend fun maybeEnqueueMetadata(entity: UrlEntryEntity, now: Long) {
        val shouldEnqueue = when (entity.metadataState) {
            MetadataState.READY -> false
            MetadataState.UNAVAILABLE -> false
            MetadataState.FAILED -> true
            MetadataState.PENDING -> entity.metadataRequestedAt == null && entity.metadataFetchedAt == null
        }
        if (!shouldEnqueue) return
        if (entity.metadataState == MetadataState.PENDING || entity.metadataState == MetadataState.FAILED) {
            urlEntryDao.markMetadataPending(entity.id, now)
        }
        runCatching { scheduler?.enqueueMetadata(entity.id) }
    }

    private fun normalizeRestoredMemo(raw: String): String {
        val memo = UrlRules.normalizeMemo(raw)
        if (memo.isBlank()) return ""
        return if (UrlRules.isMemoLengthValid(memo)) memo else memo.take(2000)
    }

    private fun UrlEntryEntity.toBackupEntryDocument(
        tagNames: List<String>,
    ): BackupEntryDocument {
        return BackupEntryDocument(
            originalUrl = originalUrl,
            normalizedUrl = normalizedUrl,
            displayUrl = displayUrl,
            openUrl = openUrl,
            normalizedHost = normalizedHost,
            rawSourceHost = rawSourceHost,
            serviceType = serviceType.name,
            contentContext = contentContext.name,
            userTitle = userTitle,
            fetchedTitle = fetchedTitle,
            fetchedAuthorName = fetchedAuthorName,
            fetchedBody = fetchedBody,
            fetchedBodyKind = fetchedBodyKind?.name,
            bodySummary = bodySummary,
            description = description,
            memo = memo,
            thumbnailUrl = thumbnailUrl,
            badgeImageUrl = badgeImageUrl,
            canonicalId = canonicalId,
            localProvenanceCount = localProvenanceCount,
            metadataState = metadataState.name,
            metadataError = metadataError?.name,
            metadataRequestedAt = metadataRequestedAt,
            metadataFetchedAt = metadataFetchedAt,
            recordState = recordState.name,
            createdAt = createdAt,
            updatedAt = updatedAt,
            archivedAt = archivedAt,
            tagNames = tagNames,
        )
    }

    private fun BackupEntryDocument.toRestorableEntity(): UrlEntryEntity? {
        val decodedServiceType = decodeEnumValue(ServiceType.entries, serviceType) ?: return null
        val decodedContentContext = decodeEnumValue(ContentContext.entries, contentContext) ?: return null
        val decodedRecordState = decodeEnumValue(RecordState.entries, recordState) ?: return null
        val decodedMetadataState = decodeEnumValue(MetadataState.entries, metadataState) ?: return null
        val decodedMetadataError = when {
            metadataError == null -> null
            else -> decodeEnumValue(MetadataError.entries, metadataError) ?: return null
        }
        val decodedBodyKind = when {
            fetchedBodyKind == null -> null
            else -> decodeEnumValue(MetadataBodyKind.entries, fetchedBodyKind) ?: return null
        }
        // 削除猶予は一時状態のため復元しない。アーカイブ状態だけを保全する。
        val effectiveRecordState: RecordState
        val effectiveArchivedAt: Long?
        when (decodedRecordState) {
            RecordState.PENDING_DELETE -> {
                effectiveRecordState = if (archivedAt != null) RecordState.ARCHIVED else RecordState.ACTIVE
                effectiveArchivedAt = archivedAt
            }
            RecordState.ACTIVE -> {
                effectiveRecordState = RecordState.ACTIVE
                effectiveArchivedAt = null
            }
            RecordState.ARCHIVED -> {
                effectiveRecordState = RecordState.ARCHIVED
                effectiveArchivedAt = archivedAt ?: createdAt
            }
        }
        return UrlEntryEntity(
            originalUrl = originalUrl,
            normalizedUrl = normalizedUrl,
            displayUrl = displayUrl,
            openUrl = openUrl,
            normalizedHost = normalizedHost,
            rawSourceHost = rawSourceHost,
            collectionId = DEFAULT_COLLECTION_ID,
            serviceType = decodedServiceType,
            contentContext = decodedContentContext,
            userTitle = UrlRules.normalizeUserTitle(userTitle),
            fetchedTitle = fetchedTitle,
            fetchedAuthorName = fetchedAuthorName,
            fetchedBody = fetchedBody,
            fetchedBodyKind = decodedBodyKind,
            bodySummary = bodySummary,
            description = description,
            memo = normalizeRestoredMemo(memo),
            thumbnailUrl = thumbnailUrl,
            badgeImageUrl = badgeImageUrl,
            canonicalId = canonicalId,
            localProvenanceCount = localProvenanceCount.coerceAtLeast(1),
            sharedReferenceCount = 0,
            metadataState = decodedMetadataState,
            metadataError = decodedMetadataError,
            metadataRequestedAt = metadataRequestedAt,
            metadataFetchedAt = metadataFetchedAt,
            recordState = effectiveRecordState,
            createdAt = createdAt,
            updatedAt = updatedAt,
            archivedAt = effectiveArchivedAt,
            pendingDeletionUntil = null,
        )
    }

    /**
     * 正準の列挙子名（Android `.name` = 大文字形）を受入れる。
     * iOS側の ServiceType/ContentContext は lowercase rawValue で書き出すため、
     * 互換向けとして余分な `_` を除いた大文字小文字区別なし比較も許容する。
     */
    private fun <T : Enum<T>> decodeEnumValue(values: List<T>, canonical: String): T? {
        values.firstOrNull { enumEntry -> enumEntry.name == canonical }?.let { return it }
        val normalized = canonical.replace("_", "")
        return values.firstOrNull { enumEntry ->
            enumEntry.name.replace("_", "").equals(normalized, ignoreCase = true)
        }
    }

    private fun buildBackupFileName(createdAt: Long): String {
        val timestamp = BACKUP_FILE_TIMESTAMP_FORMAT.format(
            Instant.ofEpochMilli(createdAt).atZone(ZoneId.systemDefault()),
        )
        return "${BackupRepository.BACKUP_FILE_NAME_PREFIX}$timestamp" +
            ".${BackupRepository.BACKUP_FILE_EXTENSION}"
    }

    private suspend fun writeBackupArchive(
        fileName: String,
        writer: suspend (OutputStream) -> Unit,
    ): File = withContext(ioDispatcher) {
        archiveDirectory.mkdirs()
        check(archiveDirectory.isDirectory) { "バックアップ用の一時領域を準備できませんでした。" }
        val operationDirectory = File(archiveDirectory, UUID.randomUUID().toString())
        check(operationDirectory.mkdirs()) { "バックアップ用の一時領域を準備できませんでした。" }
        val outputFile = File(operationDirectory, File(fileName).name)
        try {
            ownershipMarkerWriter(File(operationDirectory, BACKUP_OWNERSHIP_MARKER_FILE))
            FileOutputStream(outputFile).use { fileOutput ->
                val limitedOutput = SizeLimitedExportOutputStream(fileOutput, maximumBackupArchiveBytes)
                BufferedOutputStream(limitedOutput, BACKUP_STREAM_BUFFER_BYTES).use { bufferedOutput ->
                    writer(bufferedOutput)
                }
            }
            archiveWriteCheckpoint()
            outputFile
        } catch (cancellation: CancellationException) {
            operationDirectory.deleteRecursively()
            throw cancellation
        } catch (_: ExportArchiveSizeLimitExceededException) {
            operationDirectory.deleteRecursively()
            throw IllegalArgumentException(
                "バックアップが大きすぎます（上限 " +
                    (maximumBackupArchiveBytes / BYTES_PER_MIB) +
                    " MiB）。保存件数を整理してからもう一度お試しください。",
            )
        } catch (error: Throwable) {
            operationDirectory.deleteRecursively()
            throw error
        }
    }

    private fun backupFormatError(
        reason: BackupFormatFailureReason,
        message: String,
    ): BackupFormatException = BackupFormatException(reason, message)

    private data class BackupDatabaseSnapshot(
        val tagNames: List<String>,
        val entries: List<BackupEntryDocument>,
    )

    private companion object {
        const val BACKUP_QUERY_CHUNK_SIZE = 500
        const val BACKUP_STREAM_BUFFER_BYTES = 64 * 1024
        const val BACKUP_READ_CHUNK_BYTES = 64 * 1024
        const val BACKUP_INITIAL_ENTRY_BUFFER_BYTES = 64 * 1024
        const val BYTES_PER_MIB = 1024 * 1024

        /**
         * DefaultExportRepository と同じ一時ディレクトリ所有マーカー。
         * 同一ディレクトリ慣行（rinbam-owned-temporary-export-v1）を共有することで
         * どちらのリポジトリも同じ安全な削除検査を適用できる。
         */
        const val BACKUP_OWNERSHIP_MARKER_FILE = ".rinbam-export-owner-v1"
        const val BACKUP_OWNERSHIP_MARKER_CONTENT = "rinbam-owned-temporary-export-v1"
        val BACKUP_FILE_TIMESTAMP_FORMAT: DateTimeFormatter =
            DateTimeFormatter.ofPattern("yyyyMMdd-HHmmss")
    }
}

@Serializable
private data class BackupManifestDocument(
    val format: String,
    val version: Int,
    val generatedAt: String,
    val appVersion: String,
    val entryCount: Int,
    val tagCount: Int,
)

@Serializable
private data class BackupEntryDocument(
    val originalUrl: String,
    val normalizedUrl: String,
    val displayUrl: String,
    val openUrl: String,
    val normalizedHost: String,
    val rawSourceHost: String,
    val serviceType: String,
    val contentContext: String,
    val userTitle: String? = null,
    val fetchedTitle: String? = null,
    val fetchedAuthorName: String? = null,
    val fetchedBody: String? = null,
    val fetchedBodyKind: String? = null,
    val bodySummary: String? = null,
    val description: String? = null,
    val memo: String = "",
    val thumbnailUrl: String? = null,
    val badgeImageUrl: String? = null,
    val canonicalId: String? = null,
    val localProvenanceCount: Int = 1,
    val metadataState: String,
    val metadataError: String? = null,
    val metadataRequestedAt: Long? = null,
    val metadataFetchedAt: Long? = null,
    val recordState: String,
    val createdAt: Long,
    val updatedAt: Long,
    val archivedAt: Long? = null,
    val tagNames: List<String> = emptyList(),
)

@Serializable
private data class BackupDocument(
    val manifest: BackupManifestDocument,
    val tags: List<String>,
    val entries: List<BackupEntryDocument>,
)
