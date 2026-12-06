# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
# PF-A (fixes P-M1, P-M2; D1): CSV telemetry logger.
#
# One row per snapshot (1 Hz) to
# user://frame_telemetry_<scene>_<timestamp>.csv — user:// only, no
# network, no upload. Owned by FrameTelemetry: created when sampling
# starts, closed when it stops. When the HUD/telemetry is off, no
# logger exists and no file is written.
#
# Columns (exact order): t_s,fps,frame_ms_p50,frame_ms_p95,frame_ms_max,
# spikes_gt_12ms,cpu_ms,physics_ms,draws,orphans,static_mb,gpu_ms,
# governor_tier,max_fps. gpu_ms is written as "n/a" when the GPU timer
# is unavailable under gl_compatibility (C11 Step 0 pending) — the
# column is always populated, never silently 0.
class_name FrameTelemetryLogger
extends RefCounted


const HEADER: String = "t_s,fps,frame_ms_p50,frame_ms_p95,frame_ms_max,spikes_gt_12ms,cpu_ms,physics_ms,draws,orphans,static_mb,gpu_ms,governor_tier,max_fps"

var path: String = ""
var _file: FileAccess = null
var _rows_written: int = 0


func start(_telemetry: FrameTelemetry, scene_name: String) -> bool:
	var safe_scene := _sanitize(scene_name)
	var stamp := str(int(Time.get_unix_time_from_system()))
	path = "user://frame_telemetry_%s_%s.csv" % [safe_scene, stamp]
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		path = ""
		return false
	_file.store_string(HEADER + "\n")
	_rows_written = 0
	print("[FrameTelemetry] logging to %s" % path)
	return true


func write_snapshot(snapshot: Dictionary) -> void:
	if _file == null:
		return
	var gpu_ms := float(snapshot.get("gpu_ms", -1.0))
	var gpu_text := "n/a" if gpu_ms < 0.0 else "%.2f" % gpu_ms
	var row := "%d,%.1f,%.2f,%.2f,%.2f,%d,%.2f,%.2f,%d,%d,%.2f,%s,%s,%d" % [
		int(snapshot.get("t_s", 0)),
		float(snapshot.get("fps", 0.0)),
		float(snapshot.get("frame_ms_p50", 0.0)),
		float(snapshot.get("frame_ms_p95", 0.0)),
		float(snapshot.get("frame_ms_max", 0.0)),
		int(snapshot.get("spikes_gt_12ms", 0)),
		float(snapshot.get("cpu_ms", 0.0)),
		float(snapshot.get("physics_ms", 0.0)),
		int(snapshot.get("draws", 0)),
		int(snapshot.get("orphans", 0)),
		float(snapshot.get("static_mb", 0.0)),
		gpu_text,
		String(snapshot.get("governor_tier", "unknown")),
		int(snapshot.get("max_fps", 0)),
	]
	_file.store_string(row + "\n")
	_rows_written += 1


func stop() -> void:
	if _file != null:
		_file.close()
		_file = null
		print("[FrameTelemetry] log closed: %s (%d rows)" % [path, _rows_written])


func rows_written() -> int:
	return _rows_written


func _sanitize(raw: String) -> String:
	var out := ""
	for i in range(raw.length()):
		var ch := raw.substr(i, 1)
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "_":
			out += ch
		else:
			out += "_"
	return "unknown" if out.is_empty() else out
