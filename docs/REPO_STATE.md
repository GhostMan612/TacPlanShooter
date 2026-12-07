# TacPlanShooter — Repo State Snapshot

**Date:** 6 Dec 2026 (wave-2 closeout)
**Generated from live GitHub state** (`gh api` / `gh pr list`), not memory.
Local clone: `~/workspace/repos/TacPlanShooter` — **under an execution-risk
hold; nothing was run from it, no file in it was opened, no git command ran
inside it in this operation. All verification below is remote-only.**

## Live head

- **Remote `main`:** `4c6787fc` (full SHA `4c6787fc2053e5cabe00711aa5e1ae830e76fa4b`,
  verified via the commits API) — `fix(recursion): close wave-2 follow-ups
  2/4/5 — CPU sampler in scripts/debug/, blueprint WAV refs, REPO_STATE
  correction (#42)` (merged 2026-12-07T03:52:01Z, squash, single parent
  `08e75010`).
- **Prior main in this snapshot series:** `d3d986f4` (6 Dec 2026, PF-K merge).
  The eight merges listed in the wave table below are unchanged history.
- **Default branch:** `main`. Repo: `GhostMan612/TacPlanShooter` (public).
- **Merge-commit CI on `4c6787fc`:** GREEN — Headless 47745285561 + MP Lobby
  47745285689, both `success` (created 2026-12-07T03:52:03Z, read via the
  actions-runs API). PR-head CI on #42 was also green (Headless 47744580187 +
  MP Lobby 47744580104).
- **Found during #42 review, NOT fixed:** `_read_gpu_ms()` reads the
  FrameTelemetry node with `.get("gpu_ms")`, but the GPU value is exposed
  as the `get_gpu_ms()` method, not a `gpu_ms` var — the lookup returns
  null and the GPU leg is inert in production (CPU fallback carries the
  proxy). Activating it is a behavior change needing its own review + the
  pending C11 device verification.

## Open pull requests (0)

- **0 open PRs at main `4c6787fc`.** This snapshot PR itself is the only open
  PR once opened; the count above is as of the main head recorded here.

## Self-aware repo placement (docs PR, 7 Dec 2026 — this PR)

Audit + reconciliation reports placed in-repo so any agent can learn the
repo from the repo itself. All placed files are byte-identical copies of the
workspace sources (no edits, no summarizing); sources were workspace
working files, copied as-is.

- `docs/audits/tacplanshooter-adversarial-audit-2026-12-04.md` — Dec 4
  adversarial audit, baseline main `314418c`, verdict NOT RECONCILED,
  24 MAJOR + 66 minor.
- `docs/audits/tacplanshooter-profiling-audit-2026-12-05.md` — Dec 5
  profiling audit, baseline main `6738487`, verdict NOT RECONCILED,
  11 MAJOR + 18 minor.
- `docs/audits/recursion-reverification-2026-12-06.md` — Wave-2 final
  recursion re-verification, verified head `08e75010`: 47/52 PASS, plus
  addendum for PR #42: **50/52 PASS** (remaining FAILs: PF-A CI step
  absent, WAV reimport of 15 files).
- `docs/reconciliation/specs/tacplanshooter-reconciliation-spec-2026-12-04.md`
  — reconciliation spec S1–S22 for the Dec 4 audit.
- `docs/reconciliation/specs/tacplanshooter-device-qa-spec-2026-12-06.md`
  — device QA spec (PF-H), laptop/Moto scope; Glenn runs it.
- `docs/reconciliation/specs/tacplanshooter-windows-packaging-track-2026-12-04.md`
  — Windows Desktop packaging lens track, baseline main `8a028ca`.
- `docs/reconciliation/specs/pf-j-wav-reimport-spec.md` — WAV reimport
  spec for the remaining 15 live files (laptop-only, editor import).
- **Skipped as already present:** `docs/audits/
  tacplanshooter-profiling-delta-2026-12-06.md` — already on main, blob
  SHA verified byte-identical to the workspace copy.
- **NOT placed:** no standalone PF-G stage-2 spec file exists. Stage 2
  (real Android thermal signal via native bridge) is specced only in the
  PF-G PR body (`scripts/autoload/thermal_source.gd` carries the comment
  "specced in the PF-G PR body, not built here"). No spec file was
  fabricated; stage 2 remains laptop-only and open (see below).

## Open handbook draft PRs

- None. PR #25 placed the Godot 4 Profiling / Mobile Frame Budgets
  10-Pack Masterbook v1.1 (PDF + README) under `docs/handbooks/` and merged.

## Profiling implementation wave 2 + Windows packaging P1 (6 Dec 2026)

Eight PRs merged onto main in this wave, each verified against main's
history via the commits API (short SHAs below are the merge commits):

| # | Title | Merge commit | Squash / merge-commit | CI (PR-head / merge-commit) |
|---|---|---|---|---|
| 33 | Windows Desktop export preset + release packaging (PR-P1) | `8f91cb8` | squash | PR-head CI green: Headless 47692617555 + MP Lobby 47692617590 |
| 34 | feat(debug): frame-budget HUD + CSV telemetry logger + headless harness (PF-A) | `9c297542` | squash | PR-head CI green: Headless 47693796066 + MP Lobby 47693796131 |
| 32 | perf(textures): flip 23 texture imports to VRAM Compressed + mipmaps (PF-C, P-M4) | `7efc1bcb` | squash | Merge-commit CI green: Headless 47710504614 + MP Lobby 47710504562 |
| 38 | feat(perf): share 3D-view materials across actors/props/doors (PF-D) | `d116a9e4` | **TRUE TWO-PARENT MERGE COMMIT — deviation, see below** | Merge-commit CI green: Headless 47713888683 + MP Lobby 47713888626 |
| 35 | feat(power): thermal leg for PowerGovernor — stage-1 proxy (PF-G; P-M9, P-m17, P-m18; D6) | `11d2e68d` | squash | Merge-commit CI green: Headless 47715316499 + MP Lobby 47715316544 |
| 36 | fix(assets): dedupe shipped tilesets + drop dead sheet/shaders (PF-J, P-m6) | `fadd6c57` | squash | Merge-commit CI green: Headless 47716590480 + MP Lobby 47716590451 |
| 37 | PF-I: asset-budget linter in CI (fixes P-m5) | `bed8651a` | squash | Merge-commit CI green: Headless 47718740782 + MP Lobby 47718740777 |
| 40 | feat(perf): hot-loop hygiene batch — AI stagger, distance_squared_to, untyped warning, lookup caching (PF-K) | `d3d986f4` | squash | Merge-commit CI pending at time of writing (see "Live head") |

- **PF-D deviation (recorded plainly):** PR #38 landed as a **true
  two-parent merge commit** (`d116a9e4`, parents `4750a1bf` +
  `6e8f080d`), NOT a squash merge. The merge used the wrong parameter
  name (`mergeMethod` instead of `merge_method`). Content is correct;
  the deviation is in merge shape only.
- **Main movement outside the wave:** `4750a1bf` — "fix(replay): guard
  FogLayer frame_post_draw connect; docs(cp-104d): record Moto G replay
  re-verification" — direct-to-main commit by "Sovereign Mantle" (another
  lane), 2026-12-06T22:33:49Z, parent `7efc1bcb`. Not part of this wave.
- **Findings closed by this wave (exact, each verified against main's
  contents at `d3d986f4`):**
  - PF-A closes **P-M1 telemetry half + P-M2** — `scripts/debug/
    frame_telemetry.gd`, `scripts/debug/frame_budget_hud.gd`, and
    `tests/frame_budget_harness.gd` all present on main. P-M1 is now
    fully closed (gate half was PF-B's; telemetry half is PF-A's).
  - PF-C closes **P-M4** — sampled `assets/textures/
    spacegrunts_25d_tileset.png.import` reads `compress/mode=2`,
    `mipmaps/generate=true`. The only remaining `compress/mode=0` hits
    under `assets/` are the 7 SVG UI icons (the book's UI/pixel-art
    exception class, kept Lossless per the PF-C plan) and 4 WAV `.import`
    files (audio import params, out of PF-C's texture scope).
  - PF-D closes **P-M5 + P-m11** — `world_view_3d.gd` carries the shared
    materials/meshes (3 decal materials + 2 shared meshes, 1 shared prop
    material, 1 shared AO material, 1 shared BoxMesh + 1 shared material
    per door state); the ad-hoc breach flash is deleted from
    `_on_breach_3d` (only `vfx.breach()`'s pooled light remains), with a
    comment recording the decision.
  - PF-G closes **P-M9 + P-m17 + P-m18** (stage 1 only) —
    `power_governor.gd` has the `thermal` tier (30 FPS, `vfx_scale`
    0.35, outranks eco/high_refresh/nominal, loses only to
    critical-saver) driven by `scripts/autoload/thermal_source.gd`;
    `sim_clock.gd` re-evaluates the cap on a 5 s timer mid-execution
    (P-m17); `blueprints/CHECKPOINTS.md:52` (CP-109) now records the
    thermal half as the stage-1 sustained frame-time proxy only, with
    the real Android thermal signal as pending stage 2 (P-m18).
  - PF-I closes **P-m5** — `tools/verify_assets.py` carries the budget
    constants (`MAX_TEXTURE_SIDE_PX = 2048`, `VRAM_COMPRESS_MODE = 2`,
    `MAX_MESH_TRIS = 5000`). **Follow-up finding from PF-I itself:**
    6 `units_8dir` textures had zero `.import` files on main — PF-C
    missed them because there was nothing to flip. They are now covered
    by the 6 committed `.import` files PF-I added under
    `addons/tacplanshooter_hd/sprites/units_8dir/` (verified: 6 files).
  - PF-J closes **P-m6** — merge commit `fadd6c57` removes 29 files:
    the 3 duplicated tilesets, 2 dead shaders (+ 2 `.uid`), the dead
    `units_and_vehicles_sheet.png` (+ `.import`), and **10** placeholder
    WAVs (+ 10 `.import`). Verified byte sum of the removed set from the
    first-parent tree: **6,380,261 bytes** — the wave figure
    6,379,768 differs by 493 bytes (immaterial); the wave figure of
    "12 placeholder WAVs" is corrected here to **10** (3 `sfx_ui_blip_0x`
    + 7 `sfx_ui_squelch_0x`).
  - PF-K closes **P-M8 decision + P-m12 + P-m13 + P-m15** —
    `ai_coordinator.gd` staggers the threat sweep onto the 12-tick
    round-robin the GOAP replan already uses (~5 Hz per unit); the
    influence-danger decimation was tried and reverted, so
    `_refresh_influence_danger` still runs unconditionally every tick
    (`ai_coordinator.gd:136`) — the stagger covers threat work, not
    influence/facts (corrected 6 Dec, recursion re-check);
    `distance_squared_to` is live (3 hits `ai_coordinator.gd`, 1
    `combat_system.gd`, 11 `sim_world.gd` — the code-search API returned
    0 for this term, which is a search-index limitation, not an
    absence; verified by direct file reads); `project.godot` has the
    `[debug]` section with `untyped_declaration=1`; `planning_root.gd`
    caches the EventBus lookup once in `_ready()` (`_event_bus`,
    `:114`) and uses it per tick. **P-m14 was SKIPPED for no telemetry
    evidence** — `vfx_3d.gd` still has no `set_process(false)` /
    `VisibleOnScreenNotifier`; only `.visible` toggles. Do not add
    notifiers blind; PF-A's telemetry decides if off-screen burn exists.
  - **Correction to the prior snapshot (6 Dec, main `e39bbb9`):** it
    listed P-M8 as "Closed by PF-B". That was wrong — PF-B closed P-M3,
    P-m8, P-m10 and the P-M1 gate half only. **P-M8 is closed by PF-K**,
    recorded correctly here.
- **Findings closed by the earlier wave (kept, already recorded):**
  PF-B closes **P-M3, P-m8, P-m10** plus the **P-M1 gate half**; PF-F
  closes **P-M7**. Nothing else is claimed closed. The Dec 5 profiling
  audit verdict stands (see below) — no re-audit has been run.
- **Negative controls (closed unmerged, as intended):** PR #28 (leak) —
  CI run 47675247214 failed as intended; PR #29 (missing RESULT) — CI run
  47675250523 failed as intended. Both scratch branches deleted.
- **Device QA spec (laptop queue):**
  `docs/reconciliation/specs/tacplanshooter-device-qa-spec-2026-12-06.md`
  (55,821 bytes, 691 lines) — PF-H in full, laptop/Moto scope. Glenn runs
  it; placed in-repo by the self-aware docs PR (7 Dec 2026).
- **PF-K worker note (flagged, no effect):** the PF-K worker ran one
  read-only `git status` inside the held local clone
  (`~/workspace/repos/TacPlanShooter`). Flagged here per the wave record;
  no effect on the repo, nothing was used from it.

## Profiling audit — headline (NOT RECONCILED)

- **Verdict: NOT RECONCILED — 11 MAJOR + 18 minor at baseline; the two
  waves closed P-M1, P-M3, P-M4, P-M5, P-M7, P-M8, P-M9 (MAJOR) and
  P-m5, P-m6, P-m8, P-m10, P-m11, P-m12, P-m13, P-m15, P-m17, P-m18
  (minor). The verdict stands until a re-audit is run.**
  Baseline audit 5 Dec 2026 against main `6738487`
  (`docs/audits/tacplanshooter-profiling-audit-2026-12-05.md`);
  delta track 6 Dec 2026 against main `3f342cc` confirms the verdict stands
  (report: `docs/audits/tacplanshooter-profiling-delta-2026-12-06.md`).
- Scorecard (baseline): 0 compliant / 5 partial / 3 violated (Packs 1, 3, 8) /
  2 N-A (Packs 7, 10). A book fix is not a code fix.
- **Headlines (live catches):**
  - **P-M1** — zero frame telemetry anywhere (zero `Performance.` monitor
    hits repo-wide). **Closed: gate half by PF-B, telemetry half by PF-A.**
  - **P-M4** — "Pack 3 ETC2/ASTC — BUILT" overturned: all 30 texture
    `.import` files are Lossless (`compress/mode=0`), mipmaps off;
    `import_etc2_astc = true` is inert; ≈14.2 MiB resident vs ≈1.8 MiB
    under ETC2. **Closed by PF-C.**
  - **P-M5** — material-per-instance outside the MultiMesh sites (2 new
    materials per actor for ground decals; ~400 new materials per op09
    build in RoomEcosystem3D, never freed across rebuilds).
    **Closed by PF-D.**
  - **P-M3** — 600 ticks are not frames; the soak gate runs zero frames.
    **Closed by PF-B.**
  - **P-M6** — threaded loading absent (specced; `loading.tscn` exists;
    zero `load_threaded_request`). **Still open — PF-E, needs Glenn's
    call (D4).**
  - **P-M8** — AI tick not staggered. **Closed by PF-K**
    (not PF-B — see the correction above).
  - **P-M9/P-M10/P-M11** — no thermal leg, no device QA, release preset /
    profileable gaps. **P-M9 closed by PF-G stage 1 (proxy only);
    P-M10/P-M11 still open — PF-H, Glenn-side execution.**
    **P-m10 closed by PF-B** (note: P-m10 is a minor finding, distinct
    from P-M10 above).
  - **P-M7** — PSO warmup gap. **Closed by PF-F.**
- **PF-F scope (corrected):** shaders + greybox materials + pooled VFX
  meshes — **NOT** GPUParticles2D. There are no particle nodes in this repo
  (0 hits for `GPUParticles` / `CPUParticles` / `ParticleProcessMaterial`
  repo-wide at main `3f342cc`); all VFX is pooled `MeshInstance3D` /
  `Sprite3D` / `OmniLight3D`. The D11 phrase "GPUParticles2D effects" is a
  notes error and must not enter the plan.
- **Plans PF-A–PF-K:** 11 ranked draft PR plans. **Merged: PF-A, PF-B,
  PF-C, PF-D, PF-F, PF-G, PF-I, PF-J, PF-K. PF-H is specced for
  laptop/Moto** (device QA spec, no PR — see above). **PF-E is the only
  plan still unopened** and needs Glenn's explicit call (§2b of the
  audit: it reintroduces a LOADING stage PR-J deliberately removed).
  Builds are Glenn-led from the side chats, not from this operation.
- **CI gate correction:** the handbook notes' "|| true swallows CI FAILs"
  claim is WRONG at this head — PR-A hardened `ci_gate.sh` (fails on empty
  log, FAIL lines, missing marker; requires a `RESULT PASS` line for bare
  PASS markers). The gate bites for what the harness measures; the gap is
  gate *content*, not bite. Spec item S1 is cleanup-only for gate integrity.

## Session 21 / scope decisions

- **Session 21 UNBLOCKED per Glenn, 6 Dec 2026 13:27 CST; spec S22
  closed.** The S22 call recorded as open in the prior snapshot is
  answered.
- **D0 LIFTED:** the August Android-only scope ("this is an Android
  deliverable, full stop… No Windows target exists anywhere",
  `blueprints/CHANGELOG.md` Session 2c, 25 Aug 2026) is lifted. Windows
  packaging P1 merged as PR #33 (`export_presets.cfg` now carries
  `[preset.1]` "Windows Desktop").
- **P2/P3 — waiting on Glenn's browser.** Drafts staged under
  `~/workspace/tacplan-packaging-wave/browser/` (`browser-steps.md`,
  `p3-patch.md`, `release.yml`, `windows-export.yml`,
  `frame-budget-ci-step.yml`). These are workflow-file edits the GitHub
  token cannot push (403 on `.github/workflows/*`) and need Glenn's
  browser. **Open question, NOT decided here:** whether to drop the
  `submodules: recursive` line — if `release.yml` has landed, a
  repo-wide grep finds one hit there; that is expected and out of P3's
  scope (see `p3-patch.md`, "Scope note"). Glenn's call.
- **PF-A Step 0 device verification + PF-A CI step:** still open,
  Glenn's browser. Step 0 (C11: verify the GPU timer returns real values
  under `gl_compatibility` on a Moto G export) is a device run; the CI
  step wiring is staged at
  `~/workspace/tacplan-packaging-wave/browser/frame-budget-ci-step.yml`.

## Key open decisions for this repo

- **Godot D11 (Glenn, 6 Dec 2026 — ADOPTED):** adopt the v1.1 in-frustum
  warmup wording; require an active 3D camera frustum; skip on pure-2D
  `gl_compatibility` loading screens. See
  `docs/decisions/masterbook-closeout-2026-12-06.md`.
- **QA D15 (Glenn, 6 Dec 2026 — ADOPTED):** one JSON file per QA run,
  `docs/qa/runs/<date>_<sha>.json`, status enum
  `pass | fail | flaky | quarantined`. No `docs/qa/` exists yet
  (verified: 404 on main `d3d986f4`).
- **D12 (Jolt):** the v1.1 book still prints Jolt as built-in with no
  opt-in note (C4 still wrong). Attach the correction to every Pack 7
  citation: Jolt built in from 4.4, default only for new 3D projects from
  4.6, opt-in via `physics/3d/physics_engine = "Jolt Physics"`.
  D5 stands: explicitly decline Jolt for TacPlanShooter (no 3D physics
  bodies, deterministic grid sim).
- **D1 (frame-budget HUD + CSV logger):** closed by PF-A's merge; Step 0
  device verification outstanding (see above).
- **D2 (soak gate):** closed by PF-B. **D3 (asset-budget linter):**
  closed by PF-I (TacPlan side). **D6 (thermal leg):** stage-1 proxy
  closed by PF-G; stage 2 (real Android thermal signal via native
  bridge) is laptop-only and still open. **D8 (PSO warmup):** closed by
  PF-F.
- **D4 — threaded loading screen:** reintroduces a stage PR-J deliberately
  removed to close the Dec 4 audit's M6 dead-end finding. Needs Glenn's
  explicit call, not just a build. PF-E unopened.
- **D7 — device QA on the Moto G (Pack 8):** open. PF-H is specced
  (device QA spec, laptop/Moto scope); Glenn runs it.
- **D9, D10, D13:** open as recorded in prior snapshots; not re-verified
  from the remote in this operation. None decided here.
- **Reconciliation spec S1–S22** (5 Dec 2026,
  `docs/reconciliation/specs/tacplanshooter-reconciliation-spec-2026-12-04.md`):
  S22 closed (see above);
  still open, needs Glenn — workflow edits S1–S4 (token-blocked, his
  browser), real audio S5/S12 (placeholder WAVs — PF-J dropped 10 dead
  ones; the remaining 15 real-audio files still need the laptop-only
  reimport, see below), device-side S6 (BLU B160V debug-APK install,
  Session 21 device test, CP-090 listen gate), decisions S8/S9/S10.

## Still-open items (post-wave)

- **PF-E** — threaded loading screen; needs Glenn's explicit call (D4).
- **PF-H** — device QA script + standardized per-release record;
  spec-only, Glenn-side execution on Moto G / BLU B160V.
- **PF-A Step 0 + CI step** — device verification (C11 GPU timer) and the
  frame-budget CI step; Glenn's browser.
- **PF-G stage 2** — real Android thermal signal via
  `PowerManager.getCurrentThermalStatus()` native bridge; laptop-only.
- **WAV reimport of the remaining 15 files** — laptop-only, spec at
  `docs/reconciliation/specs/pf-j-wav-reimport-spec.md` (placed in-repo by
  the self-aware docs PR, 7 Dec 2026).
  (PF-J removed 10 dead placeholder WAVs; the 15 live ones still carry
  `.import` files with no `[params]` section — P-m7 provenance.)
- **House-rule note** (carried): the repo's `AGENTS.md` says "never commit
  binaries". Docs-only placement (handbook PDFs, this snapshot) proceeds
  under Glenn's standing placement instruction; the conflict was flagged
  to him on 5 Dec 2026 and is unresolved — worth reconciling if he wants
  the rule changed.

## Standing rules

- Glenn is the sole merge authority. All PRs are drafts.
- No code builds in this operation — Glenn leads those from the side chats.
- Masterbook buildout closed 6 Dec 2026: 60 sets, 13 repos, zero
  book-sized Matrix gaps left.
