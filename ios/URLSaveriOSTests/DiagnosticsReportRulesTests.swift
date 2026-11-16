import XCTest

/// 項目D: 端末内で完結するクラッシュ／診断レポートの整形ルール検証。
///
/// - 診断情報に個人データ（保存URL・メモ・メールアドレス等）が含まれないことの検証を含む。
/// - 自動送信はしない（検証対象はあくまで生成内容）。
final class DiagnosticsReportRulesTests: XCTestCase {

    // MARK: - crashLogLine

    func testCrashLogLineFormatsClassifierMessageAndFirstThreeFrames() {
        let line = DiagnosticsReportRules.crashLogLine(
            throwableClassifier: "java.lang.IllegalStateException",
            message: "予期しない状態です",
            stackFrames: [
                "jp.mimac.urlsaver.ui.DetailScreenKt.render(DetailScreen.kt:42)",
                "jp.mimac.urlsaver.ui.DetailViewModel.load(DetailViewModel.kt:88)",
                "jp.mimac.urlsaver.data.UrlRepository.find(UrlRepository.kt:120)",
                "jp.mimac.urlsaver.worker.FetchWorker.run(FetchWorker.kt:31)",
            ],
            atEpochMillis: 1_770_000_000_000
        )
        XCTAssertTrue(line.hasPrefix("2026-"))
        XCTAssertTrue(line.contains("java.lang.IllegalStateException"))
        XCTAssertTrue(line.contains("予期しない状態です"))
        XCTAssertTrue(line.contains("DetailScreenKt.render(DetailScreen.kt:42)"))
        XCTAssertTrue(line.contains("DetailViewModel.load(DetailViewModel.kt:88)"))
        XCTAssertTrue(line.contains("UrlRepository.find(UrlRepository.kt:120)"))
        XCTAssertFalse(line.contains("FetchWorker.run(FetchWorker.kt:31)"))
    }

    func testCrashLogLineTruncatesLongMessagePreview() {
        let longMessage = String(repeating: "あ", count: 500)
        let line = DiagnosticsReportRules.crashLogLine(
            throwableClassifier: "java.lang.RuntimeException",
            message: longMessage,
            stackFrames: [],
            atEpochMillis: 0
        )
        // メッセージは冒頭120字まで。
        XCTAssertTrue(line.contains(String(repeating: "あ", count: 120)))
        XCTAssertFalse(line.contains(String(repeating: "あ", count: 121)))
        // 行全体は300字以下。
        XCTAssertTrue(line.count <= 300)
    }

    func testCrashLogLineCutsMessageAtPersonalDataMarker() {
        let line = DiagnosticsReportRules.crashLogLine(
            throwableClassifier: "java.lang.IllegalArgumentException",
            message: "入力が不正です memo=秘密のメモ内容がここに出る",
            stackFrames: [],
            atEpochMillis: 0
        )
        XCTAssertFalse(line.contains("秘密のメモ内容"))
        XCTAssertFalse(line.contains("memo="))
        XCTAssertTrue(line.contains("入力が不正です"))
    }

    func testCrashLogLineCutsMessageAtUrlMarker() {
        let line = DiagnosticsReportRules.crashLogLine(
            throwableClassifier: "java.io.IOException",
            message: "取得に失敗しました url=https://example.com/private/article",
            stackFrames: [],
            atEpochMillis: 0
        )
        XCTAssertFalse(line.contains("https://example.com/private/article"))
        XCTAssertFalse(line.contains("url=https"))
        XCTAssertTrue(line.contains("取得に失敗しました"))
    }

    func testCrashLogLineOmitsBlankMessage() {
        let line = DiagnosticsReportRules.crashLogLine(
            throwableClassifier: "java.lang.NullPointerException",
            message: nil,
            stackFrames: ["jp.mimac.urlsaver.Foo.bar(Foo.kt:1)"],
            atEpochMillis: 1_000
        )
        XCTAssertFalse(line.contains("null"))
        XCTAssertFalse(line.contains(":  "))
        XCTAssertTrue(line.contains("java.lang.NullPointerException"))
        XCTAssertTrue(line.contains("Foo.bar(Foo.kt:1)"))
    }

    // MARK: - appendCrashLog

    func testAppendCrashLogReturnsSameListWhenUnderLimit() {
        let existing = ["a", "b", "c"]
        XCTAssertEqual(DiagnosticsReportRules.appendCrashLog(existing: existing, newLine: "d"), ["a", "b", "c", "d"])
    }

    func testAppendCrashLogDropsOldestWhenOverLimit() {
        let existing = (1...DiagnosticsReportRules.maxLogEntries).map { "line\($0)" }
        let next = DiagnosticsReportRules.appendCrashLog(existing: existing, newLine: "newest")
        XCTAssertEqual(next.count, DiagnosticsReportRules.maxLogEntries)
        XCTAssertEqual(next.last, "newest")
        XCTAssertFalse(next.contains("line1"))
        XCTAssertTrue(next.contains("line2"))
    }

    // MARK: - diagnosticReportBody

    func testDiagnosticReportBodyContainsAppAndDeviceSections() {
        let body = DiagnosticsReportRules.diagnosticReportBody(
            appName: "りんばむ",
            appVersion: "1.0.27",
            osName: "iOS",
            osVersion: "18",
            deviceModel: "iPhone16,2",
            localeTag: "ja-JP",
            crashLogLines: [],
            generatedAtEpochMillis: 1_770_000_000_000
        )
        XCTAssertTrue(body.contains("■ アプリ"))
        XCTAssertTrue(body.contains("りんばむ 1.0.27"))
        XCTAssertTrue(body.contains("■ 端末環境"))
        XCTAssertTrue(body.contains("OS: iOS 18"))
        XCTAssertTrue(body.contains("端末: iPhone16,2"))
        XCTAssertTrue(body.contains("地域設定: ja-JP"))
        XCTAssertTrue(body.contains("作成日時:"))
    }

    func testDiagnosticReportBodyShowsEmptyMessageWhenNoCrashLog() {
        let body = DiagnosticsReportRules.diagnosticReportBody(
            appName: "りんばむ",
            appVersion: "1.0.27",
            osName: "iOS",
            osVersion: "18",
            deviceModel: "iPhone16,2",
            localeTag: nil,
            crashLogLines: [],
            generatedAtEpochMillis: 0
        )
        XCTAssertTrue(body.contains("■ 直近のエラーログ（クラッシュ・異常終了の記録、新しい順）"))
        XCTAssertTrue(body.contains("記録はありません"))
        XCTAssertFalse(body.contains("地域設定"))
    }

    func testDiagnosticReportBodyListsCrashLogsNewestFirst() {
        let body = DiagnosticsReportRules.diagnosticReportBody(
            appName: "りんばむ",
            appVersion: "1.0.27",
            osName: "iOS",
            osVersion: "18",
            deviceModel: "iPhone16,2",
            localeTag: nil,
            crashLogLines: ["oldest-line", "middle-line", "newest-line"],
            generatedAtEpochMillis: 0
        )
        let newestIndex = body.range(of: "newest-line")!.lowerBound
        let middleIndex = body.range(of: "middle-line")!.lowerBound
        let oldestIndex = body.range(of: "oldest-line")!.lowerBound
        XCTAssertTrue(newestIndex < middleIndex && middleIndex < oldestIndex)
    }

    func testDiagnosticReportBodyTruncatesDeviceName() {
        let body = DiagnosticsReportRules.diagnosticReportBody(
            appName: "りんばむ",
            appVersion: "1.0.27",
            osName: "iOS",
            osVersion: "18",
            deviceModel: String(repeating: "あ", count: 100),
            localeTag: nil,
            crashLogLines: [],
            generatedAtEpochMillis: 0
        )
        XCTAssertTrue(body.contains("端末: " + String(repeating: "あ", count: 30)))
        XCTAssertFalse(body.contains("端末: " + String(repeating: "あ", count: 31)))
    }

    func testDiagnosticReportBodyUnknownDeviceNameWhenBlank() {
        let body = DiagnosticsReportRules.diagnosticReportBody(
            appName: "りんばむ",
            appVersion: "1.0.27",
            osName: "iOS",
            osVersion: "18",
            deviceModel: "   ",
            localeTag: nil,
            crashLogLines: [],
            generatedAtEpochMillis: 0
        )
        XCTAssertTrue(body.contains("端末: 不明"))
    }

    // MARK: - 個人データ非含有の総合検証

    func testDiagnosticReportBodyNeverContainsPersonalDataEvenWhenCrashLogHasIt() {
        // 万一ログ行に個人データが紛れ込んだ場合でも、診断情報側で打ち切られること。
        let body = DiagnosticsReportRules.diagnosticReportBody(
            appName: "りんばむ",
            appVersion: "1.0.27",
            osName: "iOS",
            osVersion: "18",
            deviceModel: "iPhone16,2",
            localeTag: "ja-JP",
            crashLogLines: [
                "2026-01-01T00:00:00Z NSException: failed url=https://private.example.net/secret",
                "2026-01-02T00:00:00Z NSException: failed memo=だれにも見せないメモ",
                "2026-01-03T00:00:00Z NSException: failed user@domain.example password=hunter2",
            ],
            generatedAtEpochMillis: 0
        )
        XCTAssertFalse(body.contains("https://private.example.net/secret"))
        XCTAssertFalse(body.contains("memo=だれにも見せないメモ"))
        XCTAssertFalse(body.contains("user@domain.example"))
        XCTAssertFalse(body.contains("password=hunter2"))
        XCTAssertFalse(body.contains("hunter2"))
    }

    func testCrashLogLineNeverContainsUserEmailEvenInClassifier() {
        let line = DiagnosticsReportRules.crashLogLine(
            throwableClassifier: "NSException user@gmail.com が発生しました",
            message: nil,
            stackFrames: [],
            atEpochMillis: 0
        )
        XCTAssertFalse(line.contains("user@gmail.com"))
    }
}
