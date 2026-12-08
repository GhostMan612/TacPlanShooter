<!-- Genesis: new file, 8 Dec 2026 — TacPlanShooter repo-root cognitive file, 4-file protocol (Vision-Engine PR #47 pilot pattern). -->
# brain.md — TacPlanShooter

**What this file is.** TacPlanShooter's repo-root cognitive file under
the 4-file Cognitive Root Protocol. A map, not an encyclopedia:
directory / module topology, entry points, commands, and typed links
to external knowledge. Pointers only — never inline full docs. Every
path in the on-main sections below was verified against main's tree
(`61818fb8`, 8 Dec 2026). Paths in open PRs are marked as such and are
NOT on main yet. Distinct from the Codex Brain skill and from the
Drive/SQLite Codex store. If this file disagrees with `RULES.md`,
`RULES.md` wins.

**Honest note.** These four files make the repo self-aware; the loop
comes from running, not from the files. Nothing here heals, teaches,
builds, or improves the repo by itself — the self-healing loop is the
standing merge rule + CI + the laptop gates, run repeatedly. This file
points at the real state (`docs/REPO_STATE.md`, the live PR list, the
real decisions); it does not duplicate it. There is no `docs/state/`
snapshot yet — do not cite one as on-main.

## Read order

`soul.md` → `intent.md` → `memory.md` → `brain.md`, before touching
code. (`AGENTS.md` carries the same instruction.)

## Topology (on main)

```
.                               # repo root
├── project.godot               # Godot 4 project; main scene scenes/splash.tscn
│                               # viewport 1080x1920, handheld, stretch canvas_items,
│                               # aspect expand, renderer gl_compatibility
├── export_presets.cfg          # Windows Desktop [preset.1] (P1); release Android
│                               # preset would take [preset.2]
├── export_presets.cfg.example
├── default_bus_layout.tres
├── AGENTS.md / CLAUDE.md / PROVENANCE.md / README.md / RULES.md
│                               # AGENTS.md: how to work here; RULES.md: canonical law
│                               # (wins every conflict); CLAUDE.md / PROVENANCE.md:
│                               # provenance + agent notes
├── .github/workflows/          # headless-ci.yml + mp-lobby-ci.yml (CI is the gate)
├── scenes/                     # splash.tscn, title.tscn, loading.tscn + planning scenes
├── scripts/                    # GDScript — see Modules
│   ├── sim/                    # SimWorld, combat, enemy AI, GOAP, RNG
│   ├── planning/               # planning_root, controller, ghost preview, route planner,
│   │                           # tactical plan schema, map renderer
│   ├── ui/                     # splash/title/AAR/roster screens, theme manager, ui_kit
│   ├── view3d/                 # world_view_3d, tactical camera
│   ├── audio/                  # tactical audio, adaptive BGM
│   ├── net/                    # 2P LAN lobby (CommitReveal, per-faction fog)
│   ├── debug/                  # frame telemetry, frame budget HUD, thermal source
│   ├── autoload/               # thermal_source.gd + other autoloads
│   ├── meta/                   # mission grading, seed manager (seed_manager.gd GONE;
│   │                           # only its .uid remains — see verification note)
│   ├── editor/                 # editor tooling
│   ├── vfx/                    # effects
│   ├── tileset_theme.gd / tileset_theme_registry.gd
├── tests/                      # harnesses: scene smoke, determinism, replay manifest,
│                               # meta progression, map editor, View3D combat/planning,
│                               # GOD-TIER P5, N64 mined systems, seed manager (starter-map
│                               # seeder — not a test for the deleted seed_manager.gd)
├── data/                       # maps/*.json (4 changed in the snapshot)
├── assets/                     # icons (code_alpha/bravo/charlie/delta, stance icons)
├── addons/                     # tacplanshooter_hd/ (packs) + godot4-asset-vault/
│                               # (the 887-file dump — PR #50 removes it)
├── blueprints/                 # WO-SESSION-21, WO-25D, decisions, N64-CLEANROOM-MINING-REPORT.md
├── docs/                       # REPO_STATE.md (stale), FRAME-BUDGETS.md, WINDOWS-EXPORT.md,
│                               # RELEASE-SIGNING.md, PRIVACY-POLICY.md, BUILD-IN-ANDROID-STUDIO.md,
│                               # TacPlanShooter_Code_Audit_77c064b.md, audits/, decisions/,
│                               # handbooks/, store/
├── docs/handbooks/             # 1 book on main: Profiling v1.1 + README.md
├── screenshots/                # snapshot-added PNGs (screenshots, not logo art)
├── tools/                      # repo tooling (verify_assets.py + harnesses)
├── tacplan_art_pack.zip / tacplan_portraits_pack.zip
└── .gitignore
```

## Modules

- `scripts/sim/` — the deterministic core. `SimWorld` (battle modes
  REAL_TIME / TURN_BASED, `step()` dispatcher with shared tail),
  `CombatSystem` (interrupts, duel resolution), `EnemyAi` (GOAP,
  weighted-odds AI modes with hysteresis), `DeterministicRng`
  (pre-generated 1024-entry table + saved cursor), `Visibility`
  (three-layer fog: live refcounts, sticky discovered, contacts with
  last-known cell + sim tick), `ai_coordinator.gd`.
- `scripts/planning/` — `planning_root.gd` (the planning scene root;
  `simulate()` takes 4 args incl. `seed_val`), `planning_controller.gd`
  (PlanPhase PLAN / FORESEE / COMMITTED), `ghost_preview_sim.gd`
  (Foresee + free in-turn rewind; hypothetical enemy orders),
  `route_planner.gd` (mode x speed waypoints, go-code schedule, route
  exposure legs), `tactical_plan_schema.gd` (pre-play plan save/load),
  `map_renderer.gd`, `tap_in_controller.gd` (HOLD_GO_CODE).
- `scripts/ui/` — `splash_screen.gd` (first-scene splash: 1.8 s timer,
  tap-to-skip, fade-in 0.25 s), `title_screen.gd`, `aar_screen.gd`
  (mission grading display), `theme_manager.gd` + `ui_kit.gd`
  (DARK_TACTICAL default `#0B0F14`).
- `scripts/view3d/` — `world_view_3d.gd`, `tactical_camera_3d.gd`
  (camera priority order + quadrant snap, FOV zoom).
- `scripts/audio/` — `tactical_audio.gd`, `adaptive_bgm.gd`
  (S11 footsteps wired via `play_flashbang()`; S12 unwired files
  dropped in PR #48).
- `scripts/net/` — 2-player LAN lockstep lobby (Session 21 Track 2):
  CommitReveal hash exchange, per-faction fog isolation.
- `scripts/debug/` — `frame_telemetry.gd` (opt-in/debug-only, never
  in release), `frame_budget_hud.gd`, `frame_telemetry_logger.gd`,
  `cpu_process_sampler.gd` (1 Hz `Performance.TIME_PROCESS`).
- `scripts/autoload/` — `thermal_source.gd` (GPU leg reads
  FrameTelemetry via `get_gpu_ms()` — PR #43; CPU leg reads the
  sampler, not `Performance` directly).
- `scripts/meta/` — `mission_grading.gd` (`split_xp` is MISSING on
  current main — the snapshot's version dropped it; see memory.md),
  `seed_manager.gd` deleted (only `.uid` remains).

## Entry points

- `project.godot` — `run/main_scene="res://scenes/splash.tscn"`.
  Boot splash: `boot_splash/bg_color` `#0B0F14` (PR #63, draft);
  `boot_splash/image` deliberately unset — no TacPlan logo/splash art
  exists in the tree.
- `scenes/splash.tscn` + `scripts/ui/splash_screen.gd` — first scene;
  headless goes straight to `ScreenRouter.Stage.TITLE`.
- `scripts/planning/planning_root.gd` — planning scene root.
- `scripts/sim/` `SimWorld.step()` — the sim tick; `step()` dispatches
  on `BattleMode` with a shared update tail.
- `.github/workflows/headless-ci.yml` — the gate: import passes, asset
  pipeline integrity gate (`verify_assets.py`), parse gate, boot
  smoke, then the nine harnesses (see memory.md).

## Commands (exact; CI is the acceptance authority for GDScript)

- Read live state (no local clone — execution-risk hold):
  `gh api repos/GhostMan612/TacPlanShooter/branches/main --jq
  '.commit.sha'`; `gh api .../pulls?state=open&per_page=100`;
  `gh api .../pulls/N --jq '{draft, mergeable, mergeable_state,
  head}'`; `gh api .../commits/<sha>/check-runs`.
- Verify a tree: `gh api '.../git/trees/<sha>?recursive=1' --jq
  '.tree[].path'` (nested paths need `?recursive=1`).
- Write via the Git Data API (JSON payload files + `--input`):
  blob → tree (`base_tree`) → commit → ref → draft PR. Never pass a
  large base64 string as an argument.
- Merge: `gh pr ready N` then `gh pr merge --squash` (REST endpoints
  404 on this token). Prune only after confirming the merge, as a
  separate step, never chained.
- No Godot binary exists on this VM — GDScript cannot be parse-checked
  locally. No Java/Android SDK, no device. Flutter/Gradle/device gates
  run on Glenn's laptop (Tinsel).
- Working files: `~/workspace/` (never `/tmp` — wiped mid-task).

## Knowledge links (typed)

- **Handbooks on main** (`docs/handbooks/`, 1 book + `README.md`):
  Godot 4 Profiling / Mobile Frame Budgets v1.1. 9 more in open draft
  PRs #64–#72 + #69 (Godot 4 base, Testing & QA, OSS/SBOM,
  Media/FFmpeg, Gradle/NDK/16KB, Git/CI-CD, Windows Packaging,
  ZDoom-GZDoom thematic, Profiling v1.2 + README refresh).
- **Blueprints** (`blueprints/`): WO-SESSION-21-PREP-FLOW-AND-2P-LOBBY,
  WO-25D, `decisions/`, N64-CLEANROOM-MINING-REPORT.md (snapshot-added;
  the R6 decomp report itself lives outside the repo).
- **Audits** (`docs/audits/`, `docs/reconciliation/specs/` — PR #44
  places them in-repo; draft, not on main yet): Dec-4 adversarial
  audit (24 MAJOR + 66 minor), profiling audit (11 MAJOR + 18 minor),
  device QA spec, Windows packaging track.
- **Drive — "coding cheat sheets" folder** (Google Drive, link only —
  do not move; the Codex Brain skill inventories it by path, 64 sets
  as of 8 Dec 2026). PDFs are human reading; the canonical agent
  memory is Markdown.
- **REA reports** (outside the repo):
  `~/workspace/tacplan-rea/rea-pass-1-2026-12-07.md` (245 lines),
  `~/workspace/tacplan-rea/rea-pass-2-2026-12-07.md` (646 lines),
  `~/workspace/tacplan-rea-copy/rollup-2026-12-07.md` (12/12 draft
  PRs, +2,185/−23),
  `~/workspace/rea-cleanrooms/tacplan-shooter/rainbow-six-n64/REA-REPORT.md`
  (359 lines; ROM + disassembly stay in the clean room).
- **Sweep + merge-run records** (outside the repo):
  `~/workspace/tacplan-vm-sweep/triage/triage-report-2026-12-06.md`,
  `~/workspace/tacplan-merge-run/pr43/headless_failed.log`,
  `~/workspace/tacplan-main-repair/diagnosis-2026-12-07.md`,
  `~/workspace/tacplan-main-repair/pr50_headless.log`,
  `~/workspace/tacplan-merge-run/green-check-2026-12-08.log` (all 30
  PRs, live CI + mergeable state).

## Pending — in open PRs, NOT on main (do not cite as on-main paths)

- **Merge run #43/#46/#48/#47/#45/#44** — sweep fixes; #43 rebased
  onto red main (`478f7990`), red by inheritance; #48 DIRTY (hand
  conflict resolution owed); #44 places `docs/audits/` +
  `docs/reconciliation/specs/` + the REPO_STATE refresh.
- **#49 S14 door-breach** — DIRTY + headless-red; route-vs-lethality
  call owed.
- **#50 dump removal** — removes `addons/godot4-asset-vault/` (887
  files); headless failure; does not fix main alone.
- **#51–#62 REA copies** — 12 draft PRs; sequential rebases owed
  after main goes green.
- **#63 boot splash** — `project.godot` boot-splash color + splash
  fade-in; logo is a separate design task.
- **#64–#72 + #69 handbooks** — 9 draft PRs; #72 merges last (its
  README describes the other books).
