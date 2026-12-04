package pro.hellotime.android.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.navigation.NavHostController
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import pro.hellotime.android.AppGraph
import pro.hellotime.android.data.CapsuleListItem
import pro.hellotime.android.data.PaginatedCapsules
import pro.hellotime.android.data.PlazaStats
import pro.hellotime.android.theme.HT
import pro.hellotime.android.util.DateUtil
import pro.hellotime.android.util.limitedTo
import java.time.Instant

@Composable
fun PlazaScreen(nav: NavHostController) {
    val c = HT.colors
    val version by AppGraph.session.revision.collectAsStateWithLifecycle()
    val changes by AppGraph.session.changes.collectAsStateWithLifecycle()
    var sort by rememberSaveable { mutableStateOf("new") }
    var filter by rememberSaveable { mutableStateOf("all") }
    var query by rememberSaveable { mutableStateOf("") }
    var page by rememberSaveable { mutableIntStateOf(1) }
    var retry by remember { mutableIntStateOf(0) }
    var stats by remember { mutableStateOf<PlazaStats?>(null) }
    var featured by remember(version) { mutableStateOf<CapsuleListItem?>(null) }
    var result by remember(query, sort, filter, page, version) { mutableStateOf<PaginatedCapsules?>(null) }
    var error by remember(query, sort, filter, page, version) { mutableStateOf(false) }
    var settledQuery by remember { mutableStateOf("") }
    val activeQuery = query.trim()
    val currentStats = stats.takeIf { settledQuery == activeQuery }

    LaunchedEffect(activeQuery, sort, filter, page, version, changes, retry) {
        error = false
        if (settledQuery != activeQuery) delay(300)
        try {
            coroutineScope {
                val listing = async { AppGraph.api.plaza(sort, filter, activeQuery, page) }
                val summary = async { AppGraph.api.plazaStats(activeQuery) }
                val loaded = listing.await()
                val counts = summary.await()
                val last = maxOf(1, loaded.pagination.totalPages)
                if (page > last) { page = last; return@coroutineScope }
                stats = counts
                settledQuery = activeQuery
                result = loaded
            }
        } catch (e: CancellationException) { throw e }
        catch (_: Exception) { result = null; error = true }
    }

    LaunchedEffect(version, changes, retry) {
        try { featured = AppGraph.api.plaza("hot", "unopened", pageSize = 1).items.firstOrNull() }
        catch (e: CancellationException) { throw e }
        catch (_: Exception) { featured = null }
    }

    LaunchedEffect(stats?.nextOpenAt) {
        stats?.nextOpenAt?.let {
            val wait = DateUtil.parse(it).toEpochMilli() - Instant.now().toEpochMilli()
            if (wait > 0) { delay(wait + 500); retry++ }
        }
    }

    LazyColumn(contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        item("hero") { PlazaHero(nav) }
        item("stats") { PlazaOverview(currentStats) }
        featured?.let { special ->
            item("featured") {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("最受期待的一枚", color = c.textPrimary, fontFamily = HT.heading, fontSize = 20.sp, fontWeight = FontWeight.SemiBold)
                    CapsuleCard(special) { nav.navigate("capsule/${special.code}") }
                }
            }
        }
        item("filters") {
            val paper = HT.paper
            val panel = if (paper) Modifier else Modifier.background(c.surface1, HT.card).border(1.dp, c.borderSubtle, HT.card).padding(12.dp)
            Column(Modifier.fillMaxWidth().then(panel), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("排序", color = c.textMuted, fontSize = 12.sp)
                Segmented(listOf("new" to "最新", "hot" to "热门"), sort, tag = "sort-option") { sort = it; page = 1 }
                Text("状态", color = c.textMuted, fontSize = 12.sp)
                val options = listOf("all" to "全部", "unopened" to "封存中", "opened" to "已开启")
                Segmented(options.map { (key, label) -> key to (currentStats?.counts?.get(key)?.let { "$label $it" } ?: label) },
                    filter, tag = "filter-option") { filter = it; page = 1 }
                OutlinedTextField(
                    query, { query = it.limitedTo(50); page = 1 }, Modifier.fillMaxWidth().testTag("plaza-search"),
                    singleLine = true, placeholder = { Text("搜索标题或昵称…") },
                    leadingIcon = if (paper) null else { { Icon(Icons.Filled.Search, null, tint = c.textMuted) } },
                    trailingIcon = if (paper || query.isEmpty()) null else { {
                        IconButton(onClick = { query = ""; page = 1 }) { Icon(Icons.Filled.Close, "清空搜索") }
                    } },
                    colors = htFieldColors(), shape = if (paper) HT.field else HT.pill,
                )
            }
        }
        val loaded = result
        when {
            error -> item("error") {
                Column(Modifier.testTag("list-error"), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    HtAlert(AlertVariant.Danger, "广场加载失败，请稍后再试")
                    HtButton("重试", Modifier.testTag("list-retry"), variant = BtnVariant.Ghost) { retry++ }
                }
            }
            loaded == null -> item("loading") {
                Box(Modifier.fillMaxWidth().height(100.dp), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
            }
            loaded.items.isEmpty() -> item("empty") {
                Column(Modifier.testTag("list-empty")) {
                    Text("没有找到符合条件的胶囊", color = c.textMuted)
                    HtButton("写一枚胶囊", variant = BtnVariant.Ghost, size = BtnSize.Sm) { goTab(nav, "create") }
                }
            }
            else -> {
                items(loaded.items, key = { it.id }) { item -> CapsuleCard(item) { nav.navigate("capsule/${item.code}") } }
                item("paging") { PaginationBar(page, loaded.pagination.totalPages, loaded.pagination.total) { page = it } }
            }
        }
    }
}

@Composable
private fun PlazaHero(nav: NavHostController) {
    val paper = HT.paper
    val c = HT.colors
    val shape = HT.card
    val background = if (paper) Modifier.background(c.surface1) else {
        Modifier.background(Brush.linearGradient(listOf(c.surface1, c.accentPrimary.copy(alpha = .16f), c.surface1)))
    }
    SectionCard(
        modifier = Modifier.clip(shape).then(background).border(1.dp, c.borderSubtle, shape),
        padding = PaddingValues(16.dp),
        painted = false,
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f)) {
                if (!paper) Canvas(Modifier.matchParentSize()) {
                    listOf(.08f to .21f, .17f to .70f, .85f to .67f, .94f to .20f).forEach { (x, y) ->
                        val anchor = Offset(size.width * x, size.height * y)
                        drawLine(c.accentPrimary, anchor - Offset(4.dp.toPx(), 0f), anchor + Offset(4.dp.toPx(), 0f))
                        drawLine(c.accentPrimary, anchor - Offset(0f, 4.dp.toPx()), anchor + Offset(0f, 4.dp.toPx()))
                    }
                }
                Column(Modifier.fillMaxWidth(), horizontalAlignment = if (paper) Alignment.Start else Alignment.CenterHorizontally) {
                    Text(buildAnnotatedString {
                        append("把此刻，寄给")
                        withStyle(SpanStyle(color = c.signalPrimary)) { append("未来") }
                    }, color = c.textPrimary, fontFamily = HT.heading, fontSize = 26.sp, fontWeight = FontWeight.Bold,
                        textAlign = if (paper) TextAlign.Start else TextAlign.Center)
                    Spacer(Modifier.height(7.dp))
                    Text(if (paper) "写一封信，交给未来的某一天。" else "选一个未来的时刻，把此刻封进胶囊。",
                        color = c.textSecondary, fontSize = 13.sp)
                }
            }
            if (paper) CapsuleArtwork(null, Modifier.width(100.dp).height(69.dp).rotate(-8f))
        }
        HtButton("写一枚胶囊", Modifier.fillMaxWidth().testTag("home-create")) { goTab(nav, "create") }
        Text("手里有胶囊码？", color = c.textPrimary, fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
        CapsuleCodeInput(nav)
    }
}

@Composable
private fun PlazaOverview(stats: PlazaStats?) {
    val c = HT.colors
    SectionCard(Modifier.testTag("plaza-stats"), padding = PaddingValues(16.dp)) {
        Text("广场概览", color = c.textPrimary, fontFamily = HT.heading, fontSize = 20.sp, fontWeight = FontWeight.SemiBold)
        Row(Modifier.fillMaxWidth()) {
            listOf("all" to "全部", "unopened" to "封存中", "opened" to "已开启").forEach { (key, label) ->
                Column(Modifier.weight(1f)) {
                    Text(stats?.counts?.get(key)?.toString() ?: "—", color = c.signalPrimary, fontSize = 22.sp)
                    Text(label, color = c.textMuted, fontSize = 12.sp)
                }
            }
        }
        Text("最远开启 ${stats?.farthestOpenAt?.let(DateUtil::display) ?: "—"}", color = c.textSecondary, fontSize = 13.sp)
        Text("最近开启 ${stats?.nextOpenAt?.let(DateUtil::display) ?: "—"}", color = c.textSecondary, fontSize = 13.sp)
    }
}
