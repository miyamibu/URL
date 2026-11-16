import Foundation
import SwiftUI
import UniformTypeIdentifiers
import UIKit

enum AIPromptPreset: String, CaseIterable, Identifiable {
    case summarize = "summarize"
    case compare = "compare"
    case plan = "plan"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .summarize: return "標準（要約と整理）"
        case .compare: return "比較（複数URLの比較表）"
        case .plan: return "計画（保存URL群から行動計画）"
        }
    }
}

private let chatgptPromptSummarize = """
rinbam.zip を読み、00_README_FOR_AI.md の規則に従うこと。

保存されているURL群の全体像を把握し、以下の構成で要約・整理してください。
1. 全体の傾向（総件数、主なドメイン分布、保存内容のテーマ概観）
2. テーマ・用途別のグループ分け（各項目には必ず item ID を付記すること）
3. タイトル未取得やメモ不足など、確認・整理が必要な項目のリストアップ

ZIP内に存在する情報のみを根拠とし、未取得のタイトルや未記載のページ内容を推測で補完しないでください。
"""

private let chatgptPromptSummarizeMarkdown = """
このあと貼り付ける rinbam.md（単一Markdown）を読み、冒頭の「00_README_FOR_AI.md」の規則に従うこと。

保存されているURL群の全体像を把握し、以下の構成で要約・整理してください。
1. 全体の傾向（総件数、主なドメイン分布、保存内容のテーマ概観）
2. テーマ・用途別のグループ分け（各項目には必ず item ID を付記すること）
3. タイトル未取得やメモ不足など、確認・整理が必要な項目のリストアップ

ファイル内に存在する情報のみを根拠とし、未取得のタイトルや未記載のページ内容を推測で補完しないでください。
"""

private let chatgptPromptCompare = """
rinbam.zip を読み、00_README_FOR_AI.md の規則に従うこと。

保存されている複数のURLを比較・検討しやすい形式で整理してください。
1. 各項目を並べた比較表の作成（列：item ID / タイトル / ドメイン / 保存日時 / タグ・メモから読み取れる用途や特徴）
2. 比較表から読み取れる共通点、相違点、および重複・類似候補の整理
3. 目的別の使い分けや優先して確認すべき項目の提案

すべての項目に必ず item ID を引用し、タイトル未取得や詳細不明の項目は推測で埋めず「未取得」「記載なし」として扱ってください。
"""

private let chatgptPromptCompareMarkdown = """
このあと貼り付ける rinbam.md（単一Markdown）を読み、冒頭の「00_README_FOR_AI.md」の規則に従うこと。

保存されている複数のURLを比較・検討しやすい形式で整理してください。
1. 各項目を並べた比較表の作成（列：item ID / タイトル / ドメイン / 保存日時 / タグ・メモから読み取れる用途や特徴）
2. 比較表から読み取れる共通点、相違点、および重複・類似候補の整理
3. 目的別の使い分けや優先して確認すべき項目の提案

すべての項目に必ず item ID を引用し、タイトル未取得や詳細不明の項目は推測で埋めず「未取得」「記載なし」として扱ってください。
"""

private let chatgptPromptPlan = """
rinbam.zip を読み、00_README_FOR_AI.md の規則に従うこと。

保存されているURL群を消化・活用するための実践的な行動計画を作成してください。
1. テーマ・目的別の分類と、着手すべき優先順位（優先理由も明記）
2. 具体的なステップに分解した行動計画（最初に確認すべき項目、調査・比較すべき項目、実行に移す項目など）
3. 各ステップに対応する item ID の紐付けと、事前の確認事項（タイトル未取得やメモ欠損の確認など）

ZIP内の情報のみに基づいて計画を組み立て、提案するすべてのアクションに該当する item ID を明記してください。
"""

private let chatgptPromptPlanMarkdown = """
このあと貼り付ける rinbam.md（単一Markdown）を読み、冒頭の「00_README_FOR_AI.md」の規則に従うこと。

保存されているURL群を消化・活用するための実践的な行動計画を作成してください。
1. テーマ・目的別の分類と、着手すべき優先順位（優先理由も明記）
2. 具体的なステップに分解した行動計画（最初に確認すべき項目、調査・比較すべき項目、実行に移す項目など）
3. 各ステップに対応する item ID の紐付けと、事前の確認事項（タイトル未取得やメモ欠損の確認など）

ファイル内の情報のみに基づいて計画を組み立て、提案するすべてのアクションに該当する item ID を明記してください。
"""

func promptText(for preset: AIPromptPreset, outputFormat: AIHandoffExportFormat = .zip) -> String {
    let useMarkdownVariant = outputFormat != .zip
    switch preset {
    case .summarize: return useMarkdownVariant ? chatgptPromptSummarizeMarkdown : chatgptPromptSummarize
    case .compare: return useMarkdownVariant ? chatgptPromptCompareMarkdown : chatgptPromptCompare
    case .plan: return useMarkdownVariant ? chatgptPromptPlanMarkdown : chatgptPromptPlan
    }
}

enum AIHandoffProvider: String, CaseIterable, Identifiable {
    case chatGPT = "ChatGPT"
    case gemini = "Gemini"
    case claude = "Claude"
    case deepSeek = "DeepSeek"

    var id: String { rawValue }
    var displayName: String { rawValue }

    var iconAssetName: String {
        switch self {
        case .chatGPT: return "AiChatGPT"
        case .gemini: return "AiGemini"
        case .claude: return "AiClaude"
        case .deepSeek: return "AiDeepSeek"
        }
    }

    var officialDestination: URL {
        switch self {
        case .chatGPT: return URL(string: "https://chatgpt.com/")!
        case .gemini: return URL(string: "https://gemini.google.com/")!
        case .claude: return URL(string: "https://claude.ai/new")!
        case .deepSeek: return URL(string: "https://chat.deepseek.com/")!
        }
    }

}

struct AIProviderIconView: View {
    let provider: AIHandoffProvider
    var size: CGFloat = 32

    var body: some View {
        Image(provider.iconAssetName)
            .resizable()
            .scaledToFit()
            .frame(width: size * 0.76, height: size * 0.76)
            .frame(width: size, height: size)
            .background(
                provider == .chatGPT ? AppPalette.panelStrong : AppPalette.surfaceSoft,
                in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            )
            .accessibilityHidden(true)
    }
}

func exportTodayDateInput(now: Date = Date(), calendar: Calendar = .current) -> String {
    let formatter = DateFormatter()
    formatter.calendar = calendar
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = calendar.timeZone
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter.string(from: now)
}

func cleanupStaleChatGptTemporaryDirectories(
    in temporaryDirectory: URL = FileManager.default.temporaryDirectory,
    now: Date = Date(),
    maximumAge: TimeInterval = 7 * 24 * 60 * 60
) {
    let cutoff = now.addingTimeInterval(-maximumAge)
    let resourceKeys: Set<URLResourceKey> = [.contentModificationDateKey, .isDirectoryKey]
    guard let candidates = try? FileManager.default.contentsOfDirectory(
        at: temporaryDirectory,
        includingPropertiesForKeys: Array(resourceKeys),
        options: [.skipsHiddenFiles]
    ) else { return }
    for candidate in candidates where
        candidate.lastPathComponent.hasPrefix("rinbam-chatgpt-task-") ||
        candidate.lastPathComponent.hasPrefix("rinbam-export-task-") {
        guard let values = try? candidate.resourceValues(forKeys: resourceKeys),
              values.isDirectory == true,
              let modifiedAt = values.contentModificationDate,
              modifiedAt < cutoff else { continue }
        try? FileManager.default.removeItem(at: candidate)
    }
}

struct ExportSheet: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var model: URLSaverAppModel
    let aiProvider: AIHandoffProvider

    @State private var scope: URLExportScope = .all
    @State private var selectedTagIDs: Set<String> = []
    @State private var recordStateFilter: URLExportRecordStateFilter = .both
    @State private var serviceType: ServiceType = .all
    @State private var onlyWithMemo = false
    @State private var dateFromInput = ""
    @State private var dateToInput = ""
    @State private var selectedFormat: URLExportOutputFormat = .zip
    @State private var selectedDestination: ExportDestination = .shareSheet
    @State private var isStandardExporting = false
    @State private var standardExportTask: Task<Void, Never>?
    @State private var standardExportGenerationID = UUID()
    @State private var isPreparingChatGpt = false
    @State private var errorMessage: String?
    @State private var successMessage: String?
    // 項目A: バックアップ／復元のUI状態（Android BackupUiState と同じ役割分担）。
    @State private var isPreparingBackup = false
    @State private var isRestoringBackup = false
    @State private var preparedBackupArchive: PreparedExportArchive?
    @State private var backupErrorMessage: String?
    @State private var backupSuccessMessage: String?
    @State private var lastBackupRestoreResult: RinbamBackupRestoreResult?
    @State private var isShowingBackupExporter = false
    @State private var isShowingBackupImporter = false
    @State private var backupPrepareTask: Task<Void, Never>?
    // 項目4: AI共有の書き出し形式スイッチ（既定ZIP=現行どおり。対象集合は形式によらず同一）
    @State private var chatGptSelectedFormat: AIHandoffExportFormat = .zip
    @State private var shareItems: [Any] = []
    @State private var isShowingShareSheet = false
    @State private var isSharingPreparedChatGptFile = false
    @State private var isShowingFileExporter = false
    @State private var fileExportURL: URL?
    @State private var temporaryStandardExportURL: URL?
    @State private var exportMode: ExportMode = .standard
    @State private var selectedChatGptLocalTagIDs: Set<Int64> = []
    @State private var chatGptPreview: ChatGptExportPreview?
    @State private var chatGptPreviewError: String?
    @State private var isLoadingChatGptPreview = false
    @State private var chatGptPreviewRequestID = UUID()
    @State private var chatGptGenerationID = UUID()
    @State private var chatGptPreviewTask: Task<Void, Never>?
    @State private var chatGptPreparationTask: Task<Void, Never>?
    @State private var selectedPromptPreset: AIPromptPreset = .summarize
    // 項目7: アーカイブ除外トグル（既定false=現行どおり自動除外）と個別チェック外し
    @State private var chatGptIncludeArchived = false
    @State private var chatGptExcludedPublicSafeIDs: Set<String> = []
    @State private var chatGptFileCleanupTask: Task<Void, Never>?
    @State private var preparedChatGptFileURL: URL?
    @State private var preparedChatGptEntryCount: Int?
    @State private var preparedChatGptSnapshotToken: String?
    @State private var preparedChatGptSelectedTagIDs: Set<Int64> = []
    // 項目7: 準備済みZIPの対象絞り込み（チェック外し）の再検証用
    @State private var preparedChatGptExcludedPublicSafeIDs: Set<String> = []
    @State private var preparedChatGptGenerationID: UUID?

    init(model: URLSaverAppModel) {
        self.model = model
        self.aiProvider = .chatGPT
        _exportMode = State(initialValue: .standard)
    }

    fileprivate init(model: URLSaverAppModel, mode: ExportMode, aiProvider: AIHandoffProvider = .chatGPT) {
        self.model = model
        self.aiProvider = aiProvider
        _exportMode = State(initialValue: mode)
    }

    private var tagOptions: [URLExportTagOption] {
        URLExportArchiveBuilder.buildAvailableTags(
            localTags: model.localTags,
            localTagAssignments: model.localTagAssignments,
            sharedTags: model.sharedTags
        )
    }

    private var selectedItems: [SelectedExportItem] {
        var items: [SelectedExportItem] = []
        switch scope {
        case .all:
            if serviceType == .all && selectedTagIDs.isEmpty {
                items.append(SelectedExportItem(label: "すべて", kind: .scope))
            }
        case .singleTag, .multipleTags: break
        case .sharedTagsOnly: items.append(SelectedExportItem(label: "共有タグ", kind: .scope))
        }
        if serviceType != .all {
            items.append(SelectedExportItem(label: serviceType.displayName, kind: .service))
        }
        let tagItems = tagOptions
            .filter { selectedTagIDs.contains($0.id) }
            .map { SelectedExportItem(label: $0.name, kind: .tag, tagID: $0.id) }
        items.append(contentsOf: tagItems)

        var seen: Set<SelectedExportItem> = []
        return items.filter { seen.insert($0).inserted }
    }

    private var chatGptLocalTags: [LocalTagSummary] {
        model.localTags.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        ScreenContainer {
            VStack(spacing: 0) {
                exportHeader

                if exportMode == .standard {
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 14) {
                            sectionLabel("選択中")
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(selectedItems) { item in
                                        selectedChip(item)
                                    }
                                }
                                .padding(.trailing, 16)
                            }

                            sectionLabel("クイック選択")
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 9) {
                                    presetTile(label: "すべて", icon: "archivebox", selected: scope == .all && serviceType == .all) {
                                        scope = .all
                                        serviceType = .all
                                        selectedTagIDs.removeAll()
                                    }
                                    presetTile(label: "共有タグだけ", icon: "person.2", selected: scope == .sharedTagsOnly) {
                                        scope = .sharedTagsOnly
                                        selectedTagIDs.removeAll()
                                    }
                                    presetTile(label: "今日", icon: "calendar", selected: false) {
                                        let today = exportTodayDateInput()
                                        dateFromInput = today
                                        dateToInput = today
                                    }
                                    ForEach(servicePresetOrder, id: \.self) { item in
                                        presetTile(label: item.displayName, icon: "tag", selected: serviceType == item) {
                                            scope = .all
                                            serviceType = item
                                            selectedTagIDs.removeAll()
                                        }
                                    }
                                }
                                .padding(.trailing, 16)
                            }

                            sectionLabel("タグを選択")
                            if tagOptions.isEmpty {
                                Text("選択できるタグがありません")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundStyle(AppPalette.textSecondary)
                            } else {
                                TagFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                                    ForEach(tagOptions) { tag in
                                        tagCell(tag)
                                    }
                                }
                            }

                            if let errorMessage {
                                Text(errorMessage)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(AppPalette.danger)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            if let successMessage {
                                Text(successMessage)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(AppPalette.textSecondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }

                            sectionLabel("バックアップと復元")
                            backupRestoreSection

                            exportControlSheet
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 30)
                    }
                } else {
                    chatGptExportContent
                }
            }
        }
        .sheet(isPresented: $isShowingShareSheet, onDismiss: {
            let shouldDeleteChatGptFile = isSharingPreparedChatGptFile
            shareItems = []
            isSharingPreparedChatGptFile = false
            if shouldDeleteChatGptFile {
                // ChatGPT may finish importing the file after the system share
                // sheet has dismissed. Keep the temporary ZIP alive briefly so
                // the recipient cannot race the cleanup and open an empty chat.
                scheduleChatGptTemporaryFileCleanup()
            } else {
                invalidatePreparedChatGptFile(force: true)
                cleanupStandardExportFile()
            }
        }) {
            ActivityShareSheet(items: shareItems)
        }
        .sheet(isPresented: $isShowingFileExporter, onDismiss: {
            cleanupStandardExportFile()
        }) {
            if let fileExportURL {
                ExportDocumentPicker(fileURL: fileExportURL) { savedURL in
                    if let savedURL {
                        successMessage = "\(savedURL.lastPathComponent) を保存しました"
                    }
                    isShowingFileExporter = false
                }
            }
        }
        .sheet(isPresented: $isShowingBackupExporter, onDismiss: {
            // 保存完了・キャンセル両方で一時ファイルを破棄する（標準エクスポートと対称）。
            invalidatePreparedBackup()
        }) {
            if let preparedBackupArchive {
                ExportDocumentPicker(fileURL: preparedBackupArchive.fileURL) { savedURL in
                    if let savedURL {
                        backupSuccessMessage = "\(savedURL.lastPathComponent) を保存しました"
                    }
                    isShowingBackupExporter = false
                }
            }
        }
        .sheet(isPresented: $isShowingBackupImporter, onDismiss: {
            isRestoringBackup = false
        }) {
            BackupDocumentImporter { pickedURL in
                isShowingBackupImporter = false
                guard let pickedURL else { return }
                restoreBackupFrom(url: pickedURL)
            }
        }
        .onDisappear {
            if !isShowingFileExporter && !isShowingShareSheet && !isShowingBackupExporter {
                cancelStandardExportTask()
                chatGptPreviewTask?.cancel()
                chatGptPreparationTask?.cancel()
                if chatGptFileCleanupTask == nil {
                    invalidatePreparedChatGptFile(force: true)
                }
                cleanupStandardExportFile()
                cancelBackupPrepareTask()
                invalidatePreparedBackup()
            }
        }
    }

    private var exportModeSelector: some View {
        HStack(spacing: 8) {
            ForEach(ExportMode.allCases) { mode in
                let selected = exportMode == mode
                Button {
                    selectExportMode(mode)
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: mode.icon)
                            .font(.system(size: 15, weight: .semibold))
                        Text(mode.label)
                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(selected ? AppPalette.primaryStrong : AppPalette.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(
                        selected ? AppPalette.primary.opacity(0.18) : AppPalette.surfaceSoft,
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(selected ? AppPalette.primaryStrong : AppPalette.outlineSoft, lineWidth: selected ? 1.5 : 1)
                    )
                }
                .buttonStyle(.plain)
                .disabled(isStandardExporting || isPreparingChatGpt)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }

    private var chatGptExportContent: some View {
        let displayedSelection = selectedChatGptLocalTagIDs
        let displayedPreview = chatGptPreview

        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    Text("送りたい自作タグを選んでください")
                        .font(.system(size: 19, weight: .heavy, design: .rounded))
                        .foregroundStyle(AppPalette.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if chatGptLocalTags.isEmpty {
                    Text("自作タグがまだありません")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(AppPalette.textSecondary)
                } else {
                    TagFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                        ForEach(chatGptLocalTags) { tag in
                            chatGptTagCell(tag)
                        }
                    }
                }

                if isLoadingChatGptPreview {
                    HStack(spacing: 10) {
                        ProgressView().tint(AppPalette.primaryStrong)
                        Text("対象を確認しています")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(AppPalette.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                if let preview = displayedPreview {
                    HStack(spacing: 12) {
                        previewCountBadge(label: "対象", count: preview.eligibleCount - chatGptExcludedPublicSafeIDs.count, highlighted: true)
                        previewCountBadge(label: "除外", count: preview.excludedCount + chatGptExcludedPublicSafeIDs.count, highlighted: false)
                    }
                    if !preview.eligibleItems.isEmpty {
                        // 項目4: 書き出し形式スイッチ（AI共有のみ。対象集合は形式によらず同一）
                        VStack(alignment: .leading, spacing: 8) {
                            sectionLabel("書き出し形式")
                            HStack(spacing: 8) {
                                ForEach(AIHandoffExportFormat.allCases, id: \.rawValue) { format in
                                    chatGptFormatTile(format)
                                }
                            }
                            if chatGptSelectedFormat == .fullCopy && !isChatGptFullCopyAvailable {
                                Text("全文コピーは件数が少ない場合（20件以下・推定30,000字以下）のみ使えます")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(AppPalette.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        let estimatedCharacters = preview.eligibleItems
                            .filter { !chatGptExcludedPublicSafeIDs.contains($0.id) }
                            .reduce(0) { $0 + $1.archiveEntryJSON.utf8.count }
                        // 項目4: サイズ目安は選択中の形式に連動させる
                        let estimatedSizeLabel = chatGptSelectedFormat == .zip
                            ? "推定サイズ(ZIP): \(estimatedCharacters / 1024)KB・文字数\(estimatedCharacters)字"
                            : "推定サイズ(単一Markdown): \(estimatedCharacters / 1024)KB・文字数\(estimatedCharacters)字"
                        Text(estimatedSizeLabel)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(AppPalette.textSecondary)
                    }
                    if preview.eligibleItems.isEmpty {
                        Text("送れる保存リンクがありません")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(AppPalette.danger)
                    }
                    // 項目7: アーカイブ除外トグル（既定OFF=現行どおり除外）
                    Button {
                        chatGptIncludeArchived.toggle()
                        refreshChatGptPreview()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: chatGptIncludeArchived ? "checkmark.square.fill" : "square")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(chatGptIncludeArchived ? AppPalette.primaryStrong : AppPalette.textSecondary)
                                .accessibilityHidden(true)
                            Text("アーカイブ済みのURLも含める")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(AppPalette.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoadingChatGptPreview || isPreparingChatGpt)
                    .opacity((isLoadingChatGptPreview || isPreparingChatGpt) ? 0.62 : 1)
                    .accessibilityLabel("アーカイブ済みのURLも含める")
                    .accessibilityValue(chatGptIncludeArchived ? "オン" : "オフ")
                    .accessibilityHint("オンにするとアーカイブ済みのURLもAIに渡す対象に含まれます")
                    .accessibilityAddTraits(chatGptIncludeArchived ? .isSelected : [])
                    // 項目7: プレビューでの個別チェック外し
                    if !preview.eligibleItems.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("送る項目（チェックを外すと対象から除外されます）")
                                .font(.system(size: 14, weight: .heavy, design: .rounded))
                                .foregroundStyle(AppPalette.textPrimary)
                            ForEach(preview.eligibleItems) { item in
                                chatGptEntryToggleRow(item)
                            }
                        }
                        .padding(.top, 2)
                    }
                }

                DisclosureGroup("送る内容について") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("URL・タイトル・メモの抜粋などを渡します。")
                        Text("共有タグ・削除待ちのURLは対象外です。")
                        Text("アーカイブは既定で対象外ですが、チェックで含められます。")
                        Text("個人情報の伏せ字は完全ではありません。")
                        Text("質問と送信はAI側で行います。")
                        if let displayedPreview,
                           displayedPreview.excludedCount > 0 {
                            ForEach(ChatGptExportExclusionReason.allCases, id: \.rawValue) { reason in
                                if let count = displayedPreview.exclusionReasonCounts[reason], count > 0 {
                                    Text("・\(reason.displayName)：\(count)件")
                                }
                            }
                        }
                    }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(AppPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                }
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .foregroundStyle(AppPalette.textPrimary)
                .padding(14)
                .background(AppPalette.surfaceSoft, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                if let chatGptPreviewError {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(chatGptPreviewError)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(AppPalette.danger)
                            .fixedSize(horizontal: false, vertical: true)
                        Button {
                            refreshChatGptPreview()
                        } label: {
                            Label("もう一度確認", systemImage: "arrow.clockwise")
                                .font(.system(size: 14, weight: .heavy, design: .rounded))
                                .foregroundStyle(AppPalette.textPrimary)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 44)
                                .background(AppPalette.surfaceSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(AppPalette.outlineSoft, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(isLoadingChatGptPreview || isPreparingChatGpt)
                    }
                }

                if let displayedPreview, !displayedPreview.eligibleItems.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("AIへのお願い（共有時にクリップボードに自動コピー）")
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(AppPalette.textPrimary)
                        HStack(spacing: 8) {
                            presetButton(.summarize)
                            presetButton(.compare)
                            presetButton(.plan)
                        }
                    }
                    .padding(.top, 10)
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(AppPalette.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                AppActionButton(tone: .primary, enabled: canSendToChatGpt) {
                    sendChatGptFile(
                        displayedSelectedTagIDs: displayedSelection,
                        displayedSnapshotToken: displayedPreview?.snapshotToken,
                        displayedEntryCount: displayedPreview.map { preview in
                            preview.eligibleItems.filter { !chatGptExcludedPublicSafeIDs.contains($0.id) }.count
                        },
                        displayedFormat: chatGptSelectedFormat
                    )
                } label: {
                    if isPreparingChatGpt {
                        HStack(spacing: 8) {
                            ProgressView().tint(AppPalette.textPrimary)
                            Text("準備しています")
                        }
                    } else {
                        Text("\(aiProvider.displayName)に送る")
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .background(AppPalette.surface.opacity(0.98))
        }
    }

    private var canSendToChatGpt: Bool {
        let effectiveEligibleCount = chatGptPreview.map { preview in
            preview.eligibleItems.filter { !chatGptExcludedPublicSafeIDs.contains($0.id) }.count
        } ?? 0
        return !isPreparingChatGpt &&
            !isStandardExporting &&
            !isLoadingChatGptPreview &&
            !isShowingShareSheet &&
            chatGptPreviewError == nil &&
            !selectedChatGptLocalTagIDs.isEmpty &&
            effectiveEligibleCount > 0
    }

    /// 項目4: FULL_COPY（全文コピー）の選択可否。
    /// 対象20件以下 かつ 推定30,000字以下（=1回の貼り付けで扱いやすい分量）のときのみ許可する。
    private var isChatGptFullCopyAvailable: Bool {
        guard let preview = chatGptPreview else { return false }
        let included = preview.eligibleItems
            .filter { !chatGptExcludedPublicSafeIDs.contains($0.id) }
        let estimatedCharacters = included.reduce(0) { $0 + $1.archiveEntryJSON.utf8.count }
        return included.count <= 20 && estimatedCharacters <= 30_000
    }

    /// 項目4: 書き出し形式の選択。切り替えで準備済みアーカイブを無効化する。
    private func selectChatGptFormat(_ format: AIHandoffExportFormat) {
        if format == .fullCopy && !isChatGptFullCopyAvailable {
            errorMessage = "全文コピーは件数が少ない場合（20件以下・推定30,000字以下）のみ使えます。ZIPまたは単一Markdownを選んでください。"
            return
        }
        guard chatGptSelectedFormat != format else { return }
        invalidatePreparedChatGptFile()
        errorMessage = nil
        chatGptSelectedFormat = format
    }

    private func chatGptFormatTile(_ format: AIHandoffExportFormat) -> some View {
        let selected = chatGptSelectedFormat == format
        let unavailable = format == .fullCopy && !isChatGptFullCopyAvailable
        return Button {
            selectChatGptFormat(format)
        } label: {
            VStack(spacing: 4) {
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AppPalette.primaryStrong)
                }
                Text(format.displayName)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(selected ? AppPalette.primaryStrong : AppPalette.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(selected ? AppPalette.primary.opacity(0.18) : AppPalette.surfaceSoft)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(selected ? AppPalette.primaryStrong : AppPalette.outlineSoft, lineWidth: selected ? 2 : 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isPreparingChatGpt || isLoadingChatGptPreview || unavailable)
        .opacity(unavailable ? 0.55 : 1)
        .accessibilityLabel("書き出し形式 \(format.displayName)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private func presetButton(_ preset: AIPromptPreset) -> some View {
        let isSelected = selectedPromptPreset == preset
        Button {
            selectedPromptPreset = preset
        } label: {
            VStack(spacing: 4) {
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(AppPalette.primaryStrong)
                }
                Text(preset.label)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(isSelected ? AppPalette.primaryStrong : AppPalette.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(isSelected ? AppPalette.primary.opacity(0.18) : AppPalette.surfaceSoft)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isSelected ? AppPalette.primaryStrong : AppPalette.outlineSoft, lineWidth: isSelected ? 2 : 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func previewCountBadge(label: String, count: Int, highlighted: Bool) -> some View {
        Text("\(label) \(count)件")
            .font(.system(size: 15, weight: .heavy, design: .rounded))
            .foregroundStyle(highlighted ? AppPalette.primaryStrong : AppPalette.textSecondary)
            .padding(.horizontal, 12)
            .frame(minHeight: 38)
            .background(
                highlighted ? AppPalette.primary.opacity(0.16) : AppPalette.surfaceSoft,
                in: Capsule()
            )
    }


    private var exportControlSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionLabel("書き出し形式")
            HStack(spacing: 8) {
                ForEach(URLExportOutputFormat.allCases, id: \.rawValue) { item in
                    formatButton(item)
                }
            }

            sectionLabel("保存先")
            VStack(spacing: 8) {
                ForEach(ExportDestination.allCases) { item in
                    destinationRow(item)
                }
            }

            AppActionButton(tone: .primary, enabled: !isStandardExporting && !isPreparingChatGpt) {
                exportArchive()
            } label: {
                if isStandardExporting {
                    ProgressView().tint(AppPalette.textPrimary)
                } else {
                    Text("書き出す")
                }
            }
        }
        .padding(16)
        .background(AppPalette.surface, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(AppPalette.outlineSoft, lineWidth: 1.2)
        )
    }

    /// 項目A: バックアップ／復元セクション。
    /// - 常に個人データ警告を表示する（RinbamBackup.personalDataWarning）。
    /// - 書き出しは「バックアップを作成」。復元はドキュメントピッカーで選んだ
    ///   rinbam-backup-*.zip を現在のデータへマージする。
    /// - 復元結果は 追加／更新／スキップ／失敗 の件数で表示する。
    private var backupRestoreSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(RinbamBackup.personalDataWarning)
                .font(.system(size: 13))
                .foregroundStyle(AppPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let backupErrorMessage {
                Text(backupErrorMessage)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(AppPalette.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let backupSuccessMessage {
                Text(backupSuccessMessage)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(AppPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let lastBackupRestoreResult {
                Text(backupRestoreResultMessage(lastBackupRestoreResult))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(AppPalette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                AppActionButton(tone: .primary, enabled: !isBackupBusy) {
                    requestBackup()
                } label: {
                    if isPreparingBackup {
                        HStack(spacing: 10) {
                            ProgressView().tint(AppPalette.textPrimary)
                            Text("準備しています")
                        }
                    } else {
                        Text("バックアップを作成")
                    }
                }
                AppActionButton(tone: .secondary, enabled: !isBackupBusy) {
                    clearBackupMessages()
                    isShowingBackupImporter = true
                } label: {
                    if isRestoringBackup {
                        HStack(spacing: 10) {
                            ProgressView().tint(Color.white.opacity(0.95))
                            Text("復元しています")
                        }
                    } else {
                        Text("バックアップを復元")
                    }
                }
            }
        }
        .padding(16)
        .background(AppPalette.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(AppPalette.outlineSoft, lineWidth: 1.2)
        )
    }

    /// Android ExportViewModel.backupRestoreResultMessage と同じ文言。
    private func backupRestoreResultMessage(_ result: RinbamBackupRestoreResult) -> String {
        "復元しました：追加\(result.added)件・更新\(result.merged)件・スキップ\(result.skipped)件・失敗\(result.failed)件"
    }

    private var isBackupBusy: Bool {
        isPreparingBackup || isRestoringBackup || preparedBackupArchive != nil
    }

    /// バックアップ作成: アーカイブを準備し、保存先選択（fileExporter 相当）へ渡す。
    private func requestBackup() {
        guard !isBackupBusy else { return }
        backupPrepareTask?.cancel()
        clearBackupMessages()
        invalidatePreparedBackup()
        isPreparingBackup = true
        backupPrepareTask = Task { @MainActor in
            defer { isPreparingBackup = false }
            do {
                let archive = try await model.prepareBackupArchive()
                try Task.checkCancellation()
                preparedBackupArchive = archive
                isShowingBackupExporter = true
            } catch is CancellationError {
                // キャンセル時は黙って戻す（Androidと同じ）。
            } catch {
                backupErrorMessage = "バックアップを作成できませんでした。もう一度お試しください。"
            }
        }
    }

    /// 復元: 選んだバックアップZIPを読み込み、現在のデータへマージする。
    private func restoreBackupFrom(url pickedURL: URL) {
        guard !isBackupBusy else { return }
        guard pickedURL.startAccessingSecurityScopedResource() else {
            backupErrorMessage = "バックアップを復元できませんでした。"
            return
        }
        let shouldStopAccess = true
        isRestoringBackup = true
        backupPrepareTask = Task { @MainActor in
            defer {
                if shouldStopAccess { pickedURL.stopAccessingSecurityScopedResource() }
                isRestoringBackup = false
            }
            do {
                let data = try Data(contentsOf: pickedURL)
                try Task.checkCancellation()
                let result = try await model.restoreBackupArchive(data: data)
                try Task.checkCancellation()
                lastBackupRestoreResult = result
            } catch is CancellationError {
            } catch let error as RinbamBackupError {
                backupErrorMessage = error.userMessage
            } catch {
                backupErrorMessage = "バックアップを復元できませんでした。"
            }
        }
    }

    private func clearBackupMessages() {
        backupErrorMessage = nil
        backupSuccessMessage = nil
    }

    private func cancelBackupPrepareTask() {
        backupPrepareTask?.cancel()
        backupPrepareTask = nil
        isPreparingBackup = false
    }

    /// 準備済みバックアップ一時ファイルを破棄する（所有ディレクトリのみ）。
    private func invalidatePreparedBackup() {
        if let preparedBackupArchive {
            model.releasePreparedBackupArchive(preparedBackupArchive)
        }
        preparedBackupArchive = nil
    }

    private var exportHeader: some View {
        HStack(alignment: .center, spacing: 8) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(AppPalette.textPrimary)
                    .frame(width: 42, height: 42)
                    .background(AppPalette.surfaceSoft, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("閉じる")

            if exportMode == .chatGpt {
                AIProviderIconView(provider: aiProvider, size: 36)
                Text(aiProvider.displayName)
                    .font(.system(size: 27, weight: .heavy, design: .rounded))
                    .foregroundStyle(AppPalette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                    .layoutPriority(2)
            } else {
                Text("エクスポート")
                    .font(.system(size: 27, weight: .heavy, design: .rounded))
                    .foregroundStyle(AppPalette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                    .layoutPriority(2)
            }

            Spacer(minLength: 6)
        }
        .padding(.leading, 12)
        .padding(.trailing, 16)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 17, weight: .heavy, design: .rounded))
            .foregroundStyle(AppPalette.textPrimary)
    }

    private func presetTile(label: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                Text(label)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .lineLimit(1)
            }
            .foregroundStyle(selected ? AppPalette.primaryStrong : AppPalette.textPrimary)
            .padding(.horizontal, 12)
            .frame(height: 48)
            .background(selected ? AppPalette.primary.opacity(0.18) : AppPalette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(selected ? AppPalette.primaryStrong : AppPalette.outlineSoft, lineWidth: selected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func selectedChip(_ item: SelectedExportItem) -> some View {
        HStack(spacing: 6) {
            Text(item.label)
                .font(.system(size: 14, weight: .heavy, design: .rounded))
            Button {
                removeSelectedItem(item)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 18, height: 18)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(item.label)を外す")
        }
        .foregroundStyle(AppPalette.primaryStrong)
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(AppPalette.primary.opacity(0.18), in: Capsule())
        .overlay(Capsule().stroke(AppPalette.primaryStrong.opacity(0.45), lineWidth: 1))
    }

    private func removeSelectedItem(_ item: SelectedExportItem) {
        switch item.kind {
        case .scope:
            scope = .all
            selectedTagIDs.removeAll()
        case .service:
            serviceType = .all
        case .tag:
            if let tagID = item.tagID {
                selectedTagIDs.remove(tagID)
            }
            if selectedTagIDs.isEmpty {
                scope = .all
            }
        }
    }

    private func tagCell(_ tag: URLExportTagOption) -> some View {
        let selected = selectedTagIDs.contains(tag.id)
        return Button {
            if scope != .multipleTags && scope != .singleTag {
                scope = .multipleTags
            }
            toggleTag(tag.id)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: selected ? "checkmark" : "tag")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(selected ? AppPalette.primaryStrong : AppPalette.textSecondary)
                Text(tag.name)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(AppPalette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .background(selected ? AppPalette.primary.opacity(0.14) : AppPalette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(selected ? AppPalette.primaryStrong : AppPalette.outlineSoft, lineWidth: selected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func chatGptTagCell(_ tag: LocalTagSummary) -> some View {
        let selected = selectedChatGptLocalTagIDs.contains(tag.id)
        return Button {
            if selected {
                selectedChatGptLocalTagIDs.remove(tag.id)
            } else {
                selectedChatGptLocalTagIDs.insert(tag.id)
            }
            refreshChatGptPreview()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: selected ? "checkmark" : "tag")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(selected ? AppPalette.primaryStrong : AppPalette.textSecondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tag.name)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(AppPalette.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text("\(tag.activeURLCount)件")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(AppPalette.textSecondary)
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 52)
            .background(selected ? AppPalette.primary.opacity(0.14) : AppPalette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(selected ? AppPalette.primaryStrong : AppPalette.outlineSoft, lineWidth: selected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(tag.name)、\(tag.activeURLCount)件")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// 項目7: プレビューでの個別チェック外し行（チェックを外すと対象から除外される）。
    private func chatGptEntryToggleRow(_ item: ChatGptExportPreviewItem) -> some View {
        let included = !chatGptExcludedPublicSafeIDs.contains(item.id)
        return Button {
            invalidatePreparedChatGptFile()
            if chatGptExcludedPublicSafeIDs.contains(item.id) {
                chatGptExcludedPublicSafeIDs.remove(item.id)
            } else {
                chatGptExcludedPublicSafeIDs.insert(item.id)
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: included ? "checkmark.square.fill" : "square")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(included ? AppPalette.primaryStrong : AppPalette.textSecondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title.isEmpty ? "（タイトル未取得）" : item.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(AppPalette.textPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(item.normalizedURL)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(AppPalette.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(included ? Color.clear : AppPalette.surfaceSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(included ? AppPalette.primary.opacity(0.4) : AppPalette.outlineSoft, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isPreparingChatGpt)
        .opacity(isPreparingChatGpt ? 0.62 : 1)
        .accessibilityLabel(included ? "\(item.title)、対象に含める" : "\(item.title)、対象から除外")
        .accessibilityValue(included ? "含めています" : "除外しています")
        .accessibilityHint("タップして対象の内外を切り替えます")
        .accessibilityAddTraits(included ? .isSelected : [])
    }

    private func formatButton(_ item: URLExportOutputFormat) -> some View {
        let selected = selectedFormat == item
        return Button {
            selectedFormat = item
        } label: {
            VStack(spacing: 5) {
                Image(systemName: item.icon)
                    .font(.system(size: 18, weight: .semibold))
                Text(item.rawValue)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
            }
            .foregroundStyle(selected ? AppPalette.primaryStrong : AppPalette.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 68)
            .background(selected ? AppPalette.primary.opacity(0.16) : AppPalette.surfaceSoft, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(selected ? AppPalette.primaryStrong : AppPalette.outlineSoft, lineWidth: selected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func destinationRow(_ item: ExportDestination) -> some View {
        let selected = selectedDestination == item
        return Button {
            selectedDestination = item
        } label: {
            HStack(spacing: 10) {
                Image(systemName: item.icon)
                    .font(.system(size: 17, weight: .semibold))
                Text(item.label)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                Spacer()
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .bold))
                }
            }
            .foregroundStyle(selected ? AppPalette.primaryStrong : AppPalette.textPrimary)
            .padding(.horizontal, 12)
            .frame(height: 50)
            .background(selected ? AppPalette.primary.opacity(0.14) : AppPalette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(selected ? AppPalette.primaryStrong : AppPalette.outlineSoft, lineWidth: selected ? 1.4 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func exportSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        AppPanel {
            Text(title)
                .font(.system(size: 17, weight: .heavy, design: .rounded))
                .foregroundStyle(AppPalette.textPrimary)
            content()
        }
    }

    private func chipWrap<Data: RandomAccessCollection, Content: View>(
        _ data: Data,
        @ViewBuilder content: @escaping (Data.Element) -> Content
    ) -> some View where Data.Element: Identifiable {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 116), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(data) { item in
                content(item)
            }
        }
    }

    private func chipWrap<Data: RandomAccessCollection, Content: View>(
        _ data: Data,
        @ViewBuilder content: @escaping (Data.Element) -> Content
    ) -> some View where Data.Element: Hashable {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 116), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(Array(data), id: \.self) { item in
                content(item)
            }
        }
    }

    private func dateField(title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(AppPalette.textSecondary)
            TextField("YYYY-MM-DD", text: text)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(AppPalette.textPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.numbersAndPunctuation)
                .padding(.horizontal, 12)
                .padding(.vertical, 13)
                .background(AppPalette.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(AppPalette.outlineSoft, lineWidth: 1.2)
                )
        }
    }

    private func toggleTag(_ tagID: String) {
        if selectedTagIDs.contains(tagID) {
            selectedTagIDs.remove(tagID)
            return
        }
        if scope == .singleTag {
            selectedTagIDs = [tagID]
        } else {
            selectedTagIDs.insert(tagID)
        }
    }

    private func selectExportMode(_ mode: ExportMode) {
        guard exportMode != mode else { return }
        exportMode = mode
        errorMessage = nil
        successMessage = nil
        if mode == .chatGpt, chatGptPreview == nil, preparedChatGptFileURL == nil {
            refreshChatGptPreview()
        }
    }

    private func refreshChatGptPreview() {
        chatGptPreviewTask?.cancel()
        chatGptPreparationTask?.cancel()
        let selectedTagIDs = selectedChatGptLocalTagIDs
        let includeArchived = chatGptIncludeArchived
        let requestID = UUID()
        let generationID = UUID()
        chatGptPreviewRequestID = requestID
        chatGptGenerationID = generationID
        invalidatePreparedChatGptFile()
        chatGptPreview = nil
        chatGptPreviewError = nil
        errorMessage = nil
        isPreparingChatGpt = false
        // 新しいプレビューでは対象項目が変わるため、チェック外しの状態はリセットする
        chatGptExcludedPublicSafeIDs = []
        guard !selectedTagIDs.isEmpty else {
            isLoadingChatGptPreview = false
            return
        }
        isLoadingChatGptPreview = true
        let task = Task { @MainActor in
            do {
                let preview = try await model.chatGptExportPreview(
                    selectedLocalTagIDs: selectedTagIDs,
                    includeArchived: includeArchived
                )
                try Task.checkCancellation()
                guard requestID == chatGptPreviewRequestID,
                      generationID == chatGptGenerationID,
                      selectedTagIDs == selectedChatGptLocalTagIDs,
                      includeArchived == chatGptIncludeArchived else { return }
                chatGptPreview = preview
            } catch is CancellationError {
                return
            } catch {
                guard requestID == chatGptPreviewRequestID,
                      generationID == chatGptGenerationID,
                      selectedTagIDs == selectedChatGptLocalTagIDs,
                      includeArchived == chatGptIncludeArchived else { return }
                chatGptPreviewError = (error as? LocalizedError)?.errorDescription ?? "対象を確認できませんでした。もう一度お試しください。"
            }
            guard requestID == chatGptPreviewRequestID,
                  generationID == chatGptGenerationID,
                  selectedTagIDs == selectedChatGptLocalTagIDs,
                  includeArchived == chatGptIncludeArchived else { return }
            isLoadingChatGptPreview = false
            chatGptPreviewTask = nil
        }
        chatGptPreviewTask = task
    }

    private func sendChatGptFile(
        displayedSelectedTagIDs: Set<Int64>,
        displayedSnapshotToken: String?,
        displayedEntryCount: Int?,
        displayedFormat: AIHandoffExportFormat
    ) {
        guard !isLoadingChatGptPreview,
              !isPreparingChatGpt,
              !isShowingShareSheet else { return }
        errorMessage = nil
        successMessage = nil
        guard let preview = chatGptPreview else {
            chatGptPreviewError = "\(aiProvider.displayName)に送れる保存リンクがありません。タグを選び、対象を確認してからもう一度お試しください。"
            return
        }
        let effectiveEntryCount = preview.eligibleItems
            .filter { !chatGptExcludedPublicSafeIDs.contains($0.id) }
            .count
        guard !displayedSelectedTagIDs.isEmpty,
              displayedSnapshotToken == preview.snapshotToken,
              displayedEntryCount == effectiveEntryCount,
              displayedSelectedTagIDs == selectedChatGptLocalTagIDs,
              displayedFormat == chatGptSelectedFormat else {
            errorMessage = "対象が変わりました。もう一度確認してください。"
            return
        }
        // 項目4: FULL_COPY はタイル選択時点でしきい値を満たしていることを送信時にも再検証する
        if displayedFormat == .fullCopy && !isChatGptFullCopyAvailable {
            errorMessage = "全文コピーは件数が少ない場合（20件以下・推定30,000字以下）のみ使えます。ZIPまたは単一Markdownを選んでください。"
            return
        }
        guard effectiveEntryCount > 0 else {
            chatGptPreviewError = "\(aiProvider.displayName)に送れる保存リンクがありません。チェックを外した項目を確認してください。"
            return
        }

        chatGptPreparationTask?.cancel()
        let selectedTagIDs = displayedSelectedTagIDs
        let expectedSnapshotToken = displayedSnapshotToken ?? ""
        let expectedEntryCount = displayedEntryCount ?? 0
        let excludedPublicSafeIDs = chatGptExcludedPublicSafeIDs
        let includeArchived = chatGptIncludeArchived
        let generationID = chatGptGenerationID
        let outputFormat = displayedFormat
        invalidatePreparedChatGptFile()
        isPreparingChatGpt = true
        let task = Task { @MainActor in
            var generatedFileURL: URL?
            do {
                let archive = try await model.prepareChatGptExportArchive(
                    selectedLocalTagIDs: selectedTagIDs,
                    expectedSnapshotToken: expectedSnapshotToken,
                    includeArchived: includeArchived,
                    excludedPublicSafeIDs: excludedPublicSafeIDs,
                    outputFormat: outputFormat
                )
                try Task.checkCancellation()
                guard archive.entryCount == expectedEntryCount else {
                    throw URLExportError.invalidRequest("対象の保存リンクが更新されました。内容を確認して、もう一度お試しください。")
                }
                let fileURL = try validatedPreparedArchiveFile(archive)
                generatedFileURL = fileURL
                try Task.checkCancellation()
                guard selectedTagIDs == selectedChatGptLocalTagIDs,
                      generationID == chatGptGenerationID,
                      chatGptPreview?.snapshotToken == expectedSnapshotToken else {
                    removeChatGptTemporaryFile(at: fileURL)
                    generatedFileURL = nil
                    throw URLExportError.invalidRequest("選択または対象の内容が変わりました。内容を確認して、もう一度お試しください。")
                }
                preparedChatGptFileURL = fileURL
                preparedChatGptEntryCount = archive.entryCount
                preparedChatGptSnapshotToken = expectedSnapshotToken
                preparedChatGptSelectedTagIDs = selectedTagIDs
                preparedChatGptExcludedPublicSafeIDs = excludedPublicSafeIDs
                preparedChatGptGenerationID = generationID
                generatedFileURL = nil
                sharePreparedChatGptFile()
            } catch is CancellationError {
                if let generatedFileURL {
                    removeChatGptTemporaryFile(at: generatedFileURL)
                }
            } catch {
                if let generatedFileURL {
                    removeChatGptTemporaryFile(at: generatedFileURL)
                }
                guard generationID == chatGptGenerationID else { return }
                let message = (error as? LocalizedError)?.errorDescription ?? "\(aiProvider.displayName)用ZIPを作成できませんでした。もう一度お試しください。"
                isPreparingChatGpt = false
                refreshChatGptPreview()
                errorMessage = message
            }
            if generationID == chatGptGenerationID {
                isPreparingChatGpt = false
                chatGptPreparationTask = nil
            }
        }
        chatGptPreparationTask = task
    }

    private func sharePreparedChatGptFile() {
        let effectiveExcludedIDs = Set(
            chatGptPreview?.eligibleItems.map(\.id).filter { chatGptExcludedPublicSafeIDs.contains($0) } ?? []
        )
        guard let preparedChatGptFileURL,
              FileManager.default.fileExists(atPath: preparedChatGptFileURL.path),
              preparedChatGptSnapshotToken == chatGptPreview?.snapshotToken,
              preparedChatGptSelectedTagIDs == selectedChatGptLocalTagIDs,
              preparedChatGptGenerationID == chatGptGenerationID,
              preparedChatGptExcludedPublicSafeIDs == effectiveExcludedIDs else {
            errorMessage = "対象が変わりました。もう一度確認してください。"
            return
        }
        errorMessage = nil
        if chatGptSelectedFormat == .fullCopy {
            // 項目4: 全文コピーは共有シートを開かず、プロンプト＋本文をクリップボードへ入れる
            do {
                let documentText = try String(contentsOf: preparedChatGptFileURL, encoding: .utf8)
                UIPasteboard.general.string =
                    promptText(for: selectedPromptPreset, outputFormat: .fullCopy) + "\n\n---\n\n" + documentText
            } catch {
                errorMessage = "エクスポートファイルを確認できません。もう一度作成してください。"
                return
            }
            let entryCount = preparedChatGptEntryCount ?? 0
            invalidatePreparedChatGptFile(force: true)
            successMessage = "\(entryCount)件の全文をクリップボードにコピーしました"
            return
        }
        // プリセットプロンプトをクリップボードに自動コピー
        UIPasteboard.general.string = promptText(for: selectedPromptPreset, outputFormat: chatGptSelectedFormat)
        shareItems = [preparedChatGptFileURL]
        isSharingPreparedChatGptFile = true
        isShowingShareSheet = true
    }

    private func invalidatePreparedChatGptFile(force: Bool = false) {
        guard force || !isShowingShareSheet else { return }
        chatGptFileCleanupTask?.cancel()
        chatGptFileCleanupTask = nil
        if let preparedChatGptFileURL {
            removeChatGptTemporaryFile(at: preparedChatGptFileURL)
        }
        preparedChatGptFileURL = nil
        preparedChatGptEntryCount = nil
        preparedChatGptSnapshotToken = nil
        preparedChatGptSelectedTagIDs = []
        preparedChatGptExcludedPublicSafeIDs = []
        preparedChatGptGenerationID = nil
        successMessage = nil
    }

    private func scheduleChatGptTemporaryFileCleanup() {
        chatGptFileCleanupTask?.cancel()
        guard let preparedChatGptFileURL else { return }
        chatGptFileCleanupTask = Task { @MainActor in
            do {
                try await Task.sleep(nanoseconds: 60_000_000_000)
            } catch {
                return
            }
            guard self.preparedChatGptFileURL == preparedChatGptFileURL else { return }
            self.chatGptFileCleanupTask = nil
            self.invalidatePreparedChatGptFile(force: true)
        }
    }

    private func removeChatGptTemporaryFile(at fileURL: URL) {
        removeOwnedExportFile(at: fileURL)
    }

    private func cleanupStandardExportFile() {
        let fileURL = temporaryStandardExportURL
        temporaryStandardExportURL = nil
        fileExportURL = nil
        if let fileURL {
            removeOwnedExportFile(at: fileURL)
        }
    }

    private func cancelStandardExportTask() {
        standardExportTask?.cancel()
        standardExportTask = nil
        standardExportGenerationID = UUID()
        isStandardExporting = false
    }

    private func removeOwnedExportFile(at fileURL: URL) {
        let directoryURL = fileURL.deletingLastPathComponent()
        let directoryName = directoryURL.lastPathComponent
        guard directoryName.hasPrefix("rinbam-chatgpt-task-") ||
                directoryName.hasPrefix("rinbam-export-task-") ||
                directoryName.hasPrefix("rinbam-backup-task-") else { return }
        try? FileManager.default.removeItem(at: directoryURL)
    }

    private func validatedPreparedArchiveFile(_ archive: PreparedExportArchive) throws -> URL {
        let fileURL = archive.fileURL.standardizedFileURL
        let values = try fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true,
              Int64(values.fileSize ?? -1) == archive.byteCount,
              fileURL.lastPathComponent == archive.fileName else {
            throw URLExportError.invalidRequest(
                "エクスポートファイルを確認できません。もう一度作成してください。"
            )
        }
        return fileURL
    }

    private func exportArchive() {
        errorMessage = nil
        successMessage = nil
        do {
            let request = URLExportRequest(
                scope: scope,
                selectedTagIDs: selectedTagIDs,
                recordStateFilter: recordStateFilter,
                serviceType: serviceType == .all ? nil : serviceType,
                onlyWithMemo: onlyWithMemo,
                dateFrom: try parseDate(dateFromInput),
                dateTo: try parseDate(dateToInput),
                outputFormat: selectedFormat
            )
            let destination = selectedDestination
            standardExportTask?.cancel()
            standardExportTask = nil
            standardExportGenerationID = UUID()
            let generationID = standardExportGenerationID
            cleanupStandardExportFile()
            isStandardExporting = true
            let task = Task { @MainActor in
                var generatedFileURL: URL?
                do {
                    cleanupStaleChatGptTemporaryDirectories()
                    let archive = try await model.prepareExportArchive(request: request)
                    let fileURL = try validatedPreparedArchiveFile(archive)
                    generatedFileURL = fileURL
                    try Task.checkCancellation()
                    guard generationID == standardExportGenerationID else {
                        throw CancellationError()
                    }
                    cleanupStandardExportFile()
                    temporaryStandardExportURL = fileURL
                    generatedFileURL = nil
                    isStandardExporting = false
                    standardExportTask = nil
                    switch destination {
                    case .shareSheet:
                        shareItems = [fileURL]
                        isSharingPreparedChatGptFile = false
                        isShowingShareSheet = true
                    case .file:
                        fileExportURL = fileURL
                        isShowingFileExporter = true
                    }
                } catch is CancellationError {
                    if let generatedFileURL {
                        removeOwnedExportFile(at: generatedFileURL)
                    }
                    if generationID == standardExportGenerationID {
                        isStandardExporting = false
                        standardExportTask = nil
                    }
                } catch {
                    if let generatedFileURL {
                        removeOwnedExportFile(at: generatedFileURL)
                    }
                    guard generationID == standardExportGenerationID else { return }
                    isStandardExporting = false
                    standardExportTask = nil
                    errorMessage = (error as? LocalizedError)?.errorDescription ?? "エクスポートできませんでした。"
                }
            }
            standardExportTask = task
        } catch {
            isStandardExporting = false
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "エクスポートできませんでした。"
        }
    }

    private func parseDate(_ text: String) throws -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: trimmed) else {
            throw URLExportError.invalidRequest("日付はYYYY-MM-DD形式で入力してください。")
        }
        return date
    }
}

struct ChatGptExportSheet: View {
    @ObservedObject var model: URLSaverAppModel
    let provider: AIHandoffProvider

    init(model: URLSaverAppModel, provider: AIHandoffProvider = .chatGPT) {
        self.model = model
        self.provider = provider
    }

    var body: some View {
        ExportSheet(model: model, mode: .chatGpt, aiProvider: provider)
    }
}

private extension URLExportOutputFormat {
    var icon: String {
        switch self {
        case .zip: return "archivebox"
        case .json: return "doc.text"
        }
    }
}

fileprivate enum ExportMode: String, CaseIterable, Identifiable {
    case standard
    case chatGpt

    var id: String { rawValue }

    var label: String {
        switch self {
        case .standard: return "通常の書き出し"
        case .chatGpt: return "ChatGPT"
        }
    }

    var icon: String {
        switch self {
        case .standard: return "square.and.arrow.up"
        case .chatGpt: return "bubble.left.and.text.bubble.right"
        }
    }
}

private enum ExportDestination: CaseIterable, Identifiable {
    case shareSheet
    case file

    var id: String { label }

    var label: String {
        switch self {
        case .shareSheet: return "共有シート"
        case .file: return "ファイルに保存"
        }
    }

    var icon: String {
        switch self {
        case .shareSheet: return "square.and.arrow.up"
        case .file: return "folder"
        }
    }
}

private let servicePresetOrder: [ServiceType] = [.tiktok, .instagram, .youtube, .x, .web]

private struct SelectedExportItem: Identifiable, Hashable {
    let label: String
    let kind: SelectedExportItemKind
    var tagID: String?

    var id: String {
        "\(kind.rawValue):\(tagID ?? label)"
    }
}

private enum SelectedExportItemKind: String, Hashable {
    case scope
    case service
    case tag
}

private struct TagFlowLayout: Layout {
    var horizontalSpacing: CGFloat
    var verticalSpacing: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let rows = rows(in: maxWidth, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.reduce(CGFloat.zero) { total, row in
            total + row.height
        } + CGFloat(max(rows.count - 1, 0)) * verticalSpacing
        return CGSize(width: width, height: height)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        var y = bounds.minY
        for row in rows(in: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for item in row.items {
                subviews[item.index].place(
                    at: CGPoint(x: x, y: y),
                    proposal: ProposedViewSize(item.size)
                )
                x += item.size.width + horizontalSpacing
            }
            y += row.height + verticalSpacing
        }
    }

    private func rows(in maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()

        for index in subviews.indices {
            let measured = subviews[index].sizeThatFits(.unspecified)
            let size = CGSize(width: min(measured.width, maxWidth), height: measured.height)
            let nextWidth = current.items.isEmpty ? size.width : current.width + horizontalSpacing + size.width

            if !current.items.isEmpty && nextWidth > maxWidth {
                rows.append(current)
                current = Row()
            }

            current.items.append(Item(index: index, size: size))
            current.width = current.items.count == 1 ? size.width : current.width + horizontalSpacing + size.width
            current.height = max(current.height, size.height)
        }

        if !current.items.isEmpty {
            rows.append(current)
        }
        return rows
    }

    private struct Row {
        var items: [Item] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private struct Item {
        let index: Int
        let size: CGSize
    }
}

private struct ExportDocumentPicker: UIViewControllerRepresentable {
    let fileURL: URL
    let onFinish: (URL?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinish: onFinish)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting: [fileURL], asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let onFinish: (URL?) -> Void

        init(onFinish: @escaping (URL?) -> Void) {
            self.onFinish = onFinish
        }

        func documentPicker(
            _ controller: UIDocumentPickerViewController,
            didPickDocumentsAt urls: [URL]
        ) {
            onFinish(urls.first)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onFinish(nil)
        }
    }
}

/// 項目A: 復元用ドキュメントピッカー。application/zip のバックアップファイルだけを選ばせる。
private struct BackupDocumentImporter: UIViewControllerRepresentable {
    let onFinish: (URL?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinish: onFinish)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let zipType = UTType(mimeType: RinbamBackup.mimeType) ?? UTType.zip
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [zipType], asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let onFinish: (URL?) -> Void

        init(onFinish: @escaping (URL?) -> Void) {
            self.onFinish = onFinish
        }

        func documentPicker(
            _ controller: UIDocumentPickerViewController,
            didPickDocumentsAt urls: [URL]
        ) {
            onFinish(urls.first)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onFinish(nil)
        }
    }
}
