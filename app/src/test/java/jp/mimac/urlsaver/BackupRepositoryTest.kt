package jp.mimac.urlsaver

import android.content.Context
import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import jp.mimac.urlsaver.data.AppDatabase
import jp.mimac.urlsaver.data.BackupFormatFailureReason
import jp.mimac.urlsaver.data.BackupFormatException
import jp.mimac.urlsaver.data.BackupRepository
import jp.mimac.urlsaver.data.BackupRestoreResult
import jp.mimac.urlsaver.data.DefaultBackupRepository
import jp.mimac.urlsaver.data.PreparedExportArchive
import jp.mimac.urlsaver.data.TagEntity
import jp.mimac.urlsaver.data.TagUrlCrossRef
import jp.mimac.urlsaver.data.UrlEntryEntity
import jp.mimac.urlsaver.domain.ContentContext
import jp.mimac.urlsaver.domain.FeatureEntitlements
import jp.mimac.urlsaver.domain.LimitChecker
import jp.mimac.urlsaver.domain.MetadataBodyKind
import jp.mimac.urlsaver.domain.MetadataState
import jp.mimac.urlsaver.domain.PlanLimits
import jp.mimac.urlsaver.domain.PlanType
import jp.mimac.urlsaver.domain.RecordState
import jp.mimac.urlsaver.domain.ServiceType
import jp.mimac.urlsaver.data.UsageSummaryDataSource
import jp.mimac.urlsaver.domain.UsageSummary
import jp.mimac.urlsaver.util.AppClock
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream
import kotlin.io.path.createTempDirectory

@RunWith(RobolectricTestRunner::class)
class BackupRepositoryTest {

    private lateinit var db: AppDatabase
    private val clock = FakeClock(1_714_000_000_000L)
    private val entitlements = FeatureEntitlements(
        planType = PlanType.FREE,
        limits = PlanLimits(
            personalUrlLimit = 100,
            normalTagLimit = 5,
            sharedTagLimit = 1,
            sharedTagUrlLimitPerTag = 10,
        ),
        subscriptionEnabled = false,
        shouldShowAds = false,
        exportEnabled = true,
        sharedSyncEnabled = true,
    )

    @Before
    fun setUp() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        db = Room.inMemoryDatabaseBuilder(context, AppDatabase::class.java)
            .allowMainThreadQueries()
            .build()
    }

    @After
    fun tearDown() {
        db.close()
    }

    @Test
    fun prepareBackup_fileNameAndArchiveContract() = runBlocking {
        insertEntry(buildEntry(normalizedUrl = "https://example.com/1"))
        val repository = createRepository()
        val archive = repository.prepareBackup()

        assertTrue(archive.fileName.startsWith(BackupRepository.BACKUP_FILE_NAME_PREFIX))
        assertTrue(archive.fileName.endsWith(".${BackupRepository.BACKUP_FILE_EXTENSION}"))
        assertEquals(BackupRepository.BACKUP_MIME_TYPE, archive.mimeType)
        assertEquals(1, archive.entryCount)
        assertTrue(archive.byteCount > 0)
        assertTrue(archive.file.isFile)

        // ZIPの中身は backup.json 1件だけ。
        val entryNames = mutableListOf<String>()
        ZipInputStream(archive.file.inputStream().buffered()).use { zip ->
            while (true) {
                val entry = zip.nextEntry ?: break
                entryNames.add(entry.name)
                zip.closeEntry()
            }
        }
        assertEquals(listOf(BackupRepository.BACKUP_ENTRY_NAME), entryNames)
        // 後片付け（この検証はアサート対象ではない）。
        repository.releasePreparedArchive(archive)
        Unit
    }

    @Test
    fun prepareBackup_personalDataWarningIsJapanese() {
        // 個人データを含む旨の注意文言（簡体字混入なし・UIがそのまま表示する契約）。
        assertEquals(
            "バックアップには、保存したURL・タイトル・メモ・タグなどの個人データがすべて含まれます。" +
                "大切に保管し、共有の範囲には十分注意してください。",
            BackupRepository.BACKUP_PERSONAL_DATA_WARNING,
        )
    }

    @Test
    fun backupRestore_roundTripPreservesFullData() = runBlocking {
        val tagWork = db.tagDao().insertTag(TagEntity(name = "仕事", createdAt = 1_713_000_000_000L))
        val tagHobby = db.tagDao().insertTag(TagEntity(name = "趣味", createdAt = 1_713_000_001_000L))
        val longMemo = "長文メモ".repeat(600) // 2400文字。エクスポートの1000文字クリップを超える全文が対象。
        val entryId = insertEntry(
            buildEntry(
                normalizedUrl = "https://example.com/roundtrip",
                serviceType = ServiceType.YOUTUBE,
                contentContext = ContentContext.VIDEO,
                userTitle = "ユーザータイトル",
                fetchedTitle = "フェッチタイトル",
                fetchedBody = longMemo,
                fetchedBodyKind = MetadataBodyKind.YOUTUBE_DESCRIPTION,
                metadataState = MetadataState.READY,
                recordState = RecordState.ARCHIVED,
                archivedAt = 1_713_000_500_000L,
                memo = longMemo,
            ),
        )
        db.tagDao().insertCrossRef(TagUrlCrossRef(tagId = tagWork, entryId = entryId))
        db.tagDao().insertCrossRef(TagUrlCrossRef(tagId = tagHobby, entryId = entryId))

        val archive = createRepository().prepareBackup()
        val targetDb = newInMemoryDb()
        try {
            val result = createRepository(database = targetDb)
                .restoreBackup(archive.file.inputStream())
            assertEquals(BackupRestoreResult(added = 1, merged = 0, skipped = 0, failed = 0), result)

            val restored = targetDb.urlEntryDao().findByNormalizedUrl("https://example.com/roundtrip")
            assertNotNull(restored)
            restored!!
            assertEquals(ServiceType.YOUTUBE, restored.serviceType)
            assertEquals(ContentContext.VIDEO, restored.contentContext)
            assertEquals("ユーザータイトル", restored.userTitle)
            assertEquals("フェッチタイトル", restored.fetchedTitle)
            // バックアップはメモ・本文を全文で保全する（エクスポートのクリップと違い）。
            // 復元側の正規化は memo 上限2000のため take(2000) 相当、本文は全文。
            assertEquals(longMemo.take(2000), restored.memo)
            assertEquals(longMemo, restored.fetchedBody)
            assertEquals(MetadataBodyKind.YOUTUBE_DESCRIPTION, restored.fetchedBodyKind)
            assertEquals(RecordState.ARCHIVED, restored.recordState)
            assertEquals(1_713_000_500_000L, restored.archivedAt)
        } finally {
            targetDb.close()
        }
    }

    @Test
    fun backupRestore_roundTripPreservesTagNamesAndUnlinkedTags() = runBlocking {
        // 紐づきのない自作タグもバックアップ対象。
        db.tagDao().insertTag(TagEntity(name = "未使用タグ", createdAt = 1L))
        val tagId = db.tagDao().insertTag(TagEntity(name = "旅行", createdAt = 2L))
        val entryId = insertEntry(buildEntry(normalizedUrl = "https://example.com/t"))
        db.tagDao().insertCrossRef(TagUrlCrossRef(tagId = tagId, entryId = entryId))

        val archive = createRepository().prepareBackup()
        val targetDb = newInMemoryDb()
        try {
            val result = createRepository(database = targetDb)
                .restoreBackup(archive.file.inputStream())
            assertEquals(BackupRestoreResult(added = 1, merged = 0, skipped = 0, failed = 0), result)

            assertNotNull(targetDb.tagDao().findLocalTagByName("旅行"))
            assertNotNull(targetDb.tagDao().findLocalTagByName("未使用タグ"))
        } finally {
            targetDb.close()
        }
    }

    @Test
    fun restoreBackup_rejectsInvalidZip() = runBlocking {
        val garbage = "これはZIPではありません".toByteArray(Charsets.UTF_8)
        val error = runCatching {
            createRepository().restoreBackup(ByteArrayInputStream(garbage))
        }.exceptionOrNull()
        assertTrue(error is BackupFormatException)
        assertEquals(BackupFormatFailureReason.INVALID_FORMAT, (error as BackupFormatException).reason)
    }

    @Test
    fun restoreBackup_rejectsWrongFormatField() = runBlocking {
        val bytes = buildBackupZip(
            manifestJson(format = "something-else", version = 1, entryCount = 0),
            entriesJson = "[]",
        )
        val error = runCatching {
            createRepository().restoreBackup(ByteArrayInputStream(bytes))
        }.exceptionOrNull()
        assertTrue(error is BackupFormatException)
        assertEquals(BackupFormatFailureReason.INVALID_FORMAT, (error as BackupFormatException).reason)
    }

    @Test
    fun restoreBackup_rejectsUnsupportedVersion() = runBlocking {
        val bytes = buildBackupZip(
            manifestJson(format = BackupRepository.BACKUP_FORMAT, version = 99, entryCount = 0),
            entriesJson = "[]",
        )
        val error = runCatching {
            createRepository().restoreBackup(ByteArrayInputStream(bytes))
        }.exceptionOrNull()
        assertTrue(error is BackupFormatException)
        assertEquals(BackupFormatFailureReason.UNSUPPORTED_VERSION, (error as BackupFormatException).reason)
    }

    @Test
    fun restoreBackup_rejectsManifestEntryCountMismatch() = runBlocking {
        val bytes = buildBackupZip(
            manifestJson(format = BackupRepository.BACKUP_FORMAT, version = 1, entryCount = 3),
            entriesJson = "[${entryJson(normalizedUrl = "https://example.com/a")}]",
        )
        val error = runCatching {
            createRepository().restoreBackup(ByteArrayInputStream(bytes))
        }.exceptionOrNull()
        assertTrue(error is BackupFormatException)
        assertEquals(BackupFormatFailureReason.INVALID_FORMAT, (error as BackupFormatException).reason)
    }

    @Test
    fun restoreBackup_missingBackupJsonEntryRejected() = runBlocking {
        val output = ByteArrayOutputStream()
        ZipOutputStream(output).use { zip ->
            zip.putNextEntry(ZipEntry("not-backup.json"))
            zip.write("{}".toByteArray(Charsets.UTF_8))
            zip.closeEntry()
        }
        val error = runCatching {
            createRepository().restoreBackup(ByteArrayInputStream(output.toByteArray()))
        }.exceptionOrNull()
        assertTrue(error is BackupFormatException)
        assertEquals(BackupFormatFailureReason.INVALID_FORMAT, (error as BackupFormatException).reason)
    }

    @Test
    fun restoreBackup_userEditsWinAndCountsSkipped() = runBlocking {
        insertEntry(
            buildEntry(
                normalizedUrl = "https://example.com/conflict",
                userTitle = "既存のユーザータイトル",
                memo = "既存のメモ",
            ),
        )
        val bytes = buildBackupZip(
            oneEntryDocument(
                entryJson(
                    normalizedUrl = "https://example.com/conflict",
                    userTitle = "バックアップ側",
                    memo = "バックアップのメモ",
                ),
            ),
        )
        val result = createRepository().restoreBackup(ByteArrayInputStream(bytes))
        assertEquals(BackupRestoreResult(added = 0, merged = 0, skipped = 1, failed = 0), result)
        val existing = db.urlEntryDao().findByNormalizedUrl("https://example.com/conflict")
        assertEquals("既存のユーザータイトル", existing!!.userTitle)
        assertEquals("既存のメモ", existing.memo)
    }

    @Test
    fun restoreBackup_fillsExistingBlanksAndCountsMerged() = runBlocking {
        insertEntry(
            buildEntry(
                normalizedUrl = "https://example.com/blanks",
                userTitle = null,
                memo = "",
            ),
        )
        val bytes = buildBackupZip(
            oneEntryDocument(
                entryJson(
                    normalizedUrl = "https://example.com/blanks",
                    userTitle = "埋め合わせ",
                    memo = "バックアップのメモ",
                ),
            ),
        )
        val result = createRepository().restoreBackup(ByteArrayInputStream(bytes))
        assertEquals(BackupRestoreResult(added = 0, merged = 1, skipped = 0, failed = 0), result)
        val existing = db.urlEntryDao().findByNormalizedUrl("https://example.com/blanks")
        assertEquals("埋め合わせ", existing!!.userTitle)
        assertEquals("バックアップのメモ", existing.memo)
    }

    @Test
    fun restoreBackup_tagOnlyAdditionCountsAsMerged() = runBlocking {
        val tagId = db.tagDao().insertTag(TagEntity(name = "旅行", createdAt = 1L))
        val entryId = insertEntry(buildEntry(normalizedUrl = "https://example.com/tags"))
        db.tagDao().insertCrossRef(TagUrlCrossRef(tagId = tagId, entryId = entryId))

        val bytes = buildBackupZip(
            oneEntryDocument(
                entryJson(
                    normalizedUrl = "https://example.com/tags",
                    tagNames = listOf("新しいタグ"),
                ),
            ),
        )
        val result = createRepository().restoreBackup(ByteArrayInputStream(bytes))
        assertEquals(BackupRestoreResult(added = 0, merged = 1, skipped = 0, failed = 0), result)
        assertNotNull(db.tagDao().findLocalTagByName("新しいタグ"))
    }

    @Test
    fun restoreBackup_legacyHttpTwinMergesIntoHttpsBackupEntry() = runBlocking {
        // 旧データ（http）を残す端末へ https のバックアップ行を復元するとき、
        // DefaultUrlRepository と同じ https→http ペアの照合でマージする。
        insertEntry(buildEntry(normalizedUrl = "http://example.com/twin"))
        val bytes = buildBackupZip(
            oneEntryDocument(
                entryJson(
                    normalizedUrl = "https://example.com/twin",
                    userTitle = "復元タイトル",
                ),
            ),
        )
        val result = createRepository().restoreBackup(ByteArrayInputStream(bytes))
        assertEquals(BackupRestoreResult(added = 0, merged = 1, skipped = 0, failed = 0), result)
        val existing = db.urlEntryDao().findByNormalizedUrl("http://example.com/twin")
        assertEquals("復元タイトル", existing!!.userTitle)
        assertNull(db.urlEntryDao().findByNormalizedUrl("https://example.com/twin"))
    }

    @Test
    fun restoreBackup_limitBlockedCountsAsFailed() = runBlocking {
        insertEntry(buildEntry(normalizedUrl = "https://example.com/existing"))
        val smallLimit = entitlements.copy(
            limits = entitlements.limits.copy(personalUrlLimit = 1),
        )
        val bytes = buildBackupZip(
            oneEntryDocument(entryJson(normalizedUrl = "https://example.com/blocked")),
        )
        val result = createRepository(entitlements = smallLimit)
            .restoreBackup(ByteArrayInputStream(bytes))
        assertEquals(BackupRestoreResult(added = 0, merged = 0, skipped = 0, failed = 1), result)
        assertNull(db.urlEntryDao().findByNormalizedUrl("https://example.com/blocked"))
    }

    @Test
    fun restoreBackup_downgradesPendingDeleteToActive() = runBlocking {
        val bytes = buildBackupZip(
            oneEntryDocument(
                entryJson(
                    normalizedUrl = "https://example.com/pd",
                    recordState = "PENDING_DELETE",
                ),
            ),
        )
        val result = createRepository().restoreBackup(ByteArrayInputStream(bytes))
        assertEquals(BackupRestoreResult(added = 1, merged = 0, skipped = 0, failed = 0), result)
        val restored = db.urlEntryDao().findByNormalizedUrl("https://example.com/pd")
        assertEquals(RecordState.ACTIVE, restored!!.recordState)
        assertNull(restored.pendingDeletionUntil)
    }

    @Test
    fun restoreBackup_invalidEnumEntryCountsAsFailed() = runBlocking {
        val bytes = buildBackupZip(
            oneEntryDocument(
                entryJson(normalizedUrl = "https://example.com/bad", serviceType = "NOT_A_SERVICE"),
            ),
        )
        val result = createRepository().restoreBackup(ByteArrayInputStream(bytes))
        assertEquals(BackupRestoreResult(added = 0, merged = 0, skipped = 0, failed = 1), result)
        assertNull(db.urlEntryDao().findByNormalizedUrl("https://example.com/bad"))
    }

    @Test
    fun restoreBackup_acceptsLowercaseEnumCompatForm() = runBlocking {
        val bytes = buildBackupZip(
            oneEntryDocument(
                entryJson(
                    normalizedUrl = "https://example.com/compat",
                    serviceType = "web",
                    contentContext = "post",
                ),
            ),
        )
        val result = createRepository().restoreBackup(ByteArrayInputStream(bytes))
        assertEquals(BackupRestoreResult(added = 1, merged = 0, skipped = 0, failed = 0), result)
        val restored = db.urlEntryDao().findByNormalizedUrl("https://example.com/compat")
        assertEquals(ServiceType.WEB, restored!!.serviceType)
        assertEquals(ContentContext.POST, restored.contentContext)
    }

    @Test
    fun restoreBackup_duplicateNormalizedUrlInDocumentCountsAsFailed() = runBlocking {
        val bytes = buildBackupZip(
            oneEntryDocument(
                entryJson(normalizedUrl = "https://example.com/dup"),
                entryJson(normalizedUrl = "https://example.com/dup"),
            ),
        )
        val result = createRepository().restoreBackup(ByteArrayInputStream(bytes))
        assertEquals(BackupRestoreResult(added = 1, merged = 0, skipped = 0, failed = 1), result)
        assertNotNull(db.urlEntryDao().findByNormalizedUrl("https://example.com/dup"))
    }

    @Test
    fun restoreBackup_promotesSharedOnlyEntryAndCountsMerged() = runBlocking {
        insertEntry(
            buildEntry(
                normalizedUrl = "https://example.com/sharedonly",
                localProvenanceCount = 0,
            ),
        )
        val bytes = buildBackupZip(
            oneEntryDocument(
                entryJson(normalizedUrl = "https://example.com/sharedonly", userTitle = "昇格"),
            ),
        )
        val result = createRepository().restoreBackup(ByteArrayInputStream(bytes))
        assertEquals(BackupRestoreResult(added = 0, merged = 1, skipped = 0, failed = 0), result)
        val existing = db.urlEntryDao().findByNormalizedUrl("https://example.com/sharedonly")
        assertEquals(1, existing!!.localProvenanceCount)
        assertEquals("昇格", existing.userTitle)
    }

    @Test
    fun releasePreparedArchive_releasesOwnedDirectory() = runBlocking {
        insertEntry(buildEntry(normalizedUrl = "https://example.com/release"))
        val repository = createRepository()
        val archive = repository.prepareBackup()
        val operationDirectory = archive.file.parentFile
        assertTrue(archive.file.exists())
        assertTrue(repository.releasePreparedArchive(archive))
        assertFalse(archive.file.exists())
        assertFalse(operationDirectory!!.exists())
    }

    @Test
    fun releasePreparedArchive_rejectsForeignFile() = runBlocking {
        val repository = createRepository()
        val foreignDirectory = createTempDirectory("rinbam-backup-foreign-").toFile()
        val foreignFile = File(foreignDirectory, "rinbam-backup-not-owned.zip")
        foreignFile.writeText("data")
        val archive = PreparedExportArchive(
            fileName = foreignFile.name,
            file = foreignFile,
            byteCount = 4,
            entryCount = 0,
            mimeType = BackupRepository.BACKUP_MIME_TYPE,
        )
        assertFalse(repository.releasePreparedArchive(archive))
        assertTrue(foreignFile.exists())
    }

    private fun newInMemoryDb(): AppDatabase {
        val context = ApplicationProvider.getApplicationContext<Context>()
        return Room.inMemoryDatabaseBuilder(context, AppDatabase::class.java)
            .allowMainThreadQueries()
            .build()
    }

    private fun createRepository(
        database: AppDatabase = db,
        entitlements: FeatureEntitlements = this.entitlements,
        archiveDirectory: File = createTempDirectory("rinbam-backup-repository-").toFile(),
    ): DefaultBackupRepository {
        return DefaultBackupRepository(
            database = database,
            urlEntryDao = database.urlEntryDao(),
            tagDao = database.tagDao(),
            clock = clock,
            appVersion = "1.0-test",
            usageSummaryDataSource = FakeUsageSummaryDataSource(database, entitlements),
            scheduler = null,
            archiveDirectory = archiveDirectory,
        )
    }

    private suspend fun insertEntry(entry: UrlEntryEntity): Long = db.urlEntryDao().insert(entry)

    private fun buildEntry(
        normalizedUrl: String,
        originalUrl: String = normalizedUrl,
        displayUrl: String = normalizedUrl.removePrefix("https://"),
        openUrl: String = normalizedUrl,
        normalizedHost: String = "example.com",
        rawSourceHost: String = "example.com",
        serviceType: ServiceType = ServiceType.WEB,
        contentContext: ContentContext = ContentContext.STANDARD,
        userTitle: String? = null,
        fetchedTitle: String? = null,
        fetchedBody: String? = null,
        fetchedBodyKind: MetadataBodyKind? = null,
        metadataState: MetadataState = MetadataState.PENDING,
        recordState: RecordState = RecordState.ACTIVE,
        memo: String = "",
        archivedAt: Long? = null,
        localProvenanceCount: Int = 1,
    ): UrlEntryEntity = UrlEntryEntity(
        originalUrl = originalUrl,
        normalizedUrl = normalizedUrl,
        displayUrl = displayUrl,
        openUrl = openUrl,
        normalizedHost = normalizedHost,
        rawSourceHost = rawSourceHost,
        serviceType = serviceType,
        contentContext = contentContext,
        userTitle = userTitle,
        fetchedTitle = fetchedTitle,
        fetchedBody = fetchedBody,
        fetchedBodyKind = fetchedBodyKind,
        metadataState = metadataState,
        recordState = recordState,
        memo = memo,
        localProvenanceCount = localProvenanceCount,
        createdAt = 1_714_000_000_000L,
        updatedAt = 1_714_000_000_000L,
        archivedAt = archivedAt,
    )

    private fun manifestJson(format: String, version: Int, entryCount: Int): String =
        """{"format":"$format","version":$version,"generatedAt":"2026-11-16T00:00:00Z",""" +
            """"appVersion":"1.0-test","entryCount":$entryCount,"tagCount":0}"""

    private fun entryJson(
        normalizedUrl: String,
        serviceType: String = "WEB",
        contentContext: String = "STANDARD",
        userTitle: String? = null,
        memo: String = "",
        recordState: String = "ACTIVE",
        tagNames: List<String> = emptyList(),
    ): String {
        val userTitleJson = userTitle?.let { "\"$it\"" } ?: "null"
        val tagsJson = tagNames.joinToString(",", prefix = "[", postfix = "]") { "\"$it\"" }
        return """{"originalUrl":"$normalizedUrl","normalizedUrl":"$normalizedUrl",""" +
            """"displayUrl":"$normalizedUrl","openUrl":"$normalizedUrl",""" +
            """"normalizedHost":"example.com","rawSourceHost":"example.com",""" +
            """"serviceType":"$serviceType","contentContext":"$contentContext",""" +
            """"userTitle":$userTitleJson,"memo":"$memo","metadataState":"PENDING",""" +
            """"recordState":"$recordState","createdAt":1,"updatedAt":1,"tagNames":$tagsJson}"""
    }

    private fun oneEntryDocument(vararg entries: String): String =
        """{"manifest":${manifestJson(BackupRepository.BACKUP_FORMAT, 1, entryCount = entries.size)},""" +
            """"tags":[],"entries":[${entries.joinToString(",")}]}"""

    private fun buildBackupZip(document: String): ByteArray {
        val output = ByteArrayOutputStream()
        ZipOutputStream(output).use { zip ->
            zip.putNextEntry(ZipEntry(BackupRepository.BACKUP_ENTRY_NAME))
            zip.write(document.toByteArray(Charsets.UTF_8))
            zip.closeEntry()
        }
        return output.toByteArray()
    }

    private fun buildBackupZip(manifestJson: String, entriesJson: String): ByteArray {
        val document = """{"manifest":$manifestJson,"tags":[],"entries":$entriesJson}"""
        return buildBackupZip(document)
    }

    private class FakeClock(
        private val now: Long,
    ) : AppClock {
        override fun nowEpochMillis(): Long = now
    }

    /**
     * 個人URL上限判定に実DB件数を使うスタブ。countPersonalSavedEntries と同じ条件
     * （localProvenanceCount > 0 かつ ACTIVE/ARCHIVED）をそのまま数え直す。
     */
    private class FakeUsageSummaryDataSource(
        private val database: AppDatabase,
        private val entitlementsOverride: FeatureEntitlements,
    ) : UsageSummaryDataSource {
        override val entitlements: FeatureEntitlements
            get() = entitlementsOverride

        override val limitChecker: LimitChecker
            get() = LimitChecker(entitlementsOverride)

        override suspend fun getUsageSummary(): UsageSummary = UsageSummary(
            personalUrlCount = database.urlEntryDao().loadAllEntries().count {
                it.localProvenanceCount > 0 &&
                    (it.recordState == RecordState.ACTIVE || it.recordState == RecordState.ARCHIVED)
            },
            normalTagCount = 0,
            sharedTagCount = 0,
        )

        override fun observeUsageSummary(): Flow<UsageSummary> =
            MutableStateFlow(UsageSummary(personalUrlCount = 0, normalTagCount = 0, sharedTagCount = 0))
    }

}
