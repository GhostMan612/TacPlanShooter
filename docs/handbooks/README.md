# Handbooks

## Godot 4 Profiling, Mobile Frame Budgets & Asset Optimization — Complete 10-Pack Masterbook

- **File:** `godot4_profiling_mobile_frame_budgets_complete_masterbook_v1_2.pdf` (1,236,633 bytes, 12 pages)
- **Set:** #58 (Wave 4, set 1 of 5). Closes matrix gap #3 (Godot-side profiling).
- **Source:** Sovereign Engineering Masterbook Series. Real Title metadata (Subject dropped in v1.1), no date/version metadata.
- **Packs:** 1 Frame Budgets & Monitors · 2 Batching & Renderers · 3 VRAM & Vault Budgets · 4 GDScript Hot-Loop Opt · 5 Shader PSO & Lighting · 6 Async Load & Pooling · 7 Physics & Interpolation · 8 ADB, Perfetto & Thermal · 9 Headless & Vault CI · 10 Gallery, Decoder & Index (22-row decoder, 4 agent prompts, 8 golden rules)
- **Notes:** `~/workspace/research_notes/godot4-profiling-mobile-frame-budgets-master-handbook-notes.md`

### Fit: HIGH — TacPlanShooter is the repo this book is written for

Half the book is already built here; the missing half is all concrete and CI-adjacent. The vault's fit is asset-side only (Pack 3 + Pack 9 linter); no other Glenn repo is a Godot project.

**Already built — do not re-file as gaps:**
- Pack 2 MultiMesh batching at three sites (`scripts/planning/props_placement.gd`, `scripts/view3d/combat_decals_3d.gd`, `scripts/view3d/world_view_3d.gd`).
- Pack 3 ETC2/ASTC: PF-C (PR #32) flipped 23 texture `.import` files to VRAM Compressed + mipmaps, so the flag is no longer inert — but the 7 Dec snapshot reverted the six `units_8dir` `.import` files to Lossless (`compress/mode=0`, `mipmaps/generate=false`, verified live at main `61818fb8`); the asset gate still fails those six on VRAM mode/mipmaps.
- Pack 8 FPS cap — better than the book: a real dynamic governor (`scripts/autoload/power_governor.gd`) — planning 30 / eco 45 / nominal 60 / high-refresh 120, applied via `Engine.max_fps` (`scripts/autoload/sim_clock.gd:93`). Battery-tier based, not thermal based.
- Pack 9 headless harness half-built: `tests/perf_stress_harness.gd` (600-tick sim pass, 8,000 µs median budget, `quit(1)` on failure) — but it measures sim-step µs only, not frame budget.
- Pack 4 hygiene good: zero bare `get_node(` calls anywhere in `scripts/` (verified live — the only repo-wide hit is this README quoting it); the safe form `get_node_or_null` is now used in 11 `scripts/` files (PF-K hot-loop hygiene, PR #40).

**Missing — the audit surface:**
- Pack 1: BUILT by PF-A (PR #34) — `scripts/debug/frame_telemetry.gd`, `frame_budget_hud.gd`, and `frame_telemetry_logger.gd` exist on main; Prompt 1 is no longer a greenfield build. (GPU-leg lookup fix is open PR #43.)
- Pack 9: the CI gate bites for what the harness measures — `ci_gate.sh` fails on empty log, FAIL lines, and missing markers, and requires a `RESULT PASS` line for bare PASS markers (Dec 5 audit §2a disproved the old "doesn't bite" claim). The gap is gate *content*, not bite: the harness measures sim-step µs only, not frame budget.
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

### v1.1 (6 Dec 2026) — Patched

- **File:** `godot4_profiling_mobile_frame_budgets_complete_masterbook_v1_1.pdf` (1,230,145 bytes, 12 pages)
- **Change sites:** exactly 3, all in Packs 5 and 9; everything else byte-identical (decoder, prompts, golden rules, Packs 1–4, 6–8, 10 unchanged). Delta track, not a full re-audit.
- **C1 FIXED** — Pack 5 §2 ubershader row now reads "Ubershaders (Godot 4.4+, Vulkan/Mobile Only)" with "inert on gl_compatibility" stated in-book; the "second launch 100% hitch-free" absolute claim is gone.
- **C2 FIXED** — Pack 5 §1 warmup step 1 now places tiny warmup meshes INSIDE the active camera frustum (behind UI overlay). Residual caveat **N1**: the snippet *code* is unchanged — still `mi.position = Vector3(0, 0, -2)` + `add_child(mi)` with no camera creation/verification — so a builder copying it verbatim onto a 2D loading screen still warms nothing. Carried as a build requirement under D11, not a new book error.
- **C3 FIXED** — Pack 9 §1 soak command is now `--quit-after 300`, safe to paste.
- **C4 STILL WRONG** — Pack 7 untouched; "Godot 4.4+ ships built-in Jolt" still printed with no opt-in / no 4.6-default note. Keep attaching the Jolt opt-in correction to every Pack 7 citation; D5 (explicitly decline Jolt for TacPlanShooter) stands.
- **C9** VRAM arithmetic still correct (Pack 3 identical). **N2** — v1.1 dropped the Subject metadata v1.0 carried (Title + Author only now).

### v1.2 (7 Dec 2026) — Drive revision

- **File:** `godot4_profiling_mobile_frame_budgets_complete_masterbook_v1_2.pdf` (1,236,633 bytes, 12 pages)
- **Change sites:** release-packaging wording only (AAB vs listing bundle, PAD, `play_store_compliant` real-AAB + zipalign gate, manifest + signing). Text diff v1.1 → v1.2 is 27 lines; all packs otherwise identical.
- **C4 STILL WRONG** — Pack 7 untouched; "Godot 4.4+ ships built-in Jolt" still printed with no opt-in / no 4.6-default note. D5 (explicitly decline Jolt) and D12 stand.
- **N1 STILL OPEN** — Pack 5 §1 warmup snippet code unchanged; still no camera creation/verification. D11 (camera-guarantee requirement) stands.
- Version is filename-only: neither PDF's text carries a version string. Placed v1.1 was hash-verified byte-identical to Drive's v1.1 (SHA-256 `cdc23c15…`) before replacement.

### New decisions (Glenn's call)

- **D11** Adopt the v1.1 warmup step-1 wording for the D8 build, keeping the camera-guarantee requirement from N1 (warm up under the 3D scene's camera or a warmup SubViewport; assert a PSO compile happened).
- **D12** C4 still wrong: keep attaching the Jolt opt-in correction to every Pack 7 citation. D5 stands unchanged.
- **D13** Delta track, not a full re-audit — verify C1/C2/C3 closed, carry C4/N1/N2 forward.

## Godot 4 — Complete 4-Pack Masterbook

- **File:** `godot4_complete_masterbook_v1_1.pdf` (867,201 bytes, 14 pages)
- **Set:** Drive "Godot 4 Cheat Sheets (4-Pack)" (7 Dec inventory #23). Placed file is the combined v1.1.
- **Source:** Sovereign Engineering Masterbook Series.
- **Packs:** 1 UI, Menus & HUDs · 2 Shaders, Lighting, Particles & Audio · 3 Architecture, Signals, Resources, FSMs & Save-Export · 4 Visual Node Gallery & Prompt-Builder.
- **Fit: HIGH** — the core engine reference for this Godot 4.7.2 repo. Carries Godot D11's v1.1 warmup wording and the 4.5 (NDK r28b) 16 KB floor as placed content; the repo's determinism/RNG rules currently live only in AGENTS.md/RULES.md (TP-15).

## Testing & QA — Complete 10-Pack Masterbook

- **File:** `testing_qa_complete_masterbook_v1_2.pdf` (1,601,566 bytes, 21 pages)
- **Set:** Drive "Testing & QA Master Cheat Sheets (4-Pack)" (7 Dec inventory #50). Placed file is the 10-pack complete edition v1.2 (supersedes the 4-pack handbook).
- **Source:** Sovereign Engineering Masterbook Series.
- **Packs:** 1 Test Pyramid, Unit Testing & Test Doubles · 2 Integration, Contract, DB-API & Flow Testing · 3 E2E, Compose UI, ADB Device QA & CI Gates · 4 Visual Testing Gallery, Decoder & Master Index.
- **Fit: HIGH** — TP-17. QA D15 (one JSON per run at `docs/qa/runs/<date>_<sha>.json`) has no placed book behind it and no `docs/qa/` on main.

## Open-Source Licensing, Commercial Compliance & SBOM Governance — Complete 10-Pack Masterbook

- **File:** `oss_licensing_compliance_sbom_masterbook_v1_2.pdf` (1,502,228 bytes, 12 pages)
- **Set:** Drive "Open-Source Licensing, Commercial Compliance & SBOM Governance (10-Pack Masterbook)" (7 Dec inventory #41). Placed file is the combined v1.2.
- **Source:** Sovereign Engineering Masterbook Series.
- **Packs:** 1 License Taxonomy & Commercial Matrix · 2 Copyleft, Linking, IPC & Clean Room · 3 AI Models, Weights & Research-Only Traps · 4 Fonts, Maps, Audio & Creative Commons Assets · 5 Android AboutLibraries, Native .so · 6 Python/C++/Godot Polyglot Auditing · 7 SBOM CycloneDX 1.7 / SPDX 3.0 / CISA 2026 · 8 Dual Licensing, NOTICE & Commercial Editions · 9 CI License Policy Gates & SBOM · 10 Master Index, Decoder & Compliance Gallery.
- **Fit: HIGH** — TP-1 (BLOCKER). No repo license; gates all OpenXcom/OpenApoc GPL-3.0 reuse. Packs 2 (copyleft/linking/clean-room) and 9 (CI license gates) are the directly applicable packs.

## Media Processing & FFmpeg — Complete 4-Pack Masterbook

- **File:** `media_ffmpeg_complete_masterbook_v1_1.pdf` (750,683 bytes, 9 pages)
- **Set:** Drive "Media Processing & FFmpeg Cheat Sheets (4-Pack)" (7 Dec inventory #31). Placed file is the combined v1.1.
- **Source:** Sovereign Engineering Masterbook Series.
- **Packs:** 1 FFmpeg Core Pipeline, Containers & Codecs · 2 Audio Processing, Loudness, ID3 Tags & Cover Art · 3 Video Filters, filter_complex, GPU Accel & HLS · 4 Visual FFmpeg Pipeline Gallery & Master Index.
- **Fit: HIGH** — TP-18. WAV reimport is stopped as laptop-only (4 surviving WAV `.import` files carry `[params]` with mode=0 PCM vs the editor's QOA default; all 15 remaining uids are invalid hand-made values). Pack 2 (audio/loudness) is the directly applicable pack.

## Android Gradle KTS, NDK & 16 KB Compliance — Complete 10-Pack Masterbook

- **File:** `android_gradle_kts_ndk_16kb_complete_masterbook.pdf` (1,857,423 bytes, 21 pages; no version in source filename)
- **Set:** Drive "Android Gradle KTS, NDK & 16 KB Compliance Cheat Sheets (10-Pack)" (7 Dec inventory #4).
- **Source:** Sovereign Engineering Masterbook Series.
- **Packs:** 1 Gradle KTS Architecture, Version Catalogs & Lifecycle · 2 Build Types, Product Flavors & Dual-Edition Apps · 3 Dependencies, BOMs, KSP & Multi-Module Convention Plugins · 4 R8 Shrinking, ProGuard Rules, Resource Shrinking & Retrace · 5 Android NDK, CMake Integration, ABIs & Native Packaging · 6 Google Play 16 KB Page-Size Compliance · 7 APK vs AAB Signing, Play App Signing & Bundletool · 8 Gradle Build Performance, Config Cache & Disk Isolation · 9 GitHub Actions Android CI-CD, 16 KB Gates & Play Tracks · 10 Master Index & Visual Gallery.
- **Fit: MEDIUM-HIGH** — the export presets cite "4.5 (NDK r28b)" with no placed book behind it (TP-15). Packs 5 (NDK/CMake/ABIs) and 6 (16 KB compliance) are the directly applicable packs; Pack 9 covers the Android CI gates.

## Git & GitHub Actions CI-CD — Complete 10-Pack Masterbook

- **File:** `git_github_actions_cicd_masterbook_v1_1.pdf` (1,608,836 bytes, 20 pages)
- **Set:** Drive "Git & GitHub Actions CI-CD Cheat Sheets (4-Pack)" (7 Dec inventory #22). Placed file is the 10-pack complete edition v1.1 (supersedes the 4-pack handbook).
- **Source:** Sovereign Engineering Masterbook Series.
- **Packs:** 1 Git Mastery, Branching, Undo Rescue & gh CLI · 2 GitHub Actions Core, Workflows, Matrix & Caching · 3 CI-CD Security, OIDC, Reusable Workflows & Releases · 4 Git & GitHub Actions Visual Gallery, Prompt-Builder & Index.
- **Fit: HIGH** — TP-19/TP-20. Duplicate workflow runs, unpinned curl, `|| true` harness lines; the token lacks workflow scope, so workflow edits are browser-only. Packs 2 (Actions core) and 3 (CI-CD security/OIDC/releases) are the directly applicable packs.

## Windows Desktop Packaging — Complete 10-Pack Masterbook

- **File:** `windows_desktop_packaging_complete_masterbook.pdf` (1,827,629 bytes, 21 pages; no version in source filename)
- **Set:** Drive "Windows Desktop Packaging Cheat Sheets (10-Pack)" (7 Dec inventory #56).
- **Source:** Sovereign Engineering Masterbook Series.
- **Packs:** 1 Windows Packaging Landscape (ZIP, Inno, MSIX & WiX) · 2 MSVC CMake Release Builds, DLL Dependencies & Portable ZIPs · 3 Inno Setup Mastery · 4 MSIX Packaging, AppxManifest.xml & Microsoft Store · 5 Windows Code Signing, SmartScreen & Timestamping · 6 Packaging Flutter Windows, Python & Godot 4 Exports · 7 Windows Paths, AppData, Long Paths, DPI & UAC · 8 Automated Updates, SHA-256 Checksums & GitHub Releases · 9 GitHub Actions Windows CI-CD, WinGet & Sandbox Smoke · 10 Master Index & Visual Gallery.
- **Fit: HIGH** — the repo has a live Windows Desktop preset (`[preset.1]`, PR #33) and a pending first release (signing, WinGet). Packs 5 (code signing/SmartScreen) and 9 (Windows CI-CD, WinGet) are the directly applicable packs; Pack 6 covers Godot 4 exports.

## ZDoom-GZDoom, ZScript, ACS & UDMF Modding — Complete 10-Pack Masterbook

- **File:** `zdoom_gzdoom_zscript_acs_udmf_complete_masterbook.pdf` (1,426,361 bytes, 12 pages; no version in source filename)
- **Set:** Drive "ZDoom-GZDoom, ZScript, ACS & UDMF Modding (10-Pack Masterbook)" (7 Dec inventory #58).
- **Source:** Sovereign Engineering Masterbook Series.
- **Packs:** 1 PK3 Layout, GZDoom & UZDoom 2026 · 2 ZScript Actors, States & Lifecycle · 3 EventHandler, Thinker, Play & UI Scope · 4 BaseStatusBar, MENUDEF & CVARINFO · 5 UDMF, Procedural TEXTMAP & 3D Floors · 6 ACS, acc, LOADACS & ZScript Bridge · 7 ZMAPINFO, Episodes, DoomEdNums & IPK3 · 8 SNDINFO, Sprites, GLDEFS & MODELDEF · 9 PK3 Packaging, CI, Profiling & QA · 10 Master Index, Decoder & Modding Gallery.
- **Fit: THEMATIC ONLY** — TacPlanShooter is Godot, not GZDoom; placed on Glenn's "place everything everywhere" call (8 Dec 2026). The design steals are real (tactical shooter, grid sim, Doom-adjacent ideas in REA pass 1), but no GZDoom code runs here. Sovereign-Nodes is the engine-true home (live GZDoom FPS tree) and gets the same set.
