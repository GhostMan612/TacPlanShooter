# PF-J WAV reimport — laptop spec (split out of PR #TBD)

> **Addendum 6 Dec 2026 (PF-J wave-2 resume):** PR #36 now also dedupes
> 10 of the 14 already-imported files listed in §1 below
> (`sfx_ui_blip_02..04`, `sfx_ui_squelch_02..08` + their `.import`
> sidecars — byte-identical to the kept `blip_01`/`squelch_01`
> canonicals; head `6fd7e65`). On the PR head there are **19 WAVs,
> 4 of which carry `[params]`** (`blip_01`, `sfx_ui_heartbeat`,
> `squelch_01`, `sfx_ui_squelch_strong`). The 15-file reimport set in
> §1 is unchanged, and the steps below are unaffected (they only ever
> touch those 15) — just don't expect the 10 deleted `.import` files
> to exist when you look for them.

**Status:** NOT landed in the PF-J dedupe PR. No Godot binary exists on the
build VM (`which godot` empty; no snap/flatpak/`/usr/local`/`/opt` binary),
and the execution-risk hold forbids running anything against the local clone.
The dedupe half of PF-J landed without this half; this spec is the deliverable
for the reimport half. Do NOT hand-edit `.import` `[params]` to fake it.

**Repo:** GhostMan612/TacPlanShooter, base `main` `8f9d65a` (PF-J branch
`fix/dedupe-assets`, PR #36 — https://github.com/GhostMan612/TacPlanShooter/pull/36).

## 1. Current state (verified on main `8f9d65a`, 6 Dec 2026)

29 WAV files under `assets/audio/`, all mono, 22,050 Hz, 16-bit (audit §5).
Their `.import` files are now SPLIT — the audit's "all 29 lack `[params]`"
(P-m7, written against `6738487`) is stale:

- **14 already editor-imported** (carry a real `[params]` section and a
  `.sample` remap destination). Do NOT touch these:
  `sfx_ui_blip_01`, `sfx_ui_blip_02`, `sfx_ui_blip_03`, `sfx_ui_blip_04`,
  `sfx_ui_heartbeat`, `sfx_ui_squelch_01` … `sfx_ui_squelch_08`,
  `sfx_ui_squelch_strong` (all under `assets/audio/`, `.wav.import`).
  Reference shape (from `sfx_ui_blip_01.wav.import`):
  `path="res://.godot/imported/sfx_ui_blip_01.wav-3e80ce76f1c6b4c2629ee7ebbb01a1de.sample"`,
  `[params]` `force/8_bit=false`, `force/mono=false`, `force/max_rate=false`,
  `force/max_rate_hz=44100`, `edit/trim=false`, `edit/normalize=false`,
  `edit/loop_mode=0`, `edit/loop_begin=0`, `edit/loop_end=-1`,
  `compress/mode=0`, `uid="uid://3s4msd3t4gn3"`.
- **15 still un-imported** (only `[remap]` + `[deps]`, remap path
  `res://.godot/imported/<name>.wav.vorb`, hand-made-looking uid such as
  `uid="uid://audiobgm_caution_pulse.wav"`). These are the reimport set:
  `bgm_caution_pulse`, `bgm_combat_alert`, `bgm_stealth_pad`,
  `sfx_alert_sting`, `sfx_breach_c4`, `sfx_dirt_debris`, `sfx_door_locked`,
  `sfx_flashbang`, `sfx_glass_break`, `sfx_gocode_chime`, `sfx_gun_loud`,
  `sfx_gun_suppressed`, `sfx_heartbeat`, `sfx_radio_squelch`, `sfx_ui_blip`
  (all under `assets/audio/`, `.wav` + `.wav.import`).

## 2. Steps (Windows laptop, Godot 4.7.2-stable)

Per repo `AGENTS.md`: Godot 4.7.2-stable at
`C:\godot\4.7.2\Godot_v4.7.2-stable_win64_console.exe`.

1. Check out the PF-J branch (`fix/dedupe-assets`) on the laptop; confirm
   `git status` clean and `git log --oneline -1` is the PF-J head.
2. Open the project in the Godot 4.7.2 editor (GUI) or run a headless editor
   import **twice** (repo AGENTS.md G16: a brand-new `class_name` referenced
   by existing scripts fails ONE headless import — run the import twice
   before judging):
   `Godot_v4.7.2-stable_win64_console.exe --headless --path . --editor --quit`
   (run twice). This regenerates `.godot/imported/` and rewrites the 15
   `.import` files from the real importer.
3. `git status --short` — expect changes ONLY to the 15 `.wav.import` files
   listed in §1. If the editor also rewrites any of the 14 already-done
   `.import` files, or any `.import` outside `assets/audio/`, stop and
   report the extra diffs — do not commit them blindly.
4. Verify each of the 15 now carries a `[params]` section and a `.sample`
   remap destination (not `.vorb`). Verify the WAV files themselves are
   byte-identical (`git status` must show no `.wav` modifications).
5. Record the import mode in the PR body / commit message: read
   `compress/mode` from a regenerated file. Audit correction C5 says QOA is
   the 4.7.2 WAV default; the 14 already-done files show `compress/mode=0`
   as written by the editor — record what the editor actually wrote for
   these 15, do not assert a mode from memory.
6. Run the gates on the laptop (or let CI run them on the PR):
   `python3 tools/verify_assets.py --game` (must PASS) and the headless
   `tests/ui_audio_smoke.gd` step (must PASS). No audio behaviour change is
   expected: same 29 WAV files, same mix rates (mono 22,050 Hz 16-bit).
7. Commit ONLY the 15 regenerated `.import` files (explicit paths, per repo
   `AGENTS.md` — never `git add -A`), push to the PF-J branch, and note the
   new head SHA + the recorded import mode in the PF-J PR body.

## 3. What NOT to do

- Do NOT hand-write `[params]` sections or `.sample` paths into the 15
  files. A stock editor import writes those records; hand-editing fakes
  provenance and is exactly what P-m7 was filed about.
- Do NOT reimport the 14 already-done files (no-op churn, risks diff noise).
- Do NOT change any `.wav` content, mix rate, loop mode, or bus routing —
  this is a provenance fix (P-m7), not an audio change (M3 placeholder tones
  are explicitly out of scope).

## 4. Acceptance (PF-J plan, reimport half)

- All 29 `assets/audio/*.wav.import` files carry `[params]`.
- `tools/verify_assets.py --game` passes; `tests/ui_audio_smoke.gd` passes.
- No audio behaviour change (same 29 files, same mix rates).
- Import mode (QOA default per C5, as actually written by the 4.7.2 editor)
  recorded in the PR body.
