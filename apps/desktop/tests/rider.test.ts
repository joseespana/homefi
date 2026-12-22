import assert from "node:assert/strict";
import { test } from "node:test";
import { courseText, gradeText, kgToLb, lbToKg, levelName, riderChip, speedText, wattsRange, wattsText, weightIn, weightText, weightToKg } from "../src/lib/rider.ts";
import { DEFAULT_EXERCISE_SETTINGS, exerciseSettingsOf } from "../src/lib/exercise-api.ts";

test("weights convert like the core: whole pounds, kilograms to one decimal", () => {
  assert.equal(kgToLb(75), 165);
  assert.equal(lbToKg(165), 74.8);
  assert.equal(weightText(75, false), "75 kg");
  assert.equal(weightText(75, true), "165 lb");
  assert.equal(weightIn(75, true), 165);
  assert.equal(weightToKg(165, true), 74.8);
  assert.equal(weightToKg(80, false), 80);
});

test("watts, speed and grade read in plain words", () => {
  assert.equal(wattsText(149.6), "≈ 150 W");
  assert.equal(wattsRange({ watts: 150, min_w: 140, max_w: 160 }), "140 to 160 W");
  assert.equal(wattsRange({ watts: 150, min_w: 150, max_w: 150 }), "150 W");
  assert.equal(speedText(30.1, false), "30 km/h");
  assert.equal(speedText(30.1, true), "19 mph");
  assert.equal(gradeText(5), "5 %");
  assert.equal(gradeText(-3), "−3 %");
  assert.equal(courseText({ speed_kph: 13.9, grade_pct: 6 }, false), "14 km/h · 6 %");
});

test("the rider chip says level, weight and FTP", () => {
  assert.equal(riderChip({ weight_kg: 75, level: "medium", ftp_w: 0 }, 188, false), "Medium · 75 kg · FTP ≈ 188 W");
  assert.equal(riderChip({ weight_kg: 75, level: "advanced", ftp_w: 0 }, 262, true), "Advanced · 165 lb · FTP ≈ 262 W");
  assert.equal(levelName("beginner"), "Beginner");
});

test("an old settings file gets the rider defaults and no beginner mode", () => {
  const old = { exercise: { ride_minutes: 45, rider: { level: "medium" } } } as never;
  const s = exerciseSettingsOf(old);
  assert.deepEqual(s.rider, { weight_kg: 75, level: "medium", ftp_w: 0 });
  assert.equal(s.ride_big_number, "watts");
  assert.equal(s.show_course_speed, true);
  assert.equal(s.rider_asked, false);
  assert.equal("beginner_mode" in s, false);
  assert.equal(DEFAULT_EXERCISE_SETTINGS.rider.level, "beginner");
});
