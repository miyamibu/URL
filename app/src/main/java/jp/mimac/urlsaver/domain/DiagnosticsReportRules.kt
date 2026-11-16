package jp.mimac.urlsaver.domain

/**
 * 項目D: 診断情報に載せる端末環境の値。UI層で埋めて ViewModel へ渡す。
 * 個人データは含めない（OS名・OS版・機種名・地域設定のみ）。
 */
data class DeviceDiagnosticsInfo(
    val osName: String? = null,
    val osVersion: String? = null,
    val deviceModel: String? = null,
    val localeTag: String? = null,
)

/**
 * 項目D: 端末内で完結するクラッシュ／診断レポートの純粋な整形ルール。
 *
 * - 診断情報には個人データ（保存URL・メモ・タグ名・メールアドレス等）を一切含めない。
 *   ログ行は例外シグネチャ（例外クラス名、メッセージ冒頭、スタック冒頭）だけに制限する。
 * - 自動送信はしない。ユーザーが内容を確認し、コピーして自分で問い合わせに貼り付ける。
 * - オフラインで動作する（端末内の記録だけを使う）。
 */
object DiagnosticsReportRules {
    /** 1行のログに残すスタックフレームの最大数。 */
    const val STACK_FRAMES_PER_ENTRY = 3

    /** 保持するログ行の最大数（超過分は古い方から破棄）。 */
    const val MAX_LOG_ENTRIES = 20

    /** 例外メッセージの冒頭だけを残す長さ。 */
    private const val MESSAGE_PREVIEW_LENGTH = 120

    /** ログ1行の全体長上限（誤った巨大入力が個人データを運ばないようにする最後の柵）。 */
    private const val LINE_MAX_LENGTH = 300

    /** 個人データ由来になりうる観測名を検出するためのキーワード（小文字比較）。 */
    private val PERSONAL_DATA_MARKERS = listOf(
        "url=", "url:", "memo", "title=", "user@", "@gmail", "@icloud",
        "password", "accesstoken", "authtoken", "cookie",
    )

    /** スタック行から「クラス.メソッド(ファイル:行)」の位置部分だけを取り出す区切り。 */
    private val STACK_FRAME_FILTER = Regex("""[^\s(]+\(.*\)""")

    /**
     * クラッシュ1件を1ログ行に整形する。ここに入ったものだけが端末内に残る。
     * 入力の内容如何で個人データが紛れ込まないよう、メッセージは検疫を通す。
     */
    fun crashLogLine(
        throwableClassifier: String,
        message: String?,
        stackFrames: List<String>,
        atEpochMillis: Long,
    ): String {
        val classifier = sanitize(throwableClassifier.take(60))
        val messagePreview = sanitize(
            (message ?: "").normalizeWhitespace().take(MESSAGE_PREVIEW_LENGTH),
        )
        val frames = stackFrames
            .mapNotNull { frame -> STACK_FRAME_FILTER.find(frame)?.value }
            .take(STACK_FRAMES_PER_ENTRY)
            .joinToString(" ")
        val timestamp = java.time.Instant.ofEpochMilli(atEpochMillis).toString()
        val base = buildString {
            append(timestamp)
            append(" ")
            append(classifier)
            if (messagePreview.isNotBlank()) {
                append(": ")
                append(messagePreview)
            }
            if (frames.isNotBlank()) {
                append(" @ ")
                append(frames)
            }
        }
        return base.take(LINE_MAX_LENGTH)
    }

    /**
     * 診断情報の本文を組み立てる。問い合わせフォームにそのまま貼れる形。
     * 個人データは含めない（含められない構造にしている）。
     */
    fun diagnosticReportBody(
        appName: String,
        appVersion: String,
        osName: String,
        osVersion: String,
        deviceModel: String,
        localeTag: String?,
        crashLogLines: List<String>,
        generatedAtEpochMillis: Long,
    ): String {
        val lines = mutableListOf<String>()
        lines.add("■ アプリ")
        lines.add("$appName $appVersion")
        lines.add("■ 端末環境")
        lines.add("OS: $osName $osVersion")
        lines.add("端末: ${sanitizeDeviceName(deviceModel)}")
        localeTag?.takeIf { it.isNotBlank() }?.let { lines.add("地域設定: $it") }
        lines.add("■ 直近のエラーログ（クラッシュ・異常終了の記録、新しい順）")
        if (crashLogLines.isEmpty()) {
            lines.add("記録はありません")
        } else {
            crashLogLines.asReversed().forEach { line ->
                lines.add("- ${sanitize(line)}")
            }
        }
        lines.add("作成日時: ${java.time.Instant.ofEpochMilli(generatedAtEpochMillis)}")
        return lines.joinToString("\n")
    }

    /**
     * ログ保持リストに追記し、上限を超えたら古い方を破棄する。
     * 保存済みURL・メモ等の個人データは入る経路がないため、ここでは上限管理のみを行う。
     */
    fun appendCrashLog(existing: List<String>, newLine: String): List<String> {
        val next = existing + newLine
        return if (next.size <= MAX_LOG_ENTRIES) next else next.takeLast(MAX_LOG_ENTRIES)
    }

    /** 例外メッセージの検疫。個人データの手がかりキーワードを含む行は打ち切る。 */
    private fun sanitize(rawLine: String): String {
        val lower = rawLine.lowercase()
        val markerIndex = PERSONAL_DATA_MARKERS.indexOfFirst { marker -> lower.contains(marker) }
        if (markerIndex < 0) return rawLine
        // マーカー以降を削除し、個人データが流出しないように断ち切る
        val marker = PERSONAL_DATA_MARKERS[markerIndex]
        val index = lower.indexOf(marker)
        return if (index <= 0) "" else rawLine.take(index).trimEnd()
    }

    private fun String.normalizeWhitespace(): String {
        return replace(Regex("\\s+"), " ").trim()
    }

    /** 端末名（機種文字列）に長さ上限を設ける。 */
    private fun sanitizeDeviceName(raw: String): String {
        val trimmed = raw.trim()
        if (trimmed.isBlank()) return "不明"
        return trimmed.take(30)
    }
}
