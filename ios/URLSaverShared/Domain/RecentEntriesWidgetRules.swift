import Foundation

/// 項目E: ホーム画面ウィジェットへ渡すエントリの lightweight 行。
/// タイトル表示とタップ遷移に必要な最小限のデータだけを持つ（URL・メモ等の個人データを含まない）。
struct RecentWidgetEntry: Codable, Equatable, Sendable {
    let entryID: Int64
    let title: String
    let createdAt: Int64
}

/// 項目E: ウィジェット行の生成ロジック（最近順・件数制限・空状態）。
enum RecentEntriesWidgetRules {
    /// ウィジェットに表示する最大行数（最小構成）。
    static let maxRows = 4

    /// 1行のタイトルの最大文字数。
    static let titleMaxLength = 40

    /// データが空のときの1行。
    static let emptyMessage = "保存はまだありません"

    /// ウィジェット行。entryID はタップ時の詳細遷移に使う。
    struct WidgetRow: Equatable, Sendable {
        let entryID: Int64
        let title: String
    }

    /// 最近順（新しい createdAt が先頭）のエントリからウィジェット行を作る。
    /// - 表示件数は maxRows まで。
    /// - タイトルは effectiveTitle 規則で解決し、titleMaxLength 文字で切る。
    /// - 入力が空のときは空状態の1行（entryID = 0）を返す。
    static func buildRows(from entries: [RecentWidgetEntry], maxRows: Int = RecentEntriesWidgetRules.maxRows) -> [WidgetRow] {
        if entries.isEmpty {
            return [WidgetRow(entryID: 0, title: emptyMessage)]
        }
        return entries
            .sorted { $0.createdAt > $1.createdAt }
            .prefix(Swift.max(1, maxRows))
            .map { entry in
                WidgetRow(
                    entryID: entry.entryID,
                    title: String(entry.title.prefix(titleMaxLength))
                )
            }
    }

    /// データが空かどうか（空状態の表示に使う）。
    static func isEmptyState(_ rows: [WidgetRow]) -> Bool {
        rows.count == 1 && rows[0].title == emptyMessage
    }

    /// 本体アプリがスナップショットへ書き出すタイトル文字列（スナップショット書き出し時と
    /// ウィジェット行生成時の両方から使う）。effectiveTitle 規則は本体アプリと同一。
    static func snapshotTitle(
        userTitle: String?,
        fetchedTitle: String?,
        serviceType: ServiceType,
        normalizedHost: String
    ) -> String {
        URLRules.effectiveTitle(
            userTitle: userTitle,
            fetchedTitle: fetchedTitle,
            serviceType: serviceType,
            normalizedHost: normalizedHost
        )
    }
}
