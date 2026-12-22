<script lang="ts">
  // Settings → Exercise: every option of homefi_core's `ExerciseSettings`, in plain words. The same JSON as
  // Android's (which adds the buzz on part changes); the core clamps whatever is sent.
  import {
    DEFAULT_EXERCISE_SETTINGS,
    EX_ANALYSIS_BUDGET,
    EX_CLIMB_STEPS,
    EX_COUNTDOWN_S,
    EX_CROSSFADE_S,
    EX_HISTORY,
    EX_MINUTES,
    EX_NOTICE_S,
    EX_PULSE_OFFSET_MS,
    EX_RIDER,
    EX_RESISTANCE_LEVELS,
    EX_TOLERANCE_RPM,
    EX_TV_DISPLAY_AUTO,
    EX_TV_PORT,
    PRESET_IDS,
    STYLE_INFO,
    exerciseApi,
    exerciseSettingsOf,
    type BigNumber,
    type ConsoleUnit,
    type CourseLook,
    type CourseRider,
    type ExerciseSettings,
    type MonitorView,
    type PresetId,
    type RiderLevel,
    type PulseStyle,
    type SourcesMode,
    type TvAudio,
  } from "../../../lib/exercise-api";
  import type { Settings } from "../../../lib/api";
  import { BIG_NUMBERS, RIDER_LEVELS, weightIn, weightText, weightToKg } from "../../../lib/rider";
  import { riderFtp } from "../../../lib/riderFtp.svelte";
  import { useSettings } from "../model.svelte";
  import ActionRow from "../ActionRow.svelte";
  import FieldRow from "../FieldRow.svelte";
  import SegmentedRow from "../SegmentedRow.svelte";
  import SettingRow from "../SettingRow.svelte";
  import BikeCalibration from "./BikeCalibration.svelte";
  import SettingsGroup from "../SettingsGroup.svelte";
  import SettingsIntro from "../SettingsIntro.svelte";
  import SliderRow from "../SliderRow.svelte";
  import SwitchRow from "../SwitchRow.svelte";
  import type { SegmentOption } from "../types";

  let { settings }: { settings: Settings } = $props();
  const m = useSettings();

  const e = $derived(exerciseSettingsOf(settings));
  const save = (patch: Partial<ExerciseSettings>) => m.save({ exercise: { ...e, ...patch } });

  const STYLES: SegmentOption<PresetId>[] = PRESET_IDS.map((id) => ({ id, label: STYLE_INFO[id].name, hint: STYLE_INFO[id].line }));
  const SOURCES: SegmentOption<SourcesMode>[] = [
    { id: "library_first", label: "Library first", hint: "Songs you own first, TIDAL fills the gaps" },
    { id: "tidal_first", label: "TIDAL first", hint: "TIDAL first, your library as the backup" },
    { id: "library_only", label: "Library only", hint: "Never uses TIDAL for the songs of a ride" },
  ];
  const PULSES: SegmentOption<PulseStyle>[] = [
    { id: "ring", label: "Ring", hint: "The ring swells and glows on every pedal stroke" },
    { id: "bar", label: "Bar", hint: "A bar sweeps under the number and flashes on the stroke" },
    { id: "flash", label: "Flash", hint: "The whole ring flashes softly (never faster than 3 a second)" },
  ];
  const LOOKS: SegmentOption<CourseLook>[] = [
    { id: "ribbon", label: "Ribbon", hint: "Warm summits over a cool foot; the zone is a thin line and a ribbon" },
    { id: "alpine", label: "Alpine", hint: "Calm slate ground with snow on the high ground" },
    { id: "stage", label: "Stage", hint: "A dark stage with the zone colour washing down from the ridge" },
  ];
  const RIDERS: SegmentOption<CourseRider>[] = [
    { id: "homefito", label: "HomeFito", hint: "HomeFito pedals the mountain, and puffs on the hard parts" },
    { id: "bike", label: "Bike", hint: "A small bike silhouette rides the mountain" },
    { id: "dot", label: "Dot", hint: "Only the position dot" },
  ];
  const CONSOLES: SegmentOption<ConsoleUnit>[] = [
    { id: "rpm", label: "RPM", hint: "Your bike console shows how fast you pedal (turns per minute)" },
    { id: "kph", label: "km/h", hint: "Your console shows the speed in kilometres an hour" },
    { id: "mph", label: "mph", hint: "Your console shows the speed in miles an hour" },
    { id: "none", label: "Nothing", hint: "Targets show in RPM" },
  ];
  const STEPS: SegmentOption<string>[] = [
    { id: String(EX_CLIMB_STEPS.off), label: "Off", hint: "A climb keeps one resistance" },
    ...EX_CLIMB_STEPS.options.map((n) => ({ id: String(n), label: String(n), hint: `${n} levels of resistance in each climb` })),
  ];
  const AUDIO: SegmentOption<TvAudio>[] = [
    { id: "tv", label: "On the TV", hint: "The TV plays the music too (HomeFi for Android TV)" },
    { id: "phone", label: "Here", hint: "Pictures only on the TV; the music stays on this computer" },
  ];

  const LEVELS: SegmentOption<RiderLevel>[] = RIDER_LEVELS.map((l) => ({ id: l.id, label: l.label, hint: l.hint }));
  const BIGS: SegmentOption<BigNumber>[] = BIG_NUMBERS.map((b) => ({ id: b.id, label: b.label, hint: b.hint }));

  // the rider: the level and the weight set the watts of every part; FTP is optional (0 = estimated)
  const rider = $derived(e.rider);
  const saveRider = (patch: Partial<ExerciseSettings["rider"]>) => save({ rider: { ...rider, ...patch }, rider_asked: true });
  const ftp = riderFtp(() => rider);
  const miles = $derived(e.bike.console === "mph");
  const weightUnit = $derived(miles ? "lb" : "kg");
  const weightField = $derived(weightIn(rider.weight_kg, miles));
  const saveWeight = (value: string) => {
    const n = Number(value);
    if (Number.isFinite(n) && n > 0) saveRider({ weight_kg: Math.min(EX_RIDER.weight.max, Math.max(EX_RIDER.weight.min, weightToKg(n, miles))) });
  };
  const saveFtp = (value: string) => {
    const n = Math.round(Number(value));
    // empty or 0 goes back to the estimate; the core also drops what is out of range
    saveRider({ ftp_w: value.trim() === "" || !Number.isFinite(n) || n <= 0 ? 0 : Math.min(EX_RIDER.ftp.max, Math.max(EX_RIDER.ftp.min, n)) });
  };

  const seconds = (n: number) => `${n} s`;
  const lyricsOffset = $derived(settings.room.lyrics_offset_ms ?? 0);
  const offsetLabel = (n: number) => (n === 0 ? "0 ms" : `${n > 0 ? "+" : "−"}${Math.abs(n)} ms`);

  let monitors = $state.raw<MonitorView[]>([]);
  $effect(() => {
    exerciseApi.monitors().then((list) => (monitors = list)).catch(() => {});
  });

  // the bike: what the console shows, how many positions the knob has, and the speed calibration
  const bike = $derived(e.bike);
  const saveBike = (patch: Partial<ExerciseSettings["bike"]>) => save({ bike: { ...bike, ...patch } });
  const canCalibrate = $derived(bike.console === "kph" || bike.console === "mph");
  let calibrating = $state(false);
  const factorText = (f: number) => `1 turn per minute ≈ ${(bike.console === "mph" ? f / 1.609344 : f).toFixed(2)} ${bike.console === "mph" ? "mph" : "km/h"}`;

  const port = (value: string) => {
    const n = Math.round(Number(value));
    if (Number.isFinite(n)) save({ tv_port: Math.min(EX_TV_PORT.max, Math.max(EX_TV_PORT.min, n)) });
  };
</script>

<SettingsIntro>Rides for an exercise bike: HomeFi builds a course, picks songs whose beat fits each part and cues the changes. It gives a pace and an effort to follow, not a medical measurement.</SettingsIntro>

<SettingsGroup title="Ride">
  <SwitchRow label="Exercise in the sidebar" hint="The button that opens Exercise. While a ride is on it stays." checked={e.show_entry} onchange={(show_entry) => save({ show_entry })} />
  <SegmentedRow label="Default style" hint="What the setup starts with." options={STYLES} value={e.default_preset} onchange={(default_preset) => save({ default_preset })} />
  <SliderRow label="Default length" hint="What the setup starts with." min={EX_MINUTES.min} max={EX_MINUTES.max} step={EX_MINUTES.step} value={e.ride_minutes} format={(n) => `${n} min`} onchange={(ride_minutes) => save({ ride_minutes })} />
</SettingsGroup>

<SettingsGroup title="Rider" description="Every part of a ride asks for watts to hold: you choose the resistance on your bike that gets you there. Your level and weight set how many.">
  <SegmentedRow label="Level" options={LEVELS} value={rider.level} onchange={(level) => saveRider({ level })} />
  <FieldRow label="Weight ({weightUnit})" hint={`${weightText(rider.weight_kg, miles)}. The unit follows your console: pounds for mph.`} type="number" inputmode="numeric" min={weightIn(EX_RIDER.weight.min, miles)} max={weightIn(EX_RIDER.weight.max, miles)} width="110px" mono value={weightField} onchange={saveWeight} />
  <FieldRow label="Power at threshold (FTP)" hint={rider.ftp_w > 0 ? "Your own number. Empty it to go back to the estimate." : `Optional, in watts. Estimated ≈ ${ftp.w} W from your level and weight.`} type="number" inputmode="numeric" min={EX_RIDER.ftp.min} max={EX_RIDER.ftp.max} width="110px" mono placeholder={ftp.w > 0 ? String(ftp.w) : ""} value={rider.ftp_w > 0 ? rider.ftp_w : ""} onchange={saveFtp} />
</SettingsGroup>

<SettingsGroup title="My bike" description="For consoles that show speed or RPM. Targets stay in watts; this only changes the cadence and the knob hint.">
  <SegmentedRow label="The console shows" options={CONSOLES} value={bike.console} onchange={(console) => saveBike({ console })} />
  <SliderRow label="Resistance levels" hint="How many positions your knob has. 0 if you don't know: effort shows as 1 to 10 only." min={EX_RESISTANCE_LEVELS.min} max={EX_RESISTANCE_LEVELS.max} step={1} value={bike.resistance_levels} format={(n) => (n === 0 ? "Don't know" : `${n} levels`)} onchange={(resistance_levels) => saveBike({ resistance_levels })} />
  <ActionRow label="Match my console’s speed" hint={!canCalibrate ? "Choose km/h or mph above first." : bike.kph_per_rpm > 0 ? `Set up: ${factorText(bike.kph_per_rpm)}.` : "Not set up yet: targets show in RPM."} disabled={!canCalibrate}>
    <button class="btn tonal" type="button" disabled={!canCalibrate || calibrating} onclick={() => (calibrating = true)}>Set up…</button>
    <button class="btn tonal" type="button" disabled={bike.kph_per_rpm <= 0} onclick={() => saveBike({ kph_per_rpm: 0 })}>Clear</button>
  </ActionRow>
  {#if calibrating && canCalibrate}
    <BikeCalibration console={bike.console} volume={e.cue_volume} onsave={(kph_per_rpm) => ((calibrating = false), saveBike({ kph_per_rpm }))} onclose={() => (calibrating = false)} />
  {/if}
</SettingsGroup>

<SettingsGroup title="Saved rides" description="Every ride HomeFi builds is saved by itself, so you can ride it again without the AI. They are in Exercise → My rides.">
  <SliderRow label="Automatic rides to keep" hint="When there are more, the oldest automatic ones go. Rides you keep, star or import are never removed." min={EX_HISTORY.min} max={EX_HISTORY.max} step={EX_HISTORY.step} value={e.ride_history_max} format={(n) => `${n} rides`} onchange={(ride_history_max) => save({ ride_history_max })} />
  <SwitchRow label="Download each new ride's songs automatically" hint="So you can ride it with no internet. Songs you already have are not downloaded again." checked={e.auto_download_rides} onchange={(auto_download_rides) => save({ auto_download_rides })} />
</SettingsGroup>

<SettingsGroup title="Climbs and songs">
  <SegmentedRow label="Resistance steps on climbs" hint="Each climb asks for one more turn of resistance two or three times, like a class: the map marks the spots and a sound says when." options={STEPS} value={String(e.climb_steps)} onchange={(n) => save({ climb_steps: Number(n) })} />
  <SwitchRow label="Change a song during the ride" hint="A tap on the song puts another that fits the part's pace." checked={e.ride_swap} onchange={(ride_swap) => save({ ride_swap })} />
  <SwitchRow label="Ask the AI for the replacement" hint="When nothing already found fits, the AI proposes one (uses your AI key); off, only TIDAL and the library are searched." checked={e.swap_uses_ai} disabled={!e.ride_swap} onchange={(swap_uses_ai) => save({ swap_uses_ai })} />
</SettingsGroup>

<SettingsGroup title="Music" description="How songs are matched to the beat of each part.">
  <SegmentedRow label="Pick songs from" options={SOURCES} value={e.sources} onchange={(sources) => save({ sources })} />
  <SliderRow label="How close the beat must be" hint="How far a song's tempo may be from the pace you are asked to keep." min={EX_TOLERANCE_RPM.min} max={EX_TOLERANCE_RPM.max} step={1} value={e.cadence_tolerance_rpm} format={(n) => `${n} RPM`} onchange={(cadence_tolerance_rpm) => save({ cadence_tolerance_rpm })} />
  <SwitchRow label="Allow fast songs at half pace" hint="A fast song (120 to 180 BPM) can match a slower pace: you pedal once every two beats." checked={e.allow_half_time} onchange={(allow_half_time) => save({ allow_half_time })} />
  <SwitchRow label="Allow slow songs at double pace" hint="A very slow song can match a faster pace: you pedal twice a beat." checked={e.allow_double_time} onchange={(allow_double_time) => save({ allow_double_time })} />
  <SwitchRow label="Allow explicit songs" checked={e.allow_explicit} onchange={(allow_explicit) => save({ allow_explicit })} />
  <SliderRow label="Songs to check the beat of" hint="How many songs HomeFi may listen to per ride when it does not know their tempo. Off skips the check." min={EX_ANALYSIS_BUDGET.min} max={EX_ANALYSIS_BUDGET.max} step={1} value={e.analysis_budget} format={(n) => (n === 0 ? "Off" : `${n} songs`)} onchange={(analysis_budget) => save({ analysis_budget })} />
</SettingsGroup>

<SettingsGroup title="Cues and beat">
  <SwitchRow label="Sounds for changes" hint="A short sound when the part changes, you stand up or sit down, a sprint starts or ends." checked={e.audible_cues} onchange={(audible_cues) => save({ audible_cues })} />
  <SliderRow label="Cue volume" min={0} max={100} step={5} value={Math.round(e.cue_volume * 100)} format={(n) => `${n} %`} disabled={!e.audible_cues} onchange={(n) => save({ cue_volume: n / 100 })} />
  <SliderRow label="Crossfade between the ride's songs" hint="How long the next song fades in when a part ends. 0 keeps the cut." min={EX_CROSSFADE_S.min} max={EX_CROSSFADE_S.max} step={EX_CROSSFADE_S.step} value={e.crossfade_seconds} format={(n) => (n === 0 ? "Off" : `${n} s`)} onchange={(crossfade_seconds) => save({ crossfade_seconds })} />
  <SliderRow label="Countdown before a change" hint="3-2-1 over the ring. 0 turns it off." min={EX_COUNTDOWN_S.min} max={EX_COUNTDOWN_S.max} step={1} value={e.countdown_seconds} format={seconds} onchange={(countdown_seconds) => save({ countdown_seconds })} />
  <SliderRow label="Next-part notice" hint="How long before a change the Next card fills in." min={EX_NOTICE_S.min} max={EX_NOTICE_S.max} step={1} value={e.segment_notice_seconds} format={seconds} onchange={(segment_notice_seconds) => save({ segment_notice_seconds })} />
  <SwitchRow label="Click on the beat" hint="A soft click on every pedal stroke, for when you can't look at the screen." checked={e.metronome_click} onchange={(metronome_click) => save({ metronome_click })} />
  <SegmentedRow label="Beat pulse" hint="How the beat shows inside the ring." options={PULSES} value={e.pulse_style} onchange={(pulse_style) => save({ pulse_style })} />
  <SliderRow label="Pulse timing" hint="Moves the pulse earlier or later, to match a Bluetooth speaker's delay." min={EX_PULSE_OFFSET_MS.min} max={EX_PULSE_OFFSET_MS.max} step={EX_PULSE_OFFSET_MS.step} value={e.pulse_offset_ms} format={offsetLabel} onchange={(pulse_offset_ms) => save({ pulse_offset_ms })} />
  <ActionRow label="Match my lyrics timing" hint={`Uses the timing you set for synced lyrics (${offsetLabel(lyricsOffset)}).`}>
    <button class="btn tonal" type="button" disabled={e.pulse_offset_ms === Math.max(EX_PULSE_OFFSET_MS.min, Math.min(EX_PULSE_OFFSET_MS.max, lyricsOffset))} onclick={() => save({ pulse_offset_ms: Math.max(EX_PULSE_OFFSET_MS.min, Math.min(EX_PULSE_OFFSET_MS.max, lyricsOffset)) })}>Match</button>
  </ActionRow>
</SettingsGroup>

<SettingsGroup title="Course" description="The mountain that shows the ride: setup, preview, the ride itself, the summary and the TV.">
  <SegmentedRow label="Course look" options={LOOKS} value={e.course_look} onchange={(course_look) => save({ course_look })} />
  <SegmentedRow label="Rider on the map" options={RIDERS} value={e.course_rider} onchange={(course_rider) => save({ course_rider })} />
  <SwitchRow label="Summit times" hint="Marks the tallest summits with the time you reach them." checked={e.course_summits} onchange={(course_summits) => save({ course_summits })} />
</SettingsGroup>

<SettingsGroup title="Ride screen">
  <SegmentedRow label="Big number on the ride" hint="What the ring shows big. Watts keeps the cadence underneath." options={BIGS} value={e.ride_big_number} onchange={(ride_big_number) => save({ ride_big_number })} />
  <SwitchRow label="Course speed on the map" hint="The speed and the grade the watts give on the course, over the mountain. Follows your console: mph or km/h." checked={e.show_course_speed} onchange={(show_course_speed) => save({ show_course_speed })} />
</SettingsGroup>

<SettingsGroup title="Screen">
  <SwitchRow label="Karaoke in the ride" hint="The song's lyrics, filling as they are sung, where the mountain goes. The mic on the map switches during the ride." checked={e.ride_karaoke} onchange={(ride_karaoke) => save({ ride_karaoke })} />
  <SwitchRow label="Ride in fullscreen" hint="The ride fills the whole screen when it starts. F or the button on the ride switches it." checked={e.ride_fullscreen} onchange={(ride_fullscreen) => save({ ride_fullscreen })} />
  <SwitchRow label="Messages in the ride" hint="A big 3-2-1 before each sprint, on the beeps; cheers and the last seconds while you sprint; a goodbye at the end." checked={e.ride_callouts} onchange={(ride_callouts) => save({ ride_callouts })} />
  <SwitchRow label="Always dark during a ride" hint="The ride screen stays dark whatever look you chose." checked={e.ride_always_dark} onchange={(ride_always_dark) => save({ ride_always_dark })} />
  <SwitchRow label="Keep the screen on" hint="The screen will not dim or sleep during a ride." checked={e.keep_screen_on} onchange={(keep_screen_on) => save({ keep_screen_on })} />
</SettingsGroup>

<SettingsGroup title="TV" description="Show the ride on a TV: a window on another screen, or a link for a TV's web browser.">
  <SwitchRow label="TV" hint="Show every ride on the TV." checked={e.tv_enabled} onchange={(tv_enabled) => save({ tv_enabled })} />
  <SegmentedRow label="Music plays" options={AUDIO} value={e.tv_audio} onchange={(tv_audio) => save({ tv_audio })} />
  <SettingRow label="TV window on" hint="The screen the TV window opens on." labelFor>
    {#snippet children(ids)}
      <select id={ids.control} value={e.tv_window_display} onchange={(ev) => save({ tv_window_display: ev.currentTarget.value })}>
        <option value={EX_TV_DISPLAY_AUTO}>The second display</option>
        {#each monitors as mon}<option value={mon.name ?? ""}>{mon.name ?? "Display"} · {mon.width} × {mon.height}{mon.primary ? " (main)" : ""}</option>{/each}
        {#if e.tv_window_display !== EX_TV_DISPLAY_AUTO && !monitors.some((mon) => mon.name === e.tv_window_display)}<option value={e.tv_window_display}>{e.tv_window_display}</option>{/if}
      </select>
    {/snippet}
  </SettingRow>
  <SwitchRow label="TV window fullscreen" checked={e.tv_window_fullscreen} onchange={(tv_window_fullscreen) => save({ tv_window_fullscreen })} />
  <SwitchRow label="Lyrics on the TV" hint="Shows the song's lyrics on the TV, line by line, when they are available. The timing is the one you set for the listening room’s lyrics." checked={e.tv_lyrics} onchange={(tv_lyrics) => save({ tv_lyrics })} />
  <FieldRow label="TV connection number" hint="Only change this if the TV can’t open the page. Takes effect the next time the TV page starts." type="number" inputmode="numeric" min={EX_TV_PORT.min} max={EX_TV_PORT.max} width="110px" mono value={e.tv_port} onchange={port} />
</SettingsGroup>

<SettingsGroup title="Health">
  <ActionRow label="Health notice" hint={e.health_notice_seen ? "You accepted it. It can be shown again before your next ride." : "It will be shown before your first ride."}>
    <button class="btn tonal" type="button" disabled={!e.health_notice_seen} onclick={() => save({ health_notice_seen: false })}>Show it again</button>
  </ActionRow>
  <ActionRow label="Back to the defaults" hint="Every Exercise option as HomeFi ships it (the health notice stays accepted).">
    <button class="btn tonal" type="button" onclick={() => save({ ...DEFAULT_EXERCISE_SETTINGS, health_notice_seen: e.health_notice_seen, rider_asked: e.rider_asked })}>Reset Exercise settings</button>
  </ActionRow>
</SettingsGroup>

<style>
  select {
    min-height: 36px;
    max-width: 100%;
  }
</style>
