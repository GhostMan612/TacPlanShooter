# BP-04 — Navigation & Pathfinding (Deterministic Grid A*, Adherence Law)
> Status: ⬜ (A*, adherence + collision-halt slice done, Session 4; tap-to-cell mode deferred) · Gates: CP-050 ✅ CP-051 ✅ · Source: blueprint §"Advanced 2D Navigation and Spatial Algorithms"

## Why integer-grid A* (and NOT NavigationAgent2D)
- **NavMesh/NavigationAgent2D problems:** tight indoor CQB geometry splinters nav regions into tiny polygons → pathfinding server degrades badly when dozens of agents query simultaneously → mobile CPU stalls. Float-based avoidance/path math makes strict cross-device determinism nearly impossible.
- **Integer-grid A* advantages:** rigid discrete matrix; dirt-cheap random access positional queries; hundreds of agents cheap; INTEGER cell coords = inherently deterministic path calc; dense grid (~16×16 px cells, D-002) supports precise corner-stacking and doorway positioning without wall-hugging float slides.
- **Implementation (Decision D-023):** the sim layer uses the hand-rolled `GridPathfinder`, not `AStarGrid2D` — `AStarGrid2D` is a `Node` and the sim layer is pure RefCounted per D-018. `GridPathfinder` implements the same integer-grid A* on `GreyboxMap` (orthogonal neighbors, closed doors pass).

## Laws
1. Hand-rolled integer-grid A* (`GridPathfinder`) ONLY in the sim layer — Decision D-023. NavigationAgent2D/NavigationRegion2D banned project-wide (G4).
2. **Strict, unyielding path adherence** — NO Reciprocal Velocity Obstacles/RVO local avoidance:
   - Dynamic avoidance disrupts determinism (a swerve alters LOS for a critical millisecond → fatal shot differs across devices/runs).
   - If two operatives' plans intersect without temporal spacing (go-codes), agents COLLIDE AND HALT. Poor temporal planning is penalized, not covered up. This preserves the game's identity as a rigorous simulator (CP-051).
3. World↔cell conversion lives in ONE central utility (RULES §4). Cell size 16 px default (Config).

## Steps
1. Grid builder: from level segment data mark solid cells; door cells toggleable (breach state).
2. Path request API returning `PackedVector2Array` of waypoints (cell centers); diagonal mode: allow diagonals ONLY when both orthogonal neighbors open (no corner clipping).
3. Movement executor (sim-side): consumes path at stance-adjusted speed along exact polyline; halt-on-blocked-cell check each tick (collision law above).
4. Tap-to-cell strict input mode (BP-05 alternative): destination tap → A* computes optimal path considering cover/distance → Line2D visualizes result; eliminates freehand noise entirely, reinforcing the simulation aesthetic.

## Exit checkpoints
CP-050 exact adherence diff harness · CP-051 collision-halt scenario

## Decision Log
| ID | Decision | Rationale |
|----|----------|-----------|
| D-002 | ~16 px integer grid cells | blueprint's density recommendation for CQB precision |
| D-003 | No RVO; collide-and-halt | determinism + design identity |
| D-023 | Sim-layer grid A* (`GridPathfinder`) instead of `AStarGrid2D` | `AStarGrid2D` is a `Node`; the sim layer is pure RefCounted per D-018; `GridPathfinder` implements the same integer-grid A* on `GreyboxMap` (orthogonal neighbors, closed doors pass) |
