<!-- Genesis: new file, 8 Dec 2026 — TacPlanShooter repo-root cognitive file, 4-file protocol (Vision-Engine PR #47 pilot pattern). -->
# memory.md — TacPlanShooter

**What this file is.** TacPlanShooter's repo-root cognitive file under
the 4-file Cognitive Root Protocol. A compact snapshot of verified
state: main SHA, CI state, open PRs, open audit items, hardware quirks,
post-mortems. Updated post-merge or on a milestone — not on every PR.
Distinct from the Codex Brain skill and from the Drive/SQLite Codex
store. If this file disagrees with `RULES.md`, `RULES.md` wins.

**Snapshot date:** 8 Dec 2026. Main and all 30 open PRs verified live
~02:30–10:00 CST.

**For changing state, read `docs/REPO_STATE.md`** (stale — 6 Dec, records
main `d3d986f4`, 0 open PRs; PR #44 refreshes it) **and the live PR
list.** Open-PR states, CI results, and the decision list go stale
within hours; they live there, not here. This file carries only the
slow-moving facts. There is no `docs/state/` snapshot yet.

## Verified main

- Main: `61818fb8` — "chore: snapshot local TacPlan working tree",
  committed 2026-12-07T13:29:34Z (direct push, presumably Glenn's
  laptop/local tree). CI: headless FAILURE, mp-lobby SUCCESS.
- Prior green main: `4c6787fc` (PR #42 follow-ups, merged 6 Dec 2026;
  head CI and merge-commit CI green). Wave-2 recursion at that head:
  50/52 PASS (fails: PF-A frame-budget CI step absent, browser-gated;
  WAV reimport incomplete, laptop-only).
- Snapshot vs `4c6787fc` (full recursive-tree diff): **added 1,291,
  removed 0, changed 66.** The "300 files" count in early notes was
  wrong — the compare/file lists cap at 300.
- 30 open PRs (#43–#72), all drafts except #43 (ready). Zero are
  mergeable-green: #44–#47 are green only on stale heads (branched
  from `4c6787fc`); #48 is DIRTY; everything else is headless-red.
- Completion estimate (7 Dec 2026, ±10 points): **~65%** toward a
  green, merged, reconciled main. Re-verify live before reusing it.

## Red main — the pinned mechanism (verified live 7 Dec 2026)

- The snapshot overwrote PF-I's mode-2 `.import` files with mode-0
  versions: `operative_carbine_8dir.png.import` reads
  `compress/mode=2`, `mipmaps/generate=true` at `4c6787fc`, versus
  `compress/mode=0`, `mipmaps/generate=false` at `61818fb8`. The
  six `units_8dir` textures fail the VRAM mode/mipmaps gate.
- The snapshot's own changed `.gd` files are broken: `split_xp` is
  absent from `mission_grading.gd` at `61818fb8` (present at line 76
  on `4c6787fc`); `planning_root.gd:904` calls `simulate()` with 3
  args against a required 4 (`seed_val`); `planning_root.gd:1691`
  passes 1 arg to `duplicate()` (max 0); `aar_screen.gd:147`
  references `ScreenRouter.Stage.LOADING`, which does not exist.
- Nine headless steps fail: asset pipeline integrity gate, scene
  smoke, determinism harness, replay manifest harness, meta
  progression harness, map editor harness, View3D combat and
  planning harness, GOD-TIER P5 harness, N64 mined systems harness.
- The dump is only part of it. PR #50 removes the dump (887 files)
  and improves the asset gate (52 → 12 failures, duplicate-blob
  groups 39 → 0, audio 11.49 MB → 1.58 MB), but the parse errors and
  the nine failing steps persist byte-identical. Earlier claims that
  the dump alone pinned the red are wrong.
- The one fact only Glenn knows: whether the snapshot's versions of
  the changed `.gd` files contain intentional local edits or are stale
  overwrites. Evidence points to stale overwrites/regressions, but
  that is not a decision. The fix path (restore to `4c6787fc`,
  repair in place, or list-first) is Glenn's call.

## Open PR inventory (verified live 8 Dec 2026)

- **Merge run (approved, waiting on green main):** #43 GPU thermal
  leg (rebased `478f7990`, red by inheritance) → #46 S7 snapshot
  overlays → #48 S11/S12 audio (DIRTY) → #47 S13 ROE reconcile →
  #45 S17 docs → #44 self-aware docs (last, REPO_STATE refresh).
- **#49 S14 enemy door-breach:** real interaction, built, but scene
  smoke fails (scripted op01 killed at tick 540 after defenders
  breach out). Glenn's route-vs-lethality call needed. Do not merge
  before that call.
- **#50 dump removal:** head `504fab42`, mergeable, UNSTABLE,
  headless failure. Does not fix main; do not merge while red.
- **REA copies #51–#62:** 12 draft PRs, +2,185/−23, base `61818fb8`.
  All headless-red / mp-lobby-green by inheritance. Several touch the
  same files (`enemy_ai.gd`, `ghost_preview_sim.gd`, `sim_world.gd`,
  `planning_controller.gd`, `route_planner.gd`,
  `tactical_plan_schema.gd`, `visibility.gd`) — sequential rebases
  after main goes green. Only #57 (godot-tactical-rpg, MIT) copies
  verbatim code, with attribution; the rest are idea-level.
- **#63 boot splash:** head `ed67b535`, draft, MERGEABLE, UNSTABLE.
  Boot smoke passed on its head; the nine inherited failures are
  main's. Logo design remains a separate task.
- **Handbooks #64–#72 + #69:** 9 draft PRs, all mergeable, all
  UNSTABLE (red-inherited). #64 Godot 4, #65 Testing & QA, #66
  OSS/SBOM, #67 Media/FFmpeg, #68 Gradle/NDK/16KB, #69 ZDoom-GZDoom
  (thematic fit), #70 Git/CI-CD, #71 Windows Packaging, #72 Profiling
  v1.2 + README refresh (merges last). Every PDF hash-verified
  against its Drive download; zero empty blobs.

## CI (verified)

- Two jobs: `headless` and `mp-lobby` (workflows
  `.github/workflows/headless-ci.yml` + `mp-lobby-ci.yml`). CI is the
  gate — no Godot binary exists on this VM, so GDScript cannot be
  parse-checked locally. While main is red, a new parse error in a PR
  cannot always be distinguished from inherited headless failures.
- Known flake: editor-import race causing a missing class cache or
  missing `.vorb` files while the harness reports RESULT PASS.
  Re-run once before treating it as a code failure.
- The Parse gate has no `if:!cancelled()` — it is skipped when the
  asset gate fails first. Import passes 1–2 succeed by the workflow's
  size-only cache check.

## Open audit items (all verdicts NOT RECONCILED)

- **Dec-4 adversarial audit:** 24 MAJOR + 66 minor. Reconciliation
  spec S1–S22; S22 closed. Sharpest open items: S7 fog remainder
  (wire real `fog_map` writes vs delete `fog_map` + readers — Glenn's
  call), S14 (#49), S16/PF-E (delete loading files vs build threaded
  loading — Glenn's call), S18 (21 of 27 HD PNGs lacked `.import`,
  laptop/editor), S15 (AI path silent-drop — journal-or-document).
- **Profiling audit (5 Dec):** 11 MAJOR + 18 minor. PF-A frame-budget
  CI step absent (browser/workflow); WAV reimport FAIL 3 stopped as
  laptop-only (4 surviving WAV `.import` files carry `[params]`, all
  say mode 0 PCM; all 15 uids invalid hand-made values); PF-G stage 2
  native Android thermal bridge (laptop/native); PF-H device QA.
- **Handbooks:** Profiling v1.1 on main is NEEDS-UPDATE (Drive v1.2,
  in open PR #72; C4 Jolt wording still wrong in v1.2, N1 warmup
  still open). No `docs/qa/` on main (QA D15 gap).
- **License:** no repo-level license (GitHub license API 404, 7 Dec
  2026). Gates all GPL code reuse.

## Hardware quirks

- **Moto G 5G (2025, Android 16)** — the target device. PF-A Step 0
  GPU-timer check owed; PF-H device QA owed; C11/Moto G verification
  for the #43 GPU leg owed. Zero device evidence on it yet for the
  current main. Do not claim Moto G coverage.
- **BLU View 5/B140DL, BLU B160V** — secondary test devices.
- **Glenn's laptop local main is diverged.** Substantial laptop work
  is laptop-only so far (apart from the snapshot commit already on
  main). No laptop branch is pushed to the remote (checked 7 Dec
  ~17:42 CST). Laptop work merges only as rebased PRs, green CI +
  MERGEABLE/CLEAN. Never pull or fetch laptop work from here.
- **This VM has no Godot binary, no Java/Android SDK, no device.**
  GDScript parse checks and Android/device gates run on CI or the
  laptop only.
- `/tmp` on this VM is wiped mid-task and nearly full — keep working
  files under `~/workspace/`, never `/tmp`.

## Post-mortems (durable lessons, earned the hard way)

1. **Never chain a branch delete after a merge.** 4 Dec 2026: a failed
   draft-PR merge was followed by the chained delete, which removed
   PR #23's head branch and auto-closed the PR. Prune only after
   confirming the merge succeeded, as a separate step.
2. **CamelCase `mergeMethod` is silently ignored** and defaults to a
   true merge commit (PF-D). Use snake_case `merge_method: "squash"`.
3. **The REST merge/ready endpoints 404 on this token** even when the
   PR is clean and green. Use `gh pr ready` + `gh pr merge --squash`.
4. **Never merge on a stale green.** A green CI run on a head branched
   from an older main proves nothing about current main. (#44–#47
   are green on stale heads right now — they are not mergeable-green.)
5. **The token cannot touch `.github/workflows/*`.** Tree creation
   404s on those entries while identical calls succeed elsewhere
   (verified 30 Nov 2026). Workflow edits need Glenn's browser or a
   workflow-scoped token.
6. **`/tmp` is wiped mid-task.** A wipe silently turned a push into
   the empty blob `e69de29bb2d1d6434b8b29ae775ad8c2e48c5391`
   (30 Nov 2026). Keep working files under `~/workspace/`; always
   read a PR diff back after pushing and check no blob is empty.
7. **GitHub trees API: verify nested blobs with `?recursive=1`.**
   The root tree lists only top-level entries; without it a nested
   lookup silently yields nothing rather than an error.
8. **Git Data API payloads go in files, not arguments.** `-F
   tree[][mode]` does not nest the array (422 "Must supply a valid
   tree.mode"); a base64 PDF passed as `--arg` trips ARG_MAX. Build
   JSON payload files and pass them with `--input`.
9. **Execution-risk flag is a hard stop.** If any exec trips it, stop
   that action cleanly — no retry, no route-around, no doing the same
   work through another tool — and report exactly what tripped.

## Decisions still Glenn's (do not settle in a PR body)

- **Main-fix path** — restore to `4c6787fc`, repair local versions,
  or list-first. Gates every merge.
- **License** — gates OpenXcom/OpenApoc GPL code reuse.
- **#49 route vs lethality** — re-author op01 smoke route or tune
  lethality.
- **S7 fog remainder** — wire real `fog_map` writes with a defined
  source of truth, or delete `fog_map` + readers.
- **S16/PF-E** — delete loading files, keep them, or build threaded
  loading.
- **Decomp unlocks** — Breach & Clear Moto G install + `adb pull`;
  Door Kickers 1/2 purchase + device pull; Aurora/gplaycli only with
  explicit blessing.
- **Laptop merge-back scope** — which local changes are intentional,
  especially inside the changed `.gd` files.
- **Splash logo/title art** — design as a separate task; no invented
  logo, no web-fetched images.
- **First release tag** — new tag, Glenn's call; never overwrite
  `v1.0.0` / `v1.0.0-rc1`.
- **S9/S10/S15/S19/S20** — second slot / vehicle-drone prep picker,
  Ambient bus mix design, AI-path journal-or-document, persistence
  policy, op09 door confirmation.

## Standing rules (pointers, not copies)

- Merge rule: green CI on the head + MERGEABLE/CLEAN, drafts ready
  first, squash-merge, prune after confirming, red stays open.
- Shared GGUF store: `Documents/.Sovereign_GGUFs` via SAF, never
  storage root. TacPlan has zero GGUF surface.
- QA D15: one JSON per QA run at `docs/qa/runs/<date>_<sha>.json`,
  status `pass | fail | flaky | quarantined`.
- Godot D11: in-frustum warmup only, skip on pure-2D
  `gl_compatibility` loading screens. Jolt declined (D5).
