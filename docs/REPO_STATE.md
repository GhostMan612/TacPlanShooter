# TacPlanShooter — Repo State Snapshot

**Date:** 6 Dec 2026
**Generated from live GitHub state** (`gh api` / `gh pr list`), not memory.
Local clone: `~/workspace/repos/TacPlanShooter`.

## Live head

- **Remote `main`:** `3f342ccc51cdfb3972205846783bb971078f8b18` (`3f342cc`)
- **Head commit:** `feat(n64-parity): add CLEAR pointmode, per-actor pending_go_code
  4-squad dispatcher, and live WAIT->MODE SquadHud badges` (6 Dec 2026)
- **Prior main:** `6738487` (merge of PR #24, 5 Dec 2026) — one commit of drift
  since the profiling audit baseline; additive feature work only, no finding
  overturned (see the delta report in `docs/audits/`).
- **Default branch:** `main`. Repo: `GhostMan612/TacPlanShooter` (public).
- Local clone note: the local `origin/main` ref still points at `6738487`
  (no fetch is run in this operation); the live SHA above is from `gh api`.

## Open pull requests (1)

| # | Title | State | Mergeable | Head |
|---|---|---|---|---|
| 25 | docs(handbooks): add Godot 4 Profiling / Mobile Frame Budgets 10-Pack Masterbook (v1.1 Patched) | Draft, OPEN | MERGEABLE | `0d0d829` on `docs/handbooks-godot4-profiling-10pack-2026-12-05` |

- PR #25 places the Godot 4 Profiling masterbook v1.1 PDF + README under
  `docs/handbooks/`. Docs-only. Merge is Glenn's call.
- The reconciliation wave PRs #12–#24 are all **merged** (5 Dec 2026);
  0 open PRs remained at that point until #25's handbook placement.

## Open handbook draft PRs

- **#25** — Godot 4 Profiling / Mobile Frame Budgets 10-Pack, v1.1 Patched
  (the repo's only handbook draft PR; see above).

## Profiling audit — headline (NOT RECONCILED)

- **Verdict: NOT RECONCILED — 11 MAJOR + 18 minor, 0 closed, 0 new.**
  Baseline audit 5 Dec 2026 against main `6738487`
  (`~/workspace/your_files/tacplanshooter-profiling-audit-2026-12-05.md`);
  delta track 6 Dec 2026 against main `3f342cc` confirms the verdict stands
  (report: `docs/audits/tacplanshooter-profiling-delta-2026-12-06.md`).
- Scorecard: 0 compliant / 5 partial / 3 violated (Packs 1, 3, 8) /
  2 N-A (Packs 7, 10). A book fix is not a code fix.
- **Headlines (live catches):**
  - **P-M1** — zero frame telemetry anywhere (zero `Performance.` monitor
    hits repo-wide).
  - **P-M4** — "Pack 3 ETC2/ASTC — BUILT" overturned: all 30 texture
    `.import` files are Lossless (`compress/mode=0`), mipmaps off;
    `import_etc2_astc = true` is inert; ≈14.2 MiB resident vs ≈1.8 MiB
    under ETC2.
  - **P-M5** — material-per-instance outside the MultiMesh sites (2 new
    materials per actor for ground decals; ~400 new materials per op09
    build in RoomEcosystem3D, never freed across rebuilds).
  - **P-M3** — 600 ticks are not frames; the soak gate runs zero frames.
  - **P-M6** — threaded loading absent (specced; `loading.tscn` exists;
    zero `load_threaded_request`).
  - **P-M8** — AI tick not staggered (`sim_world.gd:470` at current main).
  - **P-M9/P-M10/P-M11** — no thermal leg, no device QA, release preset /
    profileable gaps.
- **PF-F scope (corrected):** shaders + greybox materials + pooled VFX
  meshes — **NOT** GPUParticles2D. There are no particle nodes in this repo
  (0 hits for `GPUParticles` / `CPUParticles` / `ParticleProcessMaterial`
  repo-wide at main `3f342cc`); all VFX is pooled `MeshInstance3D` /
  `Sprite3D` / `OmniLight3D`. The D11 phrase "GPUParticles2D effects" is a
  notes error and must not enter the plan.
- **Plans PF-A–PF-K:** 11 ranked draft PR plans, **none opened**. Builds are
  Glenn-led from the side chats, not from this operation.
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
  `pass | fail | flaky | quarantined`. No `docs/qa/runs/` exists yet.
- **D12 (Jolt):** the v1.1 book still prints Jolt as built-in with no
  opt-in note (C4 still wrong). Attach the correction to every Pack 7
  citation: Jolt built in from 4.4, default only for new 3D projects from
  4.6, opt-in via `physics/3d/physics_engine = "Jolt Physics"`.
  D5 stands: explicitly decline Jolt for TacPlanShooter (no 3D physics
  bodies, deterministic grid sim).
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
