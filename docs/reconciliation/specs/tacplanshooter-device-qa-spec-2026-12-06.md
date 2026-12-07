# TacPlanShooter — Device QA Spec (PF-H), 2026-12-06

**Repo:** GhostMan612/TacPlanShooter (public, Godot 4)
**Plan source:** `~/workspace/your_files/tacplanshooter-profiling-audit-2026-12-05.md` §9 PF-H (full text), §3 P-M10 and P-M11; `~/workspace/your_files/tacplanshooter-profiling-delta-2026-12-06.md` §4 (PF-H unchanged by handbook v1.1) and §1 (baseline drift).
**Baseline verified:** remote `main` `3f342ccc51cdfb3972205846783bb971078f8b18` (`3f342cc`, 6 Dec 2026). PF-H file paths are as cited in the audit; the drift re-pointing in the delta report §1a does not touch any PF-H surface file (`export_presets.cfg`, `tools/`, `docs/RELEASE-SIGNING.md`, `blueprints/CHECKPOINTS.md`, `blueprints/SESSION_HANDOFF.md`, `blueprints/CHANGELOG.md` — all untouched by the drift commit except `blueprints/CHANGELOG.md` and `blueprints/SESSION_HANDOFF.md`, which gained entries only).
**Status:** SPEC ONLY. No code, no PR, no merge. Laptop/Moto scope: Glenn (or a local model on his laptop) executes it.
**Godot version:** 4.7.2-stable (editor `C:\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe`; export templates pinned to 4.7.2 in CI and in `export_presets.cfg`'s header comment).
**Package:** `com.tacplan.game`. Godot activity: `com.godot.game.GodotApp` (confirmed by the Session 18 SurfaceFlinger line `SurfaceView[com.tacplan.game/com.godot.game.GodotApp](BLAST)#1602`, `blueprints/CHANGELOG.md`, Session 18 entry).

## 1. What PF-H closes — and what it does not touch

**Closes:**

- **P-M10** — No device QA tooling and no standardized per-release device record. Zero hits repo-wide for `gfxinfo`, `perfetto`, `renderdoc`, `dumpsys`, `framestats`; no ADB/device script in `tools/`; no device or frame-time probe in `tests/`. The only frame numbers in the repo are the Session 18 SurfaceFlinger snapshot (§9 below), which is not a QA record.
- **P-M11** — C10 confirmed: framestats works on the debug preset today; the release path has no preset and no `profileable` flag. `export_presets.cfg` has exactly one preset (`[preset.0]` "Android", debug); there is no `[preset.1]`, no release preset, no `profileable` anywhere, no `AndroidManifest.xml`, no `android/build/` template.
- **D7** — Device QA on the Moto G (Pack 8): first-ever `dumpsys gfxinfo framestats` run, p50/p95/p99 baseline, standardized per-release record.

**Does not touch:**

- **S6 (reconciliation spec) — NOT re-opened, NOT re-verified.** S6 delivered functional device QA: BLU B160V debug-APK install, Session 21 device test, CP-090 listen gate, CP-101/CP-102 ✅ PASSED. PF-H **reuses S6's device-test session shape** — same handsets, same debug APK, same OP-01 flow (M7.5 checklist, §7) — so the new measurement run rides on the existing session instead of inventing a second one. Nothing in S6 is re-tested or re-signed by this spec.
- **PF-G / Pack 8 thermal fallback ladder — OUT OF SCOPE except as consumer.** PF-G consumes the p95/p99 numbers PF-H produces (its stage-1 proxy trigger is sustained GPU/render ms > 13 ms; its thermal tier is 30 FPS + `scaling_3d_scale = 0.75`). This spec produces the numbers; it does not build, trigger, or evaluate any thermal tier. Do not add thermal code, a thermal input, or a `scaling_3d` change to the PF-H PR.
- **PF-A (frame-budget HUD + CSV logger) — DEPENDENCY, not scope.** Two record fields (`draws`, `orphans`) have no device-side source until PF-A lands (§5.4). PF-H does not build PF-A. See §13 for how the first run is recorded if PF-A has not landed yet.
- **PF-B headless soak gate** — separate gate, separate shape (600-tick sim × 2 + 60-frame pump, C7). Do not conflate its numbers with device numbers: PF-B's `[PERF] RESULT PASS median_usec=2789` is a sim-step measurement, not a frame time.

## 2. Files to add / change

| # | File | Action |
|---|---|---|
| 1 | `tools/device_qa.py` (new) | The script. Python 3 stdlib only. Full spec §3. |
| 2 | `docs/device-qa/` (new dir) | The record home. One JSON file per run + `README.md` index. Decision §8. |
| 3 | `docs/device-qa/2026-11-24_blu-b160v_surfaceflinger-baseline.json` (new) | Session 18 transcription (§9). |
| 4 | `docs/device-qa/README.md` (new) | Index table + how to read a record + pointer to the runbook. |
| 5 | `docs/BUILD-IN-ANDROID-STUDIO.md` (change) | Add a `device-qa` runbook section (§7), or a pointer to it. Do not rewrite the install section — reuse it. |
| 6 | `export_presets.cfg` (change) | Add `[preset.1]` release Android preset (§10). Sequencing vs P1: §11. |
| 7 | `tools/build_release.ps1` (change) | Point the Android targets at the new preset name (§10.3). |
| 8 | `blueprints/CHECKPOINTS.md` (change) | Add CP-115 (§12) and amend the CP-110 row. |
| 9 | `blueprints/SESSION_HANDOFF.md` (change) | Update the CP-110 line (§12.3). |

Nothing else. No change to `scripts/`, `scenes/`, `tests/`, `project.godot`, workflows, or `tools/ci_gate.sh`. No CI wiring: device QA runs on Glenn's laptop against physical handsets; it is not a CI step.

## 3. `tools/device_qa.py` — script specification

### 3.1 Shape (mirrors `tools/audit_android_artifact.py`)

`tools/audit_android_artifact.py` (122 lines, verified at main `3f342cc`) is the template: Python 3 stdlib only, `argparse` + small functions that return `int`, a `main() -> int`, `if __name__ == "__main__": sys.exit(main())`, and `AUDIT_ANDROID PASS/FAIL`-style summary lines on stdout. `device_qa.py` follows the same shape:

- Imports: `argparse`, `json`, `re`, `shutil`, `subprocess`, `sys`, `time`, `pathlib.Path`. **Nothing else.** No `adb`-specific library, no third-party package.
- Exit codes: `0` = run captured and record written (even if some fields are `null` with a recorded reason — a partial record is still a record, see §5.4); `1` = no usable framestats captured (failure modes §6), or ADB/device preconditions failed.
- Summary lines on stdout, same idiom as the auditor: `DEVICE_QA PASS …` / `DEVICE_QA FAIL <reason>`, plus the full record JSON printed to stdout at the end so Glenn can paste it back.
- A `--self-test` mode (mirroring `audit_android_artifact.py --self-test`): parses two canned framestats samples (one good, one empty) and asserts the parser returns the right record / the right failure. No device needed. The canned samples live inside the script as string constants.

### 3.2 CLI

```
python tools/device_qa.py --device <serial> --apk <path> --build <debug|release>
    --map op01_glass_house --phase execution [--soak-seconds 240]
    [--out docs/device-qa] [--adb <path>] [--skip-install] [--self-test]
```

| Flag | Default / required | Notes |
|---|---|---|
| `--device` | required unless exactly one device is attached | ADB serial. Moto G `ZT4222BMWN`; BLU `7040016025040287`. Passed to every ADB call as `-s <serial>`. If omitted and `adb devices` shows exactly one device, use it; if zero or more than one, fail with `DEVICE_QA FAIL` naming the ambiguity. |
| `--apk` | `builds/TacPlan-debug.apk` for `--build debug`; `builds/TacPlan-1.0.0-release.apk` for `--build release` | Path on the laptop. Used only when the package is not already installed (or with `--skip-install` never). |
| `--build` | `debug` | `debug` or `release`. Recorded verbatim in the record. Release runs are blocked until §10 lands (profileable); the script must refuse a release run with a clear message if framestats comes back empty — it must not silently record an empty run as a pass. |
| `--map` | `op01_glass_house` | Map id, recorded in `session.map`. Only OP-01 is in scope for the first runs; other maps are a future run each, same shape. |
| `--phase` | `execution` | `execution` or `planning`. Execution is the benchmark phase. A planning-phase run is allowed but must be labelled `planning` and is **not comparable** to execution runs (the planning cap is 30 FPS; a ~33 ms median there is the cap working, not a miss). |
| `--soak-seconds` | `240` | 180–300 (3–5 min sustained gameplay, per Pack 8). Outside that range the script refuses: shorter soaks do not produce a stable percentile, longer ones heat-soak the phone and stop measuring the game. |
| `--out` | `docs/device-qa` | Directory the record JSON is written to, relative to the repo root. |
| `--adb` | auto-detect | `C:\android\sdk\platform-tools\adb.exe` if that path exists (the laptop's documented SDK location, `docs/BUILD-IN-ANDROID-STUDIO.md`), else `adb` from `PATH`. |
| `--skip-install` | off | Skip the install step (package already on the handset). The script still verifies the package is installed. |
| `--self-test` | off | Parser self-test only; no ADB calls. |

### 3.3 Exact command sequence (what the script runs, in order)

All ADB calls go through one helper (`run_adb(args) -> (returncode, stdout, stderr)`) that prepends the resolved adb path and `-s <serial>` when a serial is set. Every step prints its command before running it, so a failed run is diagnosable from the terminal transcript.

```
1.  adb devices
    -> resolve --device (or fail: zero / ambiguous devices).

2.  adb -s <serial> shell pm list packages | findstr com.tacplan.game   (Windows: findstr; POSIX: grep)
    -> if absent and not --skip-install:
       adb -s <serial> install -r <apk>
       (mirrors docs/BUILD-IN-ANDROID-STUDIO.md §3:
        C:\android\sdk\platform-tools\adb.exe install -r "C:\TacPlan Shooter\builds\TacPlan-debug.apk")
    -> if absent and --skip-install: DEVICE_QA FAIL package not installed.

3.  adb -s <serial> shell dumpsys gfxinfo com.tacplan.game reset
    -> MUST run before launch. This clears the accumulated stats so the
       capture window is exactly this soak. If it runs after launch, or
       after the soak, the numbers are not this run's numbers (failure F3).

4.  adb -s <serial> logcat -c
    -> clear the log ring so the boot line (§5.3) is findable afterwards.

5.  adb -s <serial> shell am start -n com.tacplan.game/com.godot.game.GodotApp
    -> launch. Then poll up to 30 s:
       adb -s <serial> shell pidof com.tacplan.game
       until a pid is returned. No pid in 30 s -> DEVICE_QA FAIL app did not start.

6.  Poll logcat up to 30 s for the boot line:
       adb -s <serial> logcat -d -s godot
       grep "[TacPlan] boot OK"  -> renderer (§5.3).
    -> if the line never appears, continue with renderer fallback (§5.3)
       and note it; do not fail the run for this alone.

7.  OPERATOR SOAK (manual — see §7). The script prints the OP-01 flow,
    waits for Enter to start the soak timer, then counts down
    --soak-seconds, sampling RSS at start / middle / end:
       adb -s <serial> shell dumpsys meminfo com.tacplan.game
       (parse TOTAL PSS, §5.2). The game must stay in the foreground in
       EXECUTION for the whole window. If the app leaves the foreground
       (home button, incoming call, screen lock), the run is void —
       restart from step 3.
    NOTE: there is no automated input driver in the repo and this spec
    does not invent one. The soak is Glenn-driven (his hands on the
    handset, M7.5 OP-01 flow); the script times it and captures.
    A future --auto mode using `adb shell input tap/swipe` is OUT OF
    SCOPE — it would need per-device tap coordinates verified on the
    laptop for 720x1604 (Moto G) and 720x1612 (BLU) separately.

8.  Capture (game still running, still in EXECUTION — do NOT quit first):
       adb -s <serial> shell dumpsys gfxinfo com.tacplan.game framestats
       -> save raw output to <out>/raw/<record-stem>_framestats.txt
       -> parse per §5.1.
    If the summary block is absent, fall back once to:
       adb -s <serial> shell dumpsys gfxinfo com.tacplan.game
       -> parse its summary block per §5.1. If that is also empty -> §6.

9.  PF-A telemetry attempt (§5.4; expected to fail until PF-A lands):
    try to pull the newest user:// frame_telemetry CSV and read draws /
    orphans from its last row. On any failure, record nulls with reason.

10. Build the record (§8), write <out>/<date>_<device>_<build>.json,
    print the record JSON to stdout, print DEVICE_QA PASS/FAIL.
```

Do NOT run `dumpsys gfxinfo ... reset` after the soak, and do NOT force-stop the app before capture — either destroys the stats being measured.

### 3.4 Reference skeleton (copy-pasteable; the builder fills in the marked gaps, nothing else)

```python
#!/usr/bin/env python3
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
"""tools/device_qa.py — one ADB device-QA run for TacPlanShooter (PF-H).

Wraps ADB for a single run: reset gfxinfo -> launch -> scripted OP-01
execution soak -> framestats -> parse percentiles + janky % -> append one
JSON record to docs/device-qa/. Python 3 stdlib only.
"""
import argparse
import json
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

PACKAGE = "com.tacplan.game"
ACTIVITY = "com.tacplan.game/com.godot.game.GodotApp"
DEFAULT_SOAK_SECONDS = 240
MIN_SOAK_SECONDS = 180
MAX_SOAK_SECONDS = 300

# Summary-block regexes (see spec §5.1 for the field mapping).
RE_TOTAL = re.compile(r"Total frames rendered:\s*(\d+)")
RE_JANKY = re.compile(r"Janky frames:\s*(\d+)\s*\(([0-9.]+)%\)")
RE_P50 = re.compile(r"50th percentile:\s*(\d+)ms")
RE_P95 = re.compile(r"95th percentile:\s*(\d+)ms")
RE_P99 = re.compile(r"99th percentile:\s*(\d+)ms")
RE_STATS_SINCE = re.compile(r"Stats since:\s*(\d+)ns")
RE_BOOT = re.compile(r"\[TacPlan\] boot OK phase=(\S+) fps_cap=(\d+) renderer=(\S+) ticks_per_sec=(\d+)")
RE_TOTAL_PSS = re.compile(r"TOTAL PSS:\s*(\d+)")
RE_MISSED_VSYNC = re.compile(r"Number Missed Vsync:\s*(\d+)")


def run(cmd, timeout=60):
    """Run one command; return (returncode, stdout, stderr). Never raises."""
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return p.returncode, p.stdout, p.stderr
    except (subprocess.TimeoutExpired, FileNotFoundError) as e:
        return 1, "", str(e)


class Adb:
    def __init__(self, adb_path, serial):
        self.adb = adb_path
        self.serial = serial

    def __call__(self, *args, timeout=60):
        cmd = [self.adb]
        if self.serial:
            cmd += ["-s", self.serial]
        cmd += list(args)
        print(f"$ {' '.join(cmd)}")
        return run(cmd, timeout=timeout)

    def shell(self, *args, timeout=60):
        return self("shell", *args, timeout=timeout)


def resolve_adb(explicit):
    if explicit:
        return explicit
    laptop = r"C:\android\sdk\platform-tools\adb.exe"
    if Path(laptop).exists():
        return laptop
    found = shutil.which("adb")
    return found if found else "adb"


def resolve_serial(adb, explicit):
    rc, out, _ = run([adb, "devices"])
    if rc != 0:
        return None, "adb devices failed"
    serials = [l.split()[0] for l in out.splitlines()[1:] if l.strip() and "device" in l.split()[1:]]
    if explicit:
        return explicit, None
    if len(serials) == 1:
        return serials[0], None
    if not serials:
        return None, "no device attached"
    return None, f"multiple devices attached ({', '.join(serials)}); pass --device"


def parse_framestats(text):
    """Parse the framestats/gfxinfo summary block. Returns (record_fields, error).

    Field mapping (§5.1):
      Total frames rendered -> total_frames (sanity only)
      Janky frames (first, non-legacy line) -> janky_pct (printed %)
      50th / 95th / 99th percentile -> p50_ms / p95_ms / p99_ms (float ms)
    The 'Janky frames (legacy)' line, if present, is IGNORED.
    '50th percentile' may be absent on some Android versions: then p50_ms
    is None with reason recorded (do not silently substitute p90).
    """
    if not text or "Total frames rendered" not in text:
        return None, "empty framestats: no summary block"
    total = RE_TOTAL.search(text)
    janky = RE_JANKY.search(text)  # first match is the non-legacy line
    p50 = RE_P50.search(text)
    p95 = RE_P95.search(text)
    p99 = RE_P99.search(text)
    if not total or not janky or not p95 or not p99:
        return None, "summary block present but incomplete (missing total/janky/p95/p99)"
    fields = {
        "total_frames": int(total.group(1)),
        "janky_pct": float(janky.group(2)),
        "p50_ms": float(p50.group(1)) if p50 else None,
        "p95_ms": float(p95.group(1)),
        "p99_ms": float(p99.group(1)),
    }
    since = RE_STATS_SINCE.search(text)
    if since:
        fields["stats_since_ns"] = int(since.group(1))
    missed = RE_MISSED_VSYNC.search(text)
    if missed:
        fields["missed_vsync"] = int(missed.group(1))
    # Sanity: percentiles must be non-decreasing; janky count <= total.
    if fields["p50_ms"] is not None and not (fields["p50_ms"] <= fields["p95_ms"] <= fields["p99_ms"]):
        return None, "percentiles out of order (p50 > p95 or p95 > p99) — format drift?"
    if int(janky.group(1)) > fields["total_frames"]:
        return None, "janky count exceeds total frames — format drift?"
    return fields, None


def parse_meminfo_pss_mb(text):
    """TOTAL PSS (KiB) -> MiB float. Returns None if not found."""
    m = RE_TOTAL_PSS.search(text)
    if not m:
        return None
    return round(int(m.group(1)) / 1024.0, 1)


def self_test():
    """Parser self-test on canned samples; no ADB calls."""
    good = (
        "Stats since: 17990256398ns\n"
        "Total frames rendered: 1562\n"
        "Janky frames: 361 (23.11%)\n"
        "50th percentile: 6ms\n"
        "90th percentile: 23ms\n"
        "95th percentile: 36ms\n"
        "99th percentile: 101ms\n"
        "Number Missed Vsync: 33\n"
    )
    fields, err = parse_framestats(good)
    assert err is None and fields["p50_ms"] == 6.0 and fields["p95_ms"] == 36.0
    assert fields["p99_ms"] == 101.0 and fields["janky_pct"] == 23.11
    legacy = good.replace("Janky frames: 361 (23.11%)",
                          "Janky frames: 361 (23.11%)\nJanky frames (legacy): 400 (25.61%)")
    fields, err = parse_framestats(legacy)
    assert err is None and fields["janky_pct"] == 23.11, "legacy line must not win"
    fields, err = parse_framestats("")
    assert fields is None and err is not None, "empty input must fail"
    fields, err = parse_framestats("Total frames rendered: 0\n")
    assert fields is None, "zero-frame input must fail"
    print("DEVICE_QA_SELF_TEST PASS")
    return 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--device")
    ap.add_argument("--apk")
    ap.add_argument("--build", choices=["debug", "release"], default="debug")
    ap.add_argument("--map", default="op01_glass_house")
    ap.add_argument("--phase", choices=["execution", "planning"], default="execution")
    ap.add_argument("--soak-seconds", type=int, default=DEFAULT_SOAK_SECONDS)
    ap.add_argument("--out", default="docs/device-qa")
    ap.add_argument("--adb")
    ap.add_argument("--skip-install", action="store_true")
    ap.add_argument("--self-test", action="store_true")
    ns = ap.parse_args()
    if ns.self_test:
        return self_test()
    if not (MIN_SOAK_SECONDS <= ns.soak_seconds <= MAX_SOAK_SECONDS):
        print(f"DEVICE_QA FAIL soak-seconds must be {MIN_SOAK_SECONDS}..{MAX_SOAK_SECONDS}")
        return 1
    # ... steps 1-10 per §3.3: resolve adb/serial, install check, reset,
    # logcat -c, launch + pidof poll, boot-line poll, operator soak with
    # meminfo sampling, framestats capture + parse, PF-A CSV attempt,
    # record build + write + print. Return 0 on record written, 1 on
    # empty framestats / failed preconditions.
    raise NotImplementedError("builder fills in §3.3 steps 1-10 here")


if __name__ == "__main__":
    sys.exit(main())
```

## 4. Command sequence — quick reference (for the runbook, §7)

```
adb devices
adb -s <serial> shell pm list packages | findstr com.tacplan.game
adb -s <serial> install -r builds\TacPlan-debug.apk        (only if not installed)
adb -s <serial> shell dumpsys gfxinfo com.tacplan.game reset
adb -s <serial> logcat -c
adb -s <serial> shell am start -n com.tacplan.game/com.godot.game.GodotApp
adb -s <serial> shell pidof com.tacplan.game
adb -s <serial> logcat -d -s godot                          (find "[TacPlan] boot OK")
... OP-01 execution soak, 3-5 min, game in foreground ...
adb -s <serial> shell dumpsys meminfo com.tacplan.game      (start / mid / end of soak)
adb -s <serial> shell dumpsys gfxinfo com.tacplan.game framestats
```

## 5. Parsing rules

### 5.1 framestats → p50 / p95 / p99 / janky %

Source: the **summary block** at the top of `dumpsys gfxinfo com.tacplan.game framestats` output (the same block plain `dumpsys gfxinfo <pkg>` prints). A real example of the block's shape (from public Android documentation samples, not a TacPlanShooter capture — the first real capture must be eyeballed against this shape, §15.3):

```
Stats since: 17990256398ns
Total frames rendered: 1562
Janky frames: 361 (23.11%)
50th percentile: 6ms
90th percentile: 23ms
95th percentile: 36ms
99th percentile: 101ms
Number Missed Vsync: 33
Number High input latency: 683
Number Slow UI thread: 273
Number Slow bitmap uploads: 8
Number Slow issue draw commands: 18
Number Frame deadline missed: 287
HISTOGRAM: 5ms=670 6ms=128 ...
---PROFILEDATA---
Flags,IntendedVsync,Vsync,OldestInputEvent,NewestInputEvent,HandleInputStart,AnimationStart,PerformTraversalsStart,DrawStart,SyncQueued,SyncStart,IssueDrawCommandsStart,SwapBuffers,FrameCompleted,DequeueBufferDuration,QueueBufferDuration,
...
```

Field mapping (exact — the parser in §3.4 implements this):

| framestats line | Record field | Rule |
|---|---|---|
| `Total frames rendered: N` | `total_frames` (extra, sanity only) | Must be > 0. Sanity floor: expect ≥ `soak_seconds × fps_cap × 0.5` frames (e.g. ≥ 7,200 for a 240 s execution soak at 60 FPS). Below that, the stats window does not cover the soak — see F3. |
| `Janky frames: M (X%)` | `janky_pct` = X (float) | Take the **first** match — the non-legacy line. Newer Android also prints `Janky frames (legacy): M (X%)` on the next line; **ignore it**. Cross-check: `M ≤ total_frames`, and `X ≈ M / total × 100` (within rounding). |
| `50th percentile: Nms` | `p50_ms` = N (float) | May be **absent** on some Android versions (the Chromium gfxinfo parser treats it as optional). If absent: `p50_ms = null`, reason in `notes`. Do NOT substitute the 90th percentile. |
| `95th percentile: Nms` | `p95_ms` = N (float) | Required. Missing → parse failure (§6). |
| `99th percentile: Nms` | `p99_ms` = N (float) | Required. Missing → parse failure (§6). |
| `90th percentile: Nms` | — (not a record field) | Read and ignore; useful only as a cross-check (`p50 ≤ p90 ≤ p95 ≤ p99`). |
| `Stats since: Nns` | `stats_since_ns` (extra) | Record it. It must predate the soak start; it cannot be checked precisely from the script, so the operator confirms the reset ran before launch (§3.3 step 3). |
| `Number Missed Vsync: N` | `missed_vsync` (extra) | Record it when present. |
| `HISTOGRAM:` + `---PROFILEDATA---` rows | — (fallback only) | **Do not parse by default.** Fallback only if the summary block is missing but per-frame rows exist: per-frame duration = `FrameCompleted − IntendedVsync` (both ns, same row), janky if duration > refresh interval (16.67 ms at 60 Hz; use the run's refresh rate), percentiles computed over the row set. Any value derived this way must say so in `notes` (`derived_from: profiledata`). **Unverified on the Moto G's Android 16 layout — confirm against the first real capture before trusting it (§15.3).** |

Validation after parse (script enforces, §3.4): `p50 ≤ p95 ≤ p99` (when p50 present); janky count ≤ total; all percentiles ≥ 0. Any violation → `DEVICE_QA FAIL` with the raw output saved for inspection — a format drift, not a game result. Never "fix" a violating parse by hand-editing the numbers.

Interpretation (for the record's reader, not a pass/fail gate — PF-H sets **no** pass/fail threshold; the record is the measurement CP-110 consumes):
- Execution phase, 60 FPS cap → a frame budget of 16.67 ms. `p50 ≤ 16.67 ms` means the typical frame is on budget; `p95`/`p99` show the excursion tail PF-G's thermal proxy watches (sustained > 13 ms).
- Planning phase, 30 FPS cap → a frame budget of 33.33 ms. A ~33 ms median there is the cap working, not a miss. Never compare a planning run against the 16.67 ms budget.

### 5.2 meminfo → peak_rss_mb

`dumpsys meminfo com.tacplan.game` prints a `TOTAL PSS:` line in KiB. Sample it three times per run (soak start, middle, end). `peak_rss_mb` = max of the three samples, KiB ÷ 1024, one decimal. Record the method in `notes` the first time (`peak_rss_mb = max sampled TOTAL PSS; not a kernel peak`). "Peak" here means max-sampled-during-soak, not a high-water mark from the OS — say so in the record, because the two are different quantities and the next reader will otherwise misread it. There is no device-RSS budget in PF-H; do NOT apply PF-B's headless `MEMORY_STATIC < 220 MB` cap here — that is a different quantity (Godot static memory in a headless sim) on a different gate.

### 5.3 logcat boot line → renderer

`planning_root.gd:107–112` prints once at boot: `"[TacPlan] boot OK phase=%s fps_cap=%d renderer=%s ticks_per_sec=%d"` (verified at main `3f342cc`). Capture it with `adb logcat -d -s godot` after launch and take the `renderer=` value (expected `gl_compatibility`, matching `project.godot` `renderer/rendering_method(.mobile) = "gl_compatibility"`). If the line is not found (log rotated, boot predates the `logcat -c`): fall back to the `project.godot` value `gl_compatibility` and record `renderer_source: project.godot (logcat boot line not captured)` in `notes`. The renderer field itself must never be left null — one of the two sources always answers.

### 5.4 PF-A CSV → draws / orphans (dependency — read this before the first run)

`draws` is `Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME` and `orphans` is `Performance.OBJECT_ORPHAN_NODE_COUNT`. Neither is observable from ADB: `dumpsys gfxinfo` reports no draw-call count and no orphan count. Their only source is PF-A's in-game telemetry (`scripts/debug/frame_telemetry.gd` + CSV logger to `user://frame_telemetry_<scene>_<timestamp>.csv`, one row per second). The script's step 9 therefore attempts, on a **debug** build only:

```
adb -s <serial> exec-out run-as com.tacplan.game ls files/
  -> pick the newest frame_telemetry_*.csv
adb -s <serial> exec-out run-as com.tacplan.game cat files/<that file>
  -> take the last row's draws + orphans columns
```

**Unverified — confirm on the laptop (§15.2):** whether `run-as` works against the debug APK on these handsets, and the exact `user://` → on-device path (expected `files/` under the app data dir). If the pull fails for any reason — including the normal case that **PF-A has not landed yet** — record `draws: null, orphans: null` and put the reason in `notes` (`draws/orphans unavailable — PF-A telemetry not present in this build`). A run with null draws/orphans is a **partial record**, not a failed run: the framestats numbers are still valid and still get recorded. But PF-H's acceptance criterion "every field filled" (§13) is **not met** until PF-A lands and a run fills them. Do not fill draws/orphans from any other source (no guessing from the headless harness — its draw count reads 0 under the dummy renderer by construction, P-M1/PF-B).

### 5.5 godot_version / build / device_model / session

- `godot_version`: the exact editor string used for the export (`4.7.2-stable` — verify with `C:\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe --version` at export time; record what it prints, not what this spec says).
- `build`: `debug` or `release`, from `--build`. The debug preset works today; the release path needs §10.
- `device_model`: `Moto G 2025` or `BLU B160V` (from `--device` serial; the script maps `ZT4222BMWN` → `Moto G 2025`, `7040016025040287` → `BLU B160V`; an unknown serial fails with `DEVICE_QA FAIL unknown serial` rather than guessing a model).
- `session`: `{ "map": "op01_glass_house", "phase": "execution", "duration_s": 240 }`. `duration_s` is the soak seconds actually run.

## 6. Failure modes — including empty framestats

Empty framestats output is the failure this plan is built around (P-M11/C10). The script must distinguish the causes; Glenn must not have to guess which one happened.

| # | Symptom | Meaning | Action |
|---|---|---|---|
| F1 | `framestats` returns no window section for `com.tacplan.game`, or `Total frames rendered` is absent, on a **release** build | The build is not debuggable and not profileable. `dumpsys gfxinfo` returns no frame stats for a non-debuggable, non-profileable app. This is the P-M11 release gap, live. | Do not re-run hoping for different output. Fix §10 (release preset + `android:profileable`), rebuild, re-run. Record the attempt as a failed run in `notes` of the next successful record — do not write a record with null percentiles and call it a baseline. |
| F2 | `pidof com.tacplan.game` returns nothing at capture time, or the app is at the launcher | The app crashed, was force-stopped, or was backgrounded mid-soak. Stats are lost with the process. | Check `adb logcat -d -s godot` for the crash, fix or note it, and re-run from §3.3 step 3 (fresh reset). Never capture after a relaunch without a fresh reset. |
| F3 | `total_frames` far below `soak_seconds × fps_cap × 0.5` (e.g. < 7,200 for a 240 s execution soak) | The stats window does not cover the soak — the reset ran after launch, the app was restarted mid-soak, or the game spent the soak off-screen / paused. | Void the run. Re-run from step 3. If it recurs, check whether the game was actually in EXECUTION (not sitting on the title screen — the title screen still renders, but at a different load and phase). |
| F4 | Output shows a different window (e.g. the launcher) or a different package | Wrong package name in the command, or the game never came to the foreground. | Verify `com.tacplan.game` is the installed package (`pm list packages`) and that `am start` targeted `com.godot.game.GodotApp`. |
| F5 | Summary block present but a percentile line is missing or renamed (format drift — most likely on the Moto G, Android 16) | Android changed the `gfxinfo` summary format. The parser refuses rather than misreading. | Save the raw output (`raw/<stem>_framestats.txt` — the script always saves it), fall back to the PROFILEDATA computation (§5.1) only if the rows are present, mark `derived_from: profiledata` in `notes`, and report the drift back so the parser (§3.4 regexes) is updated. Do not hand-edit the record to match the old format. |
| F6 | `meminfo` fails or `run-as` is denied | RSS and/or draws/orphans unavailable for this run. | Record those fields `null` with the reason in `notes` (§5.2/§5.4). The framestats numbers still stand. This is a partial record, not a failed run. |

General rule: **the script never writes a record from output it cannot parse, and never fills a field from a different run.** A failed capture is `DEVICE_QA FAIL` + the raw output saved + a re-run, not a patched-up record.

## 7. Runbook — Glenn-side steps

Preconditions (laptop): Godot 4.7.2 export templates installed; Android SDK platform-tools at `C:\android\sdk\platform-tools` (`adb.exe`); the debug APK built from the branch under test (`builds\TacPlan-debug.apk` — Route A export per `docs/BUILD-IN-ANDROID-STUDIO.md`; the APK stays untracked, `RULES.md` §1.2). Handset: USB debugging on, screen unlocked, RSA prompt accepted, `adb devices` shows the serial. Battery: plugged in or > 20%, and note plugged/unplugged + battery-saver state in the run's `notes` — `PowerGovernor` tiers depend on them, so two runs with different power states are not directly comparable.

1. Connect the handset (Moto G `ZT4222BMWN` first — primary target). Confirm `adb devices` shows it.
2. Install if needed: `adb -s <serial> install -r builds\TacPlan-debug.apk` (or let the script do it — it checks first).
3. Run the script from the repo root:
   ```
   python tools/device_qa.py --device <serial> --build debug --map op01_glass_house --phase execution --soak-seconds 240
   ```
4. When the script says the game is launched, drive the M7.5 OP-01 flow on the handset: Splash → Title → Campaign (or Quick Operation) → **OP-01: Glass House** → Planning (draw a route, set go-codes) → tap **Execute**. This is the S6 session shape — the same flow CP-101/CP-102 already verified, now with measurement attached.
5. When the script prompts, press Enter to start the 240 s soak timer. Sustain execution for the full window: move squads, trigger breaches, let combat and fog reveal happen — the soak must exercise the 3D view, not sit idle on a static frame. Keep the game in the foreground; do not lock the screen, take a call, or press Home.
6. At the timer's end the script captures framestats and meminfo automatically. Leave the game running until it prints `DEVICE_QA PASS`.
7. The script writes `docs/device-qa/<date>_<device>_debug.json` and prints the record JSON. **Paste the JSON back** (chat or PR) — that paste-back is the deliverable of the run; the file on the laptop is not visible to the repo until it is committed via a PR.
8. Repeat on the BLU B160V (`7040016025040287`) with the same command and the same soak, so the two handsets are comparable. Same map, same phase, same duration — the only variables are the handset and the build.
9. If the script prints `DEVICE_QA FAIL`, read the reason (§6), fix that cause, and re-run from the reset — do not paste a failed run's numbers as a record.

## 8. Record format and where it lives

### 8.1 Decision: `docs/device-qa/`, one JSON file per run

PF-H offered two homes: `docs/device-qa/` or `blueprints/DEVICE-QA-RECORDS.md`. **This spec picks `docs/device-qa/`.** Reasons:

- One JSON file per run is append-only and machine-readable; a single growing Markdown file creates a merge conflict on every second run and cannot be parsed by the next tool that needs the numbers (PF-G's thermal work, the next audit).
- `docs/` is where the shipped, per-release records already live (`docs/RELEASE-SIGNING.md`, `docs/BUILD-IN-ANDROID-STUDIO.md`); `blueprints/` is the planning layer (work orders, checkpoints, handoff). A measurement record belongs with the shipped docs, not the planning docs.
- The historical habit continues without duplication: `blueprints/CHANGELOG.md` Session entries get a **one-line pointer** to the record file (`docs/device-qa/<file>.json`), not a second copy of the numbers.

Naming: `<YYYY-MM-DD>_<device>_<build>.json` — e.g. `2026-12-06_moto-g-2025_debug.json`, `2026-12-06_blu-b160v_debug.json`. Device slugs: `moto-g-2025`, `blu-b160v`. Raw captures alongside: `raw/<stem>_framestats.txt` (the script always saves the raw output that the record was parsed from — the record is auditable back to its source).

`docs/device-qa/README.md` carries an index table (date, device, build, map, phase, p50/p95/p99, janky %, link to the JSON) plus the one-paragraph "how to read a record" note (§5 interpretation + the SurfaceFlinger warning from §9).

### 8.2 Record schema (Pack 9 format, PF-H)

Required fields — all twelve, in this order, plus the metadata keys below. Types are strict; a missing key is a malformed record, a `null` is allowed only for `p50_ms`, `draws`, `orphans` and only with the reason in `notes`.

```json
{
  "device_model": "Moto G 2025",
  "renderer": "gl_compatibility",
  "p50_ms": 6.0,
  "p95_ms": 36.0,
  "p99_ms": 101.0,
  "janky_pct": 23.11,
  "draws": null,
  "peak_rss_mb": 412.5,
  "orphans": null,
  "build": "debug",
  "godot_version": "4.7.2-stable",
  "session": { "map": "op01_glass_house", "phase": "execution", "duration_s": 240 },
  "recorded_at": "2026-12-06",
  "source": "framestats",
  "device_serial": "ZT4222BMWN",
  "total_frames": 14208,
  "missed_vsync": 41,
  "notes": "draws/orphans unavailable — PF-A telemetry not present in this build."
}
```

Notes on the schema:

- The numbers in the example above are **illustrative only** (taken from the public Android sample block in §5.1 to show the shape) — they are not TacPlanShooter measurements. No record may present example numbers as measured.
- `p50_ms` / `p95_ms` / `p99_ms`: float milliseconds from the framestats summary block (§5.1). `p50_ms` may be `null` only if the line is absent on that Android version.
- `janky_pct`: float percent from the non-legacy `Janky frames` line (§5.1).
- `draws`: int, from PF-A telemetry only (§5.4). `null` until PF-A lands.
- `peak_rss_mb`: float, max sampled TOTAL PSS (§5.2).
- `orphans`: int, from PF-A telemetry only (§5.4). `null` until PF-A lands.
- `build`: `debug` or `release`.
- `godot_version`: exact editor string at export time (§5.5).
- `session`: object, always all three keys.
- `source`: `framestats` for real runs; `surfaceflinger-snapshot` for the §9 historical baseline only. Any other value is an error.
- `notes`: free text — power state (plugged/unplugged, battery saver), `renderer_source` fallback, `derived_from: profiledata`, partial-record reasons. If empty, use `""` — do not omit the key.

## 9. Historical baseline — Session 18 BLU snapshot, transcribed (NOT a QA record)

Transcribe the Session 18 numbers into the new format as the historical baseline, so the only frame numbers the repo has are preserved in the new home and are never mistaken for a framestats run. File: `docs/device-qa/2026-11-24_blu-b160v_surfaceflinger-baseline.json`.

Values verbatim from `blueprints/CHANGELOG.md`, Session 18 entry (2026-11-24) — the audit cited this as `CHANGELOG.md:162` at baseline `6738487`; the file has drifted since, so the citation is by session name, not line number:

```
refresh_ms=16.67, samples=126, avg_ms=33.13, median_ms=33.67,
p95_ms=50.52, min_ms=16.60, max_ms=50.74
```

Context from the same entry: BLU B160V (`7040016025040287`, Android 14 API 34, `arm64-v8a`, GPU `PowerVR Rogue GE8300`, `720x1612` portrait), SurfaceFlinger line `SurfaceView[com.tacplan.game/com.godot.game.GodotApp](BLAST)#1602`, device logcat clean (`0` `godot:W`/`godot:E`/`AndroidRuntime:E` errors). Same numbers also appear in `blueprints/CHECKPOINTS.md` (CP-061) and `blueprints/CHECKLIST.md:68`.

Transcribed record:

```json
{
  "device_model": "BLU B160V",
  "renderer": "gl_compatibility",
  "p50_ms": null,
  "p95_ms": 50.52,
  "p99_ms": null,
  "janky_pct": null,
  "draws": null,
  "peak_rss_mb": null,
  "orphans": null,
  "build": "debug",
  "godot_version": "4.0.4",
  "session": { "map": "op01_glass_house", "phase": "unknown", "duration_s": null },
  "recorded_at": "2026-11-24",
  "source": "surfaceflinger-snapshot, phase unknown",
  "device_serial": "7040016025040287",
  "total_frames": 126,
  "notes": "Historical baseline only — SurfaceFlinger presentation intervals, NOT a framestats run. avg_ms=33.13, median_ms=33.67, min_ms=16.60, max_ms=50.74, refresh_ms=16.67. No janky %, no p50/p99, no draws/RSS/orphans/renderer measurement; phase unrecorded. Median 33.67 ms is consistent with the 30 FPS planning cap, so it does not establish whether execution missed budget. p95 50.52 ms shows excursions but without phase/scene context the numbers are not actionable and not comparable across releases. godot_version 4.0.4 is the version recorded for that session's build (CP-100 passed on Godot 4.0.4); confirm against the Session 18 entry when transcribing."
}
```

Why this is **not** a QA record (state this in the file's `notes` and in `docs/device-qa/README.md`, verbatim in substance):

1. It is SurfaceFlinger presentation intervals, not `dumpsys gfxinfo framestats` — a different instrument measuring a different quantity (presentation cadence vs per-frame render time).
2. No janky-frame %, no p50, no p99, no draw calls, no peak RSS, no orphans, no measured renderer field.
3. Phase not recorded — median 33.67 ms is consistent with the 30 FPS *planning* cap, so the median does not even establish whether execution missed budget.
4. Single snapshot, single device, single session (n=126, Session 18, 2026-11-24); no Moto G numbers exist at all despite Moto G being the primary target.
5. No format, no owner, no cadence existed when it was taken — Pack 9's standardized record exists nowhere in `docs/` or `blueprints/` before this spec.

The `source` value `surfaceflinger-snapshot, phase unknown` is the marker. Any consumer that reads a record must treat `source != "framestats"` as "not comparable to framestats runs" — the BLU re-run with framestats (§13) is what makes the two handsets comparable, not this transcription.

## 10. Release preset + `android:profileable` (P-M11, second half)

The debug path works today and is unblocked. The release path is two changes, not one — a preset to attach the flag to, and the flag itself. Until both exist, framestats on a release build comes back empty (F1).

### 10.1 Add `[preset.1]` to `export_presets.cfg`

Current state (verified at main `3f342cc`): the file is 43 lines, exactly one preset, `[preset.0]` "Android", debug, `export_path="builds/TacPlan-debug.apk"`, `arm64-v8a=true` only, `package/unique_name="com.tacplan.game"`, `package/signed=true`, debug keystore fields blank by design (header comment), `keystore/debug_password` and `keystore/release_password` redacted in the API read. Append a second preset mirroring preset.0, with the release differences:

```ini
[preset.1]

name="Android Release"
platform="Android"
runnable=true
custom_features=""
export_filter="all_resources"
include_filter="data/maps/*.json"
exclude_filter="tests/*, tools/*, blueprints/*, docs/*"
export_path="builds/TacPlan-release.apk"
encryption_include_filters=""
encryption_exclude_filters=""
encrypt_pck=false
encrypt_directory=false

[preset.1.options]

gradle_build/use_gradle_build=false
architectures/armeabi-v7a=false
architectures/arm64-v8a=true
architectures/x86=false
architectures/x86_64=false
keystore/debug=""
keystore/debug_user=""
keystore/debug_password=""
keystore/release=""
keystore/release_user=""
keystore/release_password=""
package/unique_name="com.tacplan.game"
package/signed=true
permissions/internet=true
permissions/access_network_state=true
```

Rules for this block (do not improvise beyond them):

- **Release keystore fields stay blank in the file**, per the `docs/RELEASE-SIGNING.md` convention: credentials are never committed; the release keystore is USER-owned outside the repo and supplied via `TPS_KEYSTORE_PATH`, `TPS_KEYSTORE_USER`, `TPS_KEYSTORE_PASS`, `TPS_KEY_PASS` env vars (see `tools/build_release.ps1`, `SigningVars`). Never commit a real keystore or key material — `*.keystore` and `export_credentials.cfg` are gitignored.
- `export_path` is `builds/TacPlan-release.apk` (the preset-level output). The signed `.aab` for the store continues to come from `tools/build_release.ps1` (§10.3), which names its own output path.
- `architectures` mirror preset.0 (`arm64-v8a` only) — the release audit (CP-110) certified arm64 only; do not widen the arch set in this PR.
- `package/signed=true` matches preset.0. Signing itself is the env-var flow, not a preset flag.
- Do NOT add a Windows preset in this PR (§11 — that is P1's preset).

### 10.2 `android:profileable` — VERIFICATION STEP, do not guess

`profileable` returns **zero hits** repo-wide, and there is no `AndroidManifest.xml` and no `android/build/` template directory in the repo to put the flag in. The exact mechanism for Godot 4.7.2 must be **verified against the Godot 4.7.2 export documentation at build time**. Candidate mechanisms to check, in order (candidates only — none is asserted here):

1. A preset option in `export_presets.cfg` (check whether 4.7.2 exposes one for the Android preset).
2. A custom Android build template (`android/build/` in the repo, `gradle_build/use_gradle_build=true`) with `android:profileable="true"` in the generated `AndroidManifest.xml`.

Whichever mechanism the docs confirm, the PR implements exactly that and nothing else, and records the doc citation (URL + section) in the PR description. If neither mechanism is available in 4.7.2, the PR documents that as the still-open blocker with the exact doc citation, and the release path stays debug-only for profiling — it does not ship a guessed manifest edit.

Acceptance test for this half (not a guess, a measurement): build the release APK from preset.1, install it, run the §3.3 sequence against it (`--build release`), and confirm `framestats` returns a non-empty summary block with `Total frames rendered > 0`. If it comes back empty, the gap is documented as still open with the exact blocker (F1), not papered over.

### 10.3 `tools/build_release.ps1` must point at the new preset

Verified at main `3f342cc`: `build_release.ps1` calls `Build "Android"` with `--export-release` for both Android targets (`builds\TacPlan-1.0.0-release.aab` and `builds\TacPlan-1.0.0-release.apk`) — i.e. today the "release" build is preset.0 ("Android") exported in release mode. Adding preset.1 without updating this script leaves the new preset unused by the release flow. The PF-H PR therefore changes the two Android `Build` calls to `Build "Android Release"` (the preset.1 name from §10.1) and verifies by running `tools/build_release.ps1 -Target android-apk` on the branch (signing env vars set per `docs/RELEASE-SIGNING.md`). Do not change the Windows `Build "Windows Desktop"` call — that preset does not exist yet and is P1's (§11).

## 11. `export_presets.cfg` sequencing vs packaging track P1

P1 (packaging track) also appends a preset to this file: **Windows Desktop**. The two must land as `[preset.1]` and `[preset.2]` without colliding, and the file must never have two presets with the same index or the same name. Rules:

- **Do not open a second PR against `export_presets.cfg` while P1 is in flight.** One PR touches this file at a time; the second rebases onto the first.
- **Status at spec time (6 Dec 2026, main `3f342cc`): P1 is NOT in flight.** The only open PRs are #25 (profiling handbook v1.1, not draft) and #26 (closeout decisions, draft); no open PR touches `export_presets.cfg`. Evidence that P1 is real and pending: `tools/build_release.ps1` already calls preset `"Windows Desktop"` (§10.3), which does not exist in the file — the Windows target cannot run until P1 lands.
- **Recommended order: release Android (PF-H) first, Windows Desktop (P1) second.** Reason: device QA is the nearer need — PF-H's acceptance criteria (§13) require a release build with framestats working, and the release preset is on that critical path; the Windows preset has no device-QA dependency and its consumer (`build_release.ps1 -Target windows`) is not blocking a measurement. Under this order PF-H takes `[preset.1]` and P1 takes `[preset.2]`.
- **Glenn decides if he disagrees.** The order is a recommendation with a stated reason, not his decision. If Glenn wants P1 first, P1 takes `[preset.1]` and PF-H rebases to `[preset.2]` — the preset *name* (`"Android Release"`) is what `build_release.ps1` and the script key on, not the index, so a renumber costs one edit in each file. Record his call in the PR description of whichever lands second.

## 12. Checkpoints — CP-115 and CP-110

### 12.1 New entry: CP-115 (first PF-H run)

Add to `blueprints/CHECKPOINTS.md`, next free number. **CP-115 is the next free number at main `3f342cc`** (verified: no CP-115 or higher exists in the table) — **confirm it is still free on the laptop before writing the edit**; if a later checkpoint took the number first, use the next free one and say so in the PR. Text:

| CP-115 | PF-H first device-QA run | `tools/device_qa.py` end-to-end against the debug preset on at least one handset; one record in `docs/device-qa/` in the standardized format with every field filled (no null renderer/RSS/orphans); first Moto G framestats run recorded; BLU re-run with framestats; release preset + profileable verified on a release build or documented as still open with the exact blocker | `tools/device_qa.py` + `docs/device-qa/` | ⏳ OPEN |

### 12.2 CP-110 amendment — executed-by-PF-H, not a free-standing USER gate

CP-110's row (verified at main `3f342cc`) reads ✅ PASSED 2026-11-30 for the **headless half** — `AUDIT_ANDROID PASS`, `PT_LOAD = 0x4000`, `[PERF] RESULT PASS failures=0 median_usec=2789` (OP-09 sim-step, ≤ 8000 µs) — and ends: *"Device 60 Hz timing remains a USER observation gate."* That sentence is the part PF-H closes. Amend the row: replace that sentence with *"Device 60 Hz timing executed by PF-H (CP-115); see docs/device-qa/."* The ✅ PASSED for the headless half stands; the device half is no longer a free-standing USER gate but a PF-H execution with a record file as its evidence. When the Moto G execution run lands and shows the device numbers, the device half closes by pointing at the record — it does not need a second checkpoint.

### 12.3 `blueprints/SESSION_HANDOFF.md` update

`SESSION_HANDOFF.md:33` (verified at main `3f342cc`) lists as an immediate next action: *"CP-110 device 60 Hz benchmark once a 16 KB-aligned Godot template exists."* Two things have changed since that line was written: the 16 KB template now exists (Godot 4.7.2, CP-110 headless ✅ PASSED on it), and PF-H is the tooling that runs the benchmark. Update the line to: *"CP-110 device 60 Hz benchmark — executed by PF-H (`tools/device_qa.py`, records in `docs/device-qa/`); see CP-115."* Do not delete the line — the benchmark is still outstanding until the first run lands.

## 13. Acceptance criteria (PF-H, verbatim from the audit, plus the PF-A note)

From the Dec 5 audit §9 PF-H, reproduced exactly:

1. Script runs end-to-end against the debug preset on at least one handset and produces a record in the standardized format with every field filled (no `null` renderer/RSS/orphans).
2. The Session 18 BLU numbers are transcribed into the new format as the historical baseline, marked `source: surfaceflinger-snapshot, phase unknown` so they are never mistaken for a framestats run.
3. First Moto G framestats run recorded (closes the "no Moto G p50/p95/p99" gap).
4. BLU re-run with framestats so the two handsets are comparable.
5. Release preset + `profileable` verified: framestats returns non-empty data on a release build (or the gap is documented as still open with the exact blocker).

**PF-A dependency note (not in the audit text, added by this spec because it decides criterion 1):** criteria 1's "every field filled" for `draws` and `orphans` depends on PF-A's telemetry existing in the build under test (§5.4). If the first PF-H run happens before PF-A lands, the run is recorded as a **partial record** (`draws`/`orphans` null with reason) and criterion 1 is marked not-yet-met — the framestats numbers are still valid, still recorded, and still close criterion 3 — but the "every field filled" half waits for a PF-A build. Do not hold the first Moto G run hostage to PF-A; do not claim criterion 1 is met while two fields are null.

## 14. Out of scope / consumers

- **PF-G (thermal leg)** consumes p95/p99: its stage-1 proxy trigger is sustained GPU/render ms > 13 ms; its thermal tier is 30 FPS + `vfx_scale` 0.35 + `scaling_3d_scale` 0.75. PF-H hands it numbers; it does not evaluate whether the thermal tier should have engaged on a run. If a run's `notes` mention the phone feeling hot, that is an observation for PF-G's Glenn-side verification, not a PF-H verdict.
- **No thresholds, no verdicts.** PF-H sets no pass/fail line for p50/p95/p99/janky %. The record is the measurement; the benchmark verdict (CP-110's device half) is read off the record by Glenn, not computed by the script.
- **No Perfetto, no RenderDoc.** PF-H specifies `dumpsys gfxinfo framestats` only. Perfetto tracing is a future instrument, not this PR.
- **No CI.** Device QA is laptop + handset work. Nothing in this spec runs in `.github/workflows/`.

## 15. Unverified items — the laptop must confirm

Everything in this section is a fact this spec could **not** verify from the remote. Do not guess any of them; confirm each on the laptop and record the answer in the PR description or the record's `notes`.

1. **15.1 — `android:profileable` mechanism for Godot 4.7.2.** Verify against the Godot 4.7.2 export documentation at build time (§10.2). Candidates are listed there; none is asserted. The PR must cite the doc section it followed.
2. **15.2 — PF-A CSV pull path.** Whether `adb exec-out run-as com.tacplan.game` works against the debug APK on the Moto G (Android 16) and BLU (Android 14), and the exact `user://` → on-device path for `frame_telemetry_*.csv`. (Depends on PF-A landing first; until then §5.4's step 9 is expected to fail and the fields stay null.)
3. **15.3 — Moto G Android 16 framestats format.** Whether the summary block on Android 16 still prints `50th percentile` and the `Janky frames (legacy)` line, and whether the PROFILEDATA column layout matches §5.1. Eyeball the first real Moto G capture against §5.1 before trusting the parser; report any drift back so the §3.4 regexes are updated.
4. **15.4 — CP-115 still free.** Verified free at main `3f342cc`; re-check `blueprints/CHECKPOINTS.md` on the laptop before writing the edit (§12.1).
5. **15.5 — Session 18 line citation.** The audit cited `blueprints/CHANGELOG.md:162` at baseline `6738487`; the file has drifted since. This spec cites the Session 18 entry by name. If a line number is needed, re-read the file on the laptop.
6. **15.6 — `godot_version` string.** Record exactly what `C:\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe --version` prints at export time (§5.5); `4.7.2-stable` here is the documented version, not a measured one.
7. **15.7 — Release-preset export path.** `builds/TacPlan-release.apk` (§10.1) is the preset-level output; confirm at build time that `--export-release "Android Release"` accepts it and that `tools/build_release.ps1`'s `Build "Android Release"` calls (§10.3) produce the `.aab`/`.apk` at the paths the script names.

## 16. Sources consulted for this spec (all read-only, remote)

- Dec 5 profiling audit §9 PF-H, §3 P-M10/P-M11, §7 C10, §10 S6 overlap note; Dec 6 delta §1 (drift re-pointing), §4 (PF-H unchanged).
- `export_presets.cfg` at main `3f342cc` (43 lines, single `[preset.0]`); `tools/build_release.ps1` (`Build "Android"`, `SigningVars`, `TPS_KEYSTORE_*`); `docs/RELEASE-SIGNING.md` (keystore convention); `docs/BUILD-IN-ANDROID-STUDIO.md` §3 (install command, SDK path `C:\android\sdk\platform-tools\adb.exe`, `adb logcat -s godot`).
- `tools/audit_android_artifact.py` at main `3f342cc` (122 lines — script shape template).
- `blueprints/CHANGELOG.md` Session 18 entry (BLU numbers verbatim); `blueprints/CHECKPOINTS.md` CP-061, CP-074, CP-075, CP-101, CP-102, CP-110 rows; `blueprints/SESSION_HANDOFF.md:24,33` (CP-110 status); `blueprints/M7-INTEGRATION-AND-DEVICE-QA.md` M7.5 checklist (OP-01 flow).
- `scripts/planning/planning_root.gd:107–112` (boot line); `project.godot` renderer settings (via audit P-M11/C1 verification).
- Android `dumpsys gfxinfo framestats` summary-block format (public documentation samples; field mapping §5.1 — first real handset capture is the verification, §15.3).
- Verified absent at main `3f342cc`: `tools/device_qa.py`, `docs/device-qa/`, any `[preset.1]`, any `profileable` hit, any `AndroidManifest.xml` / `android/build/` template, any open PR touching `export_presets.cfg`, any CP-115+ checkpoint.
