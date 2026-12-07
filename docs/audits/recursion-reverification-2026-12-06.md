# TacPlanShooter Wave-2 — Final Recursion Re-verification

**Date:** 6 Dec 2026 ~18:35 CST
**Repo:** GhostMan612/TacPlanShooter
**Verified HEAD:** `08e75010dd977c865649c2eed70595f9c75f60d4` (REPO_STATE #41 squash merge)
**Method:** remote-only. Tarball of `main` fetched 18:31 CST
(`~/workspace/tacplan-packaging-wave/recursion/main.tar.gz`, 535 files) +
`gh api` contents/pulls/actions reads. Local clone never touched.
**Result: 47 / 52 PASS, 5 FAIL.** No code changes, no PRs, no merges.

## Merge-commit CI on 08e75010 — GREEN

- Headless CI run **47722876511** — completed/success
- MP Lobby CI run **47722876518** — completed/success
- Check-runs on the commit: `headless` completed/success, `mp-lobby` completed/success
- Bonus: PF-K merge-commit CI on `d3d986f4` (flagged "pending" in REPO_STATE at
  time of writing) is now also green: 47721597464 + 47721597503.
- 0 open PRs. Rate limit fine (4925 remaining at end).

## Merge SHAs (all 9 verified via pulls API — PASS)

| PR | Merge commit | Type |
|---|---|---|
| #32 PF-C | `7efc1bcb00f23f37ada14db88de269c1b3a1b0a3` | squash |
| #33 P1 | `8f91cb80882187e4b67d75b440bd8fceebbdd293` | squash |
| #34 PF-A | `9c297542bc80108db80dd8118f001da0a4d8caa6` | squash |
| #35 PF-G | `11d2e68dc62696aeb377fe955d8c339ba4cbfa25` | squash |
| #36 PF-J | `fadd6c57a21a3c35c39b88286693f986bce61853` | squash |
| #37 PF-I | `bed8651adfa3da1dbd636a0677a331b23fc8e162` | squash |
| #38 PF-D | `d116a9e423d532831717b96ddcab3ee0700ea13b` | **true two-parent merge (2 parents verified)** |
| #40 PF-K | `d3d986f413841ced49e3727be422962be432854d` | squash |
| #41 REPO_STATE | `08e75010dd977c865649c2eed70595f9c75f60d4` | squash |

`4750a1bf` (direct-to-main FogLayer replay guard + CP-104d docs) is contained
in `08e75010` (compare: ahead 7, behind 0).

## Item checklist

### PF-A — 5/7 PASS
- PASS `scripts/debug/frame_telemetry.gd`, `frame_budget_hud.gd`,
  `frame_telemetry_logger.gd`, `tests/frame_budget_harness.gd` all present.
- PASS `gpu_ms` n/a fallback: sentinel `-1.0`, `frame_telemetry.gd:127`
  returns `"n/a"`, `frame_budget_hud.gd:95` shows
  `"n/a (unavailable under gl_compatibility)"`, logger writes `"n/a"`
  (`frame_telemetry_logger.gd:47`), harness asserts n/a headless
  (`tests/frame_budget_harness.gd:116`).
- PASS HUD mounted from `planning_root.gd:245-252` (plan-allowed alternative to
  the `planning.tscn` one-liner), `frame_hud` setting defaults `false`
  (`theme_manager.gd:79`).
- PASS `sim_clock.gd:20` exposes `current_tier`, set at `:123`.
- PASS `docs/FRAME-BUDGETS.md` exists; Step 0 recorded PENDING (`:23`).
- **FAIL — CI framebudget step absent.** No `framebudget`/`FRAMEBUDGET` hit
  anywhere in `.github/workflows/headless-ci.yml` or repo-wide outside the
  harness itself. Plan acceptance (4) + negative control therefore
  unverified. Known/workflow-blocked: step YAML staged at
  `~/workspace/tacplan-packaging-wave/browser/frame-budget-ci-step.yml`;
  honestly recorded open in REPO_STATE ("PF-A Step 0 + CI step").
- **FAIL — `Performance.` outside `scripts/debug/`.**
  `scripts/autoload/thermal_source.gd:165` reads
  `Performance.get_monitor(Performance.TIME_PROCESS)` directly (PF-G's
  stage-1 proxy), plus test-only uses in `tests/frame_budget_harness.gd`
  and `tests/perf_stress_harness.gd` (the latter pre-existing, PF-B).
  Literal violation of PF-A acceptance (5); introduced by PF-G, not by PF-A.

### PF-C — 3/3 PASS (1 device-only item excluded from count)
- PASS 23 texture imports flipped: 22 `compress/mode=2` + `mipmaps/generate=true`
  under `assets/` (the 23rd was `units_and_vehicles_sheet.png`, deleted by
  PF-J) + 6/6 `units_8dir` `.import` files mode 2 + mipmaps.
- PASS Remaining `compress/mode=0` under `assets/` is exactly 11 files: the
  7 SVG UI icons + 4 WAV `.import` files.
- NOT VERIFIABLE REMOTELY (excluded): visual regression check on Moto G /
  measured VRAM drop — device-only, no claim made.

### PF-D — 6/6 PASS
- PASS 3 shared decal materials + 2 shared meshes
  (`world_view_3d.gd:140-152,636-647`; `_shadow_mesh`/`_ring_mesh` created
  once in `setup()`).
- PASS 3 shared door materials by state (`_build_door_materials()`, `:233-243`).
- PASS 5 archetype materials static-cached (`room_ecosystem_3d.gd:40,184`
  are factories called only by the one-time `_build_archetype_materials()`);
  `build()` frees previous props (`:89-97`).
- PASS Ad-hoc breach flash deleted: `_on_breach_3d` (`:269-279`) calls only
  `vfx.breach()` (pooled light), with a comment recording the decision.
  Only `OmniLight3D.new()` left in the file is the lamps in `setup()` (`:107`).
- PASS `apply_room_culling()` wired into the camera sync path
  (`world_view_3d.gd:568`).
- PASS `vfx_3d.gd` `StandardMaterial3D.new()` count is 4 (≤ 5; was 40).

### PF-G — 6/6 PASS
- PASS Thermal tier: 30 FPS, `vfx_scale` 0.35 (`power_governor.gd:41-42`),
  outranks eco/high_refresh/nominal, loses only to critical_saver.
- PASS 5 s re-evaluation timer mid-execution (`sim_clock.gd:32-35`,
  `wait_time = 5.0`, `timeout.connect(_apply_fps_cap)`).
- PASS `scaling_3d_scale = 0.75` on thermal (`sim_clock.gd:124-126`).
- PASS Wording fixes: CP-109 (`blueprints/CHECKPOINTS.md:52`) and G9
  (`blueprints/SESSION_HANDOFF.md:50`) now say stage-1 thermal-proxy tier,
  real signal stage 2 pending.
- PASS Harness counts verified by direct count: 24 thermal checks
  (`_test_thermal_tier` 9 + `_test_thermal_reevaluation` 8 +
  `_test_thermal_proxy` 7), 41 `_check(` calls total — matches CP-109's
  "24 thermal checks, 41 checks total".
- PASS Hysteresis asserted in harness (`rea_wave2_phase_e_harness.gd:120,123`:
  2 s cool-down does not exit, 30 s sustained cool-down exits).

### PF-I — 4/4 PASS
- PASS Linter constants: `MAX_TEXTURE_SIDE_PX = 2048`, `VRAM_COMPRESS_MODE = 2`,
  `MAX_MESH_TRIS = 5000` (`tools/verify_assets.py:63-67`).
- PASS Duplicate-blob SHA-256 check is a hard failure (`:442-460`,
  `dup_groups` feeds `failures`, `sys.exit(main())` at `:576`).
- PASS Audio budget: total ≤ 10 MB, no single WAV > 5 MB (`:65,461-474`).
- PASS CI wiring: `python3 tools/verify_assets.py --game` runs with no
  `|| true` at `headless-ci.yml:71` and `:196` (fails the job on nonzero exit).

### PF-J — 3/4 PASS
- PASS 29 files gone, all absent from the tree: 3 duplicated tilesets
  (`addons/tacplanshooter_hd/tilesets/spacegrunts_25d_tileset{,_n,_expansion}.png`),
  `assets/sprites/units_and_vehicles_sheet.png` + `.import`, 2 dead shaders
  (`tactical_25d_atmosphere`, `tactical_flashlight_cone`) + 2 `.uid`,
  10 placeholder WAVs (`blip_02..04`, `squelch_02..08`) + 10 `.import`.
- PASS 6.38 MB saved: PR #36 arithmetic nets 6,378,920 bytes; REPO_STATE's
  independent first-parent-tree sum is 6,380,261 bytes (sub-KB variance,
  documented in the snapshot itself). Both round to 6.38 MB.
- PASS References repointed: both canvas `.tres` files and `registry.json`
  point at canonical `res://assets/textures/…`; `props_atlas` removed from
  `registry.json`/`tileset_theme.gd`/`tileset_theme_registry.gd`/harness;
  no code references to any deleted WAV (only the 2 doc hits below).
- **FAIL — WAV `.import` `[params]` reimport (P-m7) not done.** Only 4 of the
  19 remaining WAV `.import` files carry `[params]`; 15 still have none.
  Split out of PF-J per PR #36 ("P-m7 reimport split out"); spec exists at
  `~/workspace/tacplan-packaging-wave/pf-j-wav-reimport-spec.md`; honestly
  recorded open in REPO_STATE ("WAV reimport of the remaining 15 files").

### PF-K — 7/7 PASS
- PASS AI stagger: `update_threats` gated per enemy (`ai_coordinator.gd:65`,
  `GoapPlanner.should_replan`), facts build cached per due tick (`:293,316`).
- PASS Decimation reverted: `_refresh_influence_danger` called unconditionally
  every tick (`ai_coordinator.gd:136`); no `lane_danger` array — the 2
  `lane_danger` hits are the pre-existing `stamp_lane_danger()` function
  (`influence_map.gd:168`, called at `ai_coordinator.gd:502`).
- PASS `distance_squared_to`: exactly 23 hits in `scripts/` — per-file
  breakdown matches PR #40 exactly (sim_world 11, influence_map 4,
  ai_coordinator 3, squad_tactics 2, combat_system 1, operative_token 1,
  tactical_camera_3d 1).
- PASS `[debug]` section in `project.godot:35-37`,
  `debug/gdscript/warnings/untyped_declaration=1`.
- PASS Lookup caching: `_event_bus`/`_tactical_audio` cached in
  `planning_root.gd:114-115`, used per tick (`:380,417`); `_sim_clock`
  cached in `map_renderer.gd:47`, used from `_draw()` (`:125`).
- PASS P-m14 skipped: zero `VisibleOnScreenNotifier` repo-wide in
  `scripts/`/`tests/`; the only `set_process(false)` hits are PF-A's own
  sampler self-disable (`frame_telemetry.gd:84,101`), not VFX idling.
- PASS No "2–3x" magnitude claim anywhere in `scripts/`/`tests/`/`tools/`/
  `docs/FRAME-BUDGETS.md`.

### P1 (Windows packaging) — 6/6 PASS
- PASS `[preset.1]` "Windows Desktop" in `export_presets.cfg:45-80`
  (`export_path="dist/TacPlanShooter.exe"`, `binary_format/embed_pck=true`,
  `binary_format/architecture="x86_64"`).
- PASS `export_presets.cfg.example` preset.1 block byte-identical to the cfg.
- PASS `tools/build_release.ps1:36` builds `"Windows Desktop"` to
  `dist\TacPlanShooter.exe`.
- PASS `tools/package_windows_release.ps1` exists; writes `SHA256SUMS.txt`
  (`:62`), zips exe + pck (`:51`), prints SHA-256 hashes.
- PASS `.gitignore` has `dist/`, `*.exe`, `*.pck` (`:20,24-25`).
- PASS `docs/WINDOWS-EXPORT.md` exists; `docs/RELEASE-SIGNING.md:9` false
  claim corrected (now states no `apksigner`/`jarsigner -verify` call exists).

### Stale-reference sweep — 4/5 PASS
- PASS No code references to deduped tilesets / dead sheet / dead shaders
  (only REPO_STATE's own historical record of the deletion).
- **FAIL — stale deleted-WAV references in docs (2 hits, example code):**
  `blueprints/WO-W2-PHASE-C-AUDIO-HUD-3D-POLISH.md:103`
  (`res://assets/audio/sfx_ui_blip_02.wav`) and `:107`
  (`res://assets/audio/sfx_ui_blip_03.wav`). Blueprint prose, not live code;
  both files were deleted by PF-J.
- PASS No `switch` statement (vault bug class): all `switch` hits are
  identifiers/strings (`switch_system`, `switch_flip`, `CONTROL SWITCH`,
  `switch_col`, "switch to TAP mode"). GDScript has no `switch` statement.
- PASS No `|| true` in `tools/ci_gate.sh` at all; the harness `|| true`
  lines in `headless-ci.yml` are the known cleanup-only S1 set, unchanged.
- PASS No leftover PF-branch markers: zero `TODO`/`FIXME` PF- hits in
  `scripts/`/`tools/`/`tests/`; `PF-A`…`PF-K` comments in code are
  intentional provenance notes, not branch markers.

### REPO_STATE snapshot claims — 3/4 PASS
- PASS Merge table: all 9 SHAs match the pulls API (see table above);
  PF-D two-parent deviation recorded and verified (2 parents).
- PASS Open-items list is honest and complete: PF-E, PF-H, PF-A Step 0 +
  CI step, PF-G stage 2, WAV reimport of 15 files, S1–S4 workflow edits.
- PASS Findings-closed list matches the code verified above, including the
  correction that P-M8 is closed by PF-K (not PF-B).
- **FAIL (minor) — one imprecise sentence:** "PF-K closes P-M8 decision …
  `ai_coordinator.gd` staggers threat/influence/facts work onto the 12-tick
  round-robin" (`docs/REPO_STATE.md:99-101`). The influence-danger refresh
  is NOT staggered — `_refresh_influence_danger` runs every tick
  (`ai_coordinator.gd:136`, unconditional), per PR #40's documented revert.
  The sentence overclaims the stagger's scope.

## Known-open items (not counted as failures — honestly recorded, Glenn-side)

- PF-A Step 0 (C11 GPU-timer device verification) + PF-A CI step — Glenn's
  browser/device.
- PF-E threaded loading — needs Glenn's explicit call (D4).
- PF-H device QA — spec-only, Glenn-side execution.
- PF-G stage 2 (real Android thermal signal via native bridge) — laptop-only.
- P-M10/P-M11 — still open (PF-H scope).
- Audit verdict NOT RECONCILED stands until a re-audit is run (per REPO_STATE).

---

## Addendum — follow-up PR #42 (6 Dec 2026, merged 2026-12-07T03:52:01Z)

Glenn approved the three small follow-ups. PR #42 squash-merged as `4c6787fc` (single parent `08e75010`); head CI green (Headless 47744580187, MP Lobby 47744580104), merge-commit CI green (Headless 47745285561, MP Lobby 47745285689); branch auto-deleted (404-verified); local clone synced to `4c6787fc`.

- **FAIL 2 CLOSED:** `scripts/debug/cpu_process_sampler.gd` (new, 1 Hz TIME_PROCESS sampler owned as a child by ThermalSource) holds the only runtime `Performance.` read; `thermal_source.gd` no longer reads it directly. Design note: routing through FrameTelemetry would have killed the CPU leg in release builds (FrameTelemetry is opt-in/debug-only), hence the sampler.
- **FAIL 4 CLOSED:** blueprint example repoints deleted `sfx_ui_blip_02/03.wav` to surviving canonical `sfx_ui_blip_01.wav`.
- **FAIL 5 CLOSED:** REPO_STATE PF-K sentence corrected — threat sweep staggered; influence-danger decimation tried and reverted.

**New count: 50/52 PASS.** Remaining FAILs: (1) PF-A CI step absent (browser), (3) WAV reimport of 15 files (laptop). Found during review, NOT fixed: `_read_gpu_ms()` reads the FrameTelemetry node with `.get("gpu_ms")`, but the value is exposed as the `get_gpu_ms()` method, not a var — the GPU leg is likely inert in production. Activating it needs its own review + the pending C11 device verification.
