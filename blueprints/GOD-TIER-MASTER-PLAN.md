# GOD-TIER MASTER PLAN — TacPlan Shooter (v1.0 Gold Master Roadmap)

**Repository:** `C:\TacPlan Shooter` (`GhostMan612/TacPlanShooter`, branch `main`)  
**Baseline Commit:** `34b08bc` (`126` scripts, `15` scenes, `18/18` local headless suites PASS, `VERIFY_ASSETS PASS`)  
**Target Engine:** Godot `4.7.2.stable` (`C:\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe`)  
**Executor Profile:** Designed for autonomous, end-to-end phase execution by `Hy4 Flash Free` with zero ambiguity.

---

## 1. Strategic Architecture Vision

TacPlan Shooter already has a deterministic 60 Hz 2D grid simulation (`scripts/sim/`), GOAP + CpuCommander AI (`scripts/sim/ai/`), planning terminal + radial/node menus (`scripts/planning/`), GPU SubViewport fog, in-game map editor + procedural compound generator (`ProceduralMapGenerator`), RPG roster + Mission Prep (`ArmoryScreen` / `MissionPrepScreen`), Pass-and-Play / LAN lockstep (`TwoPlayerScreen` / `LockstepSession`), live Tap-In overrides (`TapInController`), and a batched 2.5D HD view layer (`scripts/view3d/`).

The remaining 6 phases elevate the game from a working vertical slice to a **complete, shippable v1.0 tactical CQB showcase**:

| Phase | Blueprint File | Gate IDs | Core Deliverables |
| :--- | :--- | :--- | :--- |
| **P1** | [IMPL-P1-REPLAY-VAULT-AND-SCRUB-UNIFICATION.md](impl/IMPL-P1-REPLAY-VAULT-AND-SCRUB-UNIFICATION.md) | `CP-104A..D` | `ReplayRecorder`, `ReplayStore` (`.tmp` atomic write + `.bak` quarantine + `TPREP1:` share codes), `ReplaysScreen` (`scenes/replays.tscn`), AAR `SAVE REPLAY`, live `play_manifest()`, unified hash-exact `ReplayPlayer` scrub |
| **P2** | [IMPL-P2-HOSTAGE-RESCUE-ROE-AND-VICTORY-ENGINE.md](impl/IMPL-P2-HOSTAGE-RESCUE-ROE-AND-VICTORY-ENGINE.md) | `CP-105` | Live `SimHostage` escort/duck/extract state machine, surrendered enemy custody/restraint, declarative `MissionRules` (ROE violation fail on hostage KIA), RP bonuses in `MissionGrading`, overlay markers, `hostage_roe_harness.gd` |
| **P3** | [IMPL-P3-TACTICAL-SANDBOX-DOORS-TOOLS-AND-PREVIEW.md](impl/IMPL-P3-TACTICAL-SANDBOX-DOORS-TOOLS-AND-PREVIEW.md) | `CP-106` | `LOCKPICK` (quiet breach), `UNDERDOOR_CAM` (opposite-side recon pings), `SMOKE` (`ActionKind` 5..7), `GhostPreviewSim` enemy-free dry-run timeline + collision detector, overlay ghost trails, `cqb_tools_ghost_harness.gd` |
| **P4** | [IMPL-P4-CAMPAIGN-DEPTH-DOCTRINE-AND-LOADOUT-BRIDGE.md](impl/IMPL-P4-CAMPAIGN-DEPTH-DOCTRINE-AND-LOADOUT-BRIDGE.md) | `CP-107` | `SquadDoctrine` 3-branch perk tree, full RPG `UnitProfile` -> `MissionPrepScreen` -> `SimOperative.skills` -> `ArmoryScreen` loop + post-mission XP/ribbon awards, `tools/upgrade_campaign_encounters.py` (`OP-02..OP-10`), `campaign_doctrine_harness.gd` |
| **P5** | [IMPL-P5-25D-HD-VIEW-POLISH-AND-TOUCH-ERGONOMICS.md](impl/IMPL-P5-25D-HD-VIEW-POLISH-AND-TOUCH-ERGONOMICS.md) | `CP-108` | `tools/generate_8dir_sheets.py` procedural 8-direction sheets (`assets/sprites/8dir/`), `FofConeGizmo` touch-drag sector arc, live hostage & breach flash lighting in `WorldView3D`, 2D/2.5D HUD toggle, `view3d_and_fof_harness.gd` |
| **P6** | [IMPL-P6-ANDROID-RELEASE-16KB-ELF-AND-PERF-CERT.md](impl/IMPL-P6-ANDROID-RELEASE-16KB-ELF-AND-PERF-CERT.md) | `CP-109`, `CP-110` | `tools/audit_android_artifact.py` (APK/AAB + Android 15/16 `0x4000` 16 KB ELF `PT_LOAD` check), `tests/perf_stress_harness.gd` (600-tick `op09` 3-floor stress & median tick budget), final governance docs sync (`CHECKLIST`, `CHECKPOINTS`, `CHANGELOG`, `CURRENT_STATE`, `SESSION_HANDOFF`) |

---

## 2. The 10 Iron Laws for Autonomous Execution (`Hy4 Flash Free` Must Obey)

Read `RULES.md` first. Every code file you write or edit MUST pass all 10 laws before committing:

1. **Exact 4-Line Genesis Header + Concise Comments Only:**
   Every `.gd` file MUST start on lines 1–4 with:
   ```gdscript
   # ============================================================
   # As Above, So Below. As Within, So Without.
   # The Future Dictates the Past and the Past is Always Present.
   # ============================================================
   ```
   Lines 5 onward may carry concise explanatory comments where the code cannot carry the reason (invariants, cross-references to a finding/PR/Decision, non-obvious behavior). No `TODO`/`FIXME`/`XXX` stubs, no commented-out code, no long-form notes in code (RULES.md §3.2, Decision D-COMMENTS-01). String literals like `Color("#18222E")` are not comments.

2. **Godot 4.7.2 Strict Typed Array & Variant Law (No Untyped-to-Typed Assignment):**
   Godot 4.7.2 throws a runtime or parse error if you assign an untyped `Array` (`d.get("k", [])`, `arr.duplicate()`) directly to a typed `Array[T]`, or use `:=` on an untyped `Array` / `Dictionary` element.
   - WRONG: `var cells: Array[Vector2i] = seg.get("cells", [])`
   - RIGHT:
     ```gdscript
     var cells: Array[Vector2i] = []
     for c in seg.get("cells", []):
         cells.append(c as Vector2i)
     ```
   - Never copy `static func` lambdas incorrectly: use inline `func(a: T, b: T) -> bool:` inside `sort_custom(...)`.

3. **`scripts/sim/` Purity Law (`D-018`):**
   Every file in `scripts/sim/` MUST `extends RefCounted` or `extends Resource`. NEVER reference `Node`, `/root/`, `SimClock`, `EventBus`, `FileAccess`, `DirAccess`, `DisplayServer`, `ENetMultiplayerPeer`, or global `randi()` / `randf()` / `randomize()`. Use `RandomNumberGenerator` or `DeterministicRng` only.

4. **60 Hz Determinism & CQS (`RULES.md` §4):**
   ALL simulation state mutations live inside `SimWorld.step()` / `_physics_process()`. `_process()` and `_draw()` are read-only observers.

5. **`class_name` Rules:**
   - Scripts under `scripts/` (except autoloads `event_bus.gd` and `sim_clock.gd`) MUST declare `class_name`.
   - Scripts under `tests/` MUST NOT declare `class_name`.

6. **Two-Pass Detached Class Cache Refresh (`G16`):**
   Whenever ANY phase adds a new `class_name` or renames one, you MUST run the 2-pass `--editor` cache rebuild (Recipe B below) BEFORE running tests. NEVER pass `--quit` with `--editor` (it aborts before saving `.godot/global_script_class_cache.cfg`).

7. **Headless Gate Signal (`G15`):**
   `Godot_v4.7.2-stable_win64_console.exe --quit` exit codes are NOT a pass/fail signal — CI gates on log markers, never the exit code. Parse stdout/stderr and require:
   - Exact expected token (`RESULT PASS`, `[PARSE_ALL] RESULT PASS`, etc.)
   - Zero matches of case-sensitive `SCRIPT ERROR|\bParse Error\b|\bFAIL\b`
   - Never print standalone uppercase word `FAIL` inside diagnostic messages when a check passes.

8. **UTF-8 Without BOM (`G14`):**
   Never round-trip `.gd` or `.tscn` files with PowerShell `Set-Content -Encoding utf8` (writes UTF-8 BOM that breaks Godot scene/script headers). Use your native file-write/edit tools, or BOM-free `[System.IO.UTF8Encoding]::new($false)` if using PowerShell.

9. **String & Smoke-Test Coupling:**
   - Any new `ScreenRouter.Stage` + `TitleScreen` button MUST update `tests/scene_smoke.gd` (`SCREENS` and `title.buttons.size()`) in the same phase.
   - Any new `.tscn` file MUST attach a root script (so `state.get_node_property_count(0) > 0` passes `tests/parse_all.gd`).
   - Pre-validate untrusted JSON/Base64 inputs (`size <= max`, framing/base64 checks) BEFORE calling `JSON.parse_string()` or `Marshalls.base64_to_raw()`, so negative tests never spam Godot `ERROR:` lines to stderr.

10. **Clean-Room & PR Law (`RULES.md` §1.4, §5.2):**
    - Synthetic identifiers only (zero real personal names).
    - Do **NOT** modify `project.godot` renderer (`gl_compatibility`), `msaa_2d=0`, or `msaa_3d=0`.
    - Do **NOT** run `git add -A` or `git add .`. Stage ONLY explicit modified/created source paths (`scripts/`, `scenes/`, `tests/`, `data/maps/`, `assets/sprites/8dir/`, `tools/`, `.github/workflows/headless-ci.yml`). Never stage `blueprints/`, `assets/audio/*.wav.import`, `builds/`, `*.apk`, `*.aab`, or `*.keystore`.
    - Open a ready PR after each phase passes **all gates**; Glenn merges. Commit messages cite parse/test status only — never claim APK build success.

---

## 3. Canonical PowerShell Verification Recipes

### Recipe A — Static Hygiene & Sim Purity Gate
```powershell
$stubHits = 0
Get-ChildItem -Path scripts,tests -Recurse -Filter "*.gd" | ForEach-Object {
  $lines = Get-Content $_.FullName
  for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -cmatch 'TODO|FIXME|XXX|HACK|TBD') {
      Write-Output "STUB $($_.FullName):$($i+1): $($lines[$i])"
      $stubHits++
    }
  }
}
$simBad = 0
Get-ChildItem -Path scripts/sim -Recurse -Filter "*.gd" | ForEach-Object {
  $txt = Get-Content $_.FullName -Raw
  if ($txt -cmatch '(/root/|EventBus|SimClock|ENet|MultiplayerPeer|randomize\(|FileAccess|DirAccess|DisplayServer)') {
    Write-Output "SIM_BAD $($_.FullName)"
    $simBad++
  }
}
Write-Output "STUB_MARKERS=$stubHits SIM_PURITY_BAD=$simBad"
```
Requirement: `STUB_MARKERS=0` and `SIM_PURITY_BAD=0`. (The old `HYGIENE_COMMENTS` comment count was retired with Decision D-COMMENTS-01 — concise explanatory comments are allowed per RULES.md §3.2; only stub markers are gated now.)

### Recipe B — Two-Pass Detached Godot 4.7.2 Class Cache Rebuild
Run whenever any new `class_name` file is created (`$ClassToken` = one new `class_name` from the phase):
```powershell
$godot = "C:\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe"
$cache = ".godot\global_script_class_cache.cfg"
$p1 = Start-Process -FilePath $godot -ArgumentList "--headless","--path",".","--editor" -PassThru -NoNewWindow -RedirectStandardOutput "import1.log" -RedirectStandardError "import1_err.log"
for ($i = 0; $i -lt 45; $i++) {
  Start-Sleep -Seconds 1
  if (Test-Path $cache) {
    $raw = Get-Content $cache -Raw -ErrorAction SilentlyContinue
    if ($raw -and $raw.Length -gt 1000 -and ($raw -match $ClassToken)) { break }
  }
}
Start-Sleep -Seconds 3
Stop-Process -Id $p1.Id -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1
$p2 = Start-Process -FilePath $godot -ArgumentList "--headless","--path",".","--editor" -PassThru -NoNewWindow -RedirectStandardOutput "import2.log" -RedirectStandardError "import2_err.log"
Start-Sleep -Seconds 8
Stop-Process -Id $p2.Id -Force -ErrorAction SilentlyContinue
Remove-Item -ErrorAction SilentlyContinue import1.log,import1_err.log,import2.log,import2_err.log
```

### Recipe C — Full Headless Regression Gate Runner
Run at the end of EVERY phase before committing. Append each new phase harness into `$suites`:
```powershell
$godot = "C:\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe"
$suites = @(
  @{name="parse_all"; args=@("--headless","--path",".","res://tests/parse_all.tscn"); token="[PARSE_ALL] RESULT PASS"},
  @{name="boot_smoke"; args=@("--headless","--path",".","--quit"); token="[TacPlan] screen=splash"},
  @{name="scene_smoke"; args=@("--headless","--path",".","res://tests/scene_smoke.tscn"); token="[SMOKE] RESULT PASS"},
  @{name="determinism"; args=@("--headless","--path",".","--script","res://tests/determinism_harness.gd"); token="[HARNESS] RESULT PASS"},
  @{name="aaa_ai"; args=@("--headless","--path",".","--script","res://tests/aaa_ai_harness.gd"); token="[AAA_AI] RESULT PASS"},
  @{name="rea_patterns"; args=@("--headless","--path",".","--script","res://tests/rea_patterns_test.gd"); token="[REA_PATTERNS] RESULT PASS"},
  @{name="replay_manifest"; args=@("--headless","--path",".","--script","res://tests/replay_manifest_harness.gd"); token="[REPLAY] RESULT PASS"},
  @{name="map_editor"; args=@("--headless","--path",".","--script","res://tests/map_editor_harness.gd"); token="[HARNESS] RESULT PASS"},
  @{name="meta_progression"; args=@("--headless","--path",".","--script","res://tests/meta_progression_harness.gd"); token="[HARNESS] RESULT PASS"},
  @{name="ui_polish"; args=@("--headless","--path",".","--script","res://tests/ui_polish_audit.gd"); token="[HARNESS] RESULT PASS"},
  @{name="campaign_balance"; args=@("--headless","--path",".","--script","res://tests/campaign_balance_harness.gd"); token="[HARNESS] RESULT PASS"},
  @{name="release_readiness"; args=@("--headless","--path",".","--script","res://tests/release_readiness_harness.gd"); token="[HARNESS] RESULT PASS"},
  @{name="fog_layer"; args=@("--headless","--path",".","--script","res://tests/fog_layer_harness.gd"); token="[FOG] RESULT PASS"},
  @{name="view3d_combat"; args=@("--headless","--path",".","--script","res://tests/view3d_combat_harness.gd"); token="[VIEW3D] RESULT PASS"},
  @{name="map_validation"; args=@("--headless","--path",".","--script","res://tests/map_validation_harness.gd"); token="PASS"},
  @{name="tileset_theme"; args=@("--headless","--path",".","--script","res://tests/tileset_theme_harness.gd"); token="[THEME] RESULT PASS"},
  @{name="ui_audio_smoke"; args=@("--headless","--path",".","--script","res://tests/ui_audio_smoke.gd"); token="PASS"},
  @{name="simclock_probe"; args=@("--headless","--path",".","res://tests/simclock_probe.tscn"); token="back_to_planning_cap=30"}
)
foreach ($s in $suites) {
  $out = & $godot @($s.args) 2>&1 | Out-String
  $errs = ($out -split "`r?`n") | Where-Object { $_ -cmatch 'SCRIPT ERROR|\bParse Error\b|\bFAIL\b' }
  $hasToken = $out.Contains($s.token)
  $status = if ($hasToken -and $errs.Count -eq 0) { "PASS" } else { "FAILED_GATE" }
  Write-Output ("=== " + $s.name + ": " + $status + " ===")
  if ($status -ne "PASS") {
    ($out -split "`r?`n") | Select-Object -Last 20 | ForEach-Object { Write-Output "  $_" }
  }
}
python tools/verify_assets.py --game
```

---

## 4. Sequential Phase Execution Protocol (`P1` -> `P6`)

For each Phase `N` in `P1 .. P6`:
1. Read `blueprints/impl/IMPL-P<N>-*.md` completely before editing anything.
2. Create all new files and apply all `BEFORE` -> `AFTER` edits verbatim.
3. Run **Recipe A** (`STUB_MARKERS=0 SIM_PURITY_BAD=0`).
4. If the phase added any new `class_name` or `.tscn`, run **Recipe B** (2-pass class cache).
5. Run the phase's targeted test harness first; if clean, run **Recipe C** across ALL suites + `python tools/verify_assets.py --game`.
6. Commit ONLY the explicit phase file list listed at the bottom of that phase's blueprint. Do not carry dirty phase files into the next phase.
