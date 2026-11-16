import SwiftUI
import WidgetKit

/// 項目E: ホーム画面ウィジェット（最小構成）。
///
/// - 本体アプリが app group へ書き出した最近の保存スナップショット（タイトルのみ）を表示する。
/// - ウィジェットは SQLite に直接アクセスしない（最小構成・読み取り失敗時は空状態に落ちる）。
/// - 行タップで該当エントリの詳細を開く（widgetURL = urlsaver://entry/<id>）。
/// - データが空のときは「保存はまだありません」の1行を表示する。
@main
struct RecentEntriesWidgetBundle: WidgetBundle {
    var body: some Widget {
        RecentEntriesWidget()
    }
}

struct RecentEntriesWidgetEntry: TimelineEntry {
    let date: Date
    let rows: [RecentEntriesWidgetRules.WidgetRow]
    let isEmptyState: Bool
}

struct RecentEntriesWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> RecentEntriesWidgetEntry {
        RecentEntriesWidgetEntry(
            date: Date(),
            rows: [RecentEntriesWidgetRules.WidgetRow(entryID: 0, title: RecentEntriesWidgetRules.emptyMessage)],
            isEmptyState: true
        )
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (RecentEntriesWidgetEntry) -> Void) {
        completion(loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<RecentEntriesWidgetEntry>) -> Void) {
        let entry = loadEntry()
        // スナップショットは本体アプリの保存/削除時に書き換わるため、
        // 再読み込みは次のシステム更新タイミングに委ねる（一定間隔の再生成のみ）。
        let nextReload = Calendar.current.date(byAdding: .minute, value: 30, to: entry.date) ?? entry.date
        completion(Timeline(entries: [entry], policy: .after(nextReload)))
    }

    private func loadEntry() -> RecentEntriesWidgetEntry {
        let snapshot = RecentWidgetSnapshotStore.load() ?? []
        let rows = RecentEntriesWidgetRules.buildRows(from: snapshot)
        return RecentEntriesWidgetEntry(
            date: Date(),
            rows: rows,
            isEmptyState: RecentEntriesWidgetRules.isEmptyState(rows)
        )
    }
}

struct RecentEntriesWidgetView: View {
    let entry: RecentEntriesWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("最近の保存")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            ForEach(entry.rows, id: \.entryID) { row in
                if entry.isEmptyState {
                    Text(row.title)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color.accentColor)
                            .frame(width: 4, height: 4)
                        Text(row.title)
                            .font(.footnote)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .widgetURL(URL(string: "urlsaver://entry/\(row.entryID)"))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(12)
        .containerBackgroundCompat()
    }
}

// MARK: - Widget registration

struct RecentEntriesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: "RecentEntriesWidget",
            provider: RecentEntriesWidgetProvider()
        ) { entry in
            RecentEntriesWidgetView(entry: entry)
        }
        .configurationDisplayName("最近の保存")
        .description("最近保存したURLをホーム画面から開けます")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - iOS 17 containerBackground compatibility

private extension View {
    @ViewBuilder
    func containerBackgroundCompat() -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(for: .widget) { Color(.systemGray6) }
        } else {
            self.padding(12)
        }
    }
}
