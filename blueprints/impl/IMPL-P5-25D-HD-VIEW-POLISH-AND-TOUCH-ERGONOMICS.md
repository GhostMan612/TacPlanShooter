# PHASE 5 IMPLEMENTATION BLUEPRINT — 2.5D HD Parity, Procedural 8-Dir Sprites & Touch-Drag FoF Cone (`CP-108`)

**Objective:** Replace fallback sprites with true crisp 8-direction `512x64` spritesheets (`assets/sprites/8dir/`), render live hostages & breach light flashes in `WorldView3D`, add a clean `2D/2.5D` HUD toggle, and give players an interactive touch-drag `FofConeGizmo` (`CP-108`).

---

## Step 5.1 — Create & Run `tools/generate_8dir_sheets.py`

Write `tools/generate_8dir_sheets.py` using Python 3 + Pillow (verified in `C:\venv-hub` or system Python) to generate 6 crisp `512x64` RGBA sheets (`8` frames of `64x64`, rotated at `0°, 45°, 90°, 135°, 180°, 225°, 270°, 315°` with crisp shoulders, helmet/hood, weapon barrel/shield orientation, zero antialiasing blur) plus Godot `.import` files matching `assets/sprites/*.png.import` (`compress/mode=0`, `mipmaps/generate=false`):
- `assets/sprites/8dir/op_pointman_8dir.png` (navy/slate tactical armor, carbine silhouette)
- `assets/sprites/8dir/op_breacher_8dir.png` (charcoal/orange shoulder trim, heavy shotgun)
- `assets/sprites/8dir/op_shield_8dir.png` (gunmetal armor + front ballistic shield bar)
- `assets/sprites/8dir/op_tech_8dir.png` (teal visor/pack, compact PDW)
- `assets/sprites/8dir/hostile_sentry_8dir.png` (crimson/olive coat + rifle)
- `assets/sprites/8dir/hostage_8dir.png` (high-vis yellow/cyan jacket, hands-free silhouette)

Run `python tools/generate_8dir_sheets.py` and verify `python tools/verify_assets.py --game` outputs `VERIFY_ASSETS PASS failures=0`.

---

## Step 5.2 — Create `scripts/planning/fof_cone_gizmo.gd`

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name FofConeGizmo
extends Node2D


signal bearing_selected(deg: int)


const RADIUS_PX: float = 34.0
const HALF_ARC_RAD: float = deg_to_rad(30.0)


var active_cell: Vector2i = RoutePlanner.NO_CELL
var bearing_deg: int = -1
var cone_color: Color = Color(0.25, 0.85, 1.0, 0.35)


func set_target(cell: Vector2i, p_bearing_deg: int) -> void:
	active_cell = cell
	bearing_deg = p_bearing_deg
	visible = cell != RoutePlanner.NO_CELL
	position = GridUtil.cell_center_px(cell) if visible else Vector2.ZERO
	queue_redraw()


func snap_bearing_from_world(world_px: Vector2) -> int:
	if active_cell == RoutePlanner.NO_CELL:
		return -1
	var delta := world_px - position
	if delta.length() < 8.0:
		return -1
	var deg := int(round(fposmod(rad_to_deg(delta.angle()), 360.0) / 15.0) * 15.0) % 360
	bearing_deg = deg
	queue_redraw()
	bearing_selected.emit(deg)
	return deg


func _draw() -> void:
	if not visible or active_cell == RoutePlanner.NO_CELL or bearing_deg < 0:
		return
	var rad := deg_to_rad(float(bearing_deg))
	var pts := PackedVector2Array([Vector2.ZERO])
	var steps := 12
	for i in range(steps + 1):
		var a := rad - HALF_ARC_RAD + (2.0 * HALF_ARC_RAD) * float(i) / float(steps)
		pts.append(Vector2(cos(a), sin(a)) * RADIUS_PX)
	draw_colored_polygon(pts, cone_color)
	draw_line(Vector2.ZERO, Vector2(cos(rad), sin(rad)) * RADIUS_PX, Color(cone_color.r, cone_color.g, cone_color.b, 0.9), 1.6, false)
```

---

## Step 5.3 — Enhance `scripts/view3d/world_view_3d.gd` & `scripts/planning/planning_root.gd`

### A. Edit `scripts/view3d/world_view_3d.gd`
1. Add hostage sync `_sync_hostage(h: SimHostage, seen: Dictionary)` inside `sync_from_world()`:
   - Key hostages cleanly at `10000 + h.id` in `_actors` (using `_dir_textures.get(&"hostage", ...)`), visible when `h.floor_idx == active_floor and h.is_alive() and h.state != int(SimHostage.State.EXTRACTED)`, positioned via `Vector3(h.pos.x * CELL_UNITS, float(h.floor_idx) * FLOOR_RISE + ACTOR_LIFT, h.pos.y * CELL_UNITS)`.
2. In `_on_breach_3d(p: Vector2)`: spawn an `OmniLight3D` burst node at `wp + Vector3(0.0, 0.8, 0.0)` (amber color `Color(1.0, 0.65, 0.2)`, `omni_range = 6.0`, `light_energy = 2.4`) freed cleanly via `get_tree().create_timer(0.18).timeout.connect(flash.queue_free)` when `is_inside_tree()`.

### B. Edit `scripts/planning/planning_root.gd`
1. Mount `var fof_gizmo: FofConeGizmo = null` in `_ready()` (`z_index = 2`), update `fof_gizmo.set_target(_selected_node, int(order.get("fof", -1)))` in `_refresh_node_menu()`, and support dragging from `_selected_node` cleanly or updating via `FofConeGizmo.bearing_selected` -> `_set_node_order("fof", deg)`.
2. Mount a compact `_view_button` (`"2.5D"` / `"2D"`) on the HUD or inside `TacticalCamera3D` pill bar so desktop & mobile users can toggle `2D` <-> `2.5D` cleanly at any time, ensuring `_view_button.visible = not result_visible`.

---

## Step 5.4 — Create `tests/view3d_and_fof_harness.gd` & Wire CI

Verify:
1. All 6 `assets/sprites/8dir/*_8dir.png` files exist and load cleanly (`width == 512`, `height == 64`).
2. `FofConeGizmo` snaps bearings to `15°` increments and resets cleanly when `NO_CELL`.
3. `WorldView3D` renders `SimHostage` actors cleanly in `_actors` without leaks (`scene_smoke.gd` & `view3d_combat_harness.gd` stay green).
Append step to `.github/workflows/headless-ci.yml` (`[VIEW3D_FOF] RESULT PASS`).

---

## Step 5.5 — Phase 5 Gates & Explicit Commit
1. Recipe A (`HYGIENE_COMMENTS=0`, `SIM_PURITY_BAD=0`).
2. Recipe B (`$ClassToken = "FofConeGizmo"`).
3. Recipe C (`22/22` headless suites + `verify_assets.py --game`).
4. Explicit commit:
   ```
   git add assets/sprites/8dir/ tools/generate_8dir_sheets.py scripts/planning/fof_cone_gizmo.gd scripts/view3d/world_view_3d.gd scripts/planning/planning_root.gd tests/view3d_and_fof_harness.gd .github/workflows/headless-ci.yml
   git commit -m "feat(view3d,ui): 8-dir spritesheets, hostage 3D actors, flash lighting and FofConeGizmo (CP-108)"
   ```
