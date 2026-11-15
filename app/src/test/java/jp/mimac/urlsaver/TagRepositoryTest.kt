package jp.mimac.urlsaver

import android.content.Intent
import android.content.Context
import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import jp.mimac.urlsaver.data.AppDatabase
import jp.mimac.urlsaver.data.AccountDeletionRemoteStatus
import jp.mimac.urlsaver.data.AccountDeletionRequestGrant
import jp.mimac.urlsaver.data.AccountDeletionRequestRecord
import jp.mimac.urlsaver.data.AccountDeletionRequestStore
import jp.mimac.urlsaver.data.AccountOperationFence
import jp.mimac.urlsaver.data.AiLocalDataClearer
import jp.mimac.urlsaver.data.AccountLinkedLocalDataCleaner
import jp.mimac.urlsaver.data.AiDraftEntity
import jp.mimac.urlsaver.data.AiDiffProposalEntity
import jp.mimac.urlsaver.data.AiReceiptEntity
import jp.mimac.urlsaver.data.AiTransparencyRepository
import jp.mimac.urlsaver.data.DefaultTagRepository
import jp.mimac.urlsaver.data.DefaultUsageSummaryDataSource
import jp.mimac.urlsaver.data.LocalAccountCleanupMarker
import jp.mimac.urlsaver.data.LocalAccountCleanupStore
import jp.mimac.urlsaver.data.MetadataUpdate
import jp.mimac.urlsaver.data.MetadataScheduler
import jp.mimac.urlsaver.data.SaveMemoResult
import jp.mimac.urlsaver.data.SaveTitleResult
import jp.mimac.urlsaver.data.SharedTagAuthRemoteDataSource
import jp.mimac.urlsaver.data.SharedTagAuthRemoteResult
import jp.mimac.urlsaver.data.SharedTagAuthSession
import jp.mimac.urlsaver.data.SharedTagAuthSessionProvider
import jp.mimac.urlsaver.data.SharedTagSyncCoordinator
import jp.mimac.urlsaver.data.SharedTagMemberEntity
import jp.mimac.urlsaver.data.SharedTagNotificationCleaner
import jp.mimac.urlsaver.data.SharedTagSyncRemoteConfig
import jp.mimac.urlsaver.data.SharedTagGroupEntity
import jp.mimac.urlsaver.data.SharedTagSyncRemoteDataSource
import jp.mimac.urlsaver.data.SharedTagSyncScheduler
import jp.mimac.urlsaver.data.TagEntity
import jp.mimac.urlsaver.data.TagUrlCrossRef
import jp.mimac.urlsaver.data.UrlEntryEntity
import jp.mimac.urlsaver.data.UrlRepository
import jp.mimac.urlsaver.data.VideoAssetEntity
import jp.mimac.urlsaver.data.VideoDownloadEntity
import jp.mimac.urlsaver.data.VideoRepository
import jp.mimac.urlsaver.domain.AcceptSharedTagInviteResponse
import jp.mimac.urlsaver.domain.ApplySharedTagOpsResponse
import jp.mimac.urlsaver.domain.ContentContext
import jp.mimac.urlsaver.domain.CreateTagResult
import jp.mimac.urlsaver.domain.CreateSharedTagInviteResponse
import jp.mimac.urlsaver.domain.DefaultEntitlementResolver
import jp.mimac.urlsaver.domain.LaunchStandardPlan
import jp.mimac.urlsaver.domain.PreviewSharedTagInviteResponse
import jp.mimac.urlsaver.domain.MetadataState
import jp.mimac.urlsaver.domain.PullSharedTagSnapshotResponse
import jp.mimac.urlsaver.domain.RemoteSharedTagGroupInviteStatus
import jp.mimac.urlsaver.domain.RecordState
import jp.mimac.urlsaver.domain.SharedTagGroupInviteListingResult
import jp.mimac.urlsaver.domain.SharedTagGroupInviteStatus
import jp.mimac.urlsaver.domain.SharedTagMemberRole
import jp.mimac.urlsaver.domain.SharedTagMemberStatus
import jp.mimac.urlsaver.domain.SharedTagInviteCreationResult
import jp.mimac.urlsaver.domain.SharedTagSyncOperationType
import jp.mimac.urlsaver.domain.SharedTagSyncOperation
import jp.mimac.urlsaver.domain.SharedTagScope
import jp.mimac.urlsaver.domain.SharedTagSyncStatus
import jp.mimac.urlsaver.domain.ServiceType
import jp.mimac.urlsaver.domain.TagSharePayload
import jp.mimac.urlsaver.domain.TagShareUrl
import jp.mimac.urlsaver.domain.TransferSharedTagOwnershipResponse
import jp.mimac.urlsaver.domain.AssignTagResult
import jp.mimac.urlsaver.domain.SharedTagAuthResult
import jp.mimac.urlsaver.domain.SharedTagAccountDeletionResult
import jp.mimac.urlsaver.domain.LinkedIdentityProvider
import jp.mimac.urlsaver.domain.LinkedIdentityProviderRefreshFailure
import jp.mimac.urlsaver.domain.LinkedIdentityProviderRefreshResult
import jp.mimac.urlsaver.domain.LinkedIdentityProvidersSnapshot
import jp.mimac.urlsaver.domain.SaveResult
import jp.mimac.urlsaver.domain.ShareSaveResult
import jp.mimac.urlsaver.ui.CreateAndAssignTagResult
import jp.mimac.urlsaver.ui.DetailViewModel
import jp.mimac.urlsaver.ui.SaveMemoUiResult
import jp.mimac.urlsaver.ui.SaveTitleUiResult
import jp.mimac.urlsaver.util.AppClock
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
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
import org.robolectric.annotation.Config
import java.io.IOException

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class TagRepositoryTest {

    private lateinit var db: AppDatabase
    private lateinit var repository: DefaultTagRepository
    private lateinit var authProvider: FakeAuthSessionProvider
    private lateinit var syncScheduler: FakeSyncScheduler
    private lateinit var syncRemote: FakeRemoteDataSource
    private lateinit var authRemote: FakeAuthRemoteDataSource
    private lateinit var remote: FakeRemoteDataSource
    private lateinit var aiTransparencyRepository: AiTransparencyRepository
    private lateinit var aiLocalDataClearer: CountingAiLocalDataClearer
    private lateinit var localAccountCleanupStore: InMemoryLocalAccountCleanupStore
    private lateinit var notificationCleaner: CountingNotificationCleaner
    private val deletionRequestStore = InMemoryAccountDeletionRequestStore()
    private lateinit var accountLinkedLocalDataCleaner: CountingAccountLinkedLocalDataCleaner
    private val scheduler = FakeScheduler()
    private val clock = FakeClock(1_000L)

    @Before
    fun setUp() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        db = Room.inMemoryDatabaseBuilder(context, AppDatabase::class.java)
            .allowMainThreadQueries()
            .build()
        authProvider = FakeAuthSessionProvider()
        syncScheduler = FakeSyncScheduler()
        remote = FakeRemoteDataSource()
        syncRemote = FakeRemoteDataSource()
        authRemote = FakeAuthRemoteDataSource()
        localAccountCleanupStore = InMemoryLocalAccountCleanupStore()
        notificationCleaner = CountingNotificationCleaner()
        accountLinkedLocalDataCleaner = CountingAccountLinkedLocalDataCleaner()
        aiTransparencyRepository = AiTransparencyRepository(
            database = db,
            aiTransparencyDao = db.aiTransparencyDao(),
            urlEntryDao = db.urlEntryDao(),
            tagDao = db.tagDao(),
            nowIso = { "2026-07-13T00:00:00Z" },
        )
        aiLocalDataClearer = CountingAiLocalDataClearer(aiTransparencyRepository)
        repository = DefaultTagRepository(
            database = db,
            tagDao = db.tagDao(),
            syncDao = db.sharedTagSyncDao(),
            urlEntryDao = db.urlEntryDao(),
            clock = clock,
            metadataScheduler = scheduler,
            authSessionProvider = authProvider,
            authRemoteDataSource = authRemote,
            syncScheduler = syncScheduler,
            syncCoordinator = SharedTagSyncCoordinator(
                database = db,
                tagDao = db.tagDao(),
                syncDao = db.sharedTagSyncDao(),
                urlEntryDao = db.urlEntryDao(),
                authSessionProvider = authProvider,
                remoteDataSource = syncRemote,
                clock = clock,
                metadataScheduler = scheduler,
            ),
            remoteDataSource = remote,
            remoteConfig = SharedTagSyncRemoteConfig(
                enabled = true,
                supabaseUrl = "https://example.supabase.co",
                anonKey = "anon",
            ),
            usageSummaryDataSource = DefaultUsageSummaryDataSource(
                urlEntryDao = db.urlEntryDao(),
                tagDao = db.tagDao(),
                authSessionProvider = authProvider,
                entitlementResolver = DefaultEntitlementResolver(
                    defaultEntitlements = LaunchStandardPlan.entitlements,
                ),
            ),
            aiLocalDataClearer = aiLocalDataClearer,
            sharedTagNotificationCleaner = notificationCleaner,
            accountLinkedLocalDataCleaner = accountLinkedLocalDataCleaner,
            localAccountCleanupStore = localAccountCleanupStore,
            accountDeletionRequestStore = deletionRequestStore,
        )
    }

    @After
    fun tearDown() {
        db.close()
    }

    @Test
    fun signOut_clearsSessionStopsUserSyncAndRemovesSharedTagNotifications() = runBlocking {
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = "logout-user",
                accessToken = "access",
                refreshToken = "refresh",
                userEmail = "logout@example.com",
            ),
        )

        repository.signOut()

        assertNull(authProvider.session.value)
        assertEquals(listOf("logout-user"), syncScheduler.cancelled)
        assertEquals(1, notificationCleaner.clearCallCount)
    }

    @Test
    fun createTag_validatesBlankTooLongDuplicateAndSuccess() = runBlocking {
        assertNull(repository.createTag("   "))
        assertNull(repository.createTag("a".repeat(51)))

        val createdId = repository.createTag(" shared ")
        assertNotNull(createdId)

        val duplicateId = repository.createTag("shared")
        assertNull(duplicateId)
    }

    @Test
    fun deleteAccount_successClearsLocalAiTransparencyData() = runBlocking {
        val ids = seedAiTransparencyData()
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = "delete-user-success",
                accessToken = "token",
            ),
        )

        val result = repository.deleteAccount()

        assertEquals(SharedTagAccountDeletionResult.Success, result)
        assertNull(db.aiTransparencyDao().findReceipt(ids.first))
        assertNull(db.aiTransparencyDao().findDraft(ids.second))
        assertNull(db.aiTransparencyDao().findDiffProposal(ids.third))
        assertNull(authProvider.session.value)
        assertEquals(1, remote.deleteAccountCallCount)
        assertEquals(1, aiLocalDataClearer.clearCallCount)
        assertEquals(1, authProvider.clearSessionCallCount)
        assertEquals(listOf("delete-user-success"), accountLinkedLocalDataCleaner.cancelledSyncUsers)
        assertEquals(listOf("delete-user-success"), accountLinkedLocalDataCleaner.clearedSharedDataUsers)
        assertEquals(0, accountLinkedLocalDataCleaner.pendingInviteClearCallCount)
        assertEquals(listOf("delete-user-success"), accountLinkedLocalDataCleaner.clearedEntitlementUsers)
        assertEquals(listOf("delete-user-success"), accountLinkedLocalDataCleaner.clearedPersonalLinkSettingsUsers)
        assertNull(localAccountCleanupStore.pending.value)
    }

    @Test
    fun deleteAccount_remoteFailureKeepsLocalAiTransparencyData() = runBlocking {
        val ids = seedAiTransparencyData()
        remote.deleteAccountFailure = IllegalStateException("remote delete failed")
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = "delete-user-failure",
                accessToken = "token",
            ),
        )

        val result = repository.deleteAccount()

        assertTrue(result is SharedTagAccountDeletionResult.Failure)
        assertNotNull(db.aiTransparencyDao().findReceipt(ids.first))
        assertNotNull(db.aiTransparencyDao().findDraft(ids.second))
        assertNotNull(db.aiTransparencyDao().findDiffProposal(ids.third))
        assertNotNull(authProvider.session.value)
        assertEquals(1, remote.deleteAccountCallCount)
        assertEquals(0, aiLocalDataClearer.clearCallCount)
        assertEquals(0, authProvider.clearSessionCallCount)
        assertTrue(accountLinkedLocalDataCleaner.cancelledSyncUsers.isEmpty())
        assertTrue(accountLinkedLocalDataCleaner.clearedSharedDataUsers.isEmpty())
        assertEquals(0, accountLinkedLocalDataCleaner.pendingInviteClearCallCount)
        assertTrue(accountLinkedLocalDataCleaner.clearedEntitlementUsers.isEmpty())
        assertTrue(accountLinkedLocalDataCleaner.clearedPersonalLinkSettingsUsers.isEmpty())
        assertNull(localAccountCleanupStore.pending.value)
    }

    @Test
    fun deleteAccount_aiCleanupFailure_stillAttemptsSessionClear() = runBlocking {
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = "delete-user-ai-failure",
                accessToken = "token",
            ),
        )
        aiLocalDataClearer.clearFailure = IllegalStateException("AI cleanup failed")

        val result = repository.deleteAccount()

        val pending = result as SharedTagAccountDeletionResult.LocalCleanupRequired
        assertTrue(pending.aiDataPending)
        assertFalse(pending.sessionPending)
        assertEquals(1, remote.deleteAccountCallCount)
        assertEquals(1, aiLocalDataClearer.clearCallCount)
        assertEquals(1, authProvider.clearSessionCallCount)
        assertNull(authProvider.session.value)
        assertEquals(
            LocalAccountCleanupMarker(
                aiDataPending = true,
                sessionPending = false,
                authUserId = "delete-user-ai-failure",
            ),
            localAccountCleanupStore.pending.value,
        )
    }

    @Test
    fun retryLocalAccountCleanup_retriesOnlyLocalCleanup() = runBlocking {
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = "delete-user-retry",
                accessToken = "token",
            ),
        )
        aiLocalDataClearer.clearFailure = IllegalStateException("AI cleanup failed")

        val firstResult = repository.deleteAccount()
        assertTrue(firstResult is SharedTagAccountDeletionResult.LocalCleanupRequired)

        aiLocalDataClearer.clearFailure = null
        val retryResult = repository.retryLocalAccountCleanup()

        assertEquals(SharedTagAccountDeletionResult.Success, retryResult)
        assertEquals(1, remote.deleteAccountCallCount)
        assertEquals(2, aiLocalDataClearer.clearCallCount)
        assertEquals(1, authProvider.clearSessionCallCount)
        assertNull(authProvider.session.value)
        assertNull(localAccountCleanupStore.pending.value)
    }

    @Test
    fun concurrentDeleteAndRetry_areSingleFlightAndNeverRepeatRemoteDelete() = runBlocking {
        val authUserId = "delete-user-single-flight"
        authProvider.updateSession(SharedTagAuthSession(authUserId, "token"))
        remote.deleteAccountStarted = CompletableDeferred()
        remote.allowDeleteAccount = CompletableDeferred()

        val deletion = async(Dispatchers.Default) { repository.deleteAccount() }
        requireNotNull(remote.deleteAccountStarted).await()
        val retry = async(Dispatchers.Default) { repository.retryLocalAccountCleanup() }

        remote.allowDeleteAccount?.complete(Unit)
        withTimeout(5_000) {
            assertEquals(SharedTagAccountDeletionResult.Success, deletion.await())
            assertEquals(SharedTagAccountDeletionResult.Success, retry.await())
        }
        assertEquals(1, remote.deleteAccountCallCount)
        assertNull(localAccountCleanupStore.pending.value)
    }

    @Test
    fun deleteAccount_sessionClearFailure_stillAttemptsAiCleanup() = runBlocking {
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = "delete-user-session-failure",
                accessToken = "token",
            ),
        )
        authProvider.sessionClearFailure = IllegalStateException("session cleanup failed")

        val result = repository.deleteAccount()

        val pending = result as SharedTagAccountDeletionResult.LocalCleanupRequired
        assertFalse(pending.aiDataPending)
        assertTrue(pending.sessionPending)
        assertEquals(1, remote.deleteAccountCallCount)
        assertEquals(1, aiLocalDataClearer.clearCallCount)
        assertEquals(1, authProvider.clearSessionCallCount)
        assertNotNull(authProvider.session.value)
        assertEquals(
            LocalAccountCleanupMarker(
                aiDataPending = false,
                sessionPending = true,
                syncWorkCancellationPending = true,
                sharedDataCleanupPending = true,
                entitlementCleanupPending = true,
                personalLinkSettingsCleanupPending = true,
                authUserId = "delete-user-session-failure",
            ),
            localAccountCleanupStore.pending.value,
        )
        assertTrue(accountLinkedLocalDataCleaner.cancelledSyncUsers.isEmpty())
    }

    @Test
    fun retryLocalAccountCleanup_succeedsWhenSessionIsAlreadyNull() = runBlocking {
        val result = repository.retryLocalAccountCleanup()

        assertEquals(SharedTagAccountDeletionResult.Success, result)
        assertEquals(0, remote.deleteAccountCallCount)
        assertEquals(0, aiLocalDataClearer.clearCallCount)
        assertEquals(0, authProvider.clearSessionCallCount)
        assertNull(localAccountCleanupStore.pending.value)
    }

    @Test
    fun localCleanupMarker_survivesRepositoryRegeneration() = runBlocking {
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = "delete-user-recreated-repository",
                accessToken = "token",
            ),
        )
        aiLocalDataClearer.clearFailure = IllegalStateException("AI cleanup failed")

        val firstResult = repository.deleteAccount()
        assertTrue(firstResult is SharedTagAccountDeletionResult.LocalCleanupRequired)

        val recreatedRepository = createRepository(
            remoteConfig = SharedTagSyncRemoteConfig(
                enabled = true,
                supabaseUrl = "https://example.supabase.co",
                anonKey = "anon",
            ),
        )
        aiLocalDataClearer.clearFailure = null

        assertEquals(SharedTagAccountDeletionResult.Success, recreatedRepository.retryLocalAccountCleanup())
        assertEquals(1, remote.deleteAccountCallCount)
        assertNull(localAccountCleanupStore.pending.value)
    }

    @Test
    fun signOut_clearsOnlySessionAndPreservesDeletionSpecificLocalState() = runBlocking {
        authProvider.updateSession(SharedTagAuthSession("sign-out-user", "token"))

        repository.signOut()

        assertNull(authProvider.session.value)
        assertEquals(1, authProvider.clearSessionCallCount)
        assertTrue(accountLinkedLocalDataCleaner.cancelledSyncUsers.isEmpty())
        assertTrue(accountLinkedLocalDataCleaner.clearedSharedDataUsers.isEmpty())
        assertEquals(0, accountLinkedLocalDataCleaner.pendingInviteClearCallCount)
        assertTrue(accountLinkedLocalDataCleaner.clearedEntitlementUsers.isEmpty())
        assertTrue(accountLinkedLocalDataCleaner.clearedPersonalLinkSettingsUsers.isEmpty())
        assertNull(localAccountCleanupStore.pending.value)
    }

    @Test
    fun deleteAccount_syncCancellationFailureBlocksAccountDataCleanupUntilRetry() = runBlocking {
        val authUserId = "delete-user-sync-cancel-failure"
        authProvider.updateSession(SharedTagAuthSession(authUserId, "token"))
        accountLinkedLocalDataCleaner.syncCancellationFailure = IllegalStateException("cancel failed")

        val firstResult = repository.deleteAccount() as SharedTagAccountDeletionResult.LocalCleanupRequired

        assertTrue(firstResult.syncWorkCancellationPending)
        assertTrue(firstResult.sharedDataCleanupPending)
        assertFalse(firstResult.pendingInviteCleanupPending)
        assertTrue(firstResult.entitlementCleanupPending)
        assertTrue(firstResult.personalLinkSettingsCleanupPending)
        assertNull(authProvider.session.value)
        assertTrue(accountLinkedLocalDataCleaner.clearedSharedDataUsers.isEmpty())
        assertEquals(authUserId, localAccountCleanupStore.pending.value?.authUserId)

        accountLinkedLocalDataCleaner.syncCancellationFailure = null
        assertEquals(SharedTagAccountDeletionResult.Success, repository.retryLocalAccountCleanup())
        assertEquals(1, remote.deleteAccountCallCount)
        assertEquals(listOf(authUserId, authUserId), accountLinkedLocalDataCleaner.cancelledSyncUsers)
        assertEquals(listOf(authUserId), accountLinkedLocalDataCleaner.clearedSharedDataUsers)
        assertEquals(listOf(authUserId), accountLinkedLocalDataCleaner.clearedPersonalLinkSettingsUsers)
    }

    @Test
    fun deleteAccount_sharedDataFailureRetainsOnlyThatStageAndNeverRepeatsRemoteDelete() = runBlocking {
        val authUserId = "delete-user-shared-data-failure"
        authProvider.updateSession(SharedTagAuthSession(authUserId, "token"))
        accountLinkedLocalDataCleaner.sharedDataClearFailure = IllegalStateException("shared data failed")

        val firstResult = repository.deleteAccount() as SharedTagAccountDeletionResult.LocalCleanupRequired

        assertTrue(firstResult.sharedDataCleanupPending)
        assertFalse(firstResult.pendingInviteCleanupPending)
        assertFalse(firstResult.entitlementCleanupPending)
        assertEquals(authUserId, localAccountCleanupStore.pending.value?.authUserId)

        accountLinkedLocalDataCleaner.sharedDataClearFailure = null
        assertEquals(SharedTagAccountDeletionResult.Success, repository.retryLocalAccountCleanup())
        assertEquals(1, remote.deleteAccountCallCount)
        assertEquals(listOf(authUserId, authUserId), accountLinkedLocalDataCleaner.clearedSharedDataUsers)
        assertEquals(0, accountLinkedLocalDataCleaner.pendingInviteClearCallCount)
        assertEquals(listOf(authUserId), accountLinkedLocalDataCleaner.clearedEntitlementUsers)
        assertEquals(listOf(authUserId), accountLinkedLocalDataCleaner.clearedPersonalLinkSettingsUsers)
    }

    @Test
    fun deleteAccount_preservesUnownedPendingInviteAndNeverCallsItsCleaner() = runBlocking {
        val authUserId = "delete-user-preserve-invite"
        authProvider.updateSession(SharedTagAuthSession(authUserId, "token"))
        accountLinkedLocalDataCleaner.pendingInviteClearFailure = IllegalStateException("invite failed")

        val result = repository.deleteAccount()

        assertEquals(SharedTagAccountDeletionResult.Success, result)
        assertEquals(0, accountLinkedLocalDataCleaner.pendingInviteClearCallCount)
        assertEquals(1, remote.deleteAccountCallCount)
        assertNull(localAccountCleanupStore.pending.value)
    }

    @Test
    fun deleteAccount_entitlementFailureRetainsOnlyEntitlementStage() = runBlocking {
        val authUserId = "delete-user-entitlement-failure"
        authProvider.updateSession(SharedTagAuthSession(authUserId, "token"))
        accountLinkedLocalDataCleaner.entitlementClearFailure = IllegalStateException("entitlement failed")

        val firstResult = repository.deleteAccount() as SharedTagAccountDeletionResult.LocalCleanupRequired

        assertTrue(firstResult.entitlementCleanupPending)
        assertFalse(firstResult.sharedDataCleanupPending)
        assertFalse(firstResult.pendingInviteCleanupPending)
        assertEquals(authUserId, localAccountCleanupStore.pending.value?.authUserId)

        accountLinkedLocalDataCleaner.entitlementClearFailure = null
        assertEquals(SharedTagAccountDeletionResult.Success, repository.retryLocalAccountCleanup())
        assertEquals(1, remote.deleteAccountCallCount)
        assertEquals(listOf(authUserId, authUserId), accountLinkedLocalDataCleaner.clearedEntitlementUsers)
        assertEquals(listOf(authUserId), accountLinkedLocalDataCleaner.clearedPersonalLinkSettingsUsers)
    }

    @Test
    fun deleteAccount_personalLinkSettingsFailureRetainsOnlyThatStageAndRetriesLocally() = runBlocking {
        val authUserId = "delete-user-personal-link-failure"
        authProvider.updateSession(SharedTagAuthSession(authUserId, "token"))
        accountLinkedLocalDataCleaner.personalLinkSettingsClearFailure = IllegalStateException("settings failed")

        val firstResult = repository.deleteAccount() as SharedTagAccountDeletionResult.LocalCleanupRequired

        assertTrue(firstResult.personalLinkSettingsCleanupPending)
        assertFalse(firstResult.sharedDataCleanupPending)
        assertFalse(firstResult.pendingInviteCleanupPending)
        assertFalse(firstResult.entitlementCleanupPending)
        assertEquals(authUserId, localAccountCleanupStore.pending.value?.authUserId)

        accountLinkedLocalDataCleaner.personalLinkSettingsClearFailure = null
        assertEquals(SharedTagAccountDeletionResult.Success, repository.retryLocalAccountCleanup())
        assertEquals(1, remote.deleteAccountCallCount)
        assertEquals(
            listOf(authUserId, authUserId),
            accountLinkedLocalDataCleaner.clearedPersonalLinkSettingsUsers,
        )
    }

    @Test
    fun coordinatorWorkerAndForegroundMutationUseOneLockOrderAndCompleteWithoutDeadlock() = runBlocking {
        val authUserId = "lock-order-user"
        authProvider.updateSession(SharedTagAuthSession(authUserId, "token"))
        val sharedFence = AccountOperationFence(localAccountCleanupStore)
        val coordinatorRemote = FakeRemoteDataSource().apply {
            pullSnapshotStarted = CompletableDeferred()
            allowPullSnapshot = CompletableDeferred()
        }
        val coordinator = SharedTagSyncCoordinator(
            database = db,
            tagDao = db.tagDao(),
            syncDao = db.sharedTagSyncDao(),
            urlEntryDao = db.urlEntryDao(),
            authSessionProvider = authProvider,
            remoteDataSource = coordinatorRemote,
            clock = clock,
            metadataScheduler = scheduler,
            accountOperationFence = sharedFence,
        )
        val fencedRepository = DefaultTagRepository(
            database = db,
            tagDao = db.tagDao(),
            syncDao = db.sharedTagSyncDao(),
            urlEntryDao = db.urlEntryDao(),
            clock = clock,
            metadataScheduler = scheduler,
            authSessionProvider = authProvider,
            authRemoteDataSource = FakeAuthRemoteDataSource(),
            syncScheduler = syncScheduler,
            syncCoordinator = coordinator,
            remoteDataSource = remote,
            remoteConfig = SharedTagSyncRemoteConfig(
                enabled = true,
                supabaseUrl = "https://example.supabase.co",
                anonKey = "anon",
            ),
            usageSummaryDataSource = DefaultUsageSummaryDataSource(
                urlEntryDao = db.urlEntryDao(),
                tagDao = db.tagDao(),
                authSessionProvider = authProvider,
            ),
            aiLocalDataClearer = aiLocalDataClearer,
            accountLinkedLocalDataCleaner = accountLinkedLocalDataCleaner,
            localAccountCleanupStore = localAccountCleanupStore,
            accountOperationFence = sharedFence,
        )

        val backgroundSync = async(Dispatchers.Default) { coordinator.syncForAuthUser(authUserId) }
        requireNotNull(coordinatorRemote.pullSnapshotStarted).await()
        val foregroundMutation = async(Dispatchers.Default) {
            fencedRepository.createSyncedTagWithResult("lock-order-tag")
        }
        coordinatorRemote.allowPullSnapshot?.complete(Unit)

        withTimeout(5_000) {
            assertTrue(backgroundSync.await())
            assertTrue(foregroundMutation.await() is CreateTagResult.Success)
        }

        db.sharedTagSyncDao().deleteOutboxForUser(authUserId)
        coordinatorRemote.pullSnapshotStarted = CompletableDeferred()
        coordinatorRemote.allowPullSnapshot = CompletableDeferred()
        val secondBackgroundSync = async(Dispatchers.Default) { coordinator.syncForAuthUser(authUserId) }
        requireNotNull(coordinatorRemote.pullSnapshotStarted).await()
        val deletionAttempted = CompletableDeferred<Unit>()
        val deletionCleanup = async(Dispatchers.Default) {
            deletionAttempted.complete(Unit)
            sharedFence.withExclusiveOperation {
                sharedFence.markRemoteAccountDeleted(authUserId)
                coordinator.clearLocalStateForDeletedAccount(authUserId)
            }
        }
        deletionAttempted.await()
        assertFalse(deletionCleanup.isCompleted)
        coordinatorRemote.allowPullSnapshot?.complete(Unit)

        withTimeout(5_000) {
            assertTrue(secondBackgroundSync.await())
            deletionCleanup.await()
        }
        val pullCountAfterCleanup = coordinatorRemote.pullSnapshotCallCount
        assertTrue(coordinator.syncForAuthUser(authUserId))
        assertEquals(pullCountAfterCleanup, coordinatorRemote.pullSnapshotCallCount)
    }

    @Test
    fun createTag_signedInStillCreatesLocalTag() = runBlocking {
        val authUserId = "00000000-0000-0000-0000-000000000111"
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = authUserId,
                accessToken = "token",
            ),
        )

        val createdId = repository.createTag("cloud-by-default")
        val created = db.tagDao().findTagById(requireNotNull(createdId))

        assertEquals(SharedTagScope.LOCAL_ONLY, created?.scope)
        assertNull(created?.authUserId)
        assertNull(created?.remoteTagId)
        assertEquals(SharedTagSyncStatus.LOCAL_ONLY, created?.syncStatus)
        val currentUserMember = db.tagDao().findCurrentUserMember(createdId, authUserId)
        assertNull(currentUserMember)
        val pending = db.sharedTagSyncDao().getPendingOutbox(authUserId)
        assertEquals(0, pending.size)
        assertTrue(syncScheduler.enqueued.isEmpty())
    }

    @Test
    fun createSyncedTagWithResult_signedInCreatesCloudSharedTag() = runBlocking {
        val authUserId = "00000000-0000-0000-0000-000000000111"
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = authUserId,
                accessToken = "token",
            ),
        )

        val result = repository.createSyncedTagWithResult("cloud-explicit")
        assertTrue(result is CreateTagResult.Success)
        val createdId = (result as CreateTagResult.Success).tagId
        val created = db.tagDao().findTagById(createdId)

        assertEquals(SharedTagScope.SYNCED, created?.scope)
        assertEquals(authUserId, created?.authUserId)
        assertNotNull(created?.remoteTagId)
        assertEquals(SharedTagSyncStatus.PENDING_PUSH, created?.syncStatus)
        val currentUserMember = db.tagDao().findCurrentUserMember(createdId, authUserId)
        assertEquals(SharedTagMemberRole.OWNER, currentUserMember?.role)
        val pending = db.sharedTagSyncDao().getPendingOutbox(authUserId)
        assertEquals(1, pending.size)
        assertEquals(SharedTagSyncOperationType.CREATE_TAG, pending.first().operationType)
        assertEquals(listOf(authUserId), syncScheduler.enqueued)
    }

    @Test
    fun createLocalTagWithResult_signedInStillCreatesLocalTag() = runBlocking {
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = "00000000-0000-0000-0000-000000000222",
                accessToken = "token",
            ),
        )

        val result = repository.createLocalTagWithResult("normal-detail-tag")
        assertTrue(result is CreateTagResult.Success)
        val created = db.tagDao().findTagById((result as CreateTagResult.Success).tagId)

        assertEquals(SharedTagScope.LOCAL_ONLY, created?.scope)
        assertNull(created?.remoteTagId)
        assertTrue(syncScheduler.enqueued.isEmpty())
    }

    @Test
    fun detailViewModel_createLocalAndAssignTag_signedInDoesNotCreateSharedTag() = runBlocking {
        val authUserId = "00000000-0000-0000-0000-000000000333"
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = authUserId,
                accessToken = "token",
            ),
        )
        val entryId = insertEntry(
            url = "https://example.com/detail-local",
            createdAt = 2_000L,
        )
        val viewModel = DetailViewModel(
            entryId = entryId,
            repository = FakeUrlRepository(),
            tagRepository = repository,
            videoRepository = FakeVideoRepository(),
        )

        val result = viewModel.createLocalAndAssignTag("local-from-detail")

        assertEquals(CreateAndAssignTagResult.Success, result)
        val assignedTags = db.tagDao().getVisibleTagsForEntry(entryId, authUserId = null)
        assertEquals(listOf("local-from-detail"), assignedTags.map { it.name })
        val created = db.tagDao().findTagById(assignedTags.single().id)
        assertEquals(SharedTagScope.LOCAL_ONLY, created?.scope)
        assertNull(created?.remoteTagId)
        assertNull(created?.authUserId)
        assertTrue(syncScheduler.enqueued.isEmpty())
    }

    @Test
    fun detailViewModel_saveFailuresRemainExplicitForRetryableUi() = runBlocking {
        val entryId = insertEntry(
            url = "https://example.com/detail-save-failure",
            createdAt = 2_050L,
        )
        val viewModel = DetailViewModel(
            entryId = entryId,
            repository = FakeUrlRepository(),
            tagRepository = repository,
            videoRepository = FakeVideoRepository(),
        )

        assertEquals(SaveTitleUiResult.Failed, viewModel.saveTitle("保存失敗"))
        assertEquals(SaveMemoUiResult.Failed, viewModel.saveMemo("保存失敗"))
    }

    @Test
    fun localTagDuplicateAndAlreadyAssignedResults_areExplicit() = runBlocking {
        val entryId = insertEntry(
            url = "https://example.com/detail-existing-local",
            createdAt = 2_100L,
        )
        val existing = repository.createLocalTagWithResult("existing-detail-tag")
        assertTrue(existing is CreateTagResult.Success)
        val existingTagId = (existing as CreateTagResult.Success).tagId

        val duplicateCreate = repository.createLocalTagWithResult("existing-detail-tag")
        val firstAssign = repository.assignTagWithResult(existingTagId, entryId)
        val secondAssign = repository.assignTagWithResult(existingTagId, entryId)

        assertEquals(CreateTagResult.Duplicate, duplicateCreate)
        assertEquals(AssignTagResult.Success, firstAssign)
        assertEquals(AssignTagResult.AlreadyAssigned, secondAssign)
        assertEquals(listOf("existing-detail-tag"), db.tagDao().getVisibleTagsForEntry(entryId, authUserId = null).map { it.name })
    }

    @Test
    fun createTagWithResult_allowsBeyondLegacyNormalTagLimit() = runBlocking {
        repeat(10) { index ->
            val result = repository.createTagWithResult("local-limit-$index")
            assertTrue(result is CreateTagResult.Success)
        }

        val created = repository.createTagWithResult("local-limit-over")
        assertTrue(created is CreateTagResult.Success)
    }

    @Test
    fun assignTagWithResult_blocksAtSharedTagUrlLimitPerTag() = runBlocking {
        val authUserId = "00000000-0000-0000-0000-000000000777"
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = authUserId,
                accessToken = "token",
            ),
        )
        val tagId = db.tagDao().insertTag(
            TagEntity(
                name = "shared-limit",
                createdAt = 10L,
                scope = SharedTagScope.SYNCED,
                authUserId = authUserId,
                remoteTagId = "remote-shared-limit",
                syncStatus = SharedTagSyncStatus.SYNCED,
            ),
        )

        repeat(20) { index ->
            val entryId = insertEntry(
                url = "https://example.com/shared-limit-$index",
                createdAt = 100L + index,
            )
            val assigned = repository.assignTagWithResult(tagId, entryId)
            assertEquals(AssignTagResult.Success, assigned)
        }

        val overflowEntryId = insertEntry(
            url = "https://example.com/shared-limit-overflow",
            createdAt = 999L,
        )
        val blocked = repository.assignTagWithResult(tagId, overflowEntryId)
        assertTrue(blocked is AssignTagResult.LimitReached)
    }

    @Test
    fun importTag_tracksCreatedMergedSkippedFailed_andOnlyEnqueuesNewEntries() = runBlocking {
        val targetTagId = db.tagDao().insertTag(TagEntity(name = "shared-import", createdAt = 10L))
        val alreadyTaggedEntryId = insertEntry(
            url = "https://example.com/already-tagged",
            userTitle = "keep title",
            memo = "keep memo",
            createdAt = 10L,
        )
        val mergeOnlyEntryId = insertEntry(
            url = "https://example.com/merge-me",
            userTitle = "existing title",
            memo = "existing memo",
            createdAt = 11L,
        )
        db.tagDao().insertCrossRef(TagUrlCrossRef(tagId = targetTagId, entryId = alreadyTaggedEntryId))

        val result = repository.importTag(
            TagSharePayload(
                urlsaverVersion = 1,
                tag = "shared-import",
                exportedAt = 1_234L,
                urls = listOf(
                    TagShareUrl(
                        url = "https://example.com/new-entry",
                        title = "Imported title",
                        memo = "Imported memo",
                    ),
                    TagShareUrl(
                        url = "https://example.com/merge-me",
                        title = "Should not replace",
                        memo = "Should not replace",
                    ),
                    TagShareUrl(
                        url = "https://example.com/already-tagged",
                        title = "Ignored title",
                        memo = "Ignored memo",
                    ),
                    TagShareUrl(
                        url = "not-a-url",
                        title = "Broken",
                        memo = "Broken",
                    ),
                ),
            ),
        )

        assertEquals(targetTagId, result.tagId)
        assertEquals("shared-import", result.tagName)
        assertEquals(1, result.created)
        assertEquals(1, result.merged)
        assertEquals(1, result.duplicateSkipped)
        assertEquals(1, result.failed)

        val newEntry = db.urlEntryDao().findByNormalizedUrl("https://example.com/new-entry")!!
        assertEquals("Imported title", newEntry.userTitle)
        assertEquals("Imported memo", newEntry.memo)

        val existingEntry = db.urlEntryDao().findById(mergeOnlyEntryId)!!
        assertEquals("existing title", existingEntry.userTitle)
        assertEquals("existing memo", existingEntry.memo)

        val targetEntries = db.tagDao().getEntriesForTag(targetTagId).map { it.id }.toSet()
        assertTrue(targetEntries.contains(newEntry.id))
        assertTrue(targetEntries.contains(mergeOnlyEntryId))
        assertTrue(targetEntries.contains(alreadyTaggedEntryId))
        assertEquals(listOf(newEntry.id), scheduler.enqueued)
    }

    @Test
    fun createInviteLink_usesPublicInviteBaseUrlNotSupabaseUrl() = runBlocking {
        val authUserId = "00000000-0000-0000-0000-000000000777"
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = authUserId,
                accessToken = "token",
            ),
        )
        val repositoryWithCloud = createRepository(
            remoteConfig = SharedTagSyncRemoteConfig(
                enabled = true,
                supabaseUrl = "https://example.supabase.co",
                anonKey = "anon-key",
            ),
        )
        val tagId = db.tagDao().insertTag(
            TagEntity(
                name = "invite-public-base",
                createdAt = 10L,
                scope = SharedTagScope.SYNCED,
                authUserId = authUserId,
                remoteTagId = "remote-tag",
                syncStatus = SharedTagSyncStatus.SYNCED,
            ),
        )
        db.sharedTagSyncDao().upsertMembers(
            listOf(
                SharedTagMemberEntity(
                    tagId = tagId,
                    authUserId = authUserId,
                    userId = authUserId,
                    role = SharedTagMemberRole.OWNER,
                    status = SharedTagMemberStatus.ACTIVE,
                    createdAt = 10L,
                    updatedAt = 10L,
                ),
            ),
        )

        val result = repositoryWithCloud.createInviteLink(tagId)

        assertTrue(result is SharedTagInviteCreationResult.Success)
        assertEquals(
            "https://miyamibu.xyz/invite/invite-token",
            (result as SharedTagInviteCreationResult.Success).inviteUrl,
        )
    }

    @Test
    fun triggerSyncIfStale_enqueuesOnlyWhenLastPullIsOldEnough() = runBlocking {
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = "00000000-0000-0000-0000-000000000222",
                accessToken = "token",
            ),
        )

        assertTrue(repository.triggerSyncIfStale(minIntervalMillis = 60_000L))
        assertTrue(syncScheduler.enqueued.isEmpty())

        db.sharedTagSyncDao().upsertSyncState(
            jp.mimac.urlsaver.data.SharedTagSyncStateEntity(
                authUserId = "00000000-0000-0000-0000-000000000222",
                clientId = "client-1",
                lastPulledAt = clock.now,
            ),
        )

        assertEquals(false, repository.triggerSyncIfStale(minIntervalMillis = 60_000L))
        assertEquals(0, syncScheduler.enqueued.size)
    }

    @Test
    fun assignSyncedTag_whenCloudConfigMissing_stillAddsLocalLink() = runBlocking {
        val authUserId = "00000000-0000-0000-0000-000000000333"
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = authUserId,
                accessToken = "token",
            ),
        )
        val repositoryWithoutCloud = createRepository(
            remoteConfig = SharedTagSyncRemoteConfig(
                enabled = false,
                supabaseUrl = "",
                anonKey = "",
            ),
        )
        val tagId = db.tagDao().insertTag(
            TagEntity(
                name = "synced-offline",
                createdAt = 10L,
                scope = SharedTagScope.SYNCED,
                authUserId = authUserId,
                remoteTagId = "remote-tag-1",
                syncStatus = SharedTagSyncStatus.SYNCED,
            ),
        )
        val entryId = insertEntry(
            url = "https://example.com/offline-shared",
            createdAt = 11L,
        )

        repositoryWithoutCloud.assignTag(tagId = tagId, entryId = entryId)

        val ref = db.tagDao().findCrossRef(tagId, entryId)
        assertNotNull(ref)
        assertEquals(SharedTagScope.SYNCED, ref?.scope)
        assertEquals(authUserId, ref?.authUserId)
        assertEquals("https://example.com/offline-shared", ref?.normalizedUrl)
        assertTrue(db.sharedTagSyncDao().getPendingOutbox(authUserId).isEmpty())
        assertTrue(syncScheduler.enqueued.isEmpty())
    }

    @Test
    fun removeMember_ownerMarksMemberRemovedAndQueuesSync() = runBlocking {
        val authUserId = "00000000-0000-0000-0000-000000000444"
        val memberUserId = "00000000-0000-0000-0000-000000000555"
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = authUserId,
                accessToken = "token",
            ),
        )
        val tagId = db.tagDao().insertTag(
            TagEntity(
                name = "team",
                createdAt = 10L,
                scope = SharedTagScope.SYNCED,
                authUserId = authUserId,
                remoteTagId = "remote-team",
                syncStatus = SharedTagSyncStatus.SYNCED,
            ),
        )
        db.sharedTagSyncDao().upsertMembers(
            listOf(
                SharedTagMemberEntity(
                    tagId = tagId,
                    authUserId = authUserId,
                    userId = authUserId,
                    role = SharedTagMemberRole.OWNER,
                    status = SharedTagMemberStatus.ACTIVE,
                    createdAt = 10L,
                    updatedAt = 10L,
                ),
                SharedTagMemberEntity(
                    tagId = tagId,
                    authUserId = authUserId,
                    userId = memberUserId,
                    role = SharedTagMemberRole.EDITOR,
                    status = SharedTagMemberStatus.ACTIVE,
                    createdAt = 10L,
                    updatedAt = 10L,
                ),
            ),
        )

        assertEquals(2, repository.observeMembersForTag(tagId).first().size)
        clock.now = 20L

        assertTrue(repository.removeMember(tagId, memberUserId))

        val visibleMembers = repository.observeMembersForTag(tagId).first()
        assertEquals(listOf(authUserId), visibleMembers.map { it.userId })
        val removedMember = db.tagDao().findMember(tagId, authUserId, memberUserId)
        assertEquals(SharedTagMemberStatus.REMOVED, removedMember?.status)
        assertEquals(20L, removedMember?.updatedAt)
        val pending = db.sharedTagSyncDao().getPendingOutbox(authUserId)
        assertEquals(1, pending.size)
        assertEquals(SharedTagSyncOperationType.REMOVE_MEMBER, pending.first().operationType)
        assertEquals(listOf(authUserId), syncScheduler.enqueued)
    }

    @Test
    fun oauthProviders_useSameCallbackAndPreserveGoogle() {
        assertEquals("https://example.supabase.co/authorize/apple", repository.appleOAuthUrl())
        assertEquals("https://example.supabase.co/authorize/google", repository.googleOAuthUrl())
        assertEquals(
            listOf("apple" to "urlsaver://auth/callback", "google" to "urlsaver://auth/callback"),
            authRemote.oauthRequests,
        )
    }

    @Test
    fun appleOAuth_unconfiguredOrRemoteFailureDoesNotStartAuthentication() {
        val unconfigured = createRepository(SharedTagSyncRemoteConfig(enabled = false, supabaseUrl = "", anonKey = ""))
        assertNull(unconfigured.appleOAuthUrl())
        assertTrue(authRemote.oauthRequests.isEmpty())
        authRemote.oauthFailure = IllegalStateException("not configured")
        assertNull(repository.appleOAuthUrl())
        assertNull(authProvider.session.value)
    }

    @Test
    fun appleOAuthCallback_updatesSessionAndSchedulesSync() = runBlocking {
        repository.appleOAuthUrl()
        val callback = "urlsaver://auth/callback?code=apple-code"
        val result = repository.handleOAuthCallback(callback)
        assertEquals(SharedTagAuthResult.Success("apple@example.com"), result)
        assertEquals(callback, authRemote.lastCallback)
        assertEquals("auth-apple", authProvider.session.value?.authUserId)
        assertEquals(listOf("auth-apple"), syncScheduler.enqueued)
    }

    @Test
    fun appleOAuthCallback_failureKeepsSessionAndDoesNotScheduleSync() = runBlocking {
        repository.appleOAuthUrl()
        authRemote.callbackFailure = IllegalStateException()
        val result = repository.handleOAuthCallback("urlsaver://auth/callback?code=apple-code")
        assertEquals(SharedTagAuthResult.Failure("サインインできませんでした"), result)
        assertNull(authProvider.session.value)
        assertTrue(syncScheduler.enqueued.isEmpty())
    }

    @Test
    fun identityLink_requiresSessionAndPreservesAccountAndTagsOnFailureAndCancel() = runBlocking {
        assertTrue(repository.googleIdentityLinkUrl().isFailure)
        assertTrue(authRemote.linkProviders.isEmpty())
        repository.signIn("owner@example.com", "test-password")
        val original = authProvider.session.value
        val tagID = repository.createLocalTagWithResult("keep-local")
        authRemote.linkFailure = IllegalStateException("manual linking disabled")
        assertTrue(repository.appleIdentityLinkUrl().isFailure)
        assertEquals(original, authProvider.session.value)
        authRemote.linkFailure = null
        assertTrue(repository.appleIdentityLinkUrl().isSuccess)
        repository.cancelIdentityLink()
        assertNull(authRemote.linkExpectedUserId)
        assertEquals(original, authProvider.session.value)
        assertTrue(tagID is CreateTagResult.Success)
        assertEquals("keep-local", repository.observeAllTagsWithCount().first().single().name)
    }

    @Test
    fun identityLink_callbackOnlyUpdatesOriginalUserAndRejectsAccountSwitch() = runBlocking {
        repository.signIn("owner@example.com", "test-password")
        val original = requireNotNull(authProvider.session.value)
        repository.googleIdentityLinkUrl()
        authRemote.callbackSession = original.copy(accessToken = "linked-access")
        assertEquals(SharedTagAuthResult.Success("owner@example.com"), repository.handleOAuthCallback("urlsaver://auth/callback?code=linked"))
        assertEquals("linked-access", authProvider.session.value?.accessToken)
        val linked = authProvider.session.value
        repository.appleIdentityLinkUrl()
        authRemote.callbackSession = original.copy(authUserId = "different-user")
        assertTrue(repository.handleOAuthCallback("urlsaver://auth/callback?code=wrong") is SharedTagAuthResult.Failure)
        assertEquals(linked, authProvider.session.value)
        repository.appleIdentityLinkUrl()
        val differentAccount = original.copy(authUserId = "switched-user")
        authProvider.updateSession(differentAccount)
        authRemote.lastCallback = null
        assertTrue(repository.handleOAuthCallback("urlsaver://auth/callback?code=switched") is SharedTagAuthResult.Failure)
        assertNull(authRemote.lastCallback)
        assertEquals(differentAccount, authProvider.session.value)
    }

    @Test
    fun identityLink_callbackErrorDoesNotReplaceOriginalSession() = runBlocking {
        repository.signIn("owner@example.com", "test-password")
        val original = authProvider.session.value
        repository.googleIdentityLinkUrl()
        authRemote.callbackFailure = IllegalStateException("access denied")
        assertEquals(SharedTagAuthResult.Failure("access denied"), repository.handleOAuthCallback("urlsaver://auth/callback?error=access_denied"))
        assertEquals(original, authProvider.session.value)
    }

    @Test
    fun linkedIdentityRefresh_usesReadOnlyAuthRequestAndPersistsVerifiedProviders() = runBlocking {
        val session = SharedTagAuthSession("identity-user", "access")
        val expected = LinkedIdentityProvidersSnapshot(
            authUserId = session.authUserId,
            providers = setOf(LinkedIdentityProvider.GOOGLE, LinkedIdentityProvider.APPLE),
            verifiedAtEpochMillis = 42L,
        )
        authProvider.updateSession(session)
        authRemote.identitySnapshot = expected

        val result = repository.refreshLinkedIdentityProviders()

        assertEquals(LinkedIdentityProviderRefreshResult.Verified(expected), result)
        assertEquals(session, authProvider.session.value)
        assertEquals(expected, authProvider.linkedIdentityProvidersSnapshotFor(session.authUserId))
        assertEquals(1, authRemote.identityProviderFetchCount)
        assertEquals(0, syncRemote.pullSnapshotCallCount)
        assertEquals(0, syncRemote.applyOpsCallCount)
        assertTrue(syncScheduler.enqueued.isEmpty())
    }

    @Test
    fun linkedIdentityRefresh_rejectsStaleAccountResponseWithoutOverwritingNewSession() = runBlocking {
        val originalSession = SharedTagAuthSession("identity-user-a", "access-a")
        val otherSession = SharedTagAuthSession("identity-user-b", "access-b")
        authProvider.updateSession(originalSession)
        authRemote.identitySnapshot = LinkedIdentityProvidersSnapshot(
            authUserId = originalSession.authUserId,
            providers = setOf(LinkedIdentityProvider.GOOGLE),
            verifiedAtEpochMillis = 42L,
        )
        authRemote.identityFetchOnCall = { authProvider.updateSession(otherSession) }

        val result = repository.refreshLinkedIdentityProviders()

        assertEquals(
            LinkedIdentityProviderRefreshResult.Failed(LinkedIdentityProviderRefreshFailure.SESSION_CHANGED),
            result,
        )
        assertEquals(otherSession, authProvider.session.value)
    }

    @Test
    fun linkedIdentityRefresh_rejectsSameAccountResponseWhenSessionTokenChanges() = runBlocking {
        val originalSession = SharedTagAuthSession("identity-user", "access-before")
        val refreshedSession = originalSession.copy(accessToken = "access-after")
        authProvider.updateSession(originalSession)
        authRemote.identitySnapshot = LinkedIdentityProvidersSnapshot(
            authUserId = originalSession.authUserId,
            providers = setOf(LinkedIdentityProvider.APPLE),
            verifiedAtEpochMillis = 42L,
        )
        authRemote.identityFetchOnCall = { authProvider.updateSession(refreshedSession) }

        val result = repository.refreshLinkedIdentityProviders()

        assertEquals(
            LinkedIdentityProviderRefreshResult.Failed(LinkedIdentityProviderRefreshFailure.SESSION_CHANGED),
            result,
        )
        assertEquals(refreshedSession, authProvider.session.value)
        assertNull(authProvider.linkedIdentityProvidersSnapshotFor(originalSession.authUserId))
    }

    @Test
    fun linkedIdentityRefresh_failureKeepsLastConfirmedSnapshot() = runBlocking {
        val cached = LinkedIdentityProvidersSnapshot(
            authUserId = "identity-user",
            providers = setOf(LinkedIdentityProvider.APPLE),
            verifiedAtEpochMillis = 42L,
        )
        val session = SharedTagAuthSession(
            authUserId = cached.authUserId,
            accessToken = "access",
            linkedIdentityProvidersSnapshot = cached,
        )
        authProvider.updateSession(session)
        authRemote.identityFailure = java.io.IOException("offline")

        val result = repository.refreshLinkedIdentityProviders()

        assertEquals(
            LinkedIdentityProviderRefreshResult.Failed(LinkedIdentityProviderRefreshFailure.REQUEST_FAILED),
            result,
        )
        assertEquals(session, authProvider.session.value)
        assertEquals(cached, authProvider.session.value?.linkedIdentityProvidersSnapshot)
    }

    @Test
    fun identityLink_pendingOwnerSurvivesPreferencesAndBlocksNormalSignIn() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val stateStore = jp.mimac.urlsaver.data.SharedPreferencesSharedTagOAuthStateStore(context)
        stateStore.save(jp.mimac.urlsaver.data.SharedTagOAuthPendingState.create("urlsaver://auth/callback").copy(expectedAuthUserId = "original-user"))
        val recreated = jp.mimac.urlsaver.data.SupabaseSharedTagAuthRemoteDataSource(
            SharedTagSyncRemoteConfig(enabled = true, supabaseUrl = "http://127.0.0.1:1", anonKey = "test"),
            jp.mimac.urlsaver.data.SharedPreferencesSharedTagOAuthStateStore(context),
        )
        assertEquals("original-user", recreated.pendingIdentityLinkUserId())
        assertTrue(runCatching { recreated.oauthUrl("google", "urlsaver://auth/callback") }.isFailure)
        assertEquals("original-user", stateStore.load()?.expectedAuthUserId)
        recreated.cancelIdentityLink()
        assertNull(stateStore.load())
    }

    @Test
    fun sharedTagRename_ownerAndEditorQueueRenameAndViewerAndNameConflictsAreProtected() = runBlocking {
        repository.signIn("owner@example.com", "test-password")
        val userID = requireNotNull(authProvider.session.value).authUserId
        val created = repository.createSyncedTagWithResult("Original") as CreateTagResult.Success
        val tagID = created.tagId
        assertEquals(CreateTagResult.Success(tagID), repository.renameSharedTagWithResult(tagID, " Renamed "))
        val tag = requireNotNull(db.tagDao().findTagById(tagID))
        assertEquals("Renamed", tag.name)
        assertEquals(SharedTagSyncStatus.PENDING_PUSH, tag.syncStatus)
        val pending = db.sharedTagSyncDao().getPendingOutbox(userID)
        assertEquals(SharedTagSyncOperationType.RENAME_TAG, pending.last().operationType)
        assertEquals(CreateTagResult.InvalidName, repository.renameSharedTagWithResult(tagID, " "))
        repository.createSyncedTagWithResult("Existing")
        assertEquals(CreateTagResult.Duplicate, repository.renameSharedTagWithResult(tagID, "Existing"))
        val owner = requireNotNull(db.tagDao().findCurrentUserMember(tagID, userID))
        db.sharedTagSyncDao().upsertMembers(listOf(owner.copy(role = SharedTagMemberRole.EDITOR)))
        assertEquals(CreateTagResult.Success(tagID), repository.renameSharedTagWithResult(tagID, "Editor renamed"))
        assertEquals("Editor renamed", db.tagDao().findTagById(tagID)?.name)
        db.sharedTagSyncDao().upsertMembers(listOf(owner.copy(role = SharedTagMemberRole.VIEWER)))
        assertEquals(CreateTagResult.Failed, repository.renameSharedTagWithResult(tagID, "Forbidden"))
        assertEquals("Editor renamed", db.tagDao().findTagById(tagID)?.name)
        assertEquals(2, db.sharedTagSyncDao().getPendingOutbox(userID).count { it.operationType == SharedTagSyncOperationType.RENAME_TAG })
    }

    private suspend fun insertEntry(
        url: String,
        userTitle: String? = null,
        memo: String = "",
        createdAt: Long,
    ): Long {
        return db.urlEntryDao().insert(
            UrlEntryEntity(
                originalUrl = url,
                normalizedUrl = url,
                displayUrl = url.removePrefix("https://"),
                openUrl = url,
                normalizedHost = "example.com",
                rawSourceHost = "example.com",
                serviceType = ServiceType.WEB,
                contentContext = ContentContext.STANDARD,
                userTitle = userTitle,
                memo = memo,
                metadataState = MetadataState.PENDING,
                recordState = RecordState.ACTIVE,
                createdAt = createdAt,
                updatedAt = createdAt,
            ),
        )
    }

    private suspend fun seedLocalGroup(
        authUserId: String,
        remoteGroupId: String = "remote-group-1",
    ): Long {
        db.sharedTagSyncDao().upsertGroups(
            listOf(
                SharedTagGroupEntity(
                    authUserId = authUserId,
                    remoteGroupId = remoteGroupId,
                    name = "Group",
                    currentUserRole = SharedTagMemberRole.OWNER,
                    deletedAt = null,
                    lastSyncedAt = clock.nowEpochMillis(),
                ),
            ),
        )
        return db.sharedTagSyncDao().findGroupByRemoteId(authUserId, remoteGroupId)?.id
            ?: error("seeded group not found")
    }

    @Test
    fun listGroupInvites_mapsRemoteInviteStatusesWithoutTokenMaterial() = runBlocking {
        val authUserId = "invite-list-user"
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = authUserId,
                accessToken = "token",
            ),
        )
        val localGroupId = seedLocalGroup(authUserId)
        remote.groupInvites = listOf(
            RemoteSharedTagGroupInviteStatus(
                groupId = "remote-group-1",
                role = "editor",
                createdAt = "2026-11-14T00:00:00Z",
                expiresAt = "2026-11-21T00:00:00Z",
                revokedAt = null,
                claimedAt = null,
                status = "valid",
            ),
            RemoteSharedTagGroupInviteStatus(
                groupId = "remote-group-1",
                role = "viewer",
                createdAt = "2026-11-13T00:00:00Z",
                expiresAt = "2026-11-20T00:00:00Z",
                revokedAt = "2026-11-14T01:00:00Z",
                claimedAt = null,
                status = "revoked",
            ),
            RemoteSharedTagGroupInviteStatus(
                groupId = "remote-group-1",
                role = "editor",
                createdAt = "2026-11-12T00:00:00Z",
                expiresAt = "2026-11-19T00:00:00Z",
                revokedAt = null,
                claimedAt = "2026-11-13T12:00:00Z",
                status = "used",
            ),
            RemoteSharedTagGroupInviteStatus(
                groupId = "remote-group-1",
                role = "viewer",
                createdAt = "2026-11-01T00:00:00Z",
                expiresAt = "2026-11-08T00:00:00Z",
                revokedAt = null,
                claimedAt = null,
                status = "expired",
            ),
        )

        val result = repository.listGroupInvites(localGroupId)

        assertTrue(result is SharedTagGroupInviteListingResult.Success)
        val invites = (result as SharedTagGroupInviteListingResult.Success).invites
        assertEquals(4, invites.size)
        assertEquals(SharedTagGroupInviteStatus.VALID, invites[0].status)
        assertEquals(SharedTagGroupInviteStatus.REVOKED, invites[1].status)
        assertEquals(SharedTagGroupInviteStatus.USED, invites[2].status)
        assertEquals(SharedTagGroupInviteStatus.EXPIRED, invites[3].status)
        assertEquals("editor", invites[0].role)
        assertEquals("viewer", invites[1].role)
        assertEquals("2026-11-21T00:00:00Z", invites[0].expiresAt)
        assertEquals("2026-11-14T01:00:00Z", invites[1].revokedAt)
        assertEquals("2026-11-13T12:00:00Z", invites[2].claimedAt)
    }

    @Test
    fun listGroupInvites_mapsForbiddenToOwnerOnlyAnd404ToUnavailable() = runBlocking {
        val authUserId = "invite-list-error-user"
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = authUserId,
                accessToken = "token",
            ),
        )
        val localGroupId = seedLocalGroup(authUserId)

        remote.groupInviteError = IOException("Supabase RPC failed (404): not found")
        assertEquals(
            SharedTagGroupInviteListingResult.Unavailable,
            repository.listGroupInvites(localGroupId),
        )

        remote.groupInviteError = IOException("Supabase RPC failed (400): forbidden")
        assertEquals(
            SharedTagGroupInviteListingResult.OwnerOnly,
            repository.listGroupInvites(localGroupId),
        )

        remote.groupInviteError = IOException("Supabase RPC failed (400): auth_required")
        assertEquals(
            SharedTagGroupInviteListingResult.AuthRequired,
            repository.listGroupInvites(localGroupId),
        )

        remote.groupInviteError = null
        remote.groupInvites = emptyList()
        assertEquals(
            SharedTagGroupInviteListingResult.Success(emptyList()),
            repository.listGroupInvites(localGroupId),
        )
    }

    @Test
    fun listGroupInvites_requiresSignInAndKnownLocalGroup() = runBlocking {
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = "invite-list-signed-in-user",
                accessToken = "token",
            ),
        )
        // Unknown local group id: the repository reports unavailable without
        // calling the RPC so sync and other management features stay intact.
        assertEquals(
            SharedTagGroupInviteListingResult.Unavailable,
            repository.listGroupInvites(999L),
        )
        assertEquals(0, remote.groupInviteListCallCount)

        authProvider.updateSession(null)
        assertEquals(
            SharedTagGroupInviteListingResult.AuthRequired,
            repository.listGroupInvites(1L),
        )
        assertEquals(0, remote.groupInviteListCallCount)
    }

    private fun createRepository(
        remoteConfig: SharedTagSyncRemoteConfig,
    ): DefaultTagRepository {
        return DefaultTagRepository(
            database = db,
            tagDao = db.tagDao(),
            syncDao = db.sharedTagSyncDao(),
            urlEntryDao = db.urlEntryDao(),
            clock = clock,
            metadataScheduler = scheduler,
            authSessionProvider = authProvider,
            authRemoteDataSource = FakeAuthRemoteDataSource(),
            syncScheduler = syncScheduler,
            syncCoordinator = SharedTagSyncCoordinator(
                database = db,
                tagDao = db.tagDao(),
                syncDao = db.sharedTagSyncDao(),
                urlEntryDao = db.urlEntryDao(),
                authSessionProvider = authProvider,
                remoteDataSource = FakeRemoteDataSource(),
                clock = clock,
                metadataScheduler = scheduler,
            ),
            remoteDataSource = FakeRemoteDataSource(),
            remoteConfig = remoteConfig,
            usageSummaryDataSource = DefaultUsageSummaryDataSource(
                urlEntryDao = db.urlEntryDao(),
                tagDao = db.tagDao(),
                authSessionProvider = authProvider,
            ),
            aiLocalDataClearer = aiTransparencyRepository,
            accountLinkedLocalDataCleaner = accountLinkedLocalDataCleaner,
            localAccountCleanupStore = localAccountCleanupStore,
        )
    }

    private class InMemoryLocalAccountCleanupStore : LocalAccountCleanupStore {
        private val state = MutableStateFlow<LocalAccountCleanupMarker?>(null)
        override val pending: StateFlow<LocalAccountCleanupMarker?> = state

        override fun save(marker: LocalAccountCleanupMarker) {
            state.value = marker.takeIf(LocalAccountCleanupMarker::requiresCleanup)
        }

        override fun clear() {
            state.value = null
        }
    }

    private class InMemoryAccountDeletionRequestStore : AccountDeletionRequestStore {
        private var record: AccountDeletionRequestRecord? = null
        override val pending: AccountDeletionRequestRecord?
            get() = record

        override fun save(record: AccountDeletionRequestRecord) {
            this.record = record
        }

        override fun clear() {
            record = null
        }
    }

    private suspend fun seedAiTransparencyData(): Triple<String, String, String> {
        val receiptId = "delete-account-receipt"
        val draftId = "delete-account-draft"
        val proposalId = "delete-account-diff"
        db.aiTransparencyDao().upsertReceipt(
            AiReceiptEntity(
                receiptId = receiptId,
                actionKind = "EXPORT",
                destination = "internal-preview",
                generatedAtIso = "2026-07-13T00:00:00Z",
                redactionProfile = "ai-safe-v1",
                requestSizeBucket = "ZERO",
                responseSizeBucket = "ZERO",
                rawBodyIncluded = false,
                rawPromptIncluded = false,
            ),
        )
        db.aiTransparencyDao().upsertDraft(
            AiDraftEntity(
                draftId = draftId,
                receiptId = receiptId,
                generatedAtIso = "2026-07-13T00:00:00Z",
                title = "候補",
                body = "本文",
                citedSourceIdsJson = "[]",
                status = "DRAFT",
            ),
        )
        db.aiTransparencyDao().upsertDiffProposal(
            AiDiffProposalEntity(
                proposalId = proposalId,
                draftId = draftId,
                generatedAtIso = "2026-07-13T00:00:00Z",
                operationsJson = "[]",
                applied = false,
            ),
        )
        return Triple(receiptId, draftId, proposalId)
    }

    @Test
    fun deleteAccount_requestProtocolPersistsRecordBeforeRemoteAndClearsOnSuccess() = runBlocking {
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = "acc-del-user",
                accessToken = "token",
            ),
        )
        remote.captureStore = { deletionRequestStore.pending }

        val result = repository.deleteAccount()

        assertEquals(SharedTagAccountDeletionResult.Success, result)
        assertEquals(1, remote.createRequestCallCount)
        assertEquals(listOf(remote.createdRequestId), remote.deleteWithRequestCalls)
        assertNotNull(remote.recordSeenAtDeleteCall)
        assertEquals(remote.createdRequestId, remote.recordSeenAtDeleteCall?.requestId)
        assertEquals("acc-del-user", remote.recordSeenAtDeleteCall?.authUserId)
        assertNull(deletionRequestStore.pending)
        assertEquals(0, remote.statusCallCount)
    }

    @Test
    fun deleteAccount_crashWindowWithoutSessionConvergesViaCompletedStatus() = runBlocking {
        deletionRequestStore.save(
            AccountDeletionRequestRecord(
                authUserId = "orphan-user",
                requestId = "rid-1",
                token = "tok-1",
            ),
        )
        remote.statusResult = AccountDeletionRemoteStatus("completed")

        val result = repository.deleteAccount()

        assertEquals(SharedTagAccountDeletionResult.Success, result)
        assertEquals(0, remote.deleteWithRequestCalls.size)
        assertEquals(0, remote.deleteAccountCallCount)
        assertEquals(1, remote.statusCallCount)
        assertEquals(listOf("orphan-user"), accountLinkedLocalDataCleaner.clearedSharedDataUsers)
        assertNull(authProvider.session.value)
        assertNull(deletionRequestStore.pending)
        assertNull(localAccountCleanupStore.pending.value)
    }

    @Test
    fun deleteAccount_lostResponseWithLiveSessionReplaysSameRequestOnce() = runBlocking {
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = "replay-user",
                accessToken = "token",
            ),
        )
        deletionRequestStore.save(
            AccountDeletionRequestRecord(
                authUserId = "replay-user",
                requestId = "rid-9",
                token = "tok-9",
            ),
        )

        val result = repository.deleteAccount()

        assertEquals(SharedTagAccountDeletionResult.Success, result)
        assertEquals(listOf("rid-9"), remote.deleteWithRequestCalls)
        assertEquals(0, remote.statusCallCount)
        assertNull(deletionRequestStore.pending)
    }

    @Test
    fun deleteAccount_pendingStatusWithoutSessionStallsWithoutRepeatingRemote() = runBlocking {
        deletionRequestStore.save(
            AccountDeletionRequestRecord(
                authUserId = "pending-user",
                requestId = "rid-2",
                token = "tok-2",
            ),
        )
        remote.statusResult = AccountDeletionRemoteStatus("pending")

        val result = repository.deleteAccount()

        assertTrue(result is SharedTagAccountDeletionResult.Failure)
        assertEquals(0, remote.deleteWithRequestCalls.size)
        assertEquals(0, remote.deleteAccountCallCount)
        assertEquals("rid-2", deletionRequestStore.pending?.requestId)
        assertEquals(emptyList<String>(), accountLinkedLocalDataCleaner.clearedSharedDataUsers)
        assertNull(localAccountCleanupStore.pending.value)
    }

    @Test
    fun deleteAccount_ownerTransferRequiredKeepsRequestForRetry() = runBlocking {
        authProvider.updateSession(
            SharedTagAuthSession(
                authUserId = "ot-user",
                accessToken = "token",
            ),
        )
        remote.deleteWithRequestFailure = IllegalStateException("owner_transfer_required")

        val result = repository.deleteAccount()

        assertEquals(SharedTagAccountDeletionResult.OwnerTransferRequired, result)
        assertEquals("ot-user", deletionRequestStore.pending?.authUserId)
        assertNull(localAccountCleanupStore.pending.value)
    }

    @Test
    fun deleteAccount_statusQueryFailureWithoutSessionStallsFailClosed() = runBlocking {
        deletionRequestStore.save(
            AccountDeletionRequestRecord(
                authUserId = "sf-user",
                requestId = "rid-3",
                token = "tok-3",
            ),
        )
        remote.statusFailure = IllegalStateException("offline")

        val result = repository.deleteAccount()

        assertTrue(result is SharedTagAccountDeletionResult.Failure)
        assertEquals(1, remote.statusCallCount)
        assertEquals(0, remote.deleteWithRequestCalls.size)
        assertEquals("rid-3", deletionRequestStore.pending?.requestId)
        assertNull(localAccountCleanupStore.pending.value)
    }

    @Test
    fun retryLocalAccountCleanup_successClearsDurableDeletionRequestRecord() = runBlocking {
        localAccountCleanupStore.save(
            LocalAccountCleanupMarker(
                aiDataPending = true,
                sessionPending = true,
                syncWorkCancellationPending = true,
                sharedDataCleanupPending = true,
                pendingInviteCleanupPending = false,
                entitlementCleanupPending = true,
                personalLinkSettingsCleanupPending = true,
                authUserId = "retry-user",
            ),
        )
        deletionRequestStore.save(
            AccountDeletionRequestRecord(
                authUserId = "retry-user",
                requestId = "rid-4",
                token = "tok-4",
            ),
        )

        val result = repository.retryLocalAccountCleanup()

        assertEquals(SharedTagAccountDeletionResult.Success, result)
        assertNull(localAccountCleanupStore.pending.value)
        assertNull(deletionRequestStore.pending)
    }

    private class FakeScheduler : MetadataScheduler {
        val enqueued = mutableListOf<Long>()

        override fun enqueueMetadata(entryId: Long) {
            enqueued += entryId
        }
    }

    private class FakeClock(
        var now: Long,
    ) : AppClock {
        override fun nowEpochMillis(): Long = now
    }

    private class CountingAiLocalDataClearer(
        private val delegate: AiLocalDataClearer,
    ) : AiLocalDataClearer {
        var clearCallCount: Int = 0
        var clearFailure: Throwable? = null

        override suspend fun clearLocalAiData() {
            clearCallCount += 1
            clearFailure?.let { throw it }
            delegate.clearLocalAiData()
        }
    }

    private class CountingAccountLinkedLocalDataCleaner : AccountLinkedLocalDataCleaner {
        val cancelledSyncUsers = mutableListOf<String>()
        val clearedSharedDataUsers = mutableListOf<String>()
        val clearedEntitlementUsers = mutableListOf<String>()
        var pendingInviteClearCallCount: Int = 0
        var syncCancellationFailure: Throwable? = null
        var sharedDataClearFailure: Throwable? = null
        var pendingInviteClearFailure: Throwable? = null
        var entitlementClearFailure: Throwable? = null
        val clearedPersonalLinkSettingsUsers = mutableListOf<String>()
        var personalLinkSettingsClearFailure: Throwable? = null

        override suspend fun cancelSharedTagSyncWork(authUserId: String) {
            cancelledSyncUsers += authUserId
            syncCancellationFailure?.let { throw it }
        }

        override suspend fun clearSharedTagData(authUserId: String) {
            clearedSharedDataUsers += authUserId
            sharedDataClearFailure?.let { throw it }
        }

        override fun clearPendingInvite() {
            pendingInviteClearCallCount += 1
            pendingInviteClearFailure?.let { throw it }
        }

        override suspend fun clearEntitlementCache(authUserId: String) {
            clearedEntitlementUsers += authUserId
            entitlementClearFailure?.let { throw it }
        }

        override fun clearChatGptPersonalLinkSettings(authUserId: String) {
            clearedPersonalLinkSettingsUsers += authUserId
            personalLinkSettingsClearFailure?.let { throw it }
        }
    }

    private class FakeUrlRepository : UrlRepository {
        override fun observeActiveEntries() = flowOf(emptyList<UrlEntryEntity>())
        override fun observeArchiveEntries() = flowOf(emptyList<UrlEntryEntity>())
        override fun observeEntry(entryId: Long) = flowOf<UrlEntryEntity?>(null)
        override suspend fun saveFromManualInput(input: String): SaveResult = SaveResult(ShareSaveResult.SAVE_FAILED)
        override suspend fun archive(entryId: Long): Boolean = false
        override suspend fun markPendingDelete(entryId: Long, gracePeriodMillis: Long): Long? = null
        override suspend fun saveFromIntent(intent: Intent): SaveResult = SaveResult(ShareSaveResult.SAVE_FAILED)
        override suspend fun unarchive(entryId: Long): Boolean = false
        override suspend fun finalizePendingDelete(entryId: Long) = Unit
        override suspend fun cleanupExpiredPendingDeletes() = Unit
        override suspend fun restore(entryId: Long): Boolean = false
        override suspend fun saveUserTitle(entryId: Long, rawTitle: String): SaveTitleResult = SaveTitleResult(false)
        override suspend fun restoreUserTitle(entryId: Long, oldTitle: String?): Boolean = false
        override suspend fun saveMemo(entryId: Long, rawMemo: String): SaveMemoResult = SaveMemoResult(false)
        override suspend fun applyCanonicalId(entryId: Long, canonicalId: String?) = Unit
        override suspend fun applyMetadataUpdate(entryId: Long, metadata: MetadataUpdate) = Unit
        override suspend fun retryMetadata(entryId: Long): Boolean = false
        override suspend fun loadEntry(entryId: Long): UrlEntryEntity? = null
    }

    private class FakeVideoRepository : VideoRepository {
        override fun observeAssetsForEntry(entryId: Long) = flowOf(emptyList<VideoAssetEntity>())
        override fun observePreferredAssetForEntry(entryId: Long) = flowOf<VideoAssetEntity?>(null)
        override fun observeLatestDownloadForEntry(entryId: Long) = flowOf<VideoDownloadEntity?>(null)
        override fun observeSavedDownloadsForEntry(entryId: Long) = flowOf(emptyList<VideoDownloadEntity>())
        override fun enqueueResolve(entryId: Long, autoDownload: Boolean) = Unit
        override fun enqueueDownloads(videoAssetIds: List<Long>) = Unit
        override suspend fun repairSavedDownloadsForEntry(entryId: Long): Int = 0
    }

    private class FakeAuthSessionProvider : SharedTagAuthSessionProvider {
        private val state = MutableStateFlow<SharedTagAuthSession?>(null)
        override val session: StateFlow<SharedTagAuthSession?> = state
        private var identityProvidersSnapshot: LinkedIdentityProvidersSnapshot? = null
        var clearSessionCallCount: Int = 0
        var sessionClearFailure: Throwable? = null

        override fun updateSession(newSession: SharedTagAuthSession?) {
            if (newSession == null) {
                clearSessionCallCount += 1
                sessionClearFailure?.let { throw it }
                identityProvidersSnapshot = null
            } else {
                identityProvidersSnapshot = newSession.linkedIdentityProvidersSnapshot
                    ?.takeIf { it.authUserId == newSession.authUserId }
                    ?: identityProvidersSnapshot?.takeIf { it.authUserId == newSession.authUserId }
            }
            state.value = newSession?.copy(linkedIdentityProvidersSnapshot = identityProvidersSnapshot)
        }

        override fun linkedIdentityProvidersSnapshotFor(authUserId: String): LinkedIdentityProvidersSnapshot? =
            identityProvidersSnapshot?.takeIf { it.authUserId == authUserId && state.value?.authUserId == authUserId }

        override fun updateLinkedIdentityProvidersSnapshot(
            snapshot: LinkedIdentityProvidersSnapshot,
            expectedAccessToken: String,
        ): Boolean {
            if (state.value?.authUserId != snapshot.authUserId ||
                state.value?.accessToken != expectedAccessToken
            ) return false
            identityProvidersSnapshot = snapshot
            return true
        }
    }

    private class FakeAuthRemoteDataSource : SharedTagAuthRemoteDataSource {
        val oauthRequests = mutableListOf<Pair<String, String>>()
        var oauthFailure: Throwable? = null
        var callbackFailure: Throwable? = null
        var lastCallback: String? = null
        var linkFailure: Throwable? = null
        var linkExpectedUserId: String? = null
        var callbackSession: SharedTagAuthSession? = null
        var identitySnapshot: LinkedIdentityProvidersSnapshot? = null
        var identityFailure: Throwable? = null
        var identityFetchOnCall: (suspend () -> Unit)? = null
        var identityProviderFetchCount: Int = 0
        val linkProviders = mutableListOf<String>()

        override suspend fun linkIdentityOAuthUrl(provider: String, session: SharedTagAuthSession, redirectTo: String): String {
            linkFailure?.let { throw it }
            linkProviders += provider
            linkExpectedUserId = session.authUserId
            return "https://example.com/link/$provider"
        }

        override fun pendingIdentityLinkUserId(): String? = linkExpectedUserId
        override fun cancelIdentityLink() { linkExpectedUserId = null }

        override suspend fun fetchLinkedIdentityProviders(
            session: SharedTagAuthSession,
        ): LinkedIdentityProvidersSnapshot {
            identityProviderFetchCount += 1
            identityFetchOnCall?.invoke()
            identityFailure?.let { throw it }
            return requireNotNull(identitySnapshot)
        }


        override fun oauthUrl(provider: String, redirectTo: String): String {
            oauthFailure?.let { throw it }
            oauthRequests += provider to redirectTo
            return "https://example.supabase.co/authorize/$provider"
        }

        override suspend fun signInWithOAuthCallback(callbackUrl: String): SharedTagAuthRemoteResult {
            lastCallback = callbackUrl
            linkExpectedUserId = null
            callbackFailure?.let { throw it }
            callbackSession?.let { return SharedTagAuthRemoteResult.SignedIn(it) }
            return SharedTagAuthRemoteResult.SignedIn(
                SharedTagAuthSession("auth-apple", "test-access", "test-refresh", "apple@example.com"),
            )
        }

        override suspend fun signUp(email: String, password: String): SharedTagAuthRemoteResult {
            return SharedTagAuthRemoteResult.SignedIn(
                SharedTagAuthSession(
                    authUserId = "auth-sign-up",
                    accessToken = "access-token",
                    refreshToken = "refresh-token",
                    userEmail = email,
                ),
            )
        }

        override suspend fun signIn(email: String, password: String): SharedTagAuthRemoteResult {
            return SharedTagAuthRemoteResult.SignedIn(
                SharedTagAuthSession(
                    authUserId = "auth-sign-in",
                    accessToken = "access-token",
                    refreshToken = "refresh-token",
                    userEmail = email,
                ),
            )
        }

        override suspend fun refreshSession(refreshToken: String): SharedTagAuthSession {
            return SharedTagAuthSession(
                authUserId = "auth-refresh",
                accessToken = "new-access-token",
                refreshToken = refreshToken,
                userEmail = "refresh@example.com",
            )
        }
    }

    private class FakeRemoteDataSource : SharedTagSyncRemoteDataSource {
        var deleteAccountFailure: Throwable? = null
        var deleteAccountCallCount: Int = 0
        var deleteAccountStarted: CompletableDeferred<Unit>? = null
        var allowDeleteAccount: CompletableDeferred<Unit>? = null
        var pullSnapshotStarted: CompletableDeferred<Unit>? = null
        var allowPullSnapshot: CompletableDeferred<Unit>? = null
        var pullSnapshotCallCount: Int = 0
        var applyOpsCallCount: Int = 0
        var groupInvites: List<RemoteSharedTagGroupInviteStatus> = emptyList()
        var groupInviteError: Throwable? = null
        var groupInviteListCallCount: Int = 0

        override suspend fun applyOps(
            session: SharedTagAuthSession,
            operations: List<SharedTagSyncOperation>,
        ): ApplySharedTagOpsResponse {
            applyOpsCallCount += 1
            return ApplySharedTagOpsResponse(emptyList())
        }

        override suspend fun pullSnapshot(session: SharedTagAuthSession): PullSharedTagSnapshotResponse {
            pullSnapshotCallCount += 1
            pullSnapshotStarted?.complete(Unit)
            allowPullSnapshot?.await()
            return PullSharedTagSnapshotResponse(
                pulledAt = "2026-04-20T00:00:00Z",
                normalizationVersion = 1,
                tags = emptyList(),
                members = emptyList(),
                urls = emptyList(),
            )
        }

        override suspend fun createInvite(
            session: SharedTagAuthSession,
            remoteTagId: String,
            role: String,
        ): CreateSharedTagInviteResponse {
            return CreateSharedTagInviteResponse(
                tagId = remoteTagId,
                inviteToken = "invite-token",
                expiresAt = "2026-05-01T00:00:00Z",
                role = role,
            )
        }

        override suspend fun previewInvite(inviteToken: String): PreviewSharedTagInviteResponse {
            return PreviewSharedTagInviteResponse(
                tagName = "joined-tag",
            )
        }

        override suspend fun listGroupInvites(
            session: SharedTagAuthSession,
            remoteGroupId: String,
        ): List<RemoteSharedTagGroupInviteStatus> {
            groupInviteListCallCount += 1
            groupInviteError?.let { throw it }
            return groupInvites
        }

        override suspend fun acceptInvite(
            session: SharedTagAuthSession,
            inviteToken: String,
        ): AcceptSharedTagInviteResponse {
            return AcceptSharedTagInviteResponse(
                tagId = "remote-tag",
                tagName = "joined-tag",
                role = "editor",
                status = "active",
            )
        }

        override suspend fun transferOwnership(
            session: SharedTagAuthSession,
            remoteTagId: String,
            newOwnerUserId: String,
        ): TransferSharedTagOwnershipResponse {
            return TransferSharedTagOwnershipResponse(
                tagId = remoteTagId,
                previousOwnerUserId = session.authUserId,
                newOwnerUserId = newOwnerUserId,
            )
        }

        override suspend fun deleteAccount(session: SharedTagAuthSession) {
            deleteAccountCallCount += 1
            deleteAccountStarted?.complete(Unit)
            allowDeleteAccount?.await()
            deleteAccountFailure?.let { throw it }
        }

        var createdRequestId: String? = null
        var createRequestCallCount: Int = 0
        var createRequestFailure: Throwable? = null
        val deleteWithRequestCalls = mutableListOf<String>()
        var deleteWithRequestFailure: Throwable? = null
        var statusCallCount: Int = 0
        var statusResult: AccountDeletionRemoteStatus? = null
        var statusFailure: Throwable? = null
        var recordSeenAtDeleteCall: AccountDeletionRequestRecord? = null
        var captureStore: (() -> AccountDeletionRequestRecord?)? = null

        override suspend fun createAccountDeletionRequest(
            session: SharedTagAuthSession,
        ): AccountDeletionRequestGrant {
            createRequestCallCount += 1
            createRequestFailure?.let { throw it }
            val requestId = "req-${session.authUserId}-$createRequestCallCount"
            createdRequestId = requestId
            return AccountDeletionRequestGrant(
                requestId = requestId,
                token = "status-token-$requestId",
            )
        }

        override suspend fun deleteAccountWithRequest(
            session: SharedTagAuthSession,
            requestId: String,
        ) {
            // The request-aware path is still exactly one remote deletion;
            // keep the unified remote-delete counter meaningful for the
            // existing single-flight/retry contracts.
            deleteAccountCallCount += 1
            deleteWithRequestCalls += requestId
            recordSeenAtDeleteCall = captureStore?.invoke()
            deleteAccountStarted?.complete(Unit)
            allowDeleteAccount?.await()
            deleteAccountFailure?.let { throw it }
            deleteWithRequestFailure?.let { throw it }
        }

        override suspend fun accountDeletionStatus(
            requestId: String,
            token: String,
        ): AccountDeletionRemoteStatus {
            statusCallCount += 1
            statusFailure?.let { throw it }
            return statusResult ?: AccountDeletionRemoteStatus("not_found")
        }
    }

    private class FakeSyncScheduler : SharedTagSyncScheduler {
        val enqueued = mutableListOf<String>()
        val cancelled = mutableListOf<String>()

        override fun enqueue(authUserId: String) {
            enqueued += authUserId
        }

        override suspend fun cancel(authUserId: String) {
            cancelled += authUserId
        }
    }

    private class CountingNotificationCleaner : SharedTagNotificationCleaner {
        var clearCallCount = 0

        override fun clear() {
            clearCallCount += 1
        }
    }
}
