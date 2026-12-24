# SESSION_HANDOFF.md — Cold Start Entry Point
> **READ THIS FILE FIRST in every new session.** Then read **`RULES.md`** (mandatory law), then `CURRENT_STATE.md`, `CHECKLIST.md`, then the relevant BP section.

**⬅️ RULES FILE (MANDATORY READING, position 2):**
- Path: `C:\TacPlan Shooter\RULES.md`
- Contains: working-directory and signing rules, technical laws, and verification gates.
- **If any document contradicts RULES.md, RULES.md wins.**

**Last updated:** 2026-12-23 (CP-115–CP-119 headless/localhost reconciliation on uncommitted `fix/patrol-replay-audio`; physical Android/Wi-Fi QA still pending)
**Repo:** [GhostMan612/TacPlanShooter](https://github.com/GhostMan612/TacPlanShooter) · `main` (fix branch local/uncommitted)
**Source document:** `blueprints\Tactical Android Game Development.rtf` → canonical text at `blueprints\architecture-blueprint-source.txt`
**Godot:** 4.7.2.stable (`C:\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe`) for headless gates & Route A export.

---

## Project in one paragraph

**TacPlan Shooter** — a pure top-down tactical planning game for Android in **Godot 4** (Compatibility/OpenGL ES renderer): the Rainbow Six (1998) pre-mission planning loop with NO first-person shooting. Players draw insertion routes, set stances/go-codes/tactical actions/fields of fire on a blueprint map, then commit and watch a deterministic simulation execute the plan frame-perfectly. Replay scrubbing via Command Pattern + fixed-tick reset-and-feed.

## Where we are (TL;DR)

All shipped plans are implemented and green: Wave 2 phases A–E (CP-105–CP-109) and GOD-TIER P2–P5 (CP-111–CP-114). The app now includes live hostage rescue/ROE, CQB door tools and ghost preview, squad doctrine with a full loadout-to-sim bridge, 8-dir sprites with 3D hostages and a touch FoF cone, replay portability, Campaign/Armory/Prep, 2-Player, and Android 16 release auditing. The full Section 5 headless battery plus every phase harness passes; `ci_gate.sh` gates are green on combined UTF-8 logs.

**All gates PASSED**: CP-110 (Godot **4.7.2-stable**, arm64 `PT_LOAD = 0x4000`, both auditors PASS, OP-09 p50 2789 µs <= 8000 µs) and CP-104D (USER confirmed on-device replay save/import/watch/scrub). Gold Master is clear for the USER-owned signed `.aab` via `tools/build_release.ps1`. The 2026-12-23 remediation pass (CP-115–CP-119) is verified headlessly and over two-process localhost LAN on local `fix/patrol-replay-audio`; it is **not committed** and still needs Glenn's review plus physical Android touch/visual and two-device Wi-Fi playtesting.

**Glenn is the only merge authority:** work lands as ready PRs; nothing commits, pushes, or merges without his explicit word (RULES.md §1.1, §5.2).

- **Session 21 (`CP-074`, `CP-075`, `CP-102` ✅ PASSED):** Shipped interactive `ArmoryScreen` RP unlocks + `ProgressionSave`, 5-tab `MissionPrepScreen` (`scenes/prep.tscn` — `BRIEF`/`INTEL`/`ROSTER`/`KIT`/`SQUAD` deploying 2–4 operatives with weapon caliber, armor class, heartbeat sensor, and squad colors), live `TapInController` cell-redirect during Execution (`-1 CP`, `REL AI`, deterministic `override_stream` replay), and 2-Player Co-Op/PvP (`TitleScreen` 7/7 enabled -> `scenes/two_player.tscn` / `TwoPlayerScreen` Pass-and-Play blind SHA-256 `CommitReveal` + `LockstepSession` UDP 7600 `create_server`/`connect_on_port`).
- Exported & `apksigner`-verified `builds\TacPlan-debug.apk` (`28,399,175` bytes, `v1`/`v2`/`v3`, `INTERNET` + `ACCESS_NETWORK_STATE`) and verified end-to-end on BOTH **Moto G (2025)** (`ZT4222BMWN`, Android 16, `720x1604`) and **BLU `B160V`** (`7040016025040287`, Android 14, `720x1612`) with `0` `godot:E`/`AndroidRuntime:E` logcat errors, plus all 12 headless CI gates green (`HYGIENE_COMMENTS=0`).

## Immediate next actions

1. Glenn: review the uncommitted `fix/patrol-replay-audio` diff (stage by explicit path only; nothing is committed/pushed/merged). Then USER-build/install and confirm on-device: touch route drawing/tapping, AUTO on multi-floor maps, Tap-In near stairs/doors, follow/manual cameras, campaign retry after KIA/defeat, and LAN over Wi-Fi (launch acknowledgement, in-match Tap-In/go-codes, disconnect handling, simultaneous result screens).
2. USER: build/install the Session 42 parity build and confirm on-device: CLEAR (`CLR`) node-menu mode, `WAIT A` amber SquadHud pill flipping to the operative mode on go-code issue, and the 3D `ALPHA GO — …` callout. CP-110's artifact and headless performance gates passed; device 60 Hz timing remains a separate USER observation gate.
2. CP-104D re-verified 2026-12-06 on Moto G (`ZT4222BMWN`): OP-01 → `SAVE REPLAY` → Replay Vault `WATCH` hash-exact → scrub 182→91→182, `godot:E`/`AndroidRuntime:E` = 0 (after the FogLayer connect guard). BLU `B160V` visual sign-off completed 2026-12-07 (`7040016025040287`): non-black v1.0.0 Title and in-mission 2.5D / `CLEAR` node-menu / `SquadHud` pill captures at `screenshots\v110_final_blu_title.png` and `screenshots\v110_final_blu_in_mission.png`; logcat clean except the known harmless PowerVR RGBAFloat→RGBAHalf warning — dual-device visual QA 100% closed.
2. USER: confirm the close-follow EXECUTION camera (42°, `FOLLOW`/`OVERVIEW` toggle), hero-scale sprites and amber lamps on both handsets; screenshots at `screenshots\v110_plan_blu.png` and `screenshots\v110_exec_spacegrunts_blu.png`.
3. Optional 2-device live Wi-Fi match playthrough (`Moto G` <-> `BLU B160V` over UDP `7600`).

## Gotchas / constraints (DO NOT FORGET)

| # | Gotcha |
|---|--------|
| G1 | Renderer LOCKED to `gl_compatibility` desktop+mobile. Forward+ crashes old chipsets; Mobile-Vulkan taxes them. Set once in `project.godot`, never drift. |
| G2 | ALL sim logic in `_physics_process()` @60 Hz. Anything mutating game state inside `_process()` breaks determinism/replay. |
| G3 | Seeded `RandomNumberGenerator` only; seed persisted in snapshot. Global `randi()/randf()/randomize()` FORBIDDEN in sim code. |
| G4 | AStarGrid2D ONLY. NavigationAgent2D/NavPoly banned (float nondeterminism + mobile perf). |
| G5 | NO RVO/local avoidance. Intersecting operative paths collide and halt — that's the design punishing bad timing. |
| G6 | MSAA off EVERYWHERE incl. every SubViewport (`msaa_2d=0` in `project.godot`); Line2D `antialiased=false`; smooth lines via alpha-gradient UV textures. |
| G7 | LOS = rotational sweep-line polygons: 3 rays/vertex (±0.00001 rad), intersection valid iff T1>0 and 0<T2<1, angular sort. Naive 360-ray casting is banned (perf + jagged edges). |
| G8 | Fog via GPU mask (SubViewport high-contrast render + Light2D/shader). Per-tile CPU fog arrays banned. Memory buffer = additive texture @50% opacity. |
| G9 | FPS caps: `Engine.max_fps=30` planning, 60 execution (45 eco / 30 critical-saver / 30 thermal-proxy), restore on exit. Battery law + stage-1 thermal-proxy tier (PF-G); real Android thermal signal is stage 2, pending. |
| G10 | Touch pipeline: decimation threshold (tail preserved) → Catmull-Rom Curve2D Bezier → `get_baked_points()` → Line2D. Raw touch coords never hit pathfinding or rendering directly. |
| G11 | External dirs READ-ONLY: `pathfinder_god`, `Recovery for All`, `Sovereign Nodes`, `sovereign_mantle`, `sovereign_tagger*`. venv-hub ask-first. C:\android & C:\src are tool homes — never restructure. |
| G12 | Agent binary builds are permitted under RULES.md §2 via direct Godot export or Gradle APK assembly in Android Studio; the USER tests artifacts on devices. Never commit binaries. |
| G13 | `blueprints\` is tracked in the remote repo. Stage by explicit path only. |
| G14 | PowerShell 5.1 corrupts UTF-8 round-trips (`Get-Content \| Set-Content`) AND `Set-Content -Encoding utf8` writes BOMs that break `.tscn` headers ("Expected '['" at char 1) — use file tools or BOM-free writes; verify first bytes when parse errors point at char 1. |
| G15 | Godot `--quit` exit codes are NOT a pass/fail signal — CI gates on log markers, never the exit code. NEVER use exit codes as pass/fail — filter logs for `ERROR\|SCRIPT ERROR\|Parse`. Also: `--check-only --script` compiles standalone WITHOUT autoload globals → scripts referencing autoloads fail there by design; the project-level headless boot is the authoritative gate. |
| G16 | First-import class-cache quirk: a brand-new `class_name` referenced by existing scripts fails ONE editor import ("Identifier not declared") — run the import twice before judging. |

## Session-end protocol

1. Update `CHANGELOG.md`; tick `CHECKLIST.md`; flip `CHECKPOINTS.md`; refresh `CURRENT_STATE.md`
2. Rewrite "Where we are" + "Immediate next actions" HERE
3. Commit code by explicit path (never commit `blueprints\`)
