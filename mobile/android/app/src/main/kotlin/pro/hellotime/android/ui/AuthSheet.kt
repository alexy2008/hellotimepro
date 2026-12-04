// 登录 / 注册合体 sheet（ModalBottomSheet + 分段切换）。
// = mobile/ios AuthSheet：登录成功回跳 pendingRoute；注册含头像九宫格。
package pro.hellotime.android.ui

import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.selection.selectable
import androidx.compose.ui.Alignment
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.runtime.saveable.rememberSaveable
import kotlinx.coroutines.CancellationException
import pro.hellotime.android.util.limitedTo
import pro.hellotime.android.util.validNickname
import pro.hellotime.android.util.validNewPassword
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SheetValue
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavHostController
import kotlinx.coroutines.launch
import pro.hellotime.android.AppGraph
import pro.hellotime.android.data.ApiException
import pro.hellotime.android.data.Avatar
import pro.hellotime.android.theme.AppSize
import pro.hellotime.android.theme.HT

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AuthSheet(nav: NavHostController) {
    val c = HT.colors
    val session = AppGraph.session
    val scope = rememberCoroutineScope()
    val focus = LocalFocusManager.current

    var mode by rememberSaveable { mutableStateOf("login") }
    var email by rememberSaveable { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var nickname by rememberSaveable { mutableStateOf("") }
    var avatars by remember { mutableStateOf<List<Avatar>>(emptyList()) }
    var avatarId by rememberSaveable { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true, confirmValueChange = { !busy || it != SheetValue.Hidden })
    var error by remember { mutableStateOf<String?>(null) }

    var avatarFailed by remember { mutableStateOf(false) }
    var avatarRetry by remember { mutableIntStateOf(0) }
    LaunchedEffect(avatarRetry) {
        try {
            avatars = AppGraph.api.avatars()
            if (avatarId == null) avatarId = avatars.firstOrNull()?.id
            avatarFailed = false
        } catch (e: CancellationException) { throw e }
        catch (_: Exception) { avatarFailed = true }
    }

    fun submit() {
        if (mode == "register" && !nickname.trim().validNickname()) {
            error = "昵称须为 2–20 位字母、数字、下划线或连字符。"
            return
        }
        if (mode == "register" && !password.validNewPassword()) {
            error = "密码须为 8–128 位，并含字母和数字。"
            return
        }
        focus.clearFocus()
        error = null
        busy = true
        scope.launch {
            try {
                if (mode == "login") session.login(email.trim(), password)
                else session.register(email.trim(), password, nickname.trim(), avatarId ?: "")
                // 成功：关 sheet + 回跳（登录默认去我的，注册默认去创建 —— 对齐 iOS）
                session.showAuthSheet.value = false
                val target = session.pendingRoute ?: if (mode == "login") "me" else "create"
                session.pendingRoute = null
                if (target != "stay") goTab(nav, target)
            } catch (e: CancellationException) { throw e }
            catch (e: Exception) {
                error = (e as? ApiException)?.message ?: "请求失败，请重试"
            } finally {
                busy = false
            }
        }
    }

    ModalBottomSheet(
        modifier = Modifier.semantics { testTagsAsResourceId = true },
        onDismissRequest = { if (!busy) { session.showAuthSheet.value = false; session.pendingRoute = null } },
        sheetState = sheetState,
        containerColor = c.surface1,
        shape = HT.card,
    ) {
        Column(
            modifier = Modifier.fillMaxWidth().verticalScroll(rememberScrollState())
                .padding(horizontal = AppSize.s5.dp).padding(bottom = AppSize.s8.dp),
            verticalArrangement = Arrangement.spacedBy(AppSize.s4.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(if (mode == "login") "欢迎回来" else "注册新身份", Modifier.weight(1f),
                    color = c.textPrimary, fontFamily = HT.heading, fontWeight = FontWeight.SemiBold, fontSize = 20.sp)
                AppearanceControls()
            }
            Segmented(
                options = listOf("login" to "登录", "register" to "注册"),
                selection = mode, tag = "auth-mode",
            ) { mode = it; error = null }

            FieldLabel("邮箱")
            OutlinedTextField(
                value = email, onValueChange = { email = it },
                modifier = Modifier.fillMaxWidth().testTag("auth-email"), singleLine = true,
                placeholder = { Text("you@example.com") }, shape = HT.field,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email),
                colors = htFieldColors(),
            )
            FieldLabel("密码", hint = if (mode == "register") "至少 8 位且含字母和数字" else null)
            OutlinedTextField(
                value = password, onValueChange = { password = it },
                modifier = Modifier.fillMaxWidth().testTag("auth-password"), singleLine = true, shape = HT.field,
                visualTransformation = PasswordVisualTransformation(),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                colors = htFieldColors(),
            )

            if (mode == "register") {
                FieldLabel("昵称")
                OutlinedTextField(
                    value = nickname, onValueChange = { nickname = it.limitedTo(20) },
                    modifier = Modifier.fillMaxWidth().testTag("register-nickname"), singleLine = true, shape = HT.field,
                    colors = htFieldColors(),
                )
                FieldLabel("挑一个头像")
                if (avatarFailed) HtButton("重试加载头像", variant = BtnVariant.Ghost) { avatarRetry++ }
                else AvatarPicker(avatars = avatars, selected = avatarId, onSelect = { avatarId = it })
            }

            error?.let { HtAlert(AlertVariant.Danger, it) }

            HtButton(
                if (busy) "请稍候…" else if (mode == "login") "登录" else "创建账号",
                modifier = Modifier.fillMaxWidth().testTag("auth-submit"),
                enabled = !busy && email.isNotBlank() && password.isNotBlank() &&
                    (mode == "login" || (nickname.isNotBlank() && avatarId != null)),
            ) { submit() }
        }
    }
}

/** 注册和资料共用 2.0 头像选择。 */
@Composable
fun AvatarPicker(avatars: List<Avatar>, selected: String?, onSelect: (String) -> Unit) {
    val c = HT.colors
    if (avatars.isEmpty()) {
        Text("头像加载中…", color = c.textMuted, fontSize = AppSize.fsSm.sp)
        return
    }
    val shape = if (HT.paper) HT.field else CircleShape
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        avatars.chunked(5).forEach { line ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                line.forEach { avatar ->
                    val active = avatar.id == selected
                    Box(
                        Modifier.weight(1f).size(49.dp).testTag("avatar-${avatar.id}")
                            .semantics { contentDescription = avatar.name }
                            .border(if (active) 2.dp else 0.dp, if (active) c.signalPrimary else c.borderSubtle, shape)
                            .selectable(active, role = Role.RadioButton) { onSelect(avatar.id) },
                        contentAlignment = Alignment.Center,
                    ) { AvatarView(avatar.id, avatar.name, 39.dp) }
                }
                repeat(5 - line.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}
