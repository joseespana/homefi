// Exercise mode's state on the screen: where the ride is (setup, building, preview, ride, done), the
// request being edited, the newest ride view (10 a second from the `ride` event), the cues and the TV.
// It lives here, not in a component, so leaving the screen does not stop a build or a ride. Components
// draw from here and send intents; every rule (the course, the tempo fit, the clock) is homefi-core's.
import { spendOk } from "./spend";
import { uiLanguage } from "./language";
import { api, errorText } from "./api";
import { assistant } from "./assistant.svelte";
import { CuePlayer } from "./exerciseCues";
import {
  EX_LANGUAGE,
  EX_MAX_GENRES,
  EX_MAX_GENRE_CHARS,
  EX_MAX_ARTIST_CHARS,
  EX_MAX_SENTENCE_CHARS,
  EX_MAX_TASTE_ARTISTS,
  EX_MINUTES,
  PRESET_IDS,
  RIDE_FILE,
  exerciseApi,
  exerciseSettingsOf,
  onExercise,
  positionLabel,
  shownLabel,
  zoneName,
  type ExerciseSettings,
  type ExerciseState,
  type RiderProfile,
  type ExerciseTurn,
  type HotPoint,
  type MonitorView,
  type OfflineStatus,
  type PresetView,
  type RideBuilt,
  type ProfilePoint,
  type RidePlan,
  type RideProgress,
  type RideRecap,
  type RideRequest,
  type RideTaste,
  type RideTick,
  type RideView,
  type SavedRide,
} from "./exercise-api";
import { app } from "./state.svelte";
import { pickOpenPath, pickSavePath } from "./transfer";

/** What a ride's "Download for offline" button shows. */
export type OfflineView =
  /** Not known yet, or the ride has no song to play: no button. */
  | { kind: "none" }
  /** Every song has a file here: the ride plays with no internet. */
  | { kind: "ready" }
  /** `count` TIDAL songs still need the internet. */
  | { kind: "missing"; count: number }
  /** Its songs wait for their turn (`started` false) or come down: `done` of `of`. */
  | { kind: "downloading"; done: number; of: number; started: boolean };

const TRACK_LINK = "track/";

const entriesOf = (plan: RidePlan) => plan.songs.map((s) => s.entry);

/** The two halves of the setup screen. */
export type SetupTab = "new" | "rides";
export type ExerciseStep = "setup" | "building" | "preview" | "ride" | "done";
/** Where the ride is shown besides this screen. */
export type TvMode = "none" | "window" | "app";

const MAX_CHAT_MESSAGES = 40;

export interface ChatMessage {
  who: "ai" | "me";
  text: string;
}

const emptyRequest = (): RideRequest => ({ minutes: EX_MINUTES.min * 3, style: "first_ride", wish: { genres: [], mix: true, sentence: "" }, workout: null });

/** Resizes this soon after entering or leaving fullscreen are the system's animation, not the user leaving it. */
const FULLSCREEN_SETTLE_MS = 1500;
/** A ride ended before this many seconds has no summary: nothing to tell yet. */
const MIN_RECAP_S = 60;

class ExerciseStore {
  /** What the backend said last (the stage, the plan, the TV). */
  state = $state.raw<ExerciseState | null>(null);
  /** The newest ride view; replaced whole on every tick (raw: one signal). */
  view = $state.raw<RideView | null>(null);
  playing = $state(false);
  /** The ride fills the screen: the window is fullscreen and the ride covers the app around it. */
  fullscreen = $state(false);
  /** The ride being set up; the setup screen edits it, the AI chat may change it. */
  request = $state<RideRequest>(emptyRequest());
  presets = $state.raw<PresetView[]>([]);
  /** "Change setup" from the preview. */
  editing = $state(false);
  /** A build started here is running (the stage event confirms it a moment later). */
  building = $state(false);
  /** The running build is "new songs" for the plan on the screen: the preview stays, with the progress in it. */
  rebuilding = $state(false);
  /** Why the last "new songs" failed (the previous plan stays). */
  rebuildError = $state<string | null>(null);
  /** What the last ride came to: the summary shows while it is set (a ride ended early, or ridden to its end). */
  recap = $state.raw<RideRecap | null>(null);
  /** Where on the mountain the ride ended. */
  recapMarker = $state.raw<ProfilePoint | null>(null);
  /** The ride is being ended (its button waits). */
  ending = $state(false);
  /** The plan on the screen while "new songs" runs (the backend reports none while it builds). */
  private keptPlan = $state.raw<RidePlan | null>(null);
  /** Artists the library has the most songs of in the genres picked (for "artists you like"). */
  suggestions = $state.raw<string[]>([]);
  progress = $state.raw<RideProgress | null>(null);
  buildError = $state<string | null>(null);
  /** The plan the last build answered (until the stage event carries it). */
  built = $state.raw<RideBuilt | null>(null);
  /** "Which rider are you?" is open (once, when Exercise first opens). */
  riderOpen = $state(false);
  /** The rider's answer is being saved: its button loads. */
  riderSaving = $state(false);
  private riderPrompted = false;
  /** The health notice is open; `after` is what waits for "I understand". */
  noticeOpen = $state(false);
  noticeText = $state("");
  tvMode = $state<TvMode>("none");
  monitors = $state.raw<MonitorView[]>([]);
  /** A polite live region: part changes, the next part. */
  live = $state("");
  // the AI conversation
  chatOpen = $state(false);
  chat = $state<ChatMessage[]>([]);
  chatQuick = $state<string[]>([]);
  chatBusy = $state(false);
  /** "Ask before spending" was answered for this conversation. */
  private chatSpendAsked = false;
  chatError = $state<string | null>(null);
  /** The saved rides, favorites first then the most recent (the backend's order). */
  rides = $state.raw<SavedRide[]>([]);
  setupTab = $state<SetupTab>("new");
  /** The resistance steps of the plan on the screen, as spots on the mountain (the core derives them). */
  hotPoints = $state.raw<HotPoint[]>([]);
  /** The part whose song is being swapped (the AI may take a moment); null when none. */
  swapping = $state<number | null>(null);
  /** The song of the plan being previewed (its index in `plan.songs`), loading until it plays; null when none. */
  previewing = $state<{ song: number; loading: boolean } | null>(null);
  /** "Start ride" is starting it (saving the playlist, fetching the first song): its button loads. */
  starting = $state(false);
  /** The saved-ride or TV call in flight (`"load:<id>"`, `"keep:<id>"`, `"delete:<id>"`, `"export:<id>"`, `"import"`, `"tv-window"`, `"tv-smart"`): its button loads and a second one waits. */
  working = $state<string | null>(null);
  /** The big message's words, in the system's language (from the backend, with each tick). */
  calloutText = $state<string | null>(null);
  /** How ready each saved ride is to play with no internet, by ride id (the core's rule, re-read when the library changes). */
  offline = $state.raw<Record<string, OfflineStatus>>({});
  /** The same for the plan on the screen. */
  planOffline = $state.raw<OfflineStatus | null>(null);

  private started = false;
  private after: (() => void) | null = null;
  private cancelled = false;
  private cues = new CuePlayer();
  private lastSegment = -1;
  private previewEnd: ReturnType<typeof setTimeout> | undefined;
  private announcedNotice = -1;

  settings = $derived<ExerciseSettings>(exerciseSettingsOf(app.settings));
  /** The stage as the backend holds it. */
  stage = $derived(this.state?.stage ?? "idle");
  /** The screen to draw. */
  plan = $derived<RidePlan | null>(this.state?.plan ?? this.keptPlan ?? this.built?.plan ?? null);
  step = $derived<ExerciseStep>(
    this.stage === "riding"
      ? "ride"
      : this.stage === "finished" || this.recap
        ? "done"
        : this.rebuilding && this.plan
          ? "preview"
          : this.building || this.stage === "building" || !!this.buildError
            ? "building"
            : this.stage === "ready" && !this.editing
              ? "preview"
              : "setup",
  );
  riding = $derived(this.stage === "riding");
  /** The rail's dot: a ride or a build is going on. */
  busy = $derived(this.stage === "riding" || this.step === "building");
  tv = $derived(this.state?.tv ?? { server: false, url: null, window: false, hub: false, audio: "phone" as const });
  /** The ride screen is dark in any theme (a setting). */
  dark = $derived(this.settings.ride_always_dark);
  aiOn = $derived(assistant.ready);
  aiName = $derived(assistant.provider?.name ?? "");
  /** The saved ride the plan on the screen belongs to (every build is saved by itself). */
  currentSaved = $derived<SavedRide | null>(
    (this.state?.saved_id ? this.rides.find((r) => r.id === this.state?.saved_id) : null) ?? this.built?.saved ?? null,
  );
  /** The 3-2-1 digit over the ring, 0 when none is due. */
  countdown = $derived.by(() => {
    const v = this.view;
    const secs = this.plan?.cues.countdown_seconds ?? this.settings.countdown_seconds;
    if (!v || v.finished || !secs) return 0;
    const left = v.interval ? v.interval.phase_remaining_s : v.remaining_s;
    return left >= 1 && left <= secs ? left : 0;
  });

  async init() {
    if (this.started) return;
    this.started = true;
    onExercise.state((s) => this.apply(s));
    onExercise.ride((t) => this.onTick(t));
    onExercise.rides(() => this.refreshRides());
    exerciseApi.language(uiLanguage()).catch(() => {});
    assistant.loadStatus();
    try {
      this.apply(await exerciseApi.state());
      this.presets = await exerciseApi.presets(EX_LANGUAGE);
      this.request = await exerciseApi.defaultRequest();
    } catch {}
    this.refreshRides();
    if (import.meta.env.DEV && new URLSearchParams(location.search).has("exrides")) this.setupTab = "rides";
    if (import.meta.env.DEV && new URLSearchParams(location.search).has("exrebuild") && this.plan) this.rebuild();
    this.tvMode = this.settings.tv_enabled ? "app" : "none";
  }

  private apply(s: ExerciseState) {
    const before = this.state?.stage;
    this.state = s;
    if (s.view && (!this.view || s.view.at_ms >= this.view.at_ms)) this.view = s.view;
    this.playing = s.playing;
    this.refreshHotPoints();
    if (s.stage !== "ready") this.editing = false;
    if (s.stage === "riding" && before !== "riding") this.rideBegan();
    if (s.stage === "idle" || s.stage === "ready") {
      this.view = null;
      this.cues.reset();
    }
  }

  private rideBegan() {
    this.cues.reset();
    this.lastSegment = -1;
    this.announcedNotice = -1;
  }

  private onTick(t: RideTick) {
    if (t.stage !== "riding" && t.stage !== "finished") return;
    this.view = t.view;
    this.playing = t.playing;
    this.calloutText = t.callout_text ?? null;
    if (t.stage === "riding") {
      const s = this.settings;
      this.cues.onView(t.view, t.playing, { audible: s.audible_cues, volume: s.cue_volume, click: s.metronome_click });
    }
    this.announce(t.view);
    if (t.stage === "finished" && !this.recap) void this.summarize(t.view.total_s, t.view.marker);
  }

  /** Reads what the ride came to after `elapsedS` seconds; a failure leaves the summary without numbers. */
  private async summarize(elapsedS: number, marker: ProfilePoint | null) {
    const workout = this.plan?.workout;
    if (!workout) return;
    try {
      this.recap = await exerciseApi.recap($state.snapshot(workout) as typeof workout, $state.snapshot(this.settings.bike), $state.snapshot(this.settings.rider), elapsedS);
      this.recapMarker = marker;
    } catch {}
  }

  /** The rider ends the ride before its end: the summary of what was ridden (a ride of under a minute has none). */
  async end() {
    if (this.ending) return;
    this.ending = true;
    try {
      const v = this.view;
      if (v && !v.finished && v.elapsed_s >= MIN_RECAP_S) await this.summarize(v.elapsed_s, v.marker);
      await this.stop();
    } finally {
      this.ending = false;
    }
  }

  /** Part changes and the next part, for a screen reader (the 3-2-1 is not read: the cues sound). */
  private announce(v: RideView) {
    if (v.finished) return;
    if (v.segment_index !== this.lastSegment) {
      this.lastSegment = v.segment_index;
      const target = this.settings.ride_big_number === "watts" && v.power?.watts ? `about ${v.power.watts} watts` : shownLabel(v.shown, v.target_rpm);
      this.live = `${zoneName(v.kind)}, ${target}, ${positionLabel(v.position).toLowerCase()}`;
    } else if (v.notice && v.next && this.announcedNotice !== v.segment_index) {
      this.announcedNotice = v.segment_index;
      const target = this.settings.ride_big_number === "watts" && v.next.power_w ? `about ${v.next.power_w} watts` : shownLabel(v.next.shown, v.next.target_rpm);
      this.live = `Next: ${zoneName(v.next.kind)}, ${target}, ${positionLabel(v.next.position).toLowerCase()}`;
    }
  }

  /** Asks "Which rider are you?" once: when Exercise opens with the settings read and the question never answered. */
  askRiderOnce() {
    if (this.riderPrompted || !app.settings || this.settings.rider_asked) return;
    this.riderPrompted = true;
    this.riderOpen = true;
  }
  /** The answer (null: "Not now", the level stays beginner); either way it is not asked again. */
  async answerRider(rider: RiderProfile | null) {
    if (this.riderSaving) return;
    this.riderSaving = true;
    try {
      await this.saveSettings({ ...(rider ? { rider } : {}), rider_asked: true });
      this.riderOpen = false;
    } finally {
      this.riderSaving = false;
    }
  }

  async saveSettings(patch: Partial<ExerciseSettings>) {
    try {
      await app.saveSettings({ exercise: { ...this.settings, ...patch } });
    } catch (e) {
      app.note(errorText(e), "error", "exercise-settings");
    }
  }

  // ------------------------------------------------------------ the request

  setMinutes(minutes: number) {
    this.request.minutes = Math.min(EX_MINUTES.max, Math.max(EX_MINUTES.min, Math.round(minutes / EX_MINUTES.step) * EX_MINUTES.step));
  }
  /** Genres picked (an empty list is "Any"). */
  toggleGenre(genre: string) {
    const has = this.request.wish.genres.some((g) => g.toLowerCase() === genre.toLowerCase());
    if (has) this.request.wish.genres = this.request.wish.genres.filter((g) => g.toLowerCase() !== genre.toLowerCase());
    else if (this.request.wish.genres.length < EX_MAX_GENRES) this.request.wish.genres = [...this.request.wish.genres, genre.slice(0, EX_MAX_GENRE_CHARS)];
  }
  clearGenres() {
    this.request.wish.genres = [];
  }
  setSentence(text: string) {
    this.request.wish.sentence = text.slice(0, EX_MAX_SENTENCE_CHARS);
  }
  // ------------------------------------------------------------ the taste (saved settings)

  /** The taste answers are settings: every change is saved, the next ride starts from them. */
  setTaste(patch: Partial<RideTaste>) {
    return this.saveSettings({ taste: { ...this.settings.taste, ...patch } });
  }
  /** A decade on or off (none is any era). */
  toggleEra(decade: number) {
    const eras = this.settings.taste.eras;
    return this.setTaste({ eras: eras.includes(decade) ? eras.filter((d) => d !== decade) : [...eras, decade].sort((a, b) => a - b) });
  }
  /** Adds a name to the liked or avoided artists (once, any case; the core keeps ten). */
  addArtist(list: "artists" | "avoid", name: string) {
    const clean = name.trim().slice(0, EX_MAX_ARTIST_CHARS);
    const names = this.settings.taste[list];
    if (!clean || names.some((n) => n.toLowerCase() === clean.toLowerCase()) || names.length >= EX_MAX_TASTE_ARTISTS) return;
    return this.setTaste({ [list]: [...names, clean] });
  }
  removeArtist(list: "artists" | "avoid", name: string) {
    return this.setTaste({ [list]: this.settings.taste[list].filter((n) => n !== name) });
  }
  /** Re-reads the suggestions for the genres picked now. */
  async loadSuggestions() {
    try {
      this.suggestions = await exerciseApi.artistSuggestions($state.snapshot(this.request.wish.genres));
    } catch {
      this.suggestions = [];
    }
  }

  get tooManyGenres() {
    return this.request.wish.genres.length >= EX_MAX_GENRES;
  }
  /** Beginners are offered the gentle style until they have seen the notice. */
  get firstRideRecommended() {
    return !this.settings.health_notice_seen;
  }
  /** What it will be called when built: "30 min · Easy · Rock + Metal". */
  get summary() {
    const style = this.presets.find((p) => p.id === this.request.style)?.name ?? PRESET_IDS[0];
    const genres = this.request.wish.genres.length ? this.request.wish.genres.join(" + ") : "Any music";
    return `${this.request.minutes} min · ${style} · ${genres}`;
  }

  // ------------------------------------------------------------ the notice

  /** Runs `then` now, or after the health notice has been accepted (once, before the first ride). */
  private async gated(then: () => void) {
    if (this.settings.health_notice_seen) return then();
    this.after = then;
    if (!this.noticeText) {
      try {
        this.noticeText = await exerciseApi.healthNotice(EX_LANGUAGE);
      } catch {}
    }
    this.noticeOpen = true;
  }
  async acceptNotice() {
    const then = this.after;
    this.after = null;
    this.noticeOpen = false;
    await this.saveSettings({ health_notice_seen: true });
    then?.();
  }
  dismissNotice() {
    this.after = null;
    this.noticeOpen = false;
  }
  /** Settings → "Show it again". */
  async showNoticeAgain() {
    await this.saveSettings({ health_notice_seen: false });
  }

  // ------------------------------------------------------------ build

  build() {
    return this.gated(() => this.runBuild(false));
  }

  /** `again`: "new songs" for the plan on the screen, which stays until the new one is there (a failure keeps it). */
  private async runBuild(again: boolean) {
    if (this.building) return;
    if (!(await spendOk("ride_build"))) return;
    this.building = true;
    this.keptPlan = again ? this.plan : null;
    this.rebuilding = !!this.keptPlan;
    this.cancelled = false;
    this.progress = null;
    this.buildError = null;
    this.rebuildError = null;
    this.editing = false;
    try {
      this.built = await exerciseApi.build($state.snapshot(this.request) as RideRequest, EX_LANGUAGE, (p) => (this.progress = p));
      this.autoDownload(this.built);
    } catch (e) {
      if (!this.cancelled) {
        if (this.rebuilding) this.rebuildError = errorText(e);
        else this.buildError = errorText(e);
      }
    } finally {
      this.building = false;
      this.rebuilding = false;
      this.keptPlan = null;
      this.progress = null;
    }
  }

  async cancelBuild() {
    this.cancelled = true;
    this.buildError = null;
    this.rebuildError = null;
    try {
      await exerciseApi.cancel();
    } catch {}
  }

  /** Back to the setup with everything kept. */
  changeSetup() {
    this.stopPreview();
    this.editing = true;
    this.buildError = null;
    this.rebuildError = null;
  }

  // ------------------------------------------------------------ the ride

  start() {
    const plan = this.plan;
    if (!plan) return Promise.resolve();
    return this.gated(() => this.runStart(plan));
  }

  private async runStart(plan: RidePlan) {
    if (this.starting) return;
    this.starting = true;
    // the ride replaces the preview in the player
    this.forgetPreview();
    this.cues.unlock();
    try {
      this.apply(await exerciseApi.start(plan));
      if (this.settings.ride_fullscreen) await this.setFullscreen(true);
      if (this.tvMode === "window") await exerciseApi.tvWindow(true, this.settings.tv_window_display === "auto" ? null : this.settings.tv_window_display);
    } catch (e) {
      app.note(errorText(e), "error", "exercise");
    } finally {
      this.starting = false;
    }
  }

  /**
   * Puts the window in (or out of) fullscreen for the ride. Leaving it through the system (its button, a gesture)
   * is noticed on the next resize, so the ride never stays covering the app in a normal window.
   */
  async setFullscreen(on: boolean) {
    this.fullscreen = on;
    this.toggledAt = performance.now();
    if (!("__TAURI_INTERNALS__" in window)) return;
    try {
      const { getCurrentWindow } = await import("@tauri-apps/api/window");
      const w = getCurrentWindow();
      await w.setFullscreen(on);
      if (on && !this.unlistenResize) {
        this.unlistenResize = await w.onResized(async () => {
          // the system's own animation resizes the window too: only a change after it has settled counts
          if (performance.now() - this.toggledAt < FULLSCREEN_SETTLE_MS) return;
          if (this.fullscreen && !(await w.isFullscreen())) this.fullscreen = false;
        });
      }
    } catch (e) {
      this.fullscreen = false;
      app.note(errorText(e), "error", "exercise");
    }
  }
  private unlistenResize: (() => void) | null = null;
  private toggledAt = 0;

  async stop() {
    this.cues.reset();
    try {
      this.apply(await exerciseApi.stop());
    } catch (e) {
      app.note(errorText(e), "error", "exercise");
    }
  }

  /** The ride is the normal player's queue: pause and next-song are the player's. */
  pause = () => api.toggle().catch((e) => app.note(errorText(e), "error", "exercise"));
  skip = () => api.next().catch((e) => app.note(errorText(e), "error", "exercise"));

  /** The part playing now again from its start: the backend replays its song, its cues sound again. */
  async repeat() {
    try {
      await exerciseApi.repeat();
      this.cues.reset();
    } catch (e) {
      app.note(errorText(e), "error", "exercise");
    }
  }

  /**
   * A quick listen to a song of the plan (about 30 s from its middle) before riding it; the same song again stops it.
   * The button loads until the song plays (a TIDAL song is fetched first); another song's tap replaces it.
   */
  async preview(song: number) {
    if (this.previewing?.song === song) return this.stopPreview();
    clearTimeout(this.previewEnd);
    this.previewing = { song, loading: true };
    try {
      const ms = await exerciseApi.preview(song);
      if (this.previewing?.song !== song) return;
      if (ms <= 0) {
        this.previewing = null;
        return;
      }
      this.previewing = { song, loading: false };
      this.previewEnd = setTimeout(() => {
        if (this.previewing?.song === song) this.previewing = null;
      }, ms);
    } catch (e) {
      if (this.previewing?.song === song) this.previewing = null;
      app.note(errorText(e), "error", "exercise");
    }
  }

  /** Stops the preview (the backend pauses only if it is still what plays). */
  stopPreview() {
    if (!this.previewing) return;
    this.forgetPreview();
    exerciseApi.previewStop().catch(() => {});
  }

  /** The screen lets go of the preview (something else takes the player). */
  private forgetPreview() {
    clearTimeout(this.previewEnd);
    this.previewing = null;
  }

  /**
   * Swaps the song of a part for another that fits (the core's rules): in the preview `atSegmentMs` is null; in the ride
   * it is the instant of the part now, so the part's clock goes on. The backend answers the new plan and tells the player.
   */
  async swap(segmentIndex: number, atSegmentMs: number | null) {
    if (this.swapping !== null) return;
    if (this.settings.swap_uses_ai && !(await spendOk("ride_swap"))) return;
    this.stopPreview();
    this.swapping = segmentIndex;
    try {
      this.built = await exerciseApi.swap(segmentIndex, atSegmentMs);
      this.apply(await exerciseApi.state());
      // the new song streams now; with the setting on it is downloaded for the next ride too
      this.autoDownload(this.built);
    } catch (e) {
      app.note(errorText(e), "error", "exercise");
    } finally {
      this.swapping = null;
    }
  }

  /** Re-reads the spots of the plan on the screen; a failure leaves the map without tags. */
  private async refreshHotPoints() {
    const workout = this.plan?.workout;
    try {
      this.hotPoints = workout ? await exerciseApi.hotPoints($state.snapshot(workout) as typeof workout) : [];
    } catch {
      this.hotPoints = [];
    }
  }

  /** "Ride again": the same plan, the same songs. */
  async rideAgain() {
    this.recap = null;
    await this.stop();
    if (this.plan) await this.start();
  }
  /** "Same ride, new songs": the same request built again, on the preview (searched again, with other songs). */
  async rebuild() {
    this.recap = null;
    this.stopPreview();
    if (this.stage === "riding" || this.stage === "finished") await this.stop();
    await this.gated(() => this.runBuild(true));
  }
  /** "Done" / leaving the summary. */
  finish() {
    this.recap = null;
    return this.stop();
  }

  // ------------------------------------------------------------ saved rides

  async refreshRides() {
    try {
      this.rides = await exerciseApi.rides();
    } catch {}
    this.refreshOffline();
  }

  // ------------------------------------------------------------ offline

  /** Re-reads how ready the saved rides and the plan on the screen are to play with no internet. */
  async refreshOffline() {
    const plan = this.plan;
    try {
      const [rides, mine] = await Promise.all([exerciseApi.ridesOffline(), plan ? exerciseApi.offline(entriesOf(plan)) : null]);
      this.offline = rides;
      if (this.plan === plan) this.planOffline = mine;
    } catch {}
  }

  /** The button's state for a ride: the core's count, with the downloads of its songs as they come. */
  offlineView(status: OfflineStatus | null | undefined): OfflineView {
    if (!status || status.songs === 0) return { kind: "none" };
    const ids = status.to_download;
    if (!ids.length) return { kind: "ready" };
    let done = 0;
    let waiting = 0;
    let running = false;
    for (const id of ids) {
      const state = app.trackDownloads[id]?.state;
      if (state === "done") done++;
      else if (state === "waiting") waiting++;
      else if (state === "downloading") running = true;
    }
    if (running || waiting) return { kind: "downloading", done, of: ids.length, started: running || done > 0 };
    // every file is written: the library is reading them
    if (done === ids.length) return { kind: "ready" };
    return { kind: "missing", count: ids.length - done };
  }

  /** "Download for offline": queues the ride's TIDAL songs that have no file here (nothing when they are all queued). */
  async downloadOffline(name: string, status: OfflineStatus | null | undefined) {
    const ids = (status?.to_download ?? []).filter((id) => {
      const state = app.trackDownloads[id]?.state;
      return state !== "done" && state !== "waiting" && state !== "downloading";
    });
    if (!ids.length) return;
    try {
      await app.download(name, ids.map((id) => `${TRACK_LINK}${id}`), ids);
    } catch (e) {
      app.note(errorText(e), "error", "exercise");
    }
  }

  /** "Download each new ride's songs automatically" (a setting, off by default). */
  private async autoDownload(built: RideBuilt | null) {
    if (!built || !this.settings.auto_download_rides) return;
    try {
      const status = await exerciseApi.offline(entriesOf(built.plan));
      await this.downloadOffline(built.saved?.name ?? built.playlist.name, status);
    } catch {}
  }

  /** Runs `job` while `working` names it; a second call meanwhile is ignored. */
  private async busyWith<T>(key: string, job: () => Promise<T | null | undefined>): Promise<T | null | undefined> {
    if (this.working) return null;
    this.working = key;
    try {
      return await job();
    } finally {
      this.working = null;
    }
  }

  /** Runs one call on the saved rides, then re-reads the list; the error is said, not thrown. */
  private async onRides<T>(job: () => Promise<T>): Promise<T | null> {
    try {
      const out = await job();
      await this.refreshRides();
      return out;
    } catch (e) {
      app.note(errorText(e), "error", "exercise-rides");
      return null;
    }
  }

  /** "Ride again": the saved plan comes back as the preview (no AI, no build); Start ride rides it. */
  async loadRide(id: string) {
    const loaded = await this.busyWith(`load:${id}`, () => this.onRides(() => exerciseApi.rideLoad(id)));
    if (!loaded) return;
    this.request = loaded.request;
    this.built = { plan: loaded.plan, playlist: loaded.playlist, saved: loaded.saved };
    this.buildError = null;
    this.editing = false;
    try {
      this.apply(await exerciseApi.state());
    } catch {}
  }
  /** "Keep it" (the automatic save becomes the rider's: pruning leaves it), with a name if given. */
  keepRide = (id: string, name?: string) => this.busyWith(`keep:${id}`, () => this.onRides(() => exerciseApi.rideKeep(id, name)));
  renameRide = (id: string, name: string) => this.onRides(() => exerciseApi.rideRename(id, name));
  favoriteRide = (id: string, favorite: boolean) => this.onRides(() => exerciseApi.rideFavorite(id, favorite));
  async deleteRide(id: string) {
    if (await this.busyWith(`delete:${id}`, () => this.onRides(() => exerciseApi.rideDelete(id)))) app.note("Ride deleted", "success", "exercise-rides");
  }
  async exportRide(ride: SavedRide) {
    if (this.working) return;
    this.working = `export:${ride.id}`;
    try {
      const path = await pickSavePath(RIDE_FILE, ride.name);
      if (!path) return;
      await exerciseApi.rideExport(ride.id, path);
      app.note("Ride exported", "success", "exercise-rides");
    } catch (e) {
      app.note(errorText(e), "error", "exercise-rides");
    } finally {
      this.working = null;
    }
  }
  async importRide() {
    if (this.working) return;
    this.working = "import";
    try {
      const path = await pickOpenPath(RIDE_FILE);
      if (!path) return;
      const ride = await this.onRides(() => exerciseApi.rideImport(path));
      if (ride) app.note(`Imported “${ride.name}”`, "success", "exercise-rides");
    } catch (e) {
      app.note(errorText(e), "error", "exercise-rides");
    } finally {
      this.working = null;
    }
  }

  // ------------------------------------------------------------ the TV

  async setTvMode(mode: TvMode) {
    this.tvMode = mode;
    await this.saveSettings({ tv_enabled: mode !== "none" });
    try {
      if (mode === "app") await exerciseApi.tv(true);
      else if (mode === "none") await exerciseApi.tv(false);
      if (mode !== "window" && this.tv.window) await exerciseApi.tvWindow(false, null);
      if (mode === "window") await this.refreshMonitors();
    } catch (e) {
      app.note(errorText(e), "error", "exercise-tv");
    }
  }
  async refreshMonitors() {
    try {
      this.monitors = await exerciseApi.monitors();
    } catch {
      this.monitors = [];
    }
  }
  /** The ride screen's TV button: the window on / off. */
  async toggleTvWindow() {
    await this.busyWith("tv-window", async () => {
      try {
        await exerciseApi.tvWindow(!this.tv.window, this.settings.tv_window_display === "auto" ? null : this.settings.tv_window_display);
      } catch (e) {
        app.note(errorText(e), "error", "exercise-tv");
      }
    });
  }
  async openTvServer() {
    await this.busyWith("tv-smart", async () => {
      try {
        await exerciseApi.tv(true);
      } catch (e) {
        app.note(errorText(e), "error", "exercise-tv");
      }
    });
  }
  async playHere() {
    await this.saveSettings({ tv_audio: "phone" });
  }

  // ------------------------------------------------------------ the AI conversation

  /** Opens the conversation (the AI's fixed opener, no AI call yet). */
  async openChat() {
    this.chatOpen = true;
    if (this.chat.length) return;
    this.chatError = null;
    this.chatBusy = true;
    try {
      this.takeTurn(await exerciseApi.open($state.snapshot(this.request) as RideRequest, EX_LANGUAGE));
    } catch (e) {
      this.chatError = errorText(e);
    } finally {
      this.chatBusy = false;
    }
  }
  async say(text: string) {
    const said = text.trim();
    if (!said || this.chatBusy) return;
    // once per conversation: its turns are one item of the history
    if (!this.chatSpendAsked && !(await spendOk("ride_chat"))) return;
    this.chatSpendAsked = true;
    this.chat = [...this.chat, { who: "me" as const, text: said }].slice(-MAX_CHAT_MESSAGES);
    this.chatBusy = true;
    this.chatError = null;
    try {
      this.takeTurn(await exerciseApi.reply(said));
    } catch (e) {
      this.chatError = errorText(e);
    } finally {
      this.chatBusy = false;
    }
  }
  private takeTurn(turn: ExerciseTurn) {
    this.chat = [...this.chat, { who: "ai" as const, text: turn.text }].slice(-MAX_CHAT_MESSAGES);
    this.chatQuick = turn.quick_replies;
    this.request = turn.request;
  }
  async closeChat() {
    this.chatOpen = false;
    this.chatSpendAsked = false;
    this.chat = [];
    this.chatQuick = [];
    this.chatError = null;
    try {
      await exerciseApi.close();
    } catch {}
  }
}

export const exercise = new ExerciseStore();
