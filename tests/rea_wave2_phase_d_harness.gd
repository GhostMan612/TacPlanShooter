# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree


var failures: int = 0


func _init() -> void:
	call_deferred("_run")


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
	print("[W2_PHASE_D] %s %s" % ["OK" if ok else "FAIL", what])


func _run() -> void:
	_test_thumbnail_renderer_and_save()
	_test_tps2_and_pack_codec()
	_test_theme_filter_merge_and_seed_and_l10n()
	print("[W2_PHASE_D] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _test_thumbnail_renderer_and_save() -> void:
	var m := GreyboxMap.build_default()
	m.objectives = [{"cell": [12, 6], "floor": 0}]
	var img := MapThumbnailRenderer.render_image(m, 4)
	_check(img.get_width() == 64 and img.get_height() == 48, "thumbnail dimensions 64x48 at 4px per cell")
	var test_dir := "user://w2_d_test_maps"
	var saved_path := CustomMapIo.save_named_map("phase_d_sample", m, test_dir)
	var png_path := MapThumbnailRenderer.thumbnail_path_for(saved_path)
	_check(not saved_path.is_empty() and FileAccess.file_exists(png_path), "save_named_map writes companion png")
	var tex := MapThumbnailRenderer.load_texture_for_map(saved_path)
	_check(tex != null and tex.get_width() == 64, "companion thumbnail reloads as ImageTexture")


func _test_tps2_and_pack_codec() -> void:
	var m := GreyboxMap.build_default()
	m.objectives = [{"cell": [12, 6], "floor": 0}]
	var v1 := CustomMapIo.encode_share_code(m)
	var v2 := CustomMapIo.encode_share_code_v2(m)
	_check(v1.begins_with("TPS1:") and v2.begins_with("TPS2:"), "TPS1 and TPS2 headers present")
	_check(v2.length() < v1.length(), "TPS2 compressed payload smaller than TPS1")
	var dec1 := CustomMapIo.decode_share_code(v1)
	var dec2 := CustomMapIo.decode_share_code(v2)
	_check(dec1 != null and dec2 != null and dec1.width_cells == dec2.width_cells, "both TPS1 and TPS2 decode identically")
	var bomb_hdr := PackedByteArray([0x05, 0xF5, 0xE0, 0xFF, 0x78, 0x9C, 0x03, 0x00, 0x00, 0x00, 0x00, 0x01])
	var bomb_code := "TPS2:" + Marshalls.raw_to_base64(bomb_hdr)
	_check(CustomMapIo.decode_share_code(bomb_code) == null, "zip-bomb length header rejected cleanly")
	var pack_code := CustomMapIo.encode_mission_pack([m, GreyboxMap.build_default()], "Two Stage Pack")
	var pack_out := CustomMapIo.decode_mission_pack(pack_code)
	_check(pack_code.begins_with("TPSP2:") and (pack_out.get("maps", []) as Array).size() == 2, "TPSP2 campaign pack roundtrips 2 maps")


func _test_theme_filter_merge_and_seed_and_l10n() -> void:
	var merged := ThemeRegistry.apply_override_dict(
		{"palette": {"bg": [0.1, 0.1, 0.1, 1.0], "ink": [1.0, 1.0, 1.0, 1.0]}},
		{"floor_normal": "base.png"},
		{"palette": {"bg": [0.2, 0.2, 0.2, 1.0]}}
	)
	var pal: Dictionary = merged["entry"]["palette"]
	_check(absf(float(pal["bg"][0]) - 0.2) < 0.001 and pal.has("ink"), "filter partial override preserves unspecified keys")
	var seed_tag := str(Time.get_unix_time_from_system()).replace(".", "")
	var seed_dir := "user://w2_d_seed_test_" + seed_tag
	var s1 := SeedManager.ensure_seeded(seed_dir, 999)
	var s2 := SeedManager.ensure_seeded(seed_dir, 999)
	_check(bool(s1["seeded"]) and (s1["created"] as Array).size() >= 2 and not bool(s2["seeded"]), "seed_vN runs once synchronously and skips repeat")
	var cat := LocalizationCatalog.load_for_locale("es")
	_check(cat.tr_key("grade.summary", {"letter": "S", "score": "100"}) == "GRADE S · SCORE 100", "locale catalog falls back to en and formats tokens")
