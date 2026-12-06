# Windows Export — TacPlan Shooter

Windows Desktop build for Godot 4.7.2. The export preset is `Windows Desktop`
(`export_presets.cfg`, `[preset.1]`); the Android preset (`[preset.0]`) is untouched.
A future release Android preset takes `[preset.2]`.

## Prereqs

- Godot 4.7.2 + matching export templates installed. In the editor:
  **Editor → Manage Export Templates → Download and Install**.
  (Headless/CI: download `Godot_v4.7.2-stable_export_templates.tpz` from the
  4.7.2-stable release and install it into the templates folder.)
- No Windows-only tooling is needed to export: the Linux headless binary plus
  templates can export Windows. Signing tools (signtool) are not used in v1.

## Export

From the repo root:

```powershell
godot --headless --path . --export-release "Windows Desktop" "dist/TacPlanShooter.exe"
```

Or the wrapper (runs the asset gate + headless test harnesses first, then exports):

```powershell
powershell -File tools/build_release.ps1 -Target windows
```

The preset sets `binary_format/embed_pck=true`, so the export is a **single
`.exe`** — there is no sibling `.pck` to ship. If you ever export with
`embed_pck=false`, the `.exe` will not run without its same-basename `.pck`
next to it.

## Package a release ZIP

```powershell
powershell -File tools/package_windows_release.ps1 -Version 1.0.1
```

Renames the export to `TacPlan-<version>-win64.exe` (and its `.pck`, if one
exists), zips it as `TacPlan-<version>-win64.zip`, and writes
`dist/SHA256SUMS.txt` (`"<hash> <name>"`, ASCII) for the ZIP. `dist/`,
`*.exe`, and `*.pck` are gitignored — `git status` after an export shows no
new tracked files.

## Verify a download

```powershell
(Get-FileHash dist\TacPlan-<version>-win64.zip -Algorithm SHA256).Hash
```

Compare against the `SHA256SUMS.txt` entry for the ZIP, or on any Windows
machine without PowerShell:

```cmd
certutil -hashfile dist\TacPlan-<version>-win64.zip SHA256
```

## Signing status — unsigned first

v1 ships **unsigned**. Windows SmartScreen will warn on first run; that is
expected until signing lands. The signing decision (D1: Azure Trusted Signing
vs SignPath vs staying unsigned) is still open — see the packaging track.
Nothing in this flow depends on a certificate: SHA-256 + this doc are the
v1 integrity story.
