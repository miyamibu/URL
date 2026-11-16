package jp.mimac.urlsaver.data

import android.content.Context
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.emptyPreferences
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import jp.mimac.urlsaver.domain.DiagnosticsReportRules
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.map
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.serializer
import kotlinx.serialization.json.Json
import java.io.IOException

/**
 * 項目D: クラッシュ・異常終了の記録を端末内（DataStore）に残すストア。
 *
 * - 記録するのは [DiagnosticsReportRules.crashLogLine] が整形した例外シグネチャ行のみ。
 *   保存URL・メモ等の個人データは記録経路に入らない。
 * - 自動送信はしない。読み出しは診断情報の確認・共有UIからユーザー操作でのみ行う。
 * - 端末内保存のためオフラインで動作する。
 */
interface CrashLogStore {
    fun observeCrashLogLines(): Flow<List<String>>
    suspend fun appendCrashLine(line: String)
}

class DataStoreCrashLogStore(
    context: Context,
) : CrashLogStore {
    private val appContext = context.applicationContext
    private val json = Json { ignoreUnknownKeys = true }
    private val listSerializer = ListSerializer(String.serializer())

    override fun observeCrashLogLines(): Flow<List<String>> {
        return appContext.crashLogDataStore.data
            .catch { error ->
                if (error is IOException) {
                    emit(emptyPreferences())
                } else {
                    throw error
                }
            }
            .map { preferences ->
                decodeLines(preferences[CRASH_LOG_LINES_KEY])
            }
    }

    override suspend fun appendCrashLine(line: String) {
        appContext.crashLogDataStore.edit { preferences ->
            val current = decodeLines(preferences[CRASH_LOG_LINES_KEY])
            preferences[CRASH_LOG_LINES_KEY] = encodeLines(
                DiagnosticsReportRules.appendCrashLog(current, line),
            )
        }
    }

    private fun decodeLines(raw: String?): List<String> {
        if (raw.isNullOrBlank()) return emptyList()
        return runCatching { json.decodeFromString(listSerializer, raw) }
            .getOrDefault(emptyList())
            .takeLast(DiagnosticsReportRules.MAX_LOG_ENTRIES)
    }

    private fun encodeLines(lines: List<String>): String {
        return json.encodeToString(listSerializer, lines)
    }

    private companion object {
        val CRASH_LOG_LINES_KEY = stringPreferencesKey("crash_log_lines")
    }
}

private val Context.crashLogDataStore by preferencesDataStore(name = "crash_log_preferences")
