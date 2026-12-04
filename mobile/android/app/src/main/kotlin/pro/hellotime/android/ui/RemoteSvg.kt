package pro.hellotime.android.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.SubcomposeAsyncImage
import pro.hellotime.android.AppGraph
import pro.hellotime.android.theme.HT
import pro.hellotime.android.theme.avatarColors
import pro.hellotime.android.util.limitedTo

@Composable
fun AvatarView(avatarId: String?, nickname: String, size: Dp = 36.dp) {
    val c = HT.colors
    val paper = HT.paper
    val identity = avatarColors[avatarId] ?: c.signalPrimary
    val ink = if (paper) if (HT.dark) c.textPrimary else identity else Color.White
    val fallback: @Composable () -> Unit = {
        Text(nickname.trim().ifBlank { avatarId.orEmpty() }.limitedTo(1).uppercase().ifEmpty { "?" },
            color = ink, fontSize = (size.value * .36f).sp, fontWeight = FontWeight.SemiBold)
    }
    Box(
        (if (paper) Modifier else Modifier.background(
            Brush.linearGradient(listOf(identity.copy(alpha = .72f), identity)), CircleShape,
        )).size(size), contentAlignment = Alignment.Center,
    ) {
        if (paper) Canvas(Modifier.matchParentSize()) {
            val bounds = Rect(Offset.Zero, this.size)
            val width = this.size.width
            val height = this.size.height
            val hole = this.size.width / 22
            val stamp = Path().apply {
                fillType = PathFillType.EvenOdd
                addRect(bounds)
                repeat(7) { index ->
                    val point = width * (index + .5f) / 7
                    listOf(Offset(point, 0f), Offset(point, height),
                        Offset(0f, point), Offset(width, point)).forEach {
                        addOval(Rect(it, hole))
                    }
                }
            }
            drawPath(stamp, c.surface3)
            val inset = this.size.width * .13f
            val face = Size(this.size.width - 2 * inset, this.size.height - 2 * inset)
            drawRect(identity.copy(alpha = .16f), Offset(inset, inset), face)
            drawRect(identity.copy(alpha = .55f), Offset(inset, inset), face, style = Stroke(.8.dp.toPx()))
        }
        if (avatarId == null) fallback()
        else SubcomposeAsyncImage(
            model = AppGraph.api.resolveAsset("/static/avatars/$avatarId.svg"),
            contentDescription = null,
            modifier = Modifier.size(size * if (paper) .54f else .58f),
            colorFilter = ColorFilter.tint(ink),
            loading = { Box(Modifier.matchParentSize(), contentAlignment = Alignment.Center) { fallback() } },
            error = { Box(Modifier.matchParentSize(), contentAlignment = Alignment.Center) { fallback() } },
        )
    }
}

@Composable
fun SvgIcon(url: String, size: Dp = 20.dp) {
    SubcomposeAsyncImage(model = url, contentDescription = null, modifier = Modifier.size(size))
}
