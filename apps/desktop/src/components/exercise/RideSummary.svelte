<script lang="ts">
  // The ride's summary (docs/EXERCISE_UI.md §3.6), ridden to its end or ended early: the mountain with what was
  // ridden, the numbers of the recap (homefi_core::exercise::recap) and where to go next.
  import { clock, courseText, partsOf } from "../../lib/exercise-api";
  import { exercise } from "../../lib/exercise.svelte";
  import Icon from "../Icon.svelte";
  import Spinner from "../Spinner.svelte";
  import Mountain from "./Mountain.svelte";

  const plan = $derived(exercise.plan!);
  const parts = $derived(partsOf(plan.workout));
  const total = $derived(plan.workout.segments.reduce((s, x) => s + x.seconds, 0));
  const recap = $derived(exercise.recap);
  /** Ridden to the end (also while the numbers are still being read). */
  const completed = $derived(recap?.completed ?? true);
  const stats = $derived(
    recap
      ? [
          { label: "Time", value: clock(recap.elapsed_s) },
          { label: `About, in ${recap.miles ? "miles" : "km"}`, value: `≈ ${recap.distance.toFixed(1)}` },
          { label: "Parts", value: `${recap.parts_done}/${recap.parts_total}` },
          { label: "Average cadence", value: `≈ ${recap.average_rpm}` },
          { label: "Climbs", value: String(recap.climbs_done) },
          { label: "Sprint blocks", value: String(recap.sprints_done) },
        ]
      : [],
  );
  const left = $derived(recap ? Math.max(0, recap.total_s - recap.elapsed_s) : 0);
  const end = $derived(plan.profile.length ? plan.profile[plan.profile.length - 1] : null);
  const marker = $derived(completed ? end : (exercise.recapMarker ?? end));
</script>

<div class="done" class:early={!completed}>
  <span class="mark" aria-hidden="true"><Icon name={completed ? "check" : "bike"} size={30} /></span>
  {#if completed}
    <h1>Congratulations! Ride complete</h1>
    <p class="lead">You rode it all, start to finish. Great work!</p>
  {:else}
    <h1>Good effort! Ride ended early</h1>
    <p class="lead">You rode {recap?.parts_done ?? 0} of {recap?.parts_total ?? parts.length} parts, with {clock(left)} left. Every minute counts.</p>
  {/if}

  <section class="card">
    <Mountain {parts} profile={plan.profile} mode="summary" height={200} {marker} label={courseText(parts, total, null)} />
  </section>

  <dl class="stats" aria-busy={!recap}>
    {#each stats as s}
      <div><dd>{s.value}</dd><dt>{s.label}</dt></div>
    {:else}
      <div class="wait"><Spinner size={20} /></div>
    {/each}
  </dl>
  <p class="guide">
    The distance is an estimate from the cadence of each part{recap && !recap.calibrated ? " on a typical bike; set up your bike in Settings › Exercise to match your console" : ""}. A guide for effort, not a medical measurement.
  </p>

  <div class="acts">
    <button type="button" class="again" disabled={exercise.starting} aria-busy={exercise.starting} onclick={() => exercise.rideAgain()}>{#if exercise.starting}<Spinner size={18} />Starting…{:else}<Icon name="refresh" size={18} />Ride again{/if}</button>
    <button type="button" class="btn tonal" disabled={exercise.building || exercise.starting} aria-busy={exercise.building} onclick={() => exercise.rebuild()}>{#if exercise.building}<Spinner size={16} />Searching…{:else}Same ride, new songs{/if}</button>
    <button type="button" class="btn tonal" onclick={() => exercise.finish()}>Done</button>
  </div>
</div>

<style>
  .done {
    max-width: 920px;
    margin: 0 auto;
    padding: 12px 0 24px;
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 16px;
    text-align: center;
  }
  .mark {
    display: grid;
    place-items: center;
    width: 64px;
    height: 64px;
    border-radius: 50%;
    background: color-mix(in srgb, var(--ok) 18%, transparent);
    color: var(--ok);
  }
  .early .mark {
    background: color-mix(in srgb, var(--primary) 18%, transparent);
    color: var(--primary);
  }
  h1 {
    font-size: 34px;
  }
  .lead {
    margin: -8px 0 0;
    color: var(--muted);
    font-size: 16px;
  }
  .wait {
    grid-column: 1 / -1;
    align-items: center;
  }
  .card {
    width: 100%;
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: var(--r-lg);
    padding: 18px 18px 14px;
  }
  .stats {
    margin: 0;
    width: 100%;
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(150px, 1fr));
    gap: 12px;
  }
  .stats div {
    display: flex;
    flex-direction: column-reverse;
    gap: 2px;
    padding: 14px 8px;
    border-radius: var(--r-md);
    background: var(--surface);
    border: 1px solid var(--border);
  }
  dd {
    margin: 0;
    font-size: 44px;
    font-weight: 800;
    line-height: 1;
    font-variant-numeric: tabular-nums;
  }
  dt {
    color: var(--muted);
    font-weight: 600;
  }
  .guide {
    margin: 0;
    color: var(--muted);
    font-size: 13px;
  }
  .acts {
    display: flex;
    gap: 12px;
    align-items: center;
  }
  .again {
    height: 56px;
    padding: 0 30px;
    border-radius: var(--r-pill);
    background: var(--primary-strong);
    color: var(--on-primary-strong);
    font-weight: 700;
    font-size: 16px;
    display: inline-flex;
    align-items: center;
    gap: 8px;
  }
  .again:hover {
    filter: brightness(1.12);
  }
  .acts .btn {
    height: 48px;
    padding: 0 22px;
  }
</style>
