import Foundation
import XCTest
@testable import URLSaveriOS

/// 項目A: バックアップ復元マージロジックのテスト。
/// Android BackupRepositoryTest.kt と同じ契約（追加/更新/スキップ/失敗・ユーザー編集優先）を検証する。
final class BackupRestoreRepositoryTests: XCTestCase {
    private var databaseURL: URL!
    private var repository: URLRepository!

    override func setUpWithError() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        databaseURL = directory.appendingPathComponent("test.sqlite")
        repository = try URLRepository(databaseURL: databaseURL)
    }

    override func tearDownWithError() throws {
        repository = nil
        if let databaseURL {
            try? FileManager.default.removeItem(at: databaseURL.deletingLastPathComponent())
        }
    }

    // MARK: - 追加

    func testRestoreAddsNewEntriesAndAssignsTags() throws {
        let document = makeDocument(
            entries: [
                makeEntry(host: "new.example", memo: "新規メモ", userTitle: "新規タイトル", tagNames: ["新タグ"]),
            ],
            tags: ["新タグ"]
        )

        let result = try repository.restoreBackup(document)

        XCTAssertEqual(result.added, 1)
        XCTAssertEqual(result.merged, 0)
        XCTAssertEqual(result.skipped, 0)
        XCTAssertEqual(result.failed, 0)

        let snapshot = try repository.loadExportSnapshot()
        XCTAssertEqual(snapshot.count, 1)
        XCTAssertEqual(snapshot[0].memo, "新規メモ")
        XCTAssertEqual(snapshot[0].userTitle, "新規タイトル")
        let tags = try repository.loadLocalTagsForEntry(entryID: snapshot[0].id)
        XCTAssertEqual(tags.map(\.name), ["新タグ"])
        // 紐づきのないタグも document.tags から復元される。
        let allTags = try repository.loadLocalTags()
        XCTAssertEqual(allTags.map(\.name), ["新タグ"])
    }

    // MARK: - ユーザー編集優先（スキップ）

    func testRestoreSkipsWhenExistingUserEditsWin() throws {
        let saved = try repository.saveFromManualInput("https://conflict.example/path")
        try repository.saveMemo(entryID: saved.entryID!, rawMemo: "既存の大切なメモ")
        try repository.saveUserTitle(entryID: saved.entryID!, rawTitle: "既存のタイトル")

        let document = makeDocument(
            entries: [
                makeEntry(
                    host: "conflict.example",
                    path: "/path",
                    memo: "バックアップ側メモ",
                    userTitle: "バックアップ側タイトル"
                ),
            ],
            tags: []
        )

        let result = try repository.restoreBackup(document)

        XCTAssertEqual(result.added, 0)
        XCTAssertEqual(result.merged, 0)
        XCTAssertEqual(result.skipped, 1)
        XCTAssertEqual(result.failed, 0)

        let entry = try repository.loadEntry(id: saved.entryID!)
        XCTAssertEqual(entry?.memo, "既存の大切なメモ")
        XCTAssertEqual(entry?.userTitle, "既存のタイトル")
    }

    // MARK: - 空欄補完（更新）

    func testRestoreMergesBlankUserTitleAndMemoFromBackup() throws {
        let saved = try repository.saveFromManualInput("https://blank.example/path")

        let document = makeDocument(
            entries: [
                makeEntry(
                    host: "blank.example",
                    path: "/path",
                    memo: "補完されるメモ",
                    userTitle: "補完されるタイトル"
                ),
            ],
            tags: []
        )

        let result = try repository.restoreBackup(document)

        XCTAssertEqual(result.added, 0)
        XCTAssertEqual(result.merged, 1)
        XCTAssertEqual(result.skipped, 0)
        XCTAssertEqual(result.failed, 0)

        let entry = try repository.loadEntry(id: saved.entryID!)
        XCTAssertEqual(entry?.memo, "補完されるメモ")
        XCTAssertEqual(entry?.userTitle, "補完されるタイトル")
    }

    // MARK: - タグのみ追加（更新）

    func testRestoreMergesNewTagAssignmentsOnly() throws {
        let saved = try repository.saveFromManualInput("https://tagonly.example/path")
        let existingTag = try repository.createLocalTag(name: "既存タグ")
        _ = try repository.assignLocalTag(entryID: saved.entryID!, tagID: existingTag!.id)

        let document = makeDocument(
            entries: [
                makeEntry(host: "tagonly.example", path: "/path", tagNames: ["既存タグ", "追加タグ"]),
            ],
            tags: ["追加タグ"]
        )

        let result = try repository.restoreBackup(document)

        XCTAssertEqual(result.merged, 1)
        XCTAssertEqual(result.skipped, 0)

        let tags = try repository.loadLocalTagsForEntry(entryID: saved.entryID!)
        XCTAssertEqual(Set(tags.map(\.name)), Set(["既存タグ", "追加タグ"]))
    }

    // MARK: - 上限

    func testRestoreCountsLimitBlockedInsertsAsFailed() throws {
        let limitedRepository = try URLRepository(databaseURL: databaseURL, personalURLLimit: 1)
        _ = try limitedRepository.saveFromManualInput("https://limit.example/seed")

        let document = makeDocument(
            entries: [
                makeEntry(host: "limit.example", path: "/over", memo: "上限超え"),
            ],
            tags: []
        )

        let result = try limitedRepository.restoreBackup(document)

        XCTAssertEqual(result.added, 0)
        XCTAssertEqual(result.failed, 1)
    }

    // MARK: - PENDING_DELETE 格下げ

    func testRestoreDowngradesPendingDeleteToActiveOrArchived() throws {
        let document = makeDocument(
            entries: [
                makeEntry(host: "pending.example", path: "/a", recordState: "PENDING_DELETE", archivedAt: nil),
                makeEntry(host: "pending.example", path: "/b", recordState: "PENDING_DELETE", archivedAt: 1_700_000_000_000),
            ],
            tags: []
        )

        let result = try repository.restoreBackup(document)

        XCTAssertEqual(result.added, 2)
        XCTAssertEqual(result.failed, 0)

        let snapshot = try repository.loadExportSnapshot()
        let states = snapshot.sorted { $0.normalizedURL < $1.normalizedURL }.map(\.recordState)
        XCTAssertEqual(states, [.active, .archived])
        let pendingDeletes = try repository.loadPendingDeleteEntries()
        XCTAssertEqual(pendingDeletes.count, 0)
    }

    func testRestoreArchivedEntryWithoutArchivedAtFallsBackToCreatedAt() throws {
        let document = makeDocument(
            entries: [
                makeEntry(host: "archived.example", path: "/x", recordState: "ARCHIVED", archivedAt: nil),
            ],
            tags: []
        )

        let result = try repository.restoreBackup(document)

        XCTAssertEqual(result.added, 1)
        let entry = try repository.loadExportSnapshot().first
        XCTAssertEqual(entry?.recordState, .archived)
        XCTAssertEqual(entry?.archivedAt, Date(timeIntervalSince1970: 1_700_000_000))
    }

    // MARK: - 列挙子不明 → 失敗

    func testRestoreCountsUnknownEnumRowsAsFailed() throws {
        var entry = makeEntry(host: "unknown.example", memo: "列挙子不明")
        entry.serviceType = "NOT_A_SERVICE"
        let document = makeDocument(entries: [entry], tags: [])

        let result = try repository.restoreBackup(document)

        XCTAssertEqual(result.added, 0)
        XCTAssertEqual(result.failed, 1)
        XCTAssertEqual(try repository.loadExportSnapshot().count, 0)
    }

    func testRestoreAcceptsLowercaseEnumTwinsFromIOSWriter() throws {
        var entry = makeEntry(host: "lower.example", memo: "小文字列挙子")
        entry.serviceType = "youtube"
        entry.contentContext = "shorturl"
        let document = makeDocument(entries: [entry], tags: [])

        let result = try repository.restoreBackup(document)

        XCTAssertEqual(result.added, 1)
        XCTAssertEqual(result.failed, 0)
        let restored = try repository.loadExportSnapshot().first
        XCTAssertEqual(restored?.serviceType, .youtube)
        XCTAssertEqual(restored?.contentContext, .shortURL)
    }

    // MARK: - 重複

    func testRestoreCountsDuplicateNormalizedURLsInDocumentAsFailed() throws {
        let document = makeDocument(
            entries: [
                makeEntry(host: "dup.example", memo: "1本目"),
                makeEntry(host: "dup.example", memo: "2本目"),
            ],
            tags: []
        )

        let result = try repository.restoreBackup(document)

        XCTAssertEqual(result.added, 1)
        XCTAssertEqual(result.failed, 1)
        XCTAssertEqual(try repository.loadExportSnapshot().count, 1)
    }

    // MARK: - 共有のみエントリの昇格

    func testRestorePromotesSharedOnlyEntryWhenLimitAllows() throws {
        _ = try repository.saveFromManualInput("https://promote.example/path")
        try repository.executeForTest("UPDATE url_entries SET local_provenance_count = 0, shared_reference_count = 1 WHERE normalized_url = 'https://promote.example/path';")

        let document = makeDocument(
            entries: [
                makeEntry(host: "promote.example", path: "/path", memo: "昇格メモ"),
            ],
            tags: []
        )

        let result = try repository.restoreBackup(document)

        XCTAssertEqual(result.merged, 1)
        XCTAssertEqual(result.failed, 0)
        let entry = try repository.loadExportSnapshot().first
        XCTAssertEqual(entry?.localProvenanceCount, 1)
        XCTAssertEqual(entry?.memo, "昇格メモ")
    }

    func testRestoreDoesNotPromoteSharedOnlyEntryWhenLimitBlocked() throws {
        let limitedRepository = try URLRepository(databaseURL: databaseURL, personalURLLimit: 1)
        _ = try limitedRepository.saveFromManualInput("https://seed.example/seed")
        _ = try limitedRepository.saveFromManualInput("https://promote2.example/path")
        try limitedRepository.executeForTest("UPDATE url_entries SET local_provenance_count = 0, shared_reference_count = 1 WHERE normalized_url = 'https://promote2.example/path';")

        let document = makeDocument(
            entries: [
                makeEntry(host: "promote2.example", path: "/path", memo: "昇格されない"),
            ],
            tags: []
        )

        let result = try limitedRepository.restoreBackup(document)

        XCTAssertEqual(result.failed, 1)
        XCTAssertEqual(result.merged, 0)
    }

    // MARK: - タグ復元の正規化

    func testRestoreDedupesTagsByLowercaseNormalizedName() throws {
        let document = makeDocument(
            entries: [
                makeEntry(host: "tags.example", tagNames: ["新しい タグ"]),
            ],
            tags: ["新しい タグ", "新しいタグ", "別のタグ"]
        )

        let result = try repository.restoreBackup(document)

        XCTAssertEqual(result.added, 1)
        XCTAssertEqual(result.failed, 0)
        let tagNames = try repository.loadLocalTags().map(\.name).sorted()
        // 「新しい タグ」と「新しいタグ」は空白違いだが normalized_name（空白除去前の
        // lowercase 比較）では別キーになるため2タグ。合計3タグが正しい。
        XCTAssertEqual(tagNames.count, 3)
        XCTAssertTrue(tagNames.contains("別のタグ"))
    }

    // MARK: - Helpers

    private func makeDocument(entries: [RinbamBackupEntry], tags: [String]) -> RinbamBackupDocument {
        RinbamBackupDocument(
            manifest: RinbamBackupManifest(
                format: RinbamBackup.format,
                version: RinbamBackup.version,
                generatedAt: "2023-11-14T00:00:00Z",
                appVersion: "test",
                entryCount: entries.count,
                tagCount: tags.count
            ),
            tags: tags,
            entries: entries
        )
    }

    private func makeEntry(
        host: String,
        path: String = "/",
        memo: String = "",
        userTitle: String? = nil,
        tagNames: [String] = [],
        recordState: String = "ACTIVE",
        archivedAt: Int64? = nil,
        metadataState: String = "READY",
        localProvenanceCount: Int = 1
    ) -> RinbamBackupEntry {
        RinbamBackupEntry(
            originalUrl: "https://\(host)\(path)",
            normalizedUrl: "https://\(host)\(path)",
            displayUrl: "\(host)\(path)",
            openUrl: "https://\(host)\(path)",
            normalizedHost: host,
            rawSourceHost: host,
            serviceType: "WEB",
            contentContext: "STANDARD",
            userTitle: userTitle,
            memo: memo,
            localProvenanceCount: localProvenanceCount,
            metadataState: metadataState,
            recordState: recordState,
            createdAt: 1_700_000_000_000,
            updatedAt: 1_700_000_500_000,
            archivedAt: archivedAt,
            tagNames: tagNames
        )
    }
}

private extension URLRepository {
    /// テスト用: 復元昇格の前提（共有のみエントリ）を作るための直接実行。
    func executeForTest(_ sql: String) throws {
        try database.execute(sql)
    }
}
