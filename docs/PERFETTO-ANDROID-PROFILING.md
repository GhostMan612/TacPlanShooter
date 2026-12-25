# Android Perfetto Profiling Runbook (Godot 4.8-stable)

This guide documents how to capture and inspect hardware CPU, GPU, frame-pacing, and thermal traces for **TacPlan Shooter** on Android devices (`BLU B160V` MediaTek Helio G36 @ 60 Hz and `Moto G 2025` @ 60/120 Hz) using Godot `4.8-stable`'s native Perfetto export templates and `adb shell perfetto`.

---

## 1. Prerequisites

- **Godot `4.8-stable`** with `4.8.stable` Android export templates installed in:
  - Windows: `%APPDATA%\Godot\export_templates\4.8.stable\`
  - Verify `android_debug.perfetto.apk` (and `android_release.perfetto.apk`) are present alongside `android_debug.apk`.
- **Android Platform Tools (`adb`)** with USB debugging enabled on the target handset.
- **Target APK** exported with `export_presets.cfg` using the Perfetto debug template (or custom template path pointed at `android_debug.perfetto.apk`) so Godot emits native Perfetto track events (`SceneTree`, `_physics_process`, `RenderingServer`, `GLES3` compatibility pass, and GDExtension native calls).

Verify device visibility first:

```powershell
adb devices -l
```

---

## 2. Exporting & Installing a Perfetto-Instrumented Debug Build

In the Godot `4.8-stable` Android export preset (temporary profiling override — do **not** commit local paths to `export_presets.cfg`):

1. Set **Custom Template -> Debug** to `%APPDATA%\Godot\export_templates\4.8.stable\android_debug.perfetto.apk`.
2. Export the debug APK to `builds/TacPlan-perfetto-debug.apk` (gitignored under `builds/`).
3. Install over USB:

```powershell
adb install -r builds/TacPlan-perfetto-debug.apk
```

---

## 3. Capturing a 30-Second 60 Hz Frame & Sim Trace

Launch TacPlan Shooter, load `OP-09 Signal Tower` (`op09_signal_tower.json`, 40x28x3, highest entity/prop density), enter **2.5D** mode (`WorldView3D`), stamp a breach, and start Execution before triggering the trace below.

Run on the host (PowerShell):

```powershell
$cfg = @"
buffers: {
    size_kb: 65536
    fill_policy: RING_BUFFER
}
data_sources: {
    config {
        name: "linux.ftrace"
        ftrace_config {
            atrace_categories: "gfx"
            atrace_categories: "view"
            atrace_categories: "sched"
            atrace_categories: "freq"
            atrace_categories: "idle"
            atrace_apps: "com.tacplan.shooter"
        }
    }
}
data_sources: {
    config {
        name: "track_event"
    }
}
duration_ms: 30000
"@

$cfg | adb shell "cat > /data/local/tmp/tacplan_perfetto.pbtx"
adb shell "perfetto --txt -c /data/local/tmp/tacplan_perfetto.pbtx -o /data/misc/perfetto-traces/tacplan_op09.pftrace"
adb pull /data/misc/perfetto-traces/tacplan_op09.pftrace builds/tacplan_op09.pftrace
```

Open `builds/tacplan_op09.pftrace` in `https://ui.perfetto.dev` (local browser analysis; traces never leave the machine).

---

## 4. Key Slices & Budgets to Inspect

| Metric / Slice | Target Budget | What to Verify in `ui.perfetto.dev` |
|---|---|---|
| Frame Time (`Choreographer#doFrame` / `MainLoop`) | `<= 16.6 ms` (`60 Hz`, BLU B160V) / `<= 8.3 ms` (`120 Hz`, Moto G) | Zero sustained spikes above `12 ms` CPU red line during execution |
| Sim Tick (`_physics_process` -> `TacPlanNativeSim`) | `<= 1.5 ms` on OP-09 | Rust GDExtension (`astar_find_path`, `compute_visibility_polygon`) keeps physics ticks well below `1/60 s` |
| `gl_compatibility` Projected Decals (`CombatDecals3D`) | `<= 24` pooled `Decal` nodes, `1` shared `64x64` texture | Confirm no shader stutter or GPU pass spike on `stamp_breach()`; verify Floor 0 decals do not project onto Floor 1 geometry |
| `WorldView3D` Materials & Draw Calls | `<= 40` distinct `StandardMaterial3D` | Confirm zero mid-execution allocations or material churn on door state changes |

---

## 5. Live Stage-2 Android Hardware Thermal Validation (`PF-G` Stage 2)

`ThermalSource` polls Android `PowerManager.getCurrentThermalStatus()` (`0..6`) at `1 Hz` via Godot `4.8`'s built-in `AndroidRuntime` singleton (Route A compatible) or the optional `TacPlanThermal` Route B Kotlin plugin (`android_plugin/tacplan_thermal/`).

Test live mid-execution throttling without waiting for physical heat-soak (Android 10+ / API 29+):

```powershell
# 1. Start Execution in 2.5D on OP-09 (nominal 60 FPS, 1.0x 3D resolution scale).
# 2. Inject Android THERMAL_STATUS_MODERATE (2 -> ThermalSource.STATE_WARNING):
adb shell cmd thermalservice override-status 2
# Expected within ~1 s: active_source == "android_os", Engine.max_fps == 30,
# SimClock.current_tier == &"thermal", viewport.scaling_3d_scale == 0.75.

# 3. Inject Android THERMAL_STATUS_SEVERE (3 -> ThermalSource.STATE_CRITICAL):
adb shell cmd thermalservice override-status 3
# Expected: stays at 30 FPS / 0.75x 3D scale, state == STATE_CRITICAL (3).

# 4. Restore real OS thermal reading:
adb shell cmd thermalservice reset
# Expected within ~1 s: returns to nominal 60 FPS (or high_refresh 120 FPS) and 1.0x scale.
```

> **Note:** Always run `adb shell cmd thermalservice reset` when finished so the handset does not remain pinned to a synthetic thermal override.
