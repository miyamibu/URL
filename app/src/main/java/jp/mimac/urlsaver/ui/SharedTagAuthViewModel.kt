package jp.mimac.urlsaver.ui

import android.app.Activity
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import jp.mimac.urlsaver.BuildConfig
import jp.mimac.urlsaver.billing.BillingPurchaseResult
import jp.mimac.urlsaver.billing.GooglePlayBillingService
import jp.mimac.urlsaver.data.ChatGptPersonalLinkSyncRepository
import jp.mimac.urlsaver.data.ChatGptPersonalLinkSyncSettings
import jp.mimac.urlsaver.data.ChatGptSyncResult
import jp.mimac.urlsaver.data.ChatGptSyncEligibilitySnapshot
import jp.mimac.urlsaver.data.ContactSupportClient
import jp.mimac.urlsaver.data.ContactSupportRequest
import jp.mimac.urlsaver.data.ContactSupportResult
import jp.mimac.urlsaver.data.EntitlementGrantRepository
import jp.mimac.urlsaver.data.LocalAccountCleanupStore
import jp.mimac.urlsaver.data.NoopLocalAccountCleanupStore
import jp.mimac.urlsaver.data.PendingInviteRecord
import jp.mimac.urlsaver.data.PendingInviteStore
import jp.mimac.urlsaver.data.PromoCodeRedemptionResult
import jp.mimac.urlsaver.data.SharedTagAuthSessionProvider
import jp.mimac.urlsaver.data.SharedTagAuthSession
import jp.mimac.urlsaver.data.TagRepository
import jp.mimac.urlsaver.data.UserProfileStore
import jp.mimac.urlsaver.domain.BillingPeriod
import jp.mimac.urlsaver.domain.DeviceDiagnosticsInfo
import jp.mimac.urlsaver.domain.DiagnosticsReportRules
import jp.mimac.urlsaver.domain.FeatureEntitlements
import jp.mimac.urlsaver.domain.PlanType
import jp.mimac.urlsaver.domain.SharedTagAccountDeletionResult
import jp.mimac.urlsaver.domain.SharedTagAuthResult
import jp.mimac.urlsaver.domain.SharedTagCloudState
import jp.mimac.urlsaver.domain.LinkedIdentityProviderRefreshResult
import jp.mimac.urlsaver.domain.LinkedIdentityProviderState
import jp.mimac.urlsaver.domain.LinkedIdentityProvidersSnapshot
import jp.mimac.urlsaver.domain.SharedTagInviteAcceptanceResult
import jp.mimac.urlsaver.domain.UsageSummary
import jp.mimac.urlsaver.domain.UserProfile
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import java.util.Base64
import java.util.UUID
import java.util.concurrent.atomic.AtomicLong

class SharedTagAuthViewModel(
    private val tagRepository: TagRepository,
    private val userProfileStore: UserProfileStore,
    private val entitlementGrantRepository: EntitlementGrantRepository,
    private val googlePlayBillingService: GooglePlayBillingService? = null,
    private val chatGptPersonalLinkSyncRepository: ChatGptPersonalLinkSyncRepository? = null,
    private val contactSupportClient: ContactSupportClient = object : ContactSupportClient {
        override suspend fun send(request: ContactSupportRequest): ContactSupportResult {
            return ContactSupportResult.Failure("問い合わせ送信先が設定されていません")
        }
    },
    private val authSessionProvider: SharedTagAuthSessionProvider? = null,
    private val pendingInviteStore: PendingInviteStore? = null,
    localAccountCleanupStore: LocalAccountCleanupStore = NoopLocalAccountCleanupStore,
    private val crashLogProvider: Flow<List<String>> = flowOf(emptyList()),
    private val deviceInfoProvider: () -> DeviceDiagnosticsInfo = { DeviceDiagnosticsInfo() },
) : ViewModel() {

    private var lastBillingRefreshUserId: String? = null
    private val linkedIdentityRefreshRevision = AtomicLong(0L)
    private val _authSessionRevision = MutableStateFlow(0L)
    val authSessionRevision: StateFlow<Long> = _authSessionRevision.asStateFlow()
    private val initialAuthSession = authSessionProvider?.session?.value
    private val _linkedIdentityProviders = MutableStateFlow(
        linkedIdentityProviderState(
            initialAuthSession,
            initialAuthSession?.authUserId?.let { authUserId ->
                authSessionProvider?.linkedIdentityProvidersSnapshotFor(authUserId)
            },
        ),
    )
    val linkedIdentityProviders: StateFlow<LinkedIdentityProviderState> = _linkedIdentityProviders.asStateFlow()
    private val _entitlements = MutableStateFlow(tagRepository.featureEntitlements())
    val entitlements: StateFlow<FeatureEntitlements> = _entitlements.asStateFlow()

    init {
        val sessionProvider = authSessionProvider
        val billingService = googlePlayBillingService
        if (sessionProvider != null) {
            var lastIdentitySession = sessionProvider.session.value
            viewModelScope.launch {
                sessionProvider.session.collect { session ->
                    if (session?.authUserId != lastIdentitySession?.authUserId ||
                        session?.accessToken != lastIdentitySession?.accessToken
                    ) {
                        _authSessionRevision.value += 1L
                        linkedIdentityRefreshRevision.incrementAndGet()
                        _linkedIdentityProviders.value = linkedIdentityProviderState(
                            session,
                            session?.authUserId?.let(sessionProvider::linkedIdentityProvidersSnapshotFor),
                        )
                    }
                    lastIdentitySession = session
                    val userId = session?.authUserId
                    _entitlements.value = tagRepository.featureEntitlements()
                    if (userId == null) {
                        lastBillingRefreshUserId = null
                    } else {
                        entitlementGrantRepository.refreshForCurrentSession()
                        if (sessionProvider.session.value?.authUserId == userId) {
                            _entitlements.value = tagRepository.featureEntitlements()
                        }
                        if (billingService != null && lastBillingRefreshUserId != userId) {
                            val refreshed = runCatching { billingService.processCurrentPurchases() }.isSuccess
                            if (refreshed) lastBillingRefreshUserId = userId
                        }
                    }
                }
            }
        }
    }

    val cloudState: StateFlow<SharedTagCloudState> = tagRepository.cloudState
        .stateIn(
            viewModelScope,
            SharingStarted.WhileSubscribed(5_000),
            SharedTagCloudState(isConfigured = false, isSignedIn = false),
        )
    val profile: StateFlow<UserProfile> = userProfileStore.observeProfile()
        .stateIn(
            viewModelScope,
            SharingStarted.WhileSubscribed(5_000),
            UserProfile(),
        )
    val usageSummary: StateFlow<UsageSummary> = tagRepository.observeUsageSummary()
        .stateIn(
            viewModelScope,
            SharingStarted.WhileSubscribed(5_000),
            UsageSummary(
                personalUrlCount = 0,
                normalTagCount = 0,
                sharedTagCount = 0,
                sharedTagUsages = emptyList(),
            ),
        )
    val chatGptSyncSettings: StateFlow<ChatGptPersonalLinkSyncSettings> =
        (chatGptPersonalLinkSyncRepository?.settings ?: flowOf(ChatGptPersonalLinkSyncSettings()))
            .stateIn(
                viewModelScope,
                SharingStarted.WhileSubscribed(5_000),
                ChatGptPersonalLinkSyncSettings(),
            )
    private val _chatGptSyncEligibility = MutableStateFlow(ChatGptSyncEligibilitySnapshot(
        eligibleEntries = emptyList(),
        excludedCount = 0,
        exclusionsByReason = emptyMap(),
    ))
    val chatGptSyncEligibility: StateFlow<ChatGptSyncEligibilitySnapshot> = _chatGptSyncEligibility
    val isChatGptSyncOperationEnabled: Boolean
        get() = chatGptPersonalLinkSyncRepository?.isOperationEnabled == true
    private val _pendingInvite = MutableStateFlow(pendingInviteStore?.load())
    val pendingInvite: StateFlow<PendingInviteRecord?> = _pendingInvite
    val localAccountCleanupPending: StateFlow<SharedTagAccountDeletionResult.LocalCleanupRequired?> =
        localAccountCleanupStore.pending
            .map { marker ->
                marker?.let {
                    SharedTagAccountDeletionResult.LocalCleanupRequired(
                        aiDataPending = it.aiDataPending,
                        sessionPending = it.sessionPending,
                        syncWorkCancellationPending = it.syncWorkCancellationPending,
                        sharedDataCleanupPending = it.sharedDataCleanupPending,
                        pendingInviteCleanupPending = it.pendingInviteCleanupPending,
                        entitlementCleanupPending = it.entitlementCleanupPending,
                        personalLinkSettingsCleanupPending = it.personalLinkSettingsCleanupPending,
                    )
                }
            }
            .stateIn(
                viewModelScope,
                SharingStarted.WhileSubscribed(5_000),
                localAccountCleanupStore.pending.value?.let {
                    SharedTagAccountDeletionResult.LocalCleanupRequired(
                        aiDataPending = it.aiDataPending,
                        sessionPending = it.sessionPending,
                        syncWorkCancellationPending = it.syncWorkCancellationPending,
                        sharedDataCleanupPending = it.sharedDataCleanupPending,
                        pendingInviteCleanupPending = it.pendingInviteCleanupPending,
                        entitlementCleanupPending = it.entitlementCleanupPending,
                        personalLinkSettingsCleanupPending = it.personalLinkSettingsCleanupPending,
                    )
                },
            )

    init {
        refreshChatGptSyncEligibility()
    }

    suspend fun signIn(email: String, password: String): SharedTagAuthResult {
        val result = tagRepository.signIn(email, password)
        if (result is SharedTagAuthResult.Success) {
            refreshPendingInvite()
            refreshEntitlementsForCurrentSession()
        }
        return result
    }

    suspend fun signUp(email: String, password: String): SharedTagAuthResult {
        val result = tagRepository.signUp(email, password)
        if (result is SharedTagAuthResult.Success) {
            refreshPendingInvite()
            refreshEntitlementsForCurrentSession()
        }
        return result
    }

    suspend fun resendEmailConfirmation(email: String): SharedTagAuthResult {
        return tagRepository.resendEmailConfirmation(email)
    }

    suspend fun sendPasswordRecovery(email: String): SharedTagAuthResult {
        return tagRepository.sendPasswordRecovery(email)
    }

    fun googleOAuthUrl(): String? {
        return tagRepository.googleOAuthUrl()
    }

    fun appleOAuthUrl(): String? {
        return tagRepository.appleOAuthUrl()
    }

    suspend fun googleIdentityLinkUrl(): Result<String> = tagRepository.googleIdentityLinkUrl()

    suspend fun appleIdentityLinkUrl(): Result<String> = tagRepository.appleIdentityLinkUrl()

    suspend fun cancelIdentityLink() = tagRepository.cancelIdentityLink()

    suspend fun refreshLinkedIdentityProviders() {
        val sessionProvider = authSessionProvider
        val session = sessionProvider?.session?.value
        if (session == null) {
            linkedIdentityRefreshRevision.incrementAndGet()
            _linkedIdentityProviders.value = linkedIdentityProviderState(null)
            return
        }
        val lastConfirmed = sessionProvider.linkedIdentityProvidersSnapshotFor(session.authUserId)
            ?: session.linkedIdentityProvidersSnapshot?.takeIf { it.authUserId == session.authUserId }
        val requestRevision = linkedIdentityRefreshRevision.incrementAndGet()
        _linkedIdentityProviders.value = LinkedIdentityProviderState.Loading(
            authUserId = session.authUserId,
            lastConfirmed = lastConfirmed,
        )
        val result = tagRepository.refreshLinkedIdentityProviders()
        if (linkedIdentityRefreshRevision.get() != requestRevision) return

        val currentSession = sessionProvider.session.value
        if (currentSession?.authUserId != session.authUserId ||
            currentSession.accessToken != session.accessToken
        ) {
            linkedIdentityRefreshRevision.incrementAndGet()
            _linkedIdentityProviders.value = linkedIdentityProviderState(
                currentSession,
                currentSession?.authUserId?.let(sessionProvider::linkedIdentityProvidersSnapshotFor),
            )
            return
        }
        _linkedIdentityProviders.value = when (result) {
            is LinkedIdentityProviderRefreshResult.Verified -> {
                if (result.snapshot.authUserId == session.authUserId) {
                    LinkedIdentityProviderState.Verified(result.snapshot)
                } else {
                    LinkedIdentityProviderState.Error(
                        authUserId = session.authUserId,
                        reason = jp.mimac.urlsaver.domain.LinkedIdentityProviderRefreshFailure.SESSION_CHANGED,
                        lastConfirmed = sessionProvider.linkedIdentityProvidersSnapshotFor(session.authUserId)
                            ?: currentSession.linkedIdentityProvidersSnapshot?.takeIf { it.authUserId == session.authUserId },
                    )
                }
            }
            is LinkedIdentityProviderRefreshResult.Failed -> LinkedIdentityProviderState.Error(
                authUserId = session.authUserId,
                reason = result.reason,
                lastConfirmed = sessionProvider.linkedIdentityProvidersSnapshotFor(session.authUserId)
                    ?: currentSession.linkedIdentityProvidersSnapshot?.takeIf { it.authUserId == session.authUserId },
            )
        }
    }

    suspend fun signOut() {
        tagRepository.signOut()
        _entitlements.value = tagRepository.featureEntitlements()
    }

    fun refreshPendingInvite() {
        _pendingInvite.value = pendingInviteStore?.load()
    }

    fun clearPendingInvite() {
        pendingInviteStore?.clear()
        _pendingInvite.value = null
    }

    suspend fun acceptPendingInvite(): SharedTagInviteAcceptanceResult {
        val record = pendingInviteStore?.load() ?: return SharedTagInviteAcceptanceResult.InvalidInvite
        val result = tagRepository.acceptInvite(record.inviteToken)
        if (result is SharedTagInviteAcceptanceResult.Success ||
            result == SharedTagInviteAcceptanceResult.InvalidInvite
        ) {
            clearPendingInvite()
        } else {
            refreshPendingInvite()
        }
        return result
    }

    suspend fun deleteAccount(): SharedTagAccountDeletionResult {
        return tagRepository.deleteAccount().also {
            _entitlements.value = tagRepository.featureEntitlements()
        }
    }

    suspend fun retryLocalAccountCleanup(): SharedTagAccountDeletionResult {
        return tagRepository.retryLocalAccountCleanup().also {
            _entitlements.value = tagRepository.featureEntitlements()
        }
    }

    suspend fun saveDisplayName(displayName: String) {
        userProfileStore.saveDisplayName(displayName)
        tagRepository.syncSharedProfileDisplayName(displayName)
    }

    suspend fun saveProfile(displayName: String, avatarBase64: String?) {
        userProfileStore.saveDisplayName(displayName)
        userProfileStore.saveAvatarBase64(avatarBase64)
        tagRepository.syncSharedProfileDisplayName(displayName)
    }

    suspend fun saveAvatarBytes(bytes: ByteArray?) {
        userProfileStore.saveAvatarBase64(
            bytes?.let { Base64.getEncoder().encodeToString(it) },
        )
    }

    fun canApplyPromoCode(code: String): Boolean = code.trim().isNotEmpty()

    suspend fun redeemPromoCode(code: String): PromoCodeApplyResult {
        return when (val result = entitlementGrantRepository.redeemPromoCode(code)) {
            is PromoCodeRedemptionResult.Success -> {
                _entitlements.value = tagRepository.featureEntitlements()
                PromoCodeApplyResult.Success
            }
            PromoCodeRedemptionResult.InvalidCode -> PromoCodeApplyResult.InvalidCode
            PromoCodeRedemptionResult.AuthRequired -> PromoCodeApplyResult.AuthRequired
            is PromoCodeRedemptionResult.Failure -> PromoCodeApplyResult.Failure(result.message)
        }
    }

    private suspend fun refreshEntitlementsForCurrentSession() {
        val expectedAuthUserId = authSessionProvider?.session?.value?.authUserId
        _entitlements.value = tagRepository.featureEntitlements()
        entitlementGrantRepository.refreshForCurrentSession()
        if (authSessionProvider == null || authSessionProvider.session.value?.authUserId == expectedAuthUserId) {
            _entitlements.value = tagRepository.featureEntitlements()
        }
    }

    suspend fun restorePaidCourses(): Result<Unit> = runCatching {
        val billing = requireNotNull(googlePlayBillingService) { "購入の復元はこのビルドで利用できません" }
        billing.processCurrentPurchases()
        refreshEntitlementsForCurrentSession()
    }

    suspend fun purchasePaidCourse(
        activity: Activity,
        planType: PlanType,
        billingPeriod: BillingPeriod,
    ): PaidCoursePurchaseUiResult {
        val billingService = googlePlayBillingService ?: return PaidCoursePurchaseUiResult.Unavailable
        return when (val result = billingService.launchPurchase(activity, planType, billingPeriod)) {
            BillingPurchaseResult.Started -> PaidCoursePurchaseUiResult.Started
            BillingPurchaseResult.AuthRequired -> PaidCoursePurchaseUiResult.AuthRequired
            BillingPurchaseResult.ProductUnavailable -> PaidCoursePurchaseUiResult.ProductUnavailable
            is BillingPurchaseResult.Failure -> PaidCoursePurchaseUiResult.Failure(result.message)
        }
    }

    suspend fun setChatGptPersonalLinkSync(
        enabled: Boolean,
        contentFetchEnabled: Boolean,
    ): ChatGptSyncResult {
        val repository = chatGptPersonalLinkSyncRepository
            ?: return ChatGptSyncResult.Failure("ChatGPT連携はこのビルドで利用できません")
        return repository.setEnabled(enabled, contentFetchEnabled)
    }

    fun refreshChatGptSyncEligibility() {
        val repository = chatGptPersonalLinkSyncRepository ?: return
        viewModelScope.launch {
            _chatGptSyncEligibility.value = runCatching {
                repository.eligibilitySnapshot()
            }.getOrDefault(_chatGptSyncEligibility.value)
        }
    }

    suspend fun syncChatGptPersonalLinksNow(): ChatGptSyncResult {
        val repository = chatGptPersonalLinkSyncRepository
            ?: return ChatGptSyncResult.GateOff
        return repository.syncNow()
    }

    suspend fun sendContactSupport(
        email: String,
        name: String,
        body: String,
        idempotencyKey: String = UUID.randomUUID().toString(),
    ): ContactSupportUiResult {
        val trimmedEmail = email.trim()
        val trimmedName = name.trim()
        val trimmedBody = body.trim()
        if (trimmedEmail.isBlank() || trimmedName.isBlank() || trimmedBody.isBlank()) {
            return ContactSupportUiResult.Failure("メールアドレス、氏名、問い合わせ内容を入力してください。")
        }
        val state = cloudState.value
        val result = contactSupportClient.send(
            ContactSupportRequest(
                email = trimmedEmail,
                name = trimmedName,
                message = trimmedBody,
                platform = "android",
                appVersion = BuildConfig.VERSION_NAME,
                buildType = if (BuildConfig.DEBUG) "debug" else "release",
                isSignedIn = state.isSignedIn,
                authUserId = authSessionProvider?.session?.value?.authUserId,
                idempotencyKey = idempotencyKey,
            ),
        )
        return when (result) {
            is ContactSupportResult.Success -> ContactSupportUiResult.Success
            is ContactSupportResult.Failure -> ContactSupportUiResult.Failure(result.message)
        }
    }

    /**
     * 項目D: 診断情報の本文を作る。ユーザーが確認してコピーする用途。
     * 個人データ（保存URL・メモ等）は含めない（DiagnosticsReportRules が保証）。
     * 自動送信はしない。
     */
    val diagnosticReport: StateFlow<String> = combine(
        crashLogProvider,
        flowOf(deviceInfoProvider()),
    ) { crashLogLines, device ->
        DiagnosticsReportRules.diagnosticReportBody(
            appName = "りんばむ",
            appVersion = BuildConfig.VERSION_NAME,
            osName = device.osName ?: "Android",
            osVersion = device.osVersion.orEmpty(),
            deviceModel = device.deviceModel.orEmpty(),
            localeTag = device.localeTag,
            crashLogLines = crashLogLines,
            generatedAtEpochMillis = System.currentTimeMillis(),
        )
    }.stateIn(
        viewModelScope,
        SharingStarted.WhileSubscribed(5_000),
        initialValue = "",
    )
}

private fun linkedIdentityProviderState(
    session: SharedTagAuthSession?,
    storedSnapshot: LinkedIdentityProvidersSnapshot? = null,
): LinkedIdentityProviderState {
    if (session == null) return LinkedIdentityProviderState.Unknown(authUserId = null)
    val snapshot = storedSnapshot
        ?.takeIf { it.authUserId == session.authUserId }
        ?: session.linkedIdentityProvidersSnapshot
        ?.takeIf { it.authUserId == session.authUserId }
    return if (snapshot == null) {
        LinkedIdentityProviderState.Unknown(authUserId = session.authUserId)
    } else {
        LinkedIdentityProviderState.LastConfirmed(snapshot)
    }
}

sealed interface PromoCodeApplyResult {
    data object Success : PromoCodeApplyResult
    data object InvalidCode : PromoCodeApplyResult
    data object AuthRequired : PromoCodeApplyResult
    data class Failure(val message: String) : PromoCodeApplyResult
}

sealed interface PaidCoursePurchaseUiResult {
    data object Started : PaidCoursePurchaseUiResult
    data object AuthRequired : PaidCoursePurchaseUiResult
    data object ProductUnavailable : PaidCoursePurchaseUiResult
    data object Unavailable : PaidCoursePurchaseUiResult
    data class Failure(val message: String) : PaidCoursePurchaseUiResult
}

sealed interface ContactSupportUiResult {
    data object Success : ContactSupportUiResult
    data class Failure(val message: String) : ContactSupportUiResult
}
