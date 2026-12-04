package pro.hellotime.android.theme

import android.app.Activity
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import androidx.core.view.WindowCompat
import pro.hellotime.android.data.Skin

private val LocalColors = staticCompositionLocalOf { amberDark }
private val LocalSkin = staticCompositionLocalOf { Skin.Amber }
private val LocalDark = staticCompositionLocalOf { true }

object HT {
    val colors: SemanticColors @Composable get() = LocalColors.current
    val paper: Boolean @Composable get() = LocalSkin.current == Skin.Paper
    val dark: Boolean @Composable get() = LocalDark.current
    val heading: FontFamily @Composable get() = if (paper) FontFamily.Serif else FontFamily.SansSerif
    val shape: RoundedCornerShape @Composable get() = RoundedCornerShape(colors.radiusMd.dp)
    val card: RoundedCornerShape @Composable get() = RoundedCornerShape(colors.radiusLg.dp)
    val field: RoundedCornerShape @Composable get() = RoundedCornerShape(colors.radiusSm.dp)
    val pill: RoundedCornerShape @Composable get() = RoundedCornerShape(50)
}

@Composable
fun HelloTimeTheme(skin: Skin, dark: Boolean, content: @Composable () -> Unit) {
    val c = when (skin) {
        Skin.Paper -> if (dark) paperDark else paperLight
        Skin.Amber -> if (dark) amberDark else amberLight
    }
    val defaults = if (dark) darkColorScheme() else lightColorScheme()
    val scheme = defaults.copy(
        primary = c.signalPrimary, onPrimary = c.signalOn,
        primaryContainer = c.signalSubtle, onPrimaryContainer = c.signalPrimary,
        secondary = c.accentPrimary, secondaryContainer = c.signalSubtle,
        onSecondaryContainer = c.textPrimary, background = c.surface0,
        onBackground = c.textPrimary, surface = c.surface1, onSurface = c.textPrimary,
        surfaceVariant = c.surface3, onSurfaceVariant = c.textSecondary,
        surfaceContainer = c.surface1, surfaceContainerHigh = c.surface1,
        outline = c.borderDefault, outlineVariant = c.borderSubtle, error = c.dangerSolid,
    )
    val view = LocalView.current
    if (!view.isInEditMode) SideEffect {
        val window = (view.context as? Activity)?.window
        if (window != null) {
            val controller = WindowCompat.getInsetsController(window, view)
            controller.isAppearanceLightStatusBars = !dark
            controller.isAppearanceLightNavigationBars = !dark
        }
    }

    CompositionLocalProvider(LocalColors provides c, LocalSkin provides skin, LocalDark provides dark) {
        MaterialTheme(
            colorScheme = scheme,
            shapes = Shapes(extraSmall = HT.field, small = HT.field, medium = HT.shape, large = HT.card, extraLarge = HT.card),
            content = content,
        )
    }
}
