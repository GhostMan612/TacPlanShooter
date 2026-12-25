# CURRENT_STATE.md — Component Inventory Snapshot
**Snapshot date:** 2026-12-25 (Phase GT-5 / CP-124 verified on `feat/gt5-fixed-point-cutover` at commit gate; PR #94, PR #95, PR #96, PR #97 & PR #98 all open and CI-green awaiting Glenn's merge word)

## Reconciliation status (2026-12-25)
- All gates PASSED: Wave 2 CP-105–CP-109, GOD-TIER P2–P5 (CP-111–CP-114), **CP-110** (0x4000 arm64 ELF on 4.7.2), **CP-104D** (USER on-device replay QA), **CP-115–CP-119** (PR #94 `7aa5515`, CI green), **CP-120** (PR #95 `1a45d2a`, Godot **4.8-stable** + Rust `tacplan-sim`, CI green), **CP-121** (PR #96 `274cd49`, `PlanningRoot` `2,744 -> 453` LOC 5-controller split, CI green), **CP-122** (PR #97 `ee1ba21`, zero-crate Rust GDExtension `TacPlanNativeSim` + dual-path `SimBackend` + Android `0x4000` `.so` CI green), **CP-123** (PR #98 `0dd1bc5`, `GT-4` Godot `4.8` `gl_compatibility` 24-slot `Decal` pool + Stage-2 Android hardware thermal + AccessKit metadata & Perfetto runbook, CI green), and **CP-124** (`GT-5` full 47-site `Q16.16`/`BAM16` fixed-point cutover `RULES_REVISION = 3`, `TacPlanNativeSim` `ABI v2`, pure-integer `FpMath`, `LegacyFloatReplay` rev<3 compat, flat POD `RenderSnapshot` `STRIDE = 8`: `cargo test --release` **8/8**, **37/37** headless + **10/10** LAN incl. 5/5 asymmetric Native vs GDScript bit-exact + Route A `0x4000` APK PASS). Engine baseline is Godot **4.8-stable** (`4.8.stable.official.6b1d9928d`, local binary + CI pin).
- Session 42 (N64 R6 parity): `CLEAR` point mode, per-actor `pending_go_code` with 4-squad same-tick dispatcher + `go_code_released` journal/EventBus/audio/3D-callout path, and live `WAIT A` → mode `SquadHud` pills. Local 4.7.2 gates green (parity/determinism harnesses, parse-all, scene smoke, view3d combat, ui polish, release readiness, verify_assets); app version stays `"1.0.0"` per the release-readiness assertion. Device badge QA remains a USER gate.
- Session 44 (CP-104D re-verification): full replay loop re-run on Moto G (`ZT4222BMWN`) with the parity build — OP-01 quick operation → AarScreen `SAVE REPLAY` (`op01_glass_house_t182_24d691`, on-screen `SAVED:` confirmation) → Replay Vault `WATCH` (hash-exact playback) → `ReplayScrubber` dragged 182→91→182 clean; `logcat -s godot:E AndroidRuntime:E` = 0. One defect found and fixed en route: `FogLayer.setup()` double-connected `RenderingServer.frame_post_draw` on replay watch (`godot:E`); `setup()` now guards with `is_connected`. BLU visual re-check pending a physical unlock (biometric prompt); its Session 41 USER confirmation stands.
- All blueprints, plans, work orders and implementation blueprints are tracked in git; `main` tracks `origin/main` (`a0861d9`). PR #94 (`fix/patrol-replay-audio` @ `7aa5515`), PR #95 (`feat/godot-48-turbo` @ `1a45d2a`), PR #96 (`feat/gt2-planning-root-split` @ `274cd49`), PR #97 (`feat/gt3-rust-sim-gdext` @ `ee1ba21`), and PR #98 (`feat/gt4-godot48-native-features` @ `0dd1bc5`) are open and CI-green against `main` awaiting Glenn's merge word. Phase `GT-5` (`CP-124`) is verified and staged on `feat/gt5-fixed-point-cutover` awaiting Glenn's commit/push word.
- 2026-12-23 fix branch: patrol RNG isolation, replay fidelity/scrubbing, LAN protocol v2 with acknowledged launch and terminal result agreement, floor-carrying Tap-In with resume repair, rules-revision-2 floor smoke/gas/sound/recon isolation, campaign profile continuity and defeat grading, plus planning-camera/touch fixes. Headless/localhost evidence is recorded under CP-115–CP-119 in `CHECKPOINTS.md`; Android touch/visual and two-device Wi-Fi checks are still USER gates.
- Wiring audit: 183 scripts / 17 scenes parse clean (`parse_all`), strict asset scan passes with zero failures/warnings, `planning_root.gd` is 453 LOC (`CP-121`), `TacPlanNativeSim` `ABI v2` GDExtension accelerates `GridPathfinder`, `Visibility`, `FpMath` Q16.16/BAM16, and POD `RenderSnapshot` via `SimBackend` (`CP-122`/`CP-124`), `CombatDecals3D` / `ThermalSource` / `UiKit` AccessKit ship Godot `4.8` native features (`CP-123`), and live `scripts/sim/` has `0` float trig/sqrt/normalize/distance sites (`CP-124`).
- Generated `.import` churn was reverted; `screenshots/` and the two art-pack zips are local QA/source artifacts left untracked.

## Repo layout (`C:\TacPlan Shooter\`)

```
├── .gitignore                        ← ignores temporary exports and signing settings
├── RULES.md                          ← canonical operating law
├── CLAUDE.md / AGENTS.md / README.md ← agent & repo guidance
├── project.godot                     ← GODOT 4 PROJECT ROOT — portrait primary (D-009), gl_compatibility, 60Hz, msaa_2d=0
├── export_presets.cfg.example        ← credential-free ARM64 direct export preset
├── android\                          ← gitignored Gradle template (Route B blocked — open android\build when unblocked)
├── scenes\
│   └── planning.tscn                 ← MAIN SCENE: C4I planning terminal (boot.tscn retired S3)
├── scripts\
│   ├── autoload\
│   │   ├── event_bus.gd              ← typed signals only
│   │   └── sim_clock.gd              ← Phase machine, tick authority, FPS caps via SimConstants
│   ├── sim\                          ← PURE RefCounted layer, zero autoload refs (D-018)
│   │   ├── sim_constants.gd          ← single tuning surface (incl. ACTION_FUSE_TICKS, ACTION_COOLDOWN_TICKS, ACTION_MAX_RANGE_CELLS)
│   │   ├── agent_command.gd · command_queue.gd · sim_operative.gd
│   │   ├── greybox_map.gd · sim_world.gd · mission_snapshot.gd
│   │   ├── grid_pathfinder.gd        ← integer-grid A* on GreyboxMap (D-023; accelerated via SimBackend / Rust GDExtension, CP-122)
│   │   ├── fp_math.gd · render_snapshot.gd · legacy_float_replay.gd ← Q16.16/BAM16 integer math, flat POD RenderSnapshot (`STRIDE=8`), rev<3 replay compat (CP-124)
│   │   ├── sim_backend.gd            ← dual-path native Rust TacPlanNativeSim (`ABI v2`) / pure GDScript fallback adapter (`TACPLAN_FORCE_GDSCRIPT`, CP-122/CP-124)
│   │   └── ai\                       ← AAA tactical CPU (`CpuCommander`), GOAP planner (`GoapActions`/`GoapPlanner`), `InfluenceMap`, `SquadTactics`, `EnemyAi`, `AiCoordinator`
│   ├── view3d\                      ← HD-2D 3D view layer (WorldView3D, TacticalCamera3D, cutaway shader)
│   ├── tileset_theme.gd · tileset_theme_registry.gd ← TilesetTheme resource contract + 5-theme registry
│   └── planning\                     ← C4I terminal layer (S2b/S3)
│       ├── grid_util.gd              ← central px↔cell law
│       ├── route_sanitizer.gd        ← decimate 12px (tail kept) → Catmull-Rom Bezier bake 8px (CP-031)
│       ├── plan_board.gd             ← committed routes per operative
│       ├── mission_camera.gd · map_renderer.gd · operative_token.gd
│       ├── planning_controller.gd    ← gesture FSM: OBSERVATION↔ROUTING, per-op lines, focal pinch
│       ├── planning_context.gd · mission_bootstrapper.gd · route_authoring_controller.gd
│       ├── planning_hud_presenter.gd · multiplayer_match_coordinator.gd · replay_playback_controller.gd
│       └── planning_root.gd          ← `PlanningRoot` slim 453 LOC scene orchestrator + delegation facade (CP-121)
├── tests\
│   ├── determinism_harness.gd        ← `-s` SceneTree harness: 14/14 PASS (CP-040 stances, CP-042 tactical actions, CP-043 FoF override added)
│   └── simclock_probe.tscn/.gd       ← CP-020 cap-flip evidence
├── builds\                           ← APK output (gitignored)
├── android_plugin\                   ← Route B Kotlin `TacPlanThermalPlugin` source (text-only; `build/` and `*.aar` gitignored, CP-123)
├── native\                           ← `.gdignore` + Rust `tacplan-sim` Q16.16 fixed-point seed core (`target\` gitignored)
├── blueprints\                       ← governance + BP canon + engine master plans (tracked in the repo)
└── docs\                             ← BUILD-IN-ANDROID-STUDIO.md + PERFETTO-ANDROID-PROFILING.md (CP-123)
```

## External tooling

| Tool | Path | Status |
|------|------|--------|
| Godot engine | `C:\Godot\4.8\Godot_v4.8-stable_win64_console.exe` | ✅ project headless gates and CI baseline: **4.8-stable** (`4.8.stable.official.6b1d9928d`, 36 templates installed); 4.0 & 4.7.2 are historical |
| Rust toolchain | `C:\Program Files\Rust stable MSVC 1.99\` (`rustc`/`cargo` 1.99.0) | ✅ installed (`x86_64-pc-windows-msvc`, `native/tacplan-sim` `ABI v2` 8/8 PASS; Android `.so` target built in Linux CI) |
| Android Studio | `C:\Program Files\Android\Android Studio\bin\studio64.exe` | ✅ installed (`...\jbr` missing `lib\jvm.cfg`; working JBR OpenJDK 25 at `C:\android\Android Studio\jbr`) |
| Android SDK | `C:\android\sdk` (platforms `24,31,33–37`, build-tools `34–37`, NDK `27–30`, `platform-tools`) | ✅ present (lacks API 32 / build-tools 32.0.0 / NDK 23.2.8568313 for Godot 4.0 Gradle) |
| Debug keystore | `C:\android\keystores\tacplan-debug.keystore` | ✅ outside repo |
| Flutter/Dart | `C:\src\flutter` | present — NOT used by this project |
| Python env | `C:\venv-hub` (Python 3.14.x) | use AS-IS; ask before installing into |

## Component health

| Component | Health | Next blocker |
|-----------|--------|--------------|
| Governance docs | 🟢 synced S3 | none |
| Godot project skeleton | 🟢 flat root clean; renderer/60Hz/MSAA=0 locked | none |
| **Deterministic sim core** | 🟢 43-case harness passes, including live replay state, pending commands, and reset isolation | Replay scrub UI |
| **Planning phase v1 (M3)** | 🟢 Catmull-Rom Bezier + wall-graze repair + `DRAW`/`TAP` mode + `0.28s` hold + compact above-map `NodeMenu` + `F1/N` switcher | CP-030 & CP-080 ✅ PASS on BLU B160V |
| **Execution sim v1 (M5/BP-02+BP-04)** | 🟢 `GridPathfinder` A* movement + `USE_STAIRS` multi-floor traversal + adherence + collision-halt + `TacticalVfx` tracers/flashes/rings | CP-050/051/052 & CP-073 ✅ PASS on BLU B160V |
| Visibility/fog (M6/BP-06) | 🟢 Cached, palette-aware per-floor GPU masks with live and last-seen map contacts | CP-061 ✅ PASS on BLU B160V (`PowerVR Rogue GE8300`, `median_ms=33.67`) |
| **5-ft 2.5D engine (M11/CP-103)** | 🟢 `op01` 32x24 compound, WO-subtle planning grid, 5-theme `TilesetTheme` registry, batched MultiMesh floors/walls + Sprite3D actors + waist/near-focus cutaway, 88/52/20 pitch + 90° yaw snap | Visual device pass (Android + desktop OpenGL) remains a USER gate |
| **Tests & harnesses** | 🟢 10 of 12 local headless gates green (`parse_all` 100 scripts / 15 scenes, `scene_smoke`, `determinism_harness`, `aaa_ai_harness`, `meta_progression_harness`, etc.) | CP-074 & CP-075 ✅ PASS headless |
| Enemy AI / mission loop (M7/BP-09) | 🟢 Phase L GOAP + CPU Commander across all floors, `OP-05..OP-10` stair links, `MissionPrepScreen` 2–4 op deployment, `ArmoryScreen` RP unlocks, `TwoPlayerScreen` Pass & Play + LAN UDP 7600, `TapInController` live `-1 CP` override | CP-074, CP-075 & CP-102 ✅ PASS (Moto G + BLU B160V) |
| Audio pass (M9/BP-08) | 🟢 `TacticalAudio` autoload (`Ambient` bus ducking, LP heartbeat on damage, seeded squelch/blips); 16-bit PCM WAVs (`0` import errors); `ui_audio_smoke` PASS | CP-090 ✅ PASS |
| **Android export track (M10/BP-10)** | 🟢 Route A APK (`builds\TacPlan-debug.apk`, `INTERNET` + `ACCESS_NETWORK_STATE`) verified clean (`CP-100`) & live-verified on Moto G (`ZT4222BMWN`) + BLU `B160V` (`CP-101`, `CP-102` ✅ PASS) | Store release signing & optional Route B JDK11/NDK23 |

## Known unknowns / open decisions

- Headless CI and the verified Route A setup use Godot `4.8-stable` with matching templates (`4.8.stable`).
- Package id: `com.tacplan.game` set in `export_presets.cfg` — DECISION D-010 formally open.
- Art style: blueprint-schematic aesthetic assumed; no assets yet.
- Facing is quantized in `Q16.16`/`BAM16` (`RULES_REVISION = 3`, `CP-124`), closing float trig/sqrt/normalize divergence between Native Rust and pure-GDScript `FpMath` (`10/10` local LAN bit-exact); physical Windows `x86_64` ↔ Android `arm64-v8a` Wi-Fi LAN confirmation remains a USER gate.
