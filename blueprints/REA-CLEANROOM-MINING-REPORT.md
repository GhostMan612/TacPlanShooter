# REA Clean-Room Mining Report & Next-Wave Target Matrix

**Project:** TacPlan Shooter (`C:\TacPlan Shooter`)
**Date:** 2026-11-29
**Policy:** Strict Clean-Room (`RULES.md` §1.4) — numeric ratios, state-machine mechanics, structural schemas, memory/pool architectures, and mobile/Android packaging lessons ONLY. Zero verbatim source code, prose, identifiers, character/weapon names, audio, or graphics copied from any `D:\rea\*` folder.

---

## Part I — Clean-Room Harvest Across All 7 Inspected `D:\rea\*` Titles

### 1. `D:\rea\tom clancy's rainbow six` (Highest Tactical & Planning Yield)
*Reference artifacts: `ULTRA_DEEP_REA_REPORT.md`, `_rea_work\constants_table.md` (394 constants), `_rea_work\game-assets-deep-dive.md`, structural samples of `.pln`, `DoubleBluffVicCond.txt`, `.kit`, `.hst`.*

| Mined Pattern | Clean-Room Ratio / Architecture | Status in `TacPlan Shooter` | Target File(s) |
| :--- | :--- | :--- | :--- |
| **3-State Alertness Sensory Scaling** | Vision cosine half-angle widens (`UNAWARE 35 deg -> ALERTED 48 deg -> COMBAT 60 deg`; peripheral `75 -> 85 -> 95`) and acoustic listening radius scales (`1.0x -> 1.17x -> 1.33x`) | **Implemented (this batch)** | [threat_blackboard.gd](file:///c:/TacPlan%20Shooter/scripts/sim/ai/threat_blackboard.gd), [ai_coordinator.gd](file:///c:/TacPlan%20Shooter/scripts/sim/ai/ai_coordinator.gd) |
| **Alertness-Scaled Flashbang Daze** | Unaware defenders are dazed `2.5x` longer (`150` ticks / `2.5s`) than alerted (`90` ticks / `1.5s`) or combat-ready (`60` ticks / `1.0s`), rewarding silent stealth approaches before breach | **Implemented (this batch)** | [threat_blackboard.gd](file:///c:/TacPlan%20Shooter/scripts/sim/ai/threat_blackboard.gd), [sim_world.gd](file:///c:/TacPlan%20Shooter/scripts/sim/sim_world.gd) |
| **Max Concurrent Sound Seekers** | Cap simultaneous acoustic responders at `MAX_CONCURRENT_SOUND_SEEKERS = 5` nearest listeners per sound event so room anchors hold objectives instead of map-wide stampedes | **Implemented (this batch)** | [threat_blackboard.gd](file:///c:/TacPlan%20Shooter/scripts/sim/ai/threat_blackboard.gd), [ai_coordinator.gd](file:///c:/TacPlan%20Shooter/scripts/sim/ai/ai_coordinator.gd) |
| **Contextual Ally Morale Steadiness** | Nearby friendly within `4.0` cells reduces flashbang morale shock (`-18` vs `-25`) | **Implemented (this batch)** | [ai_coordinator.gd](file:///c:/TacPlan%20Shooter/scripts/sim/ai/ai_coordinator.gd), [sim_world.gd](file:///c:/TacPlan%20Shooter/scripts/sim/sim_world.gd) |
| **Armor / Injury Acoustic Jangle** | Movement acoustic multiplier scales with stance (`0.35 / 1.0 / 1.5`), armor weight (`light 0.85`, `medium 1.0`, `heavy 1.35`, `shield 1.45`), and wounded state (`1.15x`) | **Implemented (this batch)** | [sim_operative.gd](file:///c:/TacPlan%20Shooter/scripts/sim/sim_operative.gd) |
| **Skill & Leadership Modifiers** | `firearms` skill modifies shot accuracy (`-6%..+10%`); `demolitions` scales C4 breach fuse (`0.65x..1.10x`); `SquadConfig.leadership_modifier()` scales Tap-In cooldown (`0.70x..1.15x`) | **Implemented (this batch)** | [sim_operative.gd](file:///c:/TacPlan%20Shooter/scripts/sim/sim_operative.gd), [combat_system.gd](file:///c:/TacPlan%20Shooter/scripts/sim/combat_system.gd), [squad_config.gd](file:///c:/TacPlan%20Shooter/scripts/sim/squad_config.gd), [sim_world.gd](file:///c:/TacPlan%20Shooter/scripts/sim/sim_world.gd) |
| **1-Tap Default Squad Plan (`PromptForDefaultPlan`)** | Auto-generates deterministic multi-op entry routes toward objectives/exits with pre-door `cautious` stance, `ALPHA` Go-Code hold, and breach charges | **Implemented (this batch)** | [auto_planner.gd](file:///c:/TacPlan%20Shooter/scripts/planning/auto_planner.gd), [planning_root.gd](file:///c:/TacPlan%20Shooter/scripts/planning/planning_root.gd) |
| **Declarative Plan Schema & Lockstep Hash** | Versioned plan dictionary + canonical SHA-256 constants/map/seed handshake verification | **Shipped (Phase 1 working tree)** | [tactical_plan_schema.gd](file:///c:/TacPlan%20Shooter/scripts/sim/tactical_plan_schema.gd), [lockstep_session.gd](file:///c:/TacPlan%20Shooter/scripts/net/lockstep_session.gd) |

---

### 2. `D:\rea\space-grunts` (47 Un-Obfuscated LibGDX Java Classes)
*Reference artifacts: `analysis\jadx-java-audit.json`, `DungeonRoom.java`, `TileMap.java`, `FX.java`, `Light.java`, `DirectionGestureDetector.java`.*

| Mined Pattern | Clean-Room Ratio / Architecture | Status in `TacPlan Shooter` | Target File(s) |
| :--- | :--- | :--- | :--- |
| **Deterministic Room-and-Corridor Generator** | Seeded placement of non-overlapping rectangular rooms, L-corridor stitching + flank loop, threshold doors, breachable interior `&"drywall"` partitions, `INSERTION`/`EXTRACTION`/`objectives`/`ai_spawns`, plus reachability verification | **Implemented (this batch)** | [procedural_map_generator.gd](file:///c:/TacPlan%20Shooter/scripts/sim/procedural_map_generator.gd), [map_editor_screen.gd](file:///c:/TacPlan%20Shooter/scripts/editor/map_editor_screen.gd), [two_player_screen.gd](file:///c:/TacPlan%20Shooter/scripts/ui/two_player_screen.gd) |
| **Persistent Floor Scorch Decals (`renderPass = -1`)** | Pre-allocated 64-slot ring buffer of under-actor breach scorch decals drawn before live muzzle/bloom particles and cleared deterministically | **Implemented (this batch)** | [tactical_vfx.gd](file:///c:/TacPlan%20Shooter/scripts/vfx/tactical_vfx.gd) |
| **Axis-Locked Swipe Detector (`8 px` Deadzone)** | Dominant-axis snap classifier returning cardinal `Vector2i` once drag exceeds `8.0 px` deadzone | **Implemented (this batch)** | [ui_kit.gd](file:///c:/TacPlan%20Shooter/scripts/ui/ui_kit.gd) |
| **Flat Contiguous Byte/Int Overlay Arrays** | Contiguous `PackedByteArray` / `PackedInt32Array` gas diffusion, breach damage, rubble, and 8-bit autotile bitmasks (double-buffered) | **Shipped (`700878e` + working tree)** | [sim_world.gd](file:///c:/TacPlan%20Shooter/scripts/sim/sim_world.gd), [tactical_grid_layers.gd](file:///c:/TacPlan%20Shooter/scripts/sim/tactical_grid_layers.gd) |
| **Fixed Pre-Allocated Projectile & VFX Pools + Hitstop** | Zero-GC fixed arrays (`128` projectiles / `360` VFX) and deterministic freeze frames (`trigger_hitstop`) | **Shipped (Phase 1 working tree)** | [fixed_sim_pools.gd](file:///c:/TacPlan%20Shooter/scripts/sim/fixed_sim_pools.gd), [tactical_vfx.gd](file:///c:/TacPlan%20Shooter/scripts/vfx/tactical_vfx.gd), [sim_clock.gd](file:///c:/TacPlan%20Shooter/scripts/autoload/sim_clock.gd) |

---

### 3. `D:\rea\everweave [0.11.5]`
*Reference artifact: `analysis\EVERWEAVE_0.11.5_DEEP_REA_REPORT.md`.*

| Mined Pattern | Clean-Room Ratio / Architecture | Status in `TacPlan Shooter` | Target File(s) |
| :--- | :--- | :--- | :--- |
| **Progressive Point-Buy Operative Training** | Tiered stat upgrade curve (`20 -> 35 -> 55 RP`, max tier `+3`) for `firearms`, `demolitions`, `stealth`, `leadership` directly in HQ Roster | **Implemented (this batch)** | [unit_profile.gd](file:///c:/TacPlan%20Shooter/scripts/meta/unit_profile.gd), [progression_save.gd](file:///c:/TacPlan%20Shooter/scripts/meta/progression_save.gd), [hq_armory_screen.gd](file:///c:/TacPlan%20Shooter/scripts/ui/hq_armory_screen.gd) |
| **Compact Clipboard Map Share-Code Export/Import** | Tagged UTF-8 JSON Base64 string (`TPS1:...`) copied/pasted for instant P2P custom map sharing | **Implemented (this batch)** | [custom_map_io.gd](file:///c:/TacPlan%20Shooter/scripts/editor/custom_map_io.gd), [map_editor_screen.gd](file:///c:/TacPlan%20Shooter/scripts/editor/map_editor_screen.gd) |
| **3-Slot Pooled Audio Players** | Polyphonic SFX channel reuse without per-shot node churn | **Shipped (`700878e`)** | `scripts/audio/tactical_audio.gd` |
| **Android 15/16 `16 KB` (`0x4000`) ELF Page Alignment** | Release checklist requirement: verify exported `libgodot_android.so` `PT_LOAD` alignment (`0x4000`) before Play Store submission alongside Android 16 (SDK 36) compliance | **Documented (Release Gate)** | Release Checklist |

---

### 4. `D:\rea\ai race [1.4.1]`
*Reference artifact: `ULTRA_DEEP_REA_REPORT.md`.*

| Mined Pattern | Clean-Room Ratio / Architecture | Status in `TacPlan Shooter` | Target File(s) |
| :--- | :--- | :--- | :--- |
| **Externalized Tunable Constants + Digest** | Group gameplay tuning cleanly into a single serializable schema (`TacticalConstants`) verified by SHA-256 on lockstep connect | **Shipped (Phase 1 working tree)** | [tactical_constants.gd](file:///c:/TacPlan%20Shooter/scripts/sim/tactical_constants.gd) |
| **5-State Adaptive Music Cue Machine** | Smooth crossfade state transitions (`PLANNING`, `STEALTH_INGRESS`, `CONTACT_ACTION`, `MISSION_PERFECT`, `MISSION_FAIL`) | **Shipped (Phase 1 working tree)** | [adaptive_bgm.gd](file:///c:/TacPlan%20Shooter/scripts/audio/adaptive_bgm.gd) |
| **Android High-Refresh Display Discipline** | Allow smooth visual camera/interpolation while locking deterministic simulation strictly to 60 Hz `_physics_process` & 30 FPS planning cap | **Enforced** | [sim_clock.gd](file:///c:/TacPlan%20Shooter/scripts/autoload/sim_clock.gd) |

---

### 5. `D:\rea\doom` (`net.nullsum.freedoom`)
*Reference artifact: `DEEP_REA_REPORT.md`.*

| Mined Pattern | Clean-Room Ratio / Architecture | Status in `TacPlan Shooter` | Target File(s) |
| :--- | :--- | :--- | :--- |
| **Hot-Scanned Custom Content Directory** | Automatically enumerate all `user://custom_maps/*.json` files on screen open without restart and surface them in Editor & 2-Player match selection | **Implemented (this batch)** | [custom_map_io.gd](file:///c:/TacPlan%20Shooter/scripts/editor/custom_map_io.gd), [two_player_screen.gd](file:///c:/TacPlan%20Shooter/scripts/ui/two_player_screen.gd) |

---

### 6. `D:\rea\FinalFantasy7 [1.1.1]`
*Reference artifact: `DEEP_REA_REPORT.md`.*

| Mined Pattern | Clean-Room Ratio / Architecture | Status in `TacPlan Shooter` | Target File(s) |
| :--- | :--- | :--- | :--- |
| **Display Safe-Area / Cutout Inset Clamping** | Query `DisplayServer.get_display_safe_area()` on portrait mobile handsets (punch-hole camera, gesture pill) and shift top/bottom HUD docks inside safe bounds (`0.0` in headless CI) | **Implemented (this batch)** | [ui_kit.gd](file:///c:/TacPlan%20Shooter/scripts/ui/ui_kit.gd), [planning_root.gd](file:///c:/TacPlan%20Shooter/scripts/planning/planning_root.gd) |

---

### 7. `D:\rea\metroid prime`
*Reference artifact: `ULTRA_DEEP_REA_REPORT.md`.*

| Mined Pattern | Clean-Room Ratio / Architecture | Status in `TacPlan Shooter` | Target File(s) |
| :--- | :--- | :--- | :--- |
| **Strict Header + Bounds Gate Before Mutation** | Tagged magic header (`TPS1:`), max payload cap (`256 KB`), dictionary schema + dimension bounds (`<= 128`) checked before touching active editor or world state | **Implemented (this batch)** | [custom_map_io.gd](file:///c:/TacPlan%20Shooter/scripts/editor/custom_map_io.gd) |

---

## Part II — Ranked Next-Wave Titles to REA for `TacPlan Shooter`

### Tier 1 — Direct CQB Planning & We-Go Squad Kin (Highest ROI)
1. **Door Kickers (Android APK / PC, 2014)** — Clean C++ engine paired with human-readable XML tables (`data/object_library/`, `weapons.xml`, `equipment.xml`, `doctrine.xml`, `levels/*.xml`). Goldmine for clean-room CQB engagement curves (cover arc bonus, door kick vs lockpick vs spy-cam noise timings, doctrine perk trees, and room-clearing stack heuristics).
2. **Door Kickers: Action Squad / Door Kickers 2** — Data-driven tables and unit ability trees; DK2 especially exposes modern multi-threat awareness, wall breach arcs, and suppression falloff models.
3. **Breach & Clear (Android APK / PC, Unity C#/Mono)** — Direct mobile CQB squad planner heavily inspired by Rainbow Six. Unity `Assembly-CSharp.dll` decompiles nearly 1:1 in ILSpy/REA for clean-room study of touch-first cone dragging, door-stack timing, stat/perk progression math, and portrait/landscape HUD ergonomics.
4. **Frozen Synapse (PC/Android)** — Gold standard for blind simultaneous **We-Go asynchronous PvP**, deterministic timeline preview, "focus/ignore/check-corner" waypoint modifiers, and turn-commitment UX (directly reinforces `TacPlan Shooter` 2P Commit-Reveal).
5. **No Plan B (Unity C#)** — Purest timeline-based CQB planning game (zero live override, pure planning + multi-team timeline scrub). Clean Unity IL for studying timeline synchronization cues (`Go-Code` / delay nodes) and multi-view replay UI.

### Tier 2 — UnrealScript & Classic Tactical Simulation (Readable High-Signal Logic)
6. **SWAT 4 (PC, 2005 — Unreal Engine 2 `.u` packages)** — UnrealScript `.u` bytecode decompiles to readable class source (`UE Explorer` / `Unreal-Library`). Best-in-class morale/compliance/hesitation state machine, pepper-spray/CS gas incapacitation decay, RoE grading weights, and team stack/bang-and-clear micro-orders.
7. **Rainbow Six 3: Raven Shield (PC, 2003 — UE2 `.u`) / Rogue Spear (PC, 1999)** — Direct evolution of our already-mined 1998 R6 constants table, adding ROE posture transitions (`Recon`/`Infiltrate`/`Assault`), waypoint timing math, and refined ballistics penetration tables.
8. **Tom Clancy's Ghost Recon (PC, 2001)** — Red Storm's immediate follow-up to R6 with readable `.gun`/`.kit`/`.ike` files showing fireteam bounding overwatch, posture sway penalties, and reticule bloom recovery timing.

### Tier 3 — Mobile Touch Ergonomics & Procedural / Deterministic Systems
9. **Bad North (Unity C#/IL2CPP)** — Benchmark for zero-clutter one-finger mobile squad positioning, crisp unit silhouettes on mobile screens, and compact deterministic procedural island/tile generation with 100% pathability guarantee.
10. **Into the Breach / FTL (Subset Games)** — C++ with clean Lua/XML definitions; best clean-room reference for deterministic state hashing, crystal-clear enemy intent telegraphs on grid boards, and zero-ambiguity UI feedback.
11. **Phantom Doctrine / XCOM: Enemy Unknown (UE3 `.upk` UnrealScript)** — Rich breach/ambush cone math, overwatch reaction-fire triggers, and stealth-to-combat transition escalations.
12. **Zero Hour / Ready or Not (UE4/5 — Blueprint & DataTable `.uasset`)** — Contemporary CQB room-clearing pacing, dead-checking, door-kick vs C2 vs ram noise budgets, and lighting/NVG readability contrasts.

---

## Wave 2 Master Plan & Implementation Blueprints

Full autonomous top-to-bottom implementation work orders derived from all 7 `D:\rea\*` reports (Wave 1 shipped systems preserved):

- [MASTER-PLAN-REA-WAVE2.md](file:///c:/TacPlan%20Shooter/blueprints/MASTER-PLAN-REA-WAVE2.md) — Wave 1 vs Wave 2 ledger, phase DAG, Godot `4.0.4` / `D-018` / `HYGIENE_COMMENTS=0` laws, and `CP-105`–`CP-109` gates
- [WO-W2-PHASE-A-TACTICAL-SIM-DEPTH.md](file:///c:/TacPlan%20Shooter/blueprints/WO-W2-PHASE-A-TACTICAL-SIM-DEPTH.md) (`CP-105`) — `VictoryConditions`, `MoraleEngine`, `AcousticPortalGraph`, `SimOperative` / `EnemyAi` stress & ROE wiring, `MissionGrading.grade_detailed()`
- [WO-W2-PHASE-B-GRID-BLAST-SWITCHES-SCANNER.md](file:///c:/TacPlan%20Shooter/blueprints/WO-W2-PHASE-B-GRID-BLAST-SWITCHES-SCANNER.md) (`CP-106`) — Unified `compute_range_map()`, perimeter breach guard, `SwitchSystem` linked to `DoorSystem`, fog-safe `TacticalScanner`
- [WO-W2-PHASE-C-AUDIO-HUD-3D-POLISH.md](file:///c:/TacPlan%20Shooter/blueprints/WO-W2-PHASE-C-AUDIO-HUD-3D-POLISH.md) (`CP-107`) — `VoiceBudgetRouter`, `HudLayoutProfile`, customizable touch HUD, fog-safe `CombatStatusStrip` (`[A]`/`[E]`), 3D spring focus & room culling
- [WO-W2-PHASE-D-EDITOR-PACKS-MODS-L10N.md](file:///c:/TacPlan%20Shooter/blueprints/WO-W2-PHASE-D-EDITOR-PACKS-MODS-L10N.md) (`CP-108`) — `MapThumbnailRenderer`, `TPS2:`/`TPSP2:` deflate share codecs, `ThemeRegistry` `filter/` overrides, `SeedManager`, `LocalizationCatalog`
- [WO-W2-PHASE-E-ANDROID16-BATTERY-RELEASE.md](file:///c:/TacPlan%20Shooter/blueprints/WO-W2-PHASE-E-ANDROID16-BATTERY-RELEASE.md) (`CP-109`) — `PowerGovernor`, `GamepadMapper`, foldable margins, `TPSAVE1` cloud save envelope, `tools/verify_apk_release.py`
