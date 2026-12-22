package com.perseusoft.homefi.ui.exercise

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.AssistChip
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.perseusoft.homefi.R
import com.perseusoft.homefi.core.BigNumber
import com.perseusoft.homefi.core.ConsoleUnit
import com.perseusoft.homefi.core.ExerciseSettings
import com.perseusoft.homefi.core.RiderLevel
import com.perseusoft.homefi.core.RiderProfile
import com.perseusoft.homefi.core.exerciseKgToLb
import com.perseusoft.homefi.core.exerciseLbToKg
import com.perseusoft.homefi.core.exerciseRiderFtp
import com.perseusoft.homefi.ui.DialogAction
import com.perseusoft.homefi.ui.HomefiDialog
import kotlin.math.roundToInt

// The rider (level, weight, FTP) and the watts text: the core owns the numbers, these are only their words and units.

/** Weight range of the core's `RiderProfile` (kg). */
const val MIN_WEIGHT_KG = 30
const val MAX_WEIGHT_KG = 200
private const val KPH_TO_MPH = 0.621371f

fun RiderLevel.labelRes(): Int = when (this) {
    RiderLevel.BEGINNER -> R.string.ex_level_beginner
    RiderLevel.MEDIUM -> R.string.ex_level_medium
    RiderLevel.ADVANCED -> R.string.ex_level_advanced
}

fun BigNumber.labelRes(): Int = when (this) {
    BigNumber.WATTS -> R.string.ex_big_watts
    BigNumber.CADENCE -> R.string.ex_big_cadence
}

/** The rider's console shows mph: the weight is in pounds and the course speed in mph. */
fun ExerciseSettings.usesMiles(): Boolean = bike.console == ConsoleUnit.MPH

/** The weight as the rider reads it: kg, or lb when the console is in mph. */
fun weightShown(kg: Float, miles: Boolean): Int = if (miles) exerciseKgToLb(kg).toInt() else kg.roundToInt()

/** What the rider typed or dragged, back to the kg the core stores. */
fun weightToKg(shown: Int, miles: Boolean): Float = if (miles) exerciseLbToKg(shown.toFloat()) else shown.toFloat()

/** The slider's range in the unit shown. */
fun weightRangeShown(miles: Boolean): IntRange = weightShown(MIN_WEIGHT_KG.toFloat(), miles)..weightShown(MAX_WEIGHT_KG.toFloat(), miles)

@Composable
fun weightText(shown: Int, miles: Boolean): String =
    stringResource(if (miles) R.string.ex_set_weight_value_lb else R.string.ex_set_weight_value, shown)

/** The course speed as text: km/h, or mph when the console is in mph. */
@Composable
fun courseSpeedText(kph: Float, miles: Boolean): String {
    val value = if (miles) kph * KPH_TO_MPH else kph
    return stringResource(if (miles) R.string.ex_course_speed_mph else R.string.ex_course_speed_kph, "%.0f".format(value))
}

/** "Medium · 75 kg · FTP ≈ 188 W". */
@Composable
fun riderLine(settings: ExerciseSettings): String {
    val rider = settings.rider
    val miles = settings.usesMiles()
    return stringResource(
        R.string.ex_rider_chip, stringResource(rider.level.labelRes()),
        weightText(weightShown(rider.weightKg, miles), miles), exerciseRiderFtp(rider).toInt(),
    )
}

/** The rider on the setup screen: tap to change the level and the weight. */
@Composable
fun RiderChip(settings: ExerciseSettings, onClick: () -> Unit) {
    val description = stringResource(R.string.ex_rider_chip_cd)
    AssistChip(
        onClick = onClick,
        label = { Text(riderLine(settings)) },
        modifier = Modifier.semantics { contentDescription = description },
    )
}

/**
 * "Which rider are you?": level and weight. Asked once when Train opens (then `riderAsked` is true) and from the
 * rider chip. [onSave] gets the new profile (FTP override kept); dismissing keeps what was there.
 */
@Composable
fun RiderDialog(settings: ExerciseSettings, onSave: (RiderProfile) -> Unit, onDismiss: () -> Unit) {
    val miles = settings.usesMiles()
    var level by remember { mutableStateOf(settings.rider.level) }
    var shown by remember { mutableStateOf(weightShown(settings.rider.weightKg, miles)) }
    val range = remember(miles) { weightRangeShown(miles) }
    HomefiDialog(
        title = stringResource(R.string.ex_ask_title),
        text = stringResource(R.string.ex_ask_text),
        primary = DialogAction(stringResource(R.string.ex_ask_save)) {
            onSave(settings.rider.copy(level = level, weightKg = weightToKg(shown.coerceIn(range.first, range.last), miles)))
        },
        onDismiss = onDismiss,
    ) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            RiderLevel.entries.forEach { option ->
                FilterChip(
                    selected = level == option, onClick = { level = option },
                    label = { Text(stringResource(option.labelRes()), maxLines = 1, softWrap = false) },
                )
            }
        }
        Text(
            stringResource(R.string.ex_set_weight) + ": " + weightText(shown, miles),
            style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold,
            modifier = Modifier.padding(top = 12.dp),
        )
        Slider(
            value = shown.toFloat(), onValueChange = { shown = it.roundToInt() },
            valueRange = range.first.toFloat()..range.last.toFloat(),
        )
    }
}
