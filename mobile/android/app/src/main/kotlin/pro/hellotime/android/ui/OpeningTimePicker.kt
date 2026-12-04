package pro.hellotime.android.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import pro.hellotime.android.theme.HT
import pro.hellotime.android.util.DateUtil
import pro.hellotime.android.util.latestOpening
import java.time.*
import java.time.format.DateTimeFormatter
import kotlin.math.*

private val timeFormat = DateTimeFormatter.ofPattern("HH:mm")

@Composable
fun OpeningTimePicker(value: Instant, onChange: (Instant) -> Unit) {
    val paper = HT.paper
    val c = HT.colors
    val zone = ZoneId.systemDefault()
    val now = rememberNow()
    val lower = now.plusSeconds(75)
    val upper = latestOpening(now).minusSeconds(60)
    val local = value.atZone(zone)
    val first = lower.atZone(zone).toLocalDate()
    val last = upper.atZone(zone).toLocalDate()
    var expanded by rememberSaveable { mutableStateOf(false) }
    var displayedMonth by rememberSaveable { mutableStateOf(YearMonth.from(local).toString()) }
    var minuteHand by rememberSaveable { mutableStateOf(false) }
    val requester = remember { BringIntoViewRequester() }
    val choose: (Instant) -> Unit = { selected -> onChange(selected.coerceIn(lower, upper)) }

    fun chooseDay(day: LocalDate) {
        val selected = day.atTime(local.toLocalTime()).atZone(zone).toInstant().coerceIn(lower, upper)
        displayedMonth = YearMonth.from(selected.atZone(zone)).toString()
        onChange(selected)
    }

    Row(Modifier.fillMaxWidth().background(c.surface3, HT.field).border(1.dp, c.borderSubtle, HT.field)
        .clickable(role = Role.Button) {
            expanded = !expanded
            if (expanded) displayedMonth = YearMonth.from(local).toString()
        }.testTag("create-openat").padding(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(DateUtil.display(value.toString()), color = c.textPrimary, fontWeight = FontWeight.SemiBold)
            Text(DateUtil.distance(value.toString(), now), color = c.textMuted, fontSize = 13.sp)
        }
        Icon(if (expanded) Icons.Filled.KeyboardArrowUp else Icons.Filled.KeyboardArrowDown,
            if (expanded) "收起选时面板" else "展开选时面板", tint = c.signalPrimary)
    }
    if (!expanded) return
    LaunchedEffect(Unit) { delay(80); requester.bringIntoView() }
    Column(Modifier.fillMaxWidth().bringIntoViewRequester(requester).testTag(if (paper) "paper-ruler" else "amber-orbit"),
        verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(if (paper) "时间标尺" else "十年星轨", color = c.signalPrimary, fontWeight = FontWeight.SemiBold)
        val span = upper.epochSecond - lower.epochSecond
        val fraction = ((value.epochSecond - lower.epochSecond).toDouble() / span).coerceIn(0.0, 1.0).toFloat()
        val chooseFraction by rememberUpdatedState<(Float) -> Unit> { part ->
            chooseDay(lower.plusSeconds((part.coerceIn(0f, 1f) * span).toLong()).atZone(zone).toLocalDate())
        }
        Canvas(Modifier.fillMaxWidth().height(39.dp)
            .pointerInput(Unit) { detectTapGestures { chooseFraction(it.x / size.width) } }
            .pointerInput(Unit) { detectDragGestures { change, _ -> change.consume(); chooseFraction(change.position.x / size.width) } }) {
            val pad = 8.dp.toPx()
            val width = size.width - pad * 2
            if (paper) {
                repeat(21) { i ->
                    val x = pad + width * i / 20
                    val height = if (i % 5 == 0) 16.dp.toPx() else 8.dp.toPx()
                    drawLine(c.borderDefault, Offset(x, center.y - height / 2), Offset(x, center.y + height / 2))
                }
            } else {
                val path = Path().apply {
                    moveTo(pad, center.y + 7.dp.toPx())
                    quadraticTo(center.x, 0f, size.width - pad, center.y + 7.dp.toPx())
                }
                drawPath(path, c.accentPrimary, style = Stroke(1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(5f, 7f))))
            }
            val y = if (paper) center.y else (center.y + 7.dp.toPx()) * (1 - 2 * fraction * (1 - fraction))
            drawCircle(c.signalSubtle, radius = 11.dp.toPx(), center = Offset(pad + width * fraction, y))
            drawCircle(c.signalPrimary, radius = 6.dp.toPx(), center = Offset(pad + width * fraction, y))
        }
        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            for (year in first.year..last.year) {
                HtButton(year.toString(), variant = if (year == local.year) BtnVariant.Primary else BtnVariant.Ghost, size = BtnSize.Sm) {
                    chooseDay(local.toLocalDate().withYear(year))
                }
            }
        }
    }
    val month = YearMonth.parse(displayedMonth)
    CalendarGrid(month, first, last, local.toLocalDate(), { displayedMonth = it.toString() }, ::chooseDay)
    if (!paper) {
        Row(horizontalArrangement = Arrangement.spacedBy(7.dp)) {
            HtButton("时 %02d".format(local.hour), variant = if (!minuteHand) BtnVariant.Primary else BtnVariant.Ghost, size = BtnSize.Sm) { minuteHand = false }
            HtButton("分 %02d".format(local.minute), variant = if (minuteHand) BtnVariant.Primary else BtnVariant.Ghost, size = BtnSize.Sm) { minuteHand = true }
            HtButton(if (local.hour < 12) "上午" else "下午", variant = BtnVariant.Ghost, size = BtnSize.Sm) {
                choose(local.withHour((local.hour + 12) % 24).toInstant())
            }
        }
        AmberClock(local, minuteHand, choose) { minuteHand = true }
    }
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
        listOf("−1时" to -3600L, "−1分" to -60L).forEach { (label, seconds) ->
            HtButton(label, variant = BtnVariant.Ghost, size = BtnSize.Sm) { choose(value.plusSeconds(seconds)) }
        }
        Text(local.format(timeFormat), color = c.textPrimary, fontFamily = FontFamily.Monospace, fontSize = 15.sp)
        listOf("+1分" to 60L, "+1时" to 3600L).forEach { (label, seconds) ->
            HtButton(label, variant = BtnVariant.Ghost, size = BtnSize.Sm) { choose(value.plusSeconds(seconds)) }
        }
    }
    HtButton("就这一刻", Modifier.fillMaxWidth().testTag("openat-confirm")) { expanded = false }
}

@Composable
private fun CalendarGrid(
    month: YearMonth, first: LocalDate, last: LocalDate, selectedDay: LocalDate,
    onMonth: (YearMonth) -> Unit, onDay: (LocalDate) -> Unit,
) {
    val c = HT.colors
    Column(Modifier.fillMaxWidth().testTag("openat-calendar")) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = { onMonth(month.minusMonths(1)) }, enabled = month > YearMonth.from(first)) {
                Icon(Icons.AutoMirrored.Filled.KeyboardArrowLeft, "上个月", tint = c.textSecondary)
            }
            Text("${month.year} 年 ${month.monthValue} 月", color = c.textPrimary, fontWeight = FontWeight.SemiBold)
            IconButton(onClick = { onMonth(month.plusMonths(1)) }, enabled = month < YearMonth.from(last)) {
                Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, "下个月", tint = c.textSecondary)
            }
        }
        Row(Modifier.fillMaxWidth()) {
            listOf("一", "二", "三", "四", "五", "六", "日").forEach {
                Box(Modifier.weight(1f).height(24.dp), contentAlignment = Alignment.Center) {
                    Text(it, color = c.textMuted, fontSize = 11.sp)
                }
            }
        }
        val start = month.atDay(1).minusDays((month.atDay(1).dayOfWeek.value - 1).toLong())
        val weeks = (month.lengthOfMonth() + month.atDay(1).dayOfWeek.value + 5) / 7
        repeat(weeks) { row ->
            Row(Modifier.fillMaxWidth()) {
                repeat(7) { col ->
                    val day = start.plusDays((row * 7 + col).toLong())
                    val available = YearMonth.from(day) == month && day in first..last
                    val active = day == selectedDay
                    val shape = if (HT.paper) HT.field else CircleShape
                    Box(Modifier.weight(1f).height(38.dp)
                        .then(if (active) Modifier.background(c.signalSubtle, shape).border(1.dp, c.signalPrimary, shape) else Modifier)
                        .semantics { selected = active; contentDescription = day.toString() }
                        .clickable(enabled = available, role = Role.Button) { onDay(day) },
                        contentAlignment = Alignment.Center) {
                        Text(day.dayOfMonth.toString(), color = when {
                            active -> c.signalPrimary
                            available -> c.textPrimary
                            else -> c.textMuted.copy(alpha = .48f)
                        }, fontSize = 12.sp)
                    }
                }
            }
        }
    }
}

@Composable
private fun AmberClock(local: ZonedDateTime, minuteHand: Boolean, onChange: (Instant) -> Unit, onFinish: () -> Unit) {
    val c = HT.colors
    val hourTurns by animateFloatAsState((local.hour % 12 + local.minute / 60f) / 12f, label = "时针")
    val minuteTurns by animateFloatAsState(local.minute / 60f, label = "分针")
    val finish by rememberUpdatedState(onFinish)
    val current by rememberUpdatedState(local)
    val hourMode by rememberUpdatedState(!minuteHand)
    fun fraction(point: Offset, width: Float): Double {
        val angle = atan2(point.x - width / 2, width / 2 - point.y)
        return ((angle / (2 * PI)) + 1) % 1
    }
    val chooseClock by rememberUpdatedState<(Offset, Float, Int?) -> Int> { point, width, previous ->
        val part = fraction(point, width)
        val minute = (part * 60).roundToInt() % 60
        val hour = (local.hour / 12) * 12 + ((part * 12).roundToInt() % 12)
        val next = when {
            hourMode -> current.withHour(hour)
            previous == null -> current.withMinute(minute)
            else -> current.plusMinutes((((minute - previous + 90) % 60) - 30).toLong())
        }
        onChange(next.withSecond(0).withNano(0).toInstant())
        minute
    }
    Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
        Box(Modifier.size(184.dp).testTag("amber-clock").semantics { contentDescription = "琥珀时钟表盘" }
            .pointerInput(Unit) { detectTapGestures { chooseClock(it, size.width.toFloat(), null); finish() } }
            .pointerInput(Unit) {
                var previous: Int? = null
                detectDragGestures(
                    onDragEnd = { previous = null; finish() },
                    onDragCancel = { previous = null },
                ) { change, _ ->
                    change.consume()
                    previous = chooseClock(change.position, size.width.toFloat(), previous)
                }
            },
            contentAlignment = Alignment.Center,
        ) {
            Canvas(Modifier.matchParentSize()) {
                val radius = size.minDimension / 2 - 3.dp.toPx()
                drawCircle(Brush.radialGradient(listOf(c.signalSubtle, c.surface3)))
                drawCircle(c.accentPrimary, radius, style = Stroke(1.dp.toPx()))
                repeat(60) { i ->
                    val angle = i * PI / 30
                    val direction = Offset(sin(angle).toFloat(), -cos(angle).toFloat())
                    val tip = center + direction * (radius - 4.dp.toPx())
                    val inner = center + direction * (radius - (if (i % 5 == 0) 9 else 7).dp.toPx())
                    drawLine(if (i % 5 == 0) c.signalPrimary else c.borderDefault, inner, tip, 1.dp.toPx())
                }
                fun hand(turns: Float, length: Float, color: androidx.compose.ui.graphics.Color, width: Float) {
                    val angle = turns * 2 * PI
                    val end = center + Offset(sin(angle).toFloat(), -cos(angle).toFloat()) * (radius * length)
                    drawLine(color, center, end, width.dp.toPx(), StrokeCap.Round)
                }
                hand(hourTurns, .51f, if (!minuteHand) c.signalPrimary else c.accentPrimary, 4f)
                hand(minuteTurns, .72f, if (minuteHand) c.signalPrimary else c.textSecondary, 2f)
                drawCircle(c.accentPrimary, 4.dp.toPx())
            }
            for (digit in 1..12) {
                val angle = digit * PI / 6
                Text(digit.toString(), Modifier.offset(x = (sin(angle) * 71).dp, y = (-cos(angle) * 71).dp),
                    color = c.textSecondary, fontSize = 11.sp, fontFamily = FontFamily.Monospace)
            }
            Text(local.dayOfMonth.toString(), Modifier.offset(x = 41.dp),
                color = c.textMuted, fontSize = 10.sp, fontFamily = FontFamily.Monospace)
        }
    }
}
