import AVKit
import SwiftUI
import UIKit

struct DetailView: View {
    @ObservedObject private var tagTints = TagTintPreferences.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var tagPanelLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
    }
    let entryID: Int64
    @ObservedObject var model: URLSaverAppModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var titleText = ""
    @State private var memoText = ""
    @State private var isEditingTitle = false
    @State private var isSavingTitle = false
    @State private var titleSaveError: String?
    @State private var isShowingMemoEditor = false
    @State private var isSavingMemo = false
    @State private var memoSaveError: String?
    @State private var isShowingDeleteConfirm = false
    @State private var isShowingDetails = false
    @State private var isRetryingMetadata = false
    @State private var isShowingLocalTagEditor = false
    @State private var isShowingSharedTagEditor = false
    @State private var isRemovingTag = false
    @State private var isSavingMedia = false
    @State private var isSavingPhoto = false
    @State private var isShowingMediaViewer = false

    private var entry: URLRecord? {
        model.entry(for: entryID)
    }

    private var savedAppMediaItems: [SavedAppMediaFile] {
        _ = model.mediaSaveRevision
        return model.savedAppMediaItemsForEntry(entryID: entryID)
    }

    private var canOfferMediaAction: Bool {
        guard let entry else { return false }
        return entry.localProvenanceCount > 0 &&
            entry.recordState == .active &&
            [.youtube, .tiktok, .instagram].contains(entry.serviceType)
    }

    private var shouldShowMediaAction: Bool {
        !savedAppMediaItems.isEmpty || canOfferMediaAction
    }

    /// 項目B: エントリにサムネイル画像があるときだけ写真保存の導線を出す。
    /// 画像が取得できないエントリでは静かに隠す。
    private var canOfferPhotoAction: Bool {
        guard let entry else { return false }
        guard let thumbnailURL = entry.thumbnailURL, !thumbnailURL.isEmpty else { return false }
        return URL(string: thumbnailURL) != nil
    }

    private var isTextCard: Bool {
        URLRules.isTextCardHost(entry?.normalizedHost)
    }

    private var textCardBody: String {
        if let body = entry?.fetchedBody {
            let text = body.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                return text
            }
        }
        return entry?.originalURL ?? ""
    }

    private var assignedSharedTags: [SharedTagSummary] {
        guard model.sharedTagCloudState.isConfigured else { return [] }
        return model.loadSharedTagsForEntry(entryID: entryID)
    }

    private var assignedLocalTags: [LocalTagSummary] {
        model.loadLocalTagsForEntry(entryID: entryID)
    }

    // MARK: - 項目C: 端末内で完結するタイトル／タグ候補（ローカル提案）

    /// 同一ドメインのエントリに付いている自作タグID（SAME_DOMAIN 元データ）。
    /// エントリは不変なのでホストが同じ間は値が変わらない。
    @State private var sameDomainTagIDs: Set<Int64> = []

    private var suggestedTitle: String? {
        guard let entry else { return nil }
        return LocalSuggestion.titleSuggestion(
            userTitle: entry.userTitle,
            fetchedTitle: entry.fetchedTitle,
            fetchedBody: entry.fetchedBody,
            bodySummary: entry.bodySummary,
            description: entry.description
        )
    }

    private var suggestedTagItems: [LocalSuggestion.TagSuggestion] {
        guard let entry else { return [] }
        let assignedTagIDs = Set(model.loadLocalTagsForEntry(entryID: entryID).map(\.id))
        return LocalSuggestion.tagSuggestions(
            candidateTags: model.localTags,
            assignedTagIDs: assignedTagIDs,
            sameDomainTagIDs: sameDomainTagIDs,
            titleText: [entry.userTitle, entry.fetchedTitle]
                .compactMap { $0 }
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                .joined(separator: " "),
            bodyText: [entry.bodySummary, entry.fetchedBody, entry.description]
                .compactMap { $0 }
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                .joined(separator: " ")
        )
    }

    private func adoptSuggestedTitle(_ candidate: String) {
        guard !isSavingTitle else { return }
        isSavingTitle = true
        titleText = candidate
        Task {
            let saved = await model.saveTitle(entryID: entryID, text: candidate)
            isSavingTitle = false
            if saved {
                isEditingTitle = false
                titleSaveError = nil
            } else {
                // 保存に失敗したときは編集欄に候補を入れた状態を保持し、再試行できるようにする。
                isEditingTitle = true
                titleSaveError = "タイトルを保存できませんでした。入力内容は保持されています。もう一度お試しください。"
            }
        }
    }

    private func addSuggestedTag(_ tagID: Int64) {
        guard !isRemovingTag else { return }
        isRemovingTag = true
        Task {
            _ = await model.addEntry(entryID, toLocalTag: tagID)
            isRemovingTag = false
        }
    }

    private func loadSameDomainTagIDs() {
        guard let entry, !entry.normalizedHost.isEmpty else { return }
        let host = entry.normalizedHost
        Task {
            let ids = model.loadLocalTagIDsForHost(host)
            await MainActor.run {
                if !ids.isEmpty {
                    sameDomainTagIDs = ids
                }
            }
        }
    }

    var body: some View {
        ScreenContainer {
            VStack(spacing: 0) {
                ScreenHeader(
                    title: "詳細",
                    leadingButton: ScreenHeaderButton(
                        icon: "arrow.left",
                        accessibilityLabel: "戻る",
                        action: { dismiss() }
                    ),
                    trailingButtons: entry == nil ? [] : [
                        ScreenHeaderButton(
                            icon: "arrow.clockwise",
                            accessibilityLabel: "読み込み",
                            action: { reloadMetadata() }
                        )
                    ]
                )

                if let entry {
                    let contentProjection = detailBodyProjection(
                        summary: entry.bodySummary,
                        body: entry.fetchedBody
                    )
                    GeometryReader { proxy in
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 14) {
                                if let thumbnailURL = entry.thumbnailURL, let url = URL(string: thumbnailURL) {
                                    AppPanel(strong: true, padded: false) {
                                        DetailThumbnailImage(url: url, serviceType: entry.serviceType)
                                    }
                                }

                                DetailTitlePanel {
                                    HStack(alignment: .top, spacing: 12) {
                                        VStack(alignment: .leading, spacing: 12) {
                                            if isEditingTitle {
                                                TextField("タイトル", text: $titleText, axis: .vertical)
                                                    .font(.system(.title2, design: .rounded).weight(.heavy))
                                                    .textFieldStyle(.plain)
                                                    .padding(.horizontal, 14)
                                                    .padding(.vertical, 16)
                                                    .background(
                                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                            .fill(Color.white.opacity(0.06))
                                                    )
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                            .stroke(AppPalette.outline, lineWidth: 1.5)
                                                    )
                                                    .onChange(of: titleText) { _, _ in
                                                        titleSaveError = nil
                                                    }
                                                    .submitLabel(.done)
                                                    .onSubmit {
                                                        guard !isSavingTitle else { return }
                                                        isSavingTitle = true
                                                        Task {
                                                            let saved = await model.saveTitle(entryID: entryID, text: titleText)
                                                            isSavingTitle = false
                                                            if saved {
                                                                isEditingTitle = false
                                                                titleSaveError = nil
                                                            } else {
                                                                titleSaveError = "タイトルを保存できませんでした。入力内容は保持されています。もう一度お試しください。"
                                                            }
                                                        }
                                                    }
                                            } else {
                                                Text(preferredDisplayTitle(for: entry))
                                                    .font(.system(.title2, design: .rounded).weight(.heavy))
                                                    .foregroundStyle(Color.white.opacity(0.96))
                                                    .multilineTextAlignment(.leading)
                                                    .lineLimit(3)
                                                    .fixedSize(horizontal: false, vertical: true)
                                            }

                                            HStack(spacing: 10) {
                                                ServiceBadgeView(serviceType: entry.serviceType, badgeImageURL: entry.badgeImageURL, reloadKey: entry.metadataFetchedAt)
                                                Text(detailServiceLabel(for: entry))
                                                    .font(.system(size: 18, weight: .medium))
                                                    .foregroundStyle(Color.white.opacity(0.84))
                                                    .lineLimit(1)
                                            }
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)

                                        Spacer(minLength: 10)

                                        Button {
                                            if isEditingTitle {
                                                isEditingTitle = false
                                                titleText = entry.userTitle ?? ""
                                            } else {
                                                isEditingTitle = true
                                                titleText = entry.userTitle ?? ""
                                            }
                                        } label: {
                                            Image(systemName: isEditingTitle ? "xmark" : "pencil")
                                                .font(.system(size: 14, weight: .bold))
                                                .foregroundStyle(Color.white.opacity(0.85))
                                                .frame(width: 42, height: 42)
                                        }
                                    }

                                            if isEditingTitle {
                                        if let titleSaveError {
                                            Label(titleSaveError, systemImage: "exclamationmark.triangle.fill")
                                                .font(.system(.callout).weight(.semibold))
                                                .foregroundStyle(AppPalette.warning)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }

                                        HStack(spacing: 10) {
                                            AppActionButton {
                                                isEditingTitle = false
                                                titleText = entry.userTitle ?? ""
                                                titleSaveError = nil
                                            } label: {
                                                Text("キャンセル")
                                            }

                                            AppActionButton(tone: .primary, enabled: !isSavingTitle) {
                                                guard !isSavingTitle else { return }
                                                isSavingTitle = true
                                                Task {
                                                    let saved = await model.saveTitle(entryID: entryID, text: titleText)
                                                    isSavingTitle = false
                                                    if saved {
                                                        isEditingTitle = false
                                                        titleSaveError = nil
                                                    } else {
                                                        titleSaveError = "タイトルを保存できませんでした。入力内容は保持されています。もう一度お試しください。"
                                                    }
                                                }
                                            } label: {
                                                if isSavingTitle {
                                                    ProgressView().tint(Color.white)
                                                } else {
                                                    Text(titleSaveError == nil ? "保存" : "再試行")
                                                }
                                            }
                                        }
                                    }
                                }

                                // 項目C: 端末内で完結するタイトル／タグ候補。候補があるときだけ表示し、
                                // 採用はユーザーのタップ操作のみ（自動反映しない）。
                                if let suggestedTitle = suggestedTitle {
                                    AppPanel {
                                        DetailSectionLabel(text: "タイトル候補")
                                        Text(suggestedTitle)
                                            .font(.system(size: 17, weight: .medium))
                                            .foregroundStyle(AppPalette.textPrimary)
                                            .lineLimit(2)
                                            .fixedSize(horizontal: false, vertical: true)
                                        AppActionButton(tone: .primary, enabled: !isSavingTitle) {
                                            adoptSuggestedTitle(suggestedTitle)
                                        } label: {
                                            Text("このタイトルにする")
                                        }
                                    }
                                }
                                if !suggestedTagItems.isEmpty {
                                    AppPanel {
                                        DetailSectionLabel(text: "タグ候補")
                                        ForEach(suggestedTagItems, id: \.tagID) { suggestion in
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text(LocalSuggestion.tagSuggestionReasonLabel(suggestion.reason))
                                                    .font(.system(.caption).weight(.medium))
                                                    .foregroundStyle(AppPalette.textSecondary)
                                                HStack(spacing: 10) {
                                                    Text(suggestion.tagName)
                                                        .font(.system(.body).weight(.semibold))
                                                        .foregroundStyle(AppPalette.textPrimary)
                                                        .lineLimit(1)
                                                    Spacer()
                                                    Button {
                                                        addSuggestedTag(suggestion.tagID)
                                                    } label: {
                                                        Text("追加")
                                                            .font(.system(.subheadline).weight(.bold))
                                                            .padding(.horizontal, 14)
                                                            .padding(.vertical, 8)
                                                            .background(
                                                                Capsule().fill(AppPalette.primary.opacity(0.18))
                                                            )
                                                            .foregroundStyle(AppPalette.primaryStrong)
                                                    }
                                                    .buttonStyle(.plain)
                                                }
                                            }
                                        }
                                    }
                                }

                                if isSocialPostContentService(entry.serviceType) {
                                    if let body = socialDetailBodyText(for: entry) {
                                        AppPanel(padded: false) {
                                            ExpandableDetailBodySection(label: bodyLabel(for: entry), text: body)
                                                .padding(.horizontal, 20)
                                                .padding(.vertical, 12)
                                        }
                                    }
                                } else {
                                    if let summary = contentProjection.summary, !summary.isEmpty {
                                        AppPanel {
                                            DetailSectionLabel(text: summaryLabel(for: entry))
                                            Text(summary)
                                                .font(.system(size: 17, weight: .medium))
                                                .foregroundStyle(AppPalette.textSecondary)
                                        }
                                    }

                                    if let body = contentProjection.body, !body.isEmpty {
                                        AppPanel {
                                            DetailSectionLabel(text: bodyLabel(for: entry))
                                            Text(body)
                                                .font(.system(size: 17, weight: .medium))
                                                .foregroundStyle(AppPalette.textSecondary)
                                        }
                                    }
                                }

                                tagPanelLayout {
                                    DetailTagSummaryPanel(
                                        title: "共有タグ",
                                        emptyText: model.sharedTagCloudState.isConfigured
                                            ? "まだ共有タグは付いていません"
                                            : "共有タグは現在利用できません",
                                        tags: assignedSharedTags.map { tag in
                                            DetailTagSummaryItem(
                                                id: "shared-\(tag.remoteTagID)",
                                                name: tag.name,
                                                tint: tagTints.tint(for: TagTintPreferences.sharedKey(accountID: model.sharedTagCloudState.authUserID, remoteID: tag.remoteTagID)),
                                                canRemove: !isRemovingTag && (tag.currentUserRole == .owner || tag.currentUserRole == .editor),
                                                onRemove: {
                                                    guard !isRemovingTag else { return }
                                                    isRemovingTag = true
                                                    Task {
                                                        _ = await model.removeEntry(entryID, fromSharedTag: tag.remoteTagID)
                                                        isRemovingTag = false
                                                    }
                                                }
                                            )
                                        },
                                        isEditEnabled: model.sharedTagCloudState.isConfigured,
                                        onEdit: {
                                            guard model.sharedTagCloudState.isConfigured else { return }
                                            isShowingSharedTagEditor = true
                                        }
                                    )
                                    DetailTagSummaryPanel(
                                        title: "自作タグ",
                                        emptyText: "まだ自作タグは付いていません",
                                        tags: assignedLocalTags.map { tag in
                                            DetailTagSummaryItem(
                                                id: "local-\(tag.id)",
                                                name: tag.name,
                                                tint: tagTints.tint(for: TagTintPreferences.localKey(tag.id)),
                                                canRemove: !isRemovingTag,
                                                onRemove: {
                                                    guard !isRemovingTag else { return }
                                                    isRemovingTag = true
                                                    Task {
                                                        _ = await model.removeEntry(entryID, fromLocalTag: tag.id)
                                                        isRemovingTag = false
                                                    }
                                                }
                                            )
                                        },
                                        onEdit: { isShowingLocalTagEditor = true }
                                    )

                                }

                                VStack(spacing: 10) {
                                    if isTextCard {
                                        ElegantDetailButton(tone: .primary) {
                                            UIPasteboard.general.string = textCardBody
                                        } label: {
                                            Text("コピー")
                                        }
                                    } else {
                                        ElegantDetailButton(tone: .primary) {
                                            if let url = URL(string: entry.openURL) {
                                                openURL(url)
                                            }
                                        } label: {
                                            Text("開く")
                                        }
                                    }

                                    HStack(spacing: 10) {
                                        if !isTextCard {
                                            ElegantDetailButton(tone: .secondary) {
                                                UIPasteboard.general.string = entry.openURL
                                            } label: {
                                                Text("コピー")
                                            }
                                        }

                                        ElegantDetailButton(tone: .secondary) {
                                            Task {
                                                if entry.recordState == .archived {
                                                    _ = await model.restoreFromArchive(entryID: entry.id)
                                                } else {
                                                    await model.archive(entryID: entry.id)
                                                }
                                                dismiss()
                                            }
                                        } label: {
                                            Text(entry.recordState == .archived ? "アーカイブ解除" : "アーカイブ")
                                        }
                                    }

                                    if shouldShowMediaAction {
                                        AppActionButton(enabled: !isSavingMedia) {
                                            if !savedAppMediaItems.isEmpty {
                                                isShowingMediaViewer = true
                                            } else {
                                                isSavingMedia = true
                                                Task {
                                                    let saved = await model.saveMediaForEntry(entryID: entryID)
                                                    isSavingMedia = false
                                                    if saved, !savedAppMediaItems.isEmpty {
                                                        isShowingMediaViewer = true
                                                    }
                                                }
                                            }
                                        } label: {
                                            if !savedAppMediaItems.isEmpty {
                                                Text("メディアを開く")
                                            } else if isSavingMedia {
                                                Text("保存中...")
                                            } else {
                                                Text("メディアを保存")
                                            }
                                        }
                                    }

                                    if canOfferPhotoAction {
                                        AppActionButton(enabled: !isSavingPhoto) {
                                            guard !isSavingPhoto else { return }
                                            isSavingPhoto = true
                                            Task {
                                                await model.saveEntryThumbnailToPhotoLibrary(entryID: entryID)
                                                isSavingPhoto = false
                                            }
                                        } label: {
                                            if isSavingPhoto {
                                                Text("保存中...")
                                            } else {
                                                Text("写真に保存")
                                            }
                                        }
                                    }

                                }

                                AppPanel {
                                    HStack {
                                        DetailSectionLabel(text: "メモ")
                                        Spacer()
                                        Button {
                                            memoText = entry.memo
                                            memoSaveError = nil
                                            isSavingMemo = false
                                            isShowingMemoEditor = true
                                        } label: {
                                            Image(systemName: "pencil")
                                                .foregroundStyle(Color(UIColor(hex: 0x855B76)))
                                                .frame(width: 42, height: 42)
                                                .background(Color(UIColor(hex: 0xF7EAF0)), in: Circle())
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel("メモを編集")
                                    }
                                    Text(entry.memo.isEmpty ? "メモはまだありません" : entry.memo)
                                        .font(.system(size: 17, weight: .medium))
                                        .foregroundStyle(entry.memo.isEmpty ? AppPalette.textSecondary : AppPalette.textPrimary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }

                                if let metadataMessage = detailMetadataMessage(for: entry) {
                                    AppPanel {
                                        Label {
                                            Text(metadataMessage.title)
                                                .font(.system(size: 15, weight: .semibold))
                                        } icon: {
                                            Image(systemName: detailMetadataIcon(for: entry))
                                                .font(.system(size: 18, weight: .bold))
                                        }
                                        .foregroundStyle(detailMetadataColor(for: entry))

                                        if let body = metadataMessage.body {
                                            Text(body)
                                                .font(.system(size: 14, weight: .medium))
                                                .foregroundStyle(AppPalette.textSecondary)
                                        }

                                        if metadataMessage.showsRetry {
                                            AppActionButton {
                                                guard !isRetryingMetadata else { return }
                                                isRetryingMetadata = true
                                                Task {
                                                    await model.retryMetadata(entryID: entryID)
                                                    isRetryingMetadata = false
                                                }
                                            } label: {
                                                if isRetryingMetadata {
                                                    ProgressView().tint(Color.white)
                                                } else {
                                                    Text("再取得")
                                                }
                                            }
                                        }
                                    }
                                }

                                AppPanel {
                                    HStack {
                                        DetailSectionLabel(text: "詳細情報")
                                        Spacer()
                                        Image(systemName: isShowingDetails ? "chevron.up" : "chevron.down")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(AppPalette.textSecondary)
                                    }
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                                            isShowingDetails.toggle()
                                        }
                                    }
                                    .accessibilityElement(children: .combine)
                                    .accessibilityLabel("詳細情報")
                                    .accessibilityAddTraits(.isButton)

                                    if isShowingDetails {
                                        VStack(alignment: .leading, spacing: 12) {
                                            if !isTextCard {
                                                DetailValue(
                                                    label: "正規化URL",
                                                    value: entry.normalizedURL,
                                                    onTap: {
                                                        UIPasteboard.general.string = entry.normalizedURL
                                                    }
                                                )
                                            }
                                            DetailValue(label: "保存時刻", value: DateFormatters.detailTimestamp.string(from: entry.createdAt))
                                        }
                                    }
                                }

                                ElegantDetailButton(tone: .danger, enabled: entry.recordState == .active) {
                                    isShowingDeleteConfirm = true
                                } label: {
                                    Text("削除")
                                }
                            }
                            .frame(width: max(proxy.size.width - 32, 0))
                            .padding(.horizontal, 16)
                            .padding(.bottom, 24)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    }
                } else {
                    VStack {
                        Spacer()
                        AppPanel {
                            Text("項目が見つかりません")
                                .font(.system(size: 24, weight: .heavy, design: .rounded))
                                .foregroundStyle(AppPalette.textPrimary)
                                .frame(maxWidth: .infinity)
                            AppActionButton(tone: .primary) {
                                dismiss()
                            } label: {
                                Text("一覧に戻る")
                            }
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: Binding(
            get: { isShowingMemoEditor },
            set: { newValue in
                isShowingMemoEditor = newValue
                if !newValue { model.pendingMemoEditorEntryID = nil }
            }
        )) {
            MemoEditorSheet(
                memoText: $memoText,
                saveError: $memoSaveError,
                isSaving: $isSavingMemo,
                onSave: {
                    guard !isSavingMemo else { return }
                    isSavingMemo = true
                    Task {
                        let saved = await model.saveMemo(entryID: entryID, text: memoText)
                        isSavingMemo = false
                        if saved {
                            memoSaveError = nil
                            isShowingMemoEditor = false
                        } else {
                            memoSaveError = "メモを保存できませんでした。入力内容は保持されています。もう一度お試しください。"
                        }
                    }
                }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(28)
        }
        .sheet(isPresented: $isShowingLocalTagEditor) {
            EntryLocalTagAssignmentSheet(
                model: model,
                entryID: entryID
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.hidden)
            .presentationCornerRadius(32)
        }
        .sheet(isPresented: $isShowingSharedTagEditor) {
            if model.sharedTagCloudState.isConfigured {
                EntrySharedTagAssignmentSheet(
                    model: model,
                    entryID: entryID,
                    onDidChange: {}
                )
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
                .presentationCornerRadius(32)
            }
        }
        .sheet(isPresented: $isShowingMediaViewer) {
            AppMediaViewerSheet(
                title: entry.map { preferredDisplayTitle(for: $0) } ?? "メディア",
                items: savedAppMediaItems
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(32)
        }
        .confirmationDialog("削除しますか？", isPresented: $isShowingDeleteConfirm, titleVisibility: .visible) {
            Button("削除する", role: .destructive) {
                Task {
                    await model.markPendingDelete(entryID: entryID)
                    dismiss()
                }
            }
            Button("キャンセル", role: .cancel) {}
        } message: {
            Text("このURLは削除待ちに移動します。5秒以内なら元に戻せます。")
        }
        .onAppear {
            titleText = entry?.userTitle ?? ""
            openPendingMemoEditorIfNeeded()
            loadSameDomainTagIDs()
        }
        .onChange(of: model.pendingMemoEditorEntryID) { _, _ in
            openPendingMemoEditorIfNeeded()
        }
    }

    /// 項目5: 保存直後の「メモを書く」通知アクションで開かれた詳細は、メモ欄を直接開く。
    private func openPendingMemoEditorIfNeeded() {
        guard model.pendingMemoEditorEntryID == entryID, !isShowingMemoEditor, let entry else { return }
        memoText = entry.memo
        memoSaveError = nil
        isSavingMemo = false
        isShowingMemoEditor = true
    }

    private func reloadMetadata() {
        guard !isRetryingMetadata else { return }
        isRetryingMetadata = true
        Task {
            await model.refreshMetadata(entryID: entryID)
            isRetryingMetadata = false
        }
    }

    private func summaryLabel(for entry: URLRecord) -> String {
        if URLRules.isTextCardHost(entry.normalizedHost) {
            return "タイトル"
        }
        switch entry.fetchedBodyKind {
        case .youtubeDescription:
            return "概要欄の要点"
        case .instagramCaption:
            return "キャプションの要点"
        case .xPostText:
            return "投稿内容の要点"
        case .webDescription:
            return "概要"
        case .webExcerpt:
            return "本文抜粋"
        case .none:
            return "要点"
        }
    }

    private func bodyLabel(for entry: URLRecord) -> String {
        if URLRules.isTextCardHost(entry.normalizedHost) {
            return "本文"
        }
        if isSocialPostContentService(entry.serviceType) {
            return "投稿内容"
        }

        switch entry.fetchedBodyKind {
        case .youtubeDescription:
            return "投稿内容"
        case .instagramCaption:
            return "投稿内容"
        case .xPostText:
            return "投稿内容"
        case .webDescription:
            return "概要"
        case .webExcerpt:
            return "本文抜粋"
        case .none:
            return "内容"
        }
    }

    private func socialDetailBodyText(for entry: URLRecord) -> String? {
        guard let text = firstNonBlank(entry.fetchedBody, entry.description, entry.bodySummary) else { return nil }
        return entry.serviceType == .instagram ? MetadataFetcher.instagramCaptionText(text) : text
    }

    private func firstNonBlank(_ values: String?...) -> String? {
        values
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }
}

struct DetailBodyProjection: Equatable {
    let summary: String?
    let body: String?
}

func detailBodyProjection(summary: String?, body: String?) -> DetailBodyProjection {
    func normalized(_ value: String?) -> String? {
        guard let value else { return nil }
        let collapsed = value
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return collapsed.isEmpty ? nil : collapsed
    }
    guard let normalizedSummary = normalized(summary), let normalizedBody = normalized(body) else {
        return DetailBodyProjection(summary: summary, body: body)
    }
    if normalizedSummary == normalizedBody {
        return DetailBodyProjection(summary: nil, body: body)
    }
    let prefix = normalizedSummary
        .trimmingCharacters(in: CharacterSet(charactersIn: "….。．").union(.whitespacesAndNewlines))
    guard prefix.count >= 8, normalizedBody.hasPrefix(prefix) else {
        return DetailBodyProjection(summary: summary, body: body)
    }
    return DetailBodyProjection(summary: nil, body: body)
}

private struct DetailTitlePanel<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(colorScheme == .dark ? AppPalette.panelStrong : Color(UIColor(hex: 0x855B76)), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(colorScheme == .dark ? AppPalette.outline : Color(UIColor(hex: 0x936B82)), lineWidth: 1)
            )
    }
}

private struct ElegantDetailButton<Label: View>: View {
    enum Tone { case primary, secondary, danger }

    let tone: Tone
    let enabled: Bool
    let action: () -> Void
    let label: Label

    init(
        tone: Tone,
        enabled: Bool = true,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) {
        self.tone = tone
        self.enabled = enabled
        self.action = action
        self.label = label()
    }

    var body: some View {
        Button(action: action) {
            label
                .font(.system(.body, design: .rounded).weight(.bold))
                .foregroundStyle(foreground)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(border, lineWidth: tone == .primary ? 0 : 1.2)
                )
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
    }

    private var background: Color {
        switch tone {
        case .primary: return Color(UIColor(hex: 0x855B76))
        case .secondary: return AppPalette.surface
        case .danger: return Color(UIColor(hex: 0xFFF4F3)).opacity(0.72)
        }
    }

    private var foreground: Color {
        switch tone {
        case .primary: return .white
        case .secondary: return AppPalette.textPrimary
        case .danger: return AppPalette.danger
        }
    }

    private var border: Color {
        switch tone {
        case .primary: return .clear
        case .secondary: return Color(UIColor(hex: 0xCDB7DE))
        case .danger: return Color(UIColor(hex: 0xD69AAA))
        }
    }
}

private struct DetailThumbnailImage: View {
    let url: URL
    let serviceType: ServiceType

    var body: some View {
        if serviceType == .tiktok {
            tiktokThumbnail
        } else {
            originalThumbnail
        }
    }

    private var originalThumbnail: some View {
        AsyncImage(url: url) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Rectangle().fill(AppPalette.surfaceSoft)
        }
        .frame(height: 220)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
    }

    private var tiktokThumbnail: some View {
        AsyncImage(url: url) { image in
            image.resizable().scaledToFit()
        } placeholder: {
            Rectangle().fill(AppPalette.surfaceSoft)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 220)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
    }
}

private struct AppMediaViewerSheet: View {
    let title: String
    let items: [SavedAppMediaFile]

    @Environment(\.dismiss) private var dismiss
    @State private var isSavingPhoto = false
    @State private var photoSaveMessage: String?
    @State private var selectedIndex: Int? = 0

    var body: some View {
        ScreenContainer {
            VStack(spacing: 14) {
                HStack(spacing: 12) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        Text(title)
                            .font(.system(size: 22, weight: .heavy, design: .rounded))
                            .foregroundStyle(AppPalette.textPrimary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .offset(y: 14)

                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .heavy))
                            .foregroundStyle(AppPalette.textPrimary)
                            .frame(width: 40, height: 40)
                            .background(AppPalette.surfaceSoft, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("閉じる")
                }

                if items.isEmpty {
                    AppPanel {
                        Text("保存済みメディアはありません")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(AppPalette.textSecondary)
                            .frame(maxWidth: .infinity)
                    }
                    Spacer(minLength: 0)
                } else {
                    TabView(selection: $selectedIndex) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            AppMediaPreview(item: item)
                                .padding(.horizontal, 2)
                                .tag(index)
                        }
                    }
                    .tabViewStyle(
                        .page(indexDisplayMode: items.count > 1 ? .automatic : .never)
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if let message = photoSaveMessage {
                        Text(message)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(AppPalette.textSecondary)
                            .frame(maxWidth: .infinity)
                    }

                    if let index = selectedIndex,
                       items.indices.contains(index),
                       items[index].mediaType == "IMAGE" {
                        AppActionButton(enabled: !isSavingPhoto) {
                            guard !isSavingPhoto else { return }
                            isSavingPhoto = true
                            photoSaveMessage = nil
                            let item = items[index]
                            Task {
                                let saved = await AppMediaPhotoStore.save(item: item)
                                isSavingPhoto = false
                                photoSaveMessage = saved
                                    ? "写真を保存しました"
                                    : "写真を保存できませんでした。写真ライブラリへの追加が許可されているか確認してください。"
                            }
                        } label: {
                            if isSavingPhoto {
                                Text("保存中...")
                            } else {
                                Text("この画像を写真に保存")
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
    }
}

private struct AppMediaPreview: View {
    let item: SavedAppMediaFile

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color.black)

                if item.mediaType == "IMAGE" {
                    AsyncImage(url: item.fileURL) { image in
                        image
                            .resizable()
                            .scaledToFit()
                    } placeholder: {
                        ProgressView()
                            .tint(Color.white)
                    }
                    .padding(8)
                } else {
                    AppMediaVideoPlayer(url: item.fileURL)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        }
    }
}

private struct AppMediaVideoPlayer: View {
    let url: URL

    @State private var player: AVPlayer?

    var body: some View {
        VideoPlayer(player: player)
            .onAppear {
                configureAudioPlayback()
                let nextPlayer = AVPlayer(url: url)
                nextPlayer.isMuted = false
                nextPlayer.volume = 1.0
                player = nextPlayer
            }
            .onDisappear {
                player?.pause()
                player = nil
            }
    }

    private func configureAudioPlayback() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .moviePlayback, options: [])
            try session.setActive(true)
        } catch {
            #if DEBUG
            print("Failed to configure media audio session: \(error)")
            #endif
        }
    }
}

private struct ExpandableDetailBodySection: View {
    let label: String
    let text: String

    @State private var availableWidth: CGFloat = 0
    @State private var isExpanded = false

    private var needsExpansion: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text(label)
                    .font(.system(size: 17, weight: .heavy, design: .monospaced))
                    .foregroundStyle(AppPalette.textSecondary)
                    .textCase(.uppercase)
                Spacer(minLength: 0)

                if needsExpansion {
                    Button {
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.88)) {
                            isExpanded.toggle()
                        }
                    } label: {
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(AppPalette.textSecondary)
                            .frame(width: 32, height: 32)
                    }
                    .accessibilityLabel(isExpanded ? "\(label)を閉じる" : "\(label)を表示")
                }
            }

            if isExpanded {
                Text(text)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(AppPalette.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear {
                        availableWidth = proxy.size.width
                    }
                    .onChange(of: proxy.size.width) { _, newWidth in
                        availableWidth = newWidth
                    }
            }
        )
    }

    private static func estimatedLineCount(for text: String, width: CGFloat) -> Int {
        guard width > 0 else { return 0 }

        let font = UIFont.systemFont(ofSize: 17, weight: .medium)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        let boundingSize = CGSize(width: width, height: CGFloat.greatestFiniteMagnitude)
        let rect = NSString(string: text).boundingRect(
            with: boundingSize,
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [
                .font: font,
                .paragraphStyle: paragraph,
            ],
            context: nil
        )

        return max(1, Int(ceil(rect.height / font.lineHeight)))
    }
}

private struct MemoEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var memoText: String
    @Binding var saveError: String?
    @Binding var isSaving: Bool
    let onSave: () -> Void

    var body: some View {
        ScreenContainer {
            VStack(alignment: .leading, spacing: 18) {
                Capsule()
                    .fill(AppPalette.outlineSoft)
                    .frame(width: 72, height: 8)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)

                Text("メモを編集")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(AppPalette.textPrimary)

                Text("このURLについて、あとで見返したいことを残せます。")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(AppPalette.textSecondary)

                ZStack(alignment: .topLeading) {
                    TextEditor(text: $memoText)
                        .font(.system(.body).weight(.medium))
                        .scrollContentBackground(.hidden)
                        .padding(12)
                        .disabled(isSaving)
                        .onChange(of: memoText) { _, _ in
                            saveError = nil
                        }
                    if memoText.isEmpty {
                        Text("ここにメモを入力してください")
                            .font(.system(.body).weight(.medium))
                            .foregroundStyle(AppPalette.textMuted)
                            .padding(.horizontal, 17)
                            .padding(.vertical, 20)
                            .allowsHitTesting(false)
                    }
                }
                .background(AppPalette.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(memoText.count > 2_000 || saveError != nil ? AppPalette.danger : Color(UIColor(hex: 0xCDB7DE)), lineWidth: 1.5)
                )
                .frame(minHeight: 260)

                HStack {
                    Text(memoText.count > 2_000 ? "2000文字以内で入力してください" : "入力内容はこのURLにだけ保存されます")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(memoText.count > 2_000 ? AppPalette.danger : AppPalette.textSecondary)
                    Spacer()
                    Text("\(memoText.count) / 2000")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(memoText.count > 2_000 ? AppPalette.danger : AppPalette.textSecondary)
                }

                if let saveError {
                    Label(saveError, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(.callout).weight(.semibold))
                        .foregroundStyle(AppPalette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 10) {
                    AppActionButton {
                        dismiss()
                    } label: {
                        Text("キャンセル")
                    }

                    ElegantDetailButton(tone: .primary, enabled: !isSaving && memoText.count <= 2_000) {
                        onSave()
                    } label: {
                        if isSaving {
                            ProgressView().tint(Color.white)
                        } else {
                            Text(saveError == nil ? "保存" : "再試行")
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
    }
}

private struct EntryLocalTagAssignmentSheet: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var model: URLSaverAppModel
    let entryID: Int64

    @State private var assignedTags: [LocalTagSummary] = []
    @State private var newTagName = ""
    @State private var isWorking = false
    @State private var pendingShareTag: LocalTagSummary?
    @State private var isShowingShareSheet = false
    @State private var shareItems: [Any] = []

    var body: some View {
        ScreenContainer {
            VStack(alignment: .leading, spacing: 16) {
                Capsule()
                    .fill(AppPalette.outlineSoft)
                    .frame(width: 72, height: 8)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)

                HStack {
                    Text("タグを編集")
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundStyle(AppPalette.textPrimary)
                    Spacer()
                    Button("閉じる") { dismiss() }
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(AppPalette.primaryStrong)
                }

                AppPanel {
                    Text("新しいタグ")
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .foregroundStyle(AppPalette.textPrimary)

                    TextField(
                        "",
                        text: $newTagName,
                        prompt: Text("タグ名").foregroundStyle(AppPalette.textMuted)
                    )
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(AppPalette.textPrimary)
                    .tint(AppPalette.primaryStrong)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 18)
                    .background(AppPalette.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(AppPalette.outlineSoft, lineWidth: 1.5)
                    )

                    AppActionButton(tone: .primary, enabled: !newTagName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isWorking) {
                        guard !isWorking else { return }
                        isWorking = true
                        Task {
                            if let tag = await model.createLocalTag(name: newTagName) {
                                _ = await model.addEntry(entryID, toLocalTag: tag.id)
                                newTagName = ""
                                reloadAssignedTags()
                            }
                            isWorking = false
                        }
                    } label: {
                        Text("タグを作成して追加")
                    }
                }

                if !assignedTags.isEmpty {
                    AppPanel {
                        Text("現在のタグ")
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                            .foregroundStyle(AppPalette.textPrimary)

                        TagAssignmentFlowLayout(horizontalSpacing: 10, verticalSpacing: 10, maxItemWidth: 260) {
                            ForEach(assignedTags) { tag in
                                VStack(alignment: .leading, spacing: 8) {
                                    LocalTagAssignmentPill(
                                        name: tag.name,
                                        actionTitle: "外す",
                                        isWorking: isWorking,
                                        onAction: {
                                            guard !isWorking else { return }
                                            isWorking = true
                                            Task {
                                                if await model.removeEntry(entryID, fromLocalTag: tag.id) {
                                                    reloadAssignedTags()
                                                }
                                                isWorking = false
                                            }
                                        }
                                    )
                                    Button {
                                        pendingShareTag = tag
                                    } label: {
                                        Label("自作タグを共有", systemImage: "square.and.arrow.up")
                                            .font(.system(size: 15, weight: .bold))
                                            .foregroundStyle(AppPalette.primaryStrong)
                                            .frame(minHeight: 44)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(isWorking)
                                    .accessibilityHint("このタグのURLだけをファイルで共有します")
                                }
                                .frame(maxWidth: 260, alignment: .leading)
                            }
                        }
                    }
                }

                AppPanel {
                    Text("追加できるタグ")
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .foregroundStyle(AppPalette.textPrimary)

                    let unassignedTags = model.localTags.filter { summary in
                        !assignedTags.contains(where: { $0.id == summary.id })
                    }

                    if unassignedTags.isEmpty {
                        Text("追加できるタグはありません")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(AppPalette.textSecondary)
                    } else {
                        TagAssignmentFlowLayout(horizontalSpacing: 10, verticalSpacing: 10, maxItemWidth: 260) {
                            ForEach(unassignedTags) { tag in
                                LocalTagAssignmentPill(
                                    name: tag.name,
                                    actionTitle: "追加",
                                    isWorking: isWorking,
                                    onAction: {
                                        guard !isWorking else { return }
                                        isWorking = true
                                        Task {
                                            if await model.addEntry(entryID, toLocalTag: tag.id) {
                                                reloadAssignedTags()
                                            }
                                            isWorking = false
                                        }
                                    }
                                )
                            }
                        }
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .task { reloadAssignedTags() }
        .sheet(item: $pendingShareTag) { tag in
            LocalTagShareConfirmationSheet(
                tagName: tag.name,
                urlCount: model.localTagShareURLCount(tagID: tag.id),
                onCancel: { pendingShareTag = nil },
                onShare: {
                pendingShareTag = nil
                guard model.localTagShareURLCount(tagID: tag.id) > 0,
                      let fileURL = model.localTagShareFileURL(tagID: tag.id) else {
                    model.showProfileStatusMessage("共有できるURLがありません")
                    return
                }
                shareItems = [fileURL]
                isShowingShareSheet = true
                }
            )
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(28)
            .presentationBackground { AppDisplayBackground() }
        }
        .sheet(isPresented: $isShowingShareSheet) {
            ActivityShareSheet(items: shareItems)
        }
    }

    private func reloadAssignedTags() {
        assignedTags = model.loadLocalTagsForEntry(entryID: entryID)
    }
}

private struct LocalTagShareConfirmationSheet: View {
    let tagName: String
    let urlCount: Int
    let onCancel: () -> Void
    let onShare: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 7) {
                Image(systemName: "tag.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Color(UIColor(hex: 0x936B82)))
                    .frame(width: 62, height: 62)
                    .background(Color(UIColor(hex: 0xF7EAF0)), in: Circle())
                Text(tagName)
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(AppPalette.textPrimary)
                Text("URL \(urlCount)件")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(AppPalette.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(16)
            .background(Color(UIColor(hex: 0xFFF4F8)), in: RoundedRectangle(cornerRadius: 22, style: .continuous))

            HStack(alignment: .top, spacing: 16) {
                shareSummary(title: "共有される内容", items: ["タグ名", "URL"], color: Color(UIColor(hex: 0x3C8B72)))
                shareSummary(title: "含まれない内容", items: ["タイトル", "メモ", "共有タグ情報"], color: Color(UIColor(hex: 0x7D7890)))
            }

            HStack(spacing: 10) {
                ElegantDetailButton(tone: .secondary, action: onCancel) { Text("キャンセル") }
                ElegantDetailButton(tone: .primary, enabled: urlCount > 0, action: onShare) { Text("共有先を選ぶ") }
            }
        }
        .padding(20)
    }

    private func shareSummary(title: String, items: [String], color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 15, weight: .bold)).foregroundStyle(color)
            ForEach(items, id: \.self) { item in
                Text("・\(item)")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(AppPalette.textPrimary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct LocalTagAssignmentPill: View {
    let name: String
    let actionTitle: String
    let isWorking: Bool
    let onAction: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(name)
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(AppPalette.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

            Button(action: onAction) {
                Text(actionTitle)
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(AppPalette.background)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .frame(minWidth: 66)
                    .background(AppPalette.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(isWorking)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(AppPalette.surfaceSoft, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AppPalette.outlineSoft, lineWidth: 1.5)
        )
        .frame(maxWidth: 260, alignment: .leading)
    }
}

private struct TagAssignmentFlowLayout: Layout {
    let horizontalSpacing: CGFloat
    let verticalSpacing: CGFloat
    let maxItemWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let boundsWidth = proposal.width ?? maxItemWidth
        let sizes = measuredSizes(for: subviews, boundsWidth: boundsWidth)
        let rows = packedRows(sizes: sizes, maxWidth: boundsWidth)
        let height = rows.enumerated().reduce(CGFloat(0)) { partial, rowData in
            let rowHeight = rowData.element.map { sizes[$0].height }.max() ?? 0
            return partial + rowHeight + (rowData.offset == rows.count - 1 ? 0 : verticalSpacing)
        }
        return CGSize(width: boundsWidth, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = measuredSizes(for: subviews, boundsWidth: bounds.width)
        let rows = packedRows(sizes: sizes, maxWidth: bounds.width)
        var y = bounds.minY

        for row in rows {
            var x = bounds.minX
            let rowHeight = row.map { sizes[$0].height }.max() ?? 0
            for index in row {
                subviews[index].place(
                    at: CGPoint(x: x, y: y),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: sizes[index].width, height: sizes[index].height)
                )
                x += sizes[index].width + horizontalSpacing
            }
            y += rowHeight + verticalSpacing
        }
    }

    private func measuredSizes(for subviews: Subviews, boundsWidth: CGFloat) -> [CGSize] {
        let itemWidth = min(maxItemWidth, max(boundsWidth, 0))
        return subviews.map { subview in
            subview.sizeThatFits(ProposedViewSize(width: itemWidth, height: nil))
        }
    }

    private func packedRows(sizes: [CGSize], maxWidth: CGFloat) -> [[Int]] {
        var remaining = Array(sizes.indices)
        var rows: [[Int]] = []

        while !remaining.isEmpty {
            var row = [remaining.removeFirst()]
            var rowWidth = sizes[row[0]].width
            var cursor = 0

            while cursor < remaining.count {
                let candidate = remaining[cursor]
                let nextWidth = rowWidth + horizontalSpacing + sizes[candidate].width
                if nextWidth <= maxWidth {
                    row.append(candidate)
                    rowWidth = nextWidth
                    remaining.remove(at: cursor)
                } else {
                    cursor += 1
                }
            }

            rows.append(row)
        }

        return rows
    }
}

private struct DetailSectionLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 15, weight: .heavy, design: .monospaced))
            .foregroundStyle(AppPalette.textSecondary)
            .textCase(.uppercase)
    }
}

private struct DetailTagSummaryItem: Identifiable {
    let id: String
    let name: String
    let tint: TagTint
    let canRemove: Bool
    let onRemove: () -> Void
}

private struct DetailTagSummaryPanel: View {
    let title: String
    let emptyText: String
    let tags: [DetailTagSummaryItem]
    var isEditEnabled = true
    let onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .center, spacing: 8) {
                    DetailSectionLabel(text: title)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    DetailTagEditButton(action: onEdit)
                        .frame(width: 72)
                        .opacity(isEditEnabled ? 1 : 0.45)
                        .disabled(!isEditEnabled)
                }

                if tags.isEmpty {
                    DetailTagValuePill(text: emptyText, isEmpty: true, canRemove: false, onRemove: nil)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 7) {
                            ForEach(tags) { tag in
                                DetailTagValuePill(
                                    text: tag.name,
                                    tint: tag.tint,
                                    isEmpty: false,
                                    canRemove: tag.canRemove,
                                    onRemove: tag.onRemove
                                )
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                    .frame(maxHeight: 120)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(AppPalette.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color(UIColor(hex: 0xDCCFE5)), lineWidth: 1)
        )
    }
}

private struct DetailTagEditButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("編集")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.95))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(AppPalette.panelStrong, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("編集")
    }
}

private struct DetailTagValuePill: View {
    let text: String
    var tint: TagTint = .standard
    let isEmpty: Bool
    let canRemove: Bool
    let onRemove: (() -> Void)?

    var body: some View {
        HStack(spacing: 5) {
            Text(text)
                .font(.system(size: isEmpty ? 13 : 15, weight: isEmpty ? .medium : .bold))
                .foregroundStyle(isEmpty ? AppPalette.textSecondary : tint == .standard ? AppPalette.textPrimary : Color(UIColor(hex: 0x283144)))
                .lineLimit(2)
                .minimumScaleFactor(0.78)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 48)

            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(AppPalette.textSecondary)
                        .frame(width: 30, height: 30)
                        .background(AppPalette.background.opacity(0.7), in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(!canRemove)
                .accessibilityLabel("\(text)を外す")
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, onRemove == nil ? 8 : 4)
        .background(tint.color ?? AppPalette.surfaceSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct DetailValue: View {
    let label: String
    let value: String
    var onTap: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundStyle(AppPalette.textSecondary)
            Text(value)
                .font(.system(size: 15, weight: .medium, design: .monospaced))
                .foregroundStyle(AppPalette.textPrimary)
                .textSelection(.enabled)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            onTap?()
        }
    }
}

private func isSocialPostContentService(_ serviceType: ServiceType) -> Bool {
    switch serviceType {
    case .youtube, .tiktok, .x, .instagram:
        return true
    case .all, .web:
        return false
    }
}

private func detailServiceLabel(for entry: URLRecord) -> String {
    switch entry.serviceType {
    case .youtube, .x, .instagram, .tiktok:
        if let authorName = detailNonBlank(entry.fetchedAuthorName) {
            return authorName
        }
        if [.profile, .channel, .sound, .music, .highlight].contains(entry.contentContext),
           let authorName = detailNonBlank(entry.fetchedTitle) {
            return authorName
        }
    case .all, .web:
        break
    }
    return serviceLabel(for: entry)
}

private func detailNonBlank(_ value: String?) -> String? {
    guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
        return nil
    }
    return trimmed
}

private func detailMetadataMessage(for entry: URLRecord) -> (title: String, body: String?, showsRetry: Bool)? {
    switch entry.metadataState {
    case .pending:
        return ("情報を更新中です", nil, false)
    case .failed:
        return ("一時的に情報を取得できませんでした", MetadataStatusText.technicalErrorText(for: entry.metadataError), true)
    case .unavailable:
        return (MetadataStatusText.detailText(for: entry) ?? "このURLは自動取得できません", MetadataStatusText.technicalErrorText(for: entry.metadataError), true)
    case .ready:
        let lacksFetchedContent = entry.fetchedTitle == nil && entry.fetchedBody == nil && entry.thumbnailURL == nil && entry.badgeImageURL == nil
        let lacksSocialBadge = [.youtube, .tiktok, .x, .instagram].contains(entry.serviceType) && entry.badgeImageURL == nil
        if lacksFetchedContent {
            return ("情報を更新できます", "再取得すると、取得できる場合はサムネイルや本文を表示します。", true)
        }
        if lacksSocialBadge {
            return ("アイコンを更新できます", "再取得すると、取得できる場合は投稿主のプロフィール画像を表示します。", true)
        }
        return nil
    }
}

private func detailMetadataIcon(for entry: URLRecord) -> String {
    switch entry.metadataState {
    case .pending:
        return "arrow.clockwise"
    case .failed:
        return "exclamationmark.triangle.fill"
    case .unavailable:
        return "nosign"
    case .ready:
        return "checkmark.circle.fill"
    }
}

private func detailMetadataColor(for entry: URLRecord) -> Color {
    switch entry.metadataState {
    case .pending:
        return AppPalette.primaryStrong
    case .failed, .unavailable:
        return AppPalette.danger
    case .ready:
        return AppPalette.primaryStrong
    }
}
