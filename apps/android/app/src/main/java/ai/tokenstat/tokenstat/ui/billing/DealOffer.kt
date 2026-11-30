// SPDX-License-Identifier: LicenseRef-tokenstat-source-available
package ai.tokenstat.tokenstat.ui.billing

import ai.tokenstat.tokenstat.billing.BillingState
import ai.tokenstat.tokenstat.billing.DEAL_END_MILLIS
import ai.tokenstat.tokenstat.ui.components.TsAccentButton
import ai.tokenstat.tokenstat.ui.components.TsBottomSheet
import ai.tokenstat.tokenstat.ui.components.TsSecondaryButton
import ai.tokenstat.tokenstat.ui.localization.L10n
import ai.tokenstat.tokenstat.ui.theme.LocalTsColors
import ai.tokenstat.tokenstat.ui.theme.Space
import android.content.Context
import android.text.format.DateFormat
import android.text.format.DateUtils
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.WorkspacePremium
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.util.Calendar
import ai.tokenstat.tokenstat.ui.theme.rememberReduceMotion
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.draw.shadow
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.style.TextAlign
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin

val BillingState.dealPercent: Int?
    get() = products.mapNotNull { it.dealPercent }.maxOrNull()

object DealOffer {
    private fun prefs(context: Context) = context.getSharedPreferences("dealOffer", Context.MODE_PRIVATE)

    fun isDue(context: Context): Boolean {
        val last = prefs(context).getLong("lastOffered", 0L)
        return last == 0L || !DateUtils.isToday(last)
    }

    fun markOffered(context: Context) {
        prefs(context).edit().putLong("lastOffered", System.currentTimeMillis()).apply()
    }
}

private fun endsText(context: Context): String {
    val end = Calendar.getInstance().apply { timeInMillis = DEAL_END_MILLIS }
    val pattern = DateFormat.getBestDateTimePattern(java.util.Locale.getDefault(), if (DateFormat.is24HourFormat(context)) "MMMd Hm" else "MMMd hm")
    return L10n.text("android.dealoffer.ends", DateFormat.format(pattern, end).toString())
}

@Composable
private fun DealTag() {
    val colors = LocalTsColors.current
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(7.dp).background(colors.secondary, CircleShape))
        Text(
            L10n.text("android.dealoffer.tag"),
            style = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 11.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.4.sp),
            color = colors.secondary,
        )
    }
}

private val dealCardShape = RoundedCornerShape(ai.tokenstat.tokenstat.ui.components.cardRadiusDp)

@Composable
fun Modifier.dealBorder(): Modifier {
    val colors = LocalTsColors.current
    return border(1.5.dp, Brush.horizontalGradient(listOf(colors.secondary, colors.accent)), dealCardShape)
}

@Composable
fun DealBadge(percent: Int) {
    val colors = LocalTsColors.current
    Text(
        L10n.text("android.dealoffer.badge", percent.toString()),
        style = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.Bold),
        color = Color.White,
        modifier = Modifier
            .background(Brush.horizontalGradient(listOf(colors.secondary, colors.accent)), CircleShape)
            .padding(horizontal = 10.dp, vertical = 4.dp),
    )
}

@Composable
fun DealPrice(price: String, list: String) {
    val colors = LocalTsColors.current
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Bottom) {
            Text(price, style = TextStyle(fontSize = 24.sp, fontWeight = FontWeight.Bold), color = colors.secondary, modifier = Modifier.alignByBaseline())
            Text(
                list,
                style = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, textDecoration = TextDecoration.LineThrough),
                color = colors.textSecondary,
                modifier = Modifier.alignByBaseline().semantics { contentDescription = L10n.text("android.dealoffer.was", list) },
            )
            Text(L10n.text("android.dealoffer.first_year"), style = TextStyle(fontSize = 12.sp), color = colors.textSecondary, modifier = Modifier.alignByBaseline())
        }
        Text(L10n.text("android.dealoffer.then", list), style = TextStyle(fontSize = 12.sp), color = colors.textSecondary)
    }
}

@Composable
fun DealCornerBadge(percent: Int, modifier: Modifier = Modifier) {
    val colors = LocalTsColors.current
    Row(
        modifier = modifier
            .shadow(8.dp, CircleShape, ambientColor = colors.secondary, spotColor = colors.secondary)
            .background(Brush.horizontalGradient(listOf(colors.secondary, colors.accent)), CircleShape)
            .padding(horizontal = 10.dp, vertical = 5.dp)
            .clearAndSetSemantics { },
        horizontalArrangement = Arrangement.spacedBy(5.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Canvas(Modifier.size(10.dp)) {
            drawPath(starPath(center, size.minDimension / 2f, 4, 0.3f), Color.White)
        }
        Text(
            L10n.text("android.dealoffer.corner_badge", percent.toString()),
            style = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 11.sp, fontWeight = FontWeight.Bold, letterSpacing = 0.8.sp),
            color = Color.White,
        )
    }
}

@Composable
fun DealLine(percent: Int) {
    val colors = LocalTsColors.current
    val context = LocalContext.current
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Text(
            L10n.text("android.dealoffer.headline", percent.toString()),
            style = TextStyle(fontSize = 15.sp, fontWeight = FontWeight.Bold),
            color = colors.secondary,
        )
        Text(endsText(context), style = TextStyle(fontSize = 12.sp), color = colors.textSecondary)
    }
}

@Composable
fun DealStrip(percent: Int) {
    val colors = LocalTsColors.current
    val context = LocalContext.current
    val shape = RoundedCornerShape(16.dp)
    Column(
        Modifier
            .fillMaxWidth()
            .background(colors.panel, shape)
            .border(1.5.dp, Brush.horizontalGradient(listOf(colors.secondary, colors.accent)), shape)
            .padding(Space.m),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        DealTag()
        Text(
            L10n.text("android.dealoffer.headline", percent.toString()),
            style = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.Bold),
            color = colors.textPrimary,
        )
        Text(
            L10n.text("android.dealoffer.strip_body") + " " + endsText(context),
            style = TextStyle(fontSize = 12.sp),
            color = colors.textSecondary,
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DealOfferSheet(percent: Int, onSee: () -> Unit, onClose: () -> Unit) {
    val colors = LocalTsColors.current
    val context = LocalContext.current
    TsBottomSheet(
        onDismissRequest = onClose,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = colors.background,
    ) {
        Column(
            Modifier
                .fillMaxWidth()
                .background(
                    Brush.radialGradient(
                        listOf(colors.secondary.copy(alpha = 0.22f), colors.accent.copy(alpha = 0.06f), Color.Transparent),
                        center = androidx.compose.ui.geometry.Offset(540f, -260f),
                        radius = 1300f,
                    ),
                )
                .padding(horizontal = Space.l)
                .padding(bottom = Space.xl),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(Space.m),
        ) {
            DealBurst(percent)
            DealTag()
            Text(
                L10n.text("android.dealoffer.headline", percent.toString()),
                style = TextStyle(fontSize = 24.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center),
                color = colors.textPrimary,
                modifier = Modifier.semantics { heading() },
            )
            Text(
                L10n.text("android.dealoffer.sheet_body"),
                style = TextStyle(textAlign = TextAlign.Center),
                color = colors.textSecondary,
            )
            Text(endsText(context), style = TextStyle(fontSize = 13.sp, fontWeight = FontWeight.SemiBold), color = colors.secondary)
            TsAccentButton(
                label = L10n.text("android.dealoffer.see"),
                onClick = onSee,
                icon = Icons.Default.WorkspacePremium,
                modifier = Modifier.fillMaxWidth(),
            )
            TsSecondaryButton(
                label = L10n.text("android.dealoffer.not_now"),
                onClick = onClose,
                icon = Icons.Default.Close,
                modifier = Modifier.fillMaxWidth(),
            )
        }
    }
}

private val sparkles = listOf(
    Triple(-104f, -62f, 14f), Triple(98f, -78f, 10f), Triple(118f, 22f, 16f),
    Triple(-118f, 34f, 10f), Triple(-62f, 92f, 12f), Triple(70f, 96f, 9f),
)

private fun starPath(center: androidx.compose.ui.geometry.Offset, radius: Float, points: Int, inner: Float): Path {
    val path = Path()
    for (index in 0 until points * 2) {
        val length = if (index % 2 == 0) radius else radius * inner
        val angle = index * PI / points - PI / 2
        val x = center.x + (cos(angle) * length).toFloat()
        val y = center.y + (sin(angle) * length).toFloat()
        if (index == 0) path.moveTo(x, y) else path.lineTo(x, y)
    }
    path.close()
    return path
}

private fun raysPath(center: androidx.compose.ui.geometry.Offset, radius: Float, count: Int): Path {
    val path = Path()
    val half = PI / count * 0.45
    for (index in 0 until count) {
        val angle = index * 2 * PI / count
        path.moveTo(center.x, center.y)
        path.lineTo(center.x + (cos(angle - half) * radius).toFloat(), center.y + (sin(angle - half) * radius).toFloat())
        path.lineTo(center.x + (cos(angle + half) * radius).toFloat(), center.y + (sin(angle + half) * radius).toFloat())
        path.close()
    }
    return path
}

@Composable
fun DealBurst(percent: Int) {
    val colors = LocalTsColors.current
    val reduce = rememberReduceMotion()
    val transition = rememberInfiniteTransition(label = "dealBurst")
    val spinValue by transition.animateFloat(0f, 360f, infiniteRepeatable(tween(36_000, easing = LinearEasing)), label = "spin")
    val phaseValue by transition.animateFloat(0f, (2 * PI).toFloat(), infiniteRepeatable(tween(3_200, easing = LinearEasing)), label = "phase")
    val spin = if (reduce) 0f else spinValue
    val phase = if (reduce) 0f else phaseValue
    val appear = remember { Animatable(if (reduce) 1f else 0.55f) }
    LaunchedEffect(reduce) {
        if (!reduce) appear.animateTo(1f, spring(dampingRatio = 0.45f, stiffness = Spring.StiffnessLow))
    }
    Box(
        Modifier
            .size(width = 260.dp, height = 230.dp)
            .graphicsLayer {
                scaleX = appear.value
                scaleY = appear.value
                alpha = ((appear.value - 0.55f) / 0.45f).coerceIn(0f, 1f)
            }
            .clearAndSetSemantics { },
        contentAlignment = Alignment.Center,
    ) {
        Canvas(Modifier.fillMaxSize()) {
            val mid = center
            val glow = 130.dp.toPx() * (1f + 0.06f * sin(phase * 2f))
            drawCircle(
                Brush.radialGradient(
                    listOf(colors.secondary.copy(alpha = 0.55f), colors.accent.copy(alpha = 0.18f), Color.Transparent),
                    center = mid,
                    radius = glow,
                ),
                radius = glow,
                center = mid,
            )
            rotate(spin, mid) {
                drawPath(
                    raysPath(mid, 125.dp.toPx(), 18),
                    Brush.sweepGradient(
                        listOf(colors.secondary.copy(alpha = 0.35f), colors.accent.copy(alpha = 0.05f), colors.secondary.copy(alpha = 0.35f)),
                        center = mid,
                    ),
                )
            }
            rotate(-spin * 0.6f, mid) {
                val starRadius = 79.dp.toPx()
                drawPath(
                    starPath(mid, starRadius, 16, 0.86f),
                    Brush.linearGradient(
                        listOf(colors.secondary, colors.accent),
                        start = mid - androidx.compose.ui.geometry.Offset(starRadius, starRadius),
                        end = mid + androidx.compose.ui.geometry.Offset(starRadius, starRadius),
                    ),
                )
                drawPath(
                    starPath(mid, 70.dp.toPx(), 16, 0.86f),
                    Color.White.copy(alpha = 0.35f),
                    style = Stroke(width = 1.5.dp.toPx()),
                )
            }
            sparkles.forEachIndexed { index, (x, y, size) ->
                val k = if (reduce) 1f else abs(sin(phase * 1.7f + index * 1.1f))
                drawPath(
                    starPath(
                        mid + androidx.compose.ui.geometry.Offset(x.dp.toPx(), y.dp.toPx()),
                        size.dp.toPx() / 2f * (0.7f + 0.3f * k),
                        4,
                        0.28f,
                    ),
                    color = if (index % 2 == 0) Color.White else colors.secondary,
                    alpha = if (reduce) 0.8f else 0.25f + 0.75f * k,
                )
            }
        }
        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            modifier = Modifier.graphicsLayer {
                val pulse = 1f + 0.035f * sin(phase * 3f)
                scaleX = pulse
                scaleY = pulse
            },
        ) {
            Text(
                L10n.text("android.dealoffer.burst_percent", percent.toString()),
                style = TextStyle(fontSize = 46.sp, fontWeight = FontWeight.ExtraBold, lineHeight = 48.sp),
                color = Color.White,
                maxLines = 1,
            )
            Text(
                L10n.text("android.dealoffer.burst_off"),
                style = TextStyle(fontFamily = FontFamily.Monospace, fontSize = 15.sp, fontWeight = FontWeight.Bold, letterSpacing = 4.sp),
                color = Color.White,
            )
        }
    }
}
