package jp.mimac.urlsaver.ui

import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import jp.mimac.urlsaver.data.TagRepository
import jp.mimac.urlsaver.data.UrlEntryEntity
import jp.mimac.urlsaver.data.UrlRepository
import jp.mimac.urlsaver.data.VideoAssetEntity
import jp.mimac.urlsaver.data.VideoDownloadEntity
import jp.mimac.urlsaver.data.VideoRepository
import jp.mimac.urlsaver.domain.AssignTagResult
import jp.mimac.urlsaver.domain.CreateTagResult
import jp.mimac.urlsaver.domain.TagWithCount
import jp.mimac.urlsaver.domain.DetailEffect
import jp.mimac.urlsaver.domain.SharedTagRecord
import jp.mimac.urlsaver.domain.SharedTagNameValidationError
import jp.mimac.urlsaver.domain.SharedTagCloudState
import jp.mimac.urlsaver.domain.normalizeSharedTagName
import jp.mimac.urlsaver.domain.validateSharedTagName
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.firstOrNull
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.receiveAsFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch

class DetailViewModel(
    private val entryId: Long,
    private val repository: UrlRepository,
    private val tagRepository: TagRepository,
    private val videoRepository: VideoRepository,
) : ViewModel() {

    val entry: Flow<UrlEntryEntity?> = repository.observeEntry(entryId)

    val videoAssets: StateFlow<List<VideoAssetEntity>> = videoRepository.observeAssetsForEntry(entryId)
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())
    val preferredVideoAsset: StateFlow<VideoAssetEntity?> = videoRepository.observePreferredAssetForEntry(entryId)
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)
    val latestVideoDownload: StateFlow<VideoDownloadEntity?> = videoRepository.observeLatestDownloadForEntry(entryId)
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), null)
    val savedVideoDownloads: StateFlow<List<VideoDownloadEntity>> = videoRepository.observeSavedDownloadsForEntry(entryId)
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())
    val assignedTags: StateFlow<List<SharedTagRecord>> = tagRepository.observeTagsForEntry(entryId)
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())
    val allTagsWithCount: StateFlow<List<TagWithCount>> = tagRepository.observeAllTagsWithCount()
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())

    // 項目C: 同一正規化ホストのエントリに付いている自作タグID（ローカル提案のSAME_DOMAIN元データ）。
    // DBに保存済みのデータのみ使い、オフラインで完結する。
    private val sameDomainTagIdsState = MutableStateFlow<Set<Long>>(emptySet())
    val sameDomainTagIds: StateFlow<Set<Long>> = sameDomainTagIdsState.asStateFlow()

    init {
        viewModelScope.launch {
            videoRepository.repairSavedDownloadsForEntry(entryId)
        }
        viewModelScope.launch {
            // 対象エントリのホストが変わることはない想定だが、初期ロード完了後に一度だけ取得する。
            // エントリ未ロード時は何もしない（候補なしとして静かに扱われる）。
            val host = entry.filterNotNull().map { it.normalizedHost }.firstOrNull { it.isNotBlank() }
            if (!host.isNullOrBlank()) {
                sameDomainTagIdsState.value = tagRepository.getLocalTagIdsForHost(host)
            }
        }
    }

    val cloudState: StateFlow<SharedTagCloudState> = tagRepository.cloudState
        .stateIn(
            viewModelScope,
            SharingStarted.WhileSubscribed(5_000),
            SharedTagCloudState(isConfigured = false, isSignedIn = false),
        )

    private val effectChannel = Channel<DetailEffect>(capacity = Channel.BUFFERED)
    val effects = effectChannel.receiveAsFlow()

    suspend fun saveTitle(input: String): SaveTitleUiResult {
        val result = try {
            repository.saveUserTitle(entryId, input)
        } catch (cancellation: CancellationException) {
            throw cancellation
        } catch (_: Throwable) {
            return SaveTitleUiResult.Failed
        }
        if (result.success) {
            effectChannel.send(DetailEffect.TitleEdited(entryId, result.oldTitle))
            return SaveTitleUiResult.Success
        }
        return if (result.tooLong) SaveTitleUiResult.TooLong else SaveTitleUiResult.Failed
    }

    suspend fun saveMemo(input: String): SaveMemoUiResult {
        val result = try {
            repository.saveMemo(entryId, input)
        } catch (cancellation: CancellationException) {
            throw cancellation
        } catch (_: Throwable) {
            return SaveMemoUiResult.Failed
        }
        if (result.success) return SaveMemoUiResult.Success
        return if (result.tooLong) SaveMemoUiResult.TooLong else SaveMemoUiResult.Failed
    }

    suspend fun retryMetadata(): Boolean {
        return repository.retryMetadata(entryId)
    }

    suspend fun refreshMetadata(): Boolean {
        return repository.refreshMetadata(entryId)
    }

    fun onSaveVideoClicked() {
        viewModelScope.launch {
            videoRepository.enqueueResolve(entryId, autoDownload = true)
        }
    }

    suspend fun assignTag(tagId: Long): AssignTagResult {
        return tagRepository.assignTagWithResult(tagId = tagId, entryId = entryId)
    }

    fun removeTag(tagId: Long) {
        viewModelScope.launch {
            tagRepository.removeTag(tagId = tagId, entryId = entryId)
        }
    }

    suspend fun createLocalAndAssignTag(name: String): CreateAndAssignTagResult {
        return createAndAssignTag(
            name = name,
            createTag = tagRepository::createLocalTagWithResult,
            existingMatches = { tag -> tag.scope == jp.mimac.urlsaver.domain.SharedTagScope.LOCAL_ONLY },
        )
    }

    suspend fun createSharedAndAssignTag(name: String): CreateAndAssignTagResult {
        return createAndAssignTag(
            name = name,
            createTag = tagRepository::createSyncedTagWithResult,
            existingMatches = { tag -> tag.scope == jp.mimac.urlsaver.domain.SharedTagScope.SYNCED },
        )
    }

    private suspend fun createAndAssignTag(
        name: String,
        createTag: suspend (String) -> CreateTagResult,
        existingMatches: (TagWithCount) -> Boolean,
    ): CreateAndAssignTagResult {
        when (validateSharedTagName(name)) {
            SharedTagNameValidationError.BLANK -> return CreateAndAssignTagResult.Blank
            SharedTagNameValidationError.TOO_LONG -> return CreateAndAssignTagResult.TooLong
            null -> Unit
        }

        when (val created = createTag(name)) {
            is CreateTagResult.Success -> {
                return when (val assigned = tagRepository.assignTagWithResult(tagId = created.tagId, entryId = entryId)) {
                    AssignTagResult.Success,
                    AssignTagResult.AlreadyAssigned,
                    -> CreateAndAssignTagResult.Success
                    is AssignTagResult.LimitReached -> CreateAndAssignTagResult.LimitReached(assigned.message)
                    AssignTagResult.Failed -> CreateAndAssignTagResult.Failed
                }
            }
            CreateTagResult.InvalidName -> return CreateAndAssignTagResult.Blank
            CreateTagResult.Duplicate -> Unit
            is CreateTagResult.LimitReached -> return CreateAndAssignTagResult.LimitReached(created.message)
            CreateTagResult.Failed -> return CreateAndAssignTagResult.Failed
        }

        val normalized = normalizeSharedTagName(name)
        val existing = allTagsWithCount.value.firstOrNull { it.name == normalized && existingMatches(it) }
            ?: return CreateAndAssignTagResult.Failed
        val alreadyAssigned = assignedTags.value.any { it.id == existing.id }
        if (alreadyAssigned) {
            return CreateAndAssignTagResult.Duplicate
        }
        return when (val assigned = tagRepository.assignTagWithResult(tagId = existing.id, entryId = entryId)) {
            AssignTagResult.Success,
            AssignTagResult.AlreadyAssigned,
            -> CreateAndAssignTagResult.Success
            is AssignTagResult.LimitReached -> CreateAndAssignTagResult.LimitReached(assigned.message)
            AssignTagResult.Failed -> CreateAndAssignTagResult.Failed
        }
    }

    fun archive() {
        viewModelScope.launch {
            val archived = repository.archive(entryId)
            if (archived) {
                effectChannel.send(DetailEffect.NavigateBackAfterArchive(entryId))
            }
        }
    }

    fun unarchive() {
        viewModelScope.launch {
            val restored = repository.unarchive(entryId)
            if (restored) {
                effectChannel.send(DetailEffect.NavigateBackAfterRestore(entryId))
            }
        }
    }

    fun deleteToPending() {
        viewModelScope.launch {
            repository.markPendingDelete(entryId) ?: return@launch
            effectChannel.send(DetailEffect.NavigateBackAfterPendingDelete(entryId))
        }
    }
}

sealed interface SaveTitleUiResult {
    data object Success : SaveTitleUiResult
    data object TooLong : SaveTitleUiResult
    data object Failed : SaveTitleUiResult
}

sealed interface SaveMemoUiResult {
    data object Success : SaveMemoUiResult
    data object TooLong : SaveMemoUiResult
    data object Failed : SaveMemoUiResult
}

sealed interface CreateAndAssignTagResult {
    data object Success : CreateAndAssignTagResult
    data object Blank : CreateAndAssignTagResult
    data object TooLong : CreateAndAssignTagResult
    data object Duplicate : CreateAndAssignTagResult
    data class LimitReached(val message: String) : CreateAndAssignTagResult
    data object Failed : CreateAndAssignTagResult
}
