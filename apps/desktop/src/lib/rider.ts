// The rider and the numbers a ride asks of them (watts, course speed), in plain words. Pure: the
// physics and the zones live in homefi_core::exercise::power; this file only formats and converts units.
import type { BigNumber, CourseView, PowerTarget, RiderLevel, RiderProfile } from "./exercise-api";

export const RIDER_LEVELS: readonly { id: RiderLevel; label: string; hint: string }[] = [
  { id: "beginner", label: "Beginner", hint: "New to exercise bikes, or coming back after a break" },
  { id: "medium", label: "Medium", hint: "You ride a few times a week" },
  { id: "advanced", label: "Advanced", hint: "You train hard and often" },
];
export const levelName = (level: RiderLevel) => RIDER_LEVELS.find((l) => l.id === level)?.label ?? "Beginner";

export const BIG_NUMBERS: readonly { id: BigNumber; label: string; hint: string }[] = [
  { id: "watts", label: "Watts", hint: "The power to hold, with its range; the cadence goes underneath" },
  { id: "cadence", label: "Cadence", hint: "How fast to pedal (or the speed your console shows)" },
];

/** Same constant and rounding as homefi_core::exercise::power::{kg_to_lb, lb_to_kg}. */
const LB_PER_KG = 2.204_623;
export const kgToLb = (kg: number) => Math.round(kg * LB_PER_KG);
export const lbToKg = (lb: number) => Math.round((lb / LB_PER_KG) * 10) / 10;
const KPH_PER_MPH = 1.609_344;

/** "75 kg", or "165 lb" for a console in mph. */
export const weightText = (kg: number, miles: boolean) => (miles ? `${kgToLb(kg)} lb` : `${Math.round(kg)} kg`);
/** The weight in the unit the rider types it in. */
export const weightIn = (kg: number, miles: boolean) => (miles ? kgToLb(kg) : Math.round(kg));
/** What a typed weight is, in kg. */
export const weightToKg = (value: number, miles: boolean) => (miles ? lbToKg(value) : value);

/** "≈ 150 W" */
export const wattsText = (watts: number) => `≈ ${Math.round(watts)} W`;
/** "140 to 160 W" (one number when the range is a point). */
export const wattsRange = (p: Pick<PowerTarget, "watts" | "min_w" | "max_w">) => (p.min_w === p.max_w ? `${p.watts} W` : `${p.min_w} to ${p.max_w} W`);
/** "31 km/h" or "19 mph". */
export const speedText = (kph: number, miles: boolean) => (miles ? `${Math.round(kph / KPH_PER_MPH)} mph` : `${Math.round(kph)} km/h`);
/** "5 %" or "-3 %": the grade of the course, one decimal only when it is not whole. */
export const gradeText = (pct: number) => `${Number.isInteger(pct) ? pct : pct.toFixed(1)} %`.replace("-", "−");
/** The pill on the map: "31 km/h · 5 %". */
export const courseText = (c: Pick<CourseView, "speed_kph" | "grade_pct">, miles: boolean) => `${speedText(c.speed_kph, miles)} · ${gradeText(c.grade_pct)}`;
/** "Medium · 75 kg · FTP ≈ 188 W": the chip on the setup. */
export const riderChip = (r: RiderProfile, ftp: number, miles: boolean) => `${levelName(r.level)} · ${weightText(r.weight_kg, miles)} · FTP ≈ ${ftp} W`;
