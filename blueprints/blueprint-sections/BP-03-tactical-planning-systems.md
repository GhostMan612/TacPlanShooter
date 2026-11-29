# BP-03 — Tactical Vocabulary (Routes, Stances, Go-Codes, Actions, Fields of Fire)
> Status: ⬜ · Gates: CP-040…CP-043 · Source: blueprint §"Deconstructing the Asynchronous Gameplay Loop"

The planning interface is a **C4I terminal**: top-down orthographic blueprint of the environment. Verbs: draw spatial vectors (routes), assign temporal/conditional triggers (actions & go-codes). The full Rainbow Six maneuver vocabulary:

## Mechanic spec table (canonical numbers live here)

| Mechanic | Function | Execution behavior |
|----------|----------|--------------------|
| Waypoint Routing | Sequential nodes dictating exact traversal path | Nav agent interpolates movement between nodes, STRICTLY on the drawn vector (no shortcuts) |
| Movement Stances | Speed/posture/acoustic footprint between waypoints: **Blitz** (rapid, high noise), **Normal**, **Cautious** (slow, silent crouch) | Velocity multiplier + acoustic emission radius feeding enemy AI detection (exact multipliers set in Config autoload at implementation; defaults: Blitz ×1.6 speed / radius ×1.5, Cautious ×0.5 speed / radius ×0.35) |
| Synchronized Go-Codes | Conditional waits (Alpha/Bravo/Charlie): operative halts ALL forward progression until global go-code issued manually or via preset timeline | Pauses command queue evaluation; enables physically separated fireteams to breach disparate entry points SIMULTANEOUSLY |
| Tactical Actions | Flashbang / frag grenade / tear gas / breaching charge assigned to nodes | Spawns secondary entity (projectile/explosive) at target vector; applies temporary animation lock/cooldown to operative |
| Fields of Fire | Facing direction / observation sectors INDEPENDENT of movement vector ("slicing the pie") | Overrides movement-facing rotation; snaps LOS + weapon barrel to a specific degree arc |

## Design laws
- Once committed, transition to EXECUTION is irreversible (in-mission). Test-and-retry happens via replay + re-plan.
- Execution tests spatial awareness: fatal funnels (doorways/corridor chokes), patrol anticipation, reaction timing.
- Mobile loop advantage: meticulous 10-min plan on a commute → frantic 2-min execution burst → instant replay review → iterate.

## Steps
1. Stance component reading Config table; acoustic radius publishes to EventBus for AI (BP-09).
2. Go-code node type: queue pauses on arrival; global `GoCodeDirector` releases on manual trigger or timeline entry; both released teams advance SAME tick (CP-041).
3. Action executor: spawns projectile/explosive entity into sim; cooldown lock frames counted on SimClock.
4. Field-of-fire override flag on operative: while active, facing = bearing regardless of velocity heading; LOS arc follows override.
5. Radial menu wiring (UI side detailed in BP-05): tap waypoint → radial assigns stance/action/go-code/FoF.

## Exit checkpoints
CP-040 stances · CP-041 go-code sync · CP-042 actions · CP-043 FoF

## Decision Log
| ID | Decision | Rationale |
|----|----------|-----------|
| D-011 | Exact stance/detection numbers centralized in Config autoload, not scattered literals | single tuning surface; audit-friendly |
