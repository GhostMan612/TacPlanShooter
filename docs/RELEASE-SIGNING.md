# Release Signing — v1.0.0-rc1

Signing credentials are **never committed**. Generate a local keystore (USER-owned, outside the repo):

```
keytool -genkeypair -v -keystore $env:TPS_KEYSTORE_PATH -alias tacplan -keyalg RSA -keysize 2048 -validity 10000
```

Set env vars before release builds: `TPS_KEYSTORE_PATH`, `TPS_KEYSTORE_USER`, `TPS_KEYSTORE_PASS`, `TPS_KEY_PASS`.

Run `powershell -File tools/build_release.ps1 -Target android-aab` (or `-Target android-apk`). Output goes to gitignored `builds\TacPlan-1.0.0-release.aab`; the script prints the SHA-256 of the output file. It does not call `apksigner verify` / `jarsigner -verify` — verify the signature yourself before upload (e.g. `apksigner verify --verbose builds\TacPlan-1.0.0-release.aab`) or rely on the Play Console checks.

**Play Console checklist:** Target API 35/36, 16 KB page-size support. If the Console requires a newer NDK/API than Godot 4.7.2 provides, upgrade to a newer Godot LTS and re-run all headless gates before resubmission.
