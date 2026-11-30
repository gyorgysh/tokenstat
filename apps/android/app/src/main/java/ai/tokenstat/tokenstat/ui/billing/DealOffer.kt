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
            Modifier.fillMaxWidth().padding(horizontal = Space.l).padding(bottom = Space.xl),
            verticalArrangement = Arrangement.spacedBy(Space.m),
        ) {
            DealTag()
            Text(
                L10n.text("android.dealoffer.headline", percent.toString()),
                style = TextStyle(fontSize = 24.sp, fontWeight = FontWeight.Bold),
                color = colors.textPrimary,
                modifier = Modifier.semantics { heading() },
            )
            Text(L10n.text("android.dealoffer.sheet_body"), color = colors.textSecondary)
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
