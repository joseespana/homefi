// The rider's FTP as the core reads it (their own, or the estimate from level and weight): one call per
// change of the rider, the latest answer wins. Screens that show "FTP ≈ 188 W" use this.
import { exerciseApi, type RiderProfile } from "./exercise-api";

/** A reactive FTP for `rider()`; 0 until the core answers (a failure keeps the last answer). */
export function riderFtp(rider: () => RiderProfile) {
  let ftp = $state(0);
  $effect(() => {
    const r = $state.snapshot(rider());
    let stale = false;
    exerciseApi
      .riderFtp(r)
      .then((w) => !stale && (ftp = w))
      .catch(() => {});
    return () => (stale = true);
  });
  return {
    get w() {
      return ftp;
    },
  };
}
