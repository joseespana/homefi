<script lang="ts">
  // "Medium · 75 kg · FTP ≈ 188 W": who the watts are for. A tap opens the Rider settings, so the rider
  // who is still "beginner" after an update finds out here.
  import { exercise } from "../../lib/exercise.svelte";
  import { riderFtp } from "../../lib/riderFtp.svelte";
  import { riderChip } from "../../lib/rider";
  import { app } from "../../lib/state.svelte";

  const rider = $derived(exercise.settings.rider);
  const ftp = riderFtp(() => exercise.settings.rider);
  const text = $derived(riderChip(rider, ftp.w, exercise.settings.bike.console === "mph"));
</script>

<button type="button" class="rchip" title="Change the rider in Settings" onclick={() => (app.view = { name: "settings", page: "exercise" })}>
  Rider: {ftp.w > 0 ? text : text.replace(/ · FTP.*$/, "")}
</button>

<style>
  .rchip {
    align-self: flex-start;
    min-height: 32px;
    padding: 0 14px;
    border-radius: var(--r-pill);
    border: 1px solid var(--border);
    background: var(--surface-2);
    color: var(--text);
    font-size: 14px;
    font-weight: 600;
    cursor: pointer;
  }
  .rchip:hover {
    background: var(--surface-3);
  }
</style>
