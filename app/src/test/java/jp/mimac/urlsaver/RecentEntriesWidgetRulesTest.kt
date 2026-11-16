package jp.mimac.urlsaver

import jp.mimac.urlsaver.domain.RecentEntriesWidgetRules
import jp.mimac.urlsaver.domain.ServiceType
import jp.mimac.urlsaver.domain.WidgetEntryInput
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 項目E: ホーム画面ウィジェットのデータ供給ロジック検証（最近順・件数制限・空状態）。
 * ウィジェットはタイトルのみ扱い、保存URL・メモ等の個人データを行に含めない。
 */
class RecentEntriesWidgetRulesTest {

    private fun input(
        entryId: Long,
        createdAt: Long,
        userTitle: String? = null,
        fetchedTitle: String? = null,
        serviceType: ServiceType = ServiceType.WEB,
        normalizedHost: String = "example.com",
    ) = WidgetEntryInput(
        entryId = entryId,
        userTitle = userTitle,
        fetchedTitle = fetchedTitle,
        serviceType = serviceType,
        normalizedHost = normalizedHost,
        createdAt = createdAt,
    )

    @Test
    fun buildRows_returnsEmptyStateRowWhenNoEntries() {
        val rows = RecentEntriesWidgetRules.buildRows(emptyList())
        assertEquals(1, rows.size)
        assertEquals(0L, rows[0].entryId)
        assertEquals("保存はまだありません", rows[0].title)
        assertTrue(RecentEntriesWidgetRules.isEmptyState(rows))
    }

    @Test
    fun buildRows_ordersNewestFirst() {
        val rows = RecentEntriesWidgetRules.buildRows(
            listOf(
                input(entryId = 1L, createdAt = 100L, userTitle = "古い"),
                input(entryId = 3L, createdAt = 300L, userTitle = "新しい"),
                input(entryId = 2L, createdAt = 200L, userTitle = "真ん中"),
            ),
        )
        assertEquals(listOf(3L, 2L, 1L), rows.map { it.entryId })
        assertEquals(listOf("新しい", "真ん中", "古い"), rows.map { it.title })
    }

    @Test
    fun buildRows_limitsRowCountToMaxRows() {
        val entries = (1..10L).map { index ->
            input(entryId = index, createdAt = index * 10L, userTitle = "タイトル$index")
        }
        val rows = RecentEntriesWidgetRules.buildRows(entries)
        assertEquals(RecentEntriesWidgetRules.MAX_ROWS, rows.size)
        // 最新の4件（新しい順）。
        assertEquals(listOf(10L, 9L, 8L, 7L), rows.map { it.entryId })
    }

    @Test
    fun buildRows_limitsRowCountToExplicitMax() {
        val entries = (1..5L).map { index ->
            input(entryId = index, createdAt = index * 10L, userTitle = "タイトル$index")
        }
        val rows = RecentEntriesWidgetRules.buildRows(entries, maxRows = 2)
        assertEquals(listOf(5L, 4L), rows.map { it.entryId })
    }

    @Test
    fun buildRows_truncatesLongTitle() {
        val longTitle = "あ".repeat(100)
        val rows = RecentEntriesWidgetRules.buildRows(
            listOf(input(entryId = 1L, createdAt = 1L, userTitle = longTitle)),
        )
        assertEquals(RecentEntriesWidgetRules.TITLE_MAX_LENGTH, rows[0].title.length)
    }

    @Test
    fun buildRows_resolvesEffectiveTitleWithUserTitleFirst() {
        val rows = RecentEntriesWidgetRules.buildRows(
            listOf(
                input(
                    entryId = 1L,
                    createdAt = 1L,
                    userTitle = "手入力タイトル",
                    fetchedTitle = "ページタイトル",
                ),
            ),
        )
        assertEquals("手入力タイトル", rows[0].title)
    }

    @Test
    fun buildRows_resolvesEffectiveTitleFallbackToFetchedTitle() {
        val rows = RecentEntriesWidgetRules.buildRows(
            listOf(
                input(entryId = 1L, createdAt = 1L, userTitle = null, fetchedTitle = "ページタイトル"),
            ),
        )
        assertEquals("ページタイトル", rows[0].title)
    }

    @Test
    fun buildRows_resolvesEffectiveTitleServiceFallbackForNonWeb() {
        val rows = RecentEntriesWidgetRules.buildRows(
            listOf(
                input(
                    entryId = 1L,
                    createdAt = 1L,
                    serviceType = ServiceType.YOUTUBE,
                    normalizedHost = "youtube.com",
                ),
            ),
        )
        assertEquals("YouTubeのリンク", rows[0].title)
    }

    @Test
    fun buildRows_resolvesEffectiveTitleWebServiceFallbackUsesHost() {
        // serviceType=WEB のとき effectiveTitle は normalizedHost を使う（「Webサイトのリンク」ではない）。
        val rows = RecentEntriesWidgetRules.buildRows(
            listOf(
                input(
                    entryId = 1L,
                    createdAt = 1L,
                    serviceType = ServiceType.WEB,
                    normalizedHost = "example.com",
                ),
            ),
        )
        assertEquals("example.com", rows[0].title)
    }

    @Test
    fun buildRows_resolvesEffectiveTitleHostFallbackForWeb() {
        val rows = RecentEntriesWidgetRules.buildRows(
            listOf(input(entryId = 1L, createdAt = 1L, normalizedHost = "example.com")),
        )
        assertEquals("example.com", rows[0].title)
    }

    @Test
    fun buildRows_stableOrderForSameCreatedAt() {
        val rows = RecentEntriesWidgetRules.buildRows(
            listOf(
                input(entryId = 2L, createdAt = 100L, userTitle = "B"),
                input(entryId = 1L, createdAt = 100L, userTitle = "A"),
            ),
        )
        // 同一createdAtは入力順を維持（sortedByDescending は安定ソート）。
        assertEquals(listOf(2L, 1L), rows.map { it.entryId })
    }

    @Test
    fun isEmptyState_falseForNormalRows() {
        val rows = RecentEntriesWidgetRules.buildRows(
            listOf(input(entryId = 1L, createdAt = 1L, userTitle = "タイトル")),
        )
        assertFalse(RecentEntriesWidgetRules.isEmptyState(rows))
    }

    @Test
    fun buildRows_doesNotIncludeUrlsOrMemos() {
        // 入力自体がURL・メモを持たない構造であり、出力はタイトルのみ。
        val rows = RecentEntriesWidgetRules.buildRows(
            listOf(
                input(entryId = 1L, createdAt = 1L, userTitle = "タイトル"),
            ),
        )
        assertEquals(listOf("タイトル"), rows.map { it.title })
    }
}
