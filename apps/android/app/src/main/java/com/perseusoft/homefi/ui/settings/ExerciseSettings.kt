package com.perseusoft.homefi.ui.settings

import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.perseusoft.homefi.R
import com.perseusoft.homefi.core.BigNumber
import com.perseusoft.homefi.core.ConsoleUnit
import com.perseusoft.homefi.core.CourseLook
import com.perseusoft.homefi.core.CourseRider
import com.perseusoft.homefi.core.ExerciseSettings
import com.perseusoft.homefi.core.PresetId
import com.perseusoft.homefi.core.PulseStyle
import com.perseusoft.homefi.core.RiderLevel
import com.perseusoft.homefi.core.SourcesMode
import com.perseusoft.homefi.core.TvAudio
import com.perseusoft.homefi.core.exerciseDefaultSettings
import com.perseusoft.homefi.core.exerciseRiderFtp
import com.perseusoft.homefi.homefi
import com.perseusoft.homefi.ui.exercise.labelRes
import com.perseusoft.homefi.ui.exercise.usesMiles
import com.perseusoft.homefi.ui.exercise.weightRangeShown
import com.perseusoft.homefi.ui.exercise.weightShown
import com.perseusoft.homefi.ui.exercise.weightText
import com.perseusoft.homefi.ui.exercise.weightToKg
import kotlin.math.roundToInt

// Ranges mirror the core's `exercise::settings` constants; the core clamps again when it stores them.
private const val MIN_MINUTES = 10
private const val MAX_MINUTES = 90
private const val MINUTES_STEP = 5
private const val MIN_HISTORY = 5
private const val MAX_HISTORY = 200
private const val HISTORY_STEP = 5
private const val MIN_TOLERANCE_RPM = 2
private const val MAX_TOLERANCE_RPM = 12
private const val MAX_ANALYSIS_BUDGET = 50
private const val ANALYSIS_STEP = 5
private const val MAX_COUNTDOWN_S = 10
private const val MIN_NOTICE_S = 5
private const val MAX_NOTICE_S = 30
private const val PERCENT = 100
private const val VOLUME_STEP_PCT = 5
private const val MAX_OFFSET_MS = 500
private const val OFFSET_STEP_MS = 50
private const val MIN_PORT = 1024
private const val MAX_PORT = 65535
private const val PORT_STEP = 1
private const val MAX_CROSSFADE_S = 8
private const val MAX_LEVELS = 32
private const val MIN_FTP_W = 50
private const val MAX_FTP_W = 600
private const val FTP_STEP_W = 5

/** Settings → Train summary: "30 min · First ride". */
@Composable
internal fun exerciseSummary(): String {
    val app = LocalContext.current.homefi
    val s by app.settings.exercise.collectAsStateWithLifecycle()
    return stringResource(R.string.ex_set_summary, s.rideMinutes.toInt(), stringResource(s.defaultPreset.labelRes()))
}

/** Settings → Train: every option of Exercise mode (the core's JSON, same rows as the desktop's page). */
@Composable
internal fun ExerciseSettingsPage() {
    val app = LocalContext.current.homefi
    val store = app.settings
    val s by store.exercise.collectAsStateWithLifecycle()
    val set: (ExerciseSettings) -> Unit = store::setExercise

    SettingsGroup(title = stringResource(R.string.ex_set_group_ride)) {
        SwitchRow(stringResource(R.string.ex_set_entry), s.showEntry, hint = stringResource(R.string.ex_set_entry_hint)) { set(s.copy(showEntry = it)) }
        RowDivider()
        SegmentedRow(
            stringResource(R.string.ex_set_style), PresetId.entries, s.defaultPreset,
            label = { stringResource(it.labelRes()) }, onSelect = { set(s.copy(defaultPreset = it)) },
        )
        RowDivider()
        CountSlider(
            stringResource(R.string.ex_set_minutes), s.rideMinutes.toInt(), MIN_MINUTES..MAX_MINUTES, step = MINUTES_STEP,
            readout = { stringResource(R.string.ex_minutes_value, it) },
        ) { set(s.copy(rideMinutes = it.toUShort())) }
        RowDivider()
        CountSlider(
            stringResource(R.string.rides_set_history), s.rideHistoryMax.toInt(), MIN_HISTORY..MAX_HISTORY, step = HISTORY_STEP,
            readout = { stringResource(R.string.rides_set_history_value, it) }, hint = stringResource(R.string.rides_set_history_hint),
        ) { set(s.copy(rideHistoryMax = it.toUShort())) }
        RowDivider()
        SwitchRow(
            stringResource(R.string.rides_set_auto_download), s.autoDownloadRides, hint = stringResource(R.string.rides_set_auto_download_hint),
        ) { set(s.copy(autoDownloadRides = it)) }
        RowDivider()
        SegmentedRow(
            stringResource(R.string.ex_set_climb_steps), CLIMB_STEP_CHOICES, s.climbSteps.toInt(),
            label = { if (it == 0) stringResource(R.string.ex_set_steps_off) else "$it" },
            onSelect = { set(s.copy(climbSteps = it.toUByte())) },
            hint = stringResource(R.string.ex_set_climb_steps_hint),
        )
        RowDivider()
        SwitchRow(stringResource(R.string.ex_set_swap), s.rideSwap, hint = stringResource(R.string.ex_set_swap_hint)) { set(s.copy(rideSwap = it)) }
        RowDivider()
        SwitchRow(
            stringResource(R.string.ex_set_swap_ai), s.swapUsesAi, hint = stringResource(R.string.ex_set_swap_ai_hint), enabled = s.rideSwap,
        ) { set(s.copy(swapUsesAi = it)) }
    }

    RiderGroup(s, set)

    SettingsGroup(title = stringResource(R.string.ex_set_group_ride_screen)) {
        SegmentedRow(
            stringResource(R.string.ex_set_big_number), BigNumber.entries, s.rideBigNumber,
            label = { stringResource(it.labelRes()) }, onSelect = { set(s.copy(rideBigNumber = it)) },
            hint = stringResource(R.string.ex_set_big_number_hint),
        )
        RowDivider()
        SwitchRow(
            stringResource(R.string.ex_set_course_speed), s.showCourseSpeed, hint = stringResource(R.string.ex_set_course_speed_hint),
        ) { set(s.copy(showCourseSpeed = it)) }
    }

    BikeGroup(s, set)

    SettingsGroup(title = stringResource(R.string.ex_music)) {
        SegmentedRow(
            stringResource(R.string.ex_set_sources), SourcesMode.entries, s.sources,
            label = { stringResource(it.labelRes()) }, onSelect = { set(s.copy(sources = it)) },
        )
        RowDivider()
        CountSlider(
            stringResource(R.string.ex_set_tolerance), s.cadenceToleranceRpm.toInt(), MIN_TOLERANCE_RPM..MAX_TOLERANCE_RPM, step = 1,
            readout = { stringResource(R.string.ex_set_rpm_value, it) }, hint = stringResource(R.string.ex_set_tolerance_hint),
        ) { set(s.copy(cadenceToleranceRpm = it.toUByte())) }
        RowDivider()
        SwitchRow(stringResource(R.string.ex_set_half_time), s.allowHalfTime, hint = stringResource(R.string.ex_set_half_time_hint)) { set(s.copy(allowHalfTime = it)) }
        RowDivider()
        SwitchRow(stringResource(R.string.ex_set_double_time), s.allowDoubleTime, hint = stringResource(R.string.ex_set_double_time_hint)) { set(s.copy(allowDoubleTime = it)) }
        RowDivider()
        SwitchRow(stringResource(R.string.ex_set_explicit), s.allowExplicit) { set(s.copy(allowExplicit = it)) }
        RowDivider()
        CountSlider(
            stringResource(R.string.ex_set_budget), s.analysisBudget.toInt(), 0..MAX_ANALYSIS_BUDGET, step = ANALYSIS_STEP,
            readout = { stringResource(R.string.ex_set_songs_value, it) }, hint = stringResource(R.string.ex_set_budget_hint),
        ) { set(s.copy(analysisBudget = it.toUByte())) }
    }

    SettingsGroup(title = stringResource(R.string.ex_set_group_cues)) {
        SwitchRow(stringResource(R.string.ex_set_cues), s.audibleCues, hint = stringResource(R.string.ex_set_cues_hint)) { set(s.copy(audibleCues = it)) }
        RowDivider()
        CountSlider(
            stringResource(R.string.ex_set_cue_volume), (s.cueVolume * PERCENT).roundToInt(), 0..PERCENT, step = VOLUME_STEP_PCT,
            readout = { "$it%" },
        ) { set(s.copy(cueVolume = it / PERCENT.toFloat())) }
        RowDivider()
        CountSlider(
            stringResource(R.string.ex_set_countdown), s.countdownSeconds.toInt(), 0..MAX_COUNTDOWN_S, step = 1,
            readout = { stringResource(R.string.ex_set_seconds_value, it) },
        ) { set(s.copy(countdownSeconds = it.toUByte())) }
        RowDivider()
        CountSlider(
            stringResource(R.string.ex_set_notice), s.segmentNoticeSeconds.toInt(), MIN_NOTICE_S..MAX_NOTICE_S, step = 1,
            readout = { stringResource(R.string.ex_set_seconds_value, it) },
        ) { set(s.copy(segmentNoticeSeconds = it.toUByte())) }
        RowDivider()
        SwitchRow(stringResource(R.string.ex_set_click), s.metronomeClick, hint = stringResource(R.string.ex_set_click_hint)) { set(s.copy(metronomeClick = it)) }
        RowDivider()
        SegmentedRow(
            stringResource(R.string.ex_set_pulse), PulseStyle.entries, s.pulseStyle,
            label = { stringResource(it.labelRes()) }, onSelect = { set(s.copy(pulseStyle = it)) },
        )
        RowDivider()
        CountSlider(
            stringResource(R.string.ex_set_offset), s.pulseOffsetMs.toInt(), -MAX_OFFSET_MS..MAX_OFFSET_MS, step = OFFSET_STEP_MS,
            readout = { stringResource(R.string.ex_set_ms_value, it) }, hint = stringResource(R.string.ex_set_offset_hint),
        ) { set(s.copy(pulseOffsetMs = it.toShort())) }
        RowDivider()
        CountSlider(
            stringResource(R.string.ex_set_crossfade), s.crossfadeSeconds.roundToInt(), 0..MAX_CROSSFADE_S, step = 1,
            readout = { if (it == 0) stringResource(R.string.ex_set_crossfade_off) else stringResource(R.string.ex_set_seconds_value, it) },
            hint = stringResource(R.string.ex_set_crossfade_hint),
        ) { set(s.copy(crossfadeSeconds = it.toFloat())) }
    }

    SettingsGroup(title = stringResource(R.string.ex_set_group_screen)) {
        SwitchRow(stringResource(R.string.ex_set_always_dark), s.rideAlwaysDark) { set(s.copy(rideAlwaysDark = it)) }
        RowDivider()
        SwitchRow(stringResource(R.string.ex_set_haptics), s.hapticCues) { set(s.copy(hapticCues = it)) }
        RowDivider()
        SwitchRow(stringResource(R.string.ex_set_keep_on), s.keepScreenOn) { set(s.copy(keepScreenOn = it)) }
        RowDivider()
        SegmentedRow(
            stringResource(R.string.ex_set_course_look), CourseLook.entries, s.courseLook,
            label = { stringResource(it.labelRes()) }, onSelect = { set(s.copy(courseLook = it)) },
            hint = stringResource(R.string.ex_set_course_look_hint),
        )
        RowDivider()
        SwitchRow(stringResource(R.string.ex_set_course_summits), s.courseSummits) { set(s.copy(courseSummits = it)) }
        RowDivider()
        SegmentedRow(
            stringResource(R.string.ex_set_rider), CourseRider.entries.reversed(), s.courseRider,
            label = {
                stringResource(
                    when (it) {
                        CourseRider.HOMEFITO -> R.string.ex_rider_homefito
                        CourseRider.BIKE -> R.string.ex_rider_bike
                        CourseRider.DOT -> R.string.ex_rider_dot
                    },
                )
            },
            onSelect = { set(s.copy(courseRider = it)) },
        )
        RowDivider()
        SwitchRow(stringResource(R.string.ex_set_big_controls), s.rideBigControls, hint = stringResource(R.string.ex_set_big_controls_hint)) { set(s.copy(rideBigControls = it)) }
        RowDivider()
        SwitchRow(stringResource(R.string.ex_set_karaoke), s.rideKaraoke, hint = stringResource(R.string.ex_set_karaoke_hint)) { set(s.copy(rideKaraoke = it)) }
        SwitchRow(stringResource(R.string.ex_set_callouts), s.rideCallouts, hint = stringResource(R.string.ex_set_callouts_hint)) { set(s.copy(rideCallouts = it)) }
    }

    SettingsGroup(title = stringResource(R.string.ex_tv), description = stringResource(R.string.ex_set_tv_hint)) {
        SwitchRow(stringResource(R.string.ex_set_tv), s.tvEnabled) { set(s.copy(tvEnabled = it)) }
        RowDivider()
        SwitchRow(stringResource(R.string.ex_set_tv_lyrics), s.tvLyrics, hint = stringResource(R.string.ex_set_tv_lyrics_hint)) { set(s.copy(tvLyrics = it)) }
        RowDivider()
        SegmentedRow(
            stringResource(R.string.ex_tv_audio), TvAudio.entries, s.tvAudio,
            label = { stringResource(if (it == TvAudio.TV) R.string.ex_tv_audio_tv else R.string.ex_tv_audio_here) },
            onSelect = { set(s.copy(tvAudio = it)) },
        )
        RowDivider()
        CountSlider(
            stringResource(R.string.ex_set_port), s.tvPort.toInt(), MIN_PORT..MAX_PORT, step = PORT_STEP,
            readout = { "$it" }, hint = stringResource(R.string.ex_set_port_hint),
        ) { set(s.copy(tvPort = it.toUShort())) }
    }

    SettingsGroup(title = stringResource(R.string.ex_set_group_health)) {
        ActionRow(
            stringResource(R.string.ex_set_health), hint = stringResource(R.string.ex_set_health_hint),
            trailing = {
                TextButton(onClick = { set(s.copy(healthNoticeSeen = false)) }, enabled = s.healthNoticeSeen) {
                    Text(stringResource(R.string.ex_set_health_again))
                }
            },
        )
        RowDivider()
        ActionRow(
            stringResource(R.string.ex_set_reset),
            trailing = { TextButton(onClick = { set(exerciseDefaultSettings()) }) { Text(stringResource(R.string.ex_set_reset_do)) } },
        )
    }
}

/** "Rider": the level, the weight (lb when the console is in mph) and an optional FTP; the core turns them into watts. */
@Composable
private fun RiderGroup(s: ExerciseSettings, set: (ExerciseSettings) -> Unit) {
    val rider = s.rider
    val miles = s.usesMiles()
    val weight = weightShown(rider.weightKg, miles)
    val weights = weightRangeShown(miles)
    val estimated = exerciseRiderFtp(rider.copy(ftpW = 0u)).toInt()
    SettingsGroup(title = stringResource(R.string.ex_set_group_rider)) {
        SegmentedRow(
            stringResource(R.string.ex_set_level), RiderLevel.entries, rider.level,
            label = { stringResource(it.labelRes()) },
            onSelect = { set(s.copy(rider = rider.copy(level = it), riderAsked = true)) },
            hint = stringResource(R.string.ex_set_level_hint),
        )
        RowDivider()
        CountSlider(
            stringResource(R.string.ex_set_weight), weight, weights, step = 1,
            readout = { weightText(it, miles) },
        ) { set(s.copy(rider = rider.copy(weightKg = weightToKg(it, miles)), riderAsked = true)) }
        RowDivider()
        CountSlider(
            stringResource(R.string.ex_set_ftp), rider.ftpW.toInt(), 0..MAX_FTP_W, step = FTP_STEP_W,
            readout = { if (it < MIN_FTP_W) stringResource(R.string.ex_set_ftp_auto) else stringResource(R.string.ex_set_ftp_value, it) },
            hint = stringResource(R.string.ex_set_ftp_estimated, estimated),
        ) { set(s.copy(rider = rider.copy(ftpW = if (it < MIN_FTP_W) 0u else it.toUShort()), riderAsked = true)) }
    }
}

/** "My bike": what the console shows, how many knob positions it has and the speed calibration. */
@Composable
private fun BikeGroup(s: ExerciseSettings, set: (ExerciseSettings) -> Unit) {
    val bike = s.bike
    var calibrating by remember { mutableStateOf(false) }
    SettingsGroup(title = stringResource(R.string.ex_set_group_bike)) {
        SegmentedRow(
            stringResource(R.string.ex_set_console), CONSOLE_CHOICES, bike.console,
            label = { stringResource(it.labelRes()) },
            onSelect = {
                set(s.copy(bike = bike.copy(console = it)))
                // km/h or mph means nothing until HomeFi knows this bike's speed per RPM: calibrate right away
                if (it.isSpeed && bike.kphPerRpm <= 0f) calibrating = true
            },
            hint = stringResource(R.string.ex_set_console_hint),
        )
        RowDivider()
        CountSlider(
            stringResource(R.string.ex_set_levels), bike.resistanceLevels.toInt(), 0..MAX_LEVELS, step = 1,
            readout = { if (it == 0) stringResource(R.string.ex_set_levels_unknown) else "$it" },
            hint = stringResource(R.string.ex_set_levels_hint),
        ) { set(s.copy(bike = bike.copy(resistanceLevels = it.toUByte()))) }
        RowDivider()
        val speedConsole = bike.console.isSpeed
        ActionRow(
            stringResource(R.string.ex_set_calibrate),
            hint = when {
                !speedConsole -> stringResource(R.string.ex_cal_needs_console)
                bike.kphPerRpm > 0f -> stringResource(R.string.ex_set_calibrate_done, "%.2f".format(bike.kphPerRpm))
                else -> stringResource(R.string.ex_set_calibrate_none)
            },
            trailing = {
                TextButton(onClick = { calibrating = true }, enabled = speedConsole) { Text(stringResource(R.string.ex_set_calibrate_do)) }
            },
        )
    }
    if (calibrating) {
        BikeCalibrationSheet(bike, onSave = { set(s.copy(bike = it)) }, onDismiss = { calibrating = false })
    }
}

private val CLIMB_STEP_CHOICES = listOf(0, 2, 3, 4)
private val CONSOLE_CHOICES = listOf(ConsoleUnit.RPM, ConsoleUnit.KPH, ConsoleUnit.MPH, ConsoleUnit.NONE)

private fun SourcesMode.labelRes(): Int = when (this) {
    SourcesMode.LIBRARY_FIRST -> R.string.ex_sources_library_first
    SourcesMode.TIDAL_FIRST -> R.string.ex_sources_tidal_first
    SourcesMode.LIBRARY_ONLY -> R.string.ex_sources_library_only
}

private fun PulseStyle.labelRes(): Int = when (this) {
    PulseStyle.RING -> R.string.ex_pulse_ring
    PulseStyle.BAR -> R.string.ex_pulse_bar
    PulseStyle.FLASH -> R.string.ex_pulse_flash
}

private fun CourseLook.labelRes(): Int = when (this) {
    CourseLook.RIBBON -> R.string.ex_look_ribbon
    CourseLook.ALPINE -> R.string.ex_look_alpine
    CourseLook.STAGE -> R.string.ex_look_stage
}
