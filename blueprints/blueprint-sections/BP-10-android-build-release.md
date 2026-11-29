# BP-10 — Build & Release Engineering (Android Export & Studio Handoff)
> Status: 🔄 ACTIVE — Route A default (S3); Route B blocked · Gates: CP-100 🔄 (hygiene passed) CP-101 ⬜ USER · Source: blueprint (mobile targets) + RULES §2 division of labor

**Shipped S2c/S3:** `export_presets.cfg` at repo root (Android, ARM64-only, portrait, `com.tacplan.game`, `use_gradle_build=false` Route A default, debug export to `builds\TacPlan-debug.apk`) + `docs\BUILD-IN-ANDROID-STUDIO.md` (Route A direct-export walkthrough, `adb.exe install`, CP-030 1–7 feel-test script, Route B blocker diagnostics).

## Iron rule
The AGENT never builds binaries. The USER exports/tests locally against SDK `C:\android\sdk` (Route A direct Godot export now; Route B in **Android Studio** once unblocked). Agent deliverables: parse-clean source + handoff instructions.

## Pipeline
1. **Export presets** (`export_presets.cfg` at repo root — GITIGNORED, may hold signing refs):
   - Android preset: package id per D-010 (`com.tacplan.game`), orientation per D-009 (portrait=1), ARM64, Route A (`gradle_build/use_gradle_build=false`) by default.
   - Debug keystore lives outside the repo at `C:\android\keystores\tacplan-debug.keystore` (never committed, RULES §1.2).
2. **Route A (default, active):** Godot exports directly via prebuilt `android_debug.apk` template (`%APPDATA%\Godot\export_templates\4.0.stable\`) — requires no JDK or Gradle.
3. **Route B (Gradle build template — currently BLOCKED):**
   - Godot 4.0's `android\build\` template pins **Gradle 7.4**, **AGP 7.2.1**, **Kotlin 1.7.0**, **Java 11**, **compileSdk / targetSdk 32**, **buildTools 32.0.0**, and **NDK 23.2.8568313**.
   - Local environment has **JDK 25** (`C:\android\Android Studio\jbr`; `C:\Program Files\Android\Android Studio\jbr` is missing `lib\jvm.cfg`), SDK platforms `24/31/33–37`, build-tools `34–37`, and NDK `27–30`. Gradle 7.4 cannot run on JDK 25, and API 32 / build-tools 32 / NDK 23 are missing.
   - Unblock later by installing JDK 11/17 + platform 32 + build-tools 32.0.0 + NDK 23.2.8568313, or by deciding on a Godot upgrade (4.0 → 4.x). When unblocked, open `android\build` (not `android\`) in Android Studio.
4. Device install via `C:\android\sdk\platform-tools\adb.exe install -r "C:\TacPlan Shooter\builds\TacPlan-debug.apk"`.

## Handoff doc contract (docs\BUILD-IN-ANDROID-STUDIO.md)
Written by agent, updated whenever export-affecting settings change:
- Exact expected first-sync behavior (downloads, NDK components)
- Common failure table (SDK location mismatch → local.properties fix; gradle cache warmup)
- What to paste back to agent on failure: full Gradle/logcat excerpt

## Verification gates
- CP-100 hygiene: presets valid; `git ls-files "*.keystore"` empty; android\ template untracked.
- CP-101 device boot: APK installs, boots to planning screen on physical device (USER report verbatim into CHANGELOG).

## Release checklist (future)
- Version bump protocol, changelog tag, signed AAB flow (user-owned), Play listing assets — deferred until M10 exit.

## Decision Log
| ID | Decision | Rationale |
|----|----------|-----------|
| D-016 | export_presets.cfg gitignored | sibling-project secrets law; presets carry keystore references |
