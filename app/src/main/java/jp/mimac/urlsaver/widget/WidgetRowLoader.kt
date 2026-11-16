package jp.mimac.urlsaver.widget

import android.content.Context
import jp.mimac.urlsaver.UrlSaverApp
import jp.mimac.urlsaver.data.RecentEntryWidgetProjection
import jp.mimac.urlsaver.data.asWidgetInput
import jp.mimac.urlsaver.domain.WidgetEntryInput

/**
 * 項目E: ウィジェット行の読み出し窓口。
 * ウィジェットプロセスから Room への到達点を隔離する（差し替え可能な internal インターフェース）。
 */
internal interface WidgetRowLoader {
    suspend fun loadRecentEntries(limit: Int): List<WidgetEntryInput>

    companion object {
        fun from(context: Context): WidgetRowLoader {
            val app = context.applicationContext as? UrlSaverApp
            if (app != null) return AppWidgetRowLoader(app)
            return EmptyWidgetRowLoader
        }
    }
}

private class AppWidgetRowLoader(private val app: UrlSaverApp) : WidgetRowLoader {
    override suspend fun loadRecentEntries(limit: Int): List<WidgetEntryInput> {
        val projections: List<RecentEntryWidgetProjection> =
            app.container.repository.loadRecentEntriesForWidget(limit)
        return projections.map(RecentEntryWidgetProjection::asWidgetInput)
    }
}

private object EmptyWidgetRowLoader : WidgetRowLoader {
    override suspend fun loadRecentEntries(limit: Int): List<WidgetEntryInput> = emptyList()
}
