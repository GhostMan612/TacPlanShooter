# TacPlan Shooter — Wave 2 REA Clean-Room Master Plan (`Phase A`–`Phase E`)

> **Authority:** [RULES.md](file:///c:/TacPlan%20Shooter/RULES.md) and [PROVENANCE.md](file:///c:/TacPlan%20Shooter/PROVENANCE.md) govern every implementation decision in this plan.
> **Baseline Commit:** `main` at `34b08bc` · **Engine:** Godot `4.0.4` (`gl_compatibility`, `msaa_2d=0`, `msaa_3d=0`) · **Canonical Workspace:** `C:\TacPlan Shooter` (with space — ignore any stale `C:\TacPlanShooter` copy).
> **Target Executor:** Designed for autonomous phase-by-phase execution by **Hy4 Flash Free**.

---

## 1. Executive Summary & Clean-Room Provenance Firewall

This Master Plan captures **Wave 2** systems mined strictly as **clean-room behavioral algorithms, mathematical ratios, state-machine topologies, UX ergonomics, and Android release-security lessons** from seven reverse-engineered mobile/tactical titles under `D:\rea\*`:

1. `D:\rea\tom clancy's rainbow six` (tactical CQB squad simulation, ROE, morale, acoustics, declarative win/loss)
2. `D:\rea\space-grunts` (unified grid blast pipeline, destructible cover safety, switch/puzzle logic, editor thumbnails, gamepad profiles)
3. `D:\rea\everweave [0.11.5]` (5-variant foley cycling, `[A]`/`[E]` compact combat status strip, Android APK release security audit checklist)
4. `D:\rea\metroid prime` (`SCAN` visor tactical recon, `EVNT` animation audio keyframes, 3D room culling, length-prefixed deflate share packs)
5. `D:\rea\ai race [1.4.1]` (Android 16 `targetSdk 36` privacy-first hardening, high-refresh/display metrics, external JSON localization catalog)
6. `D:\rea\doom` (customizable touch HUD layout ergonomics, `filter/` partial theme overrides, brightmap highlights, synchronous `seed_vN` seeding)
7. `D:\rea\FinalFantasy7 [1.1.1]` (battery/thermal-aware visual FPS/VFX governor preserving 60 Hz sim lockstep, foldable framing, skippable splash, tamper-evident cloud save envelope)

### Clean-Room Rules (Non-Negotiable)
- **NEVER** copy code, prose, string literals, asset filenames, character/weapon/lore names, or private identifiers from any `D:\rea\*` directory into `C:\TacPlan Shooter`.
- Use only synthetic neutral identifiers (`starter_killhouse`, `&"mag_lock"`, `&"sentinel_alpha"`) and express every borrowed idea in TacPlan Shooter's own C4I We-Go tactical vocabulary.
- **Wave 1 Must Remain Intact:** Do NOT rewrite, rename, or break any Wave 1 system shipped in commits `700878e` / `34b08bc`.

---

## 2. 7-Game Traceability Ledger: Wave 1 (Shipped) vs. Wave 2 (This Plan)

| Source Analysis (`D:\rea\*`) | Already Shipped in Wave 1 (`700878e` / `34b08bc`) — DO NOT DUPLICATE | New in Wave 2 (`Phase A`–`Phase E`) |
| :--- | :--- | :--- |
| **Rainbow Six** | `ThreatBlackboard` 3-state alert (`UNAWARE`/`ALERTED`/`COMBAT`), alert vision & hearing multipliers, `5`-seeker cap, flash stun tiers; `SimOperative` armor noise multipliers + skill curves; `TacticalPlanSchema` lockstep SHA-256; `FixedSimPools` | **Phase A:** `VictoryConditions` declarative win/loss + hold/grace timers, `MoraleEngine` 3-faction stress + paired ROE (`move_roe`/`escort_roe`), `AcousticPortalGraph` 4-portal door-attenuated sound + `3/6/30` AI cadences + `45`-tick grenade step-back; **Phase C:** zoom-clamped icons (`1.0..2.5` / `2.5..6.0`) & dimmed inactive-floor palette |
| **Space Grunts** | `TacticalGridLayers` `semantic_tiles`, `apply_breach_blast`, `step_gas_diffusion`, `canonical_state_hash()`; `ProceduralMapGenerator`; `AutoPlanner` | **Phase B:** `compute_range_map()` single-truth preview/detonation pipeline, perimeter-wall protection, `SwitchSystem` linked to `DoorSystem`; **Phase D:** `MapThumbnailRenderer` auto PNG alongside saved `.json`; **Phase E:** `GamepadMapper` controller profiles |
| **Everweave [0.11.5]** | `TacticalAudio` 3-slot SFX pool | **Phase C:** `VoiceBudgetRouter` 5-variant non-repeat pool cycling, `CombatStatusStrip` collapsible fog-safe `[A]`/`[E]` unit readout; **Phase E:** `tools/verify_apk_release.py` Android security anti-pattern release gate |
| **Metroid Prime** | `CustomMapIo` `TPS1:` Base64 header & bounds guard | **Phase B:** `TacticalScanner` Observation-Mode fog-safe `SCAN` inspector; **Phase C:** `EVNT` animation-keyframe audio hooks + `RoomEcosystem3D` room prop culling; **Phase D:** `TPS2:` / `TPSP2:` 4-byte length-prefixed deflate share codes & campaign packs |
| **AI Race [1.4.1]** | `UnitProfile` `20 -> 35 -> 55 RP` point-buy progression | **Phase D:** `LocalizationCatalog` (`data/locales/en.json` + fallback substitution); **Phase E:** Android 16 16 KB ELF + manifest permission gate (`verify_apk_release.py`) |
| **Doom** | *(None prior)* | **Phase C:** `HudLayoutProfile` (`hud_hand_side`, `hud_button_scale`, `hud_opacity`) in `SettingsScreen` + `ThemeManager`; **Phase D:** `ThemeRegistry` `filter/` partial override merging & `SeedManager` `seed_v1` synchronous boot seeding |
| **Final Fantasy 7 [1.1.1]** | `TacticalConstants` `canonical_sha256()` + `AdaptiveBgm` 5-state + `TacticalVfx` 64-slot ring + `UiKit` 8px swipe & safe area | **Phase E:** `PowerGovernor` battery/thermal visual FPS/VFX cap (`60 Hz` physics untouched), `UiKit.foldable_content_margins()`, smooth `SplashScreen` skip/fade, `ProgressionSave` `TPSAVE1` SHA-256 cloud-save envelope & merge |

---

## 3. Execution Order & Phase Blueprints DAG

Execute **strictly in order (`A -> B -> C -> D -> E`)**, one phase at a time. Never start the next phase until the current phase passes its new harness, passes the full regression suite, updates `blueprints/CHECKPOINTS.md` with observed log proof, and is cleanly verified on disk.

| Phase | Work Order Blueprint | Checkpoint Gate | Required New Marker | Core Capabilities Added |
| :--- | :--- | :--- | :--- | :--- |
| **Phase A** | [WO-W2-PHASE-A-TACTICAL-SIM-DEPTH.md](file:///c:/TacPlan%20Shooter/blueprints/WO-W2-PHASE-A-TACTICAL-SIM-DEPTH.md) | `CP-105` | `[W2_PHASE_A] RESULT PASS failures=0` | `VictoryConditions`, `MoraleEngine`, `AcousticPortalGraph`, `SimOperative` stress/ROE fields, `EnemyAi` stress/stepback, `MissionGrading.grade_detailed()` |
| **Phase B** | [WO-W2-PHASE-B-GRID-BLAST-SWITCHES-SCANNER.md](file:///c:/TacPlan%20Shooter/blueprints/WO-W2-PHASE-B-GRID-BLAST-SWITCHES-SCANNER.md) | `CP-106` | `[W2_PHASE_B] RESULT PASS failures=0` | Unified `TacticalGridLayers.compute_range_map()`, interior breach guard, `SwitchSystem` linked to `DoorSystem`, `TacticalScanner` fog-safe Observation inspector |
| **Phase C** | [WO-W2-PHASE-C-AUDIO-HUD-3D-POLISH.md](file:///c:/TacPlan%20Shooter/blueprints/WO-W2-PHASE-C-AUDIO-HUD-3D-POLISH.md) | `CP-107` | `[W2_PHASE_C] RESULT PASS failures=0` | `VoiceBudgetRouter` (`8`/`12` budgets, pitch jitter, `EVNT`), `HudLayoutProfile` (zoom clamps + left/right dock + scale/opacity), `CombatStatusStrip` (`[A]`/`[E]`), 3D spring focus & room culling |
| **Phase D** | [WO-W2-PHASE-D-EDITOR-PACKS-MODS-L10N.md](file:///c:/TacPlan%20Shooter/blueprints/WO-W2-PHASE-D-EDITOR-PACKS-MODS-L10N.md) | `CP-108` | `[W2_PHASE_D] RESULT PASS failures=0` | `MapThumbnailRenderer` headless PNG, `CustomMapIo` `TPS2:`/`TPSP2:` deflate codecs with zip-bomb guard, `ThemeRegistry` `filter/` overrides, `SeedManager`, `LocalizationCatalog` |
| **Phase E** | [WO-W2-PHASE-E-ANDROID16-BATTERY-RELEASE.md](file:///c:/TacPlan%20Shooter/blueprints/WO-W2-PHASE-E-ANDROID16-BATTERY-RELEASE.md) | `CP-109` | `[W2_PHASE_E] RESULT PASS failures=0` & `[APK_AUDIT] SELF_TEST PASS` | `PowerGovernor` (preserving 60 Hz physics), `GamepadMapper`, `UiKit.foldable_content_margins()`, `ProgressionSave` `TPSAVE1` envelope, `tools/verify_apk_release.py` |

---

## 4. The 10 Ironclad Laws for Autonomous Execution (`Hy4 Flash Free`)

Violating ANY of these laws will fail `tools/ci_gate.sh` or `tests/release_readiness_harness.gd`:

1. **Target Godot `4.7.2` Syntax Strictly:**
   - **FORBIDDEN (house style — the shipped scripts stay on 4.0-era syntax):** `Dictionary[String, int]` (Godot 4.4+), `arr.assign(...)`, `sort_custom(MyClass._static_fn)` inside a `static func`.
   - **USE:** Untyped `Dictionary`, typed `Array[int]` / `Array[String]` / `Array[StringName]` / `Array[Vector2i]` / `Array[Dictionary]`, `PackedByteArray`, and inline lambdas `arr.sort_custom(func(a, b): return ...)`.
2. **4-Line Genesis Header + Concise Comments Only:**
   - Every `.gd` file MUST start with:
     ```gdscript
     # ============================================================
     # As Above, So Below. As Within, So Without.
     # The Future Dictates the Past and the Past is Always Present.
     # ============================================================
     ```
   - Below line 4, concise explanatory comments are allowed where the code cannot carry the reason (invariants, cross-references, non-obvious behavior). No `TODO`/`FIXME`/`XXX` stubs, no commented-out code, no long-form notes in code (RULES.md §3.2, Decision D-COMMENTS-01).
3. **Full Code Only:** Never leave `TODO`, `FIXME`, or `...` placeholders in any `.gd` or `.py` file.
4. **Pure Simulation Isolation (`D-018`):** Scripts under `scripts/sim/` MUST `extends RefCounted` (or `Resource`) with a `class_name` and **zero references** to `SimClock`, `EventBus`, `TacticalAudio`, `Engine`, `DisplayServer`, `FileAccess`, `DirAccess`, `OS`, or any `Node` subclass.
5. **Never Feed Malformed JSON to `JSON.parse_string()`:**
   - `JSON.parse_string("{bad")` logs `ERROR: Parse JSON failed` to stderr, which causes `tools/ci_gate.sh` to abort!
   - Always use:
     ```gdscript
     var j := JSON.new()
     if j.parse(raw) != OK:
         return null
     ```
6. **Never Print Standalone Word `FAIL` in Passing Output:**
   - `tools/ci_gate.sh` rejects logs matching `\bFAIL\b`. Never name a passing test `"FAIL check passed"` — write `"defeat check rejected"` or `"tampered digest rejected"`. Print `FAIL` ONLY when `ok == false`.
7. **Deterministic Snapshot & State Hash (`CP-022` / `CP-104`):**
   - Any new state added to `SimWorld`, `GreyboxMap`, `SimOperative`, or `EnemyAi` MUST serialize in `to_dict()` / `snapshot_data()` and deserialize in `from_dict()` / `restore_from_data()`. Sort keys (`GreyboxMap.sorted_cells()`, `.sort()`) before serializing.
   - Default values for new optional fields MUST preserve 100% compatibility with all existing Wave 1 scenarios (`OP-01`..`OP-10`, `ReplayManifest`, `determinism_harness`).
8. **2-Pass Headless Class-Cache Refresh (`G16`):**
   - After creating any new script with `class_name`, run:
     ```powershell
     & "C:\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe" --headless --path "C:\TacPlan Shooter" --editor --quit
     & "C:\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe" --headless --path "C:\TacPlan Shooter" --editor --quit
     ```
     before running `--script res://tests/...`.
9. **Godot `4.7.2` `--quit` Exit Code (`G15`) & UTF-8 Without BOM (`G14`):**
   - Godot `--quit` exit codes are NOT a pass/fail signal — CI gates on log markers, never the exit code. Judge pass/fail by inspecting stdout/stderr logs for `RESULT PASS` and ZERO `ERROR:` / `SCRIPT ERROR:` / `Parse Error:` lines (matching `tools/ci_gate.sh` logic).
   - Write all `.gd`, `.json`, `.py`, and `.md` files as **UTF-8 without BOM** (`[System.IO.File]::WriteAllText($p, $c, [System.Text.UTF8Encoding]::new($false))`).
10. **Strict Git Hygiene:**
    - Never run `git add -A` (avoid staging `builds/`, `*.apk`, `*.keystore`, or dirty `.wav.import` files). Stage touched files explicitly by path.

---

## 5. Mandatory Verification Battery (Run After EVERY Phase)

On Windows PowerShell (`$env:GODOT = "C:\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe"`), run after each phase completes:

1. Two-pass headless import:
   - `& $env:GODOT --headless --path "C:\TacPlan Shooter" --editor --quit` (x2)
2. Comment hygiene check (no `#` comments past line 4 in `scripts/` or `tests/`):
   - Verify 0 violations across all `.gd` files.
3. Core & Parse gates:
   - `& $env:GODOT --headless --path "C:\TacPlan Shooter" res://tests/parse_all.tscn` -> must contain `[PARSE_ALL] RESULT PASS`
   - `& $env:GODOT --headless --path "C:\TacPlan Shooter" --quit` -> must contain `[TacPlan] screen=splash`
   - `& $env:GODOT --headless --path "C:\TacPlan Shooter" res://tests/scene_smoke.tscn` -> must contain `[SMOKE] RESULT PASS`
   - `& $env:GODOT --headless --path "C:\TacPlan Shooter" --script res://tests/release_readiness_harness.gd` -> must contain `[HARNESS] RESULT PASS`
   - `& $env:GODOT --headless --path "C:\TacPlan Shooter" --script res://tests/determinism_harness.gd` -> must contain `PASS` and `failures=0`
   - `& $env:GODOT --headless --path "C:\TacPlan Shooter" --script res://tests/replay_manifest_harness.gd` -> must contain `[REPLAY] RESULT PASS failures=0`
   - `& $env:GODOT --headless --path "C:\TacPlan Shooter" --script res://tests/aaa_ai_harness.gd` -> must contain `[AAA_AI] RESULT PASS`
   - `& $env:GODOT --headless --path "C:\TacPlan Shooter" --script res://tests/rea_patterns_test.gd` -> must contain `[REA_PATTERNS] RESULT PASS`
   - `& $env:GODOT --headless --path "C:\TacPlan Shooter" --script res://tests/map_validation_harness.gd` -> must contain `PASS`
   - `& $env:GODOT --headless --path "C:\TacPlan Shooter" --script res://tests/tileset_theme_harness.gd` -> must contain `[THEME] RESULT PASS`
   - `& $env:GODOT --headless --path "C:\TacPlan Shooter" --script res://tests/ui_audio_smoke.gd` -> must contain `PASS`
4. Phase-specific Wave 2 harnesses completed up to current phase:
   - Phase A: `res://tests/rea_wave2_phase_a_harness.gd` -> `[W2_PHASE_A] RESULT PASS failures=0`
   - Phase B: `res://tests/rea_wave2_phase_b_harness.gd` -> `[W2_PHASE_B] RESULT PASS failures=0`
   - Phase C: `res://tests/rea_wave2_phase_c_harness.gd` -> `[W2_PHASE_C] RESULT PASS failures=0`
   - Phase D: `res://tests/rea_wave2_phase_d_harness.gd` -> `[W2_PHASE_D] RESULT PASS failures=0`
   - Phase E: `res://tests/rea_wave2_phase_e_harness.gd` -> `[W2_PHASE_E] RESULT PASS failures=0` AND `python tools/verify_apk_release.py --self-test` -> `[APK_AUDIT] SELF_TEST PASS`

---

## 6. Checkpoint Rows to Append to `blueprints/CHECKPOINTS.md`

Append each row **only as `pending` initially**, and flip to `PASSED (YYYY-MM-DD)` only after executing that phase's full gate battery and recording real output metrics:

```markdown
| CP-105 | Wave 2 Phase A Tactical Sim Depth | Declarative `VictoryConditions` hold/grace timers, 3-faction `MoraleEngine` stress & ROE matrix, `AcousticPortalGraph` 4-portal attenuation & `3/6/30` think cadences, `MissionGrading.grade_detailed()`, zero `SimWorld` determinism regression | `tests/rea_wave2_phase_a_harness.gd` + `determinism_harness` + `replay_manifest_harness` | pending |
| CP-106 | Wave 2 Phase B Grid Blast, Switches & Scanner | Unified `TacticalGridLayers.compute_range_map()` preview/damage parity, perimeter-wall breach guard, `SwitchSystem` linked to `DoorSystem` + snapshot hash parity, fog-safe `TacticalScanner` Observation inspector | `tests/rea_wave2_phase_b_harness.gd` + `scene_smoke` + `map_validation_harness` | pending |
| CP-107 | Wave 2 Phase C Audio, HUD & 3D Polish | `VoiceBudgetRouter` (`8`/`12` voice budgets, non-repeat cycling, `EVNT` cues), `HudLayoutProfile` zoom clamps & touch hand/scale/opacity, fog-safe `CombatStatusStrip` (`[A]`/`[E]`), `TacticalCamera3D` spring focus & `RoomEcosystem3D` prop culling | `tests/rea_wave2_phase_c_harness.gd` + `ui_audio_smoke` + `view3d_combat_harness` | pending |
| CP-108 | Wave 2 Phase D Editor, Packs, Mods & L10N | `MapThumbnailRenderer` headless PNG beside custom maps, `TPS2:`/`TPSP2:` deflate share codec + zip-bomb shield, `ThemeRegistry` `filter/` overrides, `SeedManager` synchronous seeding, `LocalizationCatalog` JSON fallback | `tests/rea_wave2_phase_d_harness.gd` + `map_editor_harness` + `tileset_theme_harness` | pending |
| CP-109 | Wave 2 Phase E Android 16, Battery & Release | `PowerGovernor` battery/thermal visual FPS/VFX scaling with 60 Hz sim lockstep preserved, `GamepadMapper`, `UiKit.foldable_content_margins()`, `TPSAVE1` tamper-evident cloud save envelope, `tools/verify_apk_release.py` Android 16/security self-test | `tests/rea_wave2_phase_e_harness.gd` + `python tools/verify_apk_release.py --self-test` + `release_readiness_harness` | pending |
```
