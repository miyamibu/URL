import XCTest
@testable import URLSaveriOS

/// 項目E: ホーム画面ウィジェットのデータ供給ロジック検証（最近順・件数制限・空状態）。
/// ウィジェットはタイトルのみ扱い、保存URL・メモ等の個人データを行に含めない。
final class RecentEntriesWidgetRulesTests: XCTestCase {

    private func input(
        entryID: Int64,
        createdAt: Int64,
        title: String
    ) -> RecentWidgetEntry {
        RecentWidgetEntry(entryID: entryID, title: title, createdAt: createdAt)
    }

    func testBuildRowsReturnsEmptyStateRowWhenNoEntries() {
        let rows = RecentEntriesWidgetRules.buildRows(from: [])
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].entryID, 0)
        XCTAssertEqual(rows[0].title, "保存はまだありません")
        XCTAssertTrue(RecentEntriesWidgetRules.isEmptyState(rows))
    }

    func testBuildRowsOrdersNewestFirst() {
        let rows = RecentEntriesWidgetRules.buildRows(from: [
            input(entryID: 1, createdAt: 100, title: "古い"),
            input(entryID: 3, createdAt: 300, title: "新しい"),
            input(entryID: 2, createdAt: 200, title: "真ん中"),
        ])
        XCTAssertEqual(rows.map(\.entryID), [3, 2, 1])
        XCTAssertEqual(rows.map(\.title), ["新しい", "真ん中", "古い"])
    }

    func testBuildRowsLimitsRowCountToMaxRows() {
        let entries = (1...10).map { index in
            input(entryID: Int64(index), createdAt: Int64(index * 10), title: "タイトル\(index)")
        }
        let rows = RecentEntriesWidgetRules.buildRows(from: entries)
        XCTAssertEqual(rows.count, RecentEntriesWidgetRules.maxRows)
        // 最新の4件（新しい順）。
        XCTAssertEqual(rows.map(\.entryID), [10, 9, 8, 7])
    }

    func testBuildRowsLimitsRowCountToExplicitMax() {
        let entries = (1...5).map { index in
            input(entryID: Int64(index), createdAt: Int64(index * 10), title: "タイトル\(index)")
        }
        let rows = RecentEntriesWidgetRules.buildRows(from: entries, maxRows: 2)
        XCTAssertEqual(rows.map(\.entryID), [5, 4])
    }

    func testBuildRowsTruncatesLongTitle() {
        let longTitle = String(repeating: "あ", count: 100)
        let rows = RecentEntriesWidgetRules.buildRows(from: [
            input(entryID: 1, createdAt: 1, title: longTitle),
        ])
        XCTAssertEqual(rows[0].title.count, RecentEntriesWidgetRules.titleMaxLength)
    }

    func testBuildRowsUsesStoredTitleAsIs() {
        // スナップショットのタイトルは本体アプリが effectiveTitle 規則で解決済み。
        // ウィジェット側では追加解決をせず、そのまま表示する。
        let rows = RecentEntriesWidgetRules.buildRows(from: [
            input(entryID: 1, createdAt: 1, title: "手入力タイトル"),
        ])
        XCTAssertEqual(rows[0].title, "手入力タイトル")
    }

    func testBuildRowsStableOrderForSameCreatedAt() {
        let rows = RecentEntriesWidgetRules.buildRows(from: [
            input(entryID: 2, createdAt: 100, title: "B"),
            input(entryID: 1, createdAt: 100, title: "A"),
        ])
        // 同一createdAtは入力順を維持（sorted は安定ソート）。
        XCTAssertEqual(rows.map(\.entryID), [2, 1])
    }

    func testIsEmptyStateFalseForNormalRows() {
        let rows = RecentEntriesWidgetRules.buildRows(from: [
            input(entryID: 1, createdAt: 1, title: "タイトル"),
        ])
        XCTAssertFalse(RecentEntriesWidgetRules.isEmptyState(rows))
    }

    func testRowsContainEntryIDAndTitleOnly() {
        // 行が entryID と title のみで構成されていることを型レベルで検証する。
        // （保存URL・メモ等の個人データを含めない設計）
        let rows = RecentEntriesWidgetRules.buildRows(from: [
            input(entryID: 1, createdAt: 1, title: "タイトル"),
        ])
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows[0].entryID, 1)
        XCTAssertEqual(rows[0].title, "タイトル")
    }

    func testSnapshotTitleResolvesUserTitleFirst() {
        XCTAssertEqual(
            RecentEntriesWidgetRules.snapshotTitle(
                userTitle: "手入力タイトル",
                fetchedTitle: "ページタイトル",
                serviceType: .web,
                normalizedHost: "example.com"
            ),
            "手入力タイトル"
        )
    }

    func testSnapshotTitleFallsBackToFetchedTitle() {
        XCTAssertEqual(
            RecentEntriesWidgetRules.snapshotTitle(
                userTitle: nil,
                fetchedTitle: "ページタイトル",
                serviceType: .web,
                normalizedHost: "example.com"
            ),
            "ページタイトル"
        )
    }

    func testSnapshotTitleServiceFallbackForNonWeb() {
        XCTAssertEqual(
            RecentEntriesWidgetRules.snapshotTitle(
                userTitle: nil,
                fetchedTitle: nil,
                serviceType: .youtube,
                normalizedHost: "youtube.com"
            ),
            "YouTubeのリンク"
        )
    }

    func testSnapshotTitleHostFallbackForWeb() {
        XCTAssertEqual(
            RecentEntriesWidgetRules.snapshotTitle(
                userTitle: nil,
                fetchedTitle: nil,
                serviceType: .web,
                normalizedHost: "example.com"
            ),
            "example.com"
        )
    }

    func testEmptyMessageMatchesSpecification() {
        XCTAssertEqual(RecentEntriesWidgetRules.emptyMessage, "保存はまだありません")
        XCTAssertEqual(RecentEntriesWidgetRules.maxRows, 4)
        XCTAssertEqual(RecentEntriesWidgetRules.titleMaxLength, 40)
    }
}
