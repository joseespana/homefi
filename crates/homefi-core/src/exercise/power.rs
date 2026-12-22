//! Power, grade and speed: the numbers behind "hold about 150 W". A rider's level and weight give an FTP; an
//! effort 1..=10 is a zone of it; a part's kind and effort give a grade; the physics (rolling and air
//! resistance, gravity) turn watts and grade into the speed of the virtual course. Pure and deterministic: it is
//! a guide for a bike with no power meter, never a measurement. Design: `docs/EXERCISE_PLAN.md`.

use serde::{Deserialize, Serialize};

use super::model::{SegmentKind, MAX_EFFORT, MIN_EFFORT};

/// Constants of the model (SI units, named with them).
pub const GRAVITY_M_S2: f64 = 9.81;
/// Rolling resistance coefficient (Crr).
pub const ROLLING_RESISTANCE: f64 = 0.005;
pub const AIR_DENSITY_KG_M3: f64 = 1.225;
/// Drag area (CdA).
pub const DRAG_AREA_M2: f64 = 0.32;
/// Added to the rider's weight.
pub const BIKE_KG: f32 = 10.0;
/// Bisection range for the speed.
const SOLVE_MAX_M_S: f64 = 30.0;
/// Fixed number of steps: always terminates, and 30 / 2^40 m/s is far below a millimetre per second.
const SOLVE_STEPS: u32 = 40;
/// A spin class never free-falls.
pub const MAX_DESCENT_KPH: f32 = 55.0;
/// The shown speed follows the target speed with this time constant (first-order lag).
pub const SPEED_INERTIA_S: f32 = 4.0;
pub const MIN_WEIGHT_KG: f32 = 30.0;
pub const MAX_WEIGHT_KG: f32 = 200.0;
pub const DEFAULT_WEIGHT_KG: f32 = 75.0;
/// An FTP override outside this range reads as 0 = "estimate it".
pub const MIN_FTP_W: u16 = 50;
pub const MAX_FTP_W: u16 = 600;
/// % of FTP per effort 1..=10: class zones (recovery, endurance, tempo, threshold, VO2, sprint).
pub const ZONE_PCT_FTP: [u8; 10] = [35, 45, 55, 65, 80, 92, 105, 120, 140, 175];
/// The range around the target ("140-160 W"): +-8 %, rounded to 5 W.
const RANGE_PCT: f32 = 8.0;
const ROUND_W: f32 = 5.0;
/// A sprint block's rest phase is pedaled at this effort (the model has no rest effort; one rule, here).
pub const SPRINT_REST_EFFORT: u8 = 3;
const KPH_PER_M_S: f64 = 3.6;
const PCT: f32 = 100.0;
/// Pounds per kilogram, for apps that enter the weight in lb when the console reads mph.
pub const LB_PER_KG: f32 = 2.204_623;

/// How strong the rider is, as a starting point for the FTP.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize, Default)]
#[serde(rename_all = "snake_case")]
pub enum RiderLevel {
    Medium,
    Advanced,
    #[default]
    #[serde(other)]
    Beginner,
}

impl RiderLevel {
    pub const ALL: [RiderLevel; 3] = [Self::Beginner, Self::Medium, Self::Advanced];

    /// FTP per kg when there is no override: 1.75 / 2.5 / 3.5 W/kg.
    pub fn ftp_w_per_kg(self) -> f32 {
        match self {
            Self::Beginner => 1.75,
            Self::Medium => 2.5,
            Self::Advanced => 3.5,
        }
    }
}

/// The rider, for the watts a ride asks of them.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
#[serde(default)]
pub struct RiderProfile {
    /// 30..=200 kg (apps may show pounds).
    pub weight_kg: f32,
    pub level: RiderLevel,
    /// Power at threshold; 0 = estimated from level and weight.
    pub ftp_w: u16,
}

impl Default for RiderProfile {
    fn default() -> Self {
        Self { weight_kg: DEFAULT_WEIGHT_KG, level: RiderLevel::Beginner, ftp_w: 0 }
    }
}

impl RiderProfile {
    /// A weight outside 30..=200 (or NaN) becomes 75; an FTP override outside 50..=600 becomes 0 (estimate).
    pub fn clamped(self) -> Self {
        let weight_kg = if self.weight_kg.is_finite() && (MIN_WEIGHT_KG..=MAX_WEIGHT_KG).contains(&self.weight_kg) {
            self.weight_kg
        } else {
            DEFAULT_WEIGHT_KG
        };
        let ftp_w = if (MIN_FTP_W..=MAX_FTP_W).contains(&self.ftp_w) { self.ftp_w } else { 0 };
        Self { weight_kg, ftp_w, ..self }
    }

    /// The override, or weight x the level's W/kg.
    pub fn ftp_w(&self) -> u16 {
        let me = self.clamped();
        if me.ftp_w > 0 {
            me.ftp_w
        } else {
            (me.weight_kg * me.level.ftp_w_per_kg()).round() as u16
        }
    }

    /// Rider and bike, for the physics.
    pub fn mass_kg(&self) -> f32 {
        self.clamped().weight_kg + BIKE_KG
    }
}

/// Pounds for a weight in kg, rounded to a whole pound (what an app shows when the console reads mph).
pub fn kg_to_lb(kg: f32) -> u16 {
    (kg * LB_PER_KG).round() as u16
}

/// Kilograms for a weight in pounds, to one decimal.
pub fn lb_to_kg(lb: f32) -> f32 {
    (lb / LB_PER_KG * 10.0).round() / 10.0
}

/// The power asked for an effort: the center, the range shown around it and the zone.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(default)]
pub struct PowerTarget {
    pub watts: u16,
    pub min_w: u16,
    pub max_w: u16,
    pub pct_ftp: u8,
}

fn round_to_step(watts: f32) -> u16 {
    ((watts / ROUND_W).round() * ROUND_W) as u16
}

/// The power of `effort` (1..=10, pulled in) for `rider`.
pub fn target(rider: &RiderProfile, effort: u8) -> PowerTarget {
    let pct = ZONE_PCT_FTP[usize::from(effort.clamp(MIN_EFFORT, MAX_EFFORT) - 1)];
    let watts = (f32::from(rider.ftp_w()) * f32::from(pct) / PCT).round();
    PowerTarget {
        watts: watts as u16,
        min_w: round_to_step(watts * (1.0 - RANGE_PCT / PCT)),
        max_w: round_to_step(watts * (1.0 + RANGE_PCT / PCT)),
        pct_ftp: pct,
    }
}

/// The slope of a part in %, from its kind and effort: the one source for the mountain and the physics.
pub fn grade_pct(kind: SegmentKind, effort: u8) -> f32 {
    let effort = i16::from(effort.clamp(MIN_EFFORT, MAX_EFFORT));
    let grade = match kind {
        SegmentKind::WarmUp | SegmentKind::SeatedFlat | SegmentKind::Sprint => 0,
        SegmentKind::SeatedClimb => (effort - 2).clamp(3, 8),
        SegmentKind::StandingClimb => (effort - 1).clamp(4, 8),
        SegmentKind::Jumps => (effort - 3).clamp(2, 4),
        SegmentKind::Recovery | SegmentKind::CoolDown => -(6 - effort).clamp(3, 6),
    };
    f32::from(grade as i8)
}

/// Watts to hold `speed_m_s` on `grade` (a fraction, 0.06 = 6 %) with `mass_kg`.
pub fn power_w(speed_m_s: f64, mass_kg: f64, grade: f64) -> f64 {
    let slope_n = mass_kg * GRAVITY_M_S2 * (grade + ROLLING_RESISTANCE);
    let drag_n = 0.5 * AIR_DENSITY_KG_M3 * DRAG_AREA_M2 * speed_m_s * speed_m_s;
    speed_m_s * (slope_n + drag_n)
}

/// The speed (km/h) that `power_w` watts hold on `grade_pct` (%), by bisection, at most [`MAX_DESCENT_KPH`].
/// Without power on a descent it is the coasting speed; a bad input reads as 0.
pub fn speed_kph(power_w_in: f32, mass_kg: f32, grade_pct: f32) -> f32 {
    if !(power_w_in.is_finite() && mass_kg.is_finite() && grade_pct.is_finite()) || mass_kg <= 0.0 {
        return 0.0;
    }
    let (watts, mass, grade) = (f64::from(power_w_in.max(0.0)), f64::from(mass_kg), f64::from(grade_pct) / 100.0);
    // on a descent the gravity pulls: below the coasting speed the power would be negative, so start there
    let slope_n = mass * GRAVITY_M_S2 * (grade + ROLLING_RESISTANCE);
    let drag_per_v2 = 0.5 * AIR_DENSITY_KG_M3 * DRAG_AREA_M2;
    let mut low = if slope_n < 0.0 { (-slope_n / drag_per_v2).sqrt().min(SOLVE_MAX_M_S) } else { 0.0 };
    let mut high = SOLVE_MAX_M_S;
    for _ in 0..SOLVE_STEPS {
        let mid = (low + high) / 2.0;
        if power_w(mid, mass, grade) < watts {
            low = mid;
        } else {
            high = mid;
        }
    }
    (((low + high) / 2.0 * KPH_PER_M_S) as f32).min(MAX_DESCENT_KPH)
}

#[cfg(test)]
mod tests {
    use super::*;

    const MEDIUM: RiderProfile = RiderProfile { weight_kg: 75.0, level: RiderLevel::Medium, ftp_w: 0 };

    fn kph(watts: f32, grade: f32) -> f32 {
        speed_kph(watts, 85.0, grade)
    }

    #[test]
    fn the_check_values_hold() {
        for (watts, grade, expected) in [(150.0, 0.0, 30.1), (220.0, 6.0, 13.9), (50.0, -5.0, 52.1), (0.0, -5.0, 49.8)]
        {
            let got = kph(watts, grade);
            assert!((got - expected).abs() < 0.1, "{watts} W {grade} %: {got} vs {expected}");
        }
        assert!(kph(0.0, 0.0).abs() < 0.1);
        assert_eq!(speed_kph(100.0, 85.0, f32::NAN), 0.0);
        assert_eq!(speed_kph(f32::NAN, 85.0, 0.0), 0.0);
    }

    #[test]
    fn descents_are_capped() {
        assert_eq!(kph(0.0, -20.0), MAX_DESCENT_KPH);
        assert_eq!(kph(400.0, -10.0), MAX_DESCENT_KPH);
    }

    #[test]
    fn zones_rise_with_effort_and_scale_with_level() {
        assert_eq!(target(&MEDIUM, 5).watts, 150);
        assert_eq!(target(&RiderProfile { level: RiderLevel::Beginner, ..MEDIUM }, 5).watts, 105);
        assert_eq!(target(&RiderProfile { level: RiderLevel::Advanced, ..MEDIUM }, 5).watts, 210);
        assert_eq!(target(&RiderProfile { ftp_w: 300, ..MEDIUM }, 5).watts, 240);
        let t = target(&MEDIUM, 5);
        assert_eq!((t.min_w, t.max_w, t.pct_ftp), (140, 160, 80));
        let watts: Vec<u16> = (1..=10).map(|e| target(&MEDIUM, e).watts).collect();
        assert!(watts.windows(2).all(|w| w[0] < w[1]), "{watts:?}");
        assert_eq!(target(&MEDIUM, 0), target(&MEDIUM, 1), "an out-of-range effort is pulled in");
        assert_eq!(target(&MEDIUM, 99), target(&MEDIUM, 10));
        assert_eq!(MEDIUM.ftp_w(), 188);
        assert_eq!(MEDIUM.mass_kg(), 85.0);
    }

    #[test]
    fn grades_follow_the_table() {
        use SegmentKind::*;
        assert_eq!([WarmUp, SeatedFlat, Sprint].map(|k| grade_pct(k, 9)), [0.0; 3]);
        assert_eq!([6, 7, 8].map(|e| grade_pct(SeatedClimb, e)), [4.0, 5.0, 6.0]);
        assert_eq!((grade_pct(SeatedClimb, 1), grade_pct(SeatedClimb, 10)), (3.0, 8.0));
        assert_eq!((grade_pct(StandingClimb, 7), grade_pct(StandingClimb, 2)), (6.0, 4.0));
        assert_eq!((grade_pct(Jumps, 6), grade_pct(Jumps, 10), grade_pct(Jumps, 1)), (3.0, 4.0, 2.0));
        assert_eq!((grade_pct(Recovery, 3), grade_pct(CoolDown, 2), grade_pct(Recovery, 9)), (-3.0, -4.0, -3.0));
        assert_eq!(grade_pct(CoolDown, 1), -5.0);
    }

    #[test]
    fn rider_clamps() {
        let wild = RiderProfile { weight_kg: f32::NAN, level: RiderLevel::Medium, ftp_w: 20 }.clamped();
        assert_eq!((wild.weight_kg, wild.ftp_w), (75.0, 0));
        assert_eq!(RiderProfile { ftp_w: 900, ..MEDIUM }.clamped().ftp_w, 0);
        assert_eq!(RiderProfile { weight_kg: 5.0, ..MEDIUM }.clamped().weight_kg, 75.0);
        assert_eq!(RiderProfile { weight_kg: 90.0, ftp_w: 250, ..MEDIUM }.clamped().ftp_w, 250);
        assert_eq!(RiderProfile::default().level, RiderLevel::Beginner);
    }

    #[test]
    fn rider_json_is_lenient_and_pounds_round_trip() {
        let r: RiderProfile = serde_json::from_str(r#"{"level":"wizard","weight_kg":80,"future":1}"#).unwrap();
        assert_eq!((r.level, r.weight_kg, r.ftp_w), (RiderLevel::Beginner, 80.0, 0));
        assert_eq!(serde_json::from_str::<RiderProfile>("{}").unwrap(), RiderProfile::default());
        assert_eq!(kg_to_lb(75.0), 165);
        assert_eq!(lb_to_kg(165.0), 74.8);
    }
}
