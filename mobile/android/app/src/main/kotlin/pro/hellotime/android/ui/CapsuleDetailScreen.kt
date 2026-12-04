package pro.hellotime.android.ui

import androidx.compose.animation.*
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.ui.draw.rotate
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import androidx.navigation.NavBackStackEntry
import androidx.navigation.NavHostController
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import pro.hellotime.android.AppGraph
import pro.hellotime.android.BuildConfig
import pro.hellotime.android.data.ApiException
import pro.hellotime.android.data.CapsuleDetail
import pro.hellotime.android.theme.CapsuleColors
import pro.hellotime.android.theme.HT
import pro.hellotime.android.util.DateUtil
import java.time.Instant

@Composable
fun CapsuleDetailScreen(nav: NavHostController, code: String, entry: NavBackStackEntry) {
    val c = HT.colors
    val session = AppGraph.session
    val version by session.revision.collectAsStateWithLifecycle()
    val changes by session.changes.collectAsStateWithLifecycle()
    val user by session.currentUser.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    val handoff = remember(code, version) {
        val previous = nav.previousBackStackEntry?.savedStateHandle
        if (previous?.get<Long>("capsule-session") != version) null else {
            val raw = previous.remove<String>("capsule-handoff")
            raw?.let { runCatching { AppGraph.api.json.decodeFromString<CapsuleDetail>(it) }.getOrNull() }
                ?.takeIf { it.code == code }
        }
    }
    var data by remember(code, version) { mutableStateOf(handoff) }
    var skipInitial by remember(code, version) { mutableStateOf(handoff != null) }
    var revealing by remember(code, version) { mutableStateOf(false) }
    var retry by remember { mutableIntStateOf(0) }
    var error by remember(code, version) { mutableStateOf<Int?>(null) }
    var confirmation by remember { mutableStateOf(false) }
    var deleting by remember { mutableStateOf(false) }

    LaunchedEffect(code, version, changes, retry, entry) {
        entry.lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            try {
                error = null
                suspend fun refresh() {
                    val fresh = AppGraph.api.capsuleByCode(code)
                    if (data?.isOpened == false && fresh.isOpened) revealing = true
                    data = fresh
                }
                if (skipInitial) skipInitial = false else refresh()
                var pause = 1000L
                while (data?.isOpened == false) {
                    val wait = DateUtil.parse(data!!.openAt).toEpochMilli() - Instant.now().toEpochMilli()
                    if (wait > 0) delay(wait + 100)
                    try {
                        refresh()
                        error = null
                    } catch (e: CancellationException) { throw e }
                    catch (e: Exception) {
                        val status = (e as? ApiException)?.status ?: -1
                        error = status
                        if (status == 404) { data = null; break }
                    }
                    if (data?.isOpened == false) { delay(pause); pause = minOf(pause * 2, 5000) }
                }
            } catch (e: CancellationException) { throw e }
            catch (e: Exception) {
                error = (e as? ApiException)?.status ?: -1
                if (error == 404) data = null
            }
        }
    }

    val cap = data
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        when {
            error == 404 -> SectionCard(Modifier.testTag("detail-not-found")) {
                Text("查无此码", fontFamily = HT.heading, color = c.textPrimary, fontSize = 24.sp)
                Text("这枚胶囊不存在，或已被创建者删除。", color = c.textSecondary)
                HtButton("返回", variant = BtnVariant.Ghost) { nav.popBackStack() }
            }
            cap == null && error == null -> Box(Modifier.fillMaxWidth().height(160.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
            cap != null -> {
                SectionCard(Modifier.testTag("capsule-detail")) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        StatusBadge(cap.isOpened && !revealing)
                        Spacer(Modifier.weight(1f))
                        Text(if (cap.inPlaza) cap.code else "${cap.code} · 未公开",
                            color = c.textMuted, fontFamily = FontFamily.Monospace, fontSize = 12.sp)
                    }
                    Text(cap.title, Modifier.testTag("detail-title"), fontFamily = HT.heading,
                        color = c.textPrimary, fontSize = 26.sp, fontWeight = FontWeight.SemiBold)
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        AvatarView(cap.creator.avatarId, cap.creator.nickname, 31.dp)
                        Text(cap.creator.nickname, color = c.textSecondary, fontSize = 13.sp)
                    }
                    Text("开启于 ${DateUtil.display(cap.openAt)}", color = c.textMuted, fontSize = 13.sp)
                }
                when {
                    revealing -> SectionCard {
                        Text(if (HT.paper) "正在启封…" else "胶囊正在开启…", color = c.signalPrimary, fontFamily = HT.heading)
                        CapsuleCeremony(cap.code, opening = true) { revealing = false }
                    }
                    cap.isOpened -> OpenedLetter(cap)
                    else -> SectionCard(Modifier.testTag("countdown")) {
                        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                            CapsuleArtwork(cap.code, Modifier.width(220.dp))
                        }
                        val now = rememberNow()
                        CapsuleCountdown(cap.openAt, now)
                        val ink = if (HT.paper) c.capsuleSealedAccent else remember(cap.code) { CapsuleColors(cap.code) }.accent
                        WaitingProgress(cap.createdAt, cap.openAt, now, ink)
                        Text(
                            if (DateUtil.parse(cap.openAt) <= now) "正在确认开启状态…" else "时间未到，内容仍被封存",
                            color = c.textMuted, fontSize = 13.sp,
                        )
                    }
                }
                SectionCard {
                    CapsuleCopyActions(cap.code)
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        FavoriteButton(cap.asListItem())
                        Spacer(Modifier.weight(1f))
                        // API 提供唯一昵称，服务端仍会校验当前账号是否拥有胶囊。
                        if (user?.nickname == cap.creator.nickname) {
                            HtButton("删除胶囊", Modifier.testTag("detail-delete"), variant = BtnVariant.Danger, size = BtnSize.Sm, enabled = !deleting) {
                                confirmation = true
                            }
                        }
                    }
                }
            }
        }
        if (error != null && error != 404) {
            HtAlert(AlertVariant.Danger, "暂时无法读取胶囊，请重试。")
            HtButton("重试", Modifier.testTag("detail-retry"), variant = BtnVariant.Ghost) { retry++ }
        }
    }
    if (confirmation && cap != null) ConfirmDialog(
        "删除这枚胶囊？", "删除后不可恢复，收藏也会被移除。", "删除",
        onCancel = { confirmation = false },
        onConfirm = {
            confirmation = false
            deleting = true
            scope.launch {
                try {
                    AppGraph.api.deleteMyCapsule(cap.id)
                    session.changed()
                    nav.popBackStack()
                } catch (e: CancellationException) { throw e }
                catch (e: Exception) { session.report(e) }
                finally { deleting = false }
            }
        },
    )
}

@Composable
private fun OpenedLetter(cap: CapsuleDetail) {
    val c = HT.colors
    val paper = HT.paper
    SectionCard {
        if (!paper) Canvas(Modifier.fillMaxWidth().height(5.dp)) {
            var x = 0f
            while (x < size.width) {
                drawLine(c.accentPrimary.copy(alpha = .65f), Offset(x, size.height),
                    Offset(minOf(size.width, x + 8.dp.toPx()), 0f), 2.dp.toPx())
                x += 14.dp.toPx()
            }
        }
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
            CapsuleArtwork(cap.code, Modifier.width(155.dp), 1f, 1f, 0f)
        }
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
            Text("开启于 ${DateUtil.display(cap.openAt)}", color = c.textMuted, fontFamily = FontFamily.Monospace, fontSize = 12.sp)
            Spacer(Modifier.weight(1f))
            Text("启", Modifier.rotate(if (paper) -8f else -13f).border(1.dp, c.capsuleOpenedAccent, HT.field)
                .padding(horizontal = 10.dp, vertical = 4.dp), color = c.capsuleOpenedAccent, fontFamily = FontFamily.Serif, fontSize = 20.sp)
        }
        HorizontalDivider(color = c.borderSubtle)
        cap.content?.let {
            SelectionContainer {
                Text(it, Modifier.fillMaxWidth().testTag("detail-content"), color = c.textPrimary, lineHeight = 25.sp,
                    fontSize = 15.sp, fontFamily = if (paper) FontFamily.Serif else FontFamily.Default)
            }
        }
    }
}

@Composable
fun CapsuleCopyActions(code: String) {
    val clipboard = LocalClipboardManager.current
    var feedback by rememberSaveable(code) { mutableStateOf<String?>(null) }
    val c = HT.colors
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        HtButton("复制胶囊码", Modifier.weight(1f).testTag("copy-code"), variant = BtnVariant.Ghost, size = BtnSize.Sm) {
            clipboard.setText(AnnotatedString(code)); feedback = "胶囊码已复制"
        }
        HtButton("复制分享链接", Modifier.weight(1f).testTag("copy-link"), variant = BtnVariant.Ghost, size = BtnSize.Sm) {
            clipboard.setText(AnnotatedString("${BuildConfig.WEB_BASE_URL.trimEnd('/')}/capsules/$code"))
            feedback = "链接已复制"
        }
    }
    feedback?.let { Text(it, Modifier.testTag("copy-feedback"), color = c.successFg, fontSize = 13.sp) }
}

@Composable
private fun CapsuleCountdown(openAt: String, now: Instant) {
    val paper = HT.paper
    val c = HT.colors
    val reduce = ReduceMotion()
    val values = DateUtil.countdown(openAt, now) ?: listOf(0L to "天", 0L to "时", 0L to "分", 0L to "秒")
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        values.forEach { (number, unit) ->
            Column(Modifier.weight(if (unit == "天" && number >= 100) 1.4f else 1f),
                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Box(Modifier.fillMaxWidth().height(48.dp).background(c.surface3, HT.field), contentAlignment = Alignment.Center) {
                    val label = number.toString().padStart(2, '0')
                    val digits: @Composable (String, Modifier) -> Unit = { text, modifier ->
                        Text(text, modifier, fontFamily = FontFamily.Monospace, fontSize = 23.sp,
                            fontWeight = FontWeight.Bold, color = c.capsuleSealedAccent, maxLines = 1, overflow = TextOverflow.Clip)
                    }
                    if (reduce) digits(label, Modifier)
                    else if (paper) AnimatedContent(label, transitionSpec = {
                        (fadeIn(tween(170)) + slideInVertically(tween(170)) { it / 3 }) togetherWith
                            (fadeOut(tween(130)) + slideOutVertically(tween(130)) { -it / 3 })
                    }, label = "时笺数字") { digits(it, Modifier) }
                    else {
                        val flip = remember { androidx.compose.animation.core.Animatable(0f) }
                        var shown by remember { mutableStateOf(label) }
                        LaunchedEffect(label) {
                            if (shown != label) {
                                flip.snapTo(0f); flip.animateTo(-88f, tween(110))
                                shown = label
                                flip.snapTo(88f); flip.animateTo(0f, tween(135))
                            }
                        }
                        digits(shown, Modifier.graphicsLayer { rotationX = flip.value; cameraDistance = 24 * density })
                        Canvas(Modifier.matchParentSize()) {
                            drawLine(c.borderDefault, Offset(0f, center.y), Offset(size.width, center.y), 1.dp.toPx())
                        }
                    }
                }
                Text(unit, color = c.textMuted, fontSize = 12.sp)
            }
        }
    }
}
