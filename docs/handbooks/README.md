# Handbooks

## Godot 4 Profiling, Mobile Frame Budgets & Asset Optimization — Complete 10-Pack Masterbook

- **File:** `godot4_profiling_mobile_frame_budgets_complete_masterbook.pdf` (1,229,447 bytes, 12 pages)
- **Set:** #58 (Wave 4, set 1 of 5). Closes matrix gap #3 (Godot-side profiling).
- **Source:** Sovereign Engineering Masterbook Series. Real Title/Subject metadata, no date/version metadata.
- **Packs:** 1 Frame Budgets & Monitors · 2 Batching & Renderers · 3 VRAM & Vault Budgets · 4 GDScript Hot-Loop Opt · 5 Shader PSO & Lighting · 6 Async Load & Pooling · 7 Physics & Interpolation · 8 ADB, Perfetto & Thermal · 9 Headless & Vault CI · 10 Gallery, Decoder & Index (22-row decoder, 4 agent prompts, 8 golden rules)
- **Notes:** `~/workspace/research_notes/godot4-profiling-mobile-frame-budgets-master-handbook-notes.md`

### Fit: HIGH — TacPlanShooter is the repo this book is written for

Half the book is already built here; the missing half is all concrete and CI-adjacent. The vault's fit is asset-side only (Pack 3 + Pack 9 linter); no other Glenn repo is a Godot project.

**Already built — do not re-file as gaps:**
- Pack 2 MultiMesh batching at three sites (`scripts/planning/props_placement.gd`, `scripts/view3d/combat_decals_3d.gd`, `scripts/view3d/world_view_3d.gd`).
- Pack 3 ETC2/ASTC: `import_etc2_astc = true` in `project.godot`.
- Pack 8 FPS cap — better than the book: a real dynamic governor (`scripts/autoload/power_governor.gd`) — planning 30 / eco 45 / nominal 60 / high-refresh 120, applied via `Engine.max_fps` (`scripts/autoload/sim_clock.gd:93`). Battery-tier based, not thermal based.
- Pack 9 headless harness half-built: `tests/perf_stress_harness.gd` (600-tick sim pass, 8,000 µs median budget, `quit(1)` on failure) — but it measures sim-step µs only, not frame budget.
- Pack 4 hygiene good: zero `get_node(` calls anywhere in `scripts/`.

**Missing — the audit surface:**
- Pack 1: zero `Performance.` monitor hits anywhere — no frame-budget HUD, no CSV logger, no orphan assertion. Prompt 1 is a greenfield build.
- Pack 9: the CI gate doesn't bite — every headless harness step in `headless-ci.yml` ends in `|| true`, so a `[PERF] FAIL` line never fails the job.
- Pack 6: threaded loading specced (UI-UX-POLISH blueprint), `scenes/loading.tscn` exists, zero `load_threaded_request` hits in code.
- Pack 8: no device QA — zero `gfxinfo` / `perfetto` / `renderdoc` / `scaling_3d` hits; no Moto G p50/p95/p99 record exists.
- Pack 7: N/A by architecture — no 3D physics bodies, deterministic grid sim. Do not file physics findings against the sim tick.

### Corrections to the book (verified)

- **C1** Ubershaders + pipeline precompilation landed in **4.4, not 4.3+**, Forward+ and Mobile renderers only — inert under `gl_compatibility`, which is what this repo ships. The manual 2-frame warmup is the only tool here.
- **C2** The Pack 5 warmup snippet cannot work as printed: the quads must be inside a camera's frustum (hidden behind the loading-screen overlay), not "offscreen".
- **C3** Pack 9's `--frames 300` flag does not exist — the real flag is `--quit-after N`. Unknown CLI args are silently ignored, so the printed command would soak until the script's own `quit()` — and forever if that path is missed.
- **C4** Jolt is opt-in, not automatic: built in from 4.4, default only for new 3D projects from 4.6. This repo (Godot 4.7.2) still runs GodotPhysics, and has zero 3D bodies anyway.
- **16 KB floor corrected:** 4.5 (NDK r28b), per this repo's own `export_presets.cfg` — corrects set #5's "4.4+" claim wherever it is quoted.

### Decisions (Glenn's call)

- **D1** Adopt Prompt 1 (frame-budget HUD + CSV logger)? Gate on C11 first: verify the GPU timer returns real values under `gl_compatibility` on a Moto G export — if it returns 0, build on the CPU-side monitors only.
- **D2** Extend `perf_stress_harness.gd` into the Pack 9 soak gate (orphans, MEMORY_STATIC, draw calls) and make it bite — drop the `|| true` or add a log-scanning fail step.
- **D3** Vault Prompt 2 linter: extend `tools/verify_assets.py` (2048 px / VRAM-mode / 5,000-tri / uncompressed-WAV-BGM rules), don't build a second tool.
- **D4** Build the threaded loading screen (specced, `loading.tscn` exists, zero `load_threaded_request` in code)?
- **D5** Jolt: explicitly decline for TacPlanShooter (no 3D bodies, grid sim) rather than leaving Pack 7 as an open suggestion.
- **D6** Add the thermal leg to PowerGovernor (`scaling_3d_scale = 0.75` on thermal warning / sustained GPU > 13 ms, drop to 30 FPS)?
- **D7** Device QA on the Moto G (Pack 8) — first-ever `dumpsys gfxinfo framestats` + Perfetto run; resolve the C10 profileable caveat for the release preset first.
- **D8** PSO warmup: build the corrected version (in-frustum, behind the loading overlay), scoped to the 3D greybox materials + particles.
- **D9** Vault `.import` `vram_texture: false`: keep for UI themes, add a per-category flag so HD-2D packs get VRAM compression.
- **D10** Version-floor record: pin profiling advice to TacPlanShooter's 4.7.2; the vault's 4.0 contract does not inherit ubershader/Jolt/QOA-default advice without a contract bump.
