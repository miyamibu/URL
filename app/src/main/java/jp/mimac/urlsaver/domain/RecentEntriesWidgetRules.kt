package jp.mimac.urlsaver.domain

/**
 * 項目E: ホーム画面ウィジェットへ渡すデータの純粋な整形ルール。
 *
 * - ウィジェットは「最近保存した数件のタイトル一覧」だけを扱う。
 *   保存URL・メモ等の個人データを行に含めない（タイトルのみ）。
 * - 表示タイトルはアプリ本体の effectiveTitle 規則と同じものを使う。
 * - データが空のときは「保存はまだありません」の1行を表示する。
 */
object RecentEntriesWidgetRules {
    /** ウィジェットに表示する最大行数（最小構成）。 */
    const val MAX_ROWS = 4

    /** 1行のタイトルの最大文字数。 */
    const val TITLE_MAX_LENGTH = 40

    /** データが空のときの1行。 */
    const val EMPTY_MESSAGE = "保存はまだありません"

    /** ウィジェット行。entryId はタップ時の詳細遷移に使う。 */
    data class WidgetRow(
        val entryId: Long,
        val title: String,
    )

    /**
     * 最近順（新しい createdAt が先頭）のエントリからウィジェット行を作る。
     * - 表示件数は [MAX_ROWS] まで。
     * - タイトルは effectiveTitle 規則で解決し、[TITLE_MAX_LENGTH] 文字で切る。
     * - 入力が空のときは空状態の1行（entryId = 0）を返す。
     */
    fun buildRows(
        entries: List<WidgetEntryInput>,
        maxRows: Int = MAX_ROWS,
    ): List<WidgetRow> {
        if (entries.isEmpty()) {
            return listOf(WidgetRow(entryId = 0L, title = EMPTY_MESSAGE))
        }
        return entries
            .sortedByDescending { entry -> entry.createdAt }
            .take(maxRows.coerceAtLeast(1))
            .map { entry ->
                WidgetRow(
                    entryId = entry.entryId,
                    title = displayTitle(entry).take(TITLE_MAX_LENGTH),
                )
            }
    }

    /** データが空かどうか（空状態の表示に使う）。 */
    fun isEmptyState(rows: List<WidgetRow>): Boolean {
        return rows.singleOrNull()?.title == EMPTY_MESSAGE
    }

    private fun displayTitle(entry: WidgetEntryInput): String {
        return UrlRules.effectiveTitle(
            userTitle = entry.userTitle,
            fetchedTitle = entry.fetchedTitle,
            serviceType = entry.serviceType,
            normalizedHost = entry.normalizedHost,
        )
    }
}

/** ウィジェット行の生成に必要な最小限の入力（個人データはURL・メモを含まない）。 */
data class WidgetEntryInput(
    val entryId: Long,
    val userTitle: String?,
    val fetchedTitle: String?,
    val serviceType: ServiceType,
    val normalizedHost: String,
    val createdAt: Long,
)
