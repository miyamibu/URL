import Foundation

/// 項目E: 本体アプリが最近の保存スナップショットを app group へ書き出し、
/// ウィジェット extension がそれを読むための橋。
///
/// - ウィジェットは SQLite に直接アクセスしない（最小構成・読み取り失敗時は空状態に落ちる）。
/// - スナップショットはタイトルのみ（保存URL・メモ等の個人データを含まない）。
/// - 自動送信はない（端末内の app group のみ）。
enum RecentWidgetSnapshotStore {
    static let snapshotKey = "recent_widget_snapshot_v1"

    static func appGroupDefaults() -> UserDefaults? {
        UserDefaults(suiteName: SharedContainer.appGroupIdentifier)
    }

    /// 本体アプリ側: 最近のスナップショットを書き出す。
    static func save(_ entries: [RecentWidgetEntry]) {
        guard let defaults = appGroupDefaults() else { return }
        if let data = try? JSONEncoder().encode(entries) {
            defaults.set(data, forKey: snapshotKey)
        }
    }

    /// ウィジェット側: スナップショットを読む。読めないときは nil（呼び出し側は空状態表示）。
    static func load() -> [RecentWidgetEntry]? {
        guard let defaults = appGroupDefaults(),
              let data = defaults.data(forKey: snapshotKey) else { return nil }
        return try? JSONDecoder().decode([RecentWidgetEntry].self, from: data)
    }
}
