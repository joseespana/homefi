<script lang="ts">
  // "Which rider are you?", asked once when Exercise first opens: the level and the weight set the watts
  // every part asks for (the core turns them into zones). "Not now" keeps beginner and is not asked again;
  // Settings › Exercise › Rider changes it any time. The weight is typed in lb when the console shows mph.
  import { EX_RIDER, type RiderLevel } from "../../lib/exercise-api";
  import { exercise } from "../../lib/exercise.svelte";
  import { RIDER_LEVELS, weightIn, weightText, weightToKg } from "../../lib/rider";
  import { dialog, fade } from "../../lib/motion";
  import Icon from "../Icon.svelte";
  import Spinner from "../Spinner.svelte";
  import ExSegmented from "./ExSegmented.svelte";

  const miles = $derived(exercise.settings.bike.console === "mph");
  let level = $state<RiderLevel>(exercise.settings.rider.level);
  // what is typed, in the unit shown (kg, or lb for mph)
  let typed = $state(String(weightIn(exercise.settings.rider.weight_kg, exercise.settings.bike.console === "mph")));
  const kg = $derived.by(() => {
    const n = Number(typed);
    return Number.isFinite(n) && n > 0 ? Math.min(EX_RIDER.weight.max, Math.max(EX_RIDER.weight.min, weightToKg(n, miles))) : exercise.settings.rider.weight_kg;
  });
  const hint = $derived(RIDER_LEVELS.find((l) => l.id === level)?.hint ?? "");

  let ok = $state<HTMLButtonElement>();
  $effect(() => {
    const before = document.activeElement as HTMLElement | null;
    ok?.focus();
    return () => before?.focus?.();
  });
  const save = () => exercise.answerRider({ ...exercise.settings.rider, level, weight_kg: kg });
  function onKey(e: KeyboardEvent) {
    if (e.key === "Escape") {
      e.preventDefault();
      e.stopPropagation();
      void exercise.answerRider(null);
    }
  }
</script>

<svelte:window onkeydowncapture={onKey} />

<div class="backdrop" role="presentation" transition:fade>
  <div class="dialog" transition:dialog role="dialog" aria-modal="true" aria-labelledby="ex-rider-title" aria-describedby="ex-rider-text">
    <form onsubmit={(e) => (e.preventDefault(), save())}>
    <span class="mark" aria-hidden="true"><Icon name="bike" size={22} /></span>
    <h2 id="ex-rider-title">Which rider are you?</h2>
    <p id="ex-rider-text">Your rides tell you the watts to hold. Your level and weight set them, so a beginner is not asked what an athlete is. You can change this in Settings › Exercise.</p>
    <ExSegmented label="Rider level" options={RIDER_LEVELS} value={level} onchange={(id) => (level = id)} />
    <p class="lvl" aria-live="polite">{hint}</p>
    <label class="weight">
      <span>Weight ({miles ? "lb" : "kg"})</span>
      <input class="field" type="number" inputmode="numeric" min={weightIn(EX_RIDER.weight.min, miles)} max={weightIn(EX_RIDER.weight.max, miles)} bind:value={typed} />
      <small>{weightText(kg, miles)}</small>
    </label>
    <div class="actions">
      <button class="btn tonal" type="button" disabled={exercise.riderSaving} onclick={() => exercise.answerRider(null)}>Not now</button>
      <button class="btn primary" type="submit" bind:this={ok} disabled={exercise.riderSaving} aria-busy={exercise.riderSaving}>{#if exercise.riderSaving}<Spinner size={16} />Saving…{:else}Save{/if}</button>
    </div>
    </form>
  </div>
</div>

<style>
  .backdrop {
    position: fixed;
    inset: 0;
    z-index: 60;
    display: grid;
    place-items: center;
    background: rgb(5 10 18 / 0.6);
  }
  .dialog {
    width: min(480px, calc(100vw - 48px));
    padding: 24px;
    border-radius: var(--r-lg);
    background: var(--surface);
    border: 1px solid var(--border);
    box-shadow: var(--shadow);
    color: var(--text);
  }
  .mark {
    display: grid;
    place-items: center;
    width: 44px;
    height: 44px;
    border-radius: 50%;
    background: var(--surface-3);
    color: var(--primary);
  }
  h2 {
    margin: 12px 0 8px;
  }
  p {
    margin: 0 0 16px;
    color: var(--muted);
    line-height: 1.55;
    font-size: 15px;
  }
  .lvl {
    margin: 8px 0 16px;
    font-size: 14px;
  }
  .weight {
    display: flex;
    align-items: center;
    gap: 12px;
    margin-bottom: 20px;
    font-weight: 600;
  }
  .weight input {
    width: 100px;
  }
  .weight small {
    color: var(--muted);
  }
  .actions {
    display: flex;
    justify-content: flex-end;
    gap: 10px;
  }
  .btn {
    height: 44px;
    padding: 0 22px;
    display: inline-flex;
    align-items: center;
    gap: 8px;
  }
</style>
