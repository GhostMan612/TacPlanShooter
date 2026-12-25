# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree


const CAMPAIGN_MAPS: Array[String] = [
	"res://data/maps/op01_glass_house.json",
	"res://data/maps/op02_night_shift.json",
	"res://data/maps/op03_iron_shutter.json",
	"res://data/maps/op04_silent_relay.json",
	"res://data/maps/op05_penthouse_lock.json",
	"res://data/maps/op06_redline_terminal.json",
	"res://data/maps/op07_blackwater_pier.json",
	"res://data/maps/op08_cold_vault.json",
	"res://data/maps/op09_signal_tower.json",
	"res://data/maps/op10_sovereign_citadel.json",
]

var failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check(SimBackend.is_native_available(), "TacPlanNativeSim GDExtension is loaded")
	_check(SimBackend.native_abi_version() == SimBackend.EXPECTED_ABI_VERSION, "native abi_version == 1")
	if SimBackend.is_native_available():
		_test_rng_parity()
		_test_10_map_astar_parity()
		_test_10_map_visibility_parity()
		_test_fallback_switch()
		_test_speedup_benchmark()
	print("[NATIVE_PARITY] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _test_rng_parity() -> void:
	var seeds: Array[int] = [1, 42, 1337, 99999, 2147483647]
	var all_ok := true
	for s in seeds:
		SimBackend.set_force_gdscript(false)
		var native_draws := SimBackend.rng_preview(s, 200)
		var gd_rng := DeterministicRng.from_seed(s)
		if native_draws.size() != 200:
			all_ok = false
			break
		for i in range(200):
			if int(native_draws[i]) != gd_rng.next_u32():
				all_ok = false
				break
	_check(all_ok, "DeterministicRng 1000-draw bit-exact parity across 5 seeds")

	var r_native := DeterministicRng.from_seed(777)
	var r_gd := DeterministicRng.from_seed(777)
	for _i in range(17):
		r_native.next_u32()
		r_gd.next_u32()
	SimBackend.set_force_gdscript(false)
	var batch := SimBackend.rng_step_batch(r_native, 64)
	var batch_ok := batch.size() == 64
	for i in range(64):
		if int(batch[i]) != r_gd.next_u32():
			batch_ok = false
			break
	batch_ok = batch_ok and r_native.to_state() == r_gd.to_state()
	_check(batch_ok, "rng_step_batch state & draw parity")


func _open_cells_for(m: GreyboxMap) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in range(1, m.height_cells - 1):
		for x in range(1, m.width_cells - 1):
			var c := Vector2i(x, y)
			if not m.is_solid(c):
				cells.append(c)
	return cells


func _test_10_map_astar_parity() -> void:
	var queries := 0
	var mismatches := 0
	for path in CAMPAIGN_MAPS:
		var root_map := MapLoader.load_from_json(path)
		for fl in range(root_map.floor_count):
			var fmap := root_map.slice_map(fl)
			var open := _open_cells_for(fmap)
			if open.size() < 4:
				continue
			var pairs: Array = [
				[open[0], open[open.size() - 1]],
				[open[open.size() / 4], open[(open.size() * 3) / 4]],
				[open[0], Vector2i(0, 0)],
			]
			for td in [false, true]:
				for pair in pairs:
					var a: Vector2i = pair[0]
					var b: Vector2i = pair[1]
					SimBackend.set_force_gdscript(false)
					var p_nat := GridPathfinder.find_path(fmap, a, b, td)
					SimBackend.set_force_gdscript(true)
					var p_gd := GridPathfinder.find_path(fmap, a, b, td)
					queries += 1
					if p_nat != p_gd:
						mismatches += 1
			if not fmap.door_cells.is_empty():
				var first_door: Vector2i = fmap.door_cells.keys()[0] as Vector2i
				fmap.open_door(first_door)
				SimBackend.set_force_gdscript(false)
				var p_open_nat := GridPathfinder.find_path(fmap, open[0], open[open.size() - 1], false)
				SimBackend.set_force_gdscript(true)
				var p_open_gd := GridPathfinder.find_path(fmap, open[0], open[open.size() - 1], false)
				queries += 1
				if p_open_nat != p_open_gd:
					mismatches += 1
	SimBackend.set_force_gdscript(false)
	_check(queries >= 60 and mismatches == 0, "10-map multi-floor A* parity (queries=%d mismatches=%d)" % [queries, mismatches])


func _polygon_iou(observer: Vector2, poly_a: PackedVector2Array, poly_b: PackedVector2Array, n_rays: int = 360) -> float:
	if poly_a.size() < 3 or poly_b.size() < 3:
		return 0.0
	var matched := 0
	var total := 0
	for i in range(n_rays):
		var ang := TAU * float(i) / float(n_rays)
		var dir := Vector2(cos(ang), sin(ang))
		var da := -1.0
		for j in range(poly_a.size()):
			var t := Visibility._ray_hit_t(observer, dir, poly_a[j], poly_a[(j + 1) % poly_a.size()])
			if t > 0.0 and (da < 0.0 or t < da):
				da = t
		var db := -1.0
		for j in range(poly_b.size()):
			var t := Visibility._ray_hit_t(observer, dir, poly_b[j], poly_b[(j + 1) % poly_b.size()])
			if t > 0.0 and (db < 0.0 or t < db):
				db = t
		if da < 0.0 and db < 0.0:
			continue
		total += 1
		if da > 0.0 and db > 0.0 and absf(da - db) <= 0.15:
			matched += 1
	return float(matched) / float(maxi(total, 1))


func _test_10_map_visibility_parity() -> void:
	var min_iou := 1.0
	var lc_mismatches := 0
	var maps_tested := 0
	for path in CAMPAIGN_MAPS:
		var m := MapLoader.load_from_json(path)
		var open := _open_cells_for(m)
		if open.size() < 2:
			continue
		var obs := Vector2(open[open.size() / 2]) + Vector2(0.5, 0.5)
		SimBackend.set_force_gdscript(false)
		var poly_nat := SimBackend.compute_polygon_for_map(obs, m, SimConstants.LOS_VERTEX_EPSILON_RAD)
		SimBackend.set_force_gdscript(true)
		var poly_gd := SimBackend.compute_polygon_for_map(obs, m, SimConstants.LOS_VERTEX_EPSILON_RAD)
		var iou := _polygon_iou(obs, poly_nat, poly_gd, 360)
		min_iou = minf(min_iou, iou)
		maps_tested += 1
		for idx in [0, open.size() / 3, open.size() - 1]:
			var tgt := Vector2(open[idx]) + Vector2(0.5, 0.5)
			SimBackend.set_force_gdscript(false)
			var c_nat := SimBackend.line_clear(obs, tgt, m)
			SimBackend.set_force_gdscript(true)
			var c_gd := SimBackend.line_clear(obs, tgt, m)
			if c_nat != c_gd:
				lc_mismatches += 1
	SimBackend.set_force_gdscript(false)
	_check(maps_tested == 10 and min_iou >= 0.99, "10-map visibility polygon IoU >= 0.99 (maps=%d min_iou=%.4f)" % [maps_tested, min_iou])
	_check(lc_mismatches == 0, "10-map line_clear parity (mismatches=%d)" % lc_mismatches)

	# West-corner +/-PI wrap check matching determinism_harness tolerance (< 0.001).
	var segs: Array = [
		[Vector2(0, 0), Vector2(10, 0)],
		[Vector2(10, 0), Vector2(10, 10)],
		[Vector2(10, 10), Vector2(0, 10)],
		[Vector2(0, 10), Vector2(0, 0)],
		[Vector2(2, 5), Vector2(2, 2)],
	]
	var w_obs := Vector2(5, 5)
	var w_poly := Visibility.compute_polygon(w_obs, segs, SimConstants.LOS_VERTEX_EPSILON_RAD)
	var v_hit := false
	var graze_t := -1.0
	for p in w_poly:
		if p.distance_to(Vector2(2, 5)) < 0.001:
			v_hit = true
		if absf(p.x) < 0.001 and absf(p.y - 5.0) < 0.001:
			graze_t = p.distance_to(w_obs)
	_check(v_hit and absf(graze_t - 5.0) < 0.001, "native visibility West-corner wrap (graze_t=%.5f)" % graze_t)


func _test_fallback_switch() -> void:
	SimBackend.set_force_gdscript(true)
	_check(not SimBackend.is_using_native(), "set_force_gdscript(true) disables native dispatch")
	var m := GreyboxMap.build_default()
	var p := GridPathfinder.find_path(m, Vector2i(2, 6), Vector2i(12, 6), true)
	_check(not p.is_empty(), "GDScript fallback find_path works cleanly")
	SimBackend.set_force_gdscript(false)
	_check(SimBackend.is_using_native(), "set_force_gdscript(false) restores native dispatch")


func _test_speedup_benchmark() -> void:
	var m := MapLoader.load_from_json("res://data/maps/op09_signal_tower.json")
	var open := _open_cells_for(m)
	var a := open[0]
	var b := open[open.size() - 1]
	var obs := Vector2(open[open.size() / 2]) + Vector2(0.5, 0.5)
	# Warm map caches before measuring both backends fairly.
	var _segs := m.get_wall_segments()
	var _flat := m.get_flat_wall_segments()
	var _flags := m.get_packed_cell_flags()

	SimBackend.set_force_gdscript(true)
	var t_gd0 := Time.get_ticks_usec()
	for _i in range(200):
		var _p := GridPathfinder.find_path(m, a, b, true)
	for _i in range(80):
		var _v := SimBackend.compute_polygon_for_map(obs, m, SimConstants.LOS_VERTEX_EPSILON_RAD)
	var gd_usec := maxi(1, Time.get_ticks_usec() - t_gd0)

	SimBackend.set_force_gdscript(false)
	var t_nat0 := Time.get_ticks_usec()
	for _i in range(200):
		var _p := GridPathfinder.find_path(m, a, b, true)
	for _i in range(80):
		var _v := SimBackend.compute_polygon_for_map(obs, m, SimConstants.LOS_VERTEX_EPSILON_RAD)
	var nat_usec := maxi(1, Time.get_ticks_usec() - t_nat0)

	var speedup := float(gd_usec) / float(nat_usec)
	_check(speedup >= 10.0, "native speedup >= 10x (gd_usec=%d native_usec=%d speedup=%.1fx)" % [gd_usec, nat_usec, speedup])


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
	print("[NATIVE_PARITY] %s %s" % ["OK" if ok else "FAIL", what])
