# TacPlanShooter — Repo State Snapshot

**Date:** 6 Dec 2026
**Generated from live GitHub state** (`gh api` / `gh pr list`), not memory.
Local clone: `~/workspace/repos/TacPlanShooter`.

## Live head

- **Remote `main`:** `e39bbb905be5feaf17b45cddd3da0706dbc03420` (`e39bbb9`)
- **Head commit:** `feat(perf): corrected PSO warmup in the live 3D scene
  (PF-F) (#30)` (6 Dec 2026)
- **Prior main:** `3f342cc` (6 Dec 2026) — four merges since (the profiling
  implementation wave, PRs #25–#27 and #30; see below). No other drift.
- **Default branch:** `main`. Repo: `GhostMan612/TacPlanShooter` (public).
- Local clone note: the local `origin/main` ref still points at `6738487`
  (no fetch is run in this operation); the live SHA above is from `gh api`.

## Open pull requests (0)

- **0 open PRs at main `e39bbb9`.** This snapshot PR itself is the only open
  PR once opened; the count above is as of the main head recorded here.
- The profiling implementation wave PRs #25, #26, #27, #30 are all **merged**
  (6 Dec 2026). Negative-control PRs #28 (leak) and #29 (missing RESULT)
  were closed unmerged and their scratch branches deleted.

## Open handbook draft PRs

- None. PR #25 placed the Godot 4 Profiling / Mobile Frame Budgets
  10-Pack Masterbook v1.1 (PDF + README) under `docs/handbooks/` and merged.

## Profiling implementation wave (6 Dec 2026)

Four PRs merged onto main in this wave:

| # | Title | Merge commit | CI (merge-head / merge-commit) |
|---|---|---|---|
| 25 | docs(handbooks): Godot 4 Profiling / Mobile Frame Budgets 10-Pack Masterbook (v1.1 Patched) | `a4fc67aa6fc478e820d52e42fba0a1d95fc58305` | Merge-commit CI green: Headless run 47676361185 + MP Lobby run 47676361194, both success |
| 26 | docs(knowledge-base): closeout decisions + repo state snapshot (2026-12-06) | `81fe6f9e4e730858d5c046d59173e46930a7479b` | PR-head CI green: Headless 47676667873 + MP Lobby 47676667921/47676662923; merge-commit CI green: Headless 47677867060 + MP Lobby 47677867053 |
| 27 | feat(perf): extend perf_stress_harness into the Pack 9 soak gate (PF-B) | `3bf0af7f08646aa280c97d27ba529c2ebc828853` | Rebased-head CI green: Headless 47678230323 + MP Lobby 47678230321/47678224315; merge-commit CI green: Headless 47681002392 + MP Lobby 47681002438 |
| 30 | feat(perf): corrected PSO warmup in the live 3D scene (PF-F) | `e39bbb905be5feaf17b45cddd3da0706dbc03420` | Rebased-head CI green: Headless 47681144201 + MP Lobby 47681144206/47681139579; merge-commit CI green: Headless 47682351594 + MP Lobby 47682351600 |

- **Findings closed by this wave (exact):** PF-B closes **P-M3, P-m8, P-m10**
  plus the **P-M1 gate half**; PF-F closes **P-M7**. Nothing else is claimed
  closed. The Dec 5 profiling audit verdict stands (see below) — no
  re-audit has been run.
- **Negative controls (closed unmerged, as intended):** PR #28 (leak) —
  CI run 47675247214 failed as intended; PR #29 (missing RESULT) — CI run
  47675250523 failed as intended. Both scratch branches deleted.
- **Device QA spec (no PR, laptop queue):**
  `~/workspace/your_files/tacplanshooter-device-qa-spec-2026-12-06.md`
  (55,821 bytes, 691 lines) — PF-H in full, laptop/Moto scope. Glenn runs
  it; it is not in the repo.

## Profiling audit — headline (NOT RECONCILED)

- **Verdict: NOT RECONCILED — 11 MAJOR + 18 minor at baseline; the wave
  closed P-M3, P-M7 (MAJOR), P-m8, P-m10 (minor) and the P-M1 gate half.
  The verdict stands until a re-audit is run.**
  Baseline audit 5 Dec 2026 against main `6738487`
  (`~/workspace/your_files/tacplanshooter-profiling-audit-2026-12-05.md`);
  delta track 6 Dec 2026 against main `3f342cc` confirms the verdict stands
  (report: `docs/audits/tacplanshooter-profiling-delta-2026-12-06.md`).
- Scorecard (baseline): 0 compliant / 5 partial / 3 violated (Packs 1, 3, 8) /
  2 N-A (Packs 7, 10). A book fix is not a code fix.
- **Headlines (live catches):**
  - **P-M1** — zero frame telemetry anywhere (zero `Performance.` monitor
    hits repo-wide). Gate half closed by PF-B; the telemetry half remains
    open.
  - **P-M4** — "Pack 3 ETC2/ASTC — BUILT" overturned: all 30 texture
    `.import` files are Lossless (`compress/mode=0`), mipmaps off;
    `import_etc2_astc = true` is inert; ≈14.2 MiB resident vs ≈1.8 MiB
    under ETC2.
  - **P-M5** — material-per-instance outside the MultiMesh sites (2 new
    materials per actor for ground decals; ~400 new materials per op09
    build in RoomEcosystem3D, never freed across rebuilds).
  - **P-M3** — 600 ticks are not frames; the soak gate runs zero frames.
    **Closed by PF-B.**
  - **P-M6** — threaded loading absent (specced; `loading.tscn` exists;
    zero `load_threaded_request`).
  - **P-M8** — AI tick not staggered (`sim_world.gd:470` at current main).
    **Closed by PF-B.**
  - **P-M9/P-M10/P-M11** — no thermal leg, no device QA, release preset /
    profileable gaps. **P-m10 closed by PF-B** (note: P-m10 is a minor
    finding, distinct from P-M10 above).
  - **P-M7** — PSO warmup gap. **Closed by PF-F.**
- **PF-F scope (corrected):** shaders + greybox materials + pooled VFX
  meshes — **NOT** GPUParticles2D. There are no particle nodes in this repo
  (0 hits for `GPUParticles` / `CPUParticles` / `ParticleProcessMaterial`
  repo-wide at main `3f342cc`); all VFX is pooled `MeshInstance3D` /
  `Sprite3D` / `OmniLight3D`. The D11 phrase "GPUParticles2D effects" is a
  notes error and must not enter the plan.
- **Plans PF-A–PF-K:** 11 ranked draft PR plans. **PF-B and PF-F are merged;
  PF-H is specced for laptop/Moto** (device QA spec, no PR — see above).
  The remaining plans (PF-A, PF-C, PF-D, PF-E, PF-G, PF-I, PF-J, PF-K)
  are not opened. Builds are Glenn-led from the side chats, not from this
  operation.
- **CI gate correction:** the handbook notes' "|| true swallows CI FAILs"
  claim is WRONG at this head — PR-A hardened `ci_gate.sh` (fails on empty
  log, FAIL lines, missing marker; requires a `RESULT PASS` line for bare
  PASS markers). The gate bites for what the harness measures; the gap is
  gate *content*, not bite. Spec item S1 is cleanup-only for gate integrity.

## Key open decisions for this repo

- **Godot D11 (Glenn, 6 Dec 2026 — ADOPTED):** adopt the v1.1 in-frustum
  warmup wording; require an active 3D camera frustum; skip on pure-2D
  `gl_compatibility` loading screens. See
  `docs/decisions/masterbook-closeout-2026-12-06.md`.
- **QA D15 (Glenn, 6 Dec 2026 — ADOPTED):** one JSON file per QA run,
  `docs/qa/runs/<date>_<sha>.json`, status enum
  `pass | fail | flaky | quarantined`. No `docs/qa/runs/` exists yet
  (verified: no `docs/qa/` on main `e39bbb9`).
- **D12 (Jolt):** the v1.1 book still prints Jolt as built-in with no
  opt-in note (C4 still wrong). Attach the correction to every Pack 7
  citation: Jolt built in from 4.4, default only for new 3D projects from
  4.6, opt-in via `physics/3d/physics_engine = "Jolt Physics"`.
  D5 stands: explicitly decline Jolt for TacPlanShooter (no 3D physics
  bodies, deterministic grid sim).
- **D1–D3, D6–D10, D13:** open as recorded in prior snapshots; not
  re-verified from the remote in this operation. None decided here.
- **D4 — threaded loading screen:** reintroduces a stage PR-J deliberately
  removed to close the Dec 4 audit's M6 dead-end finding. Needs Glenn's
  explicit call, not just a build.
- **S22 — Session 21 complete/unblocked call:** PR #24 merged the
  reconciled Session 21 work order, but Glenn's S22 call itself is still
  unanswered. Session 21 work is Glenn-led from its own thread.
- **D0 — Windows scope:** `blueprints/CHANGELOG.md` Session 2c (25 Aug 2026)
  records Glenn's locked-in call "this is an Android deliverable, full
  stop… No Windows target exists anywhere." The Windows packaging track
  (W1–W12) is pending Glenn lifting that scope; no Windows PR opened.
- **Reconciliation spec S1–S22** (5 Dec 2026): still open, needs Glenn —
  workflow edits S1–S4 (token-blocked, his browser), real audio S5/S12
  (29 placeholder WAVs, seven wire-or-drop decisions), device-side S6
  (BLU B160V debug-APK install, Session 21 device test, CP-090 listen
  gate), decisions S8/S9/S10.

## House-rule note

- The repo's `AGENTS.md` says "never commit binaries". Docs-only placement
  (handbook PDFs, this snapshot) proceeds under Glenn's standing placement
  instruction; the conflict was flagged to him on 5 Dec 2026 and is
  unresolved — worth reconciling if he wants the rule changed.

## Standing rules

- Glenn is the sole merge authority. All PRs are drafts.
- No code builds in this operation — Glenn leads those from the side chats.
- Masterbook buildout closed 6 Dec 2026: 60 sets, 13 repos, zero
  book-sized Matrix gaps left.
