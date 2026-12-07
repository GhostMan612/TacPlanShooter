# N64 Clean-Room Architectural Mining Report (`D:\rea\n64`)

> **Date:** 2026-12-01  
> **Checkpoint Target:** `CP-115`  
> **Provenance Class:** `[CALLER-SIDE GHIDRA / NON-REA]`  
> **Clean-Room & Safety Law:** Strict adherence to `RULES.md` §1.4 — zero verbatim copyrighted source code, zero raw ROM bytes, zero real-world operator surnames (`MR_*`), and zero real-world weapon brand trademarks (`MK_*`). Only architectural patterns, memory/table structures, state machines, and clean-room algorithm designs are extracted and synthesized below.

---

## 1. Provenance & Admission Ledger (`[CALLER-SIDE GHIDRA / NON-REA]`)

Raw Nintendo 64 MIPS cartridge images (`0x80371240` big-endian `.z64`, 16-bit byte-swapped `.v64`, and 32-bit little-endian `.n64`) are outside REA 6.4.0's native binary admission lane (`D:\rea\n64\_work\REA_ADMISSION_RESEARCH.md`). Accordingly, **zero REA Evidence IDs are claimed** for this corpus.

All 12 images in `D:\rea\n64` were analyzed caller-side using:
1. Endianness normalization to standard big-endian `.z64` (`0x80371240` header magic) and SHA-256 / CRC1 / CRC2 integrity verification (`D:\rea\n64\_work\rom-inventory.json`).
2. **Ghidra 12.1.4 Headless (`MIPS:BE:32:default:default`)** decompilation of ROM entry points and Rainbow Six mission/planning/event functions (`D:\rea\n64\_work\R6_N64_MISSION_STATE_MACHINE.md`, `r6_events_decomp.log`, `r6_events2_decomp.log`, `r6_mission_decomp.log`, `r6_slots_decomp.log`, `doom64-decomp.log`, `starwars_decomp_full.log`).
3. Structural string, label-table, and cross-title differential audits (`D:\rea\n64\_work\N64_CONSOLIDATED_AUDIT.md`, `cross-title-deep-dive.md`, `strings-provenance-deep-dive.md`, `r6_label_strings.json`).

### 1.1 Normalized Corpus Inventory (12 Images, 9 Distinct Titles)

| # | Serial | Internal Name | Region / Ver | Source Order | Size (MiB) | Entry Point | CRC1 / CRC2 | Boot Cluster |
|---|--------|---------------|--------------|--------------|-----------:|-------------|-------------|--------------|
| 1 | `NR6E` | `RAINBOW SIX` | E / v0 | `z64/BE` | 16.0 | `0x80000400` | `0x392a0c42` / `0xb790e77d` | Standard libultra BSS clear + thread spawn |
| 2 | `NGEE` | `GOLDENEYE` | E / v0 | `z64/BE` | 12.0 | `0x80000400` | `0xdcbc50d1` / `0x09fd1aa3` | Standard libultra entry (Rareware) |
| 3 | `NGEE` | `GOLDENEYE` | E / v0 | `v64` (padded 16 MiB) | 16.0 | `0x80000400` | `0xdcbc50d1` / `0x09fd1aa3` | Same CRC1/CRC2 as #2 (16-bit swapped dump) |
| 4 | `NPDE` | `Perfect Dark` | E / v1.1 | `z64/BE` | 32.0 | `0x80001000` | `0x41f2b98f` / `0xb458b466` | Custom Rareware 0x80001000 boot stub |
| 5 | `NPDP` | `Perfect Dark` | P / v0 | `v64` | 32.0 | `0x80001000` | `0xe4b08007` / `0xa602ff33` | PAL multi-language split vs NTSC-U (`NPDE`) |
| 6 | `NDME` | `Doom64` | E / v0 | `z64/BE` | 8.0 | `0x80000400` | `0xa83e101a` / `0xe937b69d` | Standard libultra entry (Midway) |
| 7 | `NZSE` | `ZELDA MAJORA'S MASK` | E / v0 | `n64` -> `z64` | 32.0 | `0x80080000` | `0x5354631c` / `0x03a2def0` | Custom relocated boot + compressed DMA table |
| 8 | `NMQE` | `PAPER MARIO` | E / v0 | `z64/BE` | 40.0 | `0x80125c00` | `0x65eee53a` / `0xed7d733c` | Custom TLB/relocated boot (`0x80125c00`) |
| 9 | `NMQE` | `PAPER MARIO` | E / v0 | `v64` | 40.0 | `0x80125c00` | `0x65eee53a` / `0xed7d733c` | Identical normalized SHA-256 to #8 |
| 10 | `NSWE` | `Shadow of the Empire` | E / v1.2 | `z64/BE` | 12.0 | `0x80000400` | `0x4dd7ed54` / `0x74f9287d` | Standard libultra + optional LZ unpack stub |
| 11 | `NALE` | `SMASH BROTHERS` | E / v0 | `z64/BE` | 16.0 | `0x80100400` | `0x916b8b5b` / `0x780b85a4` | High-RAM relocated BSS clear (`0x80100400`) |
| 12 | `NDWE` | `DAIKATANA` | E / v0 | `n64` -> `z64` | 16.0 | `0x80188000` | `0xd0151ab0` / `0xfe5ca14b` | Relocated high-RAM entry (`0x80188000`) |

---

## 2. Rainbow Six N64 (`NR6E`) Deep Architectural Extraction (`[CALLER-SIDE GHIDRA / NON-REA]`)

The Saffire / Red Storm N64 port (`NR6E`) is the closest structural ancestor to `TacPlan Shooter` in the entire corpus. Ghidra decompilation of its planning, event-table, special-object, and mission-state routines yields six directly transferable clean-room architectures:

### 2.1 Mission Phase Loop & 4-Fireteam Slot Array (`FUN_80052a00`)
- **Observed Structure:** The planning screen maintains an explicit 4-fireteam table (`Red`, `Blue`, `Green`, `Gold`; fixed `0x68`-byte struct stride per fireteam slot) and a 42-slot operative roster table (`MR_*`) backed by a dedicated 5-slot reserve pool so wounded/incapacitated specialists do not soft-lock campaign progression.
- **UI State Separation:** A 22-entry modal screen index (`UIM_*`) cleanly separates briefing, intel slides (13 `SLIDE_M00..M12` mission slides), roster/kit assignment, planning, execution, and mission summary.
- **TacPlan Shooter Alignment:** Already mirrored by `MissionPrepScreen` (5 tabs + 2–4 operatives across `Red`/`Blue`/`Green`/`Gold` via `SquadConfig`) and `ScreenRouter`.

### 2.2 18-Event Modal Planning Input Dispatch (`FUN_800524e0`, `r6_events_decomp.log`)
- **Observed Structure:** Planning UI binds 18 discrete controller events (`eventA`, `eventB`, `eventS`, `eventL`, `eventR`, `eventZ`, `eventCU/CD/CL/CR`, `eventSU/SD/SL/SR`, `eventJU/JD/JL/JR`) to thin dispatch thunks (`FUN_800527c0..FUN_800529e0`) that read five structured UI list controllers:
  - `goCodeList` (`Alpha`..`Delta` synchronized holds)
  - `modeList` (ROE / movement mode selection)
  - `waypointEditList` & `ctlWaypointEdit` (per-node editing)
  - `landmarkTypeList` (tactical point-of-interest camera jumps)
- **Transferable Upgrade:** Extend `GamepadMapper` with D-Pad tactical actions (`cycle_landmark_next`, `cycle_landmark_prev`, `cycle_stance`, `cycle_mode`) and route joypad button presses inside `PlanningRoot._unhandled_input()` so mobile HID controllers (Backbone/Kishi/Xbox/DualSense) have parity with touch gestures.

### 2.3 Planning Overview & 1-Tap Landmark Camera Cycling (`FUN_80052a00`)
- **Observed Structure:** On low-resolution 4:3 N64 displays (an exact UX analog to 6-inch portrait Android screens), free panning across multi-floor compounds is slow. `NR6E` tracks `posOverview`, `dimOverview`, `sLevelNum`, `sLandmarkNum`, and `sLandmarkTotal` so a single tap cycles the camera directly across tactical landmarks (Insertion -> Objectives -> Special Objects -> Chokepoints -> Extraction), automatically switching active floor when the next landmark resides on another level.
- **Transferable Upgrade:** Implement `LandmarkCycler` (`scripts/planning/landmark_cycler.gd`) + a compact `LM` HUD button and `PlanningRoot.cycle_landmark(step)` focusing both 2D `MissionCamera` and 2.5D `WorldView3D.camera` across floors.

### 2.4 Interactive Special Objects & Specialist Skill Scaling (`FUN_8002c664`, `FUN_80051bd8`)
- **Observed Structure:** The label table exposes three interactive objective object classes (`SPECIALOBJECT_BOMB`, `SPECIALOBJECT_SECURITY`, `SPECIALOBJECT_COMPUTER`) paired with 12 equipment item categories including dedicated `ITEM_DEMOLITIONS_KIT` and `ITEM_ELECTRONICS_KIT`. In `FUN_80051bd8` (waypoint placement `eventA`), dropping a waypoint near object types `10`, `11`, or `12` (`BOMB`, `SECURITY`, `COMPUTER`) auto-assigns waypoint action `0x18` (Interact/Disarm/Hack).
- **Transferable Upgrade:** Implement deterministic `SpecialObjectSystem` (`scripts/sim/special_object_system.gd`) inside `SimWorld`:
  - Three kinds: `&"bomb"`, `&"computer"`, `&"security"`.
  - Integer-scaled per-tick interaction dwell (`required_units = required_ticks * 100`) accelerated by `demolitions` (for bombs) and `electronics` (for computers and security hubs, plus an `ELECTRONICS KIT` gear option in `MissionPrepScreen`).
  - Optional ticking bomb fuse (`fuse_ticks > 0`) that detonates on zero and fails the mission via `VictoryConditions` (`&"bomb_detonated"`).
  - Completing a `&"security"` hub disables building alarm amplification (reducing non-gunshot acoustic propagation radius), de-escalates unengaged sentries, and unlocks linked security doors.

### 2.5 Patrol Circuits & Seeded Randomized Routes (`aiactor.c`: `ROUTEDEF`, `RANDROUTEDEF`, `CARROUTEDEF`)
- **Observed Structure:** `NR6E`'s actor subsystem defines three route schemas: authored patrol loops (`ROUTEDEF`), seeded randomized patrol loops (`RANDROUTEDEF`), and vehicle routes (`CARROUTEDEF`).
- **Transferable Upgrade:** `EnemyAi.State.PATROL` existed in `TacPlan Shooter` as an enum state, and campaign JSON maps had empty `"patrol": []` arrays, but sentries stood stationary until alerted. Implement pure-sim `PatrolRouteGenerator` (`scripts/sim/ai/patrol_route_generator.gd`) with:
  - Explicit `"patrol": [[x, y], ...]` validation (`ROUTEDEF`).
  - Deterministic seeded 2–3 waypoint corridor loop generation (`RANDROUTEDEF`) using an isolated local RNG seeded from `(mission_seed, unit_id, floor_idx)` so `SimWorld.rng` combat sequences are never perturbed.
  - Seamless GOAP interruption in `AiCoordinator` the instant contact, breach acoustics, suppression, or drone spotting occurs.

### 2.6 Mission Victory/Defeat Evaluators & Difficulty Labels (`VICTCOND`, `DEFCOND`, `DIFFICULTY_*`)
- **Observed Structure:** Data-driven condition evaluators (`VICTCOND` / `DEFCOND`) separate mission success/failure criteria from actor AI, alongside explicit difficulty tiers (`DIFFICULTY_RECRUIT`, `DIFFICULTY_VETRAN`).
- **Transferable Upgrade:** Wire `SimWorld.difficulty` (`RECRUIT`, `VETERAN`, `TIER_ONE`) end-to-end across `MissionPrepScreen`, `CombatSystem.reaction_for_world()`, `GoapPlanner.should_replan()`, `SpecialObjectSystem` (`min_difficulty` gating), and `MissionGrading` RP multipliers (`0.85x` / `1.0x` / `1.35x`).

---

## 3. Cross-Title N64 Clean-Room Patterns (`[CALLER-SIDE GHIDRA / NON-REA]`)

### 3.1 GoldenEye 007 (`NGEE`) & Perfect Dark (`NPDE` / `NPDP`)
- **Difficulty-Gated Mission Objectives:** Higher difficulties (`Agent` / `Secret Agent` / `00 Agent`) do not merely turn enemies into bullet sponges — they activate additional secondary objectives (e.g., extra security terminal disables or intel grabs) and tighten AI reaction windows.
  - **TacPlan Shooter Application:** `SpecialObjectSystem.load_from_map(..., difficulty)` filters objects by `min_difficulty` (`0` = all tiers, `1` = Veteran+, `2` = Tier One bonus objective), paired with reaction scaling (`1.35x / 1.0x / 0.8x`) and GOAP replan cadence (`24 / 12 / 8` ticks).
- **Clean Localization Splits:** Differential audit of `NPDP` (PAL: ES/FR/IT/DE) vs `NPDE` (NTSC-U: EN) shows zero hardcoded structural key drift between language tables — matching `TacPlan Shooter`'s `LocalizationCatalog` pattern.
- **Scenario Modifiers:** Perfect Dark's Combat Simulator strings highlight modular match mutators (one-hit-kill, briefcase/extraction hold, no shields) that align directly with `TacPlan Shooter`'s PvP `"extraction"` / Fair Play / blind-timer lobby direction.

### 3.2 Doom 64 (`NDME`)
- **Per-Sector Ambient Mood Lighting:** Doom 64 achieved dramatic tactical atmosphere on constrained 1997 hardware by tinting sector ambient light and point-light warmth per zone (`DAY`, `LOW_LIGHT`, `NIGHT`, crimson `ALERT`) rather than relying on heavy multi-pass shadows or MSAA.
  - **TacPlan Shooter Application:** Campaign JSON maps already specify `"lighting": "DAY" | "LOW_LIGHT" | "NIGHT"`, which `WorldView3D` previously ignored. Wire `GreyboxMap.lighting` -> `MapLoader` -> `WorldView3D.apply_lighting_preset()` (keeping `gl_compatibility` and `msaa_3d = 0` intact), automatically shifting to `&"ALERT"` crimson lighting when a bomb detonates.

### 3.3 Majora's Mask (`NZSE`), Paper Mario (`NMQE`), Star Wars: SotE (`NSWE`), Smash Bros. (`NALE`), Daikatana (`NDWE`)
- **Deterministic Clock Schedules (`NZSE`):** NPC routines driven by integer tick clocks remain 100% reproducible across resets — directly reinforcing our 60 Hz deterministic patrol dwell/loop stepper (`PATROL_DWELL_TICKS = 24`) and snapshot/restore parity.
- **Isolated Sub-Streams & Compact Asset Streaming (`NMQE`, `NSWE`):** Custom LZ/relocated boot stubs keep memory footprints bounded without runtime allocations; mirrored in our zero-allocation `MultiMeshInstance3D` 2.5D pipeline and isolated `PatrolRouteGenerator` RNG seed mixing.
- **Hitstop / Stun Clarity (`NALE`):** Crisp telegraphing of stun/shield windows informs our existing flashbang stun rings and special-object completion journal events surfaced in `TacticalScanner` and `AarScreen`.

---

## 4. `TacPlan Shooter` Implementation Matrix (`CP-115`)

| N64 Clean-Room Pattern | Source Title(s) (`[NON-REA]`) | Target Module(s) in `TacPlan Shooter` | Determinism / Purity Guarantee |
|------------------------|-------------------------------|---------------------------------------|--------------------------------|
| Interactive Special Objects (`BOMB` / `COMPUTER` / `SECURITY`) + Skill Scaling | `NR6E` (`FUN_8002c664`, `FUN_80051bd8`), `NGEE` / `NPDE` | `scripts/sim/special_object_system.gd`, `sim_world.gd`, `victory_conditions.gd`, `tactical_scanner.gd`, `aar_screen.gd` | Pure `RefCounted` integer progress units; persisted in `MissionSnapshot` |
| Authored (`ROUTEDEF`) & Seeded (`RANDROUTEDEF`) Guard Patrol Circuits | `NR6E` (`aiactor.c`), `NZSE` | `scripts/sim/ai/patrol_route_generator.gd`, `enemy_ai.gd`, `ai_coordinator.gd`, `sim_world.gd`, `data/maps/op02,04,06,09` | Local seeded RNG mix; never touches `SimWorld.rng`; GOAP interrupts on contact |
| Difficulty-Tiered Operations (`RECRUIT` / `VETERAN` / `TIER ONE`) | `NR6E` (`DIFFICULTY_*`), `NGEE`, `NPDE` | `sim_world.gd`, `combat_system.gd`, `goap_planner.gd`, `mission_grading.gd`, `mission_prep_screen.gd`, `planning_root.gd` | Default `VETERAN (1)` preserves 100% legacy baseline behavior & hashes |
| 1-Tap Landmark Camera Jump + D-Pad Controller Bindings | `NR6E` (`FUN_80052a00`, `FUN_800524e0`) | `scripts/planning/landmark_cycler.gd`, `scripts/ui/gamepad_mapper.gd`, `scripts/planning/planning_root.gd` | Read-only camera/UI focus; zero sim mutation outside `_physics_process` |
| Sector Mood Lighting Presets (`DAY` / `LOW_LIGHT` / `NIGHT` / `ALERT`) | `NDME` (Doom 64) | `greybox_map.gd`, `map_loader.gd`, `scripts/view3d/world_view_3d.gd` | Zero MSAA, `gl_compatibility` safe, driven by map metadata + sim detonation state |
