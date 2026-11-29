# BP-07 — Mobile Performance & Battery
> Status: ⬜ · Gates: folded into CP-100/CP-101 device verdicts · Source: blueprint §"Mobile Rendering Optimization and Battery Management"

Mobile CPUs hit thermal limits fast; sustained heavy load → firmware throttling → jarring frame-time spikes. Optimize at ARCHITECTURE level, not as an afterthought.

## Renderer law
| Pipeline | Verdict |
|----------|---------|
| Forward+ | BANNED — desktop clustering tech, crashes mobile |
| Mobile (Vulkan) | REJECTED — taxes older Android chipsets despite nice 2D lighting |
| **Compatibility (OpenGL ES 3.0)** | **MANDATORY** — safest + most performant for widest Android demographics; explicit override so engine never attempts Vulkan init |

## SubViewport discipline
SubViewports are excellent for fog masks & PiP loupe but HEAVILY penalized when misconfigured:
- MSAA on a 2D SubViewport forces sub-pixel evaluation → catastrophic degradation → MSAA OFF everywhere (G6).
- Godot Line2D antialiasing relies on MSAA → set `antialiased=false`; achieve smooth lines via customized UVs with baked soft alpha gradients along edges (fake AA at fraction of cost).

## Draw call budget
- Every independent UI element/sprite/wall material = CPU→GPU command. Combine UI textures into **texture atlases** (mandatory).
- Environmental props (desks/chairs/debris) via **MultiMeshInstance2D** — thousands of identical objects in ONE draw call.

## Battery / thermal caps
Static observation screens waste battery at uncapped framerates:
- `Engine.max_fps = 30` during PLANNING (player is THINKING)
- Scale to 60 during EXECUTION only
- Restore on phase exit (SimClock owns transitions, G9)

## Steps
1. Atlas build script convention (assets named `atlas_*.png` + import metadata).
2. Props placement tool emitting MultiMesh transforms (deterministic order).
3. Frame-time probe scene: worst-case map (max segments + agents) profiled headless; record numbers in CHANGELOG before M8 sign-off.

## Decision Log
| ID | Decision | Rationale |
|----|----------|-----------|
| D-001 | gl_compatibility both targets | see BP-01 |
