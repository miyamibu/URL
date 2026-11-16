import SwiftUI
import UIKit

private let rinbamUsageGuideURL = URL(string: "https://rinbam-usage-guide.miyamibu.chatgpt.site")!

private extension Color {
    init(hex: Int) {
        self.init(UIColor(hex: hex))
    }
}

private enum HomeMenuPalette {
    static let backgroundTop = Color(hex: 0xF7F3EC)
    static let backgroundMiddle = Color(hex: 0xEDE7DF)
    static let backgroundBottom = Color(hex: 0xE9E1D7)
    static let bottomSurface = Color(hex: 0xE9E1D7)
    static let bottomText = Color(hex: 0x6C665E)
    static let menu = Color(hex: 0x1C2030)
    static let menuText = Color(hex: 0xFFF9EE)
    static let scrim = Color(hex: 0x131622)
    static let iconSurface = Color(hex: 0x3B3540)
    static let gold = Color(hex: 0xE9BF82)
    static let addButton = Color(hex: 0xB57C3C)
    static let aiButton = Color(hex: 0x302A34)
    static let aiText = Color(hex: 0xF7D7A2)

    static func gradient(for style: HomeBackgroundStyle) -> [Color] {
        AppDisplayColorPalette.colors(for: style)
    }
}

func shouldShowPendingInviteBanner(hasPendingInvite: Bool) -> Bool {
    hasPendingInvite
}

struct RootView: View {
    @ObservedObject var model: URLSaverAppModel

    @State private var isShowingManualSheet = false
    @State private var selectedMainService: ServiceType = .all
    @State private var selectedArchiveService: ServiceType = .all
    @State private var selectedMainLocalTagID: Int64?
    @State private var selectedArchiveLocalTagID: Int64?
    // 項目6: ホームの静的スマートフィルタ状態（MainScreenと絞り込みチェーンで共有）
    @State private var homeSmartFilterKind: HomeSmartFilterKind?
    @State private var homeSmartDomainFilter: String?
    @AppStorage("entryListDisplayMode") private var displayModeRaw = EntryListDisplayMode.rich.rawValue
    @AppStorage("entryListSortOption") private var sortOptionRaw = EntryListSortOption.addedDate.rawValue
    @AppStorage("entryListSortAscending") private var isSortAscending = false
    @AppStorage("homeEntryLayout") private var homeEntryLayoutRaw = HomeEntryLayout.list.rawValue
    @AppStorage("homeGridInfoVisible") private var homeGridInfoVisible = true
    @AppStorage("pendingOpenSharedTagCloudFromNotification") private var pendingOpenSharedTagCloudFromNotification = false
    @AppStorage("pendingSharedTagRemoteIDFromNotification") private var pendingSharedTagRemoteIDFromNotification = ""
    @State private var showFirstRunOnboarding = FirstRunOnboardingStore.shouldShow()
    @State private var firstRunOnboardingPageIndex = 0
    @State private var isShowingLocalTagCreateAlert = false
    @State private var isShowingLocalTagManagementSheet = false
    @State private var localTagNameDraft = ""
    @State private var isShowingUsageGuide = false
    @State private var isShowingSearchBar = false
    @State private var isShowingMainMenu = false
    @State private var searchQuery = ""
    @State private var databaseSearchMatchIDs: Set<Int64>? = []
    @State private var isShowingSharedTagCloudSheet = false
    @State private var isShowingSharedTagCreateSheet = false
    @State private var isShowingSharedTagGroupCreateSheet = false
    @State private var isShowingExportSheet = false
    @State private var isShowingAIProviderChooser = false
    @State private var pendingAIProvider: AIHandoffProvider?
    @State private var presentedAIProvider: AIHandoffProvider?
    @State private var isShowingShareSheet = false
    @State private var isShowingPrivacyInfoSheet = false
    @State private var shareItems: [Any] = []
    @State private var selectedSharedTagID: String?
    @State private var localTagPendingDeletion: LocalTagSummary?
    @State private var localTagPendingRename: LocalTagSummary?
    @State private var localTagRenameDraft = ""
    @State private var isShowingBatchLocalTagSheet = false
    @State private var selectedBatchLocalTagIDs: Set<Int64> = []
    @State private var isMainSelectionModeActive = false
    @State private var selectedMainEntryIDs: Set<Int64> = []
    @State private var isBatchMutationInFlight = false

    private var displayModeBinding: Binding<EntryListDisplayMode> {
        Binding(
            get: { EntryListDisplayMode(rawValue: displayModeRaw) ?? .rich },
            set: { displayModeRaw = $0.rawValue }
        )
    }

    private var sortOption: EntryListSortOption {
        EntryListSortOption(rawValue: sortOptionRaw) ?? .addedDate
    }

    private var sortOptionBinding: Binding<EntryListSortOption> {
        Binding(
            get: { EntryListSortOption(rawValue: sortOptionRaw) ?? .addedDate },
            set: { sortOptionRaw = $0.rawValue }
        )
    }

    private var homeEntryLayoutBinding: Binding<HomeEntryLayout> {
        Binding(
            get: { HomeEntryLayout(rawValue: homeEntryLayoutRaw) ?? .list },
            set: { homeEntryLayoutRaw = $0.rawValue }
        )
    }

    @ViewBuilder
    private var notificationOverlay: some View {
        if let notification = model.currentNotification {
            NotificationBanner(
                notification: notification,
                onAction: { model.performNotificationAction() },
                onClose: { model.dismissCurrentNotification() }
            )
            .padding(.horizontal, 16)
            .padding(.bottom, model.selectedTab == .main ? LaunchAdVisibility.mainNotificationBottomPadding : 20)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    @ViewBuilder
    private var firstRunOnboardingOverlay: some View {
        if showFirstRunOnboarding,
           model.selectedTab == .main,
           model.navigationPath.isEmpty,
           model.currentNotification == nil,
           !isShowingManualSheet,
           !isShowingUsageGuide,
           !isShowingSharedTagCloudSheet,
           !isShowingExportSheet,
           !isShowingAIProviderChooser,
           presentedAIProvider == nil {
            OnboardingGuideOverlay(
                pageIndex: firstRunOnboardingPageIndex,
                onFinish: {
                    FirstRunOnboardingStore.markSeen()
                    showFirstRunOnboarding = false
                    firstRunOnboardingPageIndex = 0
                },
                onNext: { firstRunOnboardingPageIndex = $0 }
            )
            .zIndex(100)
        }
    }

    @ViewBuilder
    private func tabContent(
        mainDisplayedEntries: [URLRecord],
        mainAvailableDomains: [String],
        showsPendingInviteBanner: Bool
    ) -> some View {
        switch model.selectedTab {
        case .main:
            MainScreen(
                entries: mainDisplayedEntries,
                totalEntries: model.activeEntries,
                availableDomains: mainAvailableDomains,
                pendingInviteRecord: model.pendingInviteRecord,
                localTags: model.localTags,
                localTagAssignments: model.localTagAssignments,
                sharedTags: model.sharedTags,
                sharedTagAccountID: model.sharedTagCloudState.authUserID,
                loadState: model.activeEntriesLoadState,
                selectedService: $selectedMainService,
                selectedLocalTagID: $selectedMainLocalTagID,
                displayMode: displayModeBinding,
                sortOption: sortOptionBinding,
                isSortAscending: $isSortAscending,
                homeEntryLayout: homeEntryLayoutBinding,
                homeGridInfoVisible: $homeGridInfoVisible,
                homeSmartFilter: $homeSmartFilterKind,
                homeSmartDomainFilter: $homeSmartDomainFilter,
                isShowingUsageGuide: $isShowingUsageGuide,
                isShowingSearchBar: $isShowingSearchBar,
                isShowingMainMenu: $isShowingMainMenu,
                searchQuery: $searchQuery,
                onOpenArchive: { model.selectedTab = .archive },
                onOpenGroups: { model.selectedTab = .groups },
                onOpenDetail: model.openEntry(_:),
                onCreateLocalTag: { isShowingLocalTagCreateAlert = true },
                onManageLocalTags: { isShowingLocalTagManagementSheet = true },
                onRenameLocalTag: beginRenameLocalTag,
                onReorderLocalTags: { ids in
                    Task { _ = await model.reorderLocalTags(tagIDs: ids) }
                },
                onArchive: { entryID in
                    Task { await model.archive(entryID: entryID) }
                },
                onDelete: { entryID in
                    Task { await model.markPendingDelete(entryID: entryID) }
                },
                selectionModeActive: isMainSelectionModeActive,
                selectedEntryIDs: selectedMainEntryIDs,
                onEnterSelectionMode: {
                    isMainSelectionModeActive = true
                    selectedMainEntryIDs = Set(mainDisplayedEntries.map(\.id))
                },
                onStartSelection: { entryID in
                    isMainSelectionModeActive = true
                    selectedMainEntryIDs = [entryID]
                },
                onToggleSelection: { entryID in
                    isMainSelectionModeActive = true
                    toggleMainSelection(entryID)
                },
                onSelectAll: {
                    isMainSelectionModeActive = true
                    selectedMainEntryIDs = Set(mainDisplayedEntries.map(\.id))
                },
                onCancelSelection: {
                    isMainSelectionModeActive = false
                    selectedMainEntryIDs = []
                },
                onArchiveSelection: {
                    guard !isBatchMutationInFlight else { return }
                    let ids = selectedMainEntryIDs
                    isBatchMutationInFlight = true
                    Task {
                        let result = await model.archive(entryIDs: ids)
                        selectedMainEntryIDs = result.failedEntryIDs
                        isMainSelectionModeActive = !result.failedEntryIDs.isEmpty
                        isBatchMutationInFlight = false
                    }
                },
                onTagSelection: {
                    if !selectedMainEntryIDs.isEmpty {
                        isShowingBatchLocalTagSheet = true
                    }
                },
                onDeleteSelection: {
                    guard !isBatchMutationInFlight else { return }
                    let ids = selectedMainEntryIDs
                    isBatchMutationInFlight = true
                    Task {
                        let result = await model.markPendingDelete(entryIDs: ids)
                        selectedMainEntryIDs = result.failedEntryIDs
                        isMainSelectionModeActive = !result.failedEntryIDs.isEmpty
                        isBatchMutationInFlight = false
                    }
                },
                onOpenManualInput: { isShowingManualSheet = true },
                onOpenShare: { isShowingExportSheet = true },
                onOpenUsageGuide: {
                    isMainSelectionModeActive = false
                    selectedMainEntryIDs = []
                    searchQuery = ""
                    isShowingSearchBar = false
                    isShowingUsageGuide = true
                },
                onOpenPrivacyInfo: { isShowingPrivacyInfoSheet = true },
                onOpenSharedTagCloud: { isShowingSharedTagCloudSheet = true },
                onCreateSharedTag: { isShowingSharedTagCreateSheet = true },
                onOpenSharedTag: { selectedSharedTagID = $0 },
                onRenameSharedTag: { remoteTagID, name in
                    await model.renameSharedTag(remoteTagID: remoteTagID, name: name)
                },
                onRetryLoad: { Task { await model.reload() } },
                showsPendingInviteBanner: showsPendingInviteBanner
            )
        case .archive:
            ArchiveScreen(
                entries: filteredEntries(
                    model.archivedEntries,
                    selectedService: selectedArchiveService,
                    selectedLocalTagID: selectedArchiveLocalTagID,
                    localTagAssignments: model.localTagAssignments,
                    localTags: model.localTags
                ),
                totalEntries: model.archivedEntries,
                loadState: model.archivedEntriesLoadState,
                localTags: model.localTags,
                localTagAssignments: model.localTagAssignments,
                selectedService: $selectedArchiveService,
                selectedLocalTagID: $selectedArchiveLocalTagID,
                displayMode: displayModeBinding,
                onBack: { model.selectedTab = .main },
                onCreateLocalTag: { isShowingLocalTagCreateAlert = true },
                onManageLocalTags: { isShowingLocalTagManagementSheet = true },
                onRenameLocalTag: beginRenameLocalTag,
                onReorderLocalTags: { ids in
                    Task { _ = await model.reorderLocalTags(tagIDs: ids) }
                },
                onOpenDetail: model.openEntry(_:),
                onRestore: { entryID in
                    Task { _ = await model.restoreFromArchive(entryID: entryID) }
                },
                onDelete: { entryID in
                    Task { await model.markPendingDelete(entryID: entryID) }
                },
                onRetryLoad: { Task { await model.reload() } }
            )
        case .groups:
            SharedTagGroupScreen(
                model: model,
                groups: model.sharedTagGroups,
                sharedTags: model.sharedTags,
                onBack: { model.selectedTab = .main },
                onCreateGroup: { isShowingSharedTagGroupCreateSheet = true },
                onOpenSharedTag: { selectedSharedTagID = $0 },
                onShareInvite: { inviteURL in
                    shareItems = [inviteURL]
                    isShowingShareSheet = true
                }
            )
        }
    }

    @ViewBuilder
    private func mainMenuLayer(mainDisplayedEntries: [URLRecord]) -> some View {
        if model.selectedTab == .main && model.navigationPath.isEmpty && isShowingMainMenu {
            GeometryReader { geometry in
                VStack(spacing: 0) {
                    Color.clear
                        .frame(height: 62)
                        .allowsHitTesting(false)

                    HStack(spacing: 0) {
                        HomeMenuPalette.scrim.opacity(0.37)
                            .contentShape(Rectangle())
                            .onTapGesture { isShowingMainMenu = false }

                        MainTopMenu(
                            onOpenProfile: {
                                isShowingMainMenu = false
                                isShowingSharedTagCloudSheet = true
                            },
                            onEnterSelectionMode: {
                                isShowingMainMenu = false
                                isMainSelectionModeActive = true
                                selectedMainEntryIDs = Set(mainDisplayedEntries.map(\.id))
                            },
                            onOpenUsageGuide: {
                                isShowingMainMenu = false
                                isMainSelectionModeActive = false
                                selectedMainEntryIDs = []
                                searchQuery = ""
                                isShowingSearchBar = false
                                isShowingUsageGuide = true
                            }
                        )
                        .frame(width: min(286, max(geometry.size.width - 72, 0)))
                    }
                    .frame(maxHeight: .infinity)
                }
            }
            .ignoresSafeArea(.container, edges: .bottom)
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let mainVisibleEntries = filteredEntries(
                model.activeEntries,
                selectedService: selectedMainService,
                selectedLocalTagID: selectedMainLocalTagID,
                localTagAssignments: model.localTagAssignments,
                localTags: model.localTags
            )
            let mainFilteredEntries = searchFilteredEntries(
                mainVisibleEntries,
                query: searchQuery,
                localTags: model.localTags,
                localTagAssignments: model.localTagAssignments,
                databaseMatchedEntryIDs: databaseSearchMatchIDs
            )
            // 項目6: 静的スマートフィルタ適用（タグなし / 最近7日 / メモあり / ドメイン別）
            let mainSmartFilteredEntries = smartFilteredEntries(
                mainFilteredEntries,
                localTagAssignments: model.localTagAssignments,
                smartFilter: homeSmartFilterKind,
                domainFilter: homeSmartDomainFilter
            )
            let mainDisplayedEntries = sortedEntriesForDisplay(
                mainSmartFilteredEntries,
                by: sortOption,
                ascending: isSortAscending
            )
            let showsPendingInviteBanner = shouldShowPendingInviteBanner(
                hasPendingInvite: model.pendingInviteRecord != nil
            )
            let mainAvailableDomains = availableHomeDomains(from: mainVisibleEntries)
            let navigationContent = NavigationStack(path: $model.navigationPath) {
                ScreenContainer {
                    tabContent(
                        mainDisplayedEntries: mainDisplayedEntries,
                        mainAvailableDomains: mainAvailableDomains,
                        showsPendingInviteBanner: showsPendingInviteBanner
                    )
                    .overlay(alignment: .bottom) {
                        if model.selectedTab == .main && selectedMainEntryIDs.isEmpty && !isShowingUsageGuide && !isShowingSearchBar && searchQuery.isEmpty {
                            BottomHomeActionBar(
                                onOpenGroups: { model.selectedTab = .groups },
                                onOpenExport: { isShowingExportSheet = true },
                                onOpenChatGpt: { isShowingAIProviderChooser = true },
                                onAddURL: { isShowingManualSheet = true },
                                onOpenTags: { isShowingLocalTagManagementSheet = true },
                                onOpenArchive: { model.selectedTab = .archive },
                                bottomSafeAreaInset: proxy.safeAreaInsets.bottom
                            )
                            .offset(y: proxy.safeAreaInsets.bottom + 4)
                        }
                    }
                    .overlay {
                        mainMenuLayer(mainDisplayedEntries: mainDisplayedEntries)
                    }
                    .navigationDestination(for: Int64.self) { entryID in
                        DetailView(entryID: entryID, model: model)
                    }
                }
            }
            let searchedContent = navigationContent
                .task(id: searchQuery) {
                    await refreshDatabaseSearch(for: searchQuery)
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
                .toolbar(.hidden, for: .navigationBar)

            let modelObservedContent = searchedContent
                .onChange(of: model.selectedTab) { _, tab in
                    handleSelectedTabChange(tab)
                }
                .onChange(of: model.activeEntries) { _, entries in
                    handleActiveEntriesChange(entries)
                }
                .onChange(of: model.pendingPromoCode) { _, code in
                    handlePendingPromoCodeChange(code)
                }
                .onChange(of: model.incomingLocalTagID) { _, tagID in
                    handleIncomingLocalTagChange(tagID)
                }
            let filterObservedContent = modelObservedContent
                .onChange(of: selectedMainService) { _, _ in
                    handleMainFilterChange()
                }
                .onChange(of: selectedMainLocalTagID) { _, _ in
                    handleMainFilterChange()
                }
                .onReceive(NotificationCenter.default.publisher(for: .openSharedTagCloudFromNotification)) { _ in
                    openSharedTagCloudFromNotification()
                }
                .onAppear {
                    if pendingOpenSharedTagCloudFromNotification {
                        openSharedTagCloudFromNotification()
                    }
                }
                .onChange(of: pendingOpenSharedTagCloudFromNotification) { _, shouldOpen in
                    if shouldOpen {
                        openSharedTagCloudFromNotification()
                    }
                }
            filterObservedContent
                .overlay(alignment: .bottom) {
                    notificationOverlay
                }
                .overlay {
                    firstRunOnboardingOverlay
                }
            .sheet(isPresented: $isShowingManualSheet) {
                ManualInputSheet(model: model)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    .presentationCornerRadius(32)
            }
            .sheet(isPresented: $isShowingSharedTagCloudSheet) {
                SharedTagCloudSheet(model: model)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    .presentationCornerRadius(32)
            }
            .sheet(isPresented: $isShowingPrivacyInfoSheet) {
                PrivacyInfoSheet()
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                    .presentationCornerRadius(32)
            }
            .sheet(isPresented: $isShowingLocalTagManagementSheet) {
                LocalTagManagementSheet(
                    localTags: model.localTags,
                    onRename: beginRenameLocalTag,
                    onDelete: { tag in
                        isShowingLocalTagManagementSheet = false
                        localTagPendingDeletion = tag
                    },
                    onClose: { isShowingLocalTagManagementSheet = false }
                )
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(32)
            }
            .sheet(isPresented: $isShowingBatchLocalTagSheet) {
                BatchLocalTagAssignmentSheet(
                    localTags: model.localTags,
                    selectedCount: selectedMainEntryIDs.count,
                    selectedTagIDs: $selectedBatchLocalTagIDs,
                    onApply: assignSelectedEntries(to:),
                    onClose: {
                        selectedBatchLocalTagIDs = []
                        isShowingBatchLocalTagSheet = false
                    }
                )
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(28)
                .onDisappear {
                    selectedBatchLocalTagIDs = []
                }
            }
            .sheet(isPresented: $isShowingSharedTagCreateSheet) {
                SharedTagCreateSheet(
                    model: model,
                    onOpenProfile: {
                        isShowingSharedTagCreateSheet = false
                        isShowingSharedTagCloudSheet = true
                    }
                )
                .presentationDetents([.height(420), .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(32)
            }
            .sheet(isPresented: $isShowingSharedTagGroupCreateSheet) {
                SharedTagGroupCreateSheet(
                    model: model,
                    onOpenProfile: {
                        isShowingSharedTagGroupCreateSheet = false
                        isShowingSharedTagCloudSheet = true
                    }
                )
                .presentationDetents([.height(420), .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(32)
            }
            .sheet(isPresented: $isShowingExportSheet) {
                ExportSheet(model: model)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    .presentationCornerRadius(32)
            }
            .sheet(item: $presentedAIProvider) { provider in
                ChatGptExportSheet(model: model, provider: provider)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    .presentationCornerRadius(32)
            }
            .sheet(isPresented: $isShowingAIProviderChooser, onDismiss: {
                guard let pendingAIProvider else { return }
                self.pendingAIProvider = nil
                presentedAIProvider = pendingAIProvider
            }) {
                AIProviderChooserSheet { provider in
                    pendingAIProvider = provider
                }
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(32)
            }
            .sheet(isPresented: $isShowingShareSheet) {
                ActivityShareSheet(items: shareItems)
            }
            .fullScreenCover(
                isPresented: selectedSharedTagPresented
            ) {
                if let selectedSharedTagID {
                    SharedTagDetailSheet(
                        model: model,
                        remoteTagID: selectedSharedTagID,
                        displayMode: displayModeBinding
                    )
                }
            }
            .fullScreenCover(
                isPresented: inviteConfirmationPresented
            ) {
                if let token = model.inviteConfirmationToken {
                    SharedTagInviteConfirmationView(
                        inviteToken: token,
                        model: model,
                        onClose: { model.clearInviteConfirmation() }
                    )
                }
            }
            .alert("タグを作成", isPresented: $isShowingLocalTagCreateAlert) {
                TextField("タグ名", text: $localTagNameDraft)
                Button("作成") {
                    let name = localTagNameDraft
                    localTagNameDraft = ""
                    Task { _ = await model.createLocalTag(name: name) }
                }
                Button("キャンセル", role: .cancel) {
                    localTagNameDraft = ""
                }
            } message: {
                Text("このiPhone内でURLを整理するタグを作成します。")
            }
            .alert("タグを削除", isPresented: isShowingLocalTagDeleteAlert) {
                Button("キャンセル", role: .cancel) {
                    localTagPendingDeletion = nil
                }
                Button("削除する", role: .destructive) {
                    guard let tag = localTagPendingDeletion else { return }
                    localTagPendingDeletion = nil
                    Task {
                        if await model.deleteLocalTag(tagID: tag.id) {
                            if selectedMainLocalTagID == tag.id {
                                selectedMainLocalTagID = nil
                            }
                            if selectedArchiveLocalTagID == tag.id {
                                selectedArchiveLocalTagID = nil
                            }
                        }
                    }
                }
            } message: {
                Text(localTagDeleteMessage(localTagPendingDeletion))
            }
            .sheet(item: $localTagPendingRename) { tag in
                TagAppearanceSheet(
                    name: tag.name,
                    key: TagTintPreferences.localKey(tag.id),
                    allowsRename: true,
                    onSaveName: { name in
                        if name == tag.name { return true }
                        return await model.renameLocalTag(tagID: tag.id, name: name)
                    }
                )
            }
        }
        .background(AppPalette.background.ignoresSafeArea())
    }

    private func beginRenameLocalTag(_ tag: LocalTagSummary) {
        localTagPendingRename = tag
        localTagRenameDraft = tag.name
    }

    @MainActor
    private func refreshDatabaseSearch(for rawQuery: String) async {
        let requestedQuery = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !requestedQuery.isEmpty else {
            databaseSearchMatchIDs = []
            return
        }
        databaseSearchMatchIDs = nil
        let matchingIDs = await model.searchActiveEntryIDs(query: requestedQuery)
        guard shouldApplySearchResult(
            requestedQuery: requestedQuery,
            currentQuery: searchQuery,
            isCancelled: Task.isCancelled
        ) else { return }
        databaseSearchMatchIDs = matchingIDs
    }

    private func handleSelectedTabChange(_ tab: RootTab) {
        guard tab != .main else { return }
        isMainSelectionModeActive = false
        selectedMainEntryIDs = []
        isShowingBatchLocalTagSheet = false
        searchQuery = ""
        isShowingSearchBar = false
        isShowingUsageGuide = false
    }

    private func handleActiveEntriesChange(_ entries: [URLRecord]) {
        selectedMainEntryIDs.formIntersection(entries.map(\.id))
    }

    private func handlePendingPromoCodeChange(_ code: String?) {
        guard let code else { return }
        guard !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        isShowingSharedTagCloudSheet = true
    }

    private func handleIncomingLocalTagChange(_ tagID: Int64?) {
        guard let tagID else { return }
        model.selectedTab = .main
        selectedMainService = .all
        selectedMainLocalTagID = tagID
        model.consumeIncomingLocalTagID()
    }

    private func handleMainFilterChange() {
        isMainSelectionModeActive = false
        selectedMainEntryIDs = []
    }

    private func renameLocalTagFromAlert(tagID: Int64, name: String) {
        Task { _ = await model.renameLocalTag(tagID: tagID, name: name) }
    }

    private func assignSelectedEntries(to tags: [LocalTagSummary]) {
        let ids = selectedMainEntryIDs
        guard !ids.isEmpty, !tags.isEmpty else { return }
        selectedMainEntryIDs = []
        selectedBatchLocalTagIDs = []
        isShowingBatchLocalTagSheet = false
        Task {
            for tag in tags {
                for entryID in ids {
                    _ = await model.addEntry(entryID, toLocalTag: tag.id)
                }
            }
        }
    }

    private var isShowingLocalTagDeleteAlert: Binding<Bool> {
        Binding(
            get: { localTagPendingDeletion != nil },
            set: { isPresented in
                if !isPresented {
                    localTagPendingDeletion = nil
                }
            }
        )
    }

    private var selectedSharedTagPresented: Binding<Bool> {
        Binding(
            get: { selectedSharedTagID != nil },
            set: { isPresented in
                if !isPresented {
                    selectedSharedTagID = nil
                }
            }
        )
    }

    private func openSharedTagCloudFromNotification() {
        pendingOpenSharedTagCloudFromNotification = false
        model.selectedTab = .main
        if !pendingSharedTagRemoteIDFromNotification.isEmpty {
            selectedSharedTagID = pendingSharedTagRemoteIDFromNotification
            pendingSharedTagRemoteIDFromNotification = ""
        } else {
            isShowingSharedTagCloudSheet = true
        }
    }

    private var inviteConfirmationPresented: Binding<Bool> {
        Binding(
            get: { model.inviteConfirmationToken != nil },
            set: { isPresented in
                if !isPresented {
                    model.clearInviteConfirmation()
                }
            }
        )
    }

    private func localTagDeleteMessage(_ tag: LocalTagSummary?) -> String {
        guard let tag else {
            return "このタグを削除します。URL自体は削除されません。"
        }
        return "「\(tag.name)」を削除します。URL自体は削除されません。"
    }

    private func toggleMainSelection(_ entryID: Int64) {
        if selectedMainEntryIDs.contains(entryID) {
            selectedMainEntryIDs.remove(entryID)
        } else {
            selectedMainEntryIDs.insert(entryID)
        }
    }
}

private struct LocalTagRenameAlertModifier: ViewModifier {
    @Binding var pendingTag: LocalTagSummary?
    @Binding var nameDraft: String
    let onRename: (Int64, String) -> Void

    private var isPresented: Binding<Bool> {
        Binding(
            get: { pendingTag != nil },
            set: { presented in
                if !presented {
                    pendingTag = nil
                    nameDraft = ""
                }
            }
        )
    }

    func body(content: Content) -> some View {
        content.alert("タグ名を変更", isPresented: isPresented) {
            TextField("タグ名", text: $nameDraft)
            Button("変更") {
                guard let tag = pendingTag else { return }
                let tagID = tag.id
                let name = nameDraft
                pendingTag = nil
                nameDraft = ""
                onRename(tagID, name)
            }
            Button("キャンセル", role: .cancel) {
                pendingTag = nil
                nameDraft = ""
            }
        } message: {
            Text("自作タグの名前を変更します。")
        }
    }
}

private struct MainScreen: View {
    @AppStorage(HomeBackgroundPreferenceStore.key) private var homeBackgroundRaw = HomeBackgroundStyle.defaultStyle.rawValue
    let entries: [URLRecord]
    let totalEntries: [URLRecord]
    let availableDomains: [String]
    let pendingInviteRecord: PendingInviteRecord?
    @ObservedObject private var cardTints = TagTintPreferences.shared
    let localTags: [LocalTagSummary]
    let localTagAssignments: [Int64: Set<Int64>]
    let sharedTags: [SharedTagSummary]
    let sharedTagAccountID: String?
    let loadState: EntryListLoadState
    @Binding var selectedService: ServiceType
    @Binding var selectedLocalTagID: Int64?
    @Binding var displayMode: EntryListDisplayMode
    @Binding var sortOption: EntryListSortOption
    @Binding var isSortAscending: Bool
    @Binding var homeEntryLayout: HomeEntryLayout
    @Binding var homeGridInfoVisible: Bool
    @Binding var homeSmartFilter: HomeSmartFilterKind?
    @Binding var homeSmartDomainFilter: String?
    @Binding var isShowingUsageGuide: Bool
    @Binding var isShowingSearchBar: Bool
    @Binding var isShowingMainMenu: Bool
    @Binding var searchQuery: String
    let onOpenArchive: () -> Void
    let onOpenGroups: () -> Void
    let onOpenDetail: (Int64) -> Void
    let onCreateLocalTag: () -> Void
    let onManageLocalTags: () -> Void
    let onRenameLocalTag: (LocalTagSummary) -> Void
    let onReorderLocalTags: ([Int64]) -> Void
    let onArchive: (Int64) -> Void
    let onDelete: (Int64) -> Void
    let selectionModeActive: Bool
    let selectedEntryIDs: Set<Int64>
    let onEnterSelectionMode: () -> Void
    let onStartSelection: (Int64) -> Void
    let onToggleSelection: (Int64) -> Void
    let onSelectAll: () -> Void
    let onCancelSelection: () -> Void
    let onArchiveSelection: () -> Void
    let onTagSelection: () -> Void
    let onDeleteSelection: () -> Void
    let onOpenManualInput: () -> Void
    let onOpenShare: () -> Void
    let onOpenUsageGuide: () -> Void
    let onOpenPrivacyInfo: () -> Void
    let onOpenSharedTagCloud: () -> Void
    let onCreateSharedTag: () -> Void
    let onOpenSharedTag: (String) -> Void
    let onRenameSharedTag: (String, String) async -> Bool
    let onRetryLoad: () -> Void
    let showsPendingInviteBanner: Bool

    @ScaledMetric(relativeTo: .body) private var mainBottomContentPadding: CGFloat = 176
    @Environment(\.colorScheme) private var currentColorScheme

    var body: some View {
        let localTagNamesByID = Dictionary(uniqueKeysWithValues: localTags.map { ($0.id, $0.name) })
        let localTagTints = Dictionary(uniqueKeysWithValues: localTags.map { ($0.name, cardTints.tint(for: TagTintPreferences.localKey($0.id))) })
        let homeBackgroundStyle = HomeBackgroundPreferenceStore.resolve(rawValue: homeBackgroundRaw)
        let homeGradient = HomeMenuPalette.gradient(for: homeBackgroundStyle)

        VStack(spacing: 0) {
            let trailingButtons = mainTrailingButtons
            ScreenHeader(
                title: "りんばむ",
                leadingButton: nil,
                trailingButtons: trailingButtons,
                onTitleTap: {
                    selectedService = .all
                    selectedLocalTagID = nil
                    searchQuery = ""
                    isShowingSearchBar = false
                    isShowingUsageGuide = false
                    homeSmartFilter = nil
                    homeSmartDomainFilter = nil
                    onCancelSelection()
                }
            )
            .background(isShowingUsageGuide ? AppPalette.background : homeGradient[0])

            if isShowingUsageGuide {
                UsageGuideView(onBack: {
                    isShowingUsageGuide = false
                })
            } else {
            if isShowingSearchBar {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(AppPalette.textMuted)
                    TextField("検索", text: $searchQuery)
                        .textInputAutocapitalization(.never)
                        .disableAutocorrection(true)
                    if !searchQuery.isEmpty {
                        Button {
                            searchQuery = ""
                            isShowingSearchBar = false
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(AppPalette.textMuted)
                        }
                        .accessibilityLabel("クリア")
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(AppPalette.surfaceSoft, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
            }

            ServiceFilterRow(
                selectedService: $selectedService,
                selectedLocalTagID: $selectedLocalTagID,
                showsCreateChip: true,
                createAction: onCreateLocalTag,
                localTags: localTags,
                onRenameLocalTag: onRenameLocalTag,
                onReorderLocalTags: onReorderLocalTags
            )

            SharedTagSection(
                tags: sharedTags,
                accountID: sharedTagAccountID,
                onCreateTag: onCreateSharedTag,
                onOpenTag: onOpenSharedTag,
                onRenameTag: onRenameSharedTag
            )
            .padding(.bottom, 6)

            MainEntryListControlRow(
                sortOption: $sortOption,
                isAscending: $isSortAscending,
                displayMode: $displayMode,
                homeEntryLayout: $homeEntryLayout,
                gridInfoVisible: $homeGridInfoVisible
            )
            .padding(.bottom, 8)

            HomeSmartFilterRow(
                smartFilter: homeSmartFilter,
                domainFilter: homeSmartDomainFilter,
                availableDomains: availableDomains,
                onSelectSmartFilter: { kind in
                    homeSmartFilter = homeSmartFilter == kind ? nil : kind
                    if homeSmartFilter != nil { homeSmartDomainFilter = nil }
                },
                onSelectDomain: { domain in
                    homeSmartDomainFilter = homeSmartDomainFilter == domain ? nil : domain
                    if homeSmartDomainFilter != nil { homeSmartFilter = nil }
                }
            )
            .padding(.bottom, 8)

            if selectionModeActive || !selectedEntryIDs.isEmpty {
                EntrySelectionBar(
                    selectedCount: selectedEntryIDs.count,
                    allSelected: !entries.isEmpty && selectedEntryIDs.count == entries.count,
                    onSelectAll: onSelectAll,
                    onArchive: onArchiveSelection,
                    onTag: onTagSelection,
                    onDelete: onDeleteSelection,
                    onCancel: onCancelSelection
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            GeometryReader { proxy in
                let cardWidth = max(proxy.size.width - 32, 0)
                let gridColumnSpacing: CGFloat = 12
                let gridCardWidth = max((proxy.size.width - 32 - gridColumnSpacing) / 2, 0)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        if showsPendingInviteBanner, let pendingInviteRecord {
                            PendingInviteBanner(
                                pendingInviteRecord: pendingInviteRecord,
                                onOpenCloud: onOpenSharedTagCloud
                            )
                            .frame(width: cardWidth)
                        }
                        if loadState != .content {
                            EntryListStateCard(
                                state: loadState,
                                emptyTitle: "保存したURLはまだありません",
                                emptyMessage: "共有または「＋」からURLを保存できます。",
                                emptyActionTitle: "URLを追加",
                                onEmptyAction: onOpenManualInput,
                                onRetry: onRetryLoad
                            )
                            .frame(width: cardWidth)
                            .padding(.top, 120)
                        } else if entries.isEmpty {
                            AppPanel {
                                Text("この条件に一致するURLはありません")
                                    .font(.system(.title3, design: .rounded).weight(.heavy))
                                    .foregroundStyle(AppPalette.textSecondary)
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity)
                            }
                            .frame(width: cardWidth)
                        } else if homeEntryLayout == .thumbnailGrid {
                            LazyVGrid(
                                columns: [
                                    GridItem(.flexible(), spacing: gridColumnSpacing),
                                    GridItem(.flexible(), spacing: gridColumnSpacing),
                                ],
                                spacing: gridColumnSpacing
                            ) {
                                ForEach(entries) { entry in
                                    entryCard(
                                        entry,
                                        cardWidth: gridCardWidth,
                                        localTagNamesByID: localTagNamesByID,
                                        localTagTints: localTagTints,
                                        gridInfoVisible: homeGridInfoVisible
                                    )
                                }
                            }
                            .padding(.horizontal, 16)
                        } else {
                            LazyVStack(spacing: 14) {
                                ForEach(entries) { entry in
                                    entryCard(
                                        entry,
                                        cardWidth: cardWidth,
                                        localTagNamesByID: localTagNamesByID,
                                        localTagTints: localTagTints
                                    )
                                }
                            }
                        }
                    }
                    .padding(.top, 10)
                    .padding(.bottom, min(mainBottomContentPadding, 280))
                    .frame(width: proxy.size.width)
                }
            }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, isShowingUsageGuide ? currentColorScheme : .light)
        .background {
            if isShowingUsageGuide {
                AppPalette.background.ignoresSafeArea()
            } else {
                LinearGradient(
                    colors: homeGradient,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
            }
        }
        .animation(.interactiveSpring(response: 0.28, dampingFraction: 0.9), value: selectedEntryIDs)
        .animation(.interactiveSpring(response: 0.28, dampingFraction: 0.9), value: selectionModeActive)
    }

    private var mainTrailingButtons: [ScreenHeaderButton] {
        [
            ScreenHeaderButton(
                icon: "magnifyingglass",
                accessibilityLabel: "検索",
                action: {
                    isShowingMainMenu = false
                    if isShowingUsageGuide {
                        isShowingUsageGuide = false
                        isShowingSearchBar = true
                    } else if isShowingSearchBar {
                        searchQuery = ""
                        isShowingSearchBar = false
                    } else {
                        isShowingSearchBar = true
                    }
                }
            ),
            ScreenHeaderButton(
                icon: "line.3.horizontal",
                accessibilityLabel: isShowingMainMenu ? "メニューを閉じる" : "メニュー",
                action: { isShowingMainMenu.toggle() }
            )
        ]
    }

    private func localTagNames(for entry: URLRecord, namesByID: [Int64: String]) -> [String] {
        return (localTagAssignments[entry.id] ?? [])
            .compactMap { namesByID[$0] }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    @ViewBuilder
    private func entryCard(
        _ entry: URLRecord,
        cardWidth: CGFloat,
        localTagNamesByID: [Int64: String],
        localTagTints: [String: TagTint],
        gridInfoVisible: Bool? = nil
    ) -> some View {
        let entryLocalTagNames = localTagNames(for: entry, namesByID: localTagNamesByID)
        if selectionModeActive || !selectedEntryIDs.isEmpty {
            Button {
                onToggleSelection(entry.id)
            } label: {
                EntryCardView(
                    entry: entry,
                    timestampLabel: "保存",
                    displayMode: displayMode,
                    cardWidth: cardWidth,
                    selected: selectedEntryIDs.contains(entry.id),
                    localTagNames: entryLocalTagNames,
                    localTagTints: localTagTints,
                    gridInfoVisible: gridInfoVisible
                )
                .frame(width: cardWidth)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(entryCardAccessibilityLabel(for: entry, localTagNames: entryLocalTagNames))
            .accessibilityValue(selectedEntryIDs.contains(entry.id) ? "選択中" : "未選択")
            .accessibilityAddTraits(selectedEntryIDs.contains(entry.id) ? .isSelected : [])
        } else {
            SwipeableEntryCard(
                entry: entry,
                displayMode: displayMode,
                cardWidth: cardWidth,
                localTagNames: entryLocalTagNames,
                localTagTints: localTagTints,
                gridInfoVisible: gridInfoVisible,
                onTap: { onOpenDetail(entry.id) },
                onArchive: { onArchive(entry.id) },
                onDelete: { onDelete(entry.id) },
                onLongPress: { onStartSelection(entry.id) }
            )
            .frame(width: cardWidth)
        }
    }

}

private struct MainTopMenu: View {
    let onOpenProfile: () -> Void
    let onEnterSelectionMode: () -> Void
    let onOpenUsageGuide: () -> Void

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("メニュー")
                        .font(.system(.title3, design: .rounded).weight(.heavy))
                        .foregroundStyle(HomeMenuPalette.menuText)
                    Spacer(minLength: 4)
                }
                .padding(.bottom, 14)

                menuSeparator
                menuItem("プロフィール", systemImage: "person.crop.circle", action: onOpenProfile)
                menuSeparator
                menuItem("選択", systemImage: "checkmark.square", action: onEnterSelectionMode)
                menuSeparator
                menuItem("使い方", systemImage: "book.fill", action: onOpenUsageGuide)
            }
            .padding(.horizontal, 16)
            .padding(.top, 24)
            .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(HomeMenuPalette.menu)
    }

    private var menuSeparator: some View {
        HomeMenuPalette.menuText.opacity(0.09)
            .frame(height: 1)
    }

    private func menuItem(
        _ title: String,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(HomeMenuPalette.gold)
                    .frame(width: 36, height: 36)
                    .background(
                        HomeMenuPalette.iconSurface,
                        in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                    )
                Text(title)
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(HomeMenuPalette.menuText)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(HomeMenuPalette.menuText.opacity(0.55))
            }
            .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

private struct AIProviderChooserSheet: View {
    @Environment(\.dismiss) private var dismiss

    let onSelect: (AIHandoffProvider) -> Void

    var body: some View {
        ScreenContainer {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("AIを選ぶ")
                            .font(.system(size: 28, weight: .heavy, design: .rounded))
                            .foregroundStyle(AppPalette.textPrimary)
                        Spacer()
                        Button("閉じる") { dismiss() }
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(AppPalette.primaryStrong)
                    }

                    VStack(spacing: 10) {
                        ForEach(AIHandoffProvider.allCases) { provider in
                            Button {
                                onSelect(provider)
                                dismiss()
                            } label: {
                                HStack(spacing: 14) {
                                    AIProviderIconView(provider: provider, size: 42)
                                    Text(provider.displayName)
                                        .font(.system(size: 19, weight: .heavy, design: .rounded))
                                        .foregroundStyle(AppPalette.textPrimary)
                                        .lineLimit(1)
                                    Spacer(minLength: 8)
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(AppPalette.textMuted)
                                }
                                .padding(.horizontal, 14)
                                .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
                                .background(AppPalette.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(AppPalette.outlineSoft, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(provider.displayName)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
        }
    }
}

private struct BottomHomeActionBar: View {
    @AppStorage(HomeBackgroundPreferenceStore.key) private var homeBackgroundRaw = HomeBackgroundStyle.defaultStyle.rawValue
    let onOpenGroups: () -> Void
    let onOpenExport: () -> Void
    let onOpenChatGpt: () -> Void
    let onAddURL: () -> Void
    let onOpenTags: () -> Void
    let onOpenArchive: () -> Void
    let bottomSafeAreaInset: CGFloat

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption) private var scaledItemHeight: CGFloat = 64
    @ScaledMetric(relativeTo: .caption) private var scaledBarBackgroundHeight: CGFloat = 76
    @ScaledMetric(relativeTo: .headline) private var scaledAddButtonDiameter: CGFloat = 76
    @ScaledMetric(relativeTo: .body) private var scaledChatGptMinimumHeight: CGFloat = 48

    private var itemHeight: CGFloat {
        min(scaledItemHeight, dynamicTypeSize.isAccessibilitySize ? 104 : 88)
    }
    private var barBackgroundHeight: CGFloat {
        min(scaledBarBackgroundHeight, dynamicTypeSize.isAccessibilitySize ? 116 : 100)
    }
    private var addButtonDiameter: CGFloat { min(scaledAddButtonDiameter, 96) }
    private var totalHeight: CGFloat { max(104, barBackgroundHeight + 28) }

    var body: some View {
        ZStack(alignment: .top) {
            (HomeMenuPalette.gradient(
                for: HomeBackgroundPreferenceStore.resolve(rawValue: homeBackgroundRaw)
            ).last ?? HomeMenuPalette.bottomSurface)
                .frame(height: barBackgroundHeight + bottomSafeAreaInset)
                .frame(maxHeight: .infinity, alignment: .bottom)

            HStack(alignment: .bottom, spacing: 8) {
                bottomItem("グループ", systemImage: "person.3", action: onOpenGroups)
                bottomItem("エクスポート", systemImage: "tray.and.arrow.up", isExportStyle: true, action: onOpenExport)
                Color.clear
                    .frame(width: addButtonDiameter, height: itemHeight)
                bottomItem("タグ", systemImage: "tag", usesTagManageAccessibility: true, action: onOpenTags)
                bottomItem("アーカイブ", systemImage: "archivebox", action: onOpenArchive)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8 + bottomSafeAreaInset)
            .frame(maxHeight: .infinity, alignment: .bottom)

            Button(action: onAddURL) {
                Image(systemName: "plus")
                    .font(.system(.title, design: .rounded).weight(.heavy))
                    .foregroundStyle(Color.black)
                    .frame(width: addButtonDiameter, height: addButtonDiameter)
                    .background(HomeMenuPalette.addButton, in: Circle())
            }
            .padding(.top, 2)
            .accessibilityLabel("URLを追加")

            Button(action: onOpenChatGpt) {
                Text("AI")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                .foregroundStyle(HomeMenuPalette.aiText)
                .padding(.horizontal, 16)
                .frame(minHeight: min(scaledChatGptMinimumHeight, 64))
                .background(HomeMenuPalette.aiButton, in: Capsule())
                .shadow(color: Color.black.opacity(0.12), radius: 6, y: 2)
            }
            .buttonStyle(.plain)
            .offset(x: -14, y: -(barBackgroundHeight - 24))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .accessibilityLabel("AI")
        }
        .frame(height: totalHeight + bottomSafeAreaInset)
        .frame(maxWidth: .infinity)
        .ignoresSafeArea(.container, edges: .bottom)
    }

    private func bottomItem(
        _ label: LocalizedStringKey,
        systemImage: String,
        isExportStyle: Bool = false,
        usesTagManageAccessibility: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(.title3, design: .rounded).weight(.semibold))
                Text(label)
                    .font(.system(.caption2, design: .rounded).weight(.bold))
                    .lineLimit(isExportStyle ? 1 : 2)
                    .allowsTightening(isExportStyle)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(HomeMenuPalette.bottomText)
            .frame(maxWidth: .infinity, minHeight: itemHeight)
        }
        .buttonStyle(.plain)
        .frame(minWidth: 44, maxWidth: .infinity, minHeight: itemHeight)
        .contentShape(Rectangle())
        .accessibilityLabel(usesTagManageAccessibility ? Text("タグ管理") : Text(label))
    }
}

private struct PrivacyInfoSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScreenContainer {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("データの取り扱い")
                            .font(.system(size: 28, weight: .heavy, design: .rounded))
                            .foregroundStyle(AppPalette.textPrimary)
                        Spacer()
                        Button("閉じる") { dismiss() }
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(AppPalette.primaryStrong)
                    }

                    PrivacyInfoPanel(
                        title: "端末内に保存する情報",
                        message: "保存したURL、タイトル、メモ、ローカルタグ、アーカイブ状態はこのiPhone内に保存します。"
                    )
                    PrivacyInfoPanel(
                        title: "メタデータ取得",
                        message: "ページのタイトルやサムネイルを取得するため、保存したURLや公開oEmbedエンドポイントへ通信することがあります。"
                    )
                    PrivacyInfoPanel(
                        title: "共有タグクラウド",
                        message: "サインインして共有タグクラウドを使う場合は、メールアドレス、共有タグ、共有タグ内のURL、メンバー情報を同期します。"
                    )
                    PrivacyInfoPanel(
                        title: "問い合わせ",
                        message: "問い合わせを送信した場合は、入力したメールアドレス、名前、問い合わせ内容をサポート対応のために送信します。"
                    )
                    PrivacyInfoPanel(
                        title: "Standard / Pro",
                        message: "アプリ内サブスクリプション購入はStoreKitを通じて処理し、権限付与の確認に使います。"
                    )
                    PrivacyInfoPanel(
                        title: "広告・分析",
                        message: "広告表示、外部アナリティクス、第三者クラッシュ収集サービスは現時点で使用していません。"
                    )
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 18)
            }
        }
    }
}

private struct PrivacyInfoPanel: View {
    let title: String
    let message: String

    var body: some View {
        AppPanel {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(AppPalette.textPrimary)
                Text(message)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(AppPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct UsageGuideView: View {
    @Environment(\.openURL) private var openURL
    let onBack: () -> Void

    var body: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 0) {
                Button(action: onBack) {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.left")
                            .font(.system(size: 17, weight: .bold))
                        Text("戻る")
                            .font(.system(size: 17, weight: .bold))
                    }
                    .foregroundStyle(AppPalette.primaryStrong)
                }
                .buttonStyle(.plain)
                .padding(.top, 12)
                .padding(.bottom, 20)

                Text("使い方")
                    .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    .foregroundStyle(AppPalette.textPrimary)
                    .padding(.bottom, 8)

                Text("りんばむの基本から便利な使い方、AIとの連携までまとめました。\n最初だけ読んでも、あとで見返しても大丈夫です。")
                    .font(.system(.body).weight(.medium))
                    .foregroundStyle(AppPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 22)

                UsageGuideSectionHeader("まず覚える")
                UsageGuideRow(marker: "1", markerColor: Color(hex: 0x16A34A), icon: "square.and.arrow.up", iconColor: Color(hex: 0x128A2E), iconBackground: Color(hex: 0xEAF7ED), title: "Safariや他アプリから保存", body: "Safariや他のアプリで共有を開き、りんばむを選んでから「保存」を押します。", layout: .stacked) {
                    ShareToRinbamPreview()
                }
                UsageGuideRow(marker: "2", markerColor: Color(hex: 0x16A34A), icon: "tag.fill", iconColor: Color(hex: 0x128A2E), iconBackground: Color(hex: 0xEAF7ED), title: "タグで整理", body: "自作タグを付けて、テーマごとに見つけやすく整理できます。", layout: .stacked) {
                    GuideTagChipsPreview()
                }
                UsageGuideRow(marker: "3", markerColor: AppPalette.primaryStrong, icon: "magnifyingglass", iconColor: AppPalette.primaryStrong, iconBackground: AppPalette.primaryStrong.opacity(0.12), title: "検索で見つける", body: "キーワードやタグで検索して、見たいURLをすぐに見つけられます。", layout: .stacked) {
                    GuideSearchPreview()
                }

                UsageGuideSectionHeader("便利な操作")
                UsageGuideRow(marker: "4", markerColor: Color(hex: 0x9A3E00), icon: "pencil", iconColor: Color(hex: 0x9A3E00), iconBackground: Color(hex: 0xFFF2DF), title: "自作タグ名を変更", body: "自作タグをダブルタップすると、名前を変更できます。", layout: .stacked) {
                    GuideRenameTagPreview()
                }
                UsageGuideRow(marker: "5", markerColor: Color(hex: 0x9A3E00), icon: "rectangle.and.hand.point.up.left", iconColor: Color(hex: 0x9A3E00), iconBackground: Color(hex: 0xFFF2DF), title: "カードをスライド", body: "カードを横にスライドすると、アーカイブや削除ができます。", layout: .stacked) {
                    GuideSwipePreview()
                }

                UsageGuideSectionHeader("共有とAI")
                UsageGuideRow(marker: "6", markerColor: Color(hex: 0x7C3AED), icon: "person.2.fill", iconColor: Color(hex: 0x7C3AED), iconBackground: Color(hex: 0xF3E8FF), title: "共有タグを使う", body: "家族やチームとタグを共有して、いっしょに整理できます。", layout: .stacked) {
                    GuideSharedTagsPreview()
                }
                UsageGuideRow(marker: "7", markerColor: AppPalette.primaryStrong, icon: "tray.and.arrow.up", iconColor: AppPalette.primaryStrong, iconBackground: AppPalette.primaryStrong.opacity(0.12), title: "エクスポートでAIに渡す", body: "エクスポートしたデータをClaudeやChatGPTに渡して活用できます。", layout: .stacked) {
                    GuideAIExportPreview()
                }
                UsageGuideNote()
                    .padding(.top, 12)
                    .padding(.bottom, 24)
            }
            .padding(.horizontal, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

}

private struct UsageGuideSectionHeader: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        HStack(spacing: 14) {
            Text(title)
                .font(.system(.title3, design: .rounded).weight(.heavy))
                .foregroundStyle(AppPalette.textPrimary)
            Rectangle()
                .fill(AppPalette.outlineSoft.opacity(0.7))
                .frame(height: 1)
        }
        .padding(.top, 2)
        .padding(.bottom, 10)
    }
}

private enum UsageGuideRowLayout {
    case inline
    case stacked
}

private struct UsageGuideRow<Preview: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let marker: String
    let markerColor: Color
    let icon: String
    let iconColor: Color
    let iconBackground: Color
    let title: String
    let bodyText: String
    let layout: UsageGuideRowLayout
    let preview: Preview

    init(marker: String, markerColor: Color, icon: String, iconColor: Color, iconBackground: Color, title: String, body: String, layout: UsageGuideRowLayout = .inline, @ViewBuilder preview: () -> Preview) {
        self.marker = marker
        self.markerColor = markerColor
        self.icon = icon
        self.iconColor = iconColor
        self.iconBackground = iconBackground
        self.title = title
        self.bodyText = body
        self.layout = layout
        self.preview = preview()
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                if layout == .stacked {
                    stackedLayout
                } else {
                    ViewThatFits(in: .horizontal) {
                        inlineLayout
                        stackedLayout
                    }
                }
            }
            .padding(.vertical, 12)
            Rectangle()
                .fill(AppPalette.outlineSoft.opacity(0.45))
                .frame(height: 1)
                .padding(.leading, 40)
        }
    }

    private var rowLabel: some View {
        Text(marker)
            .font(.system(.body, design: .rounded).weight(.heavy))
            .foregroundStyle(.white)
            .frame(width: 28, height: 28)
            .background(markerColor, in: Circle())
    }

    private var rowIcon: some View {
        Image(systemName: icon)
            .font(.system(size: 28, weight: .bold))
            .foregroundStyle(iconColor)
            .frame(width: 56, height: 56)
            .background(iconBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var rowText: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(.headline, design: .rounded).weight(.heavy))
                .foregroundStyle(AppPalette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(bodyText)
                .font(.system(.subheadline).weight(.medium))
                .foregroundStyle(AppPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var inlineLayout: some View {
        HStack(alignment: .center, spacing: 10) {
            rowLabel
            rowIcon
            rowText
            preview
                .frame(width: 166, alignment: .trailing)
        }
    }

    @ViewBuilder
    private var stackedLayout: some View {
        HStack(alignment: .center, spacing: 10) {
            rowLabel
            rowIcon
            rowText
        }
        if !dynamicTypeSize.isAccessibilitySize {
            preview
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 40)
                .accessibilityHidden(true)
        }
    }
}

private struct GuidePreviewSurface<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            content
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppPalette.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(AppPalette.outlineSoft.opacity(0.7), lineWidth: 1)
        }
    }
}

private struct ShareToRinbamPreview: View {
    var body: some View {
        GuidePreviewSurface {
            HStack(spacing: 7) {
                MiniAppIcon(label: "Safari", text: "S")
                MiniAppIcon(label: "他アプリ", text: "…")
                Text("→").foregroundStyle(AppPalette.textSecondary)
                MiniIconBox(icon: "square.and.arrow.up", label: "共有")
                Text("→").foregroundStyle(AppPalette.textSecondary)
                RinbamAppIcon()
            }
        }
    }
}

private struct GuideTagChipsPreview: View {
    var body: some View {
        GuidePreviewSurface {
            Text("タグ").font(.system(.caption, design: .rounded).weight(.bold)).foregroundStyle(AppPalette.textPrimary)
            HStack(spacing: 6) {
                MiniChip("旅行", background: Color(hex: 0xE5F6E7), foreground: Color(hex: 0x128A2E))
                MiniChip("レシピ", background: Color(hex: 0xEAF2FF), foreground: AppPalette.primaryStrong)
                MiniChip("仕事", background: AppPalette.surfaceSoft, foreground: AppPalette.textSecondary)
                MiniChip("+", background: AppPalette.surface, foreground: AppPalette.textPrimary)
            }
        }
    }
}

private struct GuideSearchPreview: View {
    var body: some View {
        GuidePreviewSurface {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                Text("温泉")
                Spacer()
                Text("×")
            }
            .font(.system(.caption, design: .rounded).weight(.bold))
            .foregroundStyle(AppPalette.textPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(AppPalette.surfaceSoft.opacity(0.65), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            HStack(spacing: 6) {
                MiniChip("旅行", background: Color(hex: 0xE5F6E7), foreground: Color(hex: 0x128A2E))
                MiniChip("温泉", background: Color(hex: 0xEAF2FF), foreground: AppPalette.primaryStrong)
            }
        }
    }
}

private struct GuideRenameTagPreview: View {
    var body: some View {
        GuidePreviewSurface {
            Text("ダブルタップ").font(.system(.caption, design: .rounded).weight(.bold)).foregroundStyle(AppPalette.textPrimary)
            HStack(spacing: 5) {
                MiniChip("旅行", background: Color(hex: 0xE5F6E7), foreground: Color(hex: 0x128A2E))
                MiniChip("レシピ", background: Color(hex: 0xEAF2FF), foreground: AppPalette.primaryStrong)
                Text("→").foregroundStyle(AppPalette.textSecondary)
                Text("旅行")
                    .font(.system(.caption, design: .rounded).weight(.bold))
                    .foregroundStyle(AppPalette.textPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(AppPalette.primaryStrong, lineWidth: 1.5)
                    )
            }
        }
    }
}

private struct GuideSwipePreview: View {
    var body: some View {
        GuidePreviewSurface {
            HStack {
                Text("右へスワイプでアーカイブ")
                    .font(.system(.caption2, design: .rounded).weight(.bold))
                    .foregroundStyle(AppPalette.textPrimary)
                Spacer()
                GuideSwipeArrow(direction: "→", color: AppPalette.primaryStrong)
            }
            ZStack(alignment: .leading) {
                ArchiveActionBlock()
                DetailedMiniURLCard()
                    .padding(.leading, 42)
            }
            .frame(height: 54)
            HStack {
                Text("左へスワイプで削除")
                    .font(.system(.caption2, design: .rounded).weight(.bold))
                    .foregroundStyle(AppPalette.textPrimary)
                Spacer()
                GuideSwipeArrow(direction: "←", color: AppPalette.danger)
            }
            ZStack(alignment: .trailing) {
                DetailedMiniURLCard()
                    .padding(.trailing, 44)
                DeleteActionBlock()
            }
            .frame(height: 54)
        }
    }
}

private struct GuideSwipeArrow: View {
    let direction: String
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Rectangle()
                .fill(color.opacity(0.55))
                .frame(width: 44, height: 2)
            Text(direction)
                .font(.system(size: 18, weight: .heavy))
                .foregroundStyle(color)
        }
    }
}

private struct GuideSharedTagsPreview: View {
    var body: some View {
        GuidePreviewSurface {
            Text("共有タグ").font(.system(.caption, design: .rounded).weight(.bold)).foregroundStyle(AppPalette.textPrimary)
            HStack(spacing: 6) {
                MiniChip("家族旅行", background: Color(hex: 0xE5F6E7), foreground: Color(hex: 0x128A2E))
                MiniChip("読みたい本", background: Color(hex: 0xF3E8FF), foreground: Color(hex: 0x7C3AED))
                MiniChip("勉強会", background: Color(hex: 0xEAF2FF), foreground: AppPalette.primaryStrong)
            }
        }
    }
}

private struct GuideAIExportPreview: View {
    var body: some View {
        GuidePreviewSurface {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("エクスポート形式")
                        .font(.system(.caption2, design: .rounded).weight(.bold))
                    HStack(spacing: 8) {
                        ExportFileChip(label: "ZIP", color: Color(hex: 0x16A34A))
                        ExportFileChip(label: "JSON", color: AppPalette.primaryStrong)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(AppPalette.outlineSoft.opacity(0.65), lineWidth: 1)
                )
                Text("→").foregroundStyle(AppPalette.textSecondary)
                VStack(alignment: .leading, spacing: 6) {
                    Text("AIに渡す")
                        .font(.system(.caption2, design: .rounded).weight(.bold))
                    Text("Claude")
                    Text("ChatGPT など")
                }
                .font(.system(.caption, design: .rounded).weight(.heavy))
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(AppPalette.outlineSoft.opacity(0.65), lineWidth: 1)
                )
            }
        }
    }
}

private struct ExportFileChip: View {
    let label: String
    let color: Color

    var body: some View {
        VStack(spacing: 3) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .stroke(color, lineWidth: 2)
                .frame(width: 24, height: 24)
            Text(label)
                .font(.system(.caption2, design: .rounded).weight(.bold))
                .foregroundStyle(AppPalette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(width: 28)
        }
    }
}

private struct MiniAppIcon: View {
    let label: String
    let text: String

    var body: some View {
        VStack(spacing: 4) {
            Text(text)
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(AppPalette.primaryStrong)
                .frame(width: 28, height: 28)
                .background(AppPalette.surfaceSoft, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            Text(label)
                .font(.system(.caption2, design: .rounded).weight(.bold))
                .foregroundStyle(AppPalette.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(width: 34)
        }
    }
}

private struct MiniIconBox: View {
    let icon: String
    let label: String

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(AppPalette.textPrimary)
                .frame(width: 28, height: 28)
                .background(AppPalette.surfaceSoft.opacity(0.75), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            Text(label)
                .font(.system(.caption2, design: .rounded).weight(.bold))
                .foregroundStyle(AppPalette.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(width: 34)
        }
    }
}

private struct RinbamAppIcon: View {
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: "book.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(AppPalette.primaryStrong, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            Text("りんばむ")
                .font(.system(.caption2, design: .rounded).weight(.bold))
                .foregroundStyle(AppPalette.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(width: 38)
        }
    }
}

private struct MiniChip: View {
    let text: String
    let background: Color
    let foreground: Color

    init(_ text: String, background: Color, foreground: Color) {
        self.text = text
        self.background = background
        self.foreground = foreground
    }

    var body: some View {
        Text(text)
            .font(.system(.caption2, design: .rounded).weight(.heavy))
            .foregroundStyle(foreground)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(background, in: Capsule())
    }
}

private struct ArchiveActionBlock: View {
    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: "archivebox")
                .font(.system(size: 13, weight: .bold))
            Text("アーカイブ")
                .font(.system(.caption2, design: .rounded).weight(.bold))
        }
        .foregroundStyle(Color.white.opacity(0.95))
        .frame(width: 60, height: 50)
        .background(AppPalette.secondarySurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct DeleteActionBlock: View {
    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: "trash")
                .font(.system(size: 13, weight: .bold))
            Text("削除")
                .font(.system(.caption2, design: .rounded).weight(.bold))
        }
        .foregroundStyle(.white)
        .frame(width: 48, height: 50)
        .background(AppPalette.danger, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct DetailedMiniURLCard: View {
    var body: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(AppPalette.primaryStrong.opacity(0.5))
                .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text("週末に行きたい温泉まとめ10選")
                    .font(.system(.caption2, design: .rounded).weight(.bold))
                    .foregroundStyle(AppPalette.textPrimary)
                    .lineLimit(1)
                Text("example.com/trip/10")
                    .font(.system(.caption2, design: .rounded).weight(.medium))
                    .foregroundStyle(AppPalette.textSecondary)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    MiniChip("旅行", background: Color(hex: 0xE5F6E7), foreground: Color(hex: 0x128A2E))
                    MiniChip("温泉", background: Color(hex: 0xEAF2FF), foreground: AppPalette.primaryStrong)
                }
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 50)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppPalette.surfaceSoft.opacity(0.72), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

private struct UsageGuideNote: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("✦")
                .font(.system(.title3, design: .rounded).weight(.heavy))
                .foregroundStyle(AppPalette.primaryStrong)

            VStack(alignment: .leading, spacing: 10) {
                Text("もっと詳しい使い方や、よくある質問は「使い方」を随時更新しています。\nブックマークからいつでも見返せます。")
                    .font(.system(.callout).weight(.bold))
                    .foregroundStyle(AppPalette.primaryStrong)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    openURL(rinbamUsageGuideURL)
                } label: {
                    Label("Web版の詳しい使い方", systemImage: "safari")
                        .font(.system(.callout).weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(.plain)
                .foregroundStyle(AppPalette.primaryStrong)
                .accessibilityHint("ブラウザで詳しい使い方を開きます")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppPalette.primaryStrong.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(AppPalette.primaryStrong.opacity(0.22), lineWidth: 1)
        )
    }
}

private struct EntrySelectionBar: View {
    let selectedCount: Int
    let allSelected: Bool
    let onSelectAll: () -> Void
    let onArchive: () -> Void
    let onTag: () -> Void
    let onDelete: () -> Void
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text("\(selectedCount)件")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(AppPalette.textSecondary)
                .lineLimit(1)
                .layoutPriority(1)

            Spacer(minLength: 0)

            selectAllButton
            selectionIconButton("タグ", systemImage: "tag", enabled: selectedCount > 0, action: onTag)
            selectionIconButton("アーカイブ", systemImage: "archivebox", enabled: selectedCount > 0, action: onArchive)
            selectionIconButton("削除", systemImage: "trash", role: .destructive, enabled: selectedCount > 0, action: onDelete)
            selectionIconButton("キャンセル", systemImage: "xmark", action: onCancel)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(AppPalette.surfaceSoft, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AppPalette.outlineSoft, lineWidth: 1.2)
        )
        .accessibilityElement(children: .contain)
    }

    private var selectAllButton: some View {
        Button(action: onSelectAll) {
            Text("すべて選択")
                .font(.system(size: 14, weight: .bold))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(height: 36)
                .background(AppPalette.panelStrong, in: Capsule())
                .foregroundStyle(Color.white.opacity(0.95))
        }
        .buttonStyle(.plain)
        .disabled(allSelected)
        .opacity(allSelected ? 0.45 : 1)
    }

    private func selectionIconButton(
        _ title: String,
        systemImage: String,
        role: ButtonRole? = nil,
        enabled: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button(role: role, action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 17, weight: .heavy))
                .frame(width: 38, height: 36)
                .background(AppPalette.panelStrong, in: Capsule())
                .foregroundStyle(enabled ? (role == .destructive ? AppPalette.warning : Color.white.opacity(0.95)) : Color.white.opacity(0.35))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(title)
    }
}

private func buildMainShareSummary(
    activeCount: Int,
    archivedCount: Int,
    sharedTagNames: [String],
    visibleEntries: [URLRecord]
) -> String {
    var lines: [String] = [
        "りんばむ",
        "",
        "保存したURL: \(activeCount)件",
        "アーカイブ: \(archivedCount)件",
        "共有タグ: \(sharedTagNames.isEmpty ? "なし" : sharedTagNames.joined(separator: ", "))",
    ]

    if !visibleEntries.isEmpty {
        lines.append("")
        lines.append("現在表示中のURL")
        for entry in visibleEntries.prefix(20) {
            lines.append("- \(entry.effectiveTitle)")
            lines.append("  \(entry.openURL)")
        }
    }

    return lines.joined(separator: "\n")
}

struct OnboardingGuidePage: Sendable {
    let title: String
    let body: String
    let spotlight: @Sendable (CGSize) -> CGRect
    let arrow: @Sendable (CGRect) -> CGPoint
    let arrowText: String
    let panelOnTop: Bool
    let arrowYOffset: CGFloat
    let panelYOffset: CGFloat

    init(
        title: String,
        body: String,
        spotlight: @escaping @Sendable (CGSize) -> CGRect,
        arrow: @escaping @Sendable (CGRect) -> CGPoint,
        arrowText: String,
        panelOnTop: Bool,
        arrowYOffset: CGFloat = 0,
        panelYOffset: CGFloat = 0
    ) {
        self.title = title
        self.body = body
        self.spotlight = spotlight
        self.arrow = arrow
        self.arrowText = arrowText
        self.panelOnTop = panelOnTop
        self.arrowYOffset = arrowYOffset
        self.panelYOffset = panelYOffset
    }
}

let onboardingGuidePages: [OnboardingGuidePage] = [
    OnboardingGuidePage(
        title: "URLをあとで開くために保存",
        body: "他のアプリの共有からりんばむを選び、最後に「保存」を押します。アプリ内では中央の＋から追加できます。",
        spotlight: { size in CGRect(x: size.width / 2 - 46, y: size.height - 164, width: 92, height: 92) },
        arrow: { rect in CGPoint(x: rect.midX, y: rect.minY - 30) },
        arrowText: "↓",
        panelOnTop: true
    ),
    OnboardingGuidePage(
        title: "タグと検索で見つけ直す",
        body: "自作タグで整理し、検索からタイトル・URL・メモを探せます。保存したカードを押すと詳細を確認できます。",
        spotlight: { size in CGRect(x: 14, y: 106, width: max(size.width - 28, 160), height: 96) },
        arrow: { rect in CGPoint(x: rect.midX, y: rect.maxY - 23) },
        arrowText: "↑",
        panelOnTop: false
    ),
    OnboardingGuidePage(
        title: "使い方はいつでも確認",
        body: "右上のメニューにある「使い方」は、初回説明とは別の詳しいガイドです。共有やAIへの渡し方も確認できます。",
        spotlight: { size in CGRect(x: max(size.width - 72, 0), y: 42, width: 58, height: 58) },
        arrow: { rect in CGPoint(x: rect.midX - 24, y: rect.maxY + 22) },
        arrowText: "↑",
        panelOnTop: false
    ),
]

struct OnboardingGuideOverlay: View {
    let pageIndex: Int
    let onFinish: () -> Void
    let onNext: (Int) -> Void

    var body: some View {
        GeometryReader { proxy in
            let page = onboardingGuidePages[pageIndex]
            let size = proxy.size
            let spotlight = page.spotlight(size)
            let baseArrow = page.arrow(spotlight)
            let arrow = CGPoint(x: baseArrow.x, y: baseArrow.y + page.arrowYOffset)
            let isLast = pageIndex == onboardingGuidePages.count - 1

            ZStack {
                Color.black.opacity(0.72)
                    .overlay {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .frame(width: spotlight.width, height: spotlight.height)
                            .position(x: spotlight.midX, y: spotlight.midY)
                            .blendMode(.destinationOut)
                    }
                    .compositingGroup()
                    .ignoresSafeArea()

                Text(page.arrowText)
                    .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    .foregroundStyle(.white)
                    .position(arrow)

                OnboardingGuidePanel(
                    page: page,
                    pageIndex: pageIndex,
                    pageCount: onboardingGuidePages.count,
                    isLast: isLast,
                    onSkip: onFinish,
                    onNext: {
                        if isLast {
                            onFinish()
                        } else {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.9)) {
                                onNext(pageIndex + 1)
                            }
                        }
                    }
                )
                .padding(.horizontal, 20)
                .frame(maxHeight: max(240, size.height * 0.56))
                .frame(maxHeight: .infinity, alignment: guidePanelAlignment(for: spotlight, in: size, page: page))
                .padding(.top, guidePanelTopPadding(for: spotlight, in: size, page: page) + page.panelYOffset)
            }
        }
    }
}

private func guidePanelAlignment(
    for spotlight: CGRect,
    in size: CGSize,
    page: OnboardingGuidePage
) -> Alignment {
    if page.panelOnTop {
        return .top
    }
    return spotlight.midY < size.height * 0.42 ? .center : .top
}

private func guidePanelTopPadding(
    for spotlight: CGRect,
    in size: CGSize,
    page: OnboardingGuidePage
) -> CGFloat {
    if page.panelOnTop {
        let minimumTop: CGFloat = 42
        let preferredTop = spotlight.maxY + 32
        let maximumTop = max(minimumTop, size.height * 0.46)
        return min(max(preferredTop, minimumTop), maximumTop)
    }
    return spotlight.midY < size.height * 0.42 ? 0 : min(spotlight.maxY + 42, size.height * 0.46)
}

private struct OnboardingGuidePanel: View {
    let page: OnboardingGuidePage
    let pageIndex: Int
    let pageCount: Int
    let isLast: Bool
    let onSkip: () -> Void
    let onNext: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var panelPadding: CGFloat = 20
    @ScaledMetric(relativeTo: .body) private var contentSpacing: CGFloat = 14
    @ScaledMetric(relativeTo: .body) private var actionMinimumHeight: CGFloat = 46

    var body: some View {
        ScrollView(.vertical, showsIndicators: dynamicTypeSize.isAccessibilitySize) {
            VStack(alignment: .leading, spacing: min(contentSpacing, 24)) {
                Text("\(pageIndex + 1)/\(pageCount)")
                    .font(.system(.subheadline, design: .rounded).weight(.heavy))
                    .foregroundStyle(AppPalette.primaryStrong)

                Text(page.title)
                    .font(.system(.title2, design: .rounded).weight(.heavy))
                    .foregroundStyle(AppPalette.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(page.body)
                    .font(.system(.body, design: .default).weight(.medium))
                    .foregroundStyle(AppPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                ViewThatFits(in: .horizontal) {
                    onboardingActions(axis: .horizontal)
                    onboardingActions(axis: .vertical)
                }
                .padding(.top, 2)
            }
            .padding(min(panelPadding, 32))
        }
        .background(AppPalette.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(AppPalette.outlineSoft, lineWidth: 1.2)
        )
        .shadow(color: .black.opacity(0.22), radius: 22, x: 0, y: 10)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func onboardingActions(axis: Axis) -> some View {
        let content = Group {
            Button("スキップ", action: onSkip)
                .font(.system(.body, design: .rounded).weight(.bold))
                .foregroundStyle(AppPalette.textSecondary)
                .frame(minWidth: 44, minHeight: 44)

            if axis == .horizontal {
                Spacer(minLength: 12)
            }

            Button(isLast ? "はじめる" : "次へ", action: onNext)
                .font(.system(.body, design: .rounded).weight(.heavy))
                .foregroundStyle(AppPalette.textPrimary)
                .padding(.horizontal, 20)
                .frame(minWidth: 44, minHeight: max(44, min(actionMinimumHeight, 64)))
                .background(AppPalette.primary, in: Capsule())
        }

        if axis == .horizontal {
            HStack { content }
        } else {
            VStack(alignment: .leading, spacing: 8) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

func searchFilteredEntries(
    _ entries: [URLRecord],
    query: String,
    localTags: [LocalTagSummary] = [],
    localTagAssignments: [Int64: Set<Int64>] = [:],
    databaseMatchedEntryIDs: Set<Int64>? = nil
) -> [URLRecord] {
    let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !needle.isEmpty else { return entries }
    let localTagNamesByID = Dictionary(uniqueKeysWithValues: localTags.map { ($0.id, $0.name.lowercased()) })
    return entries.filter { entry in
        if databaseMatchedEntryIDs?.contains(entry.id) == true {
            return true
        }
        let entryLocalTagNames = (localTagAssignments[entry.id] ?? [])
            .compactMap { localTagNamesByID[$0] }
        return [
            entry.originalURL,
            entry.normalizedURL,
            entry.displayURL,
            entry.openURL,
            entry.normalizedHost,
            entry.rawSourceHost,
            entry.userTitle ?? "",
            entry.fetchedTitle ?? "",
            entry.fetchedAuthorName ?? "",
            entry.fetchedBody ?? entry.bodyPreview ?? "",
            entry.bodySummary ?? "",
            entry.description ?? "",
            entry.memo,
            entry.effectiveTitle,
            serviceLabel(for: entry),
        ].contains { $0.lowercased().contains(needle) }
            || entryLocalTagNames.contains { $0.contains(needle) }
    }
}

func shouldApplySearchResult(
    requestedQuery: String,
    currentQuery: String,
    isCancelled: Bool
) -> Bool {
    !isCancelled && requestedQuery == currentQuery.trimmingCharacters(in: .whitespacesAndNewlines)
}

private struct SharedTagInviteConfirmationView: View {
    let inviteToken: String
    @ObservedObject var model: URLSaverAppModel
    let onClose: () -> Void

    @State private var previewState: InvitePreviewState = .loading
    @State private var message: String?
    @State private var isWorking = false
    @State private var didJoin = false

    var body: some View {
        ScreenContainer {
            VStack(spacing: 0) {
                ScreenHeader(
                    title: "",
                    leadingButton: ScreenHeaderButton(
                        icon: "chevron.left",
                        accessibilityLabel: "閉じる",
                        action: onClose
                    ),
                    trailingButtons: []
                )

                VStack(spacing: 20) {
                    Spacer(minLength: 40)

                    switch previewState {
                    case .loading:
                        ProgressView()
                            .tint(AppPalette.textSecondary)
                        Text("招待リンクを確認しています")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(AppPalette.textSecondary)
                    case .invalid:
                        inviteTitle("招待リンクを確認できませんでした")
                        Text("招待リンクが無効か期限切れです。")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(AppPalette.textSecondary)
                            .multilineTextAlignment(.center)
                    case .failure(let text):
                        inviteTitle("招待リンクを確認できませんでした")
                        Text(text)
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(AppPalette.textSecondary)
                            .multilineTextAlignment(.center)
                    case .ready(let displayName, let inviteType):
                        inviteTitle(inviteType == .group ? "グループに参加しますか？" : "共有タグに参加しますか？")
                        Text("「\(displayName)」")
                            .font(.system(size: 30, weight: .heavy, design: .rounded))
                            .foregroundStyle(AppPalette.textPrimary)
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                            .minimumScaleFactor(0.75)

                        Text(inviteType == .group ? "参加すると、このグループの共有タグが同期されます。" : "参加すると、この共有タグのURL一覧が同期されます。")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(AppPalette.textSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)

                        VStack(spacing: 12) {
                            AppActionButton(
                                tone: .primary,
                                enabled: !isWorking && !didJoin
                            ) {
                                joinInvite()
                            } label: {
                                if isWorking {
                                    ProgressView().tint(AppPalette.textPrimary)
                                } else {
                                    Text(didJoin ? "参加しました" : "参加する")
                                }
                            }

                            Button("参加しない", action: onClose)
                                .font(.system(size: 17, weight: .heavy))
                                .foregroundStyle(AppPalette.primaryStrong)
                                .disabled(isWorking || didJoin)
                        }
                        .padding(.top, 8)
                    }

                    if let message {
                        Text(message)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(AppPalette.textSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 40)
                }
                .frame(maxWidth: 420)
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: inviteToken) {
            await loadPreview()
        }
    }

    private func inviteTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 25, weight: .heavy, design: .rounded))
            .foregroundStyle(AppPalette.textPrimary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func loadPreview() async {
        previewState = .loading
        message = nil
        switch await model.previewInvite(inviteToken: inviteToken) {
        case .success(let displayName, let inviteType):
            previewState = .ready(displayName: displayName, inviteType: inviteType)
        case .invalidInvite:
            previewState = .invalid
        case .failure(let text):
            previewState = .failure(text)
        }
    }

    private func joinInvite() {
        guard !isWorking else { return }
        isWorking = true
        message = nil
        Task {
            switch await model.acceptInvite(inviteToken: inviteToken) {
            case .accepted(_, let inviteType, _):
                didJoin = true
                message = inviteType == .group ? "グループに参加しました。" : "共有タグに参加しました。"
                try? await Task.sleep(nanoseconds: 700_000_000)
                onClose()
            case .authRequired:
                message = "参加するには共有タグクラウド画面でサインインしてください。"
            case .invalidInvite:
                previewState = .invalid
            case .failure(let text):
                message = text
            }
            isWorking = false
        }
    }

    private enum InvitePreviewState: Equatable {
        case loading
        case ready(displayName: String, inviteType: SharedInviteType)
        case invalid
        case failure(String)
    }
}

private struct EntryListStateCard: View {
    let state: EntryListLoadState
    let emptyTitle: LocalizedStringKey
    let emptyMessage: LocalizedStringKey
    let emptyActionTitle: LocalizedStringKey?
    let onEmptyAction: (() -> Void)?
    let onRetry: () -> Void

    var body: some View {
        AppPanel {
            switch state {
            case .initial:
                Image(systemName: "tray")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(AppPalette.primaryStrong)
                    .frame(maxWidth: .infinity)
                Text("準備しています")
                    .font(.system(.title3, design: .rounded).weight(.heavy))
                    .foregroundStyle(AppPalette.textPrimary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            case .loading:
                ProgressView()
                    .tint(AppPalette.primaryStrong)
                    .frame(maxWidth: .infinity)
                Text("保存したURLを読み込んでいます…")
                    .font(.system(.body).weight(.medium))
                    .foregroundStyle(AppPalette.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            case .content:
                EmptyView()
            case .empty:
                Image(systemName: "tray")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(AppPalette.textSecondary)
                    .frame(maxWidth: .infinity)
                Text(emptyTitle)
                    .font(.system(.title2, design: .rounded).weight(.heavy))
                    .foregroundStyle(AppPalette.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                Text(emptyMessage)
                    .font(.system(.body).weight(.medium))
                    .foregroundStyle(AppPalette.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                if let emptyActionTitle, let onEmptyAction {
                    AppActionButton(tone: .primary, action: onEmptyAction) {
                        Text(emptyActionTitle)
                    }
                }
            case .error(let message):
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(AppPalette.danger)
                    .frame(maxWidth: .infinity)
                Text("読み込めませんでした")
                    .font(.system(.title3, design: .rounded).weight(.heavy))
                    .foregroundStyle(AppPalette.textPrimary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                Text(message)
                    .font(.system(.body).weight(.medium))
                    .foregroundStyle(AppPalette.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                AppActionButton(tone: .primary, action: onRetry) {
                    Text("再試行")
                }
            }
        }
    }
}

private struct ArchiveScreen: View {
    let entries: [URLRecord]
    let totalEntries: [URLRecord]
    let loadState: EntryListLoadState
    @ObservedObject private var cardTints = TagTintPreferences.shared
    let localTags: [LocalTagSummary]
    let localTagAssignments: [Int64: Set<Int64>]
    @Binding var selectedService: ServiceType
    @Binding var selectedLocalTagID: Int64?
    @Binding var displayMode: EntryListDisplayMode
    let onBack: () -> Void
    let onCreateLocalTag: () -> Void
    let onManageLocalTags: () -> Void
    let onRenameLocalTag: (LocalTagSummary) -> Void
    let onReorderLocalTags: ([Int64]) -> Void
    let onOpenDetail: (Int64) -> Void
    let onRestore: (Int64) -> Void
    let onDelete: (Int64) -> Void
    let onRetryLoad: () -> Void

    var body: some View {
        let localTagNamesByID = Dictionary(uniqueKeysWithValues: localTags.map { ($0.id, $0.name) })
        let localTagTints = Dictionary(uniqueKeysWithValues: localTags.map { ($0.name, cardTints.tint(for: TagTintPreferences.localKey($0.id))) })

        VStack(spacing: 0) {
            ScreenHeader(
                title: "アーカイブ",
                leadingButton: ScreenHeaderButton(
                    icon: "arrow.left",
                    accessibilityLabel: "戻る",
                    action: onBack
                ),
                trailingButtons: [
                    ScreenHeaderButton(
                        icon: "tag",
                        accessibilityLabel: "タグ管理",
                        action: onManageLocalTags
                    ),
                ]
            )

            ServiceFilterRow(
                selectedService: $selectedService,
                selectedLocalTagID: $selectedLocalTagID,
                showsCreateChip: true,
                createAction: onCreateLocalTag,
                localTags: localTags,
                onRenameLocalTag: onRenameLocalTag,
                onReorderLocalTags: onReorderLocalTags
            )
                .padding(.bottom, 10)

            GeometryReader { proxy in
                let cardWidth = max(proxy.size.width - 32, 0)

                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 14) {
                        if loadState != .content {
                            EntryListStateCard(
                                state: loadState,
                                emptyTitle: "アーカイブしたURLはまだありません",
                                emptyMessage: "アーカイブしたURLがここに表示されます",
                                emptyActionTitle: nil,
                                onEmptyAction: nil,
                                onRetry: onRetryLoad
                            )
                            .frame(width: cardWidth)
                            .padding(.top, 120)
                        } else if entries.isEmpty {
                            AppPanel {
                                Text("この保存先のアーカイブはありません")
                                    .font(.system(.title2, design: .rounded).weight(.heavy))
                                    .foregroundStyle(AppPalette.textSecondary)
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity)
                                Text("フィルターを変更してください")
                                    .font(.system(.body).weight(.medium))
                                    .foregroundStyle(AppPalette.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity)
                            }
                            .frame(width: cardWidth)
                            .padding(.top, 220)
                        } else {
                            ForEach(entries) { entry in
                                SwipeableArchivedEntryCard(
                                    entry: entry,
                                    displayMode: displayMode,
                                    cardWidth: cardWidth,
                                    localTagNames: localTagNames(for: entry, namesByID: localTagNamesByID),
                                    localTagTints: localTagTints,
                                    onTap: { onOpenDetail(entry.id) },
                                    onRestore: { onRestore(entry.id) },
                                    onDelete: { onDelete(entry.id) }
                                )
                                .frame(width: cardWidth)
                            }
                        }
                    }
                    .padding(.top, 10)
                    .padding(.bottom, 24)
                    .frame(width: proxy.size.width)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func localTagNames(for entry: URLRecord, namesByID: [Int64: String]) -> [String] {
        return (localTagAssignments[entry.id] ?? [])
            .compactMap { namesByID[$0] }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
}

private struct SharedTagGroupScreen: View {
    @ObservedObject var model: URLSaverAppModel
    let groups: [SharedTagGroupSummary]
    let sharedTags: [SharedTagSummary]
    let onBack: () -> Void
    let onCreateGroup: () -> Void
    let onOpenSharedTag: (String) -> Void
    let onShareInvite: (String) -> Void

    @State private var selectedGroupID: String?
    @State private var isWorking = false
    @State private var selectedTab: SharedTagGroupDetailTab = .manage
    @State private var managementContent: SharedTagGroupManagementContent = .roleGuide
    @State private var pendingAction: SharedTagGroupPendingAction?
    @State private var renameDraft = ""
    @State private var isShowingRename = false

    private var selectedGroup: SharedTagGroupSummary? {
        groups.first { $0.remoteGroupID == selectedGroupID }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(
                title: "グループ",
                leadingButton: ScreenHeaderButton(
                    icon: "arrow.left",
                    accessibilityLabel: "戻る",
                    action: {
                        if selectedGroupID == nil {
                            onBack()
                        } else {
                            selectedGroupID = nil
                            managementContent = .roleGuide
                        }
                    }
                ),
                trailingButtons: [
                    ScreenHeaderButton(
                        icon: "plus",
                        title: "グループ作成",
                        accessibilityLabel: "グループを作成",
                        action: onCreateGroup
                    ),
                ]
            )

            GeometryReader { proxy in
                let cardWidth = max(proxy.size.width - 32, 0)
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 14) {
                        if let selectedGroup {
                            groupDetail(group: selectedGroup, cardWidth: cardWidth)
                        } else {
                            if groups.isEmpty {
                                AppPanel {
                                    Text("グループはまだありません")
                                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                                        .foregroundStyle(AppPalette.textPrimary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Text("グループを作ると、複数の共有タグをまとめて相手に共有できます。")
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundStyle(AppPalette.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                    AppActionButton(tone: .primary, action: onCreateGroup) {
                                        Text("グループを作成")
                                    }
                                }
                                .frame(width: cardWidth)
                                .padding(.top, 160)
                            } else {
                                ForEach(groups) { group in
                                    Button {
                                        selectedGroupID = group.remoteGroupID
                                        selectedTab = .manage
                                        managementContent = .roleGuide
                                    } label: {
                                        SharedTagGroupCard(group: group)
                                            .frame(width: cardWidth)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(.top, 10)
                    .padding(.bottom, 24)
                    .frame(width: proxy.size.width)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .alert(pendingAction?.title ?? "", isPresented: Binding(
            get: { pendingAction != nil },
            set: { if !$0 { pendingAction = nil } }
        )) {
            Button("キャンセル", role: .cancel) { pendingAction = nil }
            Button(pendingAction?.confirmLabel ?? "実行", role: pendingAction?.isDangerous == true ? .destructive : nil) {
                if let action = pendingAction {
                    run(action)
                }
            }
        } message: {
            Text(pendingAction?.message ?? "")
        }
        .alert("グループ名を変更", isPresented: $isShowingRename) {
            TextField("グループ名", text: $renameDraft)
            Button("キャンセル", role: .cancel) {}
            Button("変更する") {
                guard let selectedGroup else { return }
                Task { _ = await model.renameSharedTagGroup(remoteGroupID: selectedGroup.remoteGroupID, name: renameDraft) }
            }
        } message: {
            Text("参加者に表示されるグループ名を変更します。")
        }
    }

    @ViewBuilder
    private func groupDetail(group: SharedTagGroupSummary, cardWidth: CGFloat) -> some View {
        let groupTags = model.loadGroupTags(remoteGroupID: group.remoteGroupID)
        let members = model.loadGroupMembers(remoteGroupID: group.remoteGroupID)
        let groupedTagIDs = Set(groupTags.map(\.remoteTagID))
        let addableTags = sharedTags
            .filter {
                canContributeSharedTagToGroup(
                    groupRole: group.currentUserRole,
                    tagRole: $0.currentUserRole
                ) && !groupedTagIDs.contains($0.remoteTagID)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        AppPanel {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(group.name)
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundStyle(AppPalette.textPrimary)
                        .lineLimit(1)
                    Text("権限: \(group.currentUserRole?.displayName ?? "同期中") / 共有タグ \(groupTags.count)件 / メンバー \(members.count)人")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(AppPalette.textSecondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                Button {
                    renameDraft = group.name
                    isShowingRename = true
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 17, weight: .bold))
                        .frame(width: 38, height: 38)
                }
                .disabled(group.currentUserRole != .owner)
                .accessibilityLabel("グループ名を変更")
            }
        }
        .frame(width: cardWidth)
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color(hex: 0xD9C2D0), lineWidth: 1)
        )

        Picker("", selection: $selectedTab) {
            ForEach(SharedTagGroupDetailTab.allCases) { tab in
                Text(tab.title).tag(tab)
            }
        }
        .pickerStyle(.segmented)
        .tint(Color(hex: 0x855B76))
        .frame(width: cardWidth)
        .task(id: group.remoteGroupID) {
            // Owners get invite statuses on open; non-owners and any RPC
            // failure keep the section hidden without affecting other tabs.
            guard group.currentUserRole == .owner else { return }
            _ = await model.refreshGroupInviteStatuses(remoteGroupID: group.remoteGroupID)
        }

        switch selectedTab {
        case .manage:
            management(
                group: group,
                groupTags: groupTags,
                addableTags: addableTags,
                cardWidth: cardWidth
            )
        case .tags:
            groupTagCards(groupTags: groupTags, cardWidth: cardWidth)
        case .members:
            memberManagement(group: group, members: members, cardWidth: cardWidth)
        }
    }

    @ViewBuilder
    private func groupTagCards(
        groupTags: [SharedTagGroupTagSummary],
        cardWidth: CGFloat
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if groupTags.isEmpty {
                Text("このグループには共有タグがありません")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(AppPalette.textSecondary)
            } else {
                ForEach(groupTags) { tag in
                    Button {
                        onOpenSharedTag(tag.remoteTagID)
                    } label: {
                        SharedTagGroupTagCard(
                            tag: tag,
                            urlCount: sharedTagURLCount(remoteTagID: tag.remoteTagID)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(width: cardWidth)
    }

    private func sharedTagURLCount(remoteTagID: String) -> Int? {
        sharedTags.first { $0.remoteTagID == remoteTagID }?.activeURLCount
    }

    @ViewBuilder
    private func memberManagement(
        group: SharedTagGroupSummary,
        members: [SharedTagGroupMemberSummary],
        cardWidth: CGFloat
    ) -> some View {
        AppPanel {
            Text("メンバー")
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundStyle(AppPalette.textPrimary)
            if members.isEmpty {
                Text("メンバー情報を同期中です")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(AppPalette.textSecondary)
            } else {
                ForEach(members) { member in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(memberLabel(member))
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(AppPalette.textPrimary)
                            .lineLimit(1)
                        Text(member.role.displayName)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color(hex: 0x245F4C))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color(hex: 0xE4F1E9), in: Capsule())
                        if group.currentUserRole == .owner && !member.isCurrentUser {
                            HStack {
                                if member.role != .editor {
                                    Button("編集者にする") { pendingAction = .changeRole(group: group, member: member, role: .editor) }
                                }
                                if member.role != .viewer {
                                    Button("閲覧者にする") { pendingAction = .changeRole(group: group, member: member, role: .viewer) }
                                }
                            }
                            HStack {
                                Button("オーナー移譲") { pendingAction = .transferOwnership(group: group, member: member) }
                                Button("削除", role: .destructive) { pendingAction = .removeMember(group: group, member: member) }
                            }
                            .font(.system(size: 14, weight: .bold))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
                }
            }
        }
        .frame(width: cardWidth)
    }

    @ViewBuilder
    private func management(
        group: SharedTagGroupSummary,
        groupTags: [SharedTagGroupTagSummary],
        addableTags: [SharedTagSummary],
        cardWidth: CGFloat
    ) -> some View {
        AppPanel {
            HStack(spacing: 6) {
                AppActionButton(tone: .secondary, enabled: group.currentUserRole == .owner && !isWorking) {
                    createInvite(group: group, role: .editor)
                } label: {
                    Text("編集者招待")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                AppActionButton(tone: .secondary, enabled: group.currentUserRole == .owner && !isWorking) {
                    createInvite(group: group, role: .viewer)
                } label: {
                    Text("閲覧者招待")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                AppActionButton(tone: .secondary) {
                    managementContent = .tagManagement
                } label: {
                    Text("共有タグ")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            if model.isGroupInviteStatusVisible && group.currentUserRole == .owner {
                AppActionButton(tone: .secondary) {
                    managementContent = .inviteStatus
                } label: {
                    Text("招待の状態")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            if group.currentUserRole != .owner {
                Text("招待リンクを作成できるのはグループオーナーだけです。")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(AppPalette.textSecondary)
            }
            switch managementContent {
            case .roleGuide:
                Divider()
                Text("権限の違い")
                    .font(.system(size: 16, weight: .heavy))
                    .foregroundStyle(AppPalette.textPrimary)
                roleGuideLine(label: "オーナー:", body: "グループ設定、招待、メンバー管理、配下共有タグの管理ができます。")
                roleGuideLine(label: "編集者:", body: "配下共有タグにURLを追加・削除できます。")
                roleGuideLine(label: "閲覧者:", body: "配下共有タグとURLを見られます。自分がオーナーの共有タグを追加できます。")
                    .padding(.bottom, 2)
                Text("同期エラーがある場合は、再同期後にこの画面へ反映されます。")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(AppPalette.textSecondary)
            case .tagManagement:
                Divider()
                groupTagManagement(group: group, groupTags: groupTags, addableTags: addableTags)
            case .inviteStatus:
                Divider()
                groupInviteStatus(group: group)
            }
            Divider()
            Text("危険な操作")
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(AppPalette.danger)
            Button("グループを削除", role: .destructive) {
                pendingAction = .deleteGroup(group: group)
            }
            .disabled(group.currentUserRole != .owner)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Color(hex: 0xFFF4F3), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .frame(width: cardWidth)
    }

    @ViewBuilder
    private func groupTagManagement(
        group: SharedTagGroupSummary,
        groupTags: [SharedTagGroupTagSummary],
        addableTags: [SharedTagSummary]
    ) -> some View {
        HStack {
            Text("共有タグ管理")
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(AppPalette.textPrimary)
            Spacer(minLength: 0)
            Button("権限の違いに戻る") {
                managementContent = .roleGuide
            }
            .font(.system(size: 13, weight: .bold))
        }
        if groupTags.isEmpty {
            Text("このグループには共有タグがありません")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(AppPalette.textSecondary)
        } else {
            ForEach(groupTags) { tag in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tag.tagName)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(AppPalette.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Text(groupTagMetaText(tag: tag))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(AppPalette.textSecondary)
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    Spacer(minLength: 0)
                    Button("外す") {
                        pendingAction = .removeTag(group: group, tag: tag)
                    }
                    .font(.system(size: 14, weight: .bold))
                    .fixedSize(horizontal: true, vertical: false)
                    .disabled(isWorking || !(group.currentUserRole == .owner || tag.currentUserRole == .owner))
                }
                .padding(.vertical, 8)
            }
        }
        Text("共有タグを追加")
            .font(.system(size: 15, weight: .heavy))
            .foregroundStyle(AppPalette.textPrimary)
        Text("自分がオーナーの共有タグは、閲覧者でもグループに追加できます。グループ設定やメンバー管理の権限は変わりません。")
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(AppPalette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        if addableTags.isEmpty {
            Text("追加できるオーナー権限の共有タグはありません。")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(AppPalette.textSecondary)
        } else {
            ForEach(addableTags) { tag in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tag.name)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(AppPalette.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Text("\(tag.activeURLCount)件")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(AppPalette.textSecondary)
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    Spacer(minLength: 0)
                    Button("追加") {
                        Task { await addTag(tag, to: group) }
                    }
                    .font(.system(size: 14, weight: .bold))
                    .fixedSize(horizontal: true, vertical: false)
                    .disabled(isWorking)
                }
                .padding(.vertical, 8)
            }
        }
    }

    @ViewBuilder
    private func groupInviteStatus(group: SharedTagGroupSummary) -> some View {
        HStack {
            Text("招待の状態")
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(AppPalette.textPrimary)
            Spacer(minLength: 0)
            Button("権限の違いに戻る") {
                managementContent = .roleGuide
            }
            .font(.system(size: 13, weight: .bold))
        }
        let records = model.groupInviteStatuses[group.remoteGroupID] ?? []
        if records.isEmpty {
            Text("このグループにはまだ招待がありません。")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(AppPalette.textSecondary)
        } else {
            Text("発行済みの招待ごとの状態と有効期限です。")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(AppPalette.textSecondary)
            ForEach(Array(records.enumerated()), id: \.offset) { index, record in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(index + 1). \(record.role == "viewer" ? "閲覧者招待" : "編集者招待")")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(AppPalette.textPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Text(inviteStatusMetaText(record))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(AppPalette.textSecondary)
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    Spacer(minLength: 0)
                    Text(inviteStatusLabel(record.status))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(record.status == .valid ? AppPalette.primaryStrong : AppPalette.textSecondary)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.vertical, 8)
            }
        }
    }

    private func inviteStatusMetaText(_ record: SharedTagGroupInviteStatusRecord) -> String {
        var parts: [String] = []
        if let createdAt = record.createdAt {
            parts.append("作成: \(DateFormatters.detailTimestamp.string(from: createdAt))")
        }
        if let expiresAt = record.expiresAt {
            parts.append("有効期限: \(DateFormatters.detailTimestamp.string(from: expiresAt))")
        }
        return parts.joined(separator: "　")
    }

    private func inviteStatusLabel(_ status: SharedTagGroupInviteStatusKind) -> String {
        switch status {
        case .valid: return "有効"
        case .used: return "参加済み"
        case .expired: return "期限切れ"
        case .revoked: return "取消済み"
        case .unknown: return "不明"
        }
    }

    private func groupTagMetaText(tag: SharedTagGroupTagSummary) -> String {
        var parts = [tag.currentUserRole?.displayName ?? "同期中"]
        if let count = sharedTagURLCount(remoteTagID: tag.remoteTagID) {
            parts.append("\(count)件")
        }
        return parts.joined(separator: " / ")
    }

    private func roleGuideLine(label: String, body: String) -> some View {
        HStack(alignment: .top, spacing: 0) {
            Text(label)
                .frame(width: 70, alignment: .leading)
            Text(body)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 15, weight: .medium))
        .foregroundStyle(AppPalette.textSecondary)
    }

    private func addTag(_ tag: SharedTagSummary, to group: SharedTagGroupSummary) async {
        guard !isWorking else { return }
        isWorking = true
        _ = await model.addSharedTag(remoteTagID: tag.remoteTagID, toGroup: group.remoteGroupID)
        isWorking = false
    }

    private func removeTag(_ tag: SharedTagGroupTagSummary, from group: SharedTagGroupSummary) async {
        guard !isWorking else { return }
        isWorking = true
        _ = await model.removeSharedTag(remoteTagID: tag.remoteTagID, fromGroup: group.remoteGroupID)
        isWorking = false
    }

    private func memberLabel(_ member: SharedTagGroupMemberSummary) -> String {
        if member.isCurrentUser { return "あなた" }
        if let displayName = member.displayName, !displayName.isEmpty { return displayName }
        return "メンバー \(member.userID.prefix(8))"
    }

    private func run(_ action: SharedTagGroupPendingAction) {
        pendingAction = nil
        Task {
            switch action {
            case .removeTag(let group, let tag):
                await removeTag(tag, from: group)
            case .changeRole(let group, let member, let role):
                _ = await model.changeSharedTagGroupMemberRole(remoteGroupID: group.remoteGroupID, userID: member.userID, role: role)
            case .transferOwnership(let group, let member):
                _ = await model.transferSharedTagGroupOwnership(remoteGroupID: group.remoteGroupID, userID: member.userID)
            case .removeMember(let group, let member):
                _ = await model.removeSharedTagGroupMember(remoteGroupID: group.remoteGroupID, userID: member.userID)
            case .deleteGroup(let group):
                if await model.deleteSharedTagGroup(remoteGroupID: group.remoteGroupID) {
                    selectedGroupID = nil
                }
            }
        }
    }

    private func createInvite(group: SharedTagGroupSummary, role: SharedTagMemberRole) {
        guard !isWorking else { return }
        isWorking = true
        Task {
            let result = await model.createInviteForSharedTagGroup(remoteGroupID: group.remoteGroupID, role: role)
            if case .success(let inviteURL, _) = result {
                UIPasteboard.general.string = inviteURL
                onShareInvite(inviteURL)
            }
            isWorking = false
        }
    }
}

private struct SharedTagGroupTagCard: View {
    let tag: SharedTagGroupTagSummary
    let urlCount: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(tag.tagName)
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundStyle(AppPalette.textPrimary)
                .lineLimit(1)
            Text(metaText)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(AppPalette.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(AppPalette.surfaceSoft, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(AppPalette.outlineSoft, lineWidth: 1.5)
        )
    }

    private var metaText: String {
        var parts = [tag.currentUserRole?.displayName ?? "同期中"]
        if let urlCount {
            parts.append("\(urlCount)件")
        }
        return parts.joined(separator: " / ")
    }
}

private enum SharedTagGroupManagementContent {
    case roleGuide
    case tagManagement
    case inviteStatus
}

private enum SharedTagGroupDetailTab: String, CaseIterable, Identifiable {
    case manage
    case tags
    case members

    var id: String { rawValue }

    var title: String {
        switch self {
        case .manage: return "管理"
        case .tags: return "共有タグ"
        case .members: return "メンバー"
        }
    }
}

private enum SharedTagGroupPendingAction: Identifiable {
    case removeTag(group: SharedTagGroupSummary, tag: SharedTagGroupTagSummary)
    case changeRole(group: SharedTagGroupSummary, member: SharedTagGroupMemberSummary, role: SharedTagMemberRole)
    case transferOwnership(group: SharedTagGroupSummary, member: SharedTagGroupMemberSummary)
    case removeMember(group: SharedTagGroupSummary, member: SharedTagGroupMemberSummary)
    case deleteGroup(group: SharedTagGroupSummary)

    var id: String { title + message }

    var title: String {
        switch self {
        case .removeTag: return "共有タグを外す"
        case .changeRole: return "権限を変更"
        case .transferOwnership: return "オーナー権限を移譲"
        case .removeMember: return "メンバーを削除"
        case .deleteGroup: return "グループを削除"
        }
    }

    var message: String {
        switch self {
        case .removeTag(_, let tag):
            return "「\(tag.tagName)」をこのグループから外します。タグ自体やURLは削除されません。"
        case .changeRole(_, let member, let role):
            return "「\(memberDisplayName(member))」を\(role.displayName)に変更します。"
        case .transferOwnership(_, let member):
            return "「\(memberDisplayName(member))」をグループオーナーにします。移譲後、あなたは編集者になります。"
        case .removeMember(_, let member):
            return "「\(memberDisplayName(member))」をこのグループから削除します。"
        case .deleteGroup:
            return "このグループを削除します。まとめと招待は無効になりますが、保存したURLや共有タグ自体は削除されません。"
        }
    }

    var confirmLabel: String {
        switch self {
        case .removeTag: return "外す"
        case .changeRole: return "変更する"
        case .transferOwnership: return "移譲する"
        case .removeMember, .deleteGroup: return "削除する"
        }
    }

    var isDangerous: Bool {
        switch self {
        case .changeRole: return false
        case .removeTag, .transferOwnership, .removeMember, .deleteGroup: return true
        }
    }

    private func memberDisplayName(_ member: SharedTagGroupMemberSummary) -> String {
        if member.isCurrentUser { return "あなた" }
        if let displayName = member.displayName, !displayName.isEmpty { return displayName }
        return "メンバー \(member.userID.prefix(8))"
    }
}

private struct SharedTagGroupCard: View {
    let group: SharedTagGroupSummary

    var body: some View {
        AppPanel {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "person.3.fill")
                    .font(.system(size: 20, weight: .heavy))
                    .foregroundStyle(AppPalette.primaryStrong)
                    .frame(width: 42, height: 42)
                    .background(AppPalette.background, in: Circle())

                VStack(alignment: .leading, spacing: 5) {
                    Text(group.name)
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                        .foregroundStyle(AppPalette.textPrimary)
                        .lineLimit(2)
                    Text(group.currentUserRole?.displayName ?? "メンバー")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AppPalette.textSecondary)
                    Text("共有タグ \(group.tagCount)件 / メンバー \(group.memberCount)人")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(AppPalette.textSecondary)
                    Text(group.lastSyncedAt == nil ? "同期状態を確認中" : "同期済み")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(AppPalette.textSecondary)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

private struct SharedTagCreateSheet: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var model: URLSaverAppModel
    let onOpenProfile: () -> Void

    @State private var tagName = ""
    @State private var isWorking = false

    var body: some View {
        ScreenContainer {
            VStack(alignment: .leading, spacing: 16) {
                Capsule()
                    .fill(AppPalette.outlineSoft)
                    .frame(width: 72, height: 8)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)

                HStack {
                    Text("共有タグを作成")
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(AppPalette.textPrimary)
                    Spacer()
                    Button("閉じる") { dismiss() }
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(AppPalette.primaryStrong)
                }

                if model.sharedTagCloudState.isConfigured && model.sharedTagCloudState.isSignedIn {
                    createForm
                } else {
                    authRequiredPanel
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .task {
            await model.refreshSharedTagCloudState()
        }
    }

    private var createForm: some View {
        AppPanel {
            Text("新しい共有タグ")
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundStyle(AppPalette.textPrimary)

            TextField(
                "",
                text: $tagName,
                prompt: Text("共有タグ名").foregroundStyle(AppPalette.textMuted)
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

            AppActionButton(
                tone: .primary,
                enabled: !tagName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isWorking
            ) {
                guard !isWorking else { return }
                isWorking = true
                Task {
                    if await model.createSharedTag(name: tagName) {
                        dismiss()
                    }
                    isWorking = false
                }
            } label: {
                if isWorking {
                    ProgressView().tint(AppPalette.textPrimary)
                } else {
                    Text("作成")
                }
            }
        }
    }

    private var authRequiredPanel: some View {
        AppPanel {
            Text("共有タグを作るにはサインインが必要です")
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(AppPalette.textPrimary)

            Text("共有タグはクラウド同期を使うため、先に共有タグクラウド画面でサインインしてください。")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(AppPalette.textSecondary)

            AppActionButton(tone: .primary) {
                onOpenProfile()
            } label: {
                Text("サインインへ")
            }
        }
    }

}

private struct SharedTagGroupCreateSheet: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var model: URLSaverAppModel
    let onOpenProfile: () -> Void

    @State private var groupName = ""
    @State private var isWorking = false

    var body: some View {
        ScreenContainer {
            VStack(alignment: .leading, spacing: 16) {
                Capsule()
                    .fill(AppPalette.outlineSoft)
                    .frame(width: 72, height: 8)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)

                HStack {
                    Text("グループを作成")
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(AppPalette.textPrimary)
                    Spacer()
                    Button("閉じる") { dismiss() }
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(AppPalette.primaryStrong)
                }

                if model.sharedTagCloudState.isConfigured && model.sharedTagCloudState.isSignedIn {
                    createForm
                } else {
                    authRequiredPanel
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .task {
            await model.refreshSharedTagCloudState()
        }
    }

    private var createForm: some View {
        AppPanel {
            Text("新しいグループ")
                .font(.system(size: 18, weight: .heavy, design: .rounded))
                .foregroundStyle(AppPalette.textPrimary)

            TextField(
                "",
                text: $groupName,
                prompt: Text("グループ名").foregroundStyle(AppPalette.textMuted)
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

            AppActionButton(
                tone: .primary,
                enabled: !groupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isWorking
            ) {
                guard !isWorking else { return }
                isWorking = true
                Task {
                    if await model.createSharedTagGroup(name: groupName) {
                        dismiss()
                    }
                    isWorking = false
                }
            } label: {
                if isWorking {
                    ProgressView().tint(AppPalette.textPrimary)
                } else {
                    Text("作成")
                }
            }
        }
    }

    private var authRequiredPanel: some View {
        AppPanel {
            Text("グループを作るにはサインインが必要です")
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .foregroundStyle(AppPalette.textPrimary)

            Text("グループはクラウド同期を使うため、先に共有タグクラウド画面でサインインしてください。")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(AppPalette.textSecondary)

            AppActionButton(tone: .primary) {
                onOpenProfile()
            } label: {
                Text("サインインへ")
            }
        }
    }
}

private struct BatchLocalTagAssignmentSheet: View {
    let localTags: [LocalTagSummary]
    let selectedCount: Int
    @Binding var selectedTagIDs: Set<Int64>
    let onApply: ([LocalTagSummary]) -> Void
    let onClose: () -> Void

    private var selectedTags: [LocalTagSummary] {
        localTags.filter { selectedTagIDs.contains($0.id) }
    }

    var body: some View {
        ZStack {
            AppPalette.background.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("タグを追加")
                        .font(.system(size: 24, weight: .heavy, design: .rounded))
                        .foregroundStyle(AppPalette.textPrimary)
                    Spacer()
                    Button("閉じる", action: onClose)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(AppPalette.primaryStrong)
                }

                Text("\(selectedCount)件に追加する自作タグを選びます。")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(AppPalette.textSecondary)

                if localTags.isEmpty {
                    AppPanel {
                        Text("自作タグがまだありません。")
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundStyle(AppPalette.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    ScrollView(showsIndicators: false) {
                        LocalTagManagementFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                            ForEach(localTags) { tag in
                                Button {
                                    if selectedTagIDs.contains(tag.id) {
                                        selectedTagIDs.remove(tag.id)
                                    } else {
                                        selectedTagIDs.insert(tag.id)
                                    }
                                } label: {
                                    let isSelected = selectedTagIDs.contains(tag.id)
                                    HStack(spacing: 6) {
                                        if isSelected {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 12, weight: .black))
                                        }
                                        Text(tag.name)
                                            .font(.system(size: 14, weight: .heavy, design: .rounded))
                                            .lineLimit(1)
                                            .truncationMode(.tail)
                                    }
                                    .foregroundStyle(AppPalette.textPrimary)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(isSelected ? AppPalette.primaryStrong.opacity(0.14) : AppPalette.surfaceSoft, in: Capsule())
                                    .overlay(
                                        Capsule()
                                            .stroke(isSelected ? AppPalette.primaryStrong : AppPalette.outlineSoft, lineWidth: 1)
                                    )
                                    .frame(maxWidth: 190, alignment: .leading)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 2)
                    }
                }

                HStack {
                    Spacer()
                    Button("追加") {
                        onApply(selectedTags)
                    }
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(selectedTags.isEmpty ? AppPalette.textMuted : AppPalette.primaryStrong)
                    .disabled(selectedTags.isEmpty)
                }
            }
            .padding(20)
        }
    }
}

private struct LocalTagManagementSheet: View {
    let localTags: [LocalTagSummary]
    let onRename: (LocalTagSummary) -> Void
    let onDelete: (LocalTagSummary) -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack {
            AppPalette.background.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("タグ管理")
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .foregroundStyle(AppPalette.textPrimary)
                    Spacer()
                    Button("閉じる", action: onClose)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(AppPalette.primaryStrong)
                }

                if localTags.isEmpty {
                    AppPanel {
                        Text("削除できるタグはまだありません")
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .foregroundStyle(AppPalette.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    ScrollView(showsIndicators: false) {
                        LocalTagManagementFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                            ForEach(localTags) { tag in
                                LocalTagManagementPill(
                                    tag: tag,
                                    onRename: onRename,
                                    onDelete: onDelete
                                )
                            }
                        }
                        .padding(.bottom, 12)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 22)
            .padding(.bottom, 24)
        }
    }
}

private struct LocalTagManagementFlowLayout: Layout {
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

private struct LocalTagManagementPill: View {
    @ObservedObject private var tints = TagTintPreferences.shared
    let tag: LocalTagSummary
    let onRename: (LocalTagSummary) -> Void
    let onDelete: (LocalTagSummary) -> Void

    var body: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(tag.name)
                    .font(.system(size: 21, weight: .heavy, design: .rounded))
                    .foregroundStyle(tints.tint(for: TagTintPreferences.localKey(tag.id)) == .standard ? AppPalette.textPrimary : Color(UIColor(hex: 0x283144)))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: 126, alignment: .leading)
                    .accessibilityAction(named: Text("タグ名と色を編集")) { onRename(tag) }

                Text("\(tag.activeURLCount)件")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(AppPalette.textSecondary)
                    .lineLimit(1)
            }

            Button(role: .destructive) {
                onDelete(tag)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 18, weight: .heavy))
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)
            .foregroundStyle(AppPalette.danger)
            .accessibilityLabel("削除")
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
        .padding(.vertical, 13)
        .background(tints.tint(for: TagTintPreferences.localKey(tag.id)).color ?? AppPalette.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(AppPalette.outline, lineWidth: 1.5)
        )
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onTapGesture(count: 2) {
            onRename(tag)
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}

private struct ManualInputSheet: View {
    @Environment(\.dismiss) private var dismiss

    @ObservedObject var model: URLSaverAppModel
    @State private var input = ""
    @State private var inputError: ShareSaveResult?
    @State private var inputErrorMessage: String?
    @State private var isSaving = false
    @State private var selectedLocalTagIDs: Set<Int64> = []
    @State private var tagQuery = ""
    @State private var isCreatingTag = false
    @State private var pendingTagImport: ManualTagImportPreview?
    @State private var isShowingCreateTagAlert = false
    @State private var newTagName = ""

    private var matchingLocalTags: [LocalTagSummary] {
        let query = tagQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return model.localTags }
        return model.localTags.filter { $0.name.localizedStandardContains(query) }
    }

    var body: some View {
        ScreenContainer {
            VStack(alignment: .leading, spacing: 16) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("URL / テキスト")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(inputError == nil && inputErrorMessage == nil ? AppPalette.textSecondary : AppPalette.danger)
                            .padding(.top, 8)

                        VStack(alignment: .leading, spacing: 10) {
                            TextField("", text: $input, prompt: Text("https://example.com または残したいメモ").foregroundStyle(AppPalette.textMuted))
                                .accessibilityLabel("URL / テキスト")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(AppPalette.textPrimary)
                                .tint(AppPalette.primaryStrong)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.default)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 14)
                                .background(AppPalette.background, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(inputError == nil && inputErrorMessage == nil ? AppPalette.outlineSoft : AppPalette.danger, lineWidth: 2)
                                )

                            if let inputErrorMessage {
                                Text(inputErrorMessage)
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundStyle(AppPalette.danger)
                            } else if let inputError {
                                Text(message(for: inputError))
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundStyle(AppPalette.danger)
                            }
                        }

                        Button("クリップボードを貼り付け") {
                            input = UIPasteboard.general.string ?? input
                            inputError = nil
                            inputErrorMessage = nil
                        }
                        .font(.system(size: 19, weight: .heavy))
                        .foregroundStyle(AppPalette.primaryStrong)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)

                        HStack {
                            Text("自作タグ")
                                .font(.system(size: 18, weight: .heavy))
                                .foregroundStyle(AppPalette.textPrimary)
                                .padding(.top, 8)
                            Spacer()
                            Text("\(selectedLocalTagIDs.count)件選択中")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(AppPalette.textSecondary)
                                .accessibilityIdentifier("manual_tag_selection_count")
                        }

                        if !model.localTags.isEmpty {
                            TextField("自作タグを検索", text: $tagQuery)
                                .accessibilityLabel("自作タグを検索")
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .padding(.horizontal, 14)
                                .frame(minHeight: 44)
                                .background(AppPalette.surfaceSoft, in: RoundedRectangle(cornerRadius: 12))
                                .accessibilityIdentifier("manual_tag_search")
                        }

                        if !selectedLocalTagIDs.isEmpty {
                            Text("選択済み: \(model.localTags.filter { selectedLocalTagIDs.contains($0.id) }.map(\.name).joined(separator: "、"))")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(AppPalette.textSecondary)
                                .lineLimit(2)
                                .accessibilityIdentifier("manual_selected_tags")
                        }

                        if model.localTags.isEmpty {
                            Text("タグがまだありません。必要なら作成してください")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundStyle(AppPalette.textSecondary)
                        } else if matchingLocalTags.isEmpty {
                            Text("一致する自作タグはありません")
                                .font(.system(size: 15))
                                .foregroundStyle(AppPalette.textSecondary)
                        } else {
                            LocalTagManagementFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                                ForEach(matchingLocalTags) { tag in
                                    FilterChipButton(
                                        label: tag.name,
                                        selected: selectedLocalTagIDs.contains(tag.id)
                                    ) {
                                        if selectedLocalTagIDs.contains(tag.id) {
                                            selectedLocalTagIDs.remove(tag.id)
                                        } else {
                                            selectedLocalTagIDs.insert(tag.id)
                                        }
                                    }
                                    .accessibilityIdentifier("manual_tag_\(tag.id)")
                                    .disabled(isSaving)
                                }
                            }
                            .padding(.vertical, 2)
                        }

                        Button("タグを追加する") {
                            isShowingCreateTagAlert = true
                        }
                        .font(.system(size: 17, weight: .heavy, design: .rounded))
                        .foregroundStyle(AppPalette.primaryStrong)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(
                            AppPalette.surfaceSoft,
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(AppPalette.outlineSoft, lineWidth: 1)
                        }
                        .accessibilityLabel("タグを追加する")
                        .disabled(isSaving)
                    }
                }
                .scrollDismissesKeyboard(.interactively)
                .disabled(isSaving || isCreatingTag)

                AppActionButton(
                    tone: .primary,
                    enabled: !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isSaving && !isCreatingTag
                ) {
                    guard !isSaving && !isCreatingTag else { return }
                    isSaving = true
                    let submittedInput = input
                    let submittedTagIDs = selectedLocalTagIDs
                    Task {
                        let outcome = await model.prepareManualSave(input: submittedInput, localTagIDs: submittedTagIDs)
                        isSaving = false
                        switch outcome {
                        case .inputError(let error):
                            inputError = error
                            inputErrorMessage = nil
                        case .tagImportError(let message):
                            inputError = nil
                            inputErrorMessage = message
                        case .tagImportConfirmation(let preview):
                            inputError = nil
                            inputErrorMessage = nil
                            pendingTagImport = preview
                        case .saved(let saveResult):
                            if saveResult.result == .saveFailed {
                                inputError = .saveFailed
                                inputErrorMessage = "保存できませんでした。入力内容は保持されています。もう一度お試しください。"
                            } else {
                                dismiss()
                                Task {
                                    try? await Task.sleep(nanoseconds: 350_000_000)
                                    await model.finishPreparedManualSave(saveResult)
                                }
                            }
                        case .completed:
                            dismiss()
                        }
                    }
                } label: {
                    if isSaving {
                        ProgressView().tint(AppPalette.textPrimary)
                    } else if inputError == .saveFailed {
                        Text("再試行")
                    } else {
                        Text("保存")
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 22)
            .onChange(of: input) { _, _ in
                inputError = nil
                inputErrorMessage = nil
            }
        }
        .interactiveDismissDisabled(isSaving || isCreatingTag)
        .alert("タグを作成", isPresented: $isShowingCreateTagAlert) {
            TextField("タグ名", text: $newTagName)
            Button("作成") {
                guard !isCreatingTag else { return }
                let name = newTagName
                newTagName = ""
                isCreatingTag = true
                Task {
                    if let tag = await model.createLocalTag(name: name) {
                        selectedLocalTagIDs.insert(tag.id)
                        tagQuery = ""
                    }
                    isCreatingTag = false
                }
            }
            Button("キャンセル", role: .cancel) {
                newTagName = ""
            }
        } message: {
            Text("保存時に選べる通常タグを作成します。")
        }
        .sheet(item: $pendingTagImport) { preview in
            ManualTagImportConfirmationSheet(
                preview: preview,
                onImport: { beginManualTagImport(preview) },
                onCancel: { pendingTagImport = nil }
            )
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(32)
        }
    }

    private func beginManualTagImport(_ preview: ManualTagImportPreview) {
        pendingTagImport = nil
        isSaving = true
        Task {
            let imported = await model.confirmManualTagImport(preview)
            isSaving = false
            if imported {
                dismiss()
            } else {
                inputErrorMessage = "タグデータを読み込めませんでした"
            }
        }
    }

    private func message(for result: ShareSaveResult) -> String {
        switch result {
        case .inputTooLarge:
            return "入力が長すぎます。256KB以内のURLまたはテキストにしてください"
        case .invalidURL:
            return "URL形式が正しくありません。https:// から始まるURLを入力してください"
        case .noURLFound:
            return "入力内にURLが見つかりませんでした。URLをそのまま貼り付けてください"
        case .personalURLLimitReached:
            return "現在のプランの保存上限に達しました。不要なURLを整理してから追加してください"
        default:
            return "保存できませんでした"
        }
    }
}

private struct ManualTagImportConfirmationSheet: View {
    let preview: ManualTagImportPreview
    let onImport: () -> Void
    let onCancel: () -> Void

    @State private var isWorking = false

    var body: some View {
        ScreenContainer {
            VStack(alignment: .leading, spacing: 16) {
                Capsule()
                    .fill(AppPalette.outlineSoft)
                    .frame(width: 72, height: 8)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)

                Text("自作タグデータを取り込む")
                    .font(.system(size: 25, weight: .heavy, design: .rounded))
                    .foregroundStyle(AppPalette.textPrimary)

                Text("取り込む内容を確認してください")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(AppPalette.textSecondary)

                AppPanel {
                    HStack {
                        Text("タグ名")
                            .foregroundStyle(AppPalette.textSecondary)
                        Spacer()
                        Text(preview.tagName)
                            .fontWeight(.bold)
                            .foregroundStyle(AppPalette.textPrimary)
                            .lineLimit(1)
                    }

                    HStack {
                        Text("有効URL")
                            .foregroundStyle(AppPalette.textSecondary)
                        Spacer()
                        Text("\(preview.validURLCount)件")
                            .fontWeight(.bold)
                            .foregroundStyle(AppPalette.textPrimary)
                    }
                }

                AppPanel(strong: true) {
                    Text("タイトル・メモ・共有タグ情報は取り込みません。URLと自作タグ名だけを取り込みます。")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                HStack(spacing: 12) {
                    Button("キャンセル", role: .cancel, action: onCancel)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(AppPalette.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(AppPalette.surface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 26, style: .continuous)
                                .stroke(AppPalette.outline, lineWidth: 1.5)
                        )
                        .accessibilityIdentifier("manual-tag-import-cancel")

                    AppActionButton(tone: .primary, enabled: !isWorking) {
                        isWorking = true
                        onImport()
                    } label: {
                        if isWorking {
                            ProgressView().tint(AppPalette.textPrimary)
                        } else {
                            Text("取り込む")
                        }
                    }
                    .accessibilityIdentifier("manual-tag-import-confirm")
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 22)
        }
        .accessibilityIdentifier("manual-tag-import-confirmation")
    }
}

private struct NotificationBanner: View {
    let notification: AppNotification
    let onAction: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Text(notification.message)
                    .font(.system(.body).weight(.semibold))
                    .foregroundStyle(Color.white.opacity(0.92))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(.caption).weight(.bold))
                        .foregroundStyle(Color.white.opacity(0.75))
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("閉じる")
            }

            if let actionLabel = notification.actionLabel {
                Button(actionLabel, action: onAction)
                    .font(.system(.body).weight(.heavy))
                    .foregroundStyle(AppPalette.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(AppPalette.panelStrong, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(AppPalette.outline, lineWidth: 1.5)
        )
        .shadow(color: Color.black.opacity(0.08), radius: 14, y: 10)
    }
}
