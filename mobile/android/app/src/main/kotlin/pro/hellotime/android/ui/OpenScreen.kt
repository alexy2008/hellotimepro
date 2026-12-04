package pro.hellotime.android.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.InputTransformation
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation.NavHostController
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.ensureActive
import pro.hellotime.android.AppGraph
import pro.hellotime.android.data.ApiException
import pro.hellotime.android.data.CapsuleListItem
import pro.hellotime.android.theme.HT
import pro.hellotime.android.util.capsuleCode
import kotlin.coroutines.coroutineContext

@Composable
fun OpenScreen(nav: NavHostController) {
    val user by AppGraph.session.currentUser.collectAsStateWithLifecycle()
    val changes by AppGraph.session.changes.collectAsStateWithLifecycle()
    var mine by remember(user?.id) { mutableStateOf<List<CapsuleListItem>>(emptyList()) }
    LaunchedEffect(user?.id, changes) {
        mine = if (user == null) emptyList() else runCatching { AppGraph.api.myCapsules(pageSize = 3).items }.getOrDefault(emptyList())
    }

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp)) {
        SectionCard {
            Text("开启一枚胶囊", color = HT.colors.textPrimary, fontFamily = HT.heading, fontSize = 26.sp, fontWeight = FontWeight.Bold)
            Text("输入收到的 8 位胶囊码。时间到了，就可以读到里面的内容。", color = HT.colors.textSecondary)
            CapsuleCodeInput(nav)
        }
        if (mine.isNotEmpty()) {
            Text("我最近封存的", Modifier.testTag("my-sealed"), color = HT.colors.textPrimary, fontFamily = HT.heading, fontSize = 20.sp)
            mine.forEach { CapsuleCard(it) { nav.navigate("capsule/${it.code}") } }
        }
    }
}

@Composable
fun CapsuleCodeInput(nav: NavHostController) {
    val c = HT.colors
    val clipboard = LocalClipboardManager.current
    val focus = LocalFocusManager.current
    val session by AppGraph.session.revision.collectAsStateWithLifecycle()
    val field = rememberTextFieldState()
    val code = field.text.toString()
    var submitted by rememberSaveable { mutableStateOf("") }
    var error by rememberSaveable { mutableStateOf<String?>(null) }
    var retry by remember { mutableIntStateOf(0) }
    var busy by remember { mutableStateOf(false) }

    val lifecycle = LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(code, retry, session, lifecycle) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            if (code.length != 8) {
                submitted = ""
                error = null
                busy = false
                return@repeatOnLifecycle
            }
            if (code == submitted) return@repeatOnLifecycle
            error = null
            busy = true
            val requested = code
            try {
                val result = AppGraph.api.capsuleByCode(requested)
                coroutineContext.ensureActive()
                if (field.text.toString() != requested) return@repeatOnLifecycle
                submitted = requested
                nav.currentBackStackEntry?.savedStateHandle?.apply {
                    set("capsule-handoff", AppGraph.api.json.encodeToString(result))
                    set("capsule-session", session)
                }
                focus.clearFocus()
                nav.navigate("capsule/$requested") { launchSingleTop = true }
            } catch (e: CancellationException) { throw e }
            catch (e: Exception) {
                submitted = requested
                error = if ((e as? ApiException)?.status == 404) "查无此码，请核对后重试。" else "暂时无法查询，请重试。"
            } finally { busy = false }
        }
    }

    BasicTextField(
        state = field, inputTransformation = capsuleCodeInput, lineLimits = TextFieldLineLimits.SingleLine,
        modifier = Modifier.fillMaxWidth().testTag("code-input").semantics { contentDescription = "八位胶囊码" },
        textStyle = TextStyle(color = Color.Transparent),
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Ascii, capitalization = KeyboardCapitalization.Characters, autoCorrectEnabled = false),
        decorator = { input ->
            Box {
                Box(Modifier.size(1.dp)) { input() }
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    repeat(8) { i ->
                        if (i == 4) Spacer(Modifier.width(4.dp))
                        Box(Modifier.weight(1f).height(42.dp)
                            .background(c.surface3, HT.field)
                            .border(1.dp, if (i == code.length) c.signalPrimary else c.borderDefault, HT.field),
                            contentAlignment = Alignment.Center) {
                            Text(code.getOrNull(i)?.toString() ?: "·", color = if (i < code.length) c.signalPrimary else c.textMuted,
                                fontFamily = FontFamily.Monospace, fontSize = 19.sp, fontWeight = FontWeight.SemiBold)
                        }
                    }
                }
            }
        },
    )
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        HtButton("粘贴胶囊码", variant = BtnVariant.Ghost, size = BtnSize.Sm) {
            clipboard.getText()?.text?.let { field.setTextAndPlaceCursorAtEnd(it.capsuleCode()) }
        }
        if (code.isNotEmpty()) HtButton("清空", variant = BtnVariant.Ghost, size = BtnSize.Sm) { field.setTextAndPlaceCursorAtEnd("") }
        if (busy) Text("查找中…", color = c.textMuted)
    }
    error?.let {
        Text(it, Modifier.testTag("open-error"), color = c.dangerFg)
        HtButton("重试查询", variant = BtnVariant.Ghost, size = BtnSize.Sm) { submitted = ""; error = null; retry++ }
    }
}


// 在一次 IME 编辑内规范化字符，保留光标。整码粘贴会替换原先的半截码。
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
private val capsuleCodeInput = InputTransformation {
    val raw = asCharSequence().toString()
    val changed = if (changes.changeCount == 1) changes.getRange(0) else null
    val inserted = changed?.let { raw.substring(it.min, it.max).capsuleCode() }
    val paste = inserted?.takeIf { it.length == 8 }
    val normalized = paste ?: raw.capsuleCode()
    if (normalized != raw) {
        val cursor = if (paste != null) 8 else raw.take(selection.end).capsuleCode().length
        // 保留未动的前缀，避免让输入法在逐字输入时重置已有文本。
        val prefix = raw.commonPrefixWith(normalized).length
        replace(prefix, length, normalized.drop(prefix))
        selection = TextRange(cursor)
    }
}
