# Master Implementation Plan — TacPlan Shooter on Unity 6 (`6000.1 LTS`)

> **Target Engine:** Unity `6000.1 LTS` (or `6000.0.38f1+` LTS — mandatory minimum for native Android 16 KB ELF page alignment)
> **Render Pipeline:** Universal Render Pipeline (**URP**) — Mobile Forward Renderer (GLES 3.0/3.2 primary; Vulkan disabled on PowerVR Series8XE)
> **Simulation Architecture:** Pure C# 11 / `.NET Standard 2.1` (`TacPlan.Sim.asmdef`, `noEngineReferences: true`) with deterministic **Q16.16 fixed-point math**
> **Hardware Floor & Ceiling:** BLU `B160V` (`PowerVR Rogue GE8300`, 2–3 GB RAM, Android 14, `720x1612`) ↔ Moto G 2025 (`arm64-v8a`, Android 16, `16 KB` `PT_LOAD = 0x4000`, `720x1604`)
> **Clean-Room & Law Alignment:** Preserves 100% of `RULES.md` §4 laws (60 Hz determinism, CQS, seeded RNG, no NavMesh/RVO, sweep-line LOS, dual-buffer GPU fog, MSAA OFF, 30/60 FPS thermal caps, synthetic names only).

---

## 1. Architecture & Compiler-Enforced Layer Separation

Unlike GDScript (where purity in `scripts/sim/` is enforced by regex lint), Unity's **Assembly Definition (`.asmdef`)** system enforces Decision D-018 **at compile time**:

```text
TacPlanUnity/
├── Assets/
│   ├── _Project/
│   │   ├── Sim/                       # TacPlan.Sim.asmdef ("noEngineReferences": true, pure .NET Standard 2.1)
│   │   │   ├── Math/                  # Fp32 (Q16.16), FpVec2, FpTrigLut (deterministic sin/cos/atan2/sqrt)
│   │   │   ├── Rng/                   # DeterministicRng (exact 32-bit xorshift128 port of scripts/sim/deterministic_rng.gd)
│   │   │   ├── Map/                   # GreyboxMap, MapLoader (System.Text.Json / MiniJson), GridPathfinder (int A*)
│   │   │   ├── Commands/              # AgentCommand, CommandQueue, OverrideCommand, TacticalPlanSchema
│   │   │   ├── World/                 # SimWorld, SimOperative, SimHostage, SimEntity, SimDrone, SimVehicle
│   │   │   ├── Systems/               # CombatSystem, BallisticsSuppression, DoorSystem, SwitchSystem, SpecialObjectSystem,
│   │   │   │                          # VictoryConditions, MissionRules, MoraleEngine, AcousticPortalGraph, Visibility, PvpMatch
│   │   │   ├── AI/                    # AiCoordinator, EnemyAi, AiArchetypes, ThreatBlackboard, InfluenceMap,
│   │   │   │                          # GoapActions, GoapPlanner, SquadTactics, CpuCommander, PatrolRouteGenerator
│   │   │   └── Replay/                # MissionSnapshot, ReplayManifest, ReplayPlayer (SHA-256 canonical JSON)
│   │   ├── Net/                       # TacPlan.Net.asmdef (refs TacPlan.Sim only — zero UnityEngine!)
│   │   │   ├── CommitReveal.cs        # SHA-256 blind commit/verify (Pass-and-Play + LAN)
│   │   │   ├── PeerPlan.cs            # Salted plan exchange envelope
│   │   │   └── LockstepSession.cs     # System.Net.Sockets.UdpClient port 7600, 3-tick delay, state-hash sync
│   │   ├── Meta/                      # TacPlan.Meta.asmdef (refs TacPlan.Sim)
│   │   │   ├── ProgressionSave.cs     # TPSAVE1 SHA-256 tamper-evident JSON save + conflict merge
│   │   │   ├── ArmoryCatalog.cs · UnitProfile.cs · SquadDoctrine.cs · MissionGrading.cs · ReplayStore.cs
│   │   ├── Presentation/              # TacPlan.Presentation.asmdef (refs UnityEngine, URP, TacPlan.Sim)
│   │   │   ├── Boot/                  # MissionBootstrapper, SimClockRunner (60 Hz accumulator + 30/60 FPS governor)
│   │   │   ├── Planning/              # RouteAuthoringController, RouteSanitizer, RoutePlanner, PlanBoard, LandmarkCycler,
│   │   │   │                          # TapInController, GhostPreviewRenderer, FofConeGizmo, TacticalScanner
│   │   │   ├── View2D/                # MapRenderer2D, OperativeToken2D, TacticalOverlay2D, FogOfWarRenderer2D
│   │   │   ├── View3D/                # WorldView3D, InstancedTileBatcher, TacticalCamera3D, Unit8DirBillboard,
│   │   │   │                          # RoomEcosystem3D, CombatDecals3D, Vfx3D, TouchRaycaster3D
│   │   │   ├── Fog/                   # FogOfWarRenderFeature (URP ScriptableRendererFeature: live R8 + 50% memory R8)
│   │   │   └── Audio/                 # TacticalAudioManager, VoiceBudgetRouter, AdaptiveBgmController (AudioMixer)
│   │   ├── UI/                        # TacPlan.UI.asmdef (UI Toolkit UXML/USS or lean UGUI prefabs)
│   │   │   ├── Screens/               # Splash, Title, Campaign, MissionPrep (5 tabs), Armory, TwoPlayer, MapEditor, Replays, Aar
│   │   │   └── Hud/                   # PlanningHudPresenter, SquadHudView, NodeMenuView, RadialMenuView, PipLoupeView
│   │   ├── Shaders/                   # FogOfWarComposite.shader, WallCutaway.shader, TacticalLineUV.shader, Unit8Dir.shader
│   │   └── StreamingAssets/           # Direct copy of data/maps/op01..op10.json + data/locales/en.json
│   └── Tests/
│       ├── EditMode/                  # TacPlan.Tests.EditMode.asmdef (runs in Unity & standalone via dotnet test!)
│       └── PlayMode/                  # Scene smoke, 2D/3D cell alignment, touch gesture & UI audit
├── SimTestsCli/                       # Standalone .csproj linking Assets/_Project/Sim + Net + Meta for license-free CI!
└── ProjectSettings/
```

### Key Architectural Upgrade Over Godot v1.0
1. **`PlanningRoot` Decomposed Day-1:** Split the 2,744-LOC `planning_root.gd` monolith into 5 clean C# controllers (`MissionBootstrapper`, `RouteAuthoringController`, `PlanningHudPresenter`, `MultiplayerMatchCoordinator`, `ReplayPlaybackController`).
2. **Zero-License Headless CI (`SimTestsCli/`):** Because `TacPlan.Sim`, `TacPlan.Net`, and `TacPlan.Meta` have zero `UnityEngine` references, a thin `SimTestsCli.csproj` runs **100% of determinism, GOAP, visibility, special objects, patrol, replay manifest, and two-process UDP 7600 localhost LAN tests via `dotnet test` in ~2–3 seconds on standard free GitHub Actions Ubuntu runners** — no Unity Editor license required on every push!
3. **Bit-Exact Cross-ISA Determinism (`Fp32` Q16.16):** Replace the 47 audited `sin/cos/atan2/sqrt/normalize` float sites in `scripts/sim/` with a deterministic integer `Fp32` (`int32` raw, 16 fractional bits, 64-bit intermediate products) + 1,024-entry lookup tables for `Sin`/`Cos`/`Atan2` and integer `Isqrt`. ARM64 Android (`IL2CPP`) and x86_64 Windows/Linux produce identical SHA-256 `state_hash()` outputs on every tick.

---

## 2. 1:1 Module Translation Map (Godot 4.7.2 → Unity 6)

| Godot 4.7.2 Module | Unity 6 Target Class / Subsystem | Key Engineering Notes |
|---|---|---|
| `SimClock` + `PowerGovernor` + `ThermalSource` | `SimClockRunner` (`MonoBehaviour`) + `PowerGovernor` | Fixed `1/60s` accumulator (`_accum += Time.unscaledDeltaTime`, clamped `<= 0.1s` spiral guard); `Application.targetFrameRate = 30` (Planning) / `60` (Execution) / `45` (Eco) / `30` (Thermal); Android `PowerManager.getCurrentThermalStatus()` via `AndroidJavaObject` closes stage-2 real thermal signal! |
| `EventBus` | `TacticalEventBus` (typed C# `event Action<T>` struct channels) | Zero GC allocations per event; read-only listeners in UI/VFX/Audio. |
| `SimWorld` + `MissionSnapshot` | `SimWorld` + `MissionSnapshot` (`TacPlan.Sim`) | Canonical JSON serialization via sorted keys (`SortedDictionary`) + `System.Security.Cryptography.SHA256` -> identical digest contract. |
| `DeterministicRng` | `DeterministicRng` (`struct` / `class`, `uint x, y, z, w, cursor`) | Exact 32-bit xorshift128 + `_mix32` port (`unchecked` `uint` arithmetic). |
| `GridPathfinder` | `GridPathfinder` (int A*, binary heap open-set) | Zero Unity `NavMeshAgent`; integer `(x, y)` orthogonal moves, Manhattan heuristic, deterministic `(f, g, y, x)` tie-break. |
| `Visibility` (sweep-line LOS) | `VisibilitySolver` (`Fp32` 3-ray/vertex ±epsilon sweep) | Outputs `List<FpVec2>` closed polygon; `VisibilityMeshBuilder` emits triangle-fan `Mesh` directly into Fog `RenderTexture`. |
| `FogLayer` (`SubViewport` masks) | `FogOfWarRenderFeature` (URP `ScriptableRendererFeature`) | Two `R8_UNorm` `RenderTexture`s (`liveFogRT`, `memoryFogRT`, 512×384 max, MSAA 1x). Live pass clears black and draws white visibility triangle fans; Memory pass blits `liveFogRT` with `BlendOp Max` (monotonic visited union); Screen composite shader blends `unseen = 100% dark`, `memory = 50% dim`, `live = 0% clear`. |
| `WorldView3D` + `MultiMeshInstance3D` | `WorldView3D` + `Graphics.RenderMeshInstanced` (`Matrix4x4[]`) | Single batched instanced draw call per floor plate set, wall set, and prop set; URP SRP Batcher enabled; `WallCutaway.shader` fades foreground walls between `TacticalCamera3D` and active operative focus point. |
| `Unit8DirSpriteRig` | `Unit8DirBillboard` (`MeshRenderer` + `MaterialPropertyBlock`) | UV-offset 8-frame strip (`512×64` PNG sheets reused 1:1!) driven by relative yaw `(opFacing - camYaw + 22.5) / 45 % 8`; zero `SpriteRenderer` material instancing overhead. |
| `PlanningController` + `RouteSanitizer` | `RouteAuthoringController` (Unity `InputSystem` `EnhancedTouch`) | Strict modal FSM (`Observation`, `Routing`, `TapIn`); `0.28s` hold / `24px` slop; Catmull-Rom spline sampler -> `Mesh`-ribbon `LineRenderer` using alpha-gradient UV texture (`antialiased` OFF). |
| `PipLoupe` | `PipLoupeView` (secondary ortho `Camera` -> `192×192` `RenderTexture` -> `RawImage` circle mask) | Active only while finger drags in `Routing` mode (`camera.enabled = false` otherwise — zero idle GPU cost). |
| `TacticalAudio` + `VoiceBudgetRouter` | `TacticalAudioManager` (`AudioMixer` with `Master`, `Ambient`, `SFX`, `RadioComms` groups) | Breach/explosion triggers smooth mixer volume ducking (`-12 dB` over `0.45s`); operative damage animates `AudioLowPassFilter` / Mixer LPF cutoff (`22000 Hz → 450 Hz`) synced to heartbeat pulse; `AudioSource` pool (`8` essential / `12` non-essential). |
| `LockstepSession` (UDP `7600`) | `LockstepSession` (`System.Net.Sockets.UdpClient`) | Non-blocking `Available > 0` poll inside fixed tick; protocol v2 handshake, salted `CommitReveal`, 3-tick input delay, periodic state-hash + terminal journal confirmation. |
| `UiKit` + 10 Screens | **UI Toolkit (UXML/USS)** or **UGUI Canvas (`ScaleWithScreenSize`, `1080×1920`, `Match = 0.5`)** | Portrait-first safe-area container reading `Screen.safeArea`; foldable `920px` max column clamp; `ThemeManager` dark/light/NVG stylesheet swap. |

---

## 3. Android 15/16 (`0x4000`) & Budget GPU (`PowerVR GE8300`) Engineering Spec

### 3.1 Unity 6 Player & URP Settings (Locked Invariants)
- **Scripting Backend:** `IL2CPP` (`.NET Standard 2.1`), **ARM64 (`arm64-v8a`) ONLY** for Play/debug target (`armv7` optional legacy SKU).
- **Android 16 KB Page Alignment:** Unity `6000.1 LTS` (`6000.0.38f1+`) with **NDK r27/r28** emits `PT_LOAD = 0x4000` natively on `libunity.so`, `libil2cpp.so`, and `libmain.so`. Verify every exported `.apk`/`.aab` with our existing **`python tools/audit_android_artifact.py`**!
- **Graphics APIs:**
  - Uncheck *Auto Graphics API*.
  - Order: **`OpenGLES3` first** (explicitly enable *"Use OpenGL ES 3.0 shaders"* / GLES 3.2 compatibility) for universal stability across `PowerVR GE8300` (`BLU B160V`) and `Moto G 2025`. Optionally add Vulkan second with a `PowerVR Series8XE` runtime device-profile blocklist if benchmarking shows gains on Adreno/Mali.
- **URP Asset (`TacPlanMobileURP.asset`):**
  - `HDR = false` (eliminates PowerVR `RGBAFloat -> RGBAHalf` fallback bandwidth penalty!).
  - `MSAA = Disabled (1x)` everywhere (main camera, Fog RTs, PiP Loupe RT).
  - `Shadows`: Disabled on budget tier (`PowerVR GE8300`) or single-cascade `512` hard shadow on high tier; grounded blob `FootShadow` decals carry visual grounding at zero shadow-map cost.
  - `SRP Batcher = true`, `GPU Resident Drawer = false` (not supported on GLES 3.0).
  - `Post-Processing = false` on budget tier (all NVG/theme palettes baked into shader tint uniforms!).
- **APK Size Diet (`Target: 24–36 MB` AAB / APK):**
  - `Managed Stripping Level = High` (with minimal `link.xml` preserving JSON DTOs & `TacPlan.Sim` types).
  - `Strip Engine Code = true`, strip unused Unity modules (Physics 3D, Physics 2D, Cloth, Terrain, Video, VR/XR, UnityWebRequest if unused — TacPlan uses zero Unity Physics!).
  - Texture Compression: **`ASTC 6x6`** (Android 14+ universal) with `ETC2` fallback; `256×256` tile atlases & `512×64` 8-dir sheets with `MipMaps = false` on crisp pixel/tactical sprites (`FilterMode.Point`).

---

## 4. Phased Implementation Roadmap (`U0` → `U7`)

| Phase | Scope | Exit Gate (`UCP`) & Verification Evidence |
|---|---|---|
| **U0: Project Skeleton & Pure-Sim CI** | Install Unity `6000.1 LTS` via existing Unity Hub + Android Build Support; create `.asmdef` layout (`noEngineReferences: true` on `TacPlan.Sim`); set up `SimTestsCli.csproj` + GitHub Actions `dotnet test` workflow; lock URP GLES3 + MSAA OFF + Portrait `1080×1920`. | **UCP-01:** `dotnet test` green (`< 3s`); empty Unity Android ARM64 APK passes `tools/audit_android_artifact.py` (`PT_LOAD = 0x4000`) & boots on BLU B160V + Moto G with `0` logcat errors. |
| **U1: Deterministic Sim Core & Fixed-Point Port** | Port `Fp32`/`FpVec2`, `DeterministicRng`, `GreyboxMap`, `MapLoader` (reads existing `op01..op10.json` directly!), `GridPathfinder`, `AgentCommand`/`CommandQueue`, `SimOperative`, `SimHostage`, `SimWorld`, `DoorSystem`, `SwitchSystem`, `SpecialObjectSystem`, `MissionSnapshot`, `ReplayManifest`/`ReplayPlayer`. | **UCP-02:** 100% port of `determinism_harness`, `replay_manifest_harness`, `hostage_roe_harness`, `cqb_tools_ghost_harness` pass in `dotnet test` with bit-exact cross-OS (`Windows x64` == `Linux x64` == `Android arm64`) SHA-256 hashes. |
| **U2: Tactical AI, GOAP, Patrols & Visibility** | Port `Visibility` sweep-line solver (fixed-point), `CombatSystem`, `BallisticsSuppression`, `ThreatBlackboard`, `InfluenceMap`, `GoapActions`/`GoapPlanner`, `SquadTactics`, `CpuCommander`, `AiCoordinator`, `PatrolRouteGenerator`, `VictoryConditions`, `MoraleEngine`, `AcousticPortalGraph`, `PvpMatch`. | **UCP-03:** `aaa_ai_harness`, `campaign_balance_harness`, `n64_mined_systems_harness`, and `perf_stress_harness` (`OP-09` 600 ticks: target **`< 500 µs/tick`**, 5× faster than GDScript!) pass in `dotnet test`. |
| **U3: 2D Blueprint Terminal & Touch Planning UX** | Build `MapRenderer2D`, `MissionCamera2D`, `RouteAuthoringController` (`DRAW`/`TAP`, `0.28s` hold, Catmull-Rom Bezier, wall-graze repair), `PlanBoard`, `NodeMenu` (`CLEAR`/`ENGAGE`/`ADVANCE`/`ESCORT`, stances, go-codes, actions, FoF gizmo), `PipLoupe`, `LandmarkCycler`, `GhostPreviewRenderer`, `TacticalScanner`, `GamepadMapper`. | **UCP-04:** Unity PlayMode input/alignment suite passes across `486×864`, `720×1612`, `1080×1920`; USER touch ergonomics test on BLU B160V confirms smooth pan/pinch/draw/loupe. |
| **U4: GPU Dual-Buffer Fog of War & 2.5D HD View** | Implement `FogOfWarRenderFeature` (URP live `R8` + 50% additive memory `R8`), `WorldView3D` (`RenderMeshInstanced` 5-ft floors/walls/props across all 5 vendored `TilesetTheme` packs), `WallCutaway.shader`, `Unit8DirBillboard`, `TacticalCamera3D` (88°/52°/20° pitch, 90° yaw snap, 42° close-follow), Doom 64 lighting presets (`DAY`/`LOW_LIGHT`/`NIGHT`/`ALERT`), `Vfx3D` + decals. | **UCP-05:** Visual parity check + SurfaceFlinger frame-time benchmark on BLU `B160V` (`median_ms <= 20ms`, `0` GL errors, zero wall-cutaway flicker, zero `RGBAFloat` warnings). |
| **U5: Full Screen Shell, Meta Progression & Audio** | Port all 10 screens (`Splash`, `Title`, `Campaign`, 5-tab `MissionPrep`, `HQ & Armory` + `SquadDoctrine`, `Replays`, `MapEditor`, `Settings`, `Credits`, `AarScreen` + translucent `ReplayScrubber`), `ProgressionSave` (`TPSAVE1`), `LocalizationCatalog` (`en.json`), and `TacticalAudioManager` (`AudioMixer` ducking + heartbeat LPF + `VoiceBudgetRouter`). | **UCP-06:** End-to-end Campaign OP-01 → Prep → Plan → Execute → AAR → Save Replay → Replay Vault Watch + Scrub passes on Moto G & BLU B160V (`0` errors). |
| **U6: Tap-In Direct Control, Pass-and-Play & LAN UDP 7600** | Port `TapInController` (floor-carrying, CP budget, release resume), `CommitReveal`, `PeerPlan`, `LockstepSession` (UDP `7600` protocol v2 with handshake, 3-tick delay, state-hash & terminal journal agreement), and `TwoPlayerScreen` (Co-Op, PvP Breach, Extraction Skirmish, Blind-Plan Timer, Fair Play). | **UCP-07:** Two-process automated localhost LAN suite (`5/5` scenarios) passes in `dotnet test` + live two-handset Wi-Fi match (`Moto G ↔ BLU B160V`) completes with matching terminal hashes. |
| **U7: Android Release Hardening & Store Cert** | Wire real Android `PowerManager` thermal listener (`ThermalStatus` -> `PowerGovernor`), verify `Managed Stripping = High` + `ASTC/ETC2` AAB size (`< 36 MB`), run `tools/audit_android_artifact.py` & `tools/verify_apk_release.py`, sign release `.aab` with USER-owned keystore outside repo. | **UCP-08:** All `dotnet test` + Unity PlayMode gates green; signed `.aab` passes `PT_LOAD = 0x4000`, `apksigner`, and dual-device smoke QA. |

---

## 5. Key Risks & Mitigations (Unity 6)

| Risk | Mitigation |
|---|---|
| **Unity YAML `.unity`/`.prefab` merge conflicts** | Keep scenes near-empty (`MissionScene.unity` has only `MissionBootstrapper` + `Camera`); spawn HUD, tile batches, and actors procedurally from code/JSON just like Godot's `PlanningRoot`. |
| **GC spikes during 60 Hz Execution on 2 GB RAM phones** | Zero `new` allocations inside `SimWorld.Step()` hot loops; pre-allocate `List<T>` scratch buffers in `VisibilitySolver`, `GridPathfinder`, and `CombatSystem`; verify `0 B/frame` GC alloc in Unity Profiler. |
| **IL2CPP stripping breaking JSON DTOs** | Use explicit manual dictionary/reader codecs (`FromJson`/`ToJson` methods mirroring existing `to_dict`/`from_dict`) instead of reflection-heavy `JsonUtility`/Newtonsoft — faster, deterministic key ordering, and 100% stripping-safe! |
| **Unity Editor CI licensing friction** | Keep 100% of sim/AI/replay/LAN verification inside `SimTestsCli.csproj` (`dotnet test` — free, fast, zero license). Run Unity PlayMode / APK export locally or via optional GameCI workflow on release tags. |
