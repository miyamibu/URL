package jp.mimac.urlsaver

import jp.mimac.urlsaver.domain.LocalSuggestion
import jp.mimac.urlsaver.domain.TagWithCount
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * 項目C: 端末内で完結するタイトル／タグ候補（ローカル提案）のロジック検証。
 *  external AI API 非依存・オフライン動作・提案はユーザー確認まで反映しない前提の純関数を検証する。
 */
class LocalSuggestionTest {

    private fun tag(id: Long, name: String) = TagWithCount(
        id = id,
        name = name,
        urlCount = 1,
        scope = jp.mimac.urlsaver.domain.SharedTagScope.LOCAL_ONLY,
    )

    // --- タイトル候補 ---

    @Test
    fun titleSuggestion_presentWhenBothTitlesMissingAndBodyHasText() {
        val suggestion = LocalSuggestion.titleSuggestion(
            userTitle = null,
            fetchedTitle = null,
            fetchedBody = "羽田空港のラウンジが改装されました。詳しくは現地レポートへ。 https://example.com/report",
            bodySummary = null,
            description = null,
        )
        assertEquals("羽田空港のラウンジが改装されました。", suggestion)
    }

    @Test
    fun titleSuggestion_usesSummaryBeforeDescriptionWhenBodyMissing() {
        val suggestion = LocalSuggestion.titleSuggestion(
            userTitle = null,
            fetchedTitle = null,
            fetchedBody = null,
            bodySummary = "決算短信の要点をまとめました。数値は速報値です。",
            description = "IR資料の説明文です。",
        )
        assertEquals("決算短信の要点をまとめました。", suggestion)
    }

    @Test
    fun titleSuggestion_absentWhenUserTitleExists() {
        val suggestion = LocalSuggestion.titleSuggestion(
            userTitle = "手入力タイトル",
            fetchedTitle = null,
            fetchedBody = "本文があります。二文目。",
            bodySummary = null,
            description = null,
        )
        assertNull(suggestion)
    }

    @Test
    fun titleSuggestion_absentWhenFetchedTitleExists() {
        val suggestion = LocalSuggestion.titleSuggestion(
            userTitle = null,
            fetchedTitle = "取得済みタイトル",
            fetchedBody = "本文があります。二文目。",
            bodySummary = null,
            description = null,
        )
        assertNull(suggestion)
    }

    @Test
    fun titleSuggestion_absentWhenNoUsableText() {
        val suggestion = LocalSuggestion.titleSuggestion(
            userTitle = null,
            fetchedTitle = null,
            fetchedBody = null,
            bodySummary = null,
            description = null,
        )
        assertNull(suggestion)
    }

    // --- タグ候補 ---

    @Test
    fun tagSuggestions_sameDomainTagsComeFirstAndAssignedTagsAreExcluded() {
        val candidates = listOf(
            tag(id = 11, name = "キーワードタグ"),
            tag(id = 5, name = "ニュース"),
            tag(id = 7, name = "レシピ"),
        )
        val suggestions = LocalSuggestion.tagSuggestions(
            candidateTags = candidates,
            assignedTagIds = setOf(5L),
            sameDomainTagIds = setOf(7L, 5L),
            titleText = "今日のキーワードタグに関するニュースです",
            bodyText = null,
        )
        // assigned(5)は除外、SAME_DOMAIN(7)が先頭、残りはキーワード一致
        assertEquals(listOf(7L, 11L), suggestions.map { it.tagId })
        assertEquals(
            LocalSuggestion.TagSuggestionReason.SAME_DOMAIN,
            suggestions.first().reason,
        )
        assertEquals(
            LocalSuggestion.TagSuggestionReason.KEYWORD_MATCH,
            suggestions.last().reason,
        )
    }

    @Test
    fun tagSuggestions_keywordMatchRequiresWholeWordOverlap() {
        val candidates = listOf(
            tag(id = 1, name = "travel"),
            tag(id = 2, name = "trav"),
        )
        val suggestions = LocalSuggestion.tagSuggestions(
            candidateTags = candidates,
            assignedTagIds = emptySet(),
            sameDomainTagIds = emptySet(),
            titleText = "Travel plans for the summer festival",
            bodyText = null,
        )
        // ラテン文字名は語境界一致が必要: 「travel」は一致、「trav」は部分語なので不一致
        assertEquals(listOf(1L), suggestions.map { it.tagId })
    }

    @Test
    fun tagSuggestions_japaneseNamesMatchByContainment() {
        val candidates = listOf(
            tag(id = 1, name = "旅行計画"),
            tag(id = 2, name = "夏休み"),
        )
        val suggestions = LocalSuggestion.tagSuggestions(
            candidateTags = candidates,
            assignedTagIds = emptySet(),
            sameDomainTagIds = emptySet(),
            titleText = "夏休みの旅行計画を立てるコツを紹介します",
            bodyText = null,
        )
        // 日本語は語境界を判定できないため部分一致。同一理由内はタグ名の昇順（夏休み < 旅行計画）
        assertEquals(listOf(2L, 1L), suggestions.map { it.tagId })
    }

    @Test
    fun tagSuggestions_shortNamesBelowMinimumLengthAreIgnored() {
        val candidates = listOf(
            tag(id = 1, name = "旅"),
            tag(id = 2, name = "A"),
        )
        val suggestions = LocalSuggestion.tagSuggestions(
            candidateTags = candidates,
            assignedTagIds = emptySet(),
            sameDomainTagIds = emptySet(),
            titleText = "旅行のヒント",
            bodyText = null,
        )
        assertEquals(emptyList<LocalSuggestion.TagSuggestion>(), suggestions)
    }

    @Test
    fun tagSuggestions_noMatchReturnsEmpty() {
        val suggestions = LocalSuggestion.tagSuggestions(
            candidateTags = listOf(tag(id = 3, name = "料理")),
            assignedTagIds = emptySet(),
            sameDomainTagIds = emptySet(),
            titleText = "まったく関係ない話題",
            bodyText = null,
        )
        assertEquals(emptyList<LocalSuggestion.TagSuggestion>(), suggestions)
    }

    @Test
    fun tagSuggestions_emptyCandidatesReturnsEmpty() {
        val suggestions = LocalSuggestion.tagSuggestions(
            candidateTags = emptyList(),
            assignedTagIds = setOf(1L),
            sameDomainTagIds = setOf(2L),
            titleText = "何かの本文",
            bodyText = "本文",
        )
        assertEquals(emptyList<LocalSuggestion.TagSuggestion>(), suggestions)
    }

    @Test
    fun tagSuggestions_cappedAtThreeWithStableOrdering() {
        val candidates = listOf(
            tag(id = 1, name = "カード"),
            tag(id = 2, name = "エース"),
            tag(id = 3, name = "ジャック"),
            tag(id = 4, name = "クイーン"),
            tag(id = 5, name = "キング"),
            tag(id = 6, name = "ジョーカー"),
        )
        val suggestions = LocalSuggestion.tagSuggestions(
            candidateTags = candidates,
            assignedTagIds = emptySet(),
            sameDomainTagIds = setOf(2L, 3L, 6L),
            titleText = null,
            bodyText = null,
        )
        // SAME_DOMAIN 3件（名前昇順）で上限に達し、KEYWORD_MATCH は入らない
        assertEquals(listOf("エース", "ジャック", "ジョーカー"), suggestions.map { it.tagName })
        assertEquals(3, suggestions.size)
    }

    @Test
    fun tagSuggestions_sameDomainAndKeywordCombinedOrder() {
        val candidates = listOf(
            tag(id = 1, name = "美味しい"),
            tag(id = 2, name = "お店"),
            tag(id = 3, name = "カフェ"),
        )
        val suggestions = LocalSuggestion.tagSuggestions(
            candidateTags = candidates,
            assignedTagIds = emptySet(),
            sameDomainTagIds = setOf(3L, 2L),
            titleText = "美味しいランチのお店を見つけた",
            bodyText = null,
        )
        // SAME_DOMAIN（お店、カフェ）が名前昇順、その後に KEYWORD_MATCH（美味しい）
        assertEquals(listOf(2L, 3L, 1L), suggestions.map { it.tagId })
    }

    @Test
    fun tagSuggestionReasonLabels_areStable() {
        assertEquals(
            "同じサイトで使っています",
            LocalSuggestion.tagSuggestionReasonLabel(LocalSuggestion.TagSuggestionReason.SAME_DOMAIN),
        )
        assertEquals(
            "内容と語が重なります",
            LocalSuggestion.tagSuggestionReasonLabel(LocalSuggestion.TagSuggestionReason.KEYWORD_MATCH),
        )
    }
}
