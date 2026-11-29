# BP-06 — Visibility & Fog of War (Rotational Sweep-Line, GPU Masks)
> Status: ⬜ (CP-060 ✅, CP-061 ✅) · Gates: CP-060, CP-061 · Source: blueprint §"Line of Sight and 2D Visibility Mathematics"

## Principle
A tactical shooter is a game of information asymmetry; tension comes from the unknown. Distance-based radial fog is INSUFFICIENT. We compute true hard-edged visibility polygons respecting walls, barricades, closed doors.

## Why NOT naive raycasting
360 rays in a circle devastates mobile CPUs AND produces jagged shadow edges that misalign with sharp corners.

## The algorithm: Rotational Sweep-Line, O(n log n)
1. Traverse level data; aggregate every solid segment (walls, vehicles, obstacles); extract unique vertices.
2. Cast targeted rays ONLY toward vertices (never into empty space).
3. **Corner-grazing bypass:** per vertex cast THREE rays — dead center, +0.00001 rad, −0.00001 rad — so rays graze edges and map geometry BEHIND corners without shadows "snagging" on the vertex (G7).
4. Parametric ray/segment intersection:
   - Ray: `X = Prx + Drx·T1`, `Y = Pry + Dry·T1`
   - Segment: `X = Psx + Dsx·T2`, `Y = Psy + Dsy·T2`
   - Valid iff **T1 > 0** (forward on ray) AND **0 < T2 < 1** (strictly within wall bounds). Record closest valid intersection per ray.
5. Sort intersection points angularly (clockwise); connect sequentially → continuous closed visibility polygon.
   - (Reference implementations like CGAL's `Rotational_sweep_visibility_2` use bounding boxes + comparison functors for sort speedups; our scale allows plain angular sort with pre-bucketing.)

## Rendering (GPU-accelerated, never CPU tile arrays)
- Draw polygon via custom `_draw()` onto a hidden **SubViewport** rendered high-contrast black/white.
- A screen-reading shader (`sampler2D` screen texture) or **Light2D mask** samples that texture: unrevealed → pitch black or stylized blue-grid schematic overlay; revealed → vivid level geometry.
- **Visited memory:** cache previously computed visibility into an additive buffer texture → "visited but currently unseen" state rendered at **50% opacity**. Players remember layouts WITHOUT seeing dynamic enemies inside them.
- SubViewports: MSAA OFF (G6) — catastrophic mobile perf penalty otherwise.

## Steps
1. Segment registry from map data (shared source of truth with grid builder BP-04).
2. VisibilityPolygon computer (pure static funcs, integer-friendly inputs where possible) + debug draw.
3. Reference harness for CP-060: dense-raycast brute force comparator, IoU ≥99% on test map incl. corner cases.
4. Mask renderer chain: SubViewport → shader/Light2D mask → composited scene view.
5. Memory buffer texture (additive blit of past polygons; resolution = map cell resolution).

## Exit checkpoints
CP-060 correctness vs reference · CP-061 visual mask + memory layer (USER verdict)

## Decision Log
| ID | Decision | Rationale |
|----|----------|-----------|
| D-013 | Plain angular sort w/ bucket pre-pass instead of CGAL-style functors | n small enough on mission maps; determinism > micro-speed |
