package jp.mimac.urlsaver.app

import android.content.Context
import jp.mimac.urlsaver.UrlSaverApp
import jp.mimac.urlsaver.data.CrashLogStore
import jp.mimac.urlsaver.domain.DiagnosticsReportRules
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking

/**
 * 項目D: 未捕獲例外（クラッシュ・異常終了）を端末内ログに記録するインストーラ。
 *
 * - 既定の UncaughtExceptionHandler を置き換えず、前段に記録を挟んで委譲する
 *  （システムのクラッシュ処理・ANR ダイアログの挙動は変えない）。
 * - 記録するのは [DiagnosticsReportRules.crashLogLine] の例外シグネチャ行のみ。
 *   保存URL・メモ等の個人データは記録経路に入らない。
 * - DataStore への書き込みはクラッシュ時に間に合わないことがあるため、
 *   同期的に書く（クラッシュ時なので runBlocking が許容される唯一の場面）。
 * - 自動送信はしない。
 */
object CrashLogInstaller {

    fun install(context: Context) {
        val appContext = context.applicationContext
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, throwable ->
            recordCrash(appContext, thread, throwable)
            previous?.uncaughtException(thread, throwable)
        }
    }

    private fun recordCrash(context: Context, thread: Thread, throwable: Throwable) {
        // 二重クラッシュ・記録中の再クラッシュで無限ループしないよう、失敗は黙殺する。
        runCatching {
            val store = AppContainerAccess.crashLogStore(context)
            val line = DiagnosticsReportRules.crashLogLine(
                throwableClassifier = throwable.javaClass.name,
                message = throwable.message,
                stackFrames = throwable.stackTrace.map { frame -> frame.toString() },
                atEpochMillis = System.currentTimeMillis(),
            )
            runBlocking(Dispatchers.IO) {
                store.appendCrashLine(line)
            }
        }
    }
}

/** クラッシュ経路から DataStore への到達点。テスト差し替え可能な窓口。 */
internal object AppContainerAccess {
    fun crashLogStore(context: Context): CrashLogStore {
        val app = context.applicationContext
        return (app as? UrlSaverApp)?.container?.crashLogStore
            ?: jp.mimac.urlsaver.data.DataStoreCrashLogStore(app)
    }
}
