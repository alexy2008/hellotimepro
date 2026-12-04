package pro.hellotime.android.ui

import androidx.compose.animation.core.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.unit.dp
import android.animation.ValueAnimator
import kotlinx.coroutines.delay
import pro.hellotime.android.theme.CapsuleColors
import pro.hellotime.android.theme.HT
import pro.hellotime.android.theme.SemanticColors

@Composable
fun ReduceMotion(): Boolean = !ValueAnimator.areAnimatorsEnabled()

@Composable
fun CapsuleArtwork(
    code: String?,
    modifier: Modifier = Modifier,
    separation: Float = 0f,
    letter: Float = 0f,
    seal: Float = 1f,
    cracked: Boolean = false,
) {
    val paper = HT.paper
    val palette = HT.colors
    val colors = remember(code) { CapsuleColors(code) }
    Canvas(modifier.aspectRatio(240f / 142f)) {
        val scale = minOf(size.width / 240, size.height / 142)
        withTransform({
            translate((size.width - 240 * scale) / 2, (size.height - 142 * scale) / 2)
            scale(scale, scale, Offset.Zero)
        }) {
            if (paper) envelope(palette, separation, letter, seal, cracked)
            else capsule(palette, colors, separation, letter, seal)
        }
    }
}

private fun DrawScope.envelope(c: SemanticColors, separation: Float, letter: Float, seal: Float, cracked: Boolean) {
    val outline = c.textMuted.copy(alpha = .65f)
    val origin = Offset(38f, 53f)
    val body = Size(164f, 82f)
    drawRoundRect(c.surface3, origin, body, CornerRadius(4f))
    drawRoundRect(outline, origin, body, CornerRadius(4f), style = Stroke(1.2f))
    val tip = 100 - separation * 92
    val flap = polygon(38f, 54f, 120f, tip, 202f, 54f)
    if (separation > .5f) {
        drawPath(flap, c.capsuleSealedAccent.copy(alpha = .44f))
        drawPath(flap, outline, style = Stroke(1f))
    }
    if (letter > 0f) {
        val top = 68 - letter * 49
        val alpha = (letter * 2).coerceAtMost(1f)
        drawRoundRect(c.surface1, Offset(58f, top), Size(124f, 70f), CornerRadius(2f), alpha = alpha)
        drawRoundRect(outline, Offset(58f, top), Size(124f, 70f), CornerRadius(2f), style = Stroke(.9f))
        repeat(4) { row ->
            val y = top + 15 + row * 10
            rule(c.capsuleSealedAccent.copy(alpha = .42f * alpha), 69f, y, if (row == 3) 139f else 169f, y)
        }
    }
    val pocket = polygon(38f, 54f, 120f, 103f, 202f, 54f, 202f, 135f, 38f, 135f)
    drawPath(pocket, c.surface3)
    drawPath(pocket, outline, style = Stroke(1f))
    rule(outline, 39f, 134f, 103f, 94f)
    rule(outline, 201f, 134f, 137f, 94f)
    if (separation <= .5f) {
        drawPath(flap, c.surface3)
        drawPath(flap, outline, style = Stroke(1f))
    }
    if (seal > 0f) {
        val y = tip - (1 - seal) * 26
        val r = 12 + (1 - seal) * 8
        drawCircle(c.capsuleSealedAccent, r, Offset(120f, y), alpha = (seal * 2).coerceAtMost(1f))
        drawCircle(c.signalOn.copy(alpha = .76f), 8f, Offset(120f, y), style = Stroke(.8f))
        if (cracked) drawPath(Path().apply {
            moveTo(124f, y - r); lineTo(117f, y - 2); lineTo(122f, y + 2); lineTo(116f, y + r)
        }, c.surface1, style = Stroke(2f))
    }
}

private fun DrawScope.capsule(c: SemanticColors, colors: CapsuleColors, separation: Float, letter: Float, seal: Float) {
    val offset = separation * 21
    val top = 40 - letter * 29
    drawOval(colors.glow, Offset(49f, 117f), Size(142f, 11f))
    if (letter > 0f) {
        drawRoundRect(c.surface1, Offset(100f, top), Size(40f, 63f), CornerRadius(4f))
        drawRoundRect(colors.accent, Offset(100f, top), Size(40f, 63f), CornerRadius(4f), style = Stroke(1f))
        repeat(3) { i ->
            val y = top + 14 + i * 9
            rule(c.textMuted.copy(alpha = .7f), 107f, y, if (i == 2) 126f else 133f, y)
        }
    }
    val metal = Path().apply {
        moveTo(120f - offset, 42f); lineTo(60f - offset, 42f)
        quadraticTo(31f - offset, 42f, 31f - offset, 72f)
        quadraticTo(31f - offset, 102f, 60f - offset, 102f)
        lineTo(120f - offset, 102f); close()
    }
    drawPath(metal, Brush.verticalGradient(listOf(colors.light, colors.deep), 41f, 106f))
    listOf(103f, 111f).forEach { x -> rule(colors.deep.copy(alpha = .55f), x - offset, 44f, x - offset, 100f) }
    rule(c.surface1.copy(alpha = .58f), 55f - offset, 53f, 92f - offset, 53f)

    val glass = Path().apply {
        moveTo(120f + offset, 42f); lineTo(180f + offset, 42f)
        quadraticTo(209f + offset, 42f, 209f + offset, 72f)
        quadraticTo(209f + offset, 102f, 180f + offset, 102f)
        lineTo(120f + offset, 102f); close()
    }
    drawPath(glass, Brush.verticalGradient(listOf(c.surface1.copy(alpha = .78f), colors.accent.copy(alpha = .52f)), 41f, 108f))
    drawPath(glass, colors.accent, style = Stroke(1.4f))
    drawRoundRect(c.surface1.copy(alpha = .8f), Offset(139f + offset, 60f), Size(44f, 25f), CornerRadius(5f))
    rule(colors.deep.copy(alpha = .75f), 146f + offset, 69f, 176f + offset, 69f)
    rule(colors.deep.copy(alpha = .65f), 146f + offset, 76f, 169f + offset, 76f)
    rule(c.surface1.copy(alpha = .75f), 137f + offset, 51f, 176f + offset, 51f)
    drawRoundRect(colors.deep, Offset(115f, 40f), Size(10f, 64f), CornerRadius(5f), alpha = seal)
    drawCircle(c.surface1, 4f, Offset(120f, 72f), alpha = seal)
}

private fun polygon(vararg vertices: Float) = Path().apply {
    moveTo(vertices[0], vertices[1])
    for (index in 2 until vertices.size step 2) lineTo(vertices[index], vertices[index + 1])
    close()
}

private fun DrawScope.rule(color: Color, x1: Float, y1: Float, x2: Float, y2: Float) =
    drawLine(color, Offset(x1, y1), Offset(x2, y2), 1.5f, StrokeCap.Round)

@Composable
fun CapsuleCeremony(code: String, opening: Boolean, onFinish: () -> Unit) {
    val paper = HT.paper
    val reduce = ReduceMotion()
    val finish by rememberUpdatedState(onFinish)
    var stage by remember(code, opening, paper) { mutableIntStateOf(0) }
    var cracked by remember(code, paper) { mutableStateOf(false) }
    var angle by remember(code, paper) { mutableFloatStateOf(0f) }
    val tilt by animateFloatAsState(angle, tween(65), label = "摇动")
    val separation by animateFloatAsState(
        if (opening && stage >= 1 || !opening && stage < 2) 1f else 0f, tween(380), label = "封舌与舱体",
    )
    val letter by animateFloatAsState(
        if (opening && stage >= 2 || !opening && stage == 0) 1f else 0f, tween(330), label = "信纸",
    )
    val seal by animateFloatAsState(
        if (opening && stage == 0 || !opening && stage >= 3) 1f else 0f, tween(280), label = "封印",
    )
    val pulse by animateFloatAsState(if (stage >= 3 || opening && stage >= 1) 1f else 0f, tween(440), label = "光环")
    val colors = remember(code) { CapsuleColors(code) }
    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
        CapsuleArtwork(code, Modifier.width(250.dp).rotate(tilt), separation, letter, seal, cracked)
        if (!paper && pulse > 0f) Canvas(Modifier.matchParentSize()) {
            drawCircle(colors.accent.copy(alpha = (1 - pulse) * .7f), radius = (27 + pulse * 68).dp.toPx(), style = Stroke(2.dp.toPx()))
        }
    }
    LaunchedEffect(code, opening, paper, reduce) {
        if (reduce) { finish(); return@LaunchedEffect }
        if (opening) {
            if (paper) cracked = true else for (step in listOf(-4f, 4f, -2f, 0f)) { angle = step; delay(65) }
            delay(140); stage = 1
            delay(225); stage = 2
            delay(445)
        } else {
            delay(120); stage = 1
            delay(295); stage = 2
            delay(360); stage = 3
            delay(360)
        }
        finish()
    }
}
