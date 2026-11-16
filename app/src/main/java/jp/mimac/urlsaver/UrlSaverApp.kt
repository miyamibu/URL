package jp.mimac.urlsaver

import android.app.Application
import android.util.Log
import androidx.work.Configuration
import jp.mimac.urlsaver.ads.AdsManager
import jp.mimac.urlsaver.app.AppContainer
import jp.mimac.urlsaver.app.CrashLogInstaller
import jp.mimac.urlsaver.data.AppDatabase

class UrlSaverApp : Application(), Configuration.Provider {
    val container: AppContainer by lazy { AppContainer(this) }

    override val workManagerConfiguration: Configuration
        get() = Configuration.Builder()
            .setMinimumLoggingLevel(if (BuildConfig.DEBUG) Log.DEBUG else Log.INFO)
            .setWorkerFactory(container.workerFactory)
            .build()

    override fun onCreate() {
        super.onCreate()
        FirstRunOnboardingStore.initialize(
            context = this,
            hadExistingDatabaseBeforeStartup = getDatabasePath(AppDatabase.DATABASE_NAME).exists(),
        )
        container
        AdsManager.initialize(this)
        // 項目D: 未捕獲例外を端末内ログに残し、既定のクラッシュ処理へ委譲する。
        // 記録は例外シグネチャのみ（個人データなし）。自動送信はしない。
        CrashLogInstaller.install(this)
    }
}
