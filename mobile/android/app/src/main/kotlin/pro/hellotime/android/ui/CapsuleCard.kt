package pro.hellotime.android.ui

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import pro.hellotime.android.AppGraph
import pro.hellotime.android.data.ApiException
import pro.hellotime.android.data.CapsuleDetail
import pro.hellotime.android.data.CapsuleListItem
import pro.hellotime.android.theme.CapsuleColors
import pro.hellotime.android.theme.HT
import pro.hellotime.android.util.DateUtil
import java.time.Instant

@Composable
fun CapsuleCard(
    capsule: CapsuleListItem,
    showCreator: Boolean = true,
    rightSlot: (@Composable () -> Unit)? = null,
    onClick: () -> Unit,
) {
    val c = HT.colors
    val paper = HT.paper
    val opened = capsule.isOpened
    val accent = if (opened) c.capsuleOpenedAccent else c.capsuleSealedAccent
    val tint = remember(capsule.code) { CapsuleColors(capsule.code) }
    val shape = HT.card
    val surface = if (paper) Modifier.background(c.surface1) else Modifier.background(
        Brush.radialGradient(listOf(tint.glow.copy(alpha = if (opened) .22f else .33f), Color.Transparent), center = Offset.Zero, radius = 525f)
    )
    val author: @Composable () -> Unit = {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
            if (showCreator) AvatarView(capsule.creator.avatarId, capsule.creator.nickname, 24.dp)
            Text(if (showCreator) capsule.creator.nickname else "封存于 ${DateUtil.display(capsule.createdAt)}",
                color = c.textMuted, fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
    val title: @Composable () -> Unit = {
        Text(capsule.title, Modifier.testTag("card-title"), color = c.textPrimary, fontFamily = HT.heading,
            fontSize = 20.sp, fontWeight = FontWeight.SemiBold, maxLines = 2, overflow = TextOverflow.Ellipsis)
    }
    val metadata: @Composable () -> Unit = {
        Text(capsule.code, color = c.textMuted, fontFamily = FontFamily.Monospace, fontSize = 12.sp)
        if (!capsule.inPlaza) Text("未公开", color = c.textMuted, fontSize = 12.sp)
    }
    val art: @Composable (Modifier) -> Unit = { modifier ->
        CapsuleArtwork(capsule.code, modifier, if (opened) 1f else 0f, if (opened) 1f else 0f, if (opened) 0f else 1f)
    }

    Column(
        Modifier.fillMaxWidth().clip(shape).background(c.surface1).then(surface)
            .border(1.dp, if (paper) c.borderDefault else tint.accent.copy(alpha = if (opened) .58f else .38f), shape),
    ) {
        Column(
            Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onClick).testTag("capsule-card").padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(9.dp),
        ) {
            if (paper) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(7.dp)) {
                        StatusBadge(opened); title(); metadata()
                    }
                    art(Modifier.width(112.dp))
                }
            } else {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    art(Modifier.width(133.dp))
                    Spacer(Modifier.weight(1f))
                    Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(5.dp)) {
                        StatusBadge(opened); metadata()
                    }
                }
                title()
                author()
            }
            if (opened) {
                capsule.contentPreview?.takeIf { it.isNotBlank() }?.let {
                    Text(it, color = c.textSecondary, fontSize = 14.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
                if (paper) Text("启于 ${DateUtil.display(capsule.openAt)}", color = accent, fontSize = 12.sp)
            } else {
                val now = rememberNow()
                val parts = DateUtil.countdown(capsule.openAt, now)?.map { it.first } ?: listOf(0L, 0L, 0L, 0L)
                val clock = parts.drop(1).joinToString(":") { it.toString().padStart(2, '0') }
                if (paper) {
                    Box(Modifier.width(114.dp).height(3.dp).background(c.borderSubtle))
                    Box(Modifier.width(89.dp).height(3.dp).background(c.borderSubtle))
                }
                val prefix = if (parts.first() > 0) "${parts.first()} 天  " else ""
                val time = if (paper) "距启封  $prefix$clock" else "$prefix$clock  后开启"
                if (ReduceMotion()) Text(time, color = accent, fontFamily = FontFamily.Monospace, fontSize = 13.sp)
                else AnimatedContent(time, transitionSpec = { fadeIn(tween(150)) togetherWith fadeOut(tween(130)) }, label = "等待时间") {
                    Text(it, color = accent, fontFamily = FontFamily.Monospace, fontSize = 13.sp)
                }
                WaitingProgress(capsule.createdAt, capsule.openAt, now, if (paper) accent else tint.accent)
                if (paper) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text(DateUtil.display(capsule.createdAt), color = c.textMuted, fontSize = 11.sp)
                    Text(DateUtil.display(capsule.openAt), color = c.textMuted, fontSize = 11.sp)
                }
            }
        }
        HorizontalDivider(Modifier.padding(horizontal = 14.dp), color = c.borderSubtle)
        Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) {
                if (paper) author() else Text(DateUtil.display(capsule.openAt), color = c.textMuted, fontSize = 12.sp)
            }
            if (rightSlot != null) rightSlot() else FavoriteButton(capsule)
        }
    }
}

@Composable
fun StatusBadge(opened: Boolean) {
    val c = HT.colors
    val color = if (opened) c.capsuleOpenedAccent else c.capsuleSealedAccent
    val label = if (opened) "已开启" else if (HT.paper) "未开启" else "封存中"
    val shape = if (HT.paper) HT.field else HT.pill
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
        if (HT.paper) Box(Modifier.size(23.dp).background(if (opened) Color.Transparent else color, shape).border(1.dp, color, shape),
            contentAlignment = Alignment.Center) {
            Text(if (opened) "启" else "封", color = if (opened) color else c.signalOn, fontFamily = FontFamily.Serif, fontSize = 13.sp)
        }
        Text(label, Modifier.background(color.copy(alpha = if (HT.paper) 0f else .13f), shape)
            .padding(horizontal = if (HT.paper) 0.dp else 9.dp, vertical = 3.dp),
            color = color, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
fun WaitingProgress(start: String, end: String, now: Instant, ink: Color) {
    val c = HT.colors
    val paper = HT.paper
    val beginning = DateUtil.parse(start).toEpochMilli()
    val duration = DateUtil.parse(end).toEpochMilli() - beginning
    val fraction = if (duration <= 0) 0f else ((now.toEpochMilli() - beginning).toDouble() / duration).coerceIn(0.0, 1.0).toFloat()
    Canvas(Modifier.fillMaxWidth().height(if (paper) 15.dp else 7.dp)) {
        val x = size.width * fraction
        if (paper) {
            for (i in 0..30) {
                val mark = i * size.width / 30
                val length = if (i % 5 == 0) size.height else size.height * .56f
                drawLine(if (mark < x) ink else c.borderDefault, Offset(mark, size.height - length), Offset(mark, size.height), 1.dp.toPx())
            }
            drawCircle(ink, 2.6.dp.toPx(), Offset(x, size.height * .22f))
        } else {
            drawLine(c.borderDefault, Offset(0f, center.y), Offset(size.width, center.y), 3.dp.toPx())
            drawLine(ink.copy(alpha = .35f), Offset(0f, center.y), Offset(x, center.y), 6.dp.toPx())
            drawLine(ink, Offset(0f, center.y), Offset(x, center.y), 2.dp.toPx())
            drawCircle(ink, 3.dp.toPx(), Offset(x, center.y))
        }
    }
}

@Composable
fun rememberNow(): Instant {
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val now by produceState(Instant.now(), lifecycle) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while (true) { value = Instant.now(); delay(1000) }
        }
    }
    return now
}

@Composable
fun FavoriteButton(capsule: CapsuleListItem) {
    val c = HT.colors
    val session = AppGraph.session
    val version by session.revision.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    var active by remember(version, capsule.id, capsule.favoritedByMe, capsule.favoriteCount) { mutableStateOf(capsule.favoritedByMe) }
    var count by remember(version, capsule.id, capsule.favoritedByMe, capsule.favoriteCount) { mutableIntStateOf(capsule.favoriteCount) }
    var busy by remember(version, capsule.id) { mutableStateOf(false) }

    Row(
        Modifier.heightIn(min = 44.dp).clip(HT.pill).testTag("fav-button").semantics { selected = active }
            .clickable(enabled = !busy, role = Role.Button) {
                if (!session.canAccessProtected) { session.requireLogin(); return@clickable }
                busy = true
                scope.launch {
                    try {
                        if (active) {
                            AppGraph.api.unfavorite(capsule.id)
                            active = false; count = maxOf(0, count - 1)
                        } else {
                            val value = AppGraph.api.favorite(capsule.id)
                            active = true; count = value.favoriteCount
                        }
                        session.changed()
                    } catch (e: CancellationException) { throw e }
                    catch (e: Exception) {
                        if (e is ApiException && e.status == 409) session.changed() else session.report(e)
                    } finally { busy = false }
                }
            }.padding(horizontal = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(if (active) Icons.Filled.Favorite else Icons.Filled.FavoriteBorder,
            if (active) "取消收藏" else "收藏", tint = if (active) c.favoriteActive else c.favoriteInactive,
            modifier = Modifier.size(19.dp))
        Text("$count", color = if (active) c.favoriteActive else c.textMuted, fontSize = 13.sp)
    }
}

fun CapsuleDetail.asListItem() = CapsuleListItem(
    id, code, title, creator, openAt, createdAt, inPlaza, favoriteCount, isOpened, favoritedByMe,
)
