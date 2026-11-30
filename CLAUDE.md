# HomeFi

Read [`docs/HANDOFF.md`](docs/HANDOFF.md) first: the idea, the state of every
part, what comes next and how to set up a new machine.

Rules from the owner (José):

- Talk to him in Spanish.
- The main law of the system: security, performance and user experience ("seguridad,
  performance y experiencia de usuario son la principal ley del sistema"). Every change is
  judged against the three; when they conflict, security wins, then what the user feels.
- Everything is configurable, on Android and desktop alike ("que todo sea
  configurable en phone y en desktop todo porque es nuestra filosofia"). A new
  look or behaviour is a setting on both platforms.
- Public since v1, carefully: the only things published are the installers the
  release workflow builds for a `vX.Y.Z` tag, and only when José asks. Never
  publish the SR35 APK (it uses Spotify's app id), keys, sessions or personal
  data. Users accept the personal, non-commercial use notice before connecting
  Tidal.
- Never print tokens (`~/.homefi/auth.json`). Only read-only calls against the
  real Tidal account.
- Deleting moves files to the Trash, and only library files.
- The Android APK is built and signed in CI with the `ANDROID_*` secrets; the
  release key lives outside the repo in `~/.homefi-release/`.
- Every change follows `.claude/skills/homefi-engineering` ("siempre usar SOLID, DRY, YAGNI,
  capas, herencias, manejo de memoria, creación de variables y lo mejor para estabilidad, diseño").
- Agents and models: `architect` (Fable 5.1) does the analysis; `fullstack-developer`
  (Opus 5.5) orchestrates the frontend, backend and UI agents (it writes their briefs and
  integrates their work; the main session launches them, since subagents can't); those agents
  (`frontend-developer`, `backend-developer`, `rust-pro`, `kotlin-specialist`, `mobile-developer`,
  `ui-designer`) run on Sonnet 5.5.
  `performance-engineer` measures and fixes speed, memory and size; `prompt-engineer` reviews the
  AI prompts inside `homefi-core` (both Sonnet 5.5).
  HomeFi's own guides are the `homefi-*` skills; the installed generic skills are references.
- One branch, no worktrees, push and release only on request ("trabajar siempre en 1 branch
  todos los cambios que te vaya pidiendo, hacer push hasta que te lo diga"):
  - All work happens on `main`, in this checkout. No feature branches and no git worktrees:
    never `git worktree add`, never `EnterWorktree`, never an agent with `isolation: "worktree"`.
    Agents that run at the same time edit different files of the same checkout.
  - Never `git push` until José says so in that message. Changes pile up locally; an earlier
    "push it" does not cover later work. Every push to `main` runs the pipelines and costs money.
  - Never bump the version, tag or publish a release until José asks for that version.
  - Commit only when José asks. When unsure whether he asked to push or release, ask.
- Before saying something is done: `make check`, `pnpm check` in
  `apps/desktop`, and `./gradlew -q compileDebugKotlin -Phomefi.skipRust=true`
  in `apps/android`.
