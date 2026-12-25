# Master Implementation Plan — Option 7: "Godot 4.8+ Turbo" (Godot `4.8-stable` + Rust `tacplan-sim` Fixed-Point GDExtension)

> **Date:** 2026-12-24
> **Selected Option:** Option 7 (+ Option 3 Shared Native Core) from `blueprints/REPO-AUDIT-AND-ENGINE-OPTIONS-MATRIX-2026-12.md`
> **Target Engine:** **Godot `4.8-stable`** (official upstream release `2026-12-10`, forward-compatible with `4.8.x` / `4.9` via `GODOT4_BIN` / `--dump-gdextension-interface`)
> **Native Sim Core:** `native/tacplan-sim/` — pure Rust (`rustc 1.99.0`), zero external crate dependencies, **Q16.16 fixed-point math (`Fp32`)**, bit-identical 32-bit xorshift128 `DeterministicRng`, integer `GridPathfinder` A*, and O(n log n) 3-ray `VisibilitySolver`, exporting both a C ABI and a Godot `4.8+` GDExtension bridge.
> **Hardware Targets:** BLU `B160V` (`PowerVR Rogue GE8300`, Android 14, `720×1612`, `gl_compatibility`) ↔ Moto G 2025 (`arm64-v8a`, Android 16, `16 KB` `PT_LOAD = 0x4000`, `720×1604`).
> **Governance Law (`RULES.md` §1.1, §1.5):** Glenn is the only merge/commit authority; work lands on feature branches as ready PRs; zero writes outside `C:\TacPlan Shooter` (such as `C:\Godot\4.8`) occur without Glenn's explicit approval.

---

## 1. Executive Architecture: Why "Godot 4.8+ Turbo" Wins

Staying on Godot while upgrading to **`4.8-stable`** and moving the pure simulation hot-path (`scripts/sim/`, 8,784 LOC) into a zero-dependency Rust crate gives us **zero throwaway of shipped `CP-001..CP-119`** AND unlocks four game-changing upgrades:

1. **20×–30× Faster Simulation Ticks:** Moves `OP-09` 600-tick median from `~2,789 µs/tick` (GDScript) toward **`< 150–250 µs/tick`** (compiled Rust `-O3`), unlocking massive headroom for 4-squad replays, instant Ghost Previews, and larger multi-floor compounds on `BLU B160V`.
2. **True Cross-ISA Determinism (`x86_64` ↔ `arm64-v8a`):** Eliminates all **47 floating-point trig/sqrt/normalize sites** audited in `scripts/sim/` by replacing them with deterministic `Q16.16` integer fixed-point math (`Fp32`) + Binary Angular Measurement (`BAM16`) trig tables. Windows/Linux desktop and Android ARM64 peers produce identical SHA-256 `state_hash()` outputs on every tick.
3. **Sub-Second Offline CI (`cargo test`):** Verifies the core simulation math, RNG, A*, LOS sweep-line, and combat/AI rules in **`< 0.5s`** offline with zero external dependencies and zero engine startup overhead — AND keeps the exact same `tacplan-sim` library reusable if a future sequel targets Unity 6 (`[DllImport]`) or Unreal 5.6 (static FFI).
4. **Godot `4.8-stable` Native Feature Unlocks (Released `2026-12-10`):**
   - **Native `Decal` Nodes in `gl_compatibility`:** Replaces z-fighting `PlaneMesh` / `TorusMesh` workarounds in `CombatDecals3D` and actor shadows/rings with genuine projected decals (even animated decals!) on OpenGL ES 3.0 mobile hardware.
   - **Automated Android SDK & Gradle Regeneration + `.aar` Export:** Unblocks **Route B Gradle custom Android builds** (blocked since Godot 4.0) so we can wire real Android `PowerManager.getCurrentThermalStatus()` into `scripts/autoload/thermal_source.gd` (closing Stage-2 thermal `PF-G`!).
   - **Android AccessKit Screen-Reader Support & Perfetto Templates:** Official `Godot_v4.8-stable_android_debug.perfetto.apk` enables deep CPU/GPU frame profiling on `BLU B160V` and `Moto G 2025`.

---

## 2. Official Godot `4.8-stable` Asset Pins (Verified `2026-12-24`)

From `https://github.com/godotengine/godot/releases/tag/4.8-stable`:

| Artifact | Purpose | Local / CI Destination |
|---|---|---|
| `Godot_v4.8-stable_win64.exe.zip` | Windows Editor + Console binary (`Godot_v4.8-stable_win64_console.exe`) | `C:\Godot\4.8\` |
| `Godot_v4.8-stable_export_templates.tpz` | Route A / Route B Android + Windows export templates | `%APPDATA%\Godot\export_templates\4.8.stable\` |
| `Godot_v4.8-stable_linux.x86_64.zip` | GitHub Actions Headless CI & MP Lobby CI binary | `./bin/godot` (cached key `godot-4.8-linux-headless`) |
| `SHA512-SUMS.txt` | Cryptographic verification before extraction | Verified automatically by `tools/install_godot_4_8.ps1` |

> **Local Installer Ready:** Run `powershell -ExecutionPolicy Bypass -File tools\install_godot_4_8.ps1` (supports `-DryRun` first) after Glenn approves writing into `C:\Godot\4.8` per `RULES.md` §1.5.

---

## 3. Phased Execution Roadmap (`GT-0` → `GT-6`)

### Phase `GT-0`: Branch Clean-Slate & Governance Reconciliation (Prereq Before Engine Bump)
- **Goal:** Protect and land the uncommitted 2026-12-23 `CP-115–CP-119` remediation pass before introducing Godot `4.8` `.import` changes.
- **Tasks:**
  1. Revert generated `.import` churn on `fix/patrol-replay-audio` (`git checkout -- *.import` on unmodified assets) and stage only explicit code/test/doc paths on Glenn's word.
  2. Open PR for `fix/patrol-replay-audio` against `main` (`a0861d9`), reconciling `blueprints/CHECKLIST.md` cleanly with open PR `#93`.
  3. Close the 4 audited governance drifts:
     - `RULES.md` §3.4: update *"three autoloads"* → **four autoloads** (`EventBus`, `ThermalSource`, `SimClock`, `TacticalAudio`).
     - `CLAUDE.md` §1: align binary-build language with `RULES.md` §2.1 & `AGENTS.md`.
     - `blueprints/SESSION_HANDOFF.md` line 64: align session-end protocol with `RULES.md` §1.1/§1.3 (PR workflow; `blueprints\` is tracked).
     - Drop stale `submodules: recursive` (`m65`) from `.github/workflows/headless-ci.yml` and `.github/workflows/mp-lobby-ci.yml`.
- **Exit Gate:** `fix/patrol-replay-audio` cleanly PR'd/merged on Glenn's word; working tree `0` uncommitted noise before cutting `feat/godot-48-turbo`.

---

### Phase `GT-1` (`CP-120`): Godot `4.8-stable` Engine, Templates & CI Upgrade
- **Goal:** Move local tooling, export presets, and both GitHub Actions workflows from `4.7.2-stable` to **`4.8-stable`** with 100% green headless + Android 16 ELF gates.
- **Tasks:**
  1. Execute `tools/install_godot_4_8.ps1` (SHA-512 verified) → `C:\Godot\4.8\Godot_v4.8-stable_win64_console.exe` + `%APPDATA%\Godot\export_templates\4.8.stable\`.
  2. Update engine version references in:
     - `.github/workflows/headless-ci.yml` (`4.7.2-stable` → `4.8-stable`, cache key `godot-4.8-linux-headless`, drop `submodules: recursive`)
     - `.github/workflows/mp-lobby-ci.yml` (`4.7.2-stable` → `4.8-stable`, drop `submodules: recursive`)
     - `tools/build_release.ps1` (`C:\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe` → `C:\Godot\4.8\Godot_v4.8-stable_win64_console.exe`)
     - `AGENTS.md`, `RULES.md`, `blueprints/CURRENT_STATE.md`, `blueprints/SESSION_HANDOFF.md`.
  3. Run two-pass headless import (`--headless --path . --import` × 2 per G16) and revert any unintended `.import` churn where texture settings didn't change.
  4. Run the complete headless battery (`parse_all`, `scene_smoke`, `determinism_harness`, `replay_manifest_harness`, `aaa_ai_harness`, `planning_interaction`, `mp_lobby_harness`, `pvp_match_harness`, `n64_mined_systems_harness`, `n64_parity_harness`, `perf_stress_harness`, `view3d_combat_harness`, `fog_layer_harness`, `ui_audio_smoke`, `tools/test_lan.py`, `tools/verify_assets.py --game`).
  5. Export fresh Route A `builds/TacPlan-debug.apk` with Godot `4.8-stable` and verify `tools/audit_android_artifact.py` (`PT_LOAD = 0x4000`) + `tools/verify_apk_release.py`.
- **Exit Gate (`CP-120`):** All CI + local 4.8 harnesses PASS (`0` errors/warnings); fresh 4.8 APK passes `PT_LOAD = 0x4000` audit; USER boot smoke on Moto G 2025 + BLU B160V (`0` `godot:E` lines).

---

### Phase `GT-2` (`CP-121`): `PlanningRoot` (`2,744` LOC → `<= 550` LOC) 5-Controller Decomposition — ✅ COMPLETE
- **Goal:** Eliminate the #1 maintenance/regression risk uncovered in the 2026-12-23 repo audit without changing any player-facing behavior or test contracts.
- **Shipped Split Architecture (`scripts/planning/`):**
  - `planning_context.gd`: Pure shared typed state + coordinator callbacks (`PlanningContext`), zero references to `PlanningRoot`.
  - `planning_root.gd` (**453 LOC**, down 83.5% from `2,744` LOC): Thin scene coordinator owning child references, `_physics_process()` single-tick step via `SimClock`, typed property aliases backed by `PlanningContext`, and 1-line delegation facade.
  - `mission_bootstrapper.gd`: Map loading, session config ingestion, layer/camera/view/debug-HUD mounting, world setup/population, theme/token wiring, and KIA deployment remapping.
  - `route_authoring_controller.gd`: Multi-floor segment editing, `AUTO` plan compilation, `NodeMenu` + `FofConeGizmo` state, `GhostPreviewSim`, `LandmarkCycler`, and Tap-In execution cell taps.
  - `planning_hud_presenter.gd`: Top bar, bottom `ActionBar`, safe-area responsive layout, camera framing/follow, floor visual refresh, token sync, fog update, `SquadHud` refresh, and 2D/2.5D view toggle.
  - `multiplayer_match_coordinator.gd`: Pass-and-Play blind SHA-256 `CommitReveal`, PvP countdown timer, `LockstepSession` UDP `7600` pump, execute press guard, go-code dispatch, and turn ownership.
  - `replay_playback_controller.gd`: `MissionSnapshot` capture, `ReplayManifest` recording/watch/scrub/save, journal audio/VFX emission, `AarScreen` + progression persistence, and reset/replan orchestration.
- **Exit Gate (`CP-121`):** `tests/planning_decomposition_harness.gd` (`[GT2_SPLIT] RESULT PASS failures=0`), `planning_root.gd <= 550 LOC` (453 LOC), `34/34` Godot `4.8-stable` headless gates + `5/5` LAN cases PASS with bit-identical state hashes.

---

### Phase `GT-3` (`CP-122`): `native/tacplan-sim` Rust Fixed-Point Core & Godot `4.8+` GDExtension Bridge — ✅ COMPLETE
- **Goal:** Compile and bind the pure Rust `tacplan-sim` library (`native/tacplan-sim/`, already scaffolded and `cargo test` green!) into Godot `4.8-stable` via a dual-path `SimBackend` adapter.
- **Directory Layout (Protected by `native/.gdignore` so Godot ignores `target/`):**
  ```text
  native/
  ├── .gdignore                            # Keeps Godot importer out of Rust target/
  └── tacplan-sim/
      ├── .cargo/config.toml               # aarch64-linux-android 16 KB page-size linker flags!
      ├── Cargo.toml                       # cdylib + rlib, ZERO external crates (100% offline)
      └── src/
          ├── fp32.rs                      # Q16.16 fixed-point + BAM16 sin/cos/atan2 + FpVec2
          ├── rng.rs                       # Exact 32-bit xorshift128 matching deterministic_rng.gd
          ├── grid_astar.rs                # Exact X-major tie-break integer A* matching grid_pathfinder.gd
          ├── visibility.rs                # Deduplicated 3-ray sweep-line LOS + line_clear
          └── lib.rs                       # C ABI exports + GDExtension entry point + unit tests
  ```
- **Why Zero-Crate-Lag Raw C GDExtension (or `gdext` `GODOT4_BIN`)?**
  - Run `Godot_v4.8-stable_win64_console.exe --dump-gdextension-interface --dump-extension-api` once into `native/tacplan-sim/godot_abi/`.
  - Bind a single lightweight `TacPlanNativeSim` `RefCounted` class (`gdextension_interface.h` C ABI via ~180 lines of `unsafe` Rust FFI wrapper — OR `gdext` with `GODOT4_BIN` + `api-custom` once `4.8` API compatibility is confirmed). Raw C GDExtension keeps **zero external crates**, builds in `< 2s`, and never breaks on `4.8.x` / `4.9` point updates!
- **Cross-Compilation & 16 KB Android Alignment (`arm64-v8a`):**
  - **Host Note (`2026-12-24`):** Local Windows `rustc 1.99.0` (`C:\Program Files\Rust stable MSVC 1.99`) only bundles `x86_64-pc-windows-msvc` (no `rustup` installed).
    - **Immediate Windows/CI Path:** Windows desktop `.dll` compiles natively today (`cargo build --release`). GitHub Actions Linux CI (`ubuntu-latest`) installs `rustup target add aarch64-linux-android` + `NDK r28` and builds `libtacplan_sim.android.template_release.arm64.so` with `-Wl,-z,max-page-size=16384` (already configured in `native/tacplan-sim/.cargo/config.toml`), audited by `tools/audit_android_artifact.py` (`Align 0x4000`)!
    - **Optional Local Android Rust Cross-Compile:** Install `rustup` (`rustup target add aarch64-linux-android`) and point `CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER` to the already-installed `C:\android\sdk\ndk\28.2.13676358\toolchains\llvm\prebuilt\windows-x86_64\bin\aarch64-linux-android35-clang.cmd` (only on Glenn's approval per `RULES.md` §1.5).
- **Dual-Path `SimBackend` Adapter & Differential Parity Test:**
  - Create `scripts/sim/sim_backend.gd` (`class_name SimBackend extends RefCounted`) that checks `ClassDB.class_exists(&"TacPlanNativeSim")`: uses native Rust acceleration when loaded, falls back seamlessly to pure GDScript when absent!
  - Create `tests/native_parity_harness.gd` verifying **100% identical outputs** between GDScript `DeterministicRng`/`GridPathfinder`/`Visibility` and `TacPlanNativeSim` across all 10 campaign maps (`op01..op10`).
- **Exit Gate (`CP-122`):** `cargo test --release` PASS (`0` warnings); `tests/native_parity_harness.gd` PASS; `libtacplan_sim.so` passes `PT_LOAD = 0x4000` ELF check; `Visibility` + `GridPathfinder` benchmark shows `>= 10×` speedup over GDScript.

---

### Phase `GT-4` (`CP-123`): Godot `4.8-stable` Native Feature Unlocks — ✅ COMPLETE (headless/APK verified; USER device QA pending)
- **Goal:** Leverage the headline upgrades shipped in Godot `4.8-stable` for mobile visuals, thermal accuracy, and accessibility.
- **Tasks:**
  1. **Native `gl_compatibility` `Decal` Upgrade (`scripts/view3d/combat_decals_3d.gd`):**
     - Replace raised `PlaneMesh` breach/scorch decals with real Godot `4.8` `Decal` nodes (pooled cap `<= 24` active decals, `cull_mask` floor-layered so F1 decals never bleed onto F2!).
     - Benchmark frame time on `BLU B160V` (`PowerVR Rogue GE8300`) — keep a runtime `use_projected_decals` toggle in `ThemeManager`/device profile if `PowerVR GE8300` exceeds `33ms` median.
  2. **Route B Gradle Unblock & Real Android Stage-2 Thermal Signal (`PF-G`):**
     - Use Godot `4.8`'s automated Android Gradle setup to build a minimal Kotlin Android plugin (`TacPlanThermalPlugin`, ~40 LOC) querying `PowerManager.getCurrentThermalStatus()` (API 29+) and exposing `get_thermal_status() -> int` (`0..6`).
     - Wire into `scripts/autoload/thermal_source.gd` with automatic fallback to the existing Stage-1 frame-time proxy on desktop/API < 29!
  3. **Android AccessKit Accessibility & Perfetto Profiling:**
     - Populate `accessibility_name` / `accessibility_description` on primary `UiKit` buttons and `SquadHud` operative pills so Godot `4.8`'s Android AccessKit screen-reader integration works cleanly.
     - Document Perfetto trace capture workflow (`Godot_v4.8-stable_android_debug.perfetto.apk`) in `docs/PERFETTO-ANDROID-PROFILING.md`.
- **Exit Gate (`CP-123`):** `view3d_combat_harness`, `view3d_and_fof_harness`, `rea_wave2_phase_e_harness` (thermal plugin + fallback checks) PASS; USER visual & frame-time confirmation on `BLU B160V` and `Moto G 2025`.

---

### Phase `GT-5` (`CP-124`): Full 47-Site Fixed-Point Cutover & Cross-ISA LAN Certification — ✅ COMPLETE (headless + asymmetric Native-vs-GDScript LAN verified; physical Wi-Fi LAN USER gate pending)
- **Goal:** Eliminate all raw IEEE-754 trig/sqrt/normalize/distance nondeterminism across the 47 audited simulation call sites (`RULES_REVISION = 3`) using bit-identical `Q16.16` / `BAM16` 15-step CORDIC integer math in Rust (`native/tacplan-sim`, `ABI v2`) and pure-integer GDScript (`FpMath`), expose a flat POD `RenderSnapshot` buffer (`STRIDE = 8`) with zero per-frame Dictionary boxing, and preserve historical `rules_revision < 3` replay compatibility (`LegacyFloatReplay`).
- **Shipped:**
  1. Migrated all 47 audited trig/sqrt/normalize/distance call sites across the live `scripts/sim/` files to `SimBackend` / `FpMath` `Q16.16` + `BAM16` equivalents (`0` remaining float sites verified by `tests/fixed_point_parity_harness.gd`), bumping `SimWorld.RULES_REVISION = 3` while isolating historical `rules_revision < 3` stepping in `scripts/sim/legacy_float_replay.gd` so `tests/fixtures/patrol_op02_a0861d9.json` keeps exact tick-120 and tick-240 SHA-256 hashes.
  2. Exposed flat POD `RenderSnapshot` (`PackedInt32Array`, `STRIDE = 8`, `native/tacplan-sim/src/render_snapshot.rs` + `scripts/sim/render_snapshot.gd`, `TacPlanNativeSim` `ABI v2`) wired into `FogLayer`, `WorldView3D`, `MapRenderer`, `OperativeToken`, and `PlanningHudPresenter`.
  3. Added `tests/fixed_point_parity_harness.gd` (`[FP_PARITY] RESULT PASS failures=0`), `TACPLAN_FORCE_GDSCRIPT=1` override in `SimBackend`, `tools/test_lan.py --asymmetric-backend` (Native Rust `host` vs pure-GDScript `FpMath` `client`), and CI gates in `headless-ci.yml` & `mp-lobby-ci.yml`.
- **Exit Gate (`CP-124`):** `cargo test --release` (`8/8` PASS) + **37/37** Godot `4.8-stable` headless gates PASS (`[FP_PARITY] RESULT PASS failures=0`, `parse_all` `scripts=183 scenes=17`, OP-09 `median_usec=1425`) + **10/10** two-process LAN PASS (5 homogeneous Native Rust + 5 asymmetric Native Rust vs GDScript `FpMath` with bit-identical `state` & `journal` hashes) + Route A `0x4000` APK PASS; physical **Windows `x86_64` ↔ Android `arm64-v8a` live Wi-Fi LAN match** remains a USER gate.

---

### Phase `GT-6` (`CP-125`): `v1.1.0` Gold Master Dual-Device Certification
- **Goal:** Certify and prepare the store-ready `v1.1.0` signed `.aab` & Windows `.exe`.
- **Targets:**
  - `OP-09` 600-tick `perf_stress_harness.gd` median **`<= 250 µs/tick`** (10×+ faster than `2,789 µs`).
  - `tools/audit_android_artifact.py` & `tools/verify_apk_release.py` PASS with **`PT_LOAD = 0x4000`** verified on **every** bundled `arm64-v8a` `.so` (`libgodot_android.so`, `libc++_shared.so`, `libtacplan_sim.so`).
  - Dual-device sign-off on **Moto G (2025)** (`ZT4222BMWN`, Android 16) and **BLU `B160V`** (`7040016025040287`, Android 14) including live two-handset Wi-Fi match, Replay Vault scrub, and thermal governor check (`0` `godot:E` / `AndroidRuntime:E`).

---

## 4. Checkpoint Registry (`CP-120` → `CP-125`)

| Gate | Phase | Pass Criteria | Owner |
|---|---|---|---|
| `CP-120` | `GT-1` | Godot `4.8-stable` local + CI green (40+ harnesses), fresh 4.8 APK `PT_LOAD = 0x4000`, dual-device boot `0` errors | Agent + USER device |
| `CP-121` | `GT-2` | `planning_root.gd <= 550 LOC` (453 LOC), `PlanningContext` + 5 zero-cycle controllers, `planning_decomposition_harness` + 34/34 headless + 5/5 LAN green | Agent |
| `CP-122` | `GT-3` | Zero-crate Raw-C `TacPlanNativeSim` GDExtension (`gdext.rs`), `SimBackend` dual-path adapter, `native_parity_harness` PASS (`229.9×–407.8×` speedup, `OP-09` `821 µs`), Android `libtacplan_sim_android_arm64.so` `0x4000` CI audit | Agent |
| `CP-123` | `GT-4` | Godot `4.8` `gl_compatibility` 24-slot `Decal` pool + floor `cull_mask` isolation + Stage-2 Android `PowerManager` thermal (`AndroidRuntime` + Route B `TacPlanThermalPlugin.kt`) + `AccessibilityServer` AccessKit HUD metadata + Perfetto runbook (`36/36` headless + `5/5` LAN + `0x4000` APK PASS; USER device QA pending) | Agent + USER device |
| `CP-124` | `GT-5` | All 47 live `scripts/sim/` float sites purged to `Q16.16`/`BAM16` (`RULES_REVISION = 3`, `ABI v2`, `LegacyFloatReplay` rev<3 compat), flat POD `RenderSnapshot` (`STRIDE = 8`) wired, `37/37` headless + `10/10` LAN (5 homogeneous + 5 asymmetric Native vs GDScript bit-exact) + `0x4000` APK PASS; physical Wi-Fi `x86_64 ↔ arm64-v8a` LAN USER gate pending | Agent + USER Wi-Fi |
| `CP-125` | `GT-6` | `OP-09` `<= 250 µs/tick`, signed `v1.1.0` `.aab` audited, Moto G + BLU B160V Gold Master QA closed | USER sign-off |
