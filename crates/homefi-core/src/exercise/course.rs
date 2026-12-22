//! The virtual course: the speed and distance the watts of a ride give on its grades. The workout is cut into
//! phases of constant demands (a part, a climb level, a sprint's work or rest); the target speed of each is
//! `power::speed_kph`, and the shown speed follows it with a first-order lag ([`SPEED_INERTIA_S`]). The lag has
//! a closed form per phase, so the state at any time is a pure function of (workout, rider, time): the ride
//! screen, the TV page and the recap show the same numbers, and a pause (the same time) freezes them.

use std::ops::ControlFlow;

use serde::{Deserialize, Serialize};

use super::model::{Segment, Workout};
use super::power::{grade_pct, speed_kph, target, RiderProfile, SPEED_INERTIA_S, SPRINT_REST_EFFORT};

const SECONDS_PER_HOUR: f64 = 3600.0;

/// One stretch of the ride with constant demands.
struct Phase {
    start_s: u32,
    end_s: u32,
    grade_pct: f32,
    power_w: f32,
}

fn phase(seg: &Segment, rider: &RiderProfile, start_s: u32, end_s: u32, effort: u8) -> Phase {
    Phase { start_s, end_s, grade_pct: grade_pct(seg.kind, effort), power_w: f32::from(target(rider, effort).watts) }
}

/// Calls `f` for every phase of the workout in order until it breaks. No allocation: it walks the segments.
fn for_each_phase(workout: &Workout, rider: &RiderProfile, mut f: impl FnMut(Phase) -> ControlFlow<()>) {
    let mut offset_s = 0u32;
    for seg in &workout.segments {
        let end_s = offset_s.saturating_add(seg.seconds);
        let mut emit = |from: u32, to: u32, effort: u8| -> ControlFlow<()> {
            let (from, to) = (offset_s.saturating_add(from).min(end_s), offset_s.saturating_add(to).min(end_s));
            if to > from {
                f(phase(seg, rider, from, to, effort))
            } else {
                ControlFlow::Continue(())
            }
        };
        let flow: ControlFlow<()> = (|| {
            if let Some(iv) = &seg.interval {
                // work first, then rest, `rounds` times; what is left after the last round is rest too
                let mut at = 0u32;
                for _ in 0..iv.rounds {
                    emit(at, at + iv.work_s, seg.effort.get())?;
                    emit(at + iv.work_s, at + iv.cycle_s(), SPRINT_REST_EFFORT)?;
                    at += iv.cycle_s();
                }
                emit(at, seg.seconds, SPRINT_REST_EFFORT)
            } else {
                // a climb's resistance steps cut it into levels
                let (mut from, mut effort) = (0u32, seg.effort.get());
                for step in &seg.steps {
                    emit(from, step.at_s, effort)?;
                    (from, effort) = (step.at_s, step.effort.get());
                }
                emit(from, seg.seconds, effort)
            }
        })();
        if flow.is_break() {
            return;
        }
        offset_s = end_s;
    }
}

/// What the course shows at a moment of the ride.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize, Default)]
#[serde(default)]
pub struct CourseView {
    pub grade_pct: f32,
    /// The speed on the screen: the target speed reached with [`SPEED_INERTIA_S`] of lag (0 at the start).
    pub speed_kph: f32,
    pub target_speed_kph: f32,
    /// Integral of the shown speed from the start.
    pub distance_km: f32,
}

/// Everything integrated from the start to a time.
#[derive(Default)]
struct Walk {
    grade_pct: f32,
    speed_kph: f64,
    target_kph: f64,
    /// km/h x s, until it is divided into km.
    distance_kph_s: f64,
    energy_w_s: f64,
    time_s: f64,
}

/// Integrates the course from 0 to `t_s` (past the end holds the last state; before 0 is 0).
fn walk(workout: &Workout, rider: &RiderProfile, t_s: f64) -> Walk {
    let mut w = Walk::default();
    if t_s.is_nan() {
        return w;
    }
    let mass = rider.mass_kg();
    let tau = f64::from(SPEED_INERTIA_S);
    for_each_phase(workout, rider, |p| {
        let start = f64::from(p.start_s);
        if t_s < start {
            return ControlFlow::Break(());
        }
        let dt = (t_s - start).min(f64::from(p.end_s - p.start_s));
        let target = f64::from(speed_kph(p.power_w, mass, p.grade_pct));
        let gap = w.speed_kph - target;
        let decay = (-dt / tau).exp();
        w.distance_kph_s += target * dt + gap * tau * (1.0 - decay);
        w.speed_kph = target + gap * decay;
        w.energy_w_s += f64::from(p.power_w) * dt;
        w.time_s += dt;
        (w.grade_pct, w.target_kph) = (p.grade_pct, target);
        if t_s < f64::from(p.end_s) {
            ControlFlow::Break(())
        } else {
            ControlFlow::Continue(())
        }
    });
    w
}

/// The course at `t_s` seconds into the ride. Pure and deterministic; a paused ride asks the same time.
pub fn state_at(workout: &Workout, rider: &RiderProfile, t_s: f64) -> CourseView {
    let w = walk(workout, rider, t_s);
    CourseView {
        grade_pct: w.grade_pct,
        speed_kph: w.speed_kph as f32,
        target_speed_kph: w.target_kph as f32,
        distance_km: (w.distance_kph_s / SECONDS_PER_HOUR) as f32,
    }
}

/// Each part at steady state, for the plan preview and the song notes.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize, Default)]
#[serde(default)]
pub struct PartCourse {
    pub segment_index: u32,
    pub power_w: u16,
    pub speed_kph: f32,
    pub grade_pct: f32,
    /// A sprint block's rest (0 when the part has no interval).
    pub rest_power_w: u16,
    pub rest_speed_kph: f32,
}

/// The parts of the workout at steady state (the climb's starting level, a sprint's work and its rest).
pub fn parts(workout: &Workout, rider: &RiderProfile) -> Vec<PartCourse> {
    let mass = rider.mass_kg();
    workout
        .segments
        .iter()
        .enumerate()
        .map(|(i, seg)| {
            let main = phase(seg, rider, 0, seg.seconds, seg.effort.get());
            let rest = seg.interval.map(|_| phase(seg, rider, 0, seg.seconds, SPRINT_REST_EFFORT));
            PartCourse {
                segment_index: i as u32,
                power_w: main.power_w as u16,
                speed_kph: speed_kph(main.power_w, mass, main.grade_pct),
                grade_pct: main.grade_pct,
                rest_power_w: rest.as_ref().map_or(0, |r| r.power_w as u16),
                rest_speed_kph: rest.as_ref().map_or(0.0, |r| speed_kph(r.power_w, mass, r.grade_pct)),
            }
        })
        .collect()
}

/// Distance (km) and time-weighted average power (W) over the first `elapsed_s` seconds, for the recap.
pub fn totals(workout: &Workout, rider: &RiderProfile, elapsed_s: u32) -> (f32, u16) {
    let w = walk(workout, rider, f64::from(elapsed_s));
    let average = if w.time_s > 0.0 { (w.energy_w_s / w.time_s).round() as u16 } else { 0 };
    ((w.distance_kph_s / SECONDS_PER_HOUR) as f32, average)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::exercise::model::{Effort, EffortStep, Interval, RpmRange, SegmentKind, Target};
    use crate::exercise::power::RiderLevel;

    const MEDIUM: RiderProfile = RiderProfile { weight_kg: 75.0, level: RiderLevel::Medium, ftp_w: 0 };

    fn seg(kind: SegmentKind, seconds: u32, effort: u8) -> Segment {
        Segment {
            kind,
            seconds,
            effort: Effort(effort),
            target: Target::Cadence { min_rpm: 80, max_rpm: 90 },
            ..Segment::default()
        }
    }

    fn workout(segments: Vec<Segment>) -> Workout {
        Workout { segments, ..Workout::default() }
    }

    fn flat() -> Workout {
        workout(vec![seg(SegmentKind::SeatedFlat, 600, 5)])
    }

    fn sprint() -> Segment {
        Segment {
            interval: Some(Interval { work_s: 20, rest_s: 40, rounds: 2, rest_cadence: RpmRange::new(80, 90) }),
            ..seg(SegmentKind::Sprint, 130, 9)
        }
    }

    #[test]
    fn speed_starts_at_zero_and_settles_in_about_twelve_seconds() {
        let w = flat();
        let target = state_at(&w, &MEDIUM, 0.0).target_speed_kph;
        assert!((target - 30.0).abs() < 0.5, "{target}");
        assert_eq!(state_at(&w, &MEDIUM, 0.0).speed_kph, 0.0);
        let at = |t: f64| state_at(&w, &MEDIUM, t).speed_kph / target;
        assert!((at(4.0) - 0.632).abs() < 0.01, "63 % after one time constant: {}", at(4.0));
        assert!((at(12.0) - 0.95).abs() < 0.01, "95 % after three: {}", at(12.0));
    }

    #[test]
    fn distance_integrates_the_shown_speed() {
        let w = flat();
        let s = state_at(&w, &MEDIUM, 600.0);
        // 30 km/h for 10 minutes is 5 km, minus the lag of the start (30 km/h x 4 s)
        assert!((s.distance_km - 4.97).abs() < 0.03, "{}", s.distance_km);
        let (km, avg) = totals(&w, &MEDIUM, 600);
        assert_eq!((km, avg), (s.distance_km, 150));
        // the integral of the lagged speed, by small steps
        let steps = 6000;
        let numeric: f64 = (0..steps)
            .map(|i| f64::from(state_at(&w, &MEDIUM, f64::from(i) * 0.1 + 0.05).speed_kph) * 0.1)
            .sum::<f64>()
            / 3600.0;
        assert!((numeric - f64::from(s.distance_km)).abs() < 0.01, "{numeric} vs {}", s.distance_km);
    }

    #[test]
    fn interval_rests_drop_the_power_and_speed() {
        let w = workout(vec![sprint()]);
        let work = state_at(&w, &MEDIUM, 19.0);
        let rest = state_at(&w, &MEDIUM, 59.0);
        assert!(work.target_speed_kph > rest.target_speed_kph + 5.0, "{work:?} {rest:?}");
        let p = parts(&w, &MEDIUM)[0];
        assert_eq!((p.power_w, p.rest_power_w), (target(&MEDIUM, 9).watts, target(&MEDIUM, 3).watts));
        assert!((p.speed_kph - work.target_speed_kph).abs() < 1e-3);
        assert!((p.rest_speed_kph - rest.target_speed_kph).abs() < 1e-3);
        // the time left after the last round is rest as well
        assert_eq!(state_at(&w, &MEDIUM, 125.0).target_speed_kph, rest.target_speed_kph);
    }

    #[test]
    fn a_climb_level_raises_power_and_grade() {
        let climb = Segment {
            steps: vec![EffortStep { at_s: 100, effort: Effort(7) }, EffortStep { at_s: 200, effort: Effort(8) }],
            ..seg(SegmentKind::SeatedClimb, 300, 6)
        };
        let w = workout(vec![climb]);
        let grade = |t| state_at(&w, &MEDIUM, t).grade_pct;
        assert_eq!([grade(50.0), grade(150.0), grade(250.0)], [4.0, 5.0, 6.0]);
        let (_, avg) = totals(&w, &MEDIUM, 300);
        let (a, b, c) = (target(&MEDIUM, 6).watts, target(&MEDIUM, 7).watts, target(&MEDIUM, 8).watts);
        assert_eq!(avg, ((u32::from(a) + u32::from(b) + u32::from(c)) as f32 / 3.0).round() as u16);
    }

    #[test]
    fn pause_is_the_same_time() {
        let w = workout(vec![seg(SegmentKind::SeatedFlat, 200, 5), sprint()]);
        assert_eq!(state_at(&w, &MEDIUM, 77.3), state_at(&w, &MEDIUM, 77.3));
    }

    #[test]
    fn past_the_end_holds_the_last_state() {
        let w = flat();
        let end = state_at(&w, &MEDIUM, 600.0);
        let later = state_at(&w, &MEDIUM, 9999.0);
        assert_eq!(end, later);
        assert_eq!(state_at(&Workout::default(), &MEDIUM, 10.0), CourseView::default());
        assert_eq!(state_at(&w, &MEDIUM, -5.0), CourseView::default());
        assert_eq!(totals(&w, &MEDIUM, 9999), totals(&w, &MEDIUM, 600));
    }

    #[test]
    fn parts_match_state_at_steady_state() {
        let w = workout(vec![seg(SegmentKind::WarmUp, 600, 3), seg(SegmentKind::SeatedClimb, 600, 7), sprint()]);
        let parts = parts(&w, &MEDIUM);
        assert_eq!(parts.len(), 3);
        for (i, t) in [(0, 599.0), (1, 1199.0)] {
            let s = state_at(&w, &MEDIUM, t);
            assert!((parts[i].speed_kph - s.target_speed_kph).abs() < 1e-3);
            assert_eq!((parts[i].grade_pct, parts[i].segment_index), (s.grade_pct, i as u32));
        }
        assert_eq!(parts[0].rest_power_w, 0);
    }

    #[test]
    fn totals_at_zero_are_zero() {
        assert_eq!(totals(&flat(), &MEDIUM, 0), (0.0, 0));
        assert_eq!(totals(&Workout::default(), &MEDIUM, 100), (0.0, 0));
    }
}
