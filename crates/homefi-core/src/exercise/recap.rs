//! The ride's recap: what was done when it ends, whether the rider stopped early or reached the end. Pure: the
//! workout, the bike and how far in the ride got. The distance is an estimate ("about 12 km"): the cadence each
//! part asks for, times the speed the bike shows per turn of the pedals ([`BikeProfile::distance_factor`]).

use serde::{Deserialize, Serialize};

use super::bike::{BikeProfile, ConsoleUnit, KPH_PER_MPH};
use super::model::{Segment, SegmentKind, Workout};

const SECONDS_PER_HOUR: f64 = 3600.0;
/// Distances are told to one decimal.
const DISTANCE_DECIMALS_SCALE: f64 = 10.0;

/// What a ride came to.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize, Default)]
#[serde(default)]
pub struct RideRecap {
    /// The whole ride was ridden.
    pub completed: bool,
    pub elapsed_s: u32,
    pub total_s: u32,
    /// Parts ridden to their end, of `parts_total`.
    pub parts_done: u32,
    pub parts_total: u32,
    /// Climbs and sprint blocks ridden to their end.
    pub climbs_done: u32,
    pub sprints_done: u32,
    /// About this far (one decimal), at the cadences the ride asked for: km, or miles on a bike that shows mph.
    pub distance: f32,
    pub miles: bool,
    /// The distance uses this bike's calibration (else a typical bike's).
    pub calibrated: bool,
    /// The average cadence asked for over the time ridden (0 when nothing was).
    pub average_rpm: u16,
}

/// Turns of the pedals (RPM × seconds) `seg` asks for in its first `seconds`: a sprint block's work at its
/// cadence, its rests (and what is left after the last round) at the rest cadence.
fn rpm_seconds(seg: &Segment, seconds: u32) -> f64 {
    let seconds = seconds.min(seg.seconds);
    let work_rpm = f64::from(seg.cadence().center());
    let Some(iv) = seg.interval else {
        return work_rpm * f64::from(seconds);
    };
    let cycle = iv.cycle_s().max(1);
    let rounds = (seconds / cycle).min(u32::from(iv.rounds));
    let into_round = if rounds < u32::from(iv.rounds) { seconds - rounds * cycle } else { 0 };
    let work_s = rounds * iv.work_s + into_round.min(iv.work_s);
    work_rpm * f64::from(work_s) + f64::from(iv.rest_cadence.center()) * f64::from(seconds - work_s)
}

/// The recap of `workout` after `elapsed_s` seconds on `bike` (`elapsed_s` past the end is the whole ride).
pub fn recap(workout: &Workout, bike: &BikeProfile, elapsed_s: u32) -> RideRecap {
    let total_s = workout.total_seconds();
    let elapsed_s = elapsed_s.min(total_s);
    let mut out = RideRecap {
        completed: total_s > 0 && elapsed_s >= total_s,
        elapsed_s,
        total_s,
        parts_total: workout.segments.len() as u32,
        calibrated: bike.kph_per_rpm > 0.0,
        miles: bike.console == ConsoleUnit::Mph,
        ..RideRecap::default()
    };
    let (mut start, mut turns) = (0_u32, 0.0_f64);
    for seg in &workout.segments {
        let ridden = elapsed_s.saturating_sub(start).min(seg.seconds);
        turns += rpm_seconds(seg, ridden);
        if ridden >= seg.seconds {
            out.parts_done += 1;
            match seg.kind {
                SegmentKind::SeatedClimb | SegmentKind::StandingClimb => out.climbs_done += 1,
                _ if seg.interval.is_some() || seg.kind == SegmentKind::Sprint => out.sprints_done += 1,
                _ => {}
            }
        }
        start = start.saturating_add(seg.seconds);
    }
    let km = turns * f64::from(bike.distance_factor()) / SECONDS_PER_HOUR;
    let shown = if out.miles { km / f64::from(KPH_PER_MPH) } else { km };
    out.distance = ((shown * DISTANCE_DECIMALS_SCALE).round() / DISTANCE_DECIMALS_SCALE) as f32;
    if elapsed_s > 0 {
        out.average_rpm = (turns / f64::from(elapsed_s)).round() as u16;
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::exercise::model::{Interval, RpmRange, Target};

    fn part(kind: SegmentKind, seconds: u32, rpm: u16) -> Segment {
        Segment { kind, seconds, target: Target::Cadence { min_rpm: rpm, max_rpm: rpm }, ..Segment::default() }
    }

    fn ride() -> Workout {
        let sprint = Segment {
            interval: Some(Interval { work_s: 20, rest_s: 40, rounds: 2, rest_cadence: RpmRange::new(80, 80) }),
            ..part(SegmentKind::Sprint, 120, 110)
        };
        Workout {
            segments: vec![
                part(SegmentKind::WarmUp, 600, 80),
                part(SegmentKind::SeatedClimb, 600, 60),
                sprint,
                part(SegmentKind::CoolDown, 480, 70),
            ],
            ..Workout::default()
        }
    }

    #[test]
    fn a_finished_ride_counts_everything() {
        let bike = BikeProfile { console: ConsoleUnit::Kph, kph_per_rpm: 0.3, ..BikeProfile::default() };
        let r = recap(&ride(), &bike, 9999);
        assert!(r.completed && r.calibrated);
        assert_eq!((r.elapsed_s, r.total_s), (1800, 1800));
        assert_eq!((r.parts_done, r.parts_total, r.climbs_done, r.sprints_done), (4, 4, 1, 1));
        // 600 s at 80, 600 s at 60, 40 s at 110 + 80 s at 80, 480 s at 70: 128400 turns x 0.3 / 3600
        assert_eq!((r.distance, r.miles), (10.7, false));
        let mph = BikeProfile { console: ConsoleUnit::Mph, ..bike };
        assert_eq!((recap(&ride(), &mph, 9999).distance, recap(&ride(), &mph, 9999).miles), (6.6, true));
        assert_eq!(r.average_rpm, 71);
    }

    #[test]
    fn stopping_early_counts_what_was_ridden() {
        let bike = BikeProfile::default();
        // the warm-up and half the climb: 600 s at 80 + 300 s at 60, on a typical bike (0.25 km/h per RPM)
        let r = recap(&ride(), &bike, 900);
        assert!(!r.completed && !r.calibrated);
        assert_eq!((r.parts_done, r.climbs_done, r.sprints_done), (1, 0, 0));
        assert_eq!(r.distance, 4.6);
        // inside the first sprint: 10 s of work count at the sprint's cadence
        let into_sprint = recap(&ride(), &bike, 1210);
        assert_eq!((into_sprint.parts_done, into_sprint.climbs_done, into_sprint.sprints_done), (2, 1, 0));
        let nothing = recap(&ride(), &bike, 0);
        assert_eq!((nothing.distance, nothing.average_rpm, nothing.parts_done), (0.0, 0, 0));
        assert!(!recap(&Workout { segments: Vec::new(), ..Workout::default() }, &bike, 10).completed);
    }
}
