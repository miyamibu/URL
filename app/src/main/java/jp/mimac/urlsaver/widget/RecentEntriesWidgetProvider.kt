package jp.mimac.urlsaver.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.RemoteViews
import jp.mimac.urlsaver.MainActivity
import jp.mimac.urlsaver.R
import jp.mimac.urlsaver.data.EXTRA_DEEP_LINK_ENTRY_ID
import jp.mimac.urlsaver.data.EXTRA_MAIN_INTENT_EVENT_TOKEN
import jp.mimac.urlsaver.domain.RecentEntriesWidgetRules
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import java.util.UUID

/**
 * 項目E: ホーム画面ウィジェット（最小構成）。
 *
 * - 最近保存した数件のタイトル一覧を RemoteViews で表示する（Glance 等の新規依存は使わない）。
 * - 行タップで該当エントリの詳細を開く（MainActivity へ extras 付きで起動し、
 *   既存の consumeDeepLinkIntent 導線で NavigateToDetail する）。
 * - データが空のときは「保存はまだありません」の1行を表示する。
 * - ウィジェットはタイトルのみ扱う。保存URL・メモ等の個人データは表示しない。
 */
class RecentEntriesWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        val rows = loadWidgetRows(context)
        val views = buildRemoteViews(context, rows)
        for (appWidgetId in appWidgetIds) {
            views.setOnClickPendingIntent(R.id.widget_root, appLaunchPendingIntent(context))
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle?,
    ) {
        val rows = loadWidgetRows(context)
        val views = buildRemoteViews(context, rows)
        views.setOnClickPendingIntent(R.id.widget_root, appLaunchPendingIntent(context))
        appWidgetManager.updateAppWidget(appWidgetId, views)
    }

    internal fun loadWidgetRows(context: Context): List<RecentEntriesWidgetRules.WidgetRow> {
        return runCatching {
            runBlocking(Dispatchers.IO) {
                val loader = WidgetRowLoader.from(context)
                val inputs = loader.loadRecentEntries(RecentEntriesWidgetRules.MAX_ROWS)
                RecentEntriesWidgetRules.buildRows(inputs)
            }
        }.getOrDefault(
            listOf(RecentEntriesWidgetRules.WidgetRow(entryId = 0L, title = RecentEntriesWidgetRules.EMPTY_MESSAGE)),
        )
    }

    internal fun buildRemoteViews(context: Context, rows: List<RecentEntriesWidgetRules.WidgetRow>): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.recent_entries_widget)
        val viewIds = intArrayOf(
            R.id.widget_row_0,
            R.id.widget_row_1,
            R.id.widget_row_2,
            R.id.widget_row_3,
        )
        for (index in viewIds.indices) {
            val viewId = viewIds[index]
            val row = rows.getOrNull(index)
            if (row == null) {
                views.setViewVisibility(viewId, android.view.View.GONE)
                continue
            }
            views.setViewVisibility(viewId, android.view.View.VISIBLE)
            views.setTextViewText(viewId, row.title)
            if (RecentEntriesWidgetRules.isEmptyState(rows)) {
                // 空状態の1行はアプリ起動導線だけを提供する。
                views.setOnClickPendingIntent(viewId, appLaunchPendingIntent(context))
            } else if (row.entryId != 0L) {
                views.setOnClickPendingIntent(viewId, entryDetailPendingIntent(context, row.entryId))
            }
        }
        return views
    }

    private fun appLaunchPendingIntent(context: Context): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        return PendingIntent.getActivity(
            context,
            REQUEST_CODE_APP_LAUNCH,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun entryDetailPendingIntent(context: Context, entryId: Long): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_DEEP_LINK_ENTRY_ID, entryId)
            putExtra(EXTRA_MAIN_INTENT_EVENT_TOKEN, UUID.randomUUID().toString())
        }
        return PendingIntent.getActivity(
            context,
            (REQUEST_CODE_ENTRY_BASE + entryId.toInt()).let { requestCode ->
                if (requestCode >= 0) requestCode else REQUEST_CODE_APP_LAUNCH
            },
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private companion object {
        const val REQUEST_CODE_APP_LAUNCH = 0xE01
        const val REQUEST_CODE_ENTRY_BASE = 0x1000
    }
}
