package com.perseusoft.homefi.ui.exercise

import com.perseusoft.homefi.ui.ButtonSpinner
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.SwapHoriz
import androidx.compose.material.icons.rounded.Stop
import androidx.compose.runtime.DisposableEffect
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import com.perseusoft.homefi.player.exercise.RidePreviewing
import androidx.compose.material.icons.rounded.WarningAmber
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.IconButton
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.perseusoft.homefi.core.BikeProfile
import com.perseusoft.homefi.core.exerciseHotPoints
import com.perseusoft.homefi.core.BigNumber
import com.perseusoft.homefi.core.PartCourse
import com.perseusoft.homefi.core.exerciseCourseParts
import com.perseusoft.homefi.core.exerciseShownTarget
import com.perseusoft.homefi.homefi
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.perseusoft.homefi.R
import com.perseusoft.homefi.core.BeatRatio
import com.perseusoft.homefi.core.PlannedSong
import com.perseusoft.homefi.core.RideProgress
import com.perseusoft.homefi.core.RideSegment
import com.perseusoft.homefi.core.SavedRideSummary
import com.perseusoft.homefi.data.source
import com.perseusoft.homefi.ui.NameDialog
import com.perseusoft.homefi.library.EmbeddedCover
import com.perseusoft.homefi.ui.library.CoverArt
import com.perseusoft.homefi.player.exercise.RideSession
import com.perseusoft.homefi.player.exercise.RideUi
import com.perseusoft.homefi.ui.theme.Card

private const val PROGRESS_FULL = 1f

/** Step 2: the build, with what it is doing. Cancelling goes back to the setup. */
@Composable
fun RideBuilding(state: RideUi.Building, onCancel: () -> Unit) {
    Column(
        Modifier.fillMaxWidth().padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Spacer(Modifier.height(48.dp))
        Text(stringResource(R.string.ex_building), style = MaterialTheme.typography.titleLarge)
        BuildSteps(state)
        OutlinedButton(onClick = onCancel) { Text(stringResource(R.string.ex_cancel)) }
    }
}

/** The bar and the words of what the build is doing (the build screen and the preview's "new songs"). */
@Composable
private fun BuildSteps(state: RideUi.Building) {
    val progress = state.progress
    val fraction = when (progress) {
        is RideProgress.Resolving -> progress.done.toFloat() / progress.total.coerceAtLeast(1u).toFloat()
        is RideProgress.Analyzing -> progress.done.toFloat() / progress.total.coerceAtLeast(1u).toFloat()
        RideProgress.Matching -> PROGRESS_FULL
        else -> null
    }
    if (fraction != null) LinearProgressIndicator(progress = { fraction }, modifier = Modifier.fillMaxWidth())
    else LinearProgressIndicator(Modifier.fillMaxWidth())
    Text(
        when (progress) {
            null -> stringResource(R.string.ex_step_starting)
            is RideProgress.Searching ->
                if (progress.withAi) stringResource(R.string.ex_step_ai, state.aiName.orEmpty()) else stringResource(R.string.ex_step_search)
            is RideProgress.Resolving -> stringResource(R.string.ex_step_resolving, progress.done.toInt(), progress.total.toInt())
            is RideProgress.Analyzing -> stringResource(R.string.ex_step_analyzing, progress.done.toInt(), progress.total.toInt())
            RideProgress.Matching -> stringResource(R.string.ex_step_matching)
        },
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
}

/** "New songs" running on the preview: the plan stays, the progress shows above it, Cancel keeps the plan. */
@Composable
private fun RebuildCard(state: RideUi.Building, onCancel: () -> Unit) {
    Card(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.ex_rebuilding), style = MaterialTheme.typography.titleSmall, modifier = Modifier.weight(1f))
                TextButton(onClick = onCancel, modifier = Modifier.heightIn(min = 48.dp)) { Text(stringResource(R.string.ex_cancel)) }
            }
            BuildSteps(state)
        }
    }
}

/** A build that failed, in plain words. */
@Composable
fun RideFailed(message: String, onBack: () -> Unit) {
    Column(Modifier.fillMaxWidth().padding(24.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        Spacer(Modifier.height(32.dp))
        Text(stringResource(R.string.ex_failed), style = MaterialTheme.typography.titleLarge)
        Text(message, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Button(onClick = onBack) { Text(stringResource(R.string.ex_back_to_setup)) }
    }
}

/** What went wrong with the build (the AI failed, "new songs" failed), where it cannot be missed. */
@Composable
fun RideProblem(text: String) {
    Row(
        Modifier
            .fillMaxWidth()
            .background(MaterialTheme.colorScheme.errorContainer, MaterialTheme.shapes.medium)
            .padding(12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(Icons.Rounded.WarningAmber, contentDescription = null, tint = MaterialTheme.colorScheme.onErrorContainer)
        Text(text, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onErrorContainer)
    }
}

/**
 * Step 3: the plan: the mountain, then every part with its song and how the song's tempo fits the cadence. While
 * "new songs" runs the plan stays here with the progress above it; a failed one says so and keeps the plan.
 */
@Composable
fun RidePreview(state: RideUi.Preview, session: RideSession) {
    var renaming by rememberSaveable { mutableStateOf(false) }
    val built = state.built
    val saved = state.saved
    val rebuilding = state.rebuilding
    val plan = built.plan
    val segments = plan.workout.segments
    val app = LocalContext.current.homefi
    val settings by app.settings.exercise.collectAsStateWithLifecycle()
    val swapping by session.swapping.collectAsStateWithLifecycle()
    val previewing by session.previewing.collectAsStateWithLifecycle()
    // leaving the plan (back to the setup, another screen) ends a quick listen still playing
    DisposableEffect(session) { onDispose { session.stopPreview() } }
    val hotPoints = remember(plan) { exerciseHotPoints(plan.workout) }
    val totalS = segments.sumOf { it.seconds.toInt() }
    // one call per plan (and per rider): each part's watts and course speed at steady state
    val courseParts = remember(plan.workout, settings.rider) { exerciseCourseParts(plan.workout, settings.rider) }
    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(plan.workout.name, style = MaterialTheme.typography.headlineSmall)
        plan.aiProblem?.let { RideProblem(it) }
        Text(
            stringResource(R.string.ex_plan_summary, clock(totalS), segments.size, plan.songs.size),
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Card(Modifier.fillMaxWidth()) {
            MountainProfile(
                profile = plan.profile,
                marker = null,
                segments = segments,
                hotPoints = hotPoints,
                modifier = Modifier.fillMaxWidth().height(PLAN_MOUNTAIN_HEIGHT),
            )
        }
        if (rebuilding != null) RebuildCard(rebuilding, session::cancelBuild)
        state.rebuildError?.let { error -> RideProblem("${stringResource(R.string.ex_rebuild_failed)} $error") }
        if (saved != null) SavedLine(saved, onKeep = session::keepSaved, onRename = { renaming = true })
        // the ride's songs on the phone, to ride it with no internet
        val songSources = remember(plan) { plan.songs.map { it.source() } }
        RideOfflineButton(key = saved?.id ?: built.playlist.id, name = saved?.name ?: built.playlist.name, songs = songSources)
        plan.notes.forEach { note ->
            Text(note, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        segments.forEachIndexed { i, segment ->
            SegmentRow(
                segment, settings.bike,
                course = courseParts.firstOrNull { it.segmentIndex.toInt() == i }.takeIf { settings.rideBigNumber == BigNumber.WATTS },
                miles = settings.usesMiles(),
                // the songs of this part, with their place in the plan (the swap names a song by it)
                plan.songs.withIndex().filter { it.value.segmentIndex.toInt() == i },
                swappable = settings.rideSwap && rebuilding == null, swapping = swapping, onSwap = { session.swapSong(it, false) },
                previewing = previewing, onPreview = session::previewSong,
            )
        }
        // the TV is picked as the ride starts, not when it is built
        RideTvChoice()
        GradientButton(
            text = stringResource(R.string.ex_start),
            onClick = { if (rebuilding == null) session.start(built) },
            icon = Icons.Rounded.PlayArrow,
            modifier = Modifier.fillMaxWidth().padding(top = 8.dp),
        )
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            TextButton(onClick = session::rebuild, enabled = rebuilding == null) {
                if (rebuilding != null) ButtonSpinner(Modifier.padding(end = 8.dp), size = 18.dp)
                Text(stringResource(R.string.ex_another_mix))
            }
            TextButton(onClick = session::backToSetup, enabled = rebuilding == null) { Text(stringResource(R.string.ex_change)) }
        }
        Spacer(Modifier.height(16.dp))
    }
    if (renaming && saved != null) {
        NameDialog(
            title = stringResource(R.string.rides_rename),
            initial = saved.name,
            confirm = stringResource(R.string.rides_save),
            onConfirm = { name -> renaming = false; session.renameSaved(name) },
            onDismiss = { renaming = false },
        )
    }
}

/** "Saved automatically · Keep · Rename", or "Saved in My rides · Rename" once kept. */
@Composable
private fun SavedLine(saved: SavedRideSummary, onKeep: () -> Unit, onRename: () -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(
            stringResource(if (saved.auto) R.string.rides_saved_auto else R.string.rides_saved_kept),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.weight(1f),
        )
        if (saved.auto) TextButton(onClick = onKeep, modifier = Modifier.heightIn(min = 48.dp)) { Text(stringResource(R.string.rides_keep)) }
        TextButton(onClick = onRename, modifier = Modifier.heightIn(min = 48.dp)) { Text(stringResource(R.string.rides_rename_short)) }
    }
}

private val PLAN_MOUNTAIN_HEIGHT = 140.dp
private val FIT_OK = androidx.compose.ui.graphics.Color(0xFF22C55E)
private val FIT_OFF = androidx.compose.ui.graphics.Color(0xFFF59E0B)
private val COVER_SIZE = 40.dp

@Composable
private fun SegmentRow(
    segment: RideSegment,
    bike: BikeProfile,
    course: PartCourse?,
    miles: Boolean,
    songs: List<IndexedValue<PlannedSong>>,
    swappable: Boolean,
    swapping: Int?,
    onSwap: (Int) -> Unit,
    previewing: RidePreviewing?,
    onPreview: (Int) -> Unit,
) {
    val app = LocalContext.current.homefi
    val zone = segment.kind.zoneColor()
    Card(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Spacer(Modifier.size(10.dp).background(zone, CircleShape))
                Text(stringResource(segment.kind.nameRes()), style = MaterialTheme.typography.titleSmall, modifier = Modifier.weight(1f))
                Text(
                    stringResource(R.string.ex_segment_line_unit, clock(segment.seconds.toInt()), shownRange(segment, bike), segment.effort.toInt()),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            if (course != null && course.powerW > 0u) {
                // the watts to hold and the speed they give on this part; a sprint block adds its rest
                val rest = if (course.restPowerW > 0u) " · " + stringResource(R.string.ex_part_rest_watts, course.restPowerW.toInt()) else ""
                Text(
                    stringResource(R.string.ex_part_watts_speed, course.powerW.toInt(), courseSpeedText(course.speedKph, miles)) + rest,
                    style = MaterialTheme.typography.titleSmall, color = zone,
                )
            }
            songs.forEach { (index, song) ->
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    // a song downloaded since the plan was made shows its file's cover (no internet needed)
                    val localPath = app.library.localCopy(song.entry)?.path
                    CoverArt(localPath?.let { EmbeddedCover(it) } ?: song.entry.coverUrl, COVER_SIZE, radius = 8.dp)
                    // the song gets the row's width: title (two lines), artist, then the beat pill under them
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(
                            song.entry.title, maxLines = 2, overflow = TextOverflow.Ellipsis,
                            style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.SemiBold,
                        )
                        Text(
                            song.entry.artist, maxLines = 1, overflow = TextOverflow.Ellipsis,
                            style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        BpmFit(song, Modifier.padding(top = 4.dp))
                    }
                    PreviewButton(song.entry.title, previewing?.takeIf { it.song == index }) { onPreview(index) }
                    if (swappable) {
                        // one swap at a time: the song being replaced shows a spinner, the others wait
                        Box(Modifier.size(SWAP_TOUCH), contentAlignment = Alignment.Center) {
                            if (swapping == index) {
                                CircularProgressIndicator(Modifier.size(24.dp), strokeWidth = 2.dp)
                            } else {
                                IconButton(onClick = { onSwap(index) }, enabled = swapping == null, modifier = Modifier.size(SWAP_TOUCH)) {
                                    Icon(Icons.Rounded.SwapHoriz, stringResource(R.string.ex_swap_plan_cd))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

private val SWAP_TOUCH = 48.dp

/** Listen to a bit of the song: a spinner while it loads (TIDAL fetches it first), then a stop button. */
@Composable
private fun PreviewButton(title: String, listening: RidePreviewing?, onClick: () -> Unit) {
    Box(Modifier.size(SWAP_TOUCH), contentAlignment = Alignment.Center) {
        if (listening?.loading == true) {
            // still tappable: a second tap gives up on it
            val loading = stringResource(R.string.ex_preview_loading, title)
            IconButton(onClick = onClick, modifier = Modifier.size(SWAP_TOUCH).semantics { contentDescription = loading }) {
                CircularProgressIndicator(Modifier.size(24.dp), strokeWidth = 2.dp)
            }
        } else {
            IconButton(onClick = onClick, modifier = Modifier.size(SWAP_TOUCH)) {
                if (listening != null) {
                    Icon(Icons.Rounded.Stop, stringResource(R.string.ex_preview_stop_cd), tint = MaterialTheme.colorScheme.primary)
                } else {
                    Icon(Icons.Rounded.PlayArrow, stringResource(R.string.ex_preview_cd, title))
                }
            }
        }
    }
}

/** The part's cadence range in the bike's unit ("70-80 RPM", "17.4-19.2 km/h"). */
@Composable
private fun shownRange(segment: RideSegment, bike: BikeProfile): String {
    val target = remember(segment.minRpm, segment.maxRpm, bike) { exerciseShownTarget(bike, segment.minRpm, segment.maxRpm) }
    return target.rangeWithUnit()
}

/** "128 BPM · 1:1 → 128", warning-coloured when the song is outside the cadence range. */
@Composable
private fun BpmFit(song: PlannedSong, modifier: Modifier = Modifier) {
    val bpm = song.bpm
    val fit = song.fit
    val text = when {
        bpm == null || fit == null -> stringResource(R.string.ex_bpm_metronome)
        else -> stringResource(
            R.string.ex_bpm_fit, bpm.toInt(), stringResource(fit.ratio.labelRes()), Math.round(fit.rpm),
        )
    }
    val off = fit != null && fit.errorRpm > 0f
    // green when the song's beat fits the cadence, amber when it is off or only the metronome is left
    TintedPill(text, if (off || fit == null) FIT_OFF else FIT_OK, modifier)
}

private fun BeatRatio.labelRes(): Int = when (this) {
    BeatRatio.WHOLE -> R.string.ex_ratio_whole
    BeatRatio.HALF -> R.string.ex_ratio_half
    BeatRatio.DOUBLE -> R.string.ex_ratio_double
}
