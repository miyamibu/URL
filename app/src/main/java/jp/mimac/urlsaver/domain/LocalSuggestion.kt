package jp.mimac.urlsaver.domain

/**
 * 項目C: 端末内で完結するタイトル／タグ候補（ローカル提案）。
 *
 * - 外部AI APIは使わない。取得済みメタデータ（ページタイトル、description、本文、URL）だけから作る。
 * - 提案は必ずユーザーが確認・採用するまで反映しない（ここは候補の生成だけを担う）。
 * - オフラインで動作する（DBに保存済みのデータのみを使う）。
 */
object LocalSuggestion {
    private const val MAX_TAG_SUGGESTIONS = 3
    private const val MIN_TAG_KEYWORD_LENGTH = 2

    /** CJK統合漢字以降は空白を入れずに語が連なるスクリプトの境界。 */
    private const val CJK_SCRIPT_START = 0x2E80

    data class TagSuggestion(
        val tagId: Long,
        val tagName: String,
        val reason: TagSuggestionReason,
    )

    enum class TagSuggestionReason {
        /** 同じドメインのエントリに付いているタグ。 */
        SAME_DOMAIN,

        /** タイトル/本文にタグ名と同じ語が含まれる。 */
        KEYWORD_MATCH,
    }

    /**
     * タイトル候補。userTitle と fetchedTitle が両方空のときだけ、
     * 取得済み本文/概要/description から短い文を候補として返す。
     * 候補は userTitle の検証（120字以内）を通るものだけ。
     */
    fun titleSuggestion(
        userTitle: String?,
        fetchedTitle: String?,
        fetchedBody: String?,
        bodySummary: String?,
        description: String?,
    ): String? {
        if (!userTitle.isNullOrBlank()) return null
        if (!fetchedTitle.isNullOrBlank()) return null
        val candidate = MetadataTitleRules.shortContentTitle(fetchedBody, bodySummary, description)
            ?: return null
        if (UrlRules.normalizeUserTitle(candidate) == null) return null
        return candidate
    }

    /**
     * タグ候補。[sameDomainTagIds] は同じ正規化ホストのエントリに付いている自作タグのID集合、
     * [candidateTags] は採用可能な自作タグ一覧（ここから名前とIDを解決する）。
     * すでに付いているタグ（[assignedTagIds]）は除外する。
     * 同一ドメイン由来を KEYWORD_MATCH より優先し、同じ理由内ではタグ名の昇順で安定させる。
     */
    fun tagSuggestions(
        candidateTags: List<TagWithCount>,
        assignedTagIds: Set<Long>,
        sameDomainTagIds: Set<Long>,
        titleText: String?,
        bodyText: String?,
    ): List<TagSuggestion> {
        if (candidateTags.isEmpty()) return emptyList()
        val assigned = assignedTagIds
        val searchableText = buildSearchableText(titleText, bodyText)
        val sameDomain = candidateTags
            .filter { it.id !in assigned && it.id in sameDomainTagIds }
            .sortedBy { it.name }
            .map { TagSuggestion(it.id, it.name, TagSuggestionReason.SAME_DOMAIN) }
        val keywordMatched = candidateTags
            .filter { it.id !in assigned && it.id !in sameDomainTagIds }
            .filter { tag -> tagMatchesText(tag, searchableText) }
            .sortedBy { it.name }
            .map { TagSuggestion(it.id, it.name, TagSuggestionReason.KEYWORD_MATCH) }
        return (sameDomain + keywordMatched).take(MAX_TAG_SUGGESTIONS)
    }

    /**
     * タグ候補の理由を表示文言にする。採用までは文言を変えない。
     */
    fun tagSuggestionReasonLabel(reason: TagSuggestionReason): String = when (reason) {
        TagSuggestionReason.SAME_DOMAIN -> "同じサイトで使っています"
        TagSuggestionReason.KEYWORD_MATCH -> "内容と語が重なります"
    }

    private fun buildSearchableText(titleText: String?, bodyText: String?): String {
        return listOfNotNull(titleText, bodyText)
            .joinToString(" ")
            .lowercase()
    }

    private fun tagMatchesText(tag: TagWithCount, searchableText: String): Boolean {
        if (searchableText.isBlank()) return false
        val name = tag.name.trim().lowercase()
        if (name.length < MIN_TAG_KEYWORD_LENGTH) return false
        if (hasSpaceDelimitedScript(name)) {
            return hasWholeWordMatch(searchableText, name)
        }
        // 日本語等の分かち書きしないテキストは語境界を判定できないため、
        // 部分文字列一致を語の重なりとみなす。提案は採用時のみ反映されるため、
        // 過大な候補は無害（ユーザーが確認して採用する）。
        return searchableText.contains(name)
    }

    /** ラテン文字等、空白で語を区切るスクリプトの名前か（CJK以降を除外）。 */
    private fun hasSpaceDelimitedScript(name: String): Boolean {
        return name.all { char -> char.code < CJK_SCRIPT_START }
    }

    private fun hasWholeWordMatch(text: String, name: String): Boolean {
        var startIndex = 0
        while (startIndex <= text.length - name.length) {
            val index = text.indexOf(name, startIndex)
            if (index < 0) return false
            val before = if (index == 0) null else text[index - 1]
            val after = if (index + name.length >= text.length) null else text[index + name.length]
            val beforeIsBoundary = before == null || !isWordCharForBoundary(before)
            val afterIsBoundary = after == null || !isWordCharForBoundary(after)
            if (beforeIsBoundary && afterIsBoundary) return true
            startIndex = index + 1
        }
        return false
    }

    /**
     * 語境界判定用の語構成文字。CJK以降の文字は空白を入れずに語が連なるため
     * 境界として扱う（例: 「AIとDX」の「AI」は語境界一致とする）。
     */
    private fun isWordCharForBoundary(char: Char): Boolean {
        if (char.code >= CJK_SCRIPT_START) return false
        return char.isLetterOrDigit()
    }
}
