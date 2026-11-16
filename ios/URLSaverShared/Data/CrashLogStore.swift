import Foundation

/// 項目D: クラッシュ・異常終了の記録を端末内（UserDefaults）に残すストア。
///
/// - 記録するのは `DiagnosticsReportRules.crashLogLine` が整形した例外シグネチャ行のみ。
///   保存URL・メモ等の個人データは記録経路に入らない。
/// - 自動送信はしない。読み出しは診断情報の確認・共有UIからユーザー操作でのみ行う。
/// - 端末内保存のためオフラインで動作する。
enum CrashLogStore {
    private static let linesKey = "rinbam_crash_log_lines"

    /// C関数ポインタから呼べるよう、既存ハンドラは静的領域に保持する。
    /// 登録はアプリ起動時に1回だけ行うため、競合は実質発生しない。
    private nonisolated(unsafe) static var previousUncaughtExceptionHandler: (@convention(c) (NSException) -> Void)?

    static func loadCrashLogLines() -> [String] {
        let raw = UserDefaults.standard.stringArray(forKey: linesKey) ?? []
        return Array(raw.suffix(DiagnosticsReportRules.maxLogEntries))
    }

    static func appendCrashLine(_ line: String) {
        let next = DiagnosticsReportRules.appendCrashLog(
            existing: loadCrashLogLines(),
            newLine: line
        )
        UserDefaults.standard.set(next, forKey: linesKey)
    }

    /// 未捕獲の NSException を端末内ログに記録するハンドラを登録する。
    /// 自動送信はしない。既存ハンドラがあれば処理を戻す（置き換えない）。
    static func installUncaughtExceptionHandler() {
        previousUncaughtExceptionHandler = NSGetUncaughtExceptionHandler()
        NSSetUncaughtExceptionHandler { exception in
            let line = DiagnosticsReportRules.crashLogLine(
                throwableClassifier: exception.name.rawValue,
                message: exception.reason,
                stackFrames: exception.callStackSymbols,
                atEpochMillis: Int64(Date().timeIntervalSince1970 * 1000.0)
            )
            CrashLogStore.appendCrashLine(line)
            CrashLogStore.previousUncaughtExceptionHandler?(exception)
        }
    }

    /// 診断情報に載せる端末環境。OS版・端末種別・地域設定のみ（個人データなし）。
    static func deviceDiagnosticsInfo() -> DeviceDiagnosticsInfo {
        DeviceDiagnosticsInfo(
            osName: "iOS",
            osVersion: osVersionString(),
            deviceModel: machineIdentifier(),
            localeTag: Locale.current.identifier
        )
    }

    private static func osVersionString() -> String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        var parts: [String] = ["\(version.majorVersion)"]
        if version.minorVersion > 0 || version.patchVersion > 0 {
            parts.append("\(version.minorVersion)")
        }
        if version.patchVersion > 0 {
            parts.append("\(version.patchVersion)")
        }
        return parts.joined(separator: ".")
    }

    private static func machineIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        let identifier = mirror.children.reduce(into: "") { result, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            result.append(String(UnicodeScalar(UInt8(bitPattern: value))))
        }
        return identifier.isEmpty ? "不明" : identifier
    }
}
