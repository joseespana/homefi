//! The ride's recap: what was done when it ends, whether the rider stopped early or reached the end. Pure: the
//! workout, the rider, the bike's console unit and how far in the ride got. The distance and the average power
//! are the virtual course's ([`course::totals`]): an estimate ("about 12 km"), a guide and not a measurement.

use serde::{Deserialize, Serialize};

use super::bike::{BikeProfile, ConsoleUnit, KPH_PER_MPH};
use super::course::totals;
use super::model::{Segment, SegmentKind, Workout};
use super::power::RiderProfile;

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
    /// About this far (one decimal) on the ride's course: km, or miles on a bike that shows mph.
    pub distance: f32,
    pub miles: bool,
    /// The average power asked for over the time ridden (W; 0 when nothing was).
    pub average_w: u16,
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

/// The recap of `workout` after `elapsed_s` seconds for `rider` on `bike` (`elapsed_s` past the end is the whole
/// ride).
pub fn recap(workout: &Workout, bike: &BikeProfile, rider: &RiderProfile, elapsed_s: u32) -> RideRecap {
    let total_s = workout.total_seconds();
    let elapsed_s = elapsed_s.min(total_s);
    let mut out = RideRecap {
        completed: total_s > 0 && elapsed_s >= total_s,
        elapsed_s,
        total_s,
        parts_total: workout.segments.len() as u32,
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
    let (km, average_w) = totals(workout, rider, elapsed_s);
    out.average_w = average_w;
    let shown = if out.miles { f64::from(km) / f64::from(KPH_PER_MPH) } else { f64::from(km) };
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
    use crate::exercise::power::RiderLevel;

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

    const MEDIUM: RiderProfile = RiderProfile { weight_kg: 75.0, level: RiderLevel::Medium, ftp_w: 0 };

    #[test]
    fn a_finished_ride_counts_everything() {
        let bike = BikeProfile { console: ConsoleUnit::Kph, kph_per_rpm: 0.3, ..BikeProfile::default() };
        let r = recap(&ride(), &bike, &MEDIUM, 9999);
        assert!(r.completed);
        assert_eq!((r.elapsed_s, r.total_s), (1800, 1800));
        assert_eq!((r.parts_done, r.parts_total, r.climbs_done, r.sprints_done), (4, 4, 1, 1));
        // the course's distance: a warm-up at ~26 km/h, a climb under 15 km/h, a sprint, a descent near 50
        assert!((12.0..=17.0).contains(&r.distance), "{}", r.distance);
        assert!(!r.miles);
        assert!((100..=200).contains(&r.average_w), "{}", r.average_w);
        let mph = BikeProfile { console: ConsoleUnit::Mph, ..bike };
        let miles = recap(&ride(), &mph, &MEDIUM, 9999);
        assert!(miles.miles && (miles.distance - r.distance / 1.609_344).abs() < 0.1);
        assert_eq!(r.average_rpm, 71);
        // the same ride is longer for a stronger rider
        let strong = RiderProfile { level: RiderLevel::Advanced, ..MEDIUM };
        assert!(recap(&ride(), &bike, &strong, 9999).distance > r.distance);
    }

    #[test]
    fn stopping_early_counts_what_was_ridden() {
        let bike = BikeProfile::default();
        let r = recap(&ride(), &bike, &MEDIUM, 900);
        assert!(!r.completed);
        assert_eq!((r.parts_done, r.climbs_done, r.sprints_done), (1, 0, 0));
        assert!(r.distance > 3.0 && r.distance < 7.0, "{}", r.distance);
        // inside the first sprint: 10 s of work count at the sprint's cadence
        let into_sprint = recap(&ride(), &bike, &MEDIUM, 1210);
        assert_eq!((into_sprint.parts_done, into_sprint.climbs_done, into_sprint.sprints_done), (2, 1, 0));
        let nothing = recap(&ride(), &bike, &MEDIUM, 0);
        assert_eq!((nothing.distance, nothing.average_rpm, nothing.average_w, nothing.parts_done), (0.0, 0, 0, 0));
        assert!(!recap(&Workout { segments: Vec::new(), ..Workout::default() }, &bike, &MEDIUM, 10).completed);
    }
}
