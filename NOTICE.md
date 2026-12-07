# NOTICE

## Third-party code adapted in this repository

### godot-tactical-rpg — camera priority order, quadrant snap, FOV zoom

- Source: https://github.com/ramaureirac/godot-tactical-rpg
- Branch: `release/godot-v4.3`
- Commit: `9a14192c`
- License: MIT (see upstream `LICENSE`)
- License verdict: REUSABLE with attribution.
- Adapted into: `scripts/view3d/tactical_camera_3d.gd` (also noted in a
  header comment in that file).
  - Per-frame camera priority order from
    `TacticsCameraService.process()`
    (`data/models/view/camera/tactics/service/service.gd`):
    free-look > snap/rotate > pan > stabilise > focus > zoom smoothing.
  - Snap to nearest quadrant (45/135/225/315 degrees) on free-look
    release from `TacticsCameraRotationService.snap_to_nearest_quadrant()`
    / `calculate_nearest_quadrant()`
    (`data/models/view/camera/tactics/service/rotation.gd`).
  - FOV-zoom target/actual split from `TacticsCameraZoomService`
    (`data/models/view/camera/tactics/service/zoom.gd`): zoom inputs
    write only a clamped target FOV; the frame loop lerps the actual
    FOV toward it.
  - Constants from `TacticsCameraResource`
    (`data/models/view/camera/tactics/t_cam_res.gd`) and
    `data/models/view/camera/tactics/camera.tres`: `quad_snap_duration`
    0.2 s, FOV limits 10–65 degrees.
  - The upstream code was adapted to TacPlan's camera (damped yaw
    target instead of a pivot tween, tier distances for dolly, touch
    gestures for free-look), not pasted verbatim. Never copy from the
    upstream `development` branch: it has duplicated `class_name`s.
