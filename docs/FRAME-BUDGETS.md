# Frame Budgets — TacPlan Shooter

PF-A (profiling audit 2026-12-05, fixes P-M1/P-M2; D1). The measurement
surface for every frame-budget claim in this repo: a debug-only HUD, a
1 Hz sampler, a CSV logger, and a headless harness.

## Budgets (targets — not measurements)

Pack 1 numbers, with the C6 draw-call reconciliation (100 target /
150 hard ceiling). Nothing in this table is a measured result until a
device run exists (see Step 0 below).

| Quantity | Target | Hard ceiling | Source |
|---|---|---|---|
| `TIME_PROCESS` (CPU frame time) | < 6 ms | — | Pack 1 |
| Individual frame spike | — | > 12 ms is a spike (counted, shown red) | Pack 1 |
| GPU time (`gpu_ms`, when live) | < 10 ms | — | Pack 1 |
| Draw calls (`RENDER_TOTAL_DRAW_CALLS_IN_FRAME`) | < 100 | 150 | Pack 1 + C6 |
| Orphan nodes (`OBJECT_ORPHAN_NODE_COUNT`) | 0 | 0 (any orphan is red) | Pack 1 / PF-A harness |
| `MEMORY_STATIC` headless plateau (load/unload cycle) | ≤ 1 MiB growth | < 220 MB absolute | PF-B / PF-A harness |
| FPS cap | 30 planning / 60 execution (45 eco, 120 high-refresh max) | — | `PowerGovernor` / `SimClock` |

## Step 0 — C11 device verification: PENDING

**No measured baseline exists yet.** The GPU timer path
(`RenderingServer.viewport_set_measure_render_time` /
`viewport_get_measured_render_time_gpu`) is a RenderingDevice-path
feature, and whether it returns real values or 0 under this repo's
`gl_compatibility` renderer cannot be established from this VM. The
required device run (Glenn / device owner, Moto G 2025 debug export):
run a scratch build that enables the timer and prints the GPU time
over 60 frames of the 3D view; record real ms values, or 0/constant.

The code already implements the audit's decision rule, so either
outcome is handled without a code change:

- **Timer returns real, varying values** → `gpu_ms` is live with the
  < 10 ms budget; the HUD shows the GPU row, the CSV carries ms.
- **Timer returns 0 / a constant** → `gpu_ms` is logged as
  `n/a (unavailable under gl_compatibility)` and the HUD omits the GPU
  row (shows an explicit `n/a` line). The CPU-side monitors are the
  gate. A silent 0 is never presented as a measurement.

`FrameTelemetry` implements this as a 60-frame probe: 60 consecutive
identical GPU readings (0.0 or any stuck constant) declare the timer
unavailable; a varying non-zero reading declares it live. Headless,
the dummy renderer measures 0 GPU cost, so the harness asserts `n/a`
there — GPU/draws assertions are device-QA only (PF-H).

The Session 18 BLU B160V SurfaceFlinger snapshot (median 33.67 ms,
p95 50.52 ms, recorded in `blueprints/CHANGELOG.md`) is **not** a
frame-budget baseline: it is presentation intervals, not framestats —
no phase, no draws, no orphans, no renderer — and is not quoted as
one anywhere in this document.

## Enabling the HUD

Debug builds only. The HUD is never mounted in release builds, and
`FrameBudgetHud.set_enabled()` refuses outside debug builds.

- CLI: run with `--frame-hud` (user arg, same pattern as
  `splash_screen.gd`).
- Or set `"frame_hud": true` in the settings file
  (`ThemeManager.load_settings()`, default `false`).

When off, the telemetry node is dormant: no sampler running, no file
writes, zero effect on the game. When on, the overlay (top-left)
shows live values at 1 Hz with warn colours: draws ≥ 100 amber /
≥ 150 red, orphans > 0 red, `TIME_PROCESS` ≥ 6 ms amber,
spikes > 12 ms red, `gpu_ms` ≥ 10 ms red when live.

## Reading the CSV

One row per second while the HUD is on, written to
`user://frame_telemetry_<scene>_<unix_timestamp>.csv` (local only,
see Privacy below):

```
t_s,fps,frame_ms_p50,frame_ms_p95,frame_ms_max,spikes_gt_12ms,cpu_ms,physics_ms,draws,orphans,static_mb,gpu_ms,governor_tier,max_fps
```

- `frame_ms_*` / `spikes_gt_12ms` come from direct per-frame timing
  (`Time.get_ticks_usec()`), because `TIME_PROCESS` is a 1 Hz rolling
  max and cannot see individual > 12 ms spikes.
- `cpu_ms` / `physics_ms` are `TIME_PROCESS` /
  `TIME_PHYSICS_PROCESS` in ms; `draws`, `orphans`, `static_mb` are the
  matching `Performance` monitors.
- `gpu_ms` is a number when the timer is live, `n/a` when unavailable.
- `governor_tier` is `SimClock.current_tier` (the `PowerGovernor`
  tier of the last applied FPS cap: `planning`, `critical_saver`,
  `eco`, `nominal`, `high_refresh`); `max_fps` is `Engine.max_fps`.

## Headless harness

`tests/frame_budget_harness.gd` (same pattern as
`tests/perf_stress_harness.gd`): loads `scenes/planning.tscn`, steps
60 frames, tears it down, and asserts `OBJECT_ORPHAN_NODE_COUNT == 0`
after teardown with no leak across the cycle, the `MEMORY_STATIC`
plateau, and that the sampler produces a live snapshot reporting
`gpu_ms` as `n/a` headless. Prints
`[FRAMEBUDGET] RESULT PASS|FAIL` and exits 1 on failure.

CI step (new step after the perf step in
`.github/workflows/headless-ci.yml`, gated by the existing
`tools/ci_gate.sh` on `"[FRAMEBUDGET] RESULT PASS"`):

```
timeout 180 stdbuf -oL -eL ./bin/godot --headless --path . --script res://tests/frame_budget_harness.gd 2>&1 | tee framebudget.log || true
bash tools/ci_gate.sh framebudget.log "[FRAMEBUDGET] RESULT PASS"
```

**Status: PENDING.** The workflow file cannot be edited via the API
token used for this PR (403 on `.github/workflows/*`); the exact
step is staged for Glenn's browser at
`~/workspace/tacplan-packaging-wave/browser/frame-budget-ci-step.yml`
in the author's workspace. Until it lands, acceptance criterion (4)
(harness passes in CI) and the negative control (deliberately
introducing an orphan flips the job to FAIL) are **not verified** —
do not claim them as verified.

## Files

- `scripts/debug/frame_telemetry.gd` — sampler (`class_name
  FrameTelemetry`); 1 Hz `snapshot_ready` signal; the `Performance.`
  calls in runtime code live only here.
- `scripts/debug/frame_budget_hud.gd` — debug-only overlay
  (`class_name FrameBudgetHud`).
- `scripts/debug/frame_telemetry_logger.gd` — CSV writer
  (`class_name FrameTelemetryLogger`), `user://` only.
- `scripts/autoload/sim_clock.gd` — `current_tier`, set in
  `_apply_fps_cap()` alongside `Engine.max_fps`.
- `scripts/planning/planning_root.gd` — mounts telemetry + HUD in
  `_ready()` (debug builds only); the scene file `scenes/planning.tscn`
  is unchanged — code-mount follows the view3d / warmup pattern.
- `scripts/ui/theme_manager.gd` — `frame_hud` debug setting
  (default `false`).

## For PF-G (thermal leg)

`FrameTelemetry.snapshot` already carries `gpu_ms` (-1.0 when
unavailable — check `gpu_available` / `get_gpu_ms()`, never the raw
monitor) and `governor_tier`; `SimClock.current_tier` is the tier
source. The sustained-GPU proxy stage reads the rolling snapshots
from this node; no second sampler is needed.

## Privacy

Local, on-device, opt-in diagnostics only. No network, no analytics
SDK, no upload, no change to the repo's stated "zero telemetry,
offline-first" posture (`docs/PRIVACY-POLICY.md`). Telemetry files
live in `user://` on the device and are never transmitted.
