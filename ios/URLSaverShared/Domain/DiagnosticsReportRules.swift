import Foundation

/// 項目D: 診断情報に載せる端末環境の値。UI層で埋めて共有する。
/// 個人データは含めない（OS名・OS版・機種名・地域設定のみ）。
struct DeviceDiagnosticsInfo: Equatable, Sendable {
    var osName: String?
    var osVersion: String?
    var deviceModel: String?
    var localeTag: String?

    init(
        osName: String? = nil,
        osVersion: String? = nil,
        deviceModel: String? = nil,
        localeTag: String? = nil
    ) {
        self.osName = osName
        self.osVersion = osVersion
        self.deviceModel = deviceModel
        self.localeTag = localeTag
    }
}

/// 項目D: 端末内で完結するクラッシュ／診断レポートの純粋な整形ルール。
///
/// - 診断情報には個人データ（保存URL・メモ・タグ名・メールアドレス等）を一切含めない。
///   ログ行は例外シグネチャ（例外クラス名、メッセージ冒頭、スタック冒頭）だけに制限する。
/// - 自動送信はしない。ユーザーが内容を確認し、コピーして自分で問い合わせに貼り付ける。
/// - オフラインで動作する（端末内の記録だけを使う）。
enum DiagnosticsReportRules {
    /// 1行のログに残すスタックフレームの最大数。
    static let stackFramesPerEntry = 3

    /// 保持するログ行の最大数（超過分は古い方から破棄）。
    static let maxLogEntries = 20

    /// 例外メッセージの冒頭だけを残す長さ。
    private static let messagePreviewLength = 120

    /// ログ1行の全体長上限（誤った巨大入力が個人データを運ばないようにする最後の柵）。
    private static let lineMaxLength = 300

    /// 例外クラス名の長さ上限。
    private static let classifierMaxLength = 60

    /// 端末名（機種文字列）の長さ上限。
    private static let deviceNameMaxLength = 30

    /// 個人データ由来になりうる観測名を検出するためのキーワード（小文字比較）。
    private static let personalDataMarkers: [String] = [
        "url=", "url:", "memo", "title=", "user@", "@gmail", "@icloud",
        "password", "accesstoken", "authtoken", "cookie",
    ]

    /// スタック行から「クラス.メソッド(ファイル:行)」の位置部分だけを取り出す区切り。
    private static let stackFrameFilter = try? NSRegularExpression(pattern: "[^\\s(]+\\(.*\\)")

    /// クラッシュ1件を1ログ行に整形する。ここに入ったものだけが端末内に残る。
    /// 入力の内容如何で個人データが紛れ込まないよう、メッセージは検疫を通す。
    static func crashLogLine(
        throwableClassifier: String,
        message: String?,
        stackFrames: [String],
        atEpochMillis: Int64
    ) -> String {
        let classifier = sanitize(String(throwableClassifier.prefix(classifierMaxLength)))
        let normalizedMessage = normalizeWhitespace(message ?? "")
        let messagePreview = sanitize(String(normalizedMessage.prefix(messagePreviewLength)))
        let frames = stackFrames
            .compactMap { frame -> String? in
                guard let regex = stackFrameFilter else { return nil }
                let range = NSRange(frame.startIndex..., in: frame)
                guard let match = regex.firstMatch(in: frame, range: range),
                      let matched = Range(match.range, in: frame) else { return nil }
                return String(frame[matched])
            }
            .prefix(stackFramesPerEntry)
            .joined(separator: " ")
        let timestamp = isoTimestampString(forEpochMillis: atEpochMillis)
        var line = timestamp
        line += " "
        line += classifier
        if !messagePreview.isEmpty {
            line += ": "
            line += messagePreview
        }
        if !frames.isEmpty {
            line += " @ "
            line += frames
        }
        return String(line.prefix(lineMaxLength))
    }

    /// 診断情報の本文を組み立てる。問い合わせフォームにそのまま貼れる形。
    /// 個人データは含めない（含められない構造にしている）。
    static func diagnosticReportBody(
        appName: String,
        appVersion: String,
        osName: String,
        osVersion: String,
        deviceModel: String,
        localeTag: String?,
        crashLogLines: [String],
        generatedAtEpochMillis: Int64
    ) -> String {
        var lines: [String] = []
        lines.append("■ アプリ")
        lines.append("\(appName) \(appVersion)")
        lines.append("■ 端末環境")
        lines.append("OS: \(osName) \(osVersion)")
        lines.append("端末: \(sanitizeDeviceName(deviceModel))")
        if let localeTag = localeTag, !localeTag.trimmingCharacters(in: .whitespaces).isEmpty {
            lines.append("地域設定: \(localeTag)")
        }
        lines.append("■ 直近のエラーログ（クラッシュ・異常終了の記録、新しい順）")
        if crashLogLines.isEmpty {
            lines.append("記録はありません")
        } else {
            for line in crashLogLines.reversed() {
                lines.append("- \(sanitize(line))")
            }
        }
        lines.append("作成日時: \(isoTimestampString(forEpochMillis: generatedAtEpochMillis))")
        return lines.joined(separator: "\n")
    }

    /// ログ保持リストに追記し、上限を超えたら古い方を破棄する。
    /// 保存済みURL・メモ等の個人データは入る経路がないため、ここでは上限管理のみを行う。
    static func appendCrashLog(existing: [String], newLine: String) -> [String] {
        let next = existing + [newLine]
        return next.count <= maxLogEntries ? next : Array(next.suffix(maxLogEntries))
    }

    /// 例外メッセージの検疫。個人データの手がかりキーワードを含む行は打ち切る。
    private static func sanitize(_ rawLine: String) -> String {
        var cutIndex: String.Index?
        for marker in personalDataMarkers {
            if let range = rawLine.range(of: marker, options: .caseInsensitive) {
                if cutIndex == nil || range.lowerBound < cutIndex! {
                    cutIndex = range.lowerBound
                }
            }
        }
        guard let index = cutIndex else { return rawLine }
        // マーカー以降を削除し、個人データが流出しないように断ち切る。
        if index == rawLine.startIndex { return "" }
        return String(rawLine[rawLine.startIndex..<index]).trimmingCharacters(in: .whitespaces)
    }

    private static func normalizeWhitespace(_ raw: String) -> String {
        return raw
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// 端末名（機種文字列）に長さ上限を設ける。
    private static func sanitizeDeviceName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "不明" }
        return String(trimmed.prefix(deviceNameMaxLength))
    }

    private static func isoTimestampString(forEpochMillis millis: Int64) -> String {
        let date = Date(timeIntervalSince1970: Double(millis) / 1000.0)
        let formatter = ISO8601DateFormatter()
        return formatter.string(from: date)
    }
}
