# Work Order: Wave 2 Phase E — Android 16, Battery Governor, Gamepad, Foldable UI & Release Security (`CP-109`)

> **Master Plan:** [MASTER-PLAN-REA-WAVE2.md](file:///c:/TacPlan%20Shooter/blueprints/MASTER-PLAN-REA-WAVE2.md)
> **Prerequisite:** `Phase D` (`CP-108`) PASSED.
> **Gate:** `CP-109` · **Required Markers:** `[W2_PHASE_E] RESULT PASS failures=0` AND `[APK_AUDIT] SELF_TEST PASS`
> **Critical Determinism Law:** `PowerGovernor` scales **ONLY** visual `Engine.max_fps` and VFX spawn budgets; `Engine.physics_ticks_per_second` stays locked at `60` always (`CP-020` preserved). Zero `#` comments below line 4 in `.gd` files (`HYGIENE_COMMENTS=0`). Godot `4.0.4` syntax only.

---

## 1. Deliverables Summary

1. **Create** `scripts/autoload/power_governor.gd` (`class_name PowerGovernor extends RefCounted`) and wire into `scripts/autoload/sim_clock.gd` — battery/charger/high-refresh visual FPS & VFX budget controller keeping `60 Hz` deterministic simulation lockstep intact and `planning_cap=30 -> execution_cap=60 -> back_to_planning_cap=30` unchanged on desktop/plugged runs.
2. **Create** `scripts/ui/gamepad_mapper.gd` (`class_name GamepadMapper extends RefCounted`) — deadzone-filtered (`0.22`) Xbox/PlayStation/Android-HID action mapper + controller prompt glyph helper.
3. **Edit** `scripts/ui/ui_kit.gd` — add `foldable_content_margins(viewport_size)` centering content column to `920 px` max width on unfolded foldables and tablets (`aspect > 0.72`).
4. **Edit** `scripts/ui/splash_screen.gd` — smooth skippable fade-out on live devices while staying instant in headless CI.
5. **Edit** `scripts/meta/progression_save.gd` — add `TPSAVE1` tamper-evident SHA-256 cloud-save envelope (`export_cloud_envelope`, `import_cloud_envelope`, `resolve_cloud_conflict`).
6. **Create** `tools/verify_apk_release.py` — zero-dependency Python 3 Android 16 (`targetSdk 36`, `0x4000` 16 KB ELF `PT_LOAD` alignment, `PT_GNU_RELRO`) + Everweave security anti-pattern APK/AAB auditor with `--self-test`.
7. **Create** `tests/rea_wave2_phase_e_harness.gd` — full verification suite for `CP-109`.
8. **Edit** `.github/workflows/headless-ci.yml` and `blueprints/CHECKPOINTS.md`.

---

## 2. Step E1 — Create `C:/TacPlan Shooter/scripts/autoload/power_governor.gd` & Wire `SimClock`

### 2.1 Create `C:/TacPlan Shooter/scripts/autoload/power_governor.gd`

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name PowerGovernor
extends RefCounted


const LOW_BATTERY_PCT := 30
const CRITICAL_BATTERY_PCT := 15
const MAX_HIGH_REFRESH_CAP := 120


static func compute_visual_budget(
	is_execution: bool,
	battery_pct: int,
	is_plugged: bool,
	battery_saver_pref: bool,
	high_refresh_pref: bool,
	display_hz: float = 60.0
) -> Dictionary:
	if not is_execution:
		return {"max_fps": SimConstants.PLANNING_FPS_CAP, "vfx_scale": 0.5, "tier": &"planning"}
	if battery_pct >= 0 and not is_plugged:
		if battery_pct < CRITICAL_BATTERY_PCT:
			return {"max_fps": 30, "vfx_scale": 0.35, "tier": &"critical_saver"}
		if battery_pct < LOW_BATTERY_PCT or battery_saver_pref:
			return {"max_fps": 45, "vfx_scale": 0.65, "tier": &"eco"}
	elif battery_saver_pref:
		return {"max_fps": 45, "vfx_scale": 0.65, "tier": &"eco"}
	if high_refresh_pref and (is_plugged or battery_pct < 0 or battery_pct >= 50):
		var hz_cap := clampi(int(round(display_hz)), SimConstants.EXECUTION_FPS_CAP, MAX_HIGH_REFRESH_CAP)
		return {"max_fps": hz_cap, "vfx_scale": 1.0, "tier": &"high_refresh"}
	return {"max_fps": SimConstants.EXECUTION_FPS_CAP, "vfx_scale": 1.0, "tier": &"nominal"}
```

### 2.2 Edit `C:/TacPlan Shooter/scripts/autoload/sim_clock.gd`

**Target (`_apply_fps_cap`):**
```gdscript
func _apply_fps_cap() -> void:
	Engine.max_fps = SC.PLANNING_FPS_CAP if phase == Phase.PLANNING else SC.EXECUTION_FPS_CAP
```

**Replacement:**
```gdscript
func _apply_fps_cap() -> void:
	var is_exec := phase == Phase.EXECUTION
	var pct := OS.get_power_percent_left()
	var st := OS.get_power_state()
	var plugged := st == OS.POWERSTATE_CHARGING or st == OS.POWERSTATE_CHARGED
	var hz := 60.0
	if DisplayServer.get_name() != "headless":
		hz = maxf(60.0, DisplayServer.screen_get_refresh_rate())
	var settings := ThemeManager.load_settings()
	var saver := bool(settings.get("battery_saver", false))
	var high_hz := bool(settings.get("high_refresh", false))
	var budget := PowerGovernor.compute_visual_budget(is_exec, pct, plugged, saver, high_hz, hz)
	Engine.max_fps = int(budget["max_fps"])
```

---

## 3. Step E2 — Create `C:/TacPlan Shooter/scripts/ui/gamepad_mapper.gd`

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name GamepadMapper
extends RefCounted


const STICK_DEADZONE := 0.22


static func map_button(button_index: int) -> StringName:
	match button_index:
		JOY_BUTTON_A:
			return &"confirm_node"
		JOY_BUTTON_B:
			return &"cancel_back"
		JOY_BUTTON_X:
			return &"issue_alpha"
		JOY_BUTTON_Y:
			return &"toggle_view3d"
		JOY_BUTTON_LEFT_SHOULDER:
			return &"cycle_unit_prev"
		JOY_BUTTON_RIGHT_SHOULDER:
			return &"cycle_unit_next"
		JOY_BUTTON_START:
			return &"execute_plan"
		JOY_BUTTON_BACK:
			return &"cycle_floor"
		_:
			return &""


static func apply_radial_deadzone(raw: Vector2, deadzone: float = STICK_DEADZONE) -> Vector2:
	var mag := raw.length()
	if mag <= deadzone:
		return Vector2.ZERO
	var scaled := clampf((mag - deadzone) / maxf(1.0 - deadzone, 0.001), 0.0, 1.0)
	return raw.normalized() * scaled


static func detect_profile(joy_name: String) -> StringName:
	var lower := joy_name.to_lower()
	if lower.find("dualsense") >= 0 or lower.find("dualshock") >= 0 or lower.find("playstation") >= 0:
		return &"playstation"
	if lower.find("android") >= 0 or lower.find("backbone") >= 0 or lower.find("kishi") >= 0:
		return &"mobile_hid"
	return &"xbox"


static func glyph_for_action(action: StringName, joy_name: String) -> String:
	var prof := detect_profile(joy_name)
	if prof == &"playstation":
		match action:
			&"confirm_node": return "CROSS"
			&"cancel_back": return "CIRCLE"
			&"issue_alpha": return "SQUARE"
			&"toggle_view3d": return "TRIANGLE"
			&"cycle_unit_prev": return "L1"
			&"cycle_unit_next": return "R1"
			&"execute_plan": return "OPTIONS"
			_: return ""
	match action:
		&"confirm_node": return "A"
		&"cancel_back": return "B"
		&"issue_alpha": return "X"
		&"toggle_view3d": return "Y"
		&"cycle_unit_prev": return "LB"
		&"cycle_unit_next": return "RB"
		&"execute_plan": return "START"
		_: return ""
```

---

## 4. Step E3 — Edit `UiKit` (Foldable Framing), `SplashScreen` (Smooth Skip), & `ProgressionSave` (`TPSAVE1` Cloud Envelope)

### 4.1 Edit `C:/TacPlan Shooter/scripts/ui/ui_kit.gd`

**Target (`safe_area_margins` tail):**
```gdscript
		"left": clampf(float(safe.position.x) * sx, 0.0, 64.0),
		"right": clampf(float(win_sz.x - (safe.position.x + safe.size.x)) * sx, 0.0, 64.0),
	}
```

**Replacement:**
```gdscript
		"left": clampf(float(safe.position.x) * sx, 0.0, 64.0),
		"right": clampf(float(win_sz.x - (safe.position.x + safe.size.x)) * sx, 0.0, 64.0),
	}


static func foldable_content_margins(viewport_size: Vector2) -> Dictionary:
	var safe := safe_area_margins(viewport_size)
	var aspect := viewport_size.x / maxf(viewport_size.y, 1.0)
	var extra_side := 0.0
	if aspect > 0.72 and viewport_size.x > 920.0:
		extra_side = maxf(0.0, (viewport_size.x - 920.0) * 0.5)
	return {
		"left": maxi(SIDE_MARGIN, int(round(extra_side + float(safe["left"])))),
		"right": maxi(SIDE_MARGIN, int(round(extra_side + float(safe["right"])))),
		"top": TOP_MARGIN + int(round(float(safe["top"]))),
		"bottom": BOTTOM_MARGIN + int(round(float(safe["bottom"]))),
	}
```

### 4.2 Edit `C:/TacPlan Shooter/scripts/ui/splash_screen.gd`

**Target (`_advance`):**
```gdscript
func _advance() -> void:
	if _done:
		return
	_done = true
	if _timer != null:
		_timer.stop()
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("--autostart-op="):
			ScreenRouter.set_param("autostart_quick", true)
	ScreenRouter.goto_stage(ScreenRouter.Stage.TITLE)
```

**Replacement:**
```gdscript
func _advance() -> void:
	if _done:
		return
	_done = true
	if _timer != null:
		_timer.stop()
	for arg in OS.get_cmdline_user_args():
		if String(arg).begins_with("--autostart-op="):
			ScreenRouter.set_param("autostart_quick", true)
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		ScreenRouter.goto_stage(ScreenRouter.Stage.TITLE)
		return
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.14)
	tw.tween_callback(Callable(ScreenRouter, "goto_stage").bind(ScreenRouter.Stage.TITLE))
```

### 4.3 Edit `C:/TacPlan Shooter/scripts/meta/progression_save.gd`

**Target (end of file):**
```gdscript
	campaign_state = d.get("campaign", {}).duplicate(true)
	return true
```

**Replacement:**
```gdscript
	campaign_state = d.get("campaign", {}).duplicate(true)
	return true


func export_cloud_envelope(device_tag: String = "local", updated_unix: int = 0) -> String:
	var payload_str := save_json()
	var ts := updated_unix if updated_unix > 0 else int(Time.get_unix_time_from_system())
	var digest := payload_str.sha256_text()
	var env := {
		"format": "TPSAVE1",
		"schema_version": SCHEMA_VERSION,
		"device": ReplayManifest.safe_id(device_tag),
		"updated_unix": ts,
		"digest": digest,
		"payload": payload_str,
	}
	return JSON.stringify(env)


static func parse_cloud_envelope(raw: String) -> Dictionary:
	if raw.is_empty():
		return {}
	var j := JSON.new()
	if j.parse(raw) != OK or typeof(j.data) != TYPE_DICTIONARY:
		return {}
	var env: Dictionary = j.data
	if String(env.get("format", "")) != "TPSAVE1":
		return {}
	var payload_str := String(env.get("payload", ""))
	if payload_str.is_empty() or payload_str.sha256_text() != String(env.get("digest", "")):
		return {}
	return env


static func import_cloud_envelope(raw: String) -> ProgressionSave:
	var env := parse_cloud_envelope(raw)
	if env.is_empty():
		return null
	var ps := ProgressionSave.new()
	if not ps.load_json(String(env["payload"])):
		return null
	return ps


static func resolve_cloud_conflict(local_raw: String, remote_raw: String) -> ProgressionSave:
	var a := import_cloud_envelope(local_raw)
	var b := import_cloud_envelope(remote_raw)
	if a == null:
		return b
	if b == null:
		return a
	var ea := parse_cloud_envelope(local_raw)
	var eb := parse_cloud_envelope(remote_raw)
	var winner := a
	var other := b
	if int(eb.get("updated_unix", 0)) > int(ea.get("updated_unix", 0)):
		winner = b
		other = a
	var rp_a := int(a.campaign_state.get("total_rp", 0))
	var rp_b := int(b.campaign_state.get("total_rp", 0))
	winner.campaign_state["total_rp"] = maxi(rp_a, rp_b)
	var merged_unlocks: Array = []
	for item in a.unlocked_items():
		if not merged_unlocks.has(item):
			merged_unlocks.append(item)
	for item2 in b.unlocked_items():
		if not merged_unlocks.has(item2):
			merged_unlocks.append(item2)
	winner.campaign_state["unlocks"] = merged_unlocks
	if winner.profiles.is_empty() and not other.profiles.is_empty():
		winner.profiles = other.profiles.duplicate(true)
	return winner
```

---

## 5. Step E4 — Create `C:/TacPlan Shooter/tools/verify_apk_release.py`

Write the exact Python 3 stdlib auditor script:

```python
#!/usr/bin/env python3
import argparse
import io
import struct
import sys
import zipfile

ELF_MAGIC = b"\x7fELF"
PT_LOAD = 1
PT_GNU_RELRO = 0x6474E552
PAGE_16KB = 0x4000
APK_SIG_MAGIC = b"APK Sig Block 42"

FORBIDDEN_ARCHIVE_PATTERNS = (
    ".keystore",
    ".jks",
    ".env",
    "local.properties",
    "export_credentials.cfg",
)

FORBIDDEN_MANIFEST_PERMS = (
    b"android.permission.READ_EXTERNAL_STORAGE",
    b"android.permission.WRITE_EXTERNAL_STORAGE",
    b"android.permission.RECORD_AUDIO",
    b"android.permission.CAMERA",
    b"android.permission.ACCESS_FINE_LOCATION",
    b"com.google.android.gms.permission.AD_ID",
)


def inspect_elf64_bytes(blob: bytes, name: str) -> list[str]:
    errs: list[str] = []
    if len(blob) < 64 or blob[:4] != ELF_MAGIC:
        return [f"{name}: invalid ELF header"]
    if blob[4] != 2 or blob[5] != 1:
        return [f"{name}: expected 64-bit little-endian ELF"]
    e_phoff = struct.unpack_from("<Q", blob, 32)[0]
    e_phentsize = struct.unpack_from("<H", blob, 54)[0]
    e_phnum = struct.unpack_from("<H", blob, 56)[0]
    if e_phoff + e_phentsize * e_phnum > len(blob):
        return [f"{name}: truncated program header table"]
    has_load = False
    has_relro = False
    for idx in range(e_phnum):
        off = e_phoff + idx * e_phentsize
        p_type = struct.unpack_from("<I", blob, off)[0]
        p_align = struct.unpack_from("<Q", blob, off + 48)[0]
        if p_type == PT_LOAD:
            has_load = True
            if p_align < PAGE_16KB or (p_align % PAGE_16KB) != 0:
                errs.append(f"{name}: PT_LOAD[{idx}] p_align=0x{p_align:x} < 0x4000 (16 KB rule)")
        elif p_type == PT_GNU_RELRO:
            has_relro = True
    if not has_load:
        errs.append(f"{name}: missing PT_LOAD segment")
    if not has_relro:
        errs.append(f"{name}: missing PT_GNU_RELRO hardening segment")
    return errs


def inspect_manifest_bytes(blob: bytes) -> list[str]:
    errs: list[str] = []
    for perm in FORBIDDEN_MANIFEST_PERMS:
        utf16_perm = perm.decode("ascii").encode("utf-16le")
        if perm in blob or utf16_perm in blob:
            errs.append(f"AndroidManifest.xml contains forbidden permission {perm.decode('ascii')}")
    if b"debuggable" in blob and b'debuggable="true"' in blob:
        errs.append("AndroidManifest.xml enables android:debuggable=true")
    return errs


def audit_apk_bytes(raw_zip: bytes, require_v2_sig: bool = False) -> list[str]:
    errs: list[str] = []
    with zipfile.ZipFile(io.BytesIO(raw_zip), "r") as zf:
        names = zf.namelist()
        for entry in names:
            low = entry.lower()
            for bad_ext in FORBIDDEN_ARCHIVE_PATTERNS:
                if low.endswith(bad_ext):
                    errs.append(f"Archive contains sensitive artifact: {entry}")
            if low.startswith("lib/") and low.endswith(".so"):
                errs.extend(inspect_elf64_bytes(zf.read(entry), entry))
        if "AndroidManifest.xml" not in names:
            errs.append("Missing AndroidManifest.xml")
        else:
            errs.extend(inspect_manifest_bytes(zf.read("AndroidManifest.xml")))
    if require_v2_sig and APK_SIG_MAGIC not in raw_zip:
        errs.append("Missing APK Signature Block v2/v3 magic")
    return errs


def _synth_elf64(p_align: int, include_relro: bool) -> bytes:
    buf = bytearray(64 + 2 * 56)
    buf[0:4] = ELF_MAGIC
    buf[4] = 2
    buf[5] = 1
    buf[6] = 1
    struct.pack_into("<HHIQQQIHHHHHH", buf, 16, 3, 183, 1, 0, 64, 0, 0, 64, 56, 2 if include_relro else 1, 0, 0, 0)
    struct.pack_into("<IIQQQQQQ", buf, 64, PT_LOAD, 5, 0, 0, 0, 128, 128, p_align)
    if include_relro:
        struct.pack_into("<IIQQQQQQ", buf, 64 + 56, PT_GNU_RELRO, 4, 0, 0, 0, 64, 64, 16)
    return bytes(buf)


def _synth_zip(entries: dict[str, bytes]) -> bytes:
    bio = io.BytesIO()
    with zipfile.ZipFile(bio, "w", compression=zipfile.ZIP_STORED) as zf:
        for k, v in entries.items():
            zf.writestr(k, v)
    return bio.getvalue()


def run_self_test() -> int:
    good_apk = _synth_zip({
        "AndroidManifest.xml": b'<manifest package="com.tacplan.shooter"></manifest>',
        "lib/arm64-v8a/libgodot_android.so": _synth_elf64(PAGE_16KB, True),
    }) + APK_SIG_MAGIC
    good_errs = audit_apk_bytes(good_apk, require_v2_sig=True)
    if good_errs:
        print("SELF_TEST unexpected errors on compliant sample:", good_errs)
        return 1

    bad_4kb = _synth_zip({
        "AndroidManifest.xml": b'<manifest><uses-permission android:name="android.permission.CAMERA"/></manifest>',
        "lib/arm64-v8a/libbad.so": _synth_elf64(0x1000, False),
        "secrets/upload.keystore": b"secret",
    })
    bad_errs = audit_apk_bytes(bad_4kb, require_v2_sig=True)
    joined = "\n".join(bad_errs)
    expected = ("p_align=0x1000", "PT_GNU_RELRO", "CAMERA", "upload.keystore", "APK Signature Block")
    for token in expected:
        if token not in joined:
            print(f"SELF_TEST missed expected detection '{token}' in:\n{joined}")
            return 1
    print("[APK_AUDIT] SELF_TEST PASS")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description="TacPlan Shooter Android 16 & Security Release Auditor")
    ap.add_argument("apk", nargs="?", help="Path to APK/AAB to inspect")
    ap.add_argument("--require-v2-sig", action="store_true", help="Require APK Sig Block 42")
    ap.add_argument("--self-test", action="store_true", help="Run internal synthetic compliance/non-compliance tests")
    args = ap.parse_args()
    if args.self_test:
        return run_self_test()
    if not args.apk:
        ap.print_help()
        return 2
    with open(args.apk, "rb") as f:
        errs = audit_apk_bytes(f.read(), require_v2_sig=args.require_v2_sig)
    if errs:
        for e in errs:
            print("[APK_AUDIT] ERROR:", e)
        return 1
    print("[APK_AUDIT] RESULT PASS:", args.apk)
    return 0


if __name__ == "__main__":
    sys.exit(main())
```

---

## 6. Step E5 — Create `C:/TacPlan Shooter/tests/rea_wave2_phase_e_harness.gd`

```gdscript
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
	print("[W2_PHASE_E] %s %s" % ["OK" if ok else "FAIL", what])


func _run() -> void:
	_test_power_governor()
	_test_gamepad_mapper()
	_test_foldable_margins_and_cloud_envelope()
	print("[W2_PHASE_E] RESULT %s failures=%d" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)


func _test_power_governor() -> void:
	_check(Engine.physics_ticks_per_second == 60, "physics simulation tick locked to 60 Hz")
	var plan_b := PowerGovernor.compute_visual_budget(false, 10, false, true, true, 120.0)
	_check(int(plan_b["max_fps"]) == 30, "planning phase stays capped at 30 FPS")
	var nom_b := PowerGovernor.compute_visual_budget(true, -1, false, false, false, 60.0)
	_check(int(nom_b["max_fps"]) == 60 and StringName(nom_b["tier"]) == &"nominal", "unknown desktop battery defaults nominal 60 FPS")
	var eco_b := PowerGovernor.compute_visual_budget(true, 22, false, false, true, 120.0)
	_check(int(eco_b["max_fps"]) == 45 and float(eco_b["vfx_scale"]) < 0.8, "low unplugged battery caps to 45 FPS eco")
	var crit_b := PowerGovernor.compute_visual_budget(true, 10, false, false, true, 120.0)
	_check(int(crit_b["max_fps"]) == 30 and StringName(crit_b["tier"]) == &"critical_saver", "critical unplugged battery drops to 30 FPS critical saver")
	var hr_b := PowerGovernor.compute_visual_budget(true, 85, true, false, true, 120.0)
	_check(int(hr_b["max_fps"]) == 120, "plugged high-refresh preference allows 120 FPS visuals")


func _test_gamepad_mapper() -> void:
	_check(GamepadMapper.map_button(JOY_BUTTON_A) == &"confirm_node", "A button maps to confirm_node")
	_check(GamepadMapper.map_button(JOY_BUTTON_START) == &"execute_plan", "Start maps to execute_plan")
	_check(GamepadMapper.apply_radial_deadzone(Vector2(0.1, 0.1)) == Vector2.ZERO, "sub-deadzone stick zeroes cleanly")
	_check(GamepadMapper.apply_radial_deadzone(Vector2(1.0, 0.0)).length() > 0.99, "full deflection normalizes to 1.0")
	_check(GamepadMapper.glyph_for_action(&"confirm_node", "Sony DualSense") == "CROSS", "PlayStation profile renders CROSS glyph")
	_check(GamepadMapper.glyph_for_action(&"confirm_node", "Xbox Wireless") == "A", "Xbox profile renders A glyph")


func _test_foldable_margins_and_cloud_envelope() -> void:
	var phone_m := UiKit.foldable_content_margins(Vector2(720, 1604))
	_check(int(phone_m["left"]) == UiKit.SIDE_MARGIN, "portrait phone keeps 56px side margin")
	var fold_m := UiKit.foldable_content_margins(Vector2(1812, 2176))
	_check(int(fold_m["left"]) > UiKit.SIDE_MARGIN and (1812 - int(fold_m["left"]) - int(fold_m["right"])) <= 924, "unfolded foldable centers 920px column")
	var ps_local := ProgressionSave.new()
	ps_local.campaign_state = {"total_rp": 150, "unlocks": ["weapon_shotgun_breach"]}
	var env_local := ps_local.export_cloud_envelope("device_a", 100)
	var ps_remote := ProgressionSave.new()
	ps_remote.campaign_state = {"total_rp": 220, "unlocks": ["armor_heavy_iii"]}
	var env_remote := ps_remote.export_cloud_envelope("device_b", 200)
	_check(ProgressionSave.import_cloud_envelope(env_local) != null, "valid TPSAVE1 envelope imports")
	_check(ProgressionSave.import_cloud_envelope(env_local.replace("150", "99999")) == null, "tampered TPSAVE1 digest rejected without crash")
	var merged := ProgressionSave.resolve_cloud_conflict(env_local, env_remote)
	var unlocks := merged.unlocked_items()
	_check(int(merged.campaign_state["total_rp"]) == 220 and unlocks.has("weapon_shotgun_breach") and unlocks.has("armor_heavy_iii"), "conflict merge preserves union of unlocks and peak RP")
```

---

## 7. Step E6 — CI & Checkpoint Wiring

1. Append to `.github/workflows/headless-ci.yml`:
```yaml
      - name: Wave 2 Phase E harness & Android 16 security auditor self-test
        if: ${{ !cancelled() }}
        run: |
          python3 tools/verify_apk_release.py --self-test
          timeout 120 stdbuf -oL -eL ./bin/godot --headless --path . --script res://tests/rea_wave2_phase_e_harness.gd 2>&1 | tee w2_phase_e.log || true
          bash tools/ci_gate.sh w2_phase_e.log "[W2_PHASE_E] RESULT PASS failures=0"
```
2. Update `CP-109` in `blueprints/CHECKPOINTS.md` after running the complete verification battery (`parse_all`, `boot`, `scene_smoke`, all Wave 1 harnesses, all Wave 2 `Phase A..E` harnesses, and `python tools/verify_apk_release.py --self-test`).
