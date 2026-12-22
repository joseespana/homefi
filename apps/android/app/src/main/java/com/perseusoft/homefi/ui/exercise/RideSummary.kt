package com.perseusoft.homefi.ui.exercise

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.perseusoft.homefi.R
import com.perseusoft.homefi.core.RideRecap
import com.perseusoft.homefi.player.exercise.RideSession
import com.perseusoft.homefi.player.exercise.RideUi
import com.perseusoft.homefi.ui.theme.Card

private val SUMMARY_MOUNTAIN_HEIGHT = 140.dp

/** "≈ 12.4 km" (or miles on a bike that shows mph): about how far the ride went. */
@Composable
fun recapDistance(recap: RideRecap): String =
    stringResource(if (recap.miles) R.string.ex_stat_distance_mi else R.string.ex_stat_distance_km, "%.1f".format(recap.distance))

/** The line under the summary's title: the whole ride, or how much of it was ridden. */
@Composable
fun recapLead(recap: RideRecap): String =
    if (recap.completed) {
        stringResource(R.string.ex_done_lead)
    } else {
        val left = (recap.totalS - recap.elapsedS).toInt()
        stringResource(R.string.ex_ended_lead, recap.partsDone.toInt(), recap.partsTotal.toInt(), clock(left))
    }

/** The ride's summary, ridden to its end or ended early: the mountain, what was done and about how far. */
@Composable
fun RideSummary(state: RideUi.Finished, session: RideSession) {
    val plan = state.plan
    val recap = state.recap
    Column(
        Modifier.fillMaxSize().systemBarsPadding().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(
                stringResource(if (recap.completed) R.string.ex_done else R.string.ex_ended),
                style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold,
            )
            Text(recapLead(recap), style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        Card(Modifier.fillMaxWidth()) {
            MountainProfile(
                profile = plan.profile, marker = state.marker, segments = plan.workout.segments,
                modifier = Modifier.fillMaxWidth().height(SUMMARY_MOUNTAIN_HEIGHT),
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Stat(R.string.ex_stat_time, clock(recap.elapsedS.toInt()), Modifier.weight(1f))
            Stat(R.string.ex_stat_distance, recapDistance(recap), Modifier.weight(1f))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Stat(R.string.ex_stat_parts, stringResource(R.string.ex_stat_parts_value, recap.partsDone.toInt(), recap.partsTotal.toInt()), Modifier.weight(1f))
            Stat(R.string.ex_stat_cadence, stringResource(R.string.ex_stat_cadence_value, recap.averageRpm.toInt()), Modifier.weight(1f))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Stat(R.string.ex_stat_power, stringResource(R.string.ex_stat_power_value, recap.averageW.toInt()), Modifier.weight(1f))
            Spacer(Modifier.weight(1f))
        }
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Stat(R.string.ex_stat_climbs, "${recap.climbsDone}", Modifier.weight(1f))
            Stat(R.string.ex_stat_sprints, "${recap.sprintsDone}", Modifier.weight(1f))
        }
        Text(
            stringResource(R.string.ex_recap_note) + " " + stringResource(R.string.ex_guide),
            style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Button(onClick = session::again, modifier = Modifier.fillMaxWidth().height(64.dp)) { Text(stringResource(R.string.ex_again)) }
        OutlinedButton(onClick = session::leave, modifier = Modifier.fillMaxWidth().height(56.dp)) { Text(stringResource(R.string.ex_finish)) }
    }
}

@Composable
private fun Stat(label: Int, value: String, modifier: Modifier) {
    Card(modifier) {
        Column(Modifier.padding(16.dp), horizontalAlignment = Alignment.Start) {
            Text(value, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.ExtraBold)
            Text(stringResource(label), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}
