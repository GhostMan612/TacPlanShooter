# PHASE 6 IMPLEMENTATION BLUEPRINT — Android 15/16 `16 KB` ELF Audit, Stress Perf & Gold Master Governance (`CP-109`, `CP-110`)

**Objective:** Add automated release artifact verification (including Android 15/16 `0x4000` `16 KB` ELF `PT_LOAD` alignment checking), execute a 600-tick 3-floor full-combat determinism/performance benchmark (`tests/perf_stress_harness.gd`), and synchronize all governance docs for Gold Master v1.0.0.

---

## Step 6.1 — Create `tools/audit_android_artifact.py`

Write `tools/audit_android_artifact.py` (Python 3 stdlib only, using `argparse`, `struct`, `tempfile`, `zipfile`, `pathlib`):
- **Modes:**
  1. `python tools/audit_android_artifact.py <path-to-apk-or-aab>`:
     - Opens ZIP container, asserts zero `*.keystore`, `local.properties`, or `.env` entries.
     - Asserts `AndroidManifest.xml` exists inside ZIP (`base/manifest/AndroidManifest.xml` for AAB).
     - Scans every `*.so` matching ELF magic (`\x7fELF`), parses ELF64 (`ei_class == 2`) or ELF32 (`ei_class == 1`) program headers (`PT_LOAD == 1`), verifies every `PT_LOAD` `p_align >= 0x4000` (`16384` bytes), prints per-SO summary, and exits `0` iff all checks pass (`1` if any `PT_LOAD` < `0x4000` or no `.so` found).
  2. `python tools/audit_android_artifact.py --self-test`:
     - Builds two minimal synthetic ELF64 binaries inside `tempfile.TemporaryDirectory()`: one compliant (`p_align = 0x4000`) -> expects `True`, and one non-compliant (`p_align = 0x1000`) -> expects `False`.
     - Prints `AUDIT_ANDROID_SELF_TEST PASS` and exits `0`.

```python
import argparse
import struct
import sys
import tempfile
import zipfile
from pathlib import Path

ELF_MAGIC = b"\x7fELF"
PT_LOAD = 1
MIN_ALIGN = 0x4000


def check_elf_16kb(blob: bytes) -> tuple[bool, list[int]]:
    if len(blob) < 64 or blob[:4] != ELF_MAGIC:
        return False, []
    ei_class = blob[4]
    ei_data = blob[5]
    endian = "<" if ei_data == 1 else ">"
    aligns: list[int] = []
    if ei_class == 2:
        e_phoff = struct.unpack_from(endian + "Q", blob, 32)[0]
        e_phentsize, e_phnum = struct.unpack_from(endian + "HH", blob, 54)
        for i in range(e_phnum):
            off = e_phoff + i * e_phentsize
            if off + 56 > len(blob):
                return False, aligns
            p_type = struct.unpack_from(endian + "I", blob, off)[0]
            if p_type == PT_LOAD:
                p_align = struct.unpack_from(endian + "Q", blob, off + 48)[0]
                aligns.append(p_align)
    elif ei_class == 1:
        e_phoff = struct.unpack_from(endian + "I", blob, 28)[0]
        e_phentsize, e_phnum = struct.unpack_from(endian + "HH", blob, 42)
        for i in range(e_phnum):
            off = e_phoff + i * e_phentsize
            if off + 32 > len(blob):
                return False, aligns
            p_type = struct.unpack_from(endian + "I", blob, off)[0]
            if p_type == PT_LOAD:
                p_align = struct.unpack_from(endian + "I", blob, off + 28)[0]
                aligns.append(p_align)
    else:
        return False, aligns
    ok = len(aligns) > 0 and all(a >= MIN_ALIGN for a in aligns)
    return ok, aligns


def audit_archive(path: Path) -> int:
    if not path.is_file():
        print(f"MISSING_ARCHIVE {path}")
        return 1
    failures = 0
    with zipfile.ZipFile(path, "r") as zf:
        names = zf.namelist()
        if not any(n.endswith("AndroidManifest.xml") for n in names):
            print("FAIL_MANIFEST missing AndroidManifest.xml")
            failures += 1
        for n in names:
            low = n.lower()
            if low.endswith(".keystore") or low.endswith(".jks") or low.endswith("local.properties") or low.endswith("/.env"):
                print(f"FAIL_SECRET forbidden archive entry: {n}")
                failures += 1
        so_files = [n for n in names if n.endswith(".so")]
        if not so_files:
            print("FAIL_ELF no .so libraries found")
            failures += 1
        for so in so_files:
            ok, aligns = check_elf_16kb(zf.read(so))
            print(f"ELF {'PASS' if ok else 'FAIL'} {so} pt_load_aligns={[hex(a) for a in aligns]}")
            if not ok:
                failures += 1
    print(f"AUDIT_ANDROID {'PASS' if failures == 0 else 'FAIL'} failures={failures}")
    return 0 if failures == 0 else 1


def _synthetic_elf64(align: int) -> bytes:
    buf = bytearray(64 + 56)
    buf[0:4] = ELF_MAGIC
    buf[4] = 2
    buf[5] = 1
    struct.pack_into("<HHIQQQIHHHHHH", buf, 16, 3, 183, 1, 0, 64, 0, 0, 64, 56, 1, 0, 0, 0)
    struct.pack_into("<IIQQQQQQ", buf, 64, PT_LOAD, 5, 0, 0, 0, 120, 120, align)
    return bytes(buf)


def self_test() -> int:
    with tempfile.TemporaryDirectory() as tmp:
        good_apk = Path(tmp) / "good.apk"
        with zipfile.ZipFile(good_apk, "w") as zf:
            zf.writestr("AndroidManifest.xml", b"manifest")
            zf.writestr("lib/arm64-v8a/libgodot_android.so", _synthetic_elf64(0x4000))
        bad_apk = Path(tmp) / "bad.apk"
        with zipfile.ZipFile(bad_apk, "w") as zf:
            zf.writestr("AndroidManifest.xml", b"manifest")
            zf.writestr("lib/arm64-v8a/libgodot_android.so", _synthetic_elf64(0x1000))
        if audit_archive(good_apk) != 0:
            return 1
        if audit_archive(bad_apk) == 0:
            return 1
    print("AUDIT_ANDROID_SELF_TEST PASS")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("archive", nargs="?")
    ap.add_argument("--self-test", action="store_true")
    ns = ap.parse_args()
    if ns.self_test:
        return self_test()
    if not ns.archive:
        ap.error("provide archive path or --self-test")
    return audit_archive(Path(ns.archive))


if __name__ == "__main__":
    sys.exit(main())
```

---

## Step 6.2 — Create `tests/perf_stress_harness.gd`

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
extends SceneTree

const BUDGET_MEDIAN_USEC: int = 8000
var _failures := 0


func _init() -> void:
	call_deferred("_run")


func _check(label: String, ok: bool, detail: String = "") -> void:
	if not ok:
		_failures += 1
	var suffix := "" if detail.is_empty() else " (%s)" % detail
	print("[PERF] %s %s%s" % ["PASS" if ok else "FAIL", label, suffix])


func _run_sim_pass() -> Dictionary:
	var m := MapLoader.load_from_json("res://data/maps/op09_signal_tower.json")
	var w := SimWorld.new()
	w.setup(m, 9001)
	var none: Array[AgentCommand] = []
	for i in range(4):
		w.add_operative(i, Vector2i(2 + i, 2), none, 0)
	var eid := 100
	for s in m.ai_spawns:
		var c := MapEditorValidator.cell_of(s.get("cell", []))
		var fl := int(s.get("floor", 0))
		if w.map_on_floor(fl).in_bounds(c):
			w.add_enemy(eid, c, StringName(String(s.get("archetype", "guard"))), float(s.get("facing_deg", 0.0)), fl)
			eid += 1
	var timings: Array[int] = []
	var segs := m.get_wall_segments()
	for t in range(600):
		var t0 := Time.get_ticks_usec()
		w.step()
		if (t % 10) == 0:
			var _poly := Visibility.compute_polygon(w.operatives[0].pos, segs, SimConstants.LOS_VERTEX_EPSILON_RAD)
		var dt_us := Time.get_ticks_usec() - t0
		timings.append(dt_us)
	timings.sort()
	var median := int(timings[timings.size() / 2])
	return {"hash": w.state_hash(), "median_usec": median, "ticks": w.tick}


func _run() -> void:
	var a := _run_sim_pass()
	var b := _run_sim_pass()
	var hash_ok := String(a["hash"]) == String(b["hash"]) and int(a["ticks"]) == 600
	var med := int(a["median_usec"])
	var budget_ok := med <= BUDGET_MEDIAN_USEC
	_check("op09_600tick_determinism", hash_ok, "ticks=%d" % int(a["ticks"]))
	_check("op09_600tick_latency", budget_ok, "median_usec=%d budget=%d" % [med, BUDGET_MEDIAN_USEC])
	print("[PERF] RESULT %s failures=%d median_usec=%d" % ["PASS" if _failures == 0 else "FAIL", _failures, med])
	quit(1 if _failures > 0 else 0)
```

Also append two steps to `.github/workflows/headless-ci.yml`:
1. `Perf stress harness`: `timeout 180 stdbuf -oL -eL ./bin/godot --headless --path . --script res://tests/perf_stress_harness.gd 2>&1 | tee perf.log || true` + `bash tools/ci_gate.sh perf.log "[PERF] RESULT PASS"`
2. `Android ELF audit self-test`: `python3 tools/audit_android_artifact.py --self-test`

> **PF-B soak gate (2026-12-06) — what the perf step now checks.** The live workflow timeout is `180`, not `120` (the line above was stale). `tests/perf_stress_harness.gd` keeps the 600-tick sim pass × 2 over `op09_signal_tower` at the same 8,000 µs median budget, and adds Pack 9 soak assertions, all gated by the existing `tools/ci_gate.sh` (`\bFAIL\b` scan + required `"[PERF] RESULT PASS"` marker; no workflow or gate-script change): `op09_orphans_zero` (orphans after pass (b) == 0 and delta across passes == 0), `op09_static_plateau` (`MEMORY_STATIC` growth pass (b) − pass (a) ≤ 1 MiB), `op09_static_cap` (absolute `MEMORY_STATIC` < 220 MB), `op09_600tick_latency_b` (median of pass (b) ≤ 8,000 µs), and a 60-frame pump phase that instantiates the op09 3D greybox view (`WorldView3D`, same pattern as `tests/view3d_combat_harness.gd`), pumps 60 frames sampling `TIME_PROCESS`, orphans, and `MEMORY_STATIC`, unloads (`queue_free()` + 5 frames), and asserts orphans-after-unload == orphans-before-load. `RENDER_TOTAL_DRAW_CALLS_IN_FRAME` is sampled in the pump phase and printed only — never asserted headless (the dummy renderer reads 0; the < 150 ceiling is asserted on device in Pack 8 device QA). No GPU numbers: no `viewport_set_measure_render_time` call, no GPU-ms assertion. Soak shape: **600-tick sim × 2 + 60-frame pump**.

---

## Step 6.3 — Final Governance Sync & Explicit Commit

1. Update:
   - `blueprints/CHANGELOG.md` (add top dated entries for P1..P6)
   - `blueprints/CHECKLIST.md` & `blueprints/CHECKPOINTS.md` (mark `CP-104`..`CP-110` PASS with observed CI logs; `CP-104D` / `CP-109` real APK test clearly marked pending USER device run)
   - `blueprints/CURRENT_STATE.md` & `blueprints/SESSION_HANDOFF.md`
2. Run final **Recipe A**, **Recipe C**, and `python tools/audit_android_artifact.py --self-test`.
3. Explicit commit (never staging `blueprints/`):
   ```
   git add tools/audit_android_artifact.py tests/perf_stress_harness.gd .github/workflows/headless-ci.yml
   git commit -m "chore(release,perf): 16KB ELF auditor, 600-tick op09 stress benchmark and Gold Master gates (CP-109/110)"
   ```
