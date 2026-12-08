<!-- Genesis: new file, 8 Dec 2026 — TacPlanShooter repo-root cognitive file, 4-file protocol (Vision-Engine PR #47 pilot pattern). -->
# intent.md — TacPlanShooter

**What this file is.** TacPlanShooter's repo-root cognitive file under
the 4-file Cognitive Root Protocol. The north star, the locked
decisions, the active milestone and its Work Orders, and the explicit
non-goals. Updated per milestone or decision lock; finished phases move
to history, not to the bin. Distinct from the Codex Brain skill and
from the Drive/SQLite Codex store. If this file disagrees with
`RULES.md`, `RULES.md` wins.

## North star

A green, merged, reconciled main — a tactical planning shooter that
plans, previews, and executes deterministically, with the audit program
closed and the laptop gates proving each landing. Nothing ships on a
claim the gates did not prove.

## Where the product stands (verified live 8 Dec 2026)

- **Main is RED:** `61818fb8` ("chore: snapshot local TacPlan working
  tree", 7 Dec 2026). Headless CI FAILURE, mp-lobby SUCCESS. The
  snapshot added 1,291 files, removed 0, changed 66 vs the last green
  main `4c6787fc`. The dump `addons/godot4-asset-vault/` (887 files)
  is part of it, but the dump is not the whole cause: the snapshot's
  own changed `.gd` files are broken (see memory.md).
- **30 open PRs, #43–#72.** All drafts except #43 (ready for review).
  Only #44–#47 are CI-green — and that green is on stale heads
  branched from the old main, so it is not a merge signal. #48 is
  DIRTY. Everything else is headless-red / mp-lobby-green. **Zero
  merges are possible until main goes green.**
- **Merge run approved and waiting:** #43 → #46 → #48 → #47 → #45 →
  #44, in that order (Glenn, 7 Dec 2026 12:50 CST). #43 was rebased
  onto the red main and went red; the run stopped there. #48 needs
  hand conflict resolution diffed against both parents.
- **Handbooks:** 1 book on main (Profiling v1.1 + README). 9 handbook
  draft PRs open (#64–#72 + #69), all PDF-only except #72 (Profiling
  v1.2 + README refresh, merges last). Placed 8 Dec 2026 under
  Glenn's "place everything everywhere" order.
- **Splash:** PR #63 (boot splash `#0B0F14` + fade-in), draft,
  red-inherited. Logo/title art is a separate design task — no
  invented logo, no web-fetched or dump art.
- **REA:** pass 1 + pass 2 done; 12 auto-copy draft PRs open
  (#51–#62), all headless-red by inheritance. Rainbow Six N64
  clean-room decompilation reported (behavioral specs only; the ROM
  and disassembly stay in the clean room, never in the repo).
- **No `docs/qa/` on main** (QA D15 process gap). `docs/REPO_STATE.md`
  is stale (6 Dec, records main `d3d986f4`, 0 open PRs); PR #44
  refreshes it. No `docs/state/` snapshot exists yet.

## Locked decisions

- **Standing merge order (Glenn, 7 Dec 2026 ~17:17 CST):** merge only
  after CI is verified green on the PR head AND the PR is
  MERGEABLE/CLEAN; mark drafts ready first; squash-merge; prune the
  branch only after confirming the merge, as a separate step, never
  chained; red stays open. Applies to handbook and knowledge-base
  draft PRs too. Auto-merge + auto-prune authorized for green PRs.
- **GGUF store — `Documents/.Sovereign_GGUFs` via SAF, never storage
  root.** Canonical for ALL Sovereign Android apps (Glenn, 6 Dec 2026,
  re-confirmed 7 Dec). TacPlan has zero GGUF surface today; the rule
  is recorded for any future on-device AI scope.
- **QA D15 — one JSON file per QA run** at
  `docs/qa/runs/<date>_<sha>.json`; status `pass | fail | flaky |
  quarantined`. Settled by Glenn, 6 Dec 2026.
- **Godot D11 — in-frustum warmup only**, skip on pure-2D
  `gl_compatibility` loading screens. **Jolt declined (D5)** — no 3D
  physics bodies; the sim is deterministic/grid-based.
- **Session 21 unblocked (Glenn, 6 Dec 2026 13:27 CST).** D0 lifted
  the same day — the August Android-only scope no longer blocks
  Windows packaging.
- **S8 — the mp-lobby harness stays separate** (Glenn's blessed
  decision unless vetoed).
- **Decomp boundary (Glenn, 7 Dec 2026 12:26–12:27 CST):**
  proprietary candidates may be decompiled only into separate clean
  rooms outside repo clones; decompiled output is never committed,
  pasted into a repo, or pasted into a report; only behavioral specs
  may cross into reports; decompiled proprietary code is
  understanding-only and nothing from it is copied into any repo.
- **REA auto-copy authorized (Glenn, 7 Dec 2026 ~14:37 CST):**
  differentiators first, GUI/UI/UX second; permissive code only with
  attribution; GPL/AGPL clean-room specs; each copy its own draft PR.
- **Splash rules (Glenn, 7 Dec 2026 ~22:16 CST):** never a plain black
  screen on cold start; animation lasts seconds, not indefinite; no
  video player on the launch path; no web-fetched images; no invented
  logo — use existing art or spec the logo as a separate design task.
- **Handbook placement order (Glenn, 8 Dec 2026 ~00:15 + ~00:17 CST):**
  place every masterbook set the Codex Brain check-in identifies, as
  draft PRs, one set per PR — "place everything everywhere". ZDoom
  placed in both candidate homes (TacPlan thematic, Sovereign-Nodes
  engine). Mantle excluded.
- **Laptop work merges only as PRs from rebased branches** — green CI
  + MERGEABLE/CLEAN, squash-merge, prune after confirming. No direct
  pushes to `main`, no merging diverged branches without rebase +
  green CI (Glenn, 7 Dec 2026 ~17:41 CST).

## Active milestone — green main, then the merge queue

1. **Fix red main — Glenn's call.** Restore the broken changed files
   to last green main `4c6787fc`, repair the local versions in place,
   or another path he names. This gates every merge. Do not guess.
2. **Merge run, in order:** #43 → #46 → #48 → #47 → #45 → #44, each
   rebased, diff read back, CI green on the new head,
   MERGEABLE/CLEAN, draft marked ready, squash-merge, prune after
   confirming. #48 needs hand conflict resolution. #44 goes last with
   the REPO_STATE refresh.
3. **Dump removal:** PR #50 (removes `addons/godot4-asset-vault/`,
   887 files). It does not fix main by itself; it merges under the
   standing rule once the fix lands.
4. **Splash #63:** rebase/verify green once main is green; merge only
   if genuinely green and clean.
5. **Handbook placements #64–#72 + #69:** seven PDF-only placements
   in any order, then Profiling v1.2/README #72 last, each only when
   genuinely green and clean.
6. **REA copy PRs #51–#62:** sequential rebases onto green main,
   fresh CI, merge only when genuinely green and clean.
7. **REPO_STATE refresh + recursion re-verification** after the
   merges. A re-audit is still needed before claiming reconciliation.

## Work Orders (build instructions, not authorization)

- **Dec-4 adversarial audit** — 24 MAJOR + 66 minor, verdict NOT
  RECONCILED. Reconciliation spec S1–S22
  (`docs/reconciliation/specs/`, PR #44 places it in-repo). S22
  closed; S7 fog remainder, S14 route/lethality, S16/PF-E need
  Glenn's call.
- **Profiling audit (5 Dec 2026)** — 11 MAJOR + 18 minor, verdict NOT
  RECONCILED. Plans PF-A through PF-K. PF-E threaded loading reverses
  PR-J's LOADING-stage deletion — needs Glenn's explicit call.
- **Device QA spec** — PF-H in full; execution is Glenn/laptop/Moto
  scope (`~/workspace/your_files/tacplanshooter-device-qa-spec-2026-12-06.md`).
- **Windows packaging track** — P1 landed (PR #33, preset `[preset.1]`);
  P2/P3 remain browser drafts (release workflow, SHA re-pins, drop
  `submodules: recursive`). Signing and WinGet wait for the first live
  GitHub Release; first real release needs a new tag — Glenn's call.
  Never overwrite orphan tags `v1.0.0` / `v1.0.0-rc1`.
- **REA follow-up wiring** (specs in the PR bodies): #55 Foresee
  activation in `PlanningRoot`; #59 caller for `set_planned_route()`;
  #53 go-code schedule UI panel; #52 `SimWorld` RNG migration; #61
  `PlanningRoot` wiring + journaled hold-set + multi-floor snapshot.
  #62 live-fire wiring needs a decision first.

## Explicit non-goals

- No threaded loading (PF-E) until Glenn's explicit call.
- No live-fire wiring of LOS-as-probability (#62) until decided.
- No monetization decision (D1) — C9 parked until D1.
- No first GitHub Release until a new tag is chosen by Glenn.
- No GGUF / on-device AI surface until a scope is decided.
- No re-freeze of any tag; no merging a diverged laptop branch
  without rebase + green CI.
