package pro.hellotime.android.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation.NavHostController
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import pro.hellotime.android.AppGraph
import pro.hellotime.android.data.*
import pro.hellotime.android.theme.HT
import pro.hellotime.android.util.*
import java.time.*

class CreateModel : ViewModel() {
    var ready by mutableStateOf(false)
        private set
    var draft by mutableStateOf(CreateDraft())
        private set
    var receipt by mutableStateOf<CapsuleDetail?>(null)
        private set
    var receiptReady by mutableStateOf(false)
    var busy by mutableStateOf(false)
        private set
    var writing by mutableStateOf(false)
        private set
    var error by mutableStateOf<String?>(null)
        private set
    var aiInfo by mutableStateOf<String?>(null)
        private set
    var recos by mutableStateOf<List<CapsuleRecommendation>>(emptyList())
        private set
    var recoBusy by mutableStateOf(false)
        private set
    var recoFailed by mutableStateOf(false)
        private set

    private var owner = ""
    private var version = -1L
    private var ai: Job? = null
    private var aiRevision = 0
    private val sameSession get() = AppGraph.session.revision.value == version

    fun load(id: String) {
        if (owner == id) return
        owner = id
        version = AppGraph.session.revision.value
        viewModelScope.launch {
            val saved = AppGraph.drafts.load(id)
            if (sameSession) {
                draft = saved
                ready = true
                recommendations()
            }
        }
    }

    fun edit(transform: (CreateDraft) -> CreateDraft) {
        stopAI()
        aiInfo = null
        error = null
        change(transform(draft))
    }

    fun setVisibility(value: Boolean) = change(draft.copy(inPlaza = value))

    private fun change(value: CreateDraft) {
        draft = value
        // 写入由应用作用域排队，离开页面仍能保存。
        AppGraph.scope.launch {
            if (sameSession) AppGraph.drafts.save(owner, value)
        }
    }

    fun stopAI() {
        aiRevision++
        ai?.cancel()
        ai = null
        writing = false
    }

    fun writeAI(recommendation: String? = null, animate: Boolean = true) {
        if (writing || busy) return
        recommendation?.let { change(draft.copy(title = it.limitedTo(60))) }
        writing = true
        error = null
        aiInfo = null
        val title = draft.title.trim()
        val request = ++aiRevision
        ai = viewModelScope.launch {
            try {
                val result = AppGraph.api.suggestCapsule(CapsuleSuggestionRequest(title.ifEmpty { null }, "zh-CN"))
                if (!sameSession || request != aiRevision) return@launch
                val now = Instant.now()
                val time = DateUtil.parse(result.openAt).coerceIn(now.plusSeconds(75), latestOpening(now).minusSeconds(60))
                val generatedTitle = if (title.isEmpty()) result.title?.limitedTo(60) else null
                val content = result.content.limitedTo(5000)
                change(draft.copy(title = generatedTitle ?: draft.title, openAt = time.toString()))
                if (animate) {
                    val size = content.codePointLength()
                    val step = maxOf(5, (size + 79) / 80)
                    for (length in step until size step step) {
                        change(draft.copy(content = content.limitedTo(length)))
                        delay(16)
                    }
                }
                change(draft.copy(content = content))
                val source = if (result.generatedBy == "local-template") "本地模板" else result.generatedBy
                aiInfo = "已为你代笔 · 建议 ${result.openInDays} 天后开启 · $source"
            } catch (e: CancellationException) { throw e }
            catch (e: Exception) { error = (e as? ApiException)?.message ?: "AI 代笔失败，请稍后再试。" }
            finally {
                if (request == aiRevision) {
                    writing = false
                    ai = null
                }
            }
        }
    }

    fun recommendations() {
        if (recoBusy) return
        recoBusy = true
        recoFailed = false
        viewModelScope.launch {
            try { recos = AppGraph.api.capsuleRecommendations(count = 4, locale = "zh-CN").items }
            catch (e: CancellationException) { throw e }
            catch (_: Exception) { recoFailed = true }
            finally { recoBusy = false }
        }
    }

    fun submit() {
        if (busy || !sameSession) return
        stopAI()
        val submitted = draft
        val title = submitted.title.trim()
        val content = submitted.content.trim()
        error = when {
            title.isEmpty() -> "请填写标题。"
            content.isEmpty() -> "请填写正文。"
            !validOpening(DateUtil.parse(submitted.openAt)) -> "开启时间须晚于现在 1 分钟，且不超过 10 个日历年。"
            else -> null
        }
        if (error != null) return
        busy = true
        viewModelScope.launch {
            try {
                val cap = AppGraph.api.createCapsule(CreateCapsuleRequest(title, content, submitted.openAt, submitted.inPlaza))
                if (!sameSession) return@launch
                if (draft == submitted) change(CreateDraft())
                receiptReady = false
                receipt = cap
                AppGraph.session.changed()
            } catch (e: CancellationException) { throw e }
            catch (e: Exception) { error = (e as? ApiException)?.message ?: "封存失败，请重试。" }
            finally { busy = false }
        }
    }

    fun resetReceipt() {
        receipt = null
        error = null
        aiInfo = null
    }
}

@Composable
fun CreateScreen(nav: NavHostController, owner: String, model: CreateModel = viewModel(key = "create-$owner-${AppGraph.session.revision.value}")) {
    val c = HT.colors
    val draft = model.draft
    val focus = LocalFocusManager.current
    val scroll = rememberScrollState()
    val reduce = ReduceMotion()
    LaunchedEffect(owner) { model.load(owner) }
    LaunchedEffect(model.receipt?.id) { if (model.receipt != null) scroll.scrollTo(0) }
    DisposableEffect(model) { onDispose { model.stopAI() } }

    Column(Modifier.fillMaxSize().verticalScroll(scroll).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)) {
        val cap = model.receipt
        if (cap != null) {
            Receipt(nav, cap, model.receiptReady, { model.receiptReady = true }, model::resetReceipt)
            return@Column
        }
        if (!model.ready) return@Column
        SectionCard(padding = PaddingValues(14.dp)) {
            if (draft.title.isBlank() && (model.recos.isNotEmpty() || model.recoBusy || model.recoFailed)) {
                Recommendations(model)
            }
            FieldLabel("标题", "${draft.title.codePointLength()}/60")
            OutlinedTextField(draft.title, { input -> model.edit { it.copy(title = input.limitedTo(60)) } },
                Modifier.fillMaxWidth().testTag("create-title"), singleLine = true,
                placeholder = { Text("给这枚胶囊起个名字") }, shape = HT.field, colors = htFieldColors())
            FieldLabel("正文")
            OutlinedTextField(draft.content, { input -> model.edit { it.copy(content = input.limitedTo(5000)) } },
                Modifier.fillMaxWidth().height(148.dp).testTag("create-content"),
                placeholder = { Text("写下此刻想寄给未来的话") }, shape = HT.field, colors = htFieldColors())
            Text("${draft.content.codePointLength()} / 5000", color = c.textMuted, fontSize = 12.sp)
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                HtButton(if (model.writing) "正在代笔…" else "AI 代笔",
                    Modifier.testTag("ai-generate"), variant = BtnVariant.Ghost, enabled = !model.writing && !model.busy) { model.writeAI(animate = !reduce) }
                if (model.writing) HtButton("停止代笔", variant = BtnVariant.Ghost, onClick = model::stopAI)
            }
            model.aiInfo?.let { HtAlert(AlertVariant.Success, it) }
        }
        SectionCard(padding = PaddingValues(14.dp)) {
            Text("何时开启？", color = c.textPrimary, fontFamily = HT.heading, fontWeight = FontWeight.SemiBold, fontSize = 20.sp)
            OpeningTimePicker(DateUtil.parse(draft.openAt)) { value -> model.edit { it.copy(openAt = value.toString()) } }
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                val presets = listOf("1m" to "约 2 分钟", "tm" to "明天 9:00", "1w" to "一周后", "1mo" to "一月后",
                    "1y" to "一年后", "5y" to "五年后", "10y" to "十年后")
                presets.forEach { (key, label) ->
                    HtButton(label, Modifier.testTag("openat-preset-$key"), variant = BtnVariant.Ghost, size = BtnSize.Sm) {
                        model.edit { it.copy(openAt = preset(key).toString()) }
                    }
                }
            }
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text("公开到广场", Modifier.weight(1f), color = c.textPrimary)
                Switch(draft.inPlaza, model::setVisibility, Modifier.testTag("create-inplaza"))
            }
        }
        model.error?.let { HtAlert(AlertVariant.Danger, it) }
        Text("封存后，内容和开启时间都不能再修改。可以在「我创建的」里删除。",
            color = c.textSecondary, fontSize = 13.sp)
        HtButton(if (model.busy) "封存中…" else "封存胶囊", Modifier.fillMaxWidth().testTag("create-submit"), enabled = !model.busy) {
            focus.clearFocus()
            model.submit()
        }
    }
}

private fun preset(key: String): Instant {
    val now = Instant.now()
    val local = now.atZone(ZoneId.systemDefault())
    val day = when (key) {
        "1m" -> return now.plusSeconds(125)
        "tm" -> local.toLocalDate().plusDays(1)
        "1w" -> local.toLocalDate().plusWeeks(1)
        "1mo" -> local.toLocalDate().plusMonths(1)
        "1y" -> local.toLocalDate().plusYears(1)
        "5y" -> local.toLocalDate().plusYears(5)
        else -> return latestOpening(now).minusSeconds(60)
    }
    return day.atTime(9, 0).atZone(local.zone).toInstant()
}

@Composable
private fun Recommendations(model: CreateModel) {
    val paper = HT.paper
    val reduce = ReduceMotion()
    val c = HT.colors
    val shape = if (paper) HT.field else HT.shape
    Column(Modifier.fillMaxWidth().testTag("ai-reco"), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(if (paper) "没想好写什么？" else "✧ 从一个灵感开始", Modifier.weight(1f),
                color = if (paper) c.textSecondary else c.signalPrimary, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
            HtButton(if (model.recoBusy) "换一批中…" else "换一批", Modifier.testTag("reco-refresh"),
                variant = BtnVariant.Ghost, size = BtnSize.Sm, enabled = !model.recoBusy && !model.writing && !model.busy, onClick = model::recommendations)
        }
        if (model.recoFailed) Text("推荐加载失败，可以点击「换一批」重试。", color = c.textMuted, fontSize = 12.sp)
        val accents = listOf(c.warningFg, c.signalPrimary, c.textLink, c.successFg)
        model.recos.withIndex().chunked(2).forEach { pair ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(7.dp)) {
                pair.forEach { (i, reco) ->
                    Row(Modifier.weight(1f).heightIn(min = if (paper) 74.dp else 94.dp)
                        .clip(shape).background(if (paper) c.surface0 else c.surface3).border(1.dp, c.borderSubtle, shape)
                        .clickable(enabled = !model.writing && !model.busy) { model.writeAI(reco.title, animate = !reduce) }
                        .testTag("reco-chip")) {
                        if (paper) Box(Modifier.width(4.dp).height(80.dp).background(accents[i % accents.size]))
                        Column(Modifier.padding(8.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(reco.title, color = c.textPrimary, fontSize = 13.sp, fontWeight = FontWeight.SemiBold, maxLines = 2, overflow = TextOverflow.Ellipsis)
                            Text(reco.hint, color = c.textSecondary, fontSize = 11.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
                            if (!paper) Text("◷ ${reco.openInDays} 天后开启", color = c.signalPrimary, fontSize = 11.sp)
                        }
                    }
                }
                if (pair.size == 1) Spacer(Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun Receipt(nav: NavHostController, cap: CapsuleDetail, ready: Boolean, onFinish: () -> Unit, onAgain: () -> Unit) {
    val c = HT.colors
    val paper = HT.paper
    val reduce = ReduceMotion()
    SectionCard {
        if (!ready) {
            CapsuleCeremony(cap.code, opening = false, onFinish = onFinish)
            Text("正在封存…", color = c.textMuted, fontSize = 13.sp)
        } else {
            Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                CapsuleArtwork(cap.code, Modifier.width(238.dp))
            }
            Text("封存完成", Modifier.testTag("sealed-receipt"), fontFamily = HT.heading,
                color = c.textPrimary, fontSize = 26.sp, fontWeight = FontWeight.SemiBold)
            Text(if (paper) "《${cap.title}》" else cap.title, color = c.textPrimary, fontWeight = FontWeight.SemiBold)
            var visible by remember(cap.code) { mutableStateOf(reduce) }
            LaunchedEffect(cap.code, reduce) {
                if (!reduce) delay(45)
                visible = true
            }
            Row(Modifier.fillMaxWidth().testTag("seal-code").clearAndSetSemantics { contentDescription = cap.code },
                horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                cap.code.forEachIndexed { index, digit ->
                    if (index == 4) Spacer(Modifier.width(4.dp))
                    val progress by animateFloatAsState(if (visible) 1f else 0f, tween(260, 45 * index), label = "回执码")
                    val shape = HT.field
                    Box(Modifier.weight(1f).height(44.dp).graphicsLayer {
                        alpha = progress
                        if (paper) translationY = (1 - progress) * 8.dp.toPx()
                        else {
                            rotationX = (1 - progress) * -85f
                            cameraDistance = 24 * density
                        }
                    }.background(c.surface3, shape).border(1.dp, c.borderSubtle, shape), contentAlignment = Alignment.Center) {
                        Text(digit.toString(), fontFamily = FontFamily.Monospace, color = c.signalPrimary, fontWeight = FontWeight.Bold, fontSize = 19.sp)
                    }
                }
            }
            Text("开启于 ${DateUtil.display(cap.openAt)}", color = c.textSecondary)
            CapsuleCopyActions(cap.code)
            HtButton("查看这枚胶囊", Modifier.fillMaxWidth().testTag("receipt-view")) { nav.navigate("capsule/${cap.code}") }
            HtButton("再写一枚", Modifier.fillMaxWidth().testTag("receipt-again"), variant = BtnVariant.Ghost, onClick = onAgain)
        }
    }
}
