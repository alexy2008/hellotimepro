package pro.hellotime.android.util

import java.time.Instant
import java.time.ZoneOffset

fun String.codePointLength(): Int = codePointCount(0, length)

fun String.limitedTo(limit: Int): String =
    if (codePointLength() <= limit) this else substring(0, offsetByCodePoints(0, limit))

fun String.capsuleCode(): String = buildString {
    for (char in this@capsuleCode) {
        if (char in 'a'..'z' || char in 'A'..'Z' || char in '0'..'9') append(char.uppercaseChar())
        if (length == 8) break
    }
}

private val nicknamePattern = Regex("[\\p{L}\\p{N}_-]+")
fun String.validNickname(): Boolean = codePointLength() in 2..20 && matches(nicknamePattern)

fun String.validNewPassword(): Boolean =
    codePointLength() in 8..128 && any { it in 'A'..'Z' || it in 'a'..'z' } && any { it in '0'..'9' }

fun latestOpening(now: Instant): Instant = now.atZone(ZoneOffset.UTC).plusYears(10).toInstant()

fun validOpening(value: Instant, now: Instant = Instant.now()): Boolean =
    value > now.plusSeconds(60) && value <= latestOpening(now)
