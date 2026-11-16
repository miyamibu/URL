package jp.mimac.urlsaver

import jp.mimac.urlsaver.domain.DiagnosticsReportRules
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 項目D: 端末内で完結するクラッシュ／診断レポートの整形ルール検証。
 *
 * - 診断情報に個人データ（保存URL・メモ・メールアドレス等）が含まれないことの検証を含む。
 * - 自動送信はしない（検証対象はあくまで生成内容）。
 */
class DiagnosticsReportRulesTest {

    // --- crashLogLine ---

    @Test
    fun crashLogLine_formatsClassifierMessageAndFirstThreeFrames() {
        val line = DiagnosticsReportRules.crashLogLine(
            throwableClassifier = "java.lang.IllegalStateException",
            message = "予期しない状態です",
            stackFrames = listOf(
                "jp.mimac.urlsaver.ui.DetailScreenKt.render(DetailScreen.kt:42)",
                "jp.mimac.urlsaver.ui.DetailViewModel.load(DetailViewModel.kt:88)",
                "jp.mimac.urlsaver.data.UrlRepository.find(UrlRepository.kt:120)",
                "jp.mimac.urlsaver.worker.FetchWorker.run(FetchWorker.kt:31)",
            ),
            atEpochMillis = 1_770_000_000_000L,
        )
        assertTrue(line.startsWith("2026-"))
        assertTrue(line.contains("java.lang.IllegalStateException"))
        assertTrue(line.contains("予期しない状態です"))
        assertTrue(line.contains("DetailScreenKt.render(DetailScreen.kt:42)"))
        assertTrue(line.contains("DetailViewModel.load(DetailViewModel.kt:88)"))
        assertTrue(line.contains("UrlRepository.find(UrlRepository.kt:120)"))
        assertFalse(line.contains("FetchWorker.run(FetchWorker.kt:31)"))
    }

    @Test
    fun crashLogLine_truncatesLongMessagePreview() {
        val longMessage = "あ".repeat(500)
        val line = DiagnosticsReportRules.crashLogLine(
            throwableClassifier = "java.lang.RuntimeException",
            message = longMessage,
            stackFrames = emptyList(),
            atEpochMillis = 0L,
        )
        // メッセージは冒頭120字まで。
        assertTrue(line.contains("あ".repeat(120)))
        assertFalse(line.contains("あ".repeat(121)))
        // 行全体は300字以下。
        assertTrue(line.length <= 300)
    }

    @Test
    fun crashLogLine_cutsMessageAtPersonalDataMarker() {
        val line = DiagnosticsReportRules.crashLogLine(
            throwableClassifier = "java.lang.IllegalArgumentException",
            message = "入力が不正です memo=秘密のメモ内容がここに出る",
            stackFrames = emptyList(),
            atEpochMillis = 0L,
        )
        assertFalse(line.contains("秘密のメモ内容"))
        assertFalse(line.contains("memo="))
        assertTrue(line.contains("入力が不正です"))
    }

    @Test
    fun crashLogLine_cutsMessageAtUrlMarker() {
        val line = DiagnosticsReportRules.crashLogLine(
            throwableClassifier = "java.io.IOException",
            message = "取得に失敗しました url=https://example.com/private/article",
            stackFrames = emptyList(),
            atEpochMillis = 0L,
        )
        assertFalse(line.contains("https://example.com/private/article"))
        assertFalse(line.contains("url=https"))
        assertTrue(line.contains("取得に失敗しました"))
    }

    @Test
    fun crashLogLine_omitsBlankMessage() {
        val line = DiagnosticsReportRules.crashLogLine(
            throwableClassifier = "java.lang.NullPointerException",
            message = null,
            stackFrames = listOf("jp.mimac.urlsaver.Foo.bar(Foo.kt:1)"),
            atEpochMillis = 1_000L,
        )
        assertFalse(line.contains("null"))
        assertFalse(line.contains(":  "))
        assertTrue(line.contains("java.lang.NullPointerException"))
        assertTrue(line.contains("Foo.bar(Foo.kt:1)"))
    }

    // --- appendCrashLog ---

    @Test
    fun appendCrashLog_returnsSameListWhenUnderLimit() {
        val existing = listOf("a", "b", "c")
        assertEquals(listOf("a", "b", "c", "d"), DiagnosticsReportRules.appendCrashLog(existing, "d"))
    }

    @Test
    fun appendCrashLog_dropsOldestWhenOverLimit() {
        val existing = (1..DiagnosticsReportRules.MAX_LOG_ENTRIES).map { "line$it" }
        val next = DiagnosticsReportRules.appendCrashLog(existing, "newest")
        assertEquals(DiagnosticsReportRules.MAX_LOG_ENTRIES, next.size)
        assertEquals("newest", next.last())
        assertFalse(next.contains("line1"))
        assertTrue(next.contains("line2"))
    }

    // --- diagnosticReportBody ---

    @Test
    fun diagnosticReportBody_containsAppAndDeviceSections() {
        val body = DiagnosticsReportRules.diagnosticReportBody(
            appName = "りんばむ",
            appVersion = "1.0.27",
            osName = "Android",
            osVersion = "16",
            deviceModel = "Google Pixel 8",
            localeTag = "ja-JP",
            crashLogLines = emptyList(),
            generatedAtEpochMillis = 1_770_000_000_000L,
        )
        assertTrue(body.contains("■ アプリ"))
        assertTrue(body.contains("りんばむ 1.0.27"))
        assertTrue(body.contains("■ 端末環境"))
        assertTrue(body.contains("OS: Android 16"))
        assertTrue(body.contains("端末: Google Pixel 8"))
        assertTrue(body.contains("地域設定: ja-JP"))
        assertTrue(body.contains("作成日時:"))
    }

    @Test
    fun diagnosticReportBody_showsEmptyMessageWhenNoCrashLog() {
        val body = DiagnosticsReportRules.diagnosticReportBody(
            appName = "りんばむ",
            appVersion = "1.0.27",
            osName = "Android",
            osVersion = "16",
            deviceModel = "Google Pixel 8",
            localeTag = null,
            crashLogLines = emptyList(),
            generatedAtEpochMillis = 0L,
        )
        assertTrue(body.contains("■ 直近のエラーログ（クラッシュ・異常終了の記録、新しい順）"))
        assertTrue(body.contains("記録はありません"))
        assertFalse(body.contains("地域設定"))
    }

    @Test
    fun diagnosticReportBody_listsCrashLogsNewestFirst() {
        val body = DiagnosticsReportRules.diagnosticReportBody(
            appName = "りんばむ",
            appVersion = "1.0.27",
            osName = "Android",
            osVersion = "16",
            deviceModel = "Google Pixel 8",
            localeTag = null,
            crashLogLines = listOf("oldest-line", "middle-line", "newest-line"),
            generatedAtEpochMillis = 0L,
        )
        val newestIndex = body.indexOf("newest-line")
        val middleIndex = body.indexOf("middle-line")
        val oldestIndex = body.indexOf("oldest-line")
        assertTrue(newestIndex >= 0 && middleIndex > newestIndex && oldestIndex > middleIndex)
    }

    @Test
    fun diagnosticReportBody_truncatesDeviceName() {
        val body = DiagnosticsReportRules.diagnosticReportBody(
            appName = "りんばむ",
            appVersion = "1.0.27",
            osName = "Android",
            osVersion = "16",
            deviceModel = "あ".repeat(100),
            localeTag = null,
            crashLogLines = emptyList(),
            generatedAtEpochMillis = 0L,
        )
        assertTrue(body.contains("端末: ${"あ".repeat(30)}"))
        assertFalse(body.contains("端末: ${"あ".repeat(31)}"))
    }

    @Test
    fun diagnosticReportBody_unknownDeviceNameWhenBlank() {
        val body = DiagnosticsReportRules.diagnosticReportBody(
            appName = "りんばむ",
            appVersion = "1.0.27",
            osName = "Android",
            osVersion = "16",
            deviceModel = "   ",
            localeTag = null,
            crashLogLines = emptyList(),
            generatedAtEpochMillis = 0L,
        )
        assertTrue(body.contains("端末: 不明"))
    }

    // --- 個人データ非含有の総合検証 ---

    @Test
    fun diagnosticReportBody_neverContainsPersonalDataEvenWhenCrashLogHasIt() {
        // 万一ログ行に個人データが紛れ込んだ場合でも、診断情報側で打ち切られること。
        val body = DiagnosticsReportRules.diagnosticReportBody(
            appName = "りんばむ",
            appVersion = "1.0.27",
            osName = "Android",
            osVersion = "16",
            deviceModel = "Google Pixel 8",
            localeTag = "ja-JP",
            crashLogLines = listOf(
                "2026-01-01T00:00:00Z java.lang.Exception: failed url=https://private.example.net/secret",
                "2026-01-02T00:00:00Z java.lang.Exception: failed memo=だれにも見せないメモ",
                "2026-01-03T00:00:00Z java.lang.Exception: failed user@domain.example password=hunter2",
            ),
            generatedAtEpochMillis = 0L,
        )
        assertFalse(body.contains("https://private.example.net/secret"))
        assertFalse(body.contains("memo=だれにも見せないメモ"))
        assertFalse(body.contains("user@domain.example"))
        assertFalse(body.contains("password=hunter2"))
        assertFalse(body.contains("hunter2"))
    }

    @Test
    fun crashLogLine_neverContainsUserEmailEvenInClassifier() {
        val line = DiagnosticsReportRules.crashLogLine(
            throwableClassifier = "java.lang.Exception user@gmail.com が発生しました",
            message = null,
            stackFrames = emptyList(),
            atEpochMillis = 0L,
        )
        assertFalse(line.contains("user@gmail.com"))
    }
}
