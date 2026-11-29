# ROADMAP.md — Milestones & Blueprint Index
**Project:** TacPlan Shooter · **Version:** 0.1 · **Started:** Aug 2026

Master phases M0→M12 (v1.0 Gold Master). Each milestone's detailed engineering lives in a blueprint section under `blueprint-sections\`; Wave 2 and GOD-TIER P2–P6 plans live in `MASTER-PLAN-REA-WAVE2.md` and `GOD-TIER-MASTER-PLAN.md` with per-phase work orders under `impl\` and `WO-W2-PHASE-*.md`.

## Milestone ladder

| ID | Milestone | Blueprint(s) | Status |
|----|-----------|--------------|--------|
| M0 | Workspace & governance foundation | BP-01 | ✅ DONE (S0) |
| M1 | Godot project opens clean (renderer locked, parse gate) | BP-01 | ✅ DONE (S1 — CP-010/011/012/013) |
| M2 | Deterministic sim core (SimClock, commands, snapshots, replay) | BP-02 | ✅ DONE (S2 — CP-020/021/022; S3 hardened — CP-023) |
| M3 | Planning v1: observation camera + route drawing | BP-03, BP-05 | ✅ DONE (CP-030/031/032) |
| M4 | Full plan vocabulary: stances/go-codes/actions/fields of fire + radial menu | BP-03, BP-05 | ✅ DONE (CP-040/041/042/043) |
| M5 | Execution sim v1: strict adherence, go-code sync, CQS-clean | BP-02, BP-04 | ✅ DONE (CP-050/051/052) |
| M6 | Visibility polygons + GPU fog of war + memory buffer | BP-06 | ✅ DONE (CP-060/061) |
| M7 | Enemy AI + mission loop (detection, engagement, win/fail, replay scrub) | BP-09 | ✅ DONE (CP-070–075) |
| M8 | Touch UX polish (loupe, atlases, MultiMesh props) | BP-05, BP-07 | ✅ DONE (CP-080) |
| M9 | Audio pass (ducking, radio squelch, heartbeat filter) | BP-08 | ✅ DONE (CP-090) |
| M10 | Android release track (Route A preset, Studio/Route B blocked) | BP-10 | ✅ DONE Route A (CP-100/101/102); Route B deferred |
| M11 | 5-ft 2.5D engine & tileset themes | WO-25D | ✅ DONE (CP-103) |
| M12 | Replay portability | WO-REPLAY-MANIFEST-PORTABILITY | ✅ CODE DONE (CP-104A/B/C); CP-104D USER device QA open |

## Dependency graph

```
M0 ──► M1 ──► M2 ──► M3 ──► M4 ──► M5 ──► M7 ──► M10
              │      │             ▲
              │      └──► M8       │
              └──► M6 ─────────────┤   (M6 needs M2 geometry; feeds M7 LOS-detection)
                          M9 ──────┘     (M9 after M5; polish before release)
```

- M6 can start once M2 lands (needs level segment data, not full execution).
- M8/M9 are polish tracks — never before a passing execution-sim gate (scope law).

## Component ownership summary

| Component | Folder | Tech | Primary BPs |
|-----------|--------|------|-------------|
| Game project | repo root (`project.godot`, `scenes\`, `scripts\`, `tests\`) | Godot 4.x, GDScript, gl_compatibility | BP-01…09 |
| Android build | USER-owned | Route A direct Godot export (Route B `android\build` blocked) | BP-10 |
| Governance/canon | `blueprints\` | markdown | all |

## Definition of Done (project-level)

- A player can open a mission, study patrols through true line-of-sight fog, draw two operatives'
  routes with stances and one synchronized go-code, commit, and watch a frame-perfect deterministic
  breach succeed or fail purely on their plan's merit.
- The same snapshot + same command array ALWAYS replays identically (hash-verified).
- A user-built debug APK boots on a mid-range Android phone at stable 60 Hz execution / capped 30 Hz
  planning without thermal throttling artifacts.

## Division of labor (binding)

Agent: code + parse gates + docs. User: Godot install (one-time), Android Studio builds, device
testing, feel verdicts. See RULES.md §2.
