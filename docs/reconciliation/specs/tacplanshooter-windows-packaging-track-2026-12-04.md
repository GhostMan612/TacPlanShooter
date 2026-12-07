# TacPlanShooter — Windows Desktop Packaging Lens, 2026-12-04

**Repo:** GhostMan612/TacPlanShooter (public, Godot 4)
**Baseline:** remote `main` `8a028cae5c8458f8d8e18a2f4be44a6c8d45ff95` (5 Dec 2026, "Merge pull request #22", chore/hygiene)
**Lens:** Windows Desktop Packaging handbook notes, `~/workspace/research_notes/windows-desktop-packaging-master-handbook-notes.md` (922 lines) — Pack 6 Godot export, Pack 8 GH Releases, Pack 9 release.yml shape.
**Method:** 3 parallel tracks, all remote-only (`gh api` / `gh` CLI reads). The local clone was not opened, no git command ran inside it, nothing executed from it. No PRs opened, nothing pushed. Baseline moved once during the tracks (PR #22 merged mid-review, `d998867` → `8a028ca`); all findings re-verified at `8a028ca`. At write time: 0 open PRs, only branch `main`.
**Out of scope (do not re-report):** the Dec 4 adversarial audit's 24 MAJOR / 66 minor findings and the vault-path / load-check fixes (PR #10/#11) — this track covers only packaging-lens findings not already covered.

## Decision flag — read first (D0)

`blueprints/CHANGELOG.md:515` (Session 2c, 25 Aug 2026) records a locked-in user clarification: **"this is an Android deliverable, full stop. … No Windows target exists anywhere."** The Windows script target (`tools/build_release.ps1:1,34`) and the handbook's Godot export example postdate that call, and no reversal was found in the files read. Every PR plan below is build-ready, but **Glenn must confirm the August scope is lifted before any of them merges** — otherwise the Windows packaging work contradicts a recorded user decision.

## Governing corrections (from the handbook notes, §11)

- **Correction #1 — `windows-latest` + `Visual Studio 17 2022` fails on today's runners.** `windows-latest` now resolves to the VS 2026 image, which has no VS 2022 instance for that generator. Copy the job shape, never the runner pin; pin `windows-2022` or move the generator to VS 2026. (Pure-Godot jobs need no VS generator at all — the pin still matters because `windows-2022` carries Inno Setup 6, signtool, dumpbin.)
- **Correction #2 — tag-pinned actions.** The book's examples (`actions/checkout@v4`, `azure/trusted-signing-action@v0.5.0`) contradict Glenn's recorded git-cicd Pack 3 decision: re-pin every action to a full 40-char SHA. No SHA values are invented in this file — SHAs are resolved at build time from the action repos' current releases.

## Findings (12)

### W1 — No "Windows Desktop" preset; the book's export command fails as written (MAJOR)

`export_presets.cfg` (43 lines) has exactly one preset: `[preset.0]` (:12), `name="Android"` (:14), `platform="Android"` (:15), `runnable=true` (:16), `export_filter="all_resources"` (:18), `include_filter="data/maps/*.json"` (:19), `exclude_filter="tests/*, tools/*, blueprints/*, docs/*"` (:20), `export_path="builds/TacPlan-debug.apk"` (:21); options (:27–43) arm64-v8a only, blank keystore fields, `package/unique_name="com.tacplan.game"` (:40). `export_presets.cfg.example` is Android-only too. The book's `godot --headless --export-release "Windows Desktop" "dist/TacPlanShooter.exe"` fails on the unknown preset name until a `[preset.1]` exists.

### W2 — `tools/build_release.ps1` already calls the missing preset; .pck unhandled; version hardcoded (MAJOR)

`:1` `ValidateSet` includes `"windows"`; `:34` `Build "Windows Desktop" "builds\TacPlan-1.0.0-release.exe"` — `-Target windows` / `-Target all` fails today (preset not found → `Build()` throws, :24). **Path conflict:** the script writes `builds\TacPlan-1.0.0-release.exe`, the book writes `dist/TacPlanShooter.exe` — the PR must pick one (recommend `dist/` per Pack 1 staging). **.pck:** a Godot 4 Windows export emits `.exe` **plus** a same-basename `.pck`; the script hashes only the `.exe` and never mentions the `.pck` — a bare `.exe` without its `.pck` does not run. **Version hardcoded:** output filenames embed `1.0.0` (:42–44); `project.godot:13` also hardcodes `config/version="1.0.0"` — the tag is not the version source of truth anywhere. Corrected already by PR #22 (Godot path now 4.7.2, `:12`, `:23`, `C:\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe`) — the stale-4.0 drift is closed; the items above are not. Windows branch needs no signing vars (`SigningVars` only for Android, :29–33).

### W3 — No release.yml; zero GitHub Releases; two orphan SemVer tags (MAJOR)

`.github/workflows/` contains exactly two files: `headless-ci.yml`, `mp-lobby-ci.yml`. Zero hits for `release.yml` anywhere (code search, 0 results). The `releases` API returns 0 objects. Tags exist with no Release attached: `v1.0.0` (annotated tag `c69b8f2`, commit `d8f52003`, 27 Nov 2026, "finalize v1.0.0") and `v1.0.0-rc1` (annotated tag `5f4e12e`, commit `28cb5f7f`, 26 Nov 2026). `v1.0.0` is 83 commits behind current main — the tags predate the reconciliation wave and were never published. Per Pack 8 these tags must never be overwritten or retrofitted; the first real release ships a new tag (e.g. `v1.0.1` or `v1.1.0`, Glenn's call).

### W4 — No SHA256SUMS, no download-back verification anywhere (MAJOR)

Code search for `SHA256SUMS`: 0 hits. No download-back verify step exists in any workflow, tool, or doc. The 17 `sha256` hits in the repo are all game-data integrity, not release checksums: replay-manifest digests (`blueprints/WO-REPLAY-MANIFEST-PORTABILITY.md:24,33-34`), save-envelope digest (`blueprints/MASTER-PLAN-REA-WAVE2.md:38`, `TPSAVE1` SHA-256 envelope), in-sim hashing (`scripts/sim/deterministic_rng.gd`, `tactical_plan_schema.gd`). `tools/build_release.ps1` prints `"$out <bytes> bytes SHA256=$hash"` to stdout only — no `SHA256SUMS.txt` is written, no ZIP is made, no download-back check exists.

### W5 — CI installs no export templates (MAJOR)

Both workflows download only `Godot_v4.7.2-stable_linux.x86_64.zip` (`headless-ci.yml:22–28`, `mp-lobby-ci.yml:14–18`); no `.tpz` anywhere. Windows templates ship in the standard package — verified via the release API: `Godot_v4.7.2-stable_export_templates.tpz` exists in the 4.7.2-stable assets. Even with a preset, CI export fails until a template-install step is added. The export step itself needs no Windows runner (the Linux headless binary + templates can export Windows); a Windows runner is only needed for signtool / Inno / Sandbox, out of scope for v1.

### W6 — CI produces no downloadable artifacts at all (minor)

Neither workflow has any `actions/upload-artifact` step — zero artifact uploads, zero retention. Both are log-only test gates on `ubuntu-latest`. So the Pack 8 gap is two steps, not one: CI artifact → published Release does not exist because there is not even a CI artifact.

### W7 — WinGet: zero footprint (minor)

Code search for `winget`, `wingetcreate`, `microsoft/winget-pkgs`: 0 hits each. No package identifier exists anywhere; a first submission would be a new public listing (suggested identifier `GhostMan612.TacPlanShooter`, availability unverified — Glenn's call, deferred).

### W8 — No Windows packaging of any kind; no app icon (minor)

585-file tree scan: no `dist/`, `.iss`, WinGet manifest, MSIX, `.wsb`, or `release.yml`; only two workflows exist. No root `icon.svg` / `icon.ico` (only `assets/icons/*.svg` game icons) — the preset's `application/icon` stays blank for v1.

### W9 — `.gitignore` gap (minor)

`:19` `builds/`, `:20` `*.apk`, `:22` `*.aab` — no `dist/`, `*.exe`, `*.pck`. Partial mitigation: `headless-ci.yml:67` binary-hygiene gate rejects tracked `*.exe`, but only after the fact in CI.

### W10 — Release docs are Android-only; one false claim (minor)

`docs/` has one release file, `docs/RELEASE-SIGNING.md` (Android keystore only); `docs/store/` holds only `PLAY-STORE-LISTING.md`. No Windows release/packaging doc exists. `docs/RELEASE-SIGNING.md:9` claims the script "verifies with `apksigner verify` / `jarsigner -verify`" — no such call exists in `tools/build_release.ps1`.

### W11 — All 3 action pins are tag-pinned: correction #2 is violated (minor, process)

| Workflow | Line | Statement | Pin |
|---|---|---|---|
| `.github/workflows/headless-ci.yml` | 13 | `uses: actions/checkout@v4` | TAG-pinned |
| `.github/workflows/headless-ci.yml` | 18 | `uses: actions/cache@v4` | TAG-pinned |
| `.github/workflows/mp-lobby-ci.yml` | 11 | `uses: actions/checkout@v4` | TAG-pinned |

3 of 3 `uses:` lines in the repo (100%) are tag-pinned, contradicting Glenn's recorded SHA-pin decision. Every action in any new workflow — including a future `release.yml` and any `azure/trusted-signing-action` use — must be pinned to a full 40-char SHA from day one, and the three lines above must be re-pinned (two distinct SHAs: `actions/checkout` and `actions/cache` are separate repos).

### W12 — Godot binary downloaded via unpinned curl, no checksum (minor)

Both workflows download the Godot 4.7.2 Linux headless binary via an unpinned `curl` from a release URL with no checksum verification (`headless-ci.yml:22–28`, `mp-lobby-ci.yml:14–18`). Flagged only; outside the corrections scope proper, but the same supply-chain instinct as correction #2 — pin the download (checksum or release-asset hash) when the export job is added.

### Notes (not findings)

- **N1 — Portrait display default.** `project.godot:11` name "TacPlan Shooter", `:13` version "1.0.0", `:12` main scene `res://scenes/splash.tscn`; portrait-mobile display (1080×1920, orientation=1) — a Windows build opens portrait by default. Runtime follow-up, not a preset blocker.
- **N2 — Correction #1 is NOT currently violated.** Both workflows are `runs-on: ubuntu-latest` (`headless-ci.yml:10`, `mp-lobby-ci.yml:9`); zero `-G "Visual Studio ..."` generator strings in either file (grep-confirmed). The correction is latent: it bites the moment any plan below adds a Windows job — any `release.yml` / Windows export job must use `runs-on: windows-2022` (or a VS 2026 generator), never `windows-latest` + `Visual Studio 17 2022`.
- **N3 — `submodules: recursive` present in both workflows** (`headless-ci.yml:15`, `mp-lobby-ci.yml:13`) — the Dec 4 audit's m65 flag; presence confirmed, not re-audited. Folded into PR-P3 below.
- **N4 — Signing decision is open (D1).** No signing certificate, config, or secret exists anywhere. Azure Trusted Signing (~$10/mo, OIDC) vs SignPath (free for OSS — TacPlanShooter is public) vs staying unsigned. Everything below is built to work unsigned first (SHA-256 + docs); signing is a later step and blocks WinSparkle/Velopack, not the Release itself.

## PR plans (3, sequenced — none opened)

### PR-P1 — Windows Desktop export preset + release packaging script (via API PR)

Fixes W1, W2 (preset + script legs), W5, W8 (partial: preset), W9, W10 (docs leg).

**Files:**
1. `export_presets.cfg` — append `[preset.1]` "Windows Desktop" (sketch below). Author in the Godot 4.7.2 editor; Android `[preset.0]` byte-identical after.
2. `export_presets.cfg.example` — mirror the same `[preset.1]`.
3. `tools/build_release.ps1` — `:34` → `Build "Windows Desktop" "dist\TacPlanShooter.exe"`; add `New-Item dist -Force` beside `:14`. Fix the `RELEASE-SIGNING.md:9` mismatch one way or the other (add the verify calls or correct the doc — do not leave it).
4. New `tools/package_windows_release.ps1` (param: version) — renames `dist/TacPlanShooter.exe` + its `.pck` to `TacPlan-<version>-win64.{exe,pck}`, zips both with `Compress-Archive`, writes `SHA256SUMS.txt` in the book's Pack 8 format (`"<hash> <name>"`, ASCII) for the ZIP, prints hashes. Used by CI and locally.
5. `.gitignore` — add `dist/`, `*.exe`, `*.pck`.
6. New `docs/WINDOWS-EXPORT.md` (short) — template install, the book's export command, SHA-256 verify (`Get-FileHash` / `certutil -hashfile`), unsigned-first status, signing decision pending (D1).

**Preset sketch** (target values; editor-generated output is authoritative — do not hand-type option keys blind):
```ini
[preset.1]
name="Windows Desktop"
platform="Windows Desktop"
runnable=true
dedicated_server=false
custom_features=""
export_filter="all_resources"
include_filter="data/maps/*.json"
exclude_filter="tests/*, tools/*, blueprints/*, docs/*"
export_path="dist/TacPlanShooter.exe"
encryption_include_filters=""
encryption_exclude_filters=""
encrypt_pck=false
encrypt_directory=false
[preset.1.options]
custom_template/debug=""
custom_template/release=""
debug/export_console_wrapper=0
binary_format/embed_pck=true
binary_format/architecture=0
texture_format/s3tc_bptc=true
texture_format/etc2_astc=false
codesign/enable=false
codesign/timestamp=true
codesign/timestamp_server_url=""
codesign/digest_algorithm=1
codesign/description=""
codesign/custom_options=PackedStringArray()
application/icon=""
application/product_name="TacPlan Shooter"
application/file_version="1.0.0.0"
```
Grounding: header/filter fields mirror the in-repo Android preset; option keys corroborated by three independent Godot 4.3+ sources. Load-bearing choice: `embed_pck=true` → single-file exe (if false, a sibling `.pck` is required and a bare-`.exe` existence check would pass on an incomplete artifact). Verify-from-editor: `binary_format/architecture` spelling (int `0` vs string `"x86_64"` — sources disagree), `debug/export_console_wrapper` (editor default `1`; `0` = no console window on release), whether `application/file_version` / `product_name` exist in 4.7.2's preset.

**Acceptance criteria:**
- `godot --headless --path . --export-release "Windows Desktop" "dist/TacPlanShooter.exe"` (4.7.2 + matching templates) exits 0, produces a non-empty exe, launchable with no separate `.pck`.
- `tools/build_release.ps1 -Target windows` succeeds on Glenn's Windows machine and prints a SHA-256.
- `git status` after a local Windows export shows no new tracked files.
- Preset diffed against editor-generated output; `name=` exactly `"Windows Desktop"`.
- No secrets in the preset; no workflow file in the PR.
- **Blocked on D0:** do not merge until Glenn confirms the August Android-only scope is lifted.

### PR-P2 — Tag-triggered release.yml (Glenn applies in browser/laptop — workflow files 404 via the git data API)

Fixes W3, W4, W5, W6 (publishing leg). Depends on PR-P1 (preset + packaging script).

**File:** new `.github/workflows/release.yml`. Job-shape sketch (Pack 9 shape, both corrections applied — `windows-2022` pin, every action SHA-pinned; SHAs resolved at build time from the action repos' current releases, recorded in the PR body — no SHA values invented here):
```yaml
on:
  push: { tags: ["v*.*.*"] }
  workflow_dispatch: {}          # dry-run without minting a tag
jobs:
  package-windows:
    runs-on: windows-2022        # NOT windows-latest: VS 2026 image breaks the book's pin; windows-2022 carries Inno Setup 6, signtool, dumpbin
    permissions: { contents: write }
    steps:
      - uses: actions/checkout@<40-char SHA>     # resolve at build time; submodules: recursive
      - name: Install Godot 4.7.2 + export templates
        run: |  # download Godot_v4.7.2-stable_win64.exe.zip + export_templates.tpz from godotengine/godot 4.7.2-stable; cache both; install templates to %APPDATA%\Godot\export_templates\4.7.2.stable\
      - name: Import pass
        run: godot --headless --path . --editor --quit   # mirrors CI import passes; writes class cache
      - name: Export Windows Desktop
        run: godot --headless --path . --export-release "Windows Desktop" dist/TacPlanShooter.exe
        # emits dist/TacPlanShooter.exe (+ .pck alongside unless embed_pck=true)
      - name: Smoke — exported build boots
        run: |  # launch the exported .exe, assert it reaches the splash screen log marker, then quit; exact marker pinned at build time from tests/release_readiness_harness.gd (no --self-test flag is verified to exist — do not invent one)
      - name: Package + checksums
        shell: pwsh
        run: |  # $v = "${{ github.ref_name }}".TrimStart('v'); tools/package_windows_release.ps1 -Version $v
      - name: Publish GitHub Release
        run: |  # gh release create "${{ github.ref_name }}" dist/TacPlan-<v>-win64.zip dist/SHA256SUMS.txt --title "<tag>" --generate-notes
        # gh release create fails if the release already exists — enforces Pack 8 "never overwrite a SemVer tag"
      - name: Download-back verify (Pack 8 step 3)
        shell: pwsh
        run: |  # gh release download "${{ github.ref_name }}" -p "*.zip" -D tmp_verify\ --clobber; compare (Get-FileHash tmp_verify\*.zip).Hash to the local ZIP hash AND to the SHA256SUMS.txt entry; fail the job on any mismatch
```
Deliberately out of PR-P2 (later steps, Glenn's calls): code signing (D1 — plan works unsigned first); WinGet submission (`wingetcreate update`, after the first Release is live); Inno Setup installer (book's `/VERYSILENT` gate — ZIP-only for v1); auto-updater (WinSparkle/Velopack — downstream of signing).

**Lighter alternative (if the full Release is too much for v1):** a separate `.github/workflows/windows-export.yml` on `ubuntu-latest`, SHA-pinned actions only — download the 4.7.2 headless zip + `Godot_v4.7.2-stable_export_templates.tpz`, install to `~/.local/share/godot/export_templates/4.7.2.stable/`, run the book's export command, assert the exe exists and is non-empty, upload artifact + SHA-256. Export-only CI; the Release publishing still waits for PR-P2. (The export step needs no Windows runner — Linux headless + templates can export Windows.)

**Acceptance criteria:**
- Pushing `v*.*.*` creates a GitHub Release containing `TacPlan-<version>-win64.zip` + `SHA256SUMS.txt`; job green end-to-end including the download-back hash match.
- ZIP contains both `.exe` and `.pck` (or a single exe when `embed_pck=true`); the extracted build boots on the clean `windows-2022` runner (smoke step).
- Re-pushing the same tag fails safe without mutating the published Release or its hashes.
- Every action in `release.yml` is pinned to a full 40-char SHA (resolved at build time, recorded in the PR body); `runs-on: windows-2022`.
- No `.github/workflows/*` file is in the API PR — that file arrives only via Glenn's browser/laptop, and the PR body says so.

### PR-P3 — SHA re-pin + drop `submodules: recursive` (Glenn applies in browser/laptop — workflow files 404 via the git data API)

Fixes W11, N3 (and the Dec 4 audit's m65, presence confirmed here).

**Files:** `.github/workflows/headless-ci.yml` (`:13` `actions/checkout@v4` → SHA, `:18` `actions/cache@v4` → SHA, `:15` drop `submodules: recursive`), `.github/workflows/mp-lobby-ci.yml` (`:11` `actions/checkout@v4` → SHA, `:13` drop `submodules: recursive`). Resolve each tag to its current commit SHA at build time (two distinct SHAs — `actions/checkout` and `actions/cache` are separate repos); record them in the PR body. With no `.gitmodules` and no gitlinks the `submodules: recursive` lines are currently no-ops — dropping them makes "no submodules" structural.

**Acceptance criteria:** both workflows green after the edit; zero `uses:` lines with `@v` tags repo-wide; zero `submodules: recursive` lines repo-wide.

## Suggested order

D0 (Glenn confirms the Android-only scope is lifted) → PR-P1 (preset + scripts, API) → PR-P2 (release.yml, browser) → PR-P3 (re-pin, browser; can ride with P2's browser session). WinGet submission and signing (D1) wait for the first live Release.

## Track working files

- Track 1 full write-up: `~/workspace/tacplan-packaging-track1/track1-windows-export-gap-report.md`
- Track 3 workflow copies (HEAD `d998867`): `~/workspace/tacplan-track3-headless-ci.yml`, `~/workspace/tacplan-track3-mp-lobby-ci.yml`
