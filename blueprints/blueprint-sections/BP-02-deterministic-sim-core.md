# BP-02 — Deterministic Simulation Core (Command Pattern, CQS, Replay)
> Status: ✅ COMPLETE (2026-08-25, S2; hardened 2026-11-23, S3) · Gates: CP-020 ✅ CP-021 ✅ CP-022 ✅ CP-023 ✅ · Source: blueprint §"Architectural Foundation: Determinism and the Command Pattern"

**Shipped:** `scripts\sim\` — sim_constants / agent_command / command_queue / sim_operative / greybox_map / sim_world / mission_snapshot (all pure RefCounted, autoload-free). Harness: `tests\determinism_harness.gd` (SceneTree `-s` mode, 9/9 PASS). Probe scene: `tests\simclock_probe.tscn`.

## Principle
If an identical plan yields different results across runs, players blame the ENGINE, not their tactics. The sim must be strictly deterministic: fixed timestep, seeded RNG, integer math where possible, no render-coupled logic.

## Architecture

### Command Query Separation (CQS)
- **Commands** (mutate state): executed ONLY inside `_physics_process()` of sim nodes during EXECUTION phase.
- **Queries** (read state): UI/render layers read snapshots of state; they NEVER write it.
- Audit law (CP-052): zero game-state writes outside physics ticks during EXECUTION.

### AgentCommand (planning output)
Planning-phase input NEVER evaluates immediately. Each player action becomes a serialized data object:
```gdscript
class_name AgentCommand extends Resource
# fields: operative_id, sequence_index, command_type enum
#         (MOVE_TO_CELL / SET_STANCE / WAIT_GO_CODE / PERFORM_ACTION / SET_FIELD_OF_FIRE)
# params: target_cell: Vector2i, bearing_deg: int, action_kind, go_code: StringName
```
- One priority queue per operative, order = plan order.
- Serialization round-trip must be field-identical (CP-021) — this is the replay currency.

### Execution Phase
Irreversibly entered on commit. Operatives parse queued commands strictly per parameters. Multi-team simultaneous breaches resolve frame-perfectly because everything runs on SimClock ticks.

### Replay system (three phases, per blueprint)
1. **Master snapshot:** initial level state — enemy positions, patrol routes, RNG seed(s) — saved before first command executes.
2. **Plan array:** lightweight timestamped (tick-indexed) command list; NO per-frame state dumps (mobile memory).
3. **Reset-and-feed:** restore snapshot, inject commands at original ticks; deterministic physics reproduces outcome exactly.
- All sim RNG via seeded `RandomNumberGenerator`; seeds live in snapshot (G3). Global `randi()/randf()/randomize()` forbidden in sim code paths.

## Steps
1. `SimClock` autoload: authoritative tick counter; PLANNING↔EXECUTION state machine; sets `Engine.max_fps` 30↔60 on transitions (G9).
2. `AgentCommand` resource + serializer (to/from Dictionary; save as JSON or binary resource — decide when implementing; must round-trip identical).
3. `CommandQueue` per-operative container: enqueue, peek next, consume on completion; go-code wait semantics hook (see BP-03).
4. `MissionSnapshot`: capture/restore world init state incl. RNG seeds; hash function over canonical state serialization for determinism verification.
5. Greybox map fixture for tests (walls as segments aligned to grid; one doorway choke).
6. Determinism harness (CP-022): execute same snapshot+plan twice in-process AND across app restarts → identical hashes.

## Exit checkpoint
CP-020 (tick authority + caps), CP-021 (serialization), CP-022 (determinism) all PASSED before M3 work starts.

## Decision Log
| ID | Decision | Rationale |
|----|----------|-----------|
| D-004 | Command Pattern + CQS + reset-and-feed replays | blueprint-mandated; enables scrubbing analysis |
| D-005 | Fixed 60 Hz tick | decouples logic from variable hardware frame rate |
| D-017 | Sim positions = float Vector2 in CELL units; only IEEE +-*/ and sqrt in movement math; atan2 confined to facing, which is quantized to int degrees for hashing | keeps replay hashes exact and cross-platform stable |
| D-018 | Sim layer (`scripts\sim\`) is pure RefCounted code with ZERO autoload references | testable via `-s` SceneTree harness headless; enforces CQS by construction |
| D-019 | Config autoload dissolved into static `SimConstants` class | single tuning surface (D-011) reachable from both game mode and script mode |
| D-020 | Deterministic action fuses (`SimConstants.ACTION_FUSE_TICKS = 45`); RNG reserved for spread/reaction | removes breach timing variance from RNG so synchronized breaches stay frame-exact |
| D-021 | Instant commands (`SET_STANCE`, `SET_FIELD_OF_FIRE`, already-issued `WAIT_GO_CODE`) take zero ticks; move/action consume the tick | eliminates 1-tick desync between operatives arriving before vs. after a go-code |
| D-022 | Movement remainder (`move_carry`) carries over between consecutive `MOVE_TO_CELL` commands | avoids cumulative speed loss across dense cell-by-cell waypoints |
