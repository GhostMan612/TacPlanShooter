# BLUEPRINTS.md — Master Index
Each section is a standalone engineering doc distilled from `architecture-blueprint-source.txt`.
Status: ⬜ not started · 🔄 active · ✅ complete

| BP | Title | File | Status |
|----|-------|------|--------|
| 01 | Project Foundation (repo, Godot skeleton, renderer lock) | [BP-01-project-foundation.md](blueprint-sections/BP-01-project-foundation.md) | ✅ |
| 02 | Deterministic Simulation Core (commands, CQS, replay) | [BP-02-deterministic-sim-core.md](blueprint-sections/BP-02-deterministic-sim-core.md) | ✅ |
| 03 | Tactical Vocabulary (routes, stances, go-codes, actions, FoF) | [BP-03-tactical-planning-systems.md](blueprint-sections/BP-03-tactical-planning-systems.md) | ⬜ |
| 04 | Navigation & Pathfinding (AStarGrid2D, adherence law) | [BP-04-navigation-pathfinding.md](blueprint-sections/BP-04-navigation-pathfinding.md) | ⬜ |
| 05 | Touch UI/UX (modal modes, drawing pipeline, loupe, radial) | [BP-05-touch-ui-ux.md](blueprint-sections/BP-05-touch-ui-ux.md) | 🔄 |
| 06 | Visibility & Fog of War (sweep-line, SubViewport masks) | [BP-06-visibility-fog-of-war.md](blueprint-sections/BP-06-visibility-fog-of-war.md) | ⬜ |
| 07 | Mobile Performance & Battery | [BP-07-mobile-performance-battery.md](blueprint-sections/BP-07-mobile-performance-battery.md) | ⬜ |
| 08 | Audio Design (ducking, squelch, heartbeat filter) | [BP-08-audio-design.md](blueprint-sections/BP-08-audio-design.md) | ⬜ |
| 09 | Mission Content & Enemy AI | [BP-09-mission-content-enemy-ai.md](blueprint-sections/BP-09-mission-content-enemy-ai.md) | ⬜ |
| 10 | Build & Release Engineering (Android/Studio handoff) | [BP-10-android-build-release.md](blueprint-sections/BP-10-android-build-release.md) | 🔄 |

## How to work a blueprint

1. Open the BP file — it lists prerequisites, steps, and its exit checkpoint(s)
2. Mirror every step into `CHECKLIST.md` if not already there
3. Each step completion → verify against `CHECKPOINTS.md` gate
4. Log deviations/decisions in the BP's "Decision Log" footer

## Source-of-truth chain

`Tactical Android Game Development.rtf` → `architecture-blueprint-source.txt` (extracted text, canonical) → BP sections (engineering interpretation) → CHECKLIST/CHECKPOINTS (execution). Deviations flow upward as logged Decisions.
