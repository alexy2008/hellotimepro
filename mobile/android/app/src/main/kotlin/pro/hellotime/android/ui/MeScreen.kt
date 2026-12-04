// 「我的」Tab：个人头 + 链接列表（我创建的/我收藏的/账号设置/关于）+ 登出；
// 子屏压栈（me/created、me/favorites、me/profile）。= mobile/ios MeView。
package pro.hellotime.android.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.Logout
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.EditNote
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.platform.testTag
import kotlin.math.ceil
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation.NavHostController
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import pro.hellotime.android.AppGraph
import pro.hellotime.android.data.ApiException
import pro.hellotime.android.data.Avatar
import pro.hellotime.android.data.CapsuleListItem
import pro.hellotime.android.data.MyStats
import pro.hellotime.android.util.limitedTo
import pro.hellotime.android.util.validNickname
import pro.hellotime.android.util.validNewPassword
import pro.hellotime.android.data.ChangePasswordRequest
import pro.hellotime.android.data.UpdateProfileRequest
import pro.hellotime.android.theme.AppSize
import pro.hellotime.android.theme.HT

@Composable
fun MeScreen(nav: NavHostController) {
    val c = HT.colors
    val session = AppGraph.session
    val scope = rememberCoroutineScope()
    val user by session.currentUser.collectAsStateWithLifecycle()

    val changes by session.changes.collectAsStateWithLifecycle()
    var stats by remember(user?.id) { mutableStateOf<MyStats?>(null) }
    var failed by remember { mutableStateOf(false) }
    var retry by remember { mutableIntStateOf(0) }
    LaunchedEffect(user?.id, changes, retry) {
        if (user != null) {
            failed = false
            try { stats = AppGraph.api.myStats() }
            catch (e: CancellationException) { throw e }
            catch (_: Exception) { failed = true }
        }
    }

    Column(
        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(AppSize.s4.dp),
        verticalArrangement = Arrangement.spacedBy(AppSize.s3.dp),
    ) {
        // 个人头
        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.fillMaxWidth().clip(HT.card)
                .background(c.surface1).padding(AppSize.s4.dp),
        ) {
            AvatarView(user?.avatarId, user?.nickname ?: "?", 56.dp)
            Spacer(Modifier.width(AppSize.s3.dp))
            Column {
                Text(user?.nickname ?: "…", color = c.textPrimary, fontSize = AppSize.fsLg.sp, fontWeight = FontWeight.SemiBold)
                Text(user?.email ?: "", color = c.textMuted, fontSize = AppSize.fsSm.sp)
            }
        }

        SectionCard(Modifier.testTag("me-stats")) {
            Text("个人统计", color = c.textPrimary, fontFamily = HT.heading, fontSize = 20.sp)
            val values = listOf("已创建" to stats?.created, "已开启" to stats?.opened, "封存中" to stats?.unopened,
                "在广场" to stats?.inPlaza, "收到收藏" to stats?.favoritesReceived, "给出收藏" to stats?.favoritesGiven)
            values.chunked(3).forEach { row ->
                Row(Modifier.fillMaxWidth()) {
                    row.forEach { (label, value) ->
                        Column(Modifier.weight(1f)) {
                            Text(value?.toString() ?: "—", color = c.signalPrimary, fontSize = 21.sp)
                            Text(label, color = c.textMuted, fontSize = 12.sp)
                        }
                    }
                }
            }
            if (failed) HtButton("重试统计", variant = BtnVariant.Ghost) { retry++ }
        }
        LinkRow(Icons.Filled.EditNote, "我创建的") { nav.navigate("me/created") }
        LinkRow(Icons.Filled.FavoriteBorder, "我收藏的") { nav.navigate("me/favorites") }
        LinkRow(Icons.Filled.Settings, "账号设置") { nav.navigate("me/profile") }
        LinkRow(Icons.Filled.Info, "关于") { nav.navigate("about") }

        Row(
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.fillMaxWidth().clip(HT.card)
                .background(c.surface1)
                .clickable { scope.launch { session.logout(); goTab(nav, "plaza") } }
                .padding(AppSize.s4.dp),
        ) {
            Icon(Icons.AutoMirrored.Filled.Logout, null, tint = c.dangerFg, modifier = Modifier.width(22.dp))
            Spacer(Modifier.width(AppSize.s3.dp))
            Text("登出", color = c.dangerFg, fontSize = AppSize.fsBase.sp, fontWeight = FontWeight.Medium)
        }
    }
}

@Composable
private fun LinkRow(icon: ImageVector, label: String, onClick: () -> Unit) {
    val c = HT.colors
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.fillMaxWidth().clip(HT.card)
            .background(c.surface1).clickable { onClick() }.padding(AppSize.s4.dp),
    ) {
        Icon(icon, null, tint = c.signalPrimary, modifier = Modifier.width(22.dp))
        Spacer(Modifier.width(AppSize.s3.dp))
        Text(label, color = c.textPrimary, fontSize = AppSize.fsBase.sp)
        Spacer(Modifier.weight(1f))
        Icon(Icons.Filled.ChevronRight, null, tint = c.textMuted, modifier = Modifier.width(18.dp))
    }
}

@Composable
fun MeCreatedScreen(nav: NavHostController) = AccountCapsules(nav, favorites = false)

@Composable
fun MeFavoritesScreen(nav: NavHostController) = AccountCapsules(nav, favorites = true)

private const val ACCOUNT_PAGE_SIZE = 20

@Composable
private fun AccountCapsules(nav: NavHostController, favorites: Boolean) {
    val c = HT.colors
    val changes by AppGraph.session.changes.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    var items by remember { mutableStateOf<List<CapsuleListItem>>(emptyList()) }
    var requestedPages by rememberSaveable { mutableIntStateOf(1) }
    var total by remember { mutableIntStateOf(0) }
    var retry by remember { mutableIntStateOf(0) }
    var loading by remember { mutableStateOf(true) }
    var failed by remember { mutableStateOf(false) }
    var pending by remember { mutableStateOf<CapsuleListItem?>(null) }
    var modifying by remember { mutableStateOf(false) }

    LaunchedEffect(requestedPages, changes, retry) {
        loading = true
        failed = false
        try {
            suspend fun fetch(page: Int) = if (favorites) AppGraph.api.myFavorites(page, ACCOUNT_PAGE_SIZE)
                else AppGraph.api.myCapsules(page, ACCOUNT_PAGE_SIZE)
            val first = fetch(1)
            val count = first.pagination.total
            val pages = minOf(requestedPages, maxOf(1, first.pagination.totalPages))
            val loaded = buildList {
                addAll(first.items)
                for (page in 2..pages) addAll(fetch(page).items)
            }
            items = loaded.distinctBy { it.id }
            total = count
        } catch (e: CancellationException) { throw e }
        catch (_: Exception) { failed = true }
        finally { loading = false }
    }

    fun remove(item: CapsuleListItem) {
        if (modifying) return
        modifying = true
        scope.launch {
            try {
                if (favorites) AppGraph.api.unfavorite(item.id) else AppGraph.api.deleteMyCapsule(item.id)
                items = items.filterNot { it.id == item.id }
                total = maxOf(0, total - 1)
                AppGraph.session.changed()
            } catch (e: CancellationException) { throw e }
            catch (e: Exception) { AppGraph.session.report(e) }
            finally { modifying = false }
        }
    }

    LazyColumn(
        Modifier.fillMaxSize(),
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        item {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("共 $total 条", color = c.textMuted, modifier = Modifier.weight(1f))
                if (!favorites) HtButton("写一枚胶囊", size = BtnSize.Sm) { goTab(nav, "create") }
            }
        }
        if (failed) item {
            HtAlert(AlertVariant.Danger, "加载失败，请重试。")
            HtButton("重试", Modifier.testTag("list-retry"), variant = BtnVariant.Ghost) { retry++ }
        }
        if (loading && items.isEmpty()) item { CircularProgressIndicator() }
        if (!loading && !failed && items.isEmpty()) item {
            Text(if (favorites) "还没有收藏任何胶囊" else "还没有创建任何胶囊",
                Modifier.testTag("list-empty"), color = c.textMuted)
        }
        items(items, key = { it.id }) { item ->
            CapsuleCard(item, showCreator = favorites, rightSlot = {
                if (!favorites) Text("♥ ${item.favoriteCount}", color = c.favoriteActive, modifier = Modifier.padding(end = 6.dp))
                HtButton(if (favorites) "取消收藏" else "删除", Modifier.testTag(if (favorites) "remove-favorite" else "delete-capsule"),
                    variant = if (favorites) BtnVariant.Ghost else BtnVariant.Danger, size = BtnSize.Sm, enabled = !modifying) {
                    if (favorites) remove(item) else pending = item
                }
            }) { nav.navigate("capsule/${item.code}") }
        }
        if (items.size < total && !failed) item {
            HtButton(if (loading) "加载中…" else "加载更多", Modifier.fillMaxWidth().testTag("list-next"),
                variant = BtnVariant.Ghost, enabled = !loading) {
                requestedPages = maxOf(requestedPages + 1, ceil(items.size.toDouble() / ACCOUNT_PAGE_SIZE).toInt() + 1)
            }
        }
    }

    pending?.let { item ->
        ConfirmDialog("删除这枚胶囊？", "删除后不可恢复，收藏也会被移除。", "删除",
            onCancel = { pending = null }, onConfirm = { pending = null; remove(item) })
    }
}

// ---------- 账号设置 ----------

@Composable
fun MeProfileScreen(nav: NavHostController) {
    val c = HT.colors
    val session = AppGraph.session
    val scope = rememberCoroutineScope()
    val user by session.currentUser.collectAsStateWithLifecycle()

    var avatars by remember { mutableStateOf<List<Avatar>>(emptyList()) }
    var nickname by rememberSaveable { mutableStateOf(user?.nickname ?: "") }
    var avatarId by rememberSaveable { mutableStateOf(user?.avatarId) }
    var profileBusy by remember { mutableStateOf(false) }
    var profileMsg by remember { mutableStateOf<Pair<AlertVariant, String>?>(null) }

    var oldPwd by remember { mutableStateOf("") }
    var newPwd by remember { mutableStateOf("") }
    var confirmPwd by remember { mutableStateOf("") }
    var pwdBusy by remember { mutableStateOf(false) }
    var pwdMsg by remember { mutableStateOf<Pair<AlertVariant, String>?>(null) }

    LaunchedEffect(Unit) {
        runCatching { AppGraph.api.avatars() }.onSuccess { avatars = it }
    }

    Column(
        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(AppSize.s4.dp),
        verticalArrangement = Arrangement.spacedBy(AppSize.s5.dp),
    ) {
        SectionCard {
            Text("基本信息", color = c.textPrimary, fontSize = AppSize.fsLg.sp, fontWeight = FontWeight.SemiBold)
            FieldLabel("邮箱")
            Text(user?.email ?: "", color = c.textMuted, fontSize = AppSize.fsBase.sp)
            FieldLabel("昵称")
            OutlinedTextField(
                value = nickname, onValueChange = { nickname = it.limitedTo(20) },
                modifier = Modifier.fillMaxWidth(), singleLine = true, colors = htFieldColors(),
            )
            FieldLabel("头像")
            AvatarPicker(avatars = avatars, selected = avatarId, onSelect = { avatarId = it })
            profileMsg?.let { HtAlert(it.first, it.second) }
            Row(horizontalArrangement = Arrangement.spacedBy(AppSize.s2.dp), modifier = Modifier.fillMaxWidth()) {
                Spacer(Modifier.weight(1f))
                HtButton("重置", variant = BtnVariant.Ghost) {
                    nickname = user?.nickname ?: ""; avatarId = user?.avatarId
                }
                HtButton(if (profileBusy) "保存中…" else "保存", enabled = !profileBusy) {
                    val u = user ?: return@HtButton
                    profileMsg = null
                    val newNick = nickname.trim().takeIf { it != u.nickname }
                    if (newNick != null && !newNick.validNickname()) {
                        profileMsg = AlertVariant.Danger to "昵称须为 2–20 位字母、数字、下划线或连字符。"
                        return@HtButton
                    }
                    val newAvatar = avatarId.takeIf { it != null && it != u.avatarId }
                    if (newNick == null && newAvatar == null) {
                        profileMsg = AlertVariant.Info to "没有改动"
                        return@HtButton
                    }
                    profileBusy = true
                    scope.launch {
                        try {
                            val updated = AppGraph.api.updateProfile(UpdateProfileRequest(nickname = newNick, avatarId = newAvatar))
                            session.setCurrentUser(updated)
                            profileMsg = AlertVariant.Success to "已保存"
                        } catch (e: CancellationException) { throw e }
                        catch (e: Exception) {
                            profileMsg = AlertVariant.Danger to ((e as? ApiException)?.message ?: "保存失败")
                        } finally { profileBusy = false }
                    }
                }
            }
        }

        SectionCard {
            Text("修改密码", color = c.textPrimary, fontSize = AppSize.fsLg.sp, fontWeight = FontWeight.SemiBold)
            FieldLabel("当前密码")
            OutlinedTextField(
                value = oldPwd, onValueChange = { oldPwd = it }, singleLine = true,
                modifier = Modifier.fillMaxWidth(), visualTransformation = PasswordVisualTransformation(), colors = htFieldColors(),
            )
            FieldLabel("新密码", hint = "至少 8 位且含字母和数字；保存后所有登录会失效")
            OutlinedTextField(
                value = newPwd, onValueChange = { newPwd = it }, singleLine = true,
                modifier = Modifier.fillMaxWidth(), visualTransformation = PasswordVisualTransformation(), colors = htFieldColors(),
            )
            FieldLabel("确认新密码")
            OutlinedTextField(
                value = confirmPwd, onValueChange = { confirmPwd = it }, singleLine = true,
                modifier = Modifier.fillMaxWidth(), visualTransformation = PasswordVisualTransformation(), colors = htFieldColors(),
            )
            pwdMsg?.let { HtAlert(it.first, it.second) }
            Row(modifier = Modifier.fillMaxWidth()) {
                Spacer(Modifier.weight(1f))
                HtButton(
                    if (pwdBusy) "更新中…" else "更新密码",
                    enabled = !pwdBusy && oldPwd.isNotEmpty() && newPwd.isNotEmpty(),
                ) {
                    pwdMsg = null
                    if (!newPwd.validNewPassword()) {
                        pwdMsg = AlertVariant.Danger to "新密码须为 8–128 位，并含字母和数字。"
                        return@HtButton
                    }
                    if (newPwd != confirmPwd) {
                        pwdMsg = AlertVariant.Danger to "两次输入的新密码不一致"
                        return@HtButton
                    }
                    pwdBusy = true
                    scope.launch {
                        try {
                            AppGraph.api.changePassword(ChangePasswordRequest(oldPwd, newPwd))
                            session.clearSession()
                            session.pendingRoute = "me"
                            session.showAuthSheet.value = true
                            session.banner.value = "密码已更新，请重新登录。"
                            nav.navigate("plaza") { popUpTo("plaza"); launchSingleTop = true }
                        } catch (e: CancellationException) { throw e }
                        catch (e: Exception) {
                            pwdMsg = AlertVariant.Danger to ((e as? ApiException)?.message ?: "修改失败")
                        } finally { pwdBusy = false }
                    }
                }
            }
        }
        VSpace(AppSize.s8)
    }
}
