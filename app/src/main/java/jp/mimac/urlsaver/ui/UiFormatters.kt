package jp.mimac.urlsaver.ui

import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * 項目F: 表示用の日付・時刻書式は端末の既定ロケールに追従させる。
 * ロケールは実行中に変わりうるため、formatter は呼び出しごとに現在の
 * Locale.getDefault() で生成する（静的キャッシュは ConstantLocale の
 * 正確性問題を起こす）。
 */
private fun timeFormatter(): DateTimeFormatter = DateTimeFormatter.ofPattern("HH:mm", Locale.getDefault())

private fun monthDayFormatter(): DateTimeFormatter = DateTimeFormatter.ofPattern("M/d", Locale.getDefault())

private fun yearMonthDayFormatter(): DateTimeFormatter = DateTimeFormatter.ofPattern("yyyy/M/d", Locale.getDefault())

private fun fullDateTimeFormatter(): DateTimeFormatter =
    DateTimeFormatter.ofPattern("yyyy/M/d HH:mm", Locale.getDefault())

fun formatTimestamp(
    epochMillis: Long,
    zoneId: ZoneId = ZoneId.systemDefault(),
    nowEpochMillis: Long = Instant.now().toEpochMilli(),
): String {
    val target = Instant.ofEpochMilli(epochMillis).atZone(zoneId)
    val now = Instant.ofEpochMilli(nowEpochMillis).atZone(zoneId)
    return when {
        target.toLocalDate() == now.toLocalDate() -> target.format(timeFormatter())
        target.year == now.year -> target.format(monthDayFormatter())
        else -> target.format(yearMonthDayFormatter())
    }
}

fun formatDetailDateTime(
    epochMillis: Long,
    zoneId: ZoneId = ZoneId.systemDefault(),
): String {
    val target = Instant.ofEpochMilli(epochMillis).atZone(zoneId)
    return target.format(fullDateTimeFormatter())
}
