package pro.hellotime.android.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.*
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation.NavGraph.Companion.findStartDestination
import androidx.navigation.NavHostController
import androidx.navigation.compose.*
import pro.hellotime.android.AppGraph
import pro.hellotime.android.data.Skin
import pro.hellotime.android.theme.HT

private data class TabSpec(val route: String, val icon: ImageVector, val label: String)
private val tabs = listOf(
    TabSpec("plaza", Icons.Filled.GridView, "广场"),
    TabSpec("open", Icons.Filled.LockOpen, "开启"),
    TabSpec("create", Icons.Filled.AddCircleOutline, "创建"),
    TabSpec("me", Icons.Outlined.Person, "我的"),
)

@Composable
fun RootView() {
    val c = HT.colors
    val nav = rememberNavController()
    val session = AppGraph.session
    val hydrated by session.hydrated.collectAsStateWithLifecycle()
    val user by session.currentUser.collectAsStateWithLifecycle()
    val version by session.revision.collectAsStateWithLifecycle()
    val showAuth by session.showAuthSheet.collectAsStateWithLifecycle()
    val prompt by session.loginPrompt.collectAsStateWithLifecycle()
    val banner by session.banner.collectAsStateWithLifecycle()
    val backStack by nav.currentBackStackEntryAsState()
    val route = backStack?.destination?.route ?: "plaza"
    val tabRoute = selectedTab(route, nav.previousBackStackEntry?.destination?.route)
    val protected = route == "create" || route.startsWith("me")

    LaunchedEffect(hydrated, user?.id, route) {
        if (hydrated && user == null && protected) {
            nav.navigate("plaza") { popUpTo("plaza"); launchSingleTop = true }
        }
    }
    Scaffold(
        modifier = Modifier.semantics { testTagsAsResourceId = true },
        containerColor = c.surface0,
        topBar = { if (hydrated) Header(nav, route) },
        bottomBar = { if (hydrated) BottomBar(nav, tabRoute) },
    ) { pad ->
        Box(Modifier.fillMaxSize().padding(pad).consumeWindowInsets(pad).imePadding()) {
            if (!hydrated) {
                CircularProgressIndicator(Modifier.align(Alignment.Center))
            } else {
                NavHost(nav, startDestination = "plaza") {
                    composable("plaza") { PlazaScreen(nav) }
                    composable("open") { OpenScreen(nav) }
                    composable("create") { user?.let { key(version, it.id) { CreateScreen(nav, it.id) } } }
                    composable("me") { user?.let { key(version) { MeScreen(nav) } } }
                    composable("me/created") { user?.let { key(version) { MeCreatedScreen(nav) } } }
                    composable("me/favorites") { user?.let { key(version) { MeFavoritesScreen(nav) } } }
                    composable("me/profile") { user?.let { key(version) { MeProfileScreen(nav) } } }
                    composable("about") { AboutScreen() }
                    composable("capsule/{code}") { entry ->
                        CapsuleDetailScreen(nav, entry.arguments?.getString("code").orEmpty(), entry)
                    }
                }
                banner?.let {
                    Row(
                        Modifier.align(Alignment.TopCenter).padding(12.dp).clip(HT.shape)
                            .background(c.surfaceRaised).border(1.dp, c.borderDefault, HT.shape)
                            .testTag("toast").padding(start = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(it, Modifier.weight(1f, fill = false), color = c.textPrimary)
                        IconButton(onClick = { session.banner.value = null }) {
                            Icon(Icons.Filled.Close, "关闭提示", tint = c.textMuted)
                        }
                    }
                }
            }
        }
    }

    prompt?.let {
        ConfirmDialog(
            title = "请先登录",
            message = if (it == "create") "登录后就可以创建胶囊。" else if (it == "me") "登录后查看你的胶囊与收藏。" else "登录后才能收藏这枚胶囊。",
            confirm = "去登录",
            onCancel = { session.loginPrompt.value = null },
            onConfirm = session::acceptLogin,
        )
    }
    if (showAuth) AuthSheet(nav)
}

private fun selectedTab(route: String, previous: String?): String =
    (if (route == "capsule/{code}" || route == "about") previous ?: "plaza" else route).substringBefore('/')

fun goTab(nav: NavHostController, route: String) {
    if ((route == "create" || route == "me") && !AppGraph.session.canAccessProtected) {
        AppGraph.session.requireLogin(route)
        return
    }
    val current = nav.currentDestination?.route ?: "plaza"
    if (selectedTab(current, nav.previousBackStackEntry?.destination?.route) == route) {
        if (current != route) nav.popBackStack(route, inclusive = false)
        return
    }
    nav.navigate(route) {
        popUpTo(nav.graph.findStartDestination().id) { saveState = true }
        launchSingleTop = true
        restoreState = true
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Header(nav: NavHostController, route: String) {
    val c = HT.colors
    val title = when (route) {
        "plaza" -> "胶囊广场"
        "open" -> "开启胶囊"
        "create" -> "写一枚胶囊"
        "me" -> "我的"
        "capsule/{code}" -> "胶囊详情"
        "about" -> "关于"
        "me/created" -> "我创建的"
        "me/favorites" -> "我收藏的"
        "me/profile" -> "账号设置"
        else -> ""
    }
    TopAppBar(
        title = { Text(title, fontFamily = HT.heading, fontSize = 17.sp, fontWeight = FontWeight.SemiBold) },
        colors = TopAppBarDefaults.topAppBarColors(containerColor = c.surface0, titleContentColor = c.textPrimary),
        navigationIcon = {
            if (route == "plaza") {
                IconButton(onClick = { nav.navigate("about") }, modifier = Modifier.testTag("nav-about")) {
                    Icon(Icons.Filled.Info, "关于", tint = c.textSecondary, modifier = Modifier.size(21.dp))
                }
            } else if (route == "capsule/{code}" || route.startsWith("me/") || route == "about") {
                IconButton(onClick = { nav.popBackStack() }) {
                    Icon(Icons.AutoMirrored.Filled.ArrowBack, "返回", tint = c.textSecondary)
                }
            }
        },
        actions = { AppearanceControls() },
        expandedHeight = 54.dp,
    )
}

@Composable
fun AppearanceControls() {
    val c = HT.colors
    val skin by AppGraph.theme.skin.collectAsStateWithLifecycle()
    val dark by AppGraph.theme.dark.collectAsStateWithLifecycle()
    Row(verticalAlignment = Alignment.CenterVertically) {
        Segmented(Skin.entries.map { it.name.lowercase() to it.label }, skin.name.lowercase(),
            tag = "skin-option", compact = true) { name ->
            AppGraph.theme.select(Skin.entries.first { it.name.equals(name, ignoreCase = true) })
        }
        IconButton(onClick = AppGraph.theme::toggle, modifier = Modifier.testTag("theme-toggle")) {
            Icon(if (dark) Icons.Filled.LightMode else Icons.Filled.DarkMode, "切换明暗", tint = c.textSecondary, modifier = Modifier.size(21.dp))
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun BottomBar(nav: NavHostController, route: String) {
    val c = HT.colors
    val shape = if (HT.paper) HT.field else HT.pill
    val keyboardOpen = WindowInsets.isImeVisible
    if (keyboardOpen) return
    Box(Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 16.dp, vertical = 7.dp)) {
        NavigationBar(
            Modifier.fillMaxWidth().height(65.dp).shadow(8.dp, shape).clip(shape)
                .border(1.dp, c.borderSubtle, shape),
            containerColor = c.surface1,
            windowInsets = WindowInsets(0, 0, 0, 0),
        ) {
            tabs.forEach { tab ->
                val selected = route == tab.route
                NavigationBarItem(
                    selected = selected, onClick = { goTab(nav, tab.route) },
                    modifier = Modifier.testTag("tab-${tab.route}"),
                    icon = { Icon(tab.icon, null, modifier = Modifier.size(21.dp)) },
                    label = { Text(tab.label, fontSize = 11.sp) },
                    colors = NavigationBarItemDefaults.colors(
                        selectedIconColor = c.signalPrimary, selectedTextColor = c.signalPrimary,
                        unselectedIconColor = c.textSecondary, unselectedTextColor = c.textSecondary,
                        indicatorColor = c.signalSubtle,
                    ),
                )
            }
        }
    }
}
