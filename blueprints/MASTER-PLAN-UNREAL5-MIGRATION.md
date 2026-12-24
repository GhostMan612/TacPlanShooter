# Master Implementation Plan — TacPlan Shooter on Unreal Engine `5.6+`

> **Target Engine:** Unreal Engine **`5.6+`** (mandatory minimum for out-of-the-box Android 16 KB ELF page alignment with NDK r27/r28)
> **Render Path:** Mobile Forward Renderer (`r.MobileHDR=0` / LDR budget profile, OpenGL ES 3.2 primary on PowerVR Series8XE, Lumen/Nanite/VSM strictly disabled)
> **Code Discipline:** **95% C++20 / 5% thin Blueprint data assets** — zero Blueprint gameplay graphs so AI coding agents can author, diff, and test everything in plain text!
> **Simulation Architecture:** Standalone pure C++20 library (`Source/TacPlanSim/` — zero `UObject`/`AActor`/`UWorld` dependencies, Q16.16 fixed-point math) wrapped by a thin `UTacPlanSimSubsystem`.
> **Honest Hardware Caveat:** UE `5.6+` shines brightest as a **mid-to-high-end Android (4+ GB RAM) + PC/Console AA/AAA tactical platform**. Running UE5 on the 2–3 GB `PowerVR Rogue GE8300` (`BLU B160V`) requires aggressive plugin stripping, LDR forward shading, and strict memory budgets detailed in §3 below.

---

## 1. Architecture & Dual-Build Module Split

To keep AI-agent velocity high and prevent 50 GB Unreal builds from blocking sim CI, `TacPlanSim` compiles **BOTH** as an Unreal Runtime Module AND as a **standalone CMake C++20 static library + GoogleTest runner** (`< 5 seconds` build+test on free GitHub Actions Linux/Windows runners!):

```text
TacPlanUnreal/
├── TacPlanShooter.uproject            # Minimal plugin list (see §3.3 APK/RAM diet)
├── Config/
│   ├── DefaultEngine.ini              # Mobile Forward, GLES 3.2, MSAA=0, Lumen/Nanite/VSM OFF
│   ├── DefaultDeviceProfiles.ini      # PowerVR_Series8XE budget profile (LDR, 30/60 cap, half-res fog)
│   └── DefaultInput.ini               # Enhanced Input touch & gamepad bindings
├── Content/
│   ├── Data/Maps/                     # Direct copy of op01..op10.json + locales/en.json (Non-Asset Packaged Dir)
│   ├── Art/                           # Re-imported 5-theme textures, 8-dir sprite sheets, WAV cues
│   ├── Materials/                     # M_FogComposite, M_WallCutaway, M_TacticalLineUV, M_Unit8DirBillboard
│   └── UI/                            # Minimal CommonUI Widget Blueprints bound to C++ UUserWidget base classes
├── Source/
│   ├── TacPlanSim/                    # PURE C++20 (zero Engine/CoreUObject headers! CMakeLists.txt included!)
│   │   ├── Public/
│   │   │   ├── Math/                  # Fp32.h (Q16.16), FpVec2.h, FpTrigLut.h
│   │   │   ├── Rng/                   # DeterministicRng.h (exact 32-bit xorshift128 port)
│   │   │   ├── Map/                   # GreyboxMap.h, MapLoader.h (nlohmann/json single-header), GridPathfinder.h
│   │   │   ├── Commands/              # AgentCommand.h, CommandQueue.h, OverrideCommand.h
│   │   │   ├── World/                 # SimWorld.h, SimOperative.h, SimHostage.h, SimEntity.h, MissionSnapshot.h
│   │   │   ├── Systems/               # CombatSystem.h, DoorSystem.h, SwitchSystem.h, SpecialObjectSystem.h,
│   │   │   │                          # VisibilitySolver.h, VictoryConditions.h, MoraleEngine.h, PvpMatch.h
│   │   │   ├── AI/                    # AiCoordinator.h, EnemyAi.h, GoapPlanner.h, InfluenceMap.h,
│   │   │   │                          # ThreatBlackboard.h, SquadTactics.h, CpuCommander.h, PatrolRouteGenerator.h
│   │   │   ├── Net/                   # CommitReveal.h (bundled SHA-256), PeerPlan.h, LockstepProtocol.h
│   │   │   └── Replay/                # ReplayManifest.h, ReplayPlayer.h
│   │   └── Tests/                     # Standalone GoogleTest / Catch2 suite (runs via ctest in <5s, zero UE!)
│   └── TacPlanGame/                   # Unreal Engine presentation & platform layer (depends on TacPlanSim)
│       ├── Subsystems/                # UTacPlanSimSubsystem (60 Hz accumulator), UTacPlanProgressionSubsystem,
│       │                              # UTacPlanAudioSubsystem, UTacPlanLanSubsystem (FSocket UDP 7600)
│       ├── World/                     # ATacPlanMapActor (HISM batched floors/walls/props), ATacPlanActorPool,
│       │                              # ATacPlanPlanningPawn (TacticalCamera + EnhancedInput gesture FSM)
│       ├── Fog/                       # UTacPlanFogComponent (UCanvasRenderTarget2D live + 50% additive memory)
│       └── UI/                        # CommonUI C++ base widgets (PlanningHud, SquadHud, NodeMenu, Prep, Aar, Lobby)
└── Tools/
    └── audit_android_artifact.py      # Reused verbatim from TacPlan Shooter to enforce PT_LOAD = 0x4000!
```

### Why `TacPlanSim` Must Never Touch `UObject` / `AActor`
1. **Determinism Law:** Unreal's `Tick(float DeltaTime)` is variable-timestep, `AActor` transform order is non-deterministic, `UNavigationSystemV1` (Recast) and Chaos Physics are float-nondeterministic across CPUs. Putting 100% of gameplay inside `TacPlanSim::SimWorld::Step()` stepped by a fixed `1/60s` accumulator inside `UTacPlanSimSubsystem` guarantees frame-exact replay & LAN parity.
2. **Garbage Collection & Performance:** Zero `UObject` allocations per tick; `SimWorld::Step()` in compiled C++20 `-O3` runs `OP-09` in **`~40–100 µs/tick`** (vs `~2,789 µs` in GDScript!).
3. **Headless CI & AI Autonomy:** Agents edit pure C++20 headers/sources in `Source/TacPlanSim/` and verify via `cmake --build && ctest` in seconds — no waiting for Unreal Editor startup or shader compilation!

---

## 2. 1:1 Module Translation Map (Godot 4.7.2 → Unreal Engine 5.6+)

| Godot 4.7.2 Module | Unreal Engine 5.6+ C++ Class / Subsystem | Key Engineering Notes |
|---|---|---|
| `SimClock` + `PowerGovernor` | `UTacPlanSimSubsystem` (`FTickableGameObject`) | Fixed `1/60s` accumulator (`MaxSubsteps = 4`); sets `GEngine->SetMaxFPS(30.f)` (Planning) / `60.f` (Execution) / `45.f` (Eco) / `30.f` (Thermal); probes `FAndroidMisc::GetThermalState()` on Android! |
| `EventBus` | `UTacPlanEventSubsystem` (C++ `DECLARE_MULTICAST_DELEGATE_*`) | Pure C++ delegates; UI/VFX/Audio subscribe read-only (CQS enforced). |
| `SimWorld` + `MissionSnapshot` | `TacPlan::SimWorld` (`Source/TacPlanSim`) | Pure C++20 POD/STL containers (`std::vector`, `std::map` for sorted canonical serialization + embedded SHA-256). |
| `DeterministicRng` | `TacPlan::DeterministicRng` (`uint32_t x, y, z, w, cursor`) | Identical 32-bit xorshift128 bitwise transitions — produces identical streams to Godot & Unity! |
| `GridPathfinder` | `TacPlan::GridPathfinder` (int A*, fixed-capacity binary heap) | Bans `UNavigationSystemV1` and `UCrowdFollowingComponent` (RVO). |
| `Visibility` (sweep-line LOS) | `TacPlan::VisibilitySolver` (`Fp32` 3-ray/vertex sweep) | Emits flat `std::vector<FpVec2>` polygon vertices passed to `UTacPlanFogComponent`. |
| `FogLayer` (`SubViewport` masks) | `UTacPlanFogComponent` (2× `UCanvasRenderTarget2D`, `PF_G8` / `512×384`) | Pass 1 clears `LiveFogRT` black and draws white `FCanvasTriangleItem` fan from `VisibilitySolver`; Pass 2 draws `LiveFogRT` into `MemoryFogRT` with additive/max blend; `M_FogOverlay` post/decal material samples both (`unseen=1.0`, `memory=0.5`, `live=0.0`). |
| `WorldView3D` + `MultiMeshInstance3D` | `ATacPlanMapActor` using `UHierarchicalInstancedStaticMeshComponent` (`HISM`) | Batches all floor tiles, walls, doors, and room props per floor slice into 3–4 HISM draw calls; floor switching toggles `SetVisibility()` with zero mesh rebuild. |
| `wall_cutaway.gdshader` | `M_WallCutaway` (`MaterialParameterCollection` `MPC_CutawayFocus`) | Updates `FocusWorldPos` vector parameter each frame; pixel-depth/dither or masked opacity cuts foreground walls between camera and operative without dynamic material instances. |
| `Unit8DirSpriteRig` | `ATacPlanActorPool` (`UInstancedStaticMeshComponent` quads + custom per-instance `CustomData[0]` frame index) | Renders all operatives, hostiles, and hostages in **1 instanced draw call** with camera-facing quad vertex shader + 8-frame UV lookup! |
| `TacticalCamera3D` + `MissionCamera` | `ATacPlanPlanningPawn` (`USpringArmComponent` + `UCameraComponent`) | Switches cleanly between top-down ortho (`88°`), tactical isometric (`52°`), low angle (`20°`), `90°` yaw snaps, and `42°` close-follow execution dive. |
| `PlanningController` + `RouteSanitizer` | `UTacPlanTouchRouter` (`UEnhancedInputComponent` + `EKeys::Touch1..2`) | Observation (1-finger pan, 2-finger focal pinch) ↔ Routing (`0.28s` hold, Catmull-Rom spline -> procedural `UProceduralMeshComponent` alpha-ribbon line) ↔ Tap-In. |
| `PipLoupe` | `USceneCaptureComponent2D` (`bCaptureEveryFrame = false`, manual `CaptureScene()` ONLY on active drag frames -> `192×192` `UTextureRenderTarget2D`) | Zero GPU cost when not actively dragging a route! |
| `TacticalAudio` + `VoiceBudgetRouter` | `UTacPlanAudioSubsystem` (`USoundMix` + `USoundClass` + `UAudioComponent` pool) | Breach pushes `Mix_BreachDuck` (`-12 dB` on `SC_Ambient` for `0.45s`); operative damage modulates `SetLowPassFilterFrequency()` (`22000 → 450 Hz`) with heartbeat pulse; `SoundConcurrency` enforces `8` essential / `12` non-essential voices. |
| `LockstepSession` (UDP `7600`) | `UTacPlanLanSubsystem` (`ISocketSubsystem::Get(PLATFORM_SOCKETSUBSYSTEM)` non-blocking `FUdpSocketBuilder`) | Raw UDP `7600` matching exact TacPlan protocol v2 wire JSON — **an Unreal client can even play LAN cross-play against a Godot or Unity client** once fixed-point hashes match! |
| `UiKit` + 10 Screens | **CommonUI (`UCommonActivatableWidget`)** + C++ `UUserWidget` base classes | Portrait `1080×1920` DPI curve (`ShortestSide`), `USafeZone` notch/home-indicator insets, native gamepad D-Pad + touch focus routing via CommonUI action router! |

---

## 3. Surviving Budget Android (`PowerVR GE8300`) & Android 16 (`0x4000`)

### 3.1 Mandatory `Config/DefaultEngine.ini` Mobile Settings
```ini
[/Script/Engine.RendererSettings]
r.MobileHDR=False
r.MobileMSAA=0
r.Mobile.ShadingPath=0
r.DynamicGlobalIlluminationMethod=0
r.ReflectionMethod=0
r.Shadow.Virtual.Enable=0
r.Nanite=0
r.AllowStaticLighting=False
r.DefaultFeature.AutoExposure=False
r.DefaultFeature.Bloom=False
r.DefaultFeature.MotionBlur=False
r.DefaultFeature.AntiAliasing=0

[/Script/AndroidRuntimeSettings.AndroidRuntimeSettings]
bBuildForArm64=True
bBuildForArmV7=False
bSupportsVulkan=False
bBuildForES31=True
MinSDKVersion=28
TargetSDKVersion=35
bPackageDataInsideApk=True
bUseExternalFilesDir=True
```
- **Why `bSupportsVulkan=False` + `bBuildForES31=True` (OpenGL ES 3.2):** Matches our hard-won BLU `B160V` (`PowerVR Rogue GE8300`) discovery — avoids unstable PowerVR Vulkan driver stalls & shader pipeline hitches while keeping full GLES 3.2 instancing and render targets. (For a separate flagship/PC SKU, create a `HighMobile` profile with Vulkan enabled.)
- **Android 16 KB ELF Page Alignment (`PT_LOAD = 0x4000`):** Guaranteed natively by **Unreal Engine `5.6+`** paired with **Android NDK r27c / r28b** (already installed at `C:\android\sdk\ndk\27.2.12479018` and `28.2.13676358`!). Verify every packaged `.apk`/`.aab` with `python tools/audit_android_artifact.py`.

### 3.2 `Config/DefaultDeviceProfiles.ini` Budget Device Profile
```ini
[Android_PowerVR_Series8XE DeviceProfile]
DeviceType=Android
BaseProfileName=Android_Low
+CVars=r.MobileContentScaleFactor=0.85
+CVars=r.Mobile.AllowDitheredLODTransition=0
+CVars=r.ShadowQuality=0
+CVars=fx.MaxNiagaraCPUParticlesPerEmitter=32
+CVars=t.MaxFPS=30
```

### 3.3 Mandatory APK & RAM Diet (Target: `45–60 MB` Compressed AAB, `< 1.0 GB` Peak RAM)
In `TacPlanShooter.uproject`, **explicitly disable** stock UE5 bloat plugins before the first Android cook:
- Disable: `ChaosCloth`, `ChaosVehiclesPlugin`, `ChaosCaching`, `ControlRig`, `IKRig`, `HairStrands`, `Metasound` (if using lightweight `USoundWave`/`USoundMix` to save ~6 MB), `MediaPlayerEditor`, `OpenXR`, `SteamVR`, `OculusXR`, `OnlineSubsystemGooglePlay` (until store integration), `NiagaraFluids`, `SequencerScripting`, `PythonScriptPlugin`, `Takes`, `LiveLink`.
- Package **ETC2** texture format (`-cookflavor=ETC2` or `ASTC` for API 28+ arm64) and enable `bShareMaterialShaderCode=True` + `bCompressCookedPackages=True` (IoStore `.utoc`/`.ucas` Oodle compression).

---

## 4. Phased Implementation Roadmap (`UE0` → `UE7`)

| Phase | Scope | Exit Gate (`UECP`) & Verification Evidence |
|---|---|---|
| **UE0: UE 5.6 Install, CMake Sim CI & Empty APK Diet** | Install Unreal Engine `5.6+` (Android SDK/NDK r27/r28 pointed to `C:\android\sdk`); scaffold `TacPlanShooter.uproject` with stripped plugins & `DefaultEngine.ini` mobile profile; create `Source/TacPlanSim/CMakeLists.txt` + GitHub Actions CMake/CTest job. | **UECP-01:** `ctest` passes in `< 5s`; stripped empty ARM64 Android APK is `<= 65 MB`, passes `tools/audit_android_artifact.py` (`PT_LOAD = 0x4000`), and boots cleanly on Moto G 2025 & BLU B160V (`0` crash/EGL errors). |
| **UE1: Pure C++20 `TacPlanSim` Core & Replay Port** | Port `Fp32`/`FpVec2`, `DeterministicRng`, `GreyboxMap`, `MapLoader` (reads existing `op01..op10.json`), `GridPathfinder`, `AgentCommand`/`CommandQueue`, `SimWorld`, `DoorSystem`, `SwitchSystem`, `SpecialObjectSystem`, `SimHostage`, `MissionSnapshot`, `ReplayManifest`/`ReplayPlayer`. | **UECP-02:** GoogleTest suite proves 100% determinism, snapshot round-trip, hostage ROE, CQB door tools, and SHA-256 replay verification in `< 5s` on Windows & Linux CI. |
| **UE2: Tactical AI, GOAP, Patrols & Sweep-Line LOS** | Port `VisibilitySolver`, `CombatSystem`, `BallisticsSuppression`, `ThreatBlackboard`, `InfluenceMap`, `GoapActions`/`GoapPlanner`, `SquadTactics`, `CpuCommander`, `AiCoordinator`, `PatrolRouteGenerator`, `VictoryConditions`, `MoraleEngine`, `AcousticPortalGraph`, `PvpMatch`. | **UECP-03:** Full AI/GOAP/N64-mined GoogleTest suite green; `OP-09` 600-tick benchmark executes in **`<= 250 µs/tick`** (30× faster than GDScript budget!). |
| **UE3: 2.5D/2D `HISM` Map Renderer, Cutaway & Dual-RT Fog** | Build `ATacPlanMapActor` (`HISM` 5-ft floors/walls/props + 5 `TilesetTheme` palettes), `M_WallCutaway`, `ATacPlanActorPool` (single-draw-call instanced 8-dir actors), `UTacPlanFogComponent` (live + 50% memory `UCanvasRenderTarget2D`), and Doom 64 lighting presets (`DAY`/`LOW_LIGHT`/`NIGHT`/`ALERT`). | **UECP-04:** Unreal Automation headless smoke + Moto G / BLU B160V visual & frame-time test (`<= 33ms` median on BLU B160V, `<= 16.6ms` on Moto G, `0` shader/GL errors). |
| **UE4: Touch Planning Pawn, Bezier Routes & PiP Loupe** | Build `ATacPlanPlanningPawn` (`Observation`/`Routing`/`TapIn` Enhanced Input FSM, `0.28s` hold, Catmull-Rom spline ribbon, wall-graze repair, `LandmarkCycler`, `FofConeGizmo`, `GhostPreview`), `USceneCaptureComponent2D` drag-only PiP loupe, and gamepad D-Pad mapping. | **UECP-05:** Automated touch-raycast & multi-floor cell alignment tests pass across 3 portrait resolutions; USER device feel verification on Android. |
| **UE5: CommonUI C4I Screens, Progression & Audio** | Implement C++ `UCommonActivatableWidget` screens (`Splash`, `Title`, `Campaign`, 5-tab `MissionPrep`, `Armory`/`Doctrine`, `Replays`, `MapEditor`, `Settings`, `AarScreen` + translucent `ReplayScrubber`), `TPSAVE1` JSON save, `en.json` localization, and `UTacPlanAudioSubsystem` (breach ducking + heartbeat LPF + voice pool). | **UECP-06:** Full campaign loop OP-01 → Prep → Plan → Execute → AAR → Save Replay → Watch/Scrub passes cleanly on Moto G 2025 (`0` errors). |
| **UE6: Tap-In Override, Pass-and-Play & LAN UDP 7600** | Implement `UTacPlanLanSubsystem` (`FSocket` non-blocking UDP `7600`), `CommitReveal` SHA-256, `PeerPlan`, `TwoPlayerScreen` (Co-Op, PvP Breach, Extraction Skirmish, Blind Timer, Fair Play), and floor-carrying Tap-In with release resume. | **UECP-07:** Automated two-process localhost UDP `7600` test (`5/5` cases) passes in `ctest` + live two-device Wi-Fi match verified with matching terminal hashes. |
| **UE7: Profiling, Thermal Integration & Release Packaging** | Wire `FAndroidMisc::GetThermalState()` into `UTacPlanSimSubsystem`, profile memory (`< 1.0 GB` RSS on 2–3 GB devices via `memreport`), audit shipping `.aab` with `tools/audit_android_artifact.py` (`PT_LOAD = 0x4000`), sign with USER-owned keystore outside repo. | **UECP-08:** All `ctest` + Unreal Automation gates green; release `.aab` passes 16 KB ELF, signature, and on-device soak checks. |

---

## 5. Honest Go / No-Go Guidance for Unreal Engine `5.6+`

- **Choose Unreal Engine `5.6+` IF:** You want to elevate **TacPlan Shooter** into a flagship **PC / Steam Deck / Console / High-End Tablet** 3D tactical title (dynamic lighting, multi-story photoreal interiors, destructible walls, Steam Workshop mods) while keeping mid/modern Android (`4+ GB` RAM, Adreno/Mali/Snapdragon/Dimensity) as a companion target.
- **Avoid Unreal Engine `5.6+` IF:** Your #1 target is **sub-35 MB APK size and buttery 60 FPS on entry-level `2 GB` `PowerVR GE8300` Android phones** (`BLU B160V`) with rapid daily solo/AI-agent iteration — for that goal, **Unity 6 (`MASTER-PLAN-UNITY6-MIGRATION.md`)**, **Defold 1.10**, or **Godot 4.7.2 + Rust `tacplan-sim` GDExtension** will outperform Unreal by 2×–5× on build velocity, RAM headroom, and APK footprint.
