# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name MapThumbnailRenderer
extends RefCounted


const MIN_PX := 32
const MAX_PX := 512


static func render_image(map: GreyboxMap, cell_px: int = 4) -> Image:
	if map == null or map.width_cells <= 0 or map.height_cells <= 0:
		return Image.create(MIN_PX, MIN_PX, false, Image.FORMAT_RGBA8)
	var step := clampi(cell_px, 2, 16)
	var w := clampi(map.width_cells * step, 4, MAX_PX)
	var h := clampi(map.height_cells * step, 4, MAX_PX)
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bg := Color("#0B0F14")
	var floor_col := Color("#162231")
	var wall_col := Color("#475569")
	var door_col := Color("#F59E0B")
	var spawn_col := Color("#2DD4BF")
	var enemy_col := Color("#EF4444")
	var hostage_col := Color("#FACC15")
	var obj_col := Color("#22C55E")
	var switch_col := Color("#38BDF8")
	img.fill(bg)
	for y in range(map.height_cells):
		for x in range(map.width_cells):
			var c := Vector2i(x, y)
			var col := floor_col
			if map.door_cells.has(c):
				col = door_col
			elif map.solid_cells.has(c):
				col = wall_col
			img.fill_rect(Rect2i(x * step, y * step, step, step), col)
	for z in map.insertion_zones:
		for c_entry in z.get("cells", []):
			_paint_marker(img, map, CpuCommander._cell_from_entry(c_entry), step, spawn_col)
	for entry in map.ai_spawns:
		_paint_marker(img, map, CpuCommander._cell_from_entry(entry), step, enemy_col)
	for entry in map.hostage_spawns:
		_paint_marker(img, map, CpuCommander._cell_from_entry(entry), step, hostage_col)
	for entry in map.objectives:
		_paint_marker(img, map, CpuCommander._cell_from_entry(entry), step, obj_col)
	for entry in map.switches:
		_paint_marker(img, map, CpuCommander._cell_from_entry(entry), step, switch_col)
	return img


static func _paint_marker(img: Image, map: GreyboxMap, cell: Vector2i, step: int, col: Color) -> void:
	if not map.in_bounds(cell):
		return
	img.fill_rect(Rect2i(cell.x * step, cell.y * step, step, step), col)


static func thumbnail_path_for(map_json_path: String) -> String:
	if map_json_path.is_empty():
		return ""
	return map_json_path.get_basename() + ".png"


static func save_png_for_map(map_json_path: String, map: GreyboxMap, cell_px: int = 4) -> String:
	var png_path := thumbnail_path_for(map_json_path)
	if png_path.is_empty() or map == null:
		return ""
	var parent := png_path.get_base_dir()
	if not parent.is_empty():
		DirAccess.make_dir_recursive_absolute(parent)
	var img := render_image(map, cell_px)
	var buf := img.save_png_to_buffer()
	if buf.is_empty():
		return ""
	var f := FileAccess.open(png_path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_buffer(buf)
	f.close()
	return png_path


static func load_texture_for_map(map_json_path: String) -> ImageTexture:
	var png_path := thumbnail_path_for(map_json_path)
	if png_path.is_empty() or not FileAccess.file_exists(png_path):
		return null
	var f := FileAccess.open(png_path, FileAccess.READ)
	if f == null:
		return null
	var buf := f.get_buffer(f.get_length())
	f.close()
	if buf.is_empty():
		return null
	var img := Image.new()
	if img.load_png_from_buffer(buf) != OK:
		return null
	return ImageTexture.create_from_image(img)
