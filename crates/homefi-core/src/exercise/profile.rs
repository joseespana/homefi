//! The course profile, like the mountain chart of a spin class: climbs rise, flats are level, recovery and
//! cool-down descend. The slopes are `power::grade_pct`, the same ones the course speed uses; the x axis is
//! time, so the elevation is grade x seconds, normalized for drawing. A drawing aid, not a measurement.

use serde::{Deserialize, Serialize};

use super::model::Workout;
use super::power::grade_pct;

const PCT: f32 = 100.0;

/// A point of the profile: seconds from the start and elevation 0..=1 (normalized for drawing).
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize, Default)]
#[serde(default)]
pub struct ProfilePoint {
    pub t_s: u32,
    pub elevation: f32,
}

/// A resistance step on the course ("one more turn" at `t_s` seconds into the ride): the renderers mark it
/// on the ridge, whose elevation they read with [`elevation_at`].
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(default)]
pub struct HotPoint {
    pub t_s: u32,
    /// The effort from here on.
    pub effort: u8,
    /// 1-based level of the climb that starts here; the climb's own start is level 1, so the first hot point is 2.
    pub level: u8,
    /// Levels of the climb.
    pub count: u8,
}

/// Every resistance step of the workout, in ride order. Pure: it reads the segments' steps.
pub fn hot_points(workout: &Workout) -> Vec<HotPoint> {
    let mut start_s = 0u32;
    let mut out = Vec::new();
    for seg in &workout.segments {
        let count = (seg.steps.len() + 1).min(usize::from(u8::MAX)) as u8;
        out.extend(seg.steps.iter().enumerate().map(|(k, step)| HotPoint {
            t_s: start_s + step.at_s,
            effort: step.effort.get(),
            level: (k + 2).min(usize::from(u8::MAX)) as u8,
            count,
        }));
        start_s += seg.seconds;
    }
    out
}

/// One point at the end of every segment and of every resistance step inside it, plus the start, elevations
/// normalized to 0..=1 (0.5 everywhere for a ride with no relief). Time never goes backwards.
pub fn profile(workout: &Workout) -> Vec<ProfilePoint> {
    let mut raw = vec![(0u32, 0.0f32)];
    let (mut t, mut e) = (0u32, 0.0f32);
    for seg in &workout.segments {
        // the stretches of the segment with one grade: the start effort, then each step's
        let mut from = 0u32;
        let mut effort = seg.effort.get();
        let mut ends = seg.steps.iter().map(|s| (s.at_s, s.effort.get())).collect::<Vec<_>>();
        ends.push((seg.seconds, effort));
        for (at_s, next_effort) in ends {
            let at_s = at_s.clamp(from, seg.seconds);
            if at_s > from {
                t += at_s - from;
                e += grade_pct(seg.kind, effort) / PCT * (at_s - from) as f32;
                raw.push((t, e));
            }
            (from, effort) = (at_s, next_effort);
        }
    }
    let (low, high) = raw.iter().fold((f32::MAX, f32::MIN), |(lo, hi), (_, e)| (lo.min(*e), hi.max(*e)));
    let span = high - low;
    raw.into_iter()
        .map(|(t_s, e)| ProfilePoint { t_s, elevation: if span > f32::EPSILON { (e - low) / span } else { 0.5 } })
        .collect()
}

/// The elevation at `t_s` seconds into the ride, between the two points around it.
pub fn elevation_at(points: &[ProfilePoint], t_s: f32) -> f32 {
    let (Some(first), Some(last)) = (points.first(), points.last()) else { return 0.0 };
    if t_s <= first.t_s as f32 {
        return first.elevation;
    }
    if t_s >= last.t_s as f32 {
        return last.elevation;
    }
    points
        .windows(2)
        .find(|w| t_s <= w[1].t_s as f32)
        .map(|w| {
            let span = (w[1].t_s - w[0].t_s) as f32;
            if span <= 0.0 {
                w[1].elevation
            } else {
                w[0].elevation + (w[1].elevation - w[0].elevation) * (t_s - w[0].t_s as f32) / span
            }
        })
        .unwrap_or(last.elevation)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::exercise::model::{Effort, PresetId, Segment, SegmentKind};
    use crate::exercise::presets::preset;
    use crate::exercise::settings::ExerciseSettings;

    fn seg(kind: SegmentKind, seconds: u32, effort: u8) -> Segment {
        Segment { kind, seconds, effort: Effort(effort), ..Segment::default() }
    }

    #[test]
    fn climbs_rise_recovery_falls_and_flat_stays_level() {
        let w = Workout {
            segments: vec![
                seg(SegmentKind::WarmUp, 120, 3),
                seg(SegmentKind::SeatedClimb, 240, 7),
                seg(SegmentKind::Recovery, 120, 3),
                seg(SegmentKind::SeatedFlat, 100, 3),
                seg(SegmentKind::CoolDown, 120, 2),
            ],
            ..Workout::default()
        };
        let p = profile(&w);
        assert_eq!(p.len(), 6);
        assert!(p[2].elevation > p[1].elevation, "the climb rises");
        assert!(p[3].elevation < p[2].elevation, "recovery falls");
        assert_eq!(p[1].elevation, p[0].elevation, "an easy warm-up is flat");
        assert_eq!(p[4].elevation, p[3].elevation, "an easy flat is level");
        assert!(p[5].elevation < p[4].elevation, "the cool-down descends");
    }

    #[test]
    fn the_grade_is_the_power_modules() {
        // a 100 s seated climb at effort 7 is 5 %: its elevation gain is 5 per 100 s of the 5-per-100 total
        let w = Workout { segments: vec![seg(SegmentKind::SeatedClimb, 100, 7)], ..Workout::default() };
        let p = profile(&w);
        assert_eq!((p.len(), p[0].elevation, p[1].elevation), (2, 0.0, 1.0));
        // a descent twice as long at -3 % and a climb at 6 %: the slopes are in the ratio of the grades
        let w = Workout {
            segments: vec![seg(SegmentKind::SeatedClimb, 100, 8), seg(SegmentKind::Recovery, 100, 3)],
            ..Workout::default()
        };
        let p = profile(&w);
        let (up, down) = (p[1].elevation - p[0].elevation, p[1].elevation - p[2].elevation);
        assert!((down / up - 0.5).abs() < 1e-5, "{up} {down}");
    }

    #[test]
    fn a_resistance_step_adds_a_point_and_steepens_the_ridge() {
        use crate::exercise::model::EffortStep;
        let climb = Segment {
            steps: vec![EffortStep { at_s: 60, effort: Effort(8) }],
            ..seg(SegmentKind::SeatedClimb, 120, 6)
        };
        let p = profile(&Workout { segments: vec![climb], ..Workout::default() });
        assert_eq!(p.iter().map(|x| x.t_s).collect::<Vec<_>>(), [0, 60, 120]);
        // 4 % then 6 %: the second half rises 1.5 times as much
        let (first, second) = (p[1].elevation - p[0].elevation, p[2].elevation - p[1].elevation);
        assert!((second / first - 1.5).abs() < 1e-5, "{first} {second}");
    }

    #[test]
    fn every_preset_profile_is_monotonic_in_time_and_normalized() {
        for style in PresetId::ALL {
            for minutes in [10, 30, 47, 90] {
                let w = preset(style, minutes, &ExerciseSettings::default());
                let p = profile(&w);
                assert!(p.len() > w.segments.len(), "a point per segment end, and per climb level");
                assert!(p.windows(2).all(|w| w[0].t_s < w[1].t_s));
                assert_eq!(p.last().unwrap().t_s, w.total_seconds());
                assert!(p.iter().all(|x| (0.0..=1.0).contains(&x.elevation)));
                let (lo, hi) =
                    p.iter().fold((1.0f32, 0.0f32), |(lo, hi), x| (lo.min(x.elevation), hi.max(x.elevation)));
                assert!(lo.abs() < 1e-6 && (hi - 1.0).abs() < 1e-6, "{style:?} {minutes}: {lo}..{hi}");
            }
        }
        let flat = profile(&Workout { segments: vec![seg(SegmentKind::WarmUp, 60, 3)], ..Workout::default() });
        assert!(flat.iter().all(|p| p.elevation == 0.5));
        assert!(profile(&Workout::default()).len() == 1);
    }

    #[test]
    fn the_marker_interpolates() {
        let p = [ProfilePoint { t_s: 0, elevation: 0.0 }, ProfilePoint { t_s: 100, elevation: 1.0 }];
        assert_eq!(elevation_at(&p, 25.0), 0.25);
        assert_eq!(elevation_at(&p, -5.0), 0.0);
        assert_eq!(elevation_at(&p, 500.0), 1.0);
        assert_eq!(elevation_at(&[], 3.0), 0.0);
    }

    #[test]
    fn hot_points_sit_at_segment_start_plus_at_s() {
        use crate::exercise::model::EffortStep;
        let step = |at_s, effort| EffortStep { at_s, effort: Effort(effort) };
        let w = Workout {
            segments: vec![
                seg(SegmentKind::WarmUp, 120, 3),
                Segment { steps: vec![step(100, 7), step(200, 8)], ..seg(SegmentKind::SeatedClimb, 300, 6) },
                Segment { steps: vec![step(60, 9)], ..seg(SegmentKind::StandingClimb, 120, 8) },
            ],
            ..Workout::default()
        };
        let points = hot_points(&w);
        let got: Vec<(u32, u8, u8, u8)> = points.iter().map(|p| (p.t_s, p.effort, p.level, p.count)).collect();
        assert_eq!(got, [(220, 7, 2, 3), (320, 8, 3, 3), (480, 9, 2, 2)]);
        assert!(hot_points(&Workout::default()).is_empty());
    }
}
