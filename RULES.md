# RULES.md — TacPlan Shooter Operating Law
> **CANONICAL RULESET.** Every session MUST read this file before doing any work.
> If any other document contradicts this file, THIS FILE WINS.

---

## 1. ABSOLUTE RULES (never violated, no exceptions)

### 1.1 Merge authority — Glenn only; PRs are the way to work
Glenn is the only merge authority. Nothing commits, pushes, or merges without his explicit word for that action. Work lands as ready PRs against `main`; the agent never commits directly to `main` and never auto-commits after a phase. The agent works inside this repo; local tool homes (`C:\android`, `C:\src`, `C:\venv-hub`) are used as-is.

### 1.2 Secrets and commercial data — advisory only
- Soft rule: avoid committing `.env`, API keys, keystores (`*.keystore`, `debug.keystore`), `local.properties` — the agent MAY commit them only when the USER explicitly asks.
- Godot Android export signing config lives OUTSIDE the repo. Debug keystore stays in `%USERPROFILE%\.godot\`.

### 1.3 Git discipline
- Work on a branch; open a ready PR; merge only on Glenn's explicit word, after green CI on the PR head.
- `blueprints\` is tracked in the remote repo so specs and work orders sync via `git pull`.
- Stage by explicit path only; never `git add -A`. Never rebase public history unless explicitly asked.

### 1.4 No real-world sensitive data
No real person names, unit designations tied to real operations, or personal data in committed source, tests, or fixtures. Synthetic placeholders only (e.g., `OPR_SAMPLE_01`).

### 1.5 Nothing outside the project without approval
Do not install software, modify system settings, or write to new locations outside `C:\TacPlan Shooter` / the tool homes above without asking the user first.

---

## 1A. CONTEXT & OUTPUT DISCIPLINE

- Filter all terminal output; pipe for failures only (`Select-String "error|fail|ERROR"`), never ingest passing noise.
- No massive file reads — probe large data files with short scripts instead.
- Targeted verification only during development; full verification reserved for staged-commit checkpoints.
- Spawn subagents for deep exploration when available; return summaries, not raw dumps.
- Proactively compact context after each verified+committed phase.

---

## 2. DIVISION OF LABOR (binding)

1. **The agent CAN build binaries.** Extended user grant (2026-11-23, "yes, update RULES accordingly as well"): the agent MAY run Godot export and Gradle APK assembly — builds run in **Android Studio** (`C:\Program Files\Android\Android Studio`) using the SDK at `C:\android\sdk`; the agent MAY also run direct Godot exports. The **USER still builds and tests** the APK on devices; artifacts are untracked.
2. **Lane ends at source correctness (by default).** Agent gates are GDScript parse checks (`godot --headless --check-only` / script parse) and scene/resource consistency once Godot is installed. Artifacts (.apk/.aab) are user-built; the agent never commits binaries (keystores stay outside the repo).
3. **Verification hand-off:** After scaffolding code, state what the USER should expect when they build/run (e.g., "parse clean; first Gradle sync will download NDK artifacts"). If a device build breaks, debug from the USER's pasted error output.
4. Commit messages must not claim build success — only parse/test status.

---

## 3. PROJECT CONVENTIONS

1. **Full code only** — no partial snippets, no TODO stubs.
2. **Comments in code** — every `.gd` file must carry the 4-line Genesis header:
   ```
   # ============================================================
   # As Above, So Below. As Within, So Without.
   # The Future Dictates the Past and the Past is Always Present.
   # ============================================================
   ```
   Concise explanatory comments are permitted where the code cannot carry the reason (invariants, cross-references to a finding/PR/Decision, non-obvious behavior). No `TODO`/`FIXME`/`XXX`/`HACK` stubs, no commented-out code, no long-form notes in code — those belong in `RULES.md`, the relevant blueprint, or the PR body. (Decision D-COMMENTS-01, §6.)
3. **The blueprint is canon** for all gameplay/architecture numbers: `blueprints\architecture-blueprint-source.txt` (plain-text extraction of `Tactical Android Game Development.rtf`). Where implementation deviates, the deviation must be logged as a Decision in the BP's footer + CHANGELOG.
4. **Typed GDScript everywhere** (`class_name` + static typing); autoload singletons only for EventBus/ThermalSource/SimClock/TacticalAudio (the four autoloads in `project.godot`). The simulation layer (`scripts\sim\`) is pure autoload-free code (D-018). Test entry points under `tests\` are exempt from `class_name`.
5. **Scene names are string-coupled**: any scene referenced by path in code or export presets must be updated in both places on rename.

---

## 4. TECHNICAL LAWS (from the blueprint — see CHECKPOINTS gotchas G1–G14)

| Law | Rule |
|-----|------|
| Renderer | `gl_compatibility` (OpenGL ES 3.0) ONLY — set for BOTH desktop and mobile in `project.godot`. Never Forward+, never Mobile-Vulkan. Prevents Vulkan init attempts on old chipsets. |
| Determinism | ALL simulation logic runs in `_physics_process()` at fixed 60 Hz. One tick source: SimClock grants ticks (phase + hitstop gates); PlanningRoot steps the world once per granted tick, so `world.tick == SimClock.tick`. NOTHING gameplay-mutating in `_process()`. Rendering/UI read state, never mutate it (Command Query Separation). Live Tap-In Direct Control (Decision D-TAPIN-01) is permitted only by recording quantized per-tick `OverrideCommand` records into the 60 Hz simulation command stream so replays remain deterministic.  
| RNG | Seeded `DeterministicRng` instances only — it is the sim's single RNG (combat draws, map generation, lockstep handshake seed); seed saved in the mission snapshot. NEVER global `randi()`/`randf()`/`randomize()` inside simulation code. Mission seeds are picked only via `DeterministicRng.random_seed()` (bootstrap entropy, never a sim draw). |
| Pathfinding | Hand-rolled deterministic integer-grid A* (`GridPathfinder`) ONLY in the sim layer (Decision D-023: `AStarGrid2D` is a `Node` and cannot live in the pure-RefCounted sim layer per D-018; `GridPathfinder` implements the same integer-grid A* on `GreyboxMap`). `NavigationAgent2D`/`NavigationRegion2D` are BANNED (float nondeterminism + mobile perf). Grid cells integer-based (default 16×16 px). |
| Avoidance | NO RVO/local avoidance. Strict path adherence: intersecting plans collide and HALT. Poor temporal planning is penalized, not papered over. |
| World↔Grid | One central utility converts world↔cell coords. No scattered division math. |
| LOS | Rotational sweep-line visibility polygons (O(n log n)): 3 rays per obstacle vertex (center, ±0.00001 rad); parametric intersection valid iff T1 > 0 AND 0 < T2 < 1; angular sort → closed polygon. Never naive 360-ray casting. |
| Fog rendering | GPU-masked via SubViewport high-contrast render + Light2D/shader sampling. "Visited but unseen" = additive buffer texture at 50% opacity. NEVER per-tile CPU arrays. |
| MSAA | OFF everywhere, especially every SubViewport (Line2D antialiasing relies on MSAA → set `antialiased=false`; smooth lines via alpha-gradient UV textures instead). |
| Draw calls | Texture atlases mandatory for UI/sprites; `MultiMeshInstance2D` for repeated props (desks/chairs/debris). |
| FPS caps | `Engine.max_fps = 30` during Planning; 60 during Execution; restore on phase exit. Battery/thermal law. |
| Touch input | Route-draw pipeline: decimation (min-distance threshold) → `Curve2D` Bezier smoothing → `get_baked_points()` → `Line2D`. Alternative strict mode: tap-to-cell, A* computes the path. |
| UI modes | Strict modal design: Observation (pan/pinch) · Routing (long-press operative, camera finger-offset, PiP loupe) · radial Command Node menu along bottom arc. Progressive disclosure always. |
| Audio | Dynamic ducking of ambient bus on breach/explosions; randomized radio squelch + telemetry blips on UI ops; operative damage → heartbeat drives a LowPassFilter over the mix. |
| Long processes | Launch DETACHED (no `-Wait`) and poll logs — tool timeouts kill child processes. |
| Verification signal | Godot 4.8 `--quit` exit codes are NOT a pass/fail signal — CI gates on log markers (`tools/ci_gate.sh`), never the exit code. Filter logs for `ERROR|SCRIPT ERROR|Parse` instead. |
| Parse-check scope | `--check-only --script` compiles standalone WITHOUT autoload globals — scripts referencing autoloads fail there by design; the project-level headless boot is the authoritative gate. |
| Class cache | Adding a NEW `class_name` breaks dependent-script compilation on the FIRST editor import afterwards ("Identifier not declared") — run the headless editor import TWICE before judging; second pass refreshes the global class cache. |

---

## 5. WORKFLOW LAW

### 5.1 Cold start (every session, in order)
1. Read `blueprints\SESSION_HANDOFF.md`
2. Read THIS file (`RULES.md`)
3. Read `blueprints\CURRENT_STATE.md` → `CHECKLIST.md`
4. Work from the relevant `blueprints\blueprint-sections\BP-*.md`

### 5.2 Session end (every session)
1. Update `blueprints\CHANGELOG.md` (top entry, dated)
2. Tick `blueprints\CHECKLIST.md`; flip gates in `blueprints\CHECKPOINTS.md`
3. Refresh `blueprints\CURRENT_STATE.md`; rewrite handoff "Where we are" + "Next actions"
4. **No auto-commit:** completed phases are opened as ready PRs; nothing commits, pushes, or merges without Glenn's explicit word for that action. Stage by explicit path only, descriptive message citing gate status. Tracked specs/work orders in `blueprints\` may be updated by explicit path. Never claim build success.

### 5.3 Verification law
No checklist item is done until its checkpoint gate passes (see `blueprints\CHECKPOINTS.md`). Evidence before status flips. New work → define its gate first.

### 5.4 Scope law
Big dreams go into blueprint sections with phased plans first. Ship vertical slices; never let polish precede a passing play-test gate. The vertical slice of THIS game is: plan a two-operative breach with one go-code, execute it deterministically, watch it succeed or fail because of YOUR plan.

---

## 6. DECISIONS (deviations from the blueprint / handbook, logged per §3.3)

| ID | Decision | Rationale |
|----|----------|-----------|
| D-023 | Sim-layer pathfinding is the hand-rolled deterministic integer-grid A* (`scripts/sim/grid_pathfinder.gd`), not `AStarGrid2D` | `AStarGrid2D` is a `Node`; the sim layer is pure RefCounted per D-018 and cannot own Nodes. `GridPathfinder` implements the same integer-grid A* on `GreyboxMap` (orthogonal neighbors, Manhattan heuristic, deterministic tie-break). Also recorded in `blueprints/blueprint-sections/BP-04-navigation-pathfinding.md` and `blueprints/CHANGELOG.md`. |
| D-FSM-01 | No node FSM for AI — the enum + GOAP data-FSM stands | The handbook's node-FSM shape (one child node per state with `enter()`/`exit()`/`physics_update()`) cannot live in the sim layer: AI state (`scripts/sim/ai/enemy_ai.gd`, `ai_coordinator.gd`, `squad_tactics.gd`) is RefCounted data per D-018, and a node FSM would force the sim to own Nodes. The GOAP planner + enum states are the standing design; converting them buys no behavior change. |
| D-COMMENTS-01 | Concise explanatory comments are allowed in `.gd` files (RULES.md §3.2) | The absolute zero-comment law was already violated 368 times in `scripts/` alone by merged PRs (including PR-G #20) — the comments carry real rationale (invariants, cross-references). Deleting them to satisfy the letter of the rule would destroy documentation; the rule now permits short "why" comments and forbids only stubs and commented-out code. The `HYGIENE_COMMENTS` gate in `tools/build_release.ps1` and Recipe A in `blueprints/GOD-TIER-MASTER-PLAN.md` were retired with it. |

---
