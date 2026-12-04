package pro.hellotime.android.theme

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.colorspace.ColorSpaces
import kotlin.math.cos
import kotlin.math.sin

/** FNV-1a 色相和 OKLCH 色阶沿用 web 与 iOS 的胶囊配色。 */
class CapsuleColors(code: String?) {
    private val hash = code?.takeIf { it.isNotEmpty() }?.fold(0x811c9dc5u) { value, char ->
        (value xor char.code.toUInt()) * 0x01000193u
    }
    private val hue = hash?.let { (it % 360u).toDouble() } ?: 68.0
    private val companion = hash?.let { ((it % 360u + 40u + ((it shr 9) % 41u)) % 360u).toDouble() } ?: 300.0

    val light = color(0.84, 0.14, hue)
    val deep = color(0.63, 0.19, hue)
    val accent = color(0.78, 0.13, companion)
    val glow = color(0.72, 0.17, hue).copy(alpha = .34f)

    private fun color(lightness: Double, chroma: Double, hue: Double): Color {
        val angle = Math.toRadians(hue)
        val a = chroma * cos(angle)
        val b = chroma * sin(angle)
        fun cube(value: Double) = value * value * value
        val l = cube(lightness + 0.3963377774 * a + 0.2158037573 * b)
        val m = cube(lightness - 0.1055613458 * a - 0.0638541728 * b)
        val s = cube(lightness - 0.0894841775 * a - 1.2914855480 * b)
        return Color(
            (4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s).coerceIn(0.0, 1.0).toFloat(),
            (-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s).coerceIn(0.0, 1.0).toFloat(),
            (-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s).coerceIn(0.0, 1.0).toFloat(),
            colorSpace = ColorSpaces.LinearSrgb,
        ).convert(ColorSpaces.Srgb)
    }
}
