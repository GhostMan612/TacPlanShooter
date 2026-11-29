# BP-01 — Project Foundation (repo, Godot skeleton, renderer lock)
> Status: ✅ COMPLETE (2026-08-25, S1) · Gates: CP-010 ✅ CP-011 ✅ CP-012 ✅ CP-013 ✅ · Source: blueprint §"Mobile Rendering Optimization" + sibling-project conventions

## Prerequisites
- Godot installed — SATISFIED: 4.0.stable @ `C:\Godot\Godot_v4.0-stable_win64_console.exe` (CP-010)

## Steps

### 1. Godot project skeleton at repo root (originally `game\`, flattened S2f)
Create `project.godot` with:
```
[rendering]
renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"
```
- Compatibility (OpenGL ES 3.0) is MANDATORY for both desktop and mobile targets. Forward+ is desktop-only and will crash old chipsets; Mobile-Vulkan taxes them (blueprint §Mobile Rendering).
- Explicit override prevents the engine attempting Vulkan initialization on incompatible hardware.
- Physics: fixed 60 Hz (`physics/common/physics_ticks_per_second=60`), explicit in `project.godot` (S3).

### 2. Project settings scaffold
- Display: base resolution for elongated smartphones (tall aspect), `canvas_items` stretch mode, expand aspect.
- Orientation per D-009 (portrait confirmed S2).
- Main scene: `res://scenes/planning.tscn` (`scenes/boot.tscn` retired S2b/S3; string-coupled names per RULES §3.5).
- Input map: define semantic actions (`ui_pan`, `ui_pinch_zoom`, `operative_longpress`, `node_tap`, `commit_plan`) mapped to touch/emulated mouse so desktop testing works.

### 3. Autoload stubs (Genesis headers per RULES §3.2)
- `SimClock` — phase authority (PLANNING/EXECUTION), tick counter, FPS caps 30/60 (G9)
- `EventBus` — typed signals only; zero game-state mutation

Folder layout at repo root:
```
.
├── project.godot
├── scenes\        (planning.tscn)
├── scripts\       (autoload\ sim\ planning\)
├── tests\         (determinism_harness.gd, simclock_probe.tscn/.gd)
├── assets\        (future: atlases only; MSAA-free art rules per BP-07)
└── shaders\       (future: fog mask, line alpha-gradient)
```

### 4. Verification gates
- CP-011: renderer keys present in project.godot (inspect file directly — no editor needed)
- CP-012: `godot --headless --path . --quit` detached run, log filtered for `ERROR|SCRIPT ERROR|Parse` → zero lines

## Decision Log
| ID | Decision | Rationale |
|----|----------|-----------|
| D-001 | Godot 4 + gl_compatibility locked | blueprint mandates safest mobile pipeline |
| D-006 | Typed GDScript, no C# | parse-gate verifiability without .NET toolchain |
| D-007 | ~~Project in `game\` subfolder~~ | superseded by D-023 |
| D-023 | Flat repo: `project.godot` at root, `android\` beside it (replaces D-007) | aligns Godot project root with Android Gradle template layout (S2f/S3) |
