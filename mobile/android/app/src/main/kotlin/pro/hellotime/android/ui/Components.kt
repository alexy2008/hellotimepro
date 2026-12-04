package pro.hellotime.android.ui

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.heightIn
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.platform.testTag
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextFieldColors
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import pro.hellotime.android.theme.AppSize
import pro.hellotime.android.theme.HT

enum class BtnVariant { Primary, Ghost, Danger }
enum class BtnSize { Sm, Md }

@Composable
fun HtButton(
    label: String,
    modifier: Modifier = Modifier,
    variant: BtnVariant = BtnVariant.Primary,
    size: BtnSize = BtnSize.Md,
    enabled: Boolean = true,
    icon: ImageVector? = null,
    onClick: () -> Unit,
) {
    val c = HT.colors
    val shape = HT.field
    val fg = when (variant) {
        BtnVariant.Primary -> c.signalOn
        BtnVariant.Ghost -> c.textPrimary
        BtnVariant.Danger -> c.dangerFg
    }
    val style = when (variant) {
        BtnVariant.Primary -> Modifier.background(c.gradientBrandHero)
        BtnVariant.Ghost -> Modifier.border(1.dp, c.borderDefault, shape)
        BtnVariant.Danger -> Modifier.border(1.dp, c.dangerBorder, shape)
    }
    Row(
        modifier.clip(shape).then(style).clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .heightIn(min = if (size == BtnSize.Sm) 38.dp else 44.dp)
            .padding(horizontal = if (size == BtnSize.Sm) 10.dp else 14.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.Center,
    ) {
        if (icon != null) {
            Icon(icon, null, tint = fg, modifier = Modifier.width(18.dp))
            Spacer(Modifier.width(6.dp))
        }
        Text(label, color = if (enabled) fg else fg.copy(alpha = 0.55f),
            fontSize = if (size == BtnSize.Sm) AppSize.fsSm.sp else AppSize.fsBase.sp,
            fontWeight = FontWeight.SemiBold, maxLines = 1)
    }
}

/** 卡片容器（= cy-card）。 */
@Composable
fun SectionCard(
    modifier: Modifier = Modifier,
    padding: PaddingValues = PaddingValues(AppSize.s5.dp),
    painted: Boolean = true,
    content: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit,
) {
    val c = HT.colors
    val shape = HT.card
    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(shape)
            .then(if (painted) Modifier.background(c.surface1).border(1.dp, c.borderSubtle, shape) else Modifier)
            .padding(padding),
        verticalArrangement = Arrangement.spacedBy(AppSize.s4.dp),
        content = content,
    )
}

enum class AlertVariant { Info, Success, Danger }

@Composable
fun HtAlert(variant: AlertVariant, text: String) {
    val c = HT.colors
    val (fg, bg) = when (variant) {
        AlertVariant.Info -> c.textLink to c.surface2
        AlertVariant.Success -> c.successFg to c.successBg
        AlertVariant.Danger -> c.dangerFg to c.dangerBg
    }
    val shape = HT.field
    Row(
        modifier = Modifier.fillMaxWidth().clip(shape).background(bg.copy(alpha = 0.6f))
            .border(1.dp, fg.copy(alpha = 0.3f), shape).padding(AppSize.s3.dp),
    ) {
        Text(text, color = c.textSecondary, fontSize = AppSize.fsSm.sp)
    }
}

/** 分段控件（排序/筛选/登录注册切换）：等分全宽（= RN flex:1 / iOS Segmented）。 */
@Composable
fun Segmented(
    options: List<Pair<String, String>>,
    selection: String,
    modifier: Modifier = Modifier,
    tag: String? = null,
    compact: Boolean = false,
    onChange: (String) -> Unit,
) {
    val c = HT.colors
    val paper = HT.paper
    val shape = if (paper) HT.field else HT.pill
    val full = if (compact) Modifier.width(114.dp) else Modifier.fillMaxWidth()
    val index = options.indexOfFirst { it.first == selection }.coerceAtLeast(0)
    val position by animateFloatAsState(index.toFloat(), tween(220), label = "选中项")
    BoxWithConstraints(
        modifier.then(full).clip(shape).background(c.surface3).border(1.dp, c.borderSubtle, shape).padding(3.dp),
    ) {
        val width = maxWidth / options.size
        if (!paper) Box(
            Modifier.offset(x = width * position).width(width).matchParentHeight(compact)
                .clip(shape).background(c.gradientBrandHero)
        )
        Row {
            options.forEach { (key, label) ->
                val active = key == selection
                val tagged = if (tag == null) Modifier else Modifier.testTag("$tag-$key")
                Box(
                    Modifier.weight(1f).matchParentHeight(compact).clip(shape)
                        .background(if (active && paper) c.signalSubtle else Color.Transparent)
                        .selectable(active, role = Role.Tab) { onChange(key) }.then(tagged),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(label, color = if (active && paper) c.signalPrimary else if (active) c.signalOn else c.textSecondary,
                        fontSize = AppSize.fsSm.sp, fontWeight = FontWeight.SemiBold, maxLines = 1)
                }
            }
        }
    }
}
private fun Modifier.matchParentHeight(compact: Boolean) = height(if (compact) 34.dp else 38.dp)

@Composable
fun ConfirmDialog(title: String, message: String, confirm: String, onCancel: () -> Unit, onConfirm: () -> Unit) {
    androidx.compose.material3.AlertDialog(
        modifier = Modifier.semantics { testTagsAsResourceId = true }.testTag("confirm-dialog"),
        onDismissRequest = onCancel, containerColor = HT.colors.surface1, shape = HT.card,
        title = { Text(title, fontFamily = HT.heading) }, text = { Text(message) },
        confirmButton = { HtButton(confirm, Modifier.testTag("confirm-ok"), onClick = onConfirm) },
        dismissButton = { HtButton("取消", Modifier.testTag("confirm-cancel"), variant = BtnVariant.Ghost, onClick = onCancel) },
    )
}

/** 分页条：上一页 / x / y / 下一页 + 总数。 */
@Composable
fun PaginationBar(page: Int, totalPages: Int, total: Int, onChange: (Int) -> Unit) {
    if (totalPages <= 1) return
    val c = HT.colors
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = AppSize.s4.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        HtButton("上一页", variant = BtnVariant.Ghost, size = BtnSize.Sm, enabled = page > 1) { onChange(page - 1) }
        Text(
            "  $page / $totalPages · 共 $total 条  ",
            color = c.textMuted, fontSize = AppSize.fsSm.sp,
        )
        HtButton("下一页", variant = BtnVariant.Ghost, modifier = Modifier.testTag("plaza-next"), size = BtnSize.Sm, enabled = page < totalPages) { onChange(page + 1) }
    }
}

@Composable
fun FieldLabel(text: String, hint: String? = null) {
    val c = HT.colors
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(text, color = c.textSecondary, fontSize = AppSize.fsSm.sp, fontWeight = FontWeight.Medium)
        if (hint != null) {
            Spacer(Modifier.width(AppSize.s2.dp))
            Text(hint, color = c.textMuted, fontSize = AppSize.fsXs.sp)
        }
    }
}

/** OutlinedTextField 的语义色配色（各表单共用）。 */
@Composable
fun htFieldColors(): TextFieldColors {
    val c = HT.colors
    return OutlinedTextFieldDefaults.colors(
        focusedTextColor = c.textPrimary,
        unfocusedTextColor = c.textPrimary,
        focusedContainerColor = c.surface3,
        unfocusedContainerColor = c.surface3,
        focusedBorderColor = c.signalPrimary,
        unfocusedBorderColor = c.borderDefault,
        cursorColor = c.signalPrimary,
        focusedPlaceholderColor = c.textDisabled,
        unfocusedPlaceholderColor = c.textDisabled,
    )
}

@Composable
fun VSpace(px: Float) = Spacer(Modifier.height(px.dp))
