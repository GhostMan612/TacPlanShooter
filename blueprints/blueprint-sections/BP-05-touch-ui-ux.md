# BP-05 — Touch UI/UX (Modal Modes, Drawing Pipeline, Loupe, Radial Menu)
> Status: 🔄 · Gates: CP-030 ⬜ USER, CP-031 ✅ (re-verified 2026-11-23), CP-032 ✅, CP-080 ⬜ USER · Source: blueprint §"Touchscreen Path Drawing" + §modal interface table

## The problem
Desktop mice give pixel-perfect waypoints; fingers obscure the screen ("fat finger") and lack precision. Freehand drag-to-draw systems (Door Kickers criticism) cause accidental deletions, imprecise facings, frustration.

## Modal interface (progressive disclosure — strict)

| Mode | Input behavior | Ergonomic purpose |
|------|----------------|-------------------|
| Observation | One finger pans camera; two-finger pinch zooms orthographic view | Study map/patrols/entry points WITHOUT accidentally modifying waypoints |
| Routing | Long-press operative activates; camera auto-offsets so finger doesn't occlude the operative | Precise path drawing; magnified PiP **loupe** in corner shows exact pixel under finger (millimeter-perfect doorway stacking) |
| Command Node Menu | Tapping existing waypoint opens contextual radial menu | Rapid assignment of Speed/Stance/Actions/Go-Codes without cluttering screen; bottom-arc placement maximizes thumb reachability on tall phones |

## Route drawing pipeline (freehand mode)
Raw capacitive input is too noisy for Line2D. Multi-step sanitization:
1. **Decimation:** record new point only if distance from previous recorded point exceeds minimum threshold (prevents thousands of microscopic segments crashing pathfinding).
2. **Bezier smoothing:** feed decimated points into `Curve2D`; extract smoothed points via `get_baked_points()`.
3. Apply to Line2D for blueprint-schematic rendering.
(G10: raw touch coords never reach pathfinding or rendering directly.)

## Strict alternative (tap-to-cell)
User taps destination cell → AStarGrid2D computes optimal rigid tactical path (cover+distance aware) → Line2D visualizes resulting coordinate array. Zero input noise; maximum tactical precision. Both modes ship; radial menu toggles preference (per-mission default later).

## Rendering notes
- Line2D draws stylized polylines from PackedVector2Array.
- `antialiased=false` (relies on MSAA — banned, G6); smooth edges via custom UV texture with baked soft alpha gradients (BP-07).

## Steps
1. Camera rig: pan/pinch clamp-to-map-bounds; zoom levels snap to sensible steps.
2. Long-press detector (dwell time + movement tolerance); selection ring; camera offset tween.
3. Drawing controller implementing decimation→Curve2D→Line2D chain; commit converts to cell path via BP-04 utility.
4. Loupe: SubViewport picture-in-picture (MSAA OFF, G6) sampling under-finger region.
5. Radial menu control: bottom-arc layout, large hit targets, haptic tick + radio squelch (BP-08) on selection.

## Exit checkpoints
CP-030 modal camera · CP-031 route pipeline · CP-080 loupe ergonomics (USER device verdict)

## Decision Log
| ID | Decision | Rationale |
|----|----------|-----------|
| D-012 | Ship BOTH freehand-smoothed and tap-to-cell modes | blueprint presents both; player preference varies by mission scale |
| D-024 | Select radius in screen px (72); `OperativeToken.RADIUS = 6.5` fits a 16 px cell | prevents zoom-dependent hit targets and keeps adjacent stacked operatives from overlapping |
