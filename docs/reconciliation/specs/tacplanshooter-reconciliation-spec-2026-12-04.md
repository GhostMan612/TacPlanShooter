# TacPlanShooter reconciliation spec — for a local model to finish

**Repo:** GhostMan612/TacPlanShooter
**Audit:** `~/workspace/your_files/tacplanshooter-adversarial-audit-2026-12-04.md` (4 Dec 2026, main `314418c`; verdict NOT RECONCILED, 24 MAJOR + 66 minor, Session 21 drift)
**Wave:** 4–5 Dec 2026, Glenn's instruction: fix as much as possible from here, merge all green PRs, spec the rest.
**New main HEAD:** `673848774972a2ce8282f214e466b519ab5e11c9` (merge of PR #24, 5 Dec 2026)
**Local clone:** synced to `6738487`, clean, only branch `main`. Zero open PRs.
**Merge-commit CI on final main:** Headless 47483704569 SUCCESS, MP Lobby 47483704547 SUCCESS.
**Recursion re-verification (5 Dec):** 54/54 fix-marker checks pass against final main (script `~/workspace/tacplan-recon/recursion-check.sh`, log `recursion-check.log`); tarball grep for stale references to deleted classes/assets found only historical blueprint docs and intentional removal comments — no live code references. The three apparent failures in the first run were check artifacts (wrong `door` token vs `map.door_cells.has(cell)`; `MISSION_PERFECT` survives only in a removal comment; `try_advance_tick` lives in `scripts/autoload/sim_clock.gd`, not `scripts/sim/sim_clock.gd`).

## What merged (all 13 audit PRs)

| PR | Proposal | Head | Merge commit | PR-head CI (Headless / MP Lobby) |
|----|----------|------|--------------|----------------------------------|
| #14 | A — CI gate integrity | `cf08cf53` | `2553156a` | 47449297411 / 47449297422, 47449290983 |
| #13 | F — save integrity | `02d083f1` | `cb7bfa29` | 47452170087 / 47452165719 (+1 flaky re-run) |
| #12 | B — Android export presets | `59110043` | `f6518189` | 47454329893 / 47454324696, 47454329993 |
| #17 | E — doors/LOS/pathfinding | `c2510754` (rebased) | `d1059896` | 47465441990 / 47465437369, 47465442136 |
| #15 | J — wiring | `52413e08` (rebased, 3-way merge) | `a3aa768b` | 47465898546 / 47465892012, 47465898574 |
| #16 | H — dead classes | `554708b3` (rebased) | `6f03de26` | 47466343558 / 47466339664, 47466343636 |
| #18 | D — combat/ROE | `bae1454c` | `53ab002a` | 47471530090 / 47471526589, 47471529998 |
| #19 | C — determinism | `48a9da20` | `d8bc8f39` | 47474385709 / 47474385763, 47474334679 |
| #20 | G — save policy | `b9a9aa17` | `1b95bd1c` | 47476033081 / 47476030826, 47476032850 |
| #21 | I — dead assets | `ec5d47f8` | `d998867d` | 47477814842 / 47477780696, 47477814868 |
| #22 | L — hygiene | `7089b6e9` (rebased, 3-way merge) | `8a028cae` | 47478979790 / 47478973264, 47478979606 |
| #23 | K — audio buses | `18a90545` | `021038b9` | 47481162526 / 47481158494, 47481162512 |
| #24 | M — Session 21 reconciliation | `d432587a` (fix-up) | `67384877` | 47482785519 / 47482782198, 47482785669 |

Fix-ups inside the wave (already merged, for the record): PR-A follow-up (dead `filter/` + `icons/` dir refs, dynamic-prefix rule); PR-F follow-up (one-line type-inference fix in the harness); PR-E fix-up 1 (inverted `_is_wall` boolean — the audit's M18 fault survived the first build) + fix-up 2 (enemy AI opts into `through_doors=true`, a documented deviation — see S14); PR-M fix-up (one-token typo `loaders` → `leaders` in `scene_smoke.gd:265`).
Glenn's-call defaults adopted and recorded in PR bodies: PR-C random-per-mission seed, stored + shown in UI; PR-G bank independently-computed partial credit, split XP; PR-B debug keystore in CI, real keys never in repo; PR-J M7 remove dead BGM cues, wire emits, no new tones; PR-I M4/M5 wire-if-cheap else delete (per-item in PR #21); PR-L M2 bless hand-rolled pathfinder (Decision D-023, already existed); PR-M D1–D7 (see the rewritten WO).

## Audit corrections found during the build (the audit was wrong here)

- **M18 (PR-E):** the first build shipped the boolean inverted; the fix-up corrected it. The audit's fix direction was right, the builder's first implementation was not.
- **M14 frag faction check (PR-D):** misdiagnosed — frags are deliberately indiscriminate, pinned by `tests/determinism_harness.gd:511-550` (`hp_ok`: friendly in the blast takes `FRAG_DAMAGE`). Reverted; code comment records the pin. Hostage-KIA rule remains the guard.
- **m9 (PR-L):** "11 lines" is a stale undercount — the gate counted 368 comment lines in `scripts/` alone. Fixed by amending the rule (Decision D-COMMENTS-01), not by deleting comments.
- **M2 (PR-L):** the Decision already existed as D-023 in `blueprints/blueprint-sections/BP-04-navigation-pathfinding.md`; the audit's "no Decision recorded" was imprecise. Cited, not invented.
- **PR-G:** CI found a latent `UnitProfile.duplicate()` crash — `duplicate()` is a `Resource` method, `UnitProfile extends RefCounted`; the old `_show_result` already called it on first campaign completion with a fresh save. Fixed via `to_dict`/`from_dict` round-trip.
- **M23's six bare `"PASS"` markers:** exact lines in §S2 below (verified on final main).

## What could NOT be done from here — spec for the local model

Every item below needs Glenn's browser (workflow files), real audio, his devices, or a decision from him. Nothing here was attempted via the API: workflow files 404 on tree creation (token lacks workflow scope — verified 30 Nov with a no-op tree).

### S1 — Remove `|| true` from the harness lines in `headless-ci.yml` (audit M23, SPEC half)

- **Finding:** audit M23 — CI gates pass a harness killed mid-run; 32× `|| true` in `.github/workflows/headless-ci.yml`.
- **Exact change:** in `.github/workflows/headless-ci.yml`, delete ` || true` from the 28 harness-invocation lines (`timeout … ./bin/godot … | tee <log> || true`, lines 57–203 on final main: campaign_balance, release_readiness, parse_all, boot, scene_smoke, determinism, replay_manifest, hostage_roe, aaa_ai, rea_patterns, meta_progression, ui_polish_audit, map_validation, tileset_theme, ui_audio_smoke, map_editor, view3d_combat, fog_layer, simclock, w2_phase_a–e, cqb_tools, doctrine, view3d_fof, perf). **Keep** the 4 `kill … || true` / `wait … || true` cleanup lines (41, 42, 50, 51) — those are legitimate cleanup. Also audit `.github/workflows/mp-lobby-ci.yml` for the same pattern and fix it the same way if present.
- **Acceptance:** all gates still pass on a green head; a harness killed by `timeout` (or a step whose log lacks its marker) now fails its step instead of passing. Verify with a forced-failure probe (e.g. temporarily point one gate at a bad marker, confirm the step fails, revert).
- **How:** Glenn's browser or a token with workflow scope. Do NOT attempt via the git data API (404).

### S2 — Tighten the six bare `"PASS"` markers to RESULT lines (audit M23, SPEC half)

- **Finding:** audit M23 — six gates accept a bare `"PASS"` marker instead of a RESULT line.
- **Exact change:** in `.github/workflows/headless-ci.yml`, replace the marker argument on these six lines (final-main line numbers): `:90` determinism (`"PASS"` → `"[HARNESS] RESULT PASS"` — verify the determinism harness's actual RESULT line first), `:115` meta_progression, `:120` ui_polish_audit, `:125` map_validation, `:135` ui_audio_smoke, `:140` map_editor. Each replacement must match the RESULT line its harness actually prints (check the harness scripts under `tests/`).
- **Acceptance:** each of the six steps gates on its harness's RESULT PASS line; a log containing a stray `PASS` without the RESULT line fails the step. (Note: PR-A already hardened `tools/ci_gate.sh` to require a RESULT line when the marker is bare `"PASS"`, so this makes the workflow explicit rather than relying on the gate's fallback.)
- **How:** Glenn's browser or a token with workflow scope.

### S3 — Drop `submodules: recursive` from both workflows (audit m65)

- **Finding:** audit m65 (PR-L SPEC) — the checkout step still requests recursive submodules though the repo has none.
- **Exact change:** delete the `submodules: recursive` line in `.github/workflows/headless-ci.yml:15` and `.github/workflows/mp-lobby-ci.yml:13` (verified present on final main).
- **Acceptance:** lines gone; CI green on main; repo still has no `.gitmodules` and no gitlinks.
- **How:** Glenn's browser or a token with workflow scope.

### S4 — CI Android export job + real signing (audit M1, PR-B SPEC half)

- **Finding:** audit M1 — no Android export pipeline at all. PR-B shipped the buildable half: real `export_presets.cfg`, `docs/BUILD-IN-ANDROID-STUDIO.md` (Godot 4.7.2, Godot 4.5+ templates, OpenJDK 17, Build-Tools 35.0.1, `zipalign -c -P 16` verification), `.gitignore` fix.
- **Exact change:** add a CI export job (new workflow file or a job in `headless-ci.yml`) that installs the Godot 4.7.2 export templates, runs the export with `export_presets.cfg` using a **debug keystore generated in CI only**, and verifies the APK with `zipalign -c -P 16`. Release signing uses a real keystore stored as GitHub secrets — real keys must never enter the repo.
- **Acceptance:** export job green on main; an APK artifact is produced; `zipalign -c -P 16` passes; no secret or keystore file is committed (verify with a repo-wide grep for keystore material).
- **How:** workflow file — Glenn's browser or a token with workflow scope. Correction to record: 16 KB support landed in Godot 4.5, not 4.4 (verified against upstream godotengine/godot PR #106358; the handbook's 4.4 claim is wrong).

### S5 — Real recordings for the 29 placeholder WAVs (audit M3, PR-K SPEC)

- **Finding:** audit M3 — all 29 WAVs under `assets/audio/` are synthesized placeholder tones. PR-K wired `AudioStreamRandomizer` + named SFX/Music/UI buses around them; it did not replace them and synthesized nothing.
- **Exact change:** replace each file in place, same filename and path, no code changes needed (the Randomizer/bus wiring inherits automatically):
  `bgm_stealth_pad`, `bgm_caution_pulse`, `bgm_combat_alert` (loops); `sfx_gun_loud`, `sfx_gun_suppressed`; `sfx_breach_c4`, `sfx_flashbang`, `sfx_glass_break`, `sfx_dirt_debris` (footsteps), `sfx_door_locked`, `sfx_alert_sting`, `sfx_gocode_chime`, `sfx_radio_squelch`, `sfx_ui_squelch_01`–`08` + `sfx_ui_squelch_strong`, `sfx_ui_blip` + `sfx_ui_blip_01`–`04`, `sfx_heartbeat`, `sfx_ui_heartbeat` (all `.wav` under `assets/audio/`).
- **Acceptance:** (1) real recorded/mixed audio, not synth tones; (2) levels normalized, BGM loops click-free; (3) Randomizer/bus wiring untouched — new files inherit variation and routing; (4) listen gate CP-090 passes on device (BLU B160V). `tools/gen_placeholder_audio.ps1` must not be re-run for final audio; `tools/generate_tactical_audio.py` no longer exists.
- **How:** record/mix on Glenn's side (or a machine with audio tools); commit the WAVs normally.

### S6 — Device tests (Session 21 gates + export smoke)

- **Finding:** Session 21 gates (WO, rewritten in PR-M) require a debug APK + BLU B160V device test; PR-B's export docs are unverified on hardware.
- **Exact change:** install the debug APK from S4 on the BLU B160V, run the Session 21 device test (Route A APK per the WO), and the CP-090 listen gate for S5 audio.
- **Acceptance:** device test passes and is recorded (which build, which device, pass/fail per gate); any device-only failure is filed as a follow-up with logs.
- **How:** Glenn-side only. Nothing in this repo can be run from the VM (no Godot binary, no device).

### S7 — Snapshot / state hash omits the gas/damage/fog overlays; fog overlay is dead (audit m50)

- **Finding:** audit m50 (Track 5 minor) — `scripts/sim/sim_world.gd`: `gas_map`/`damage_map`/`fog_map` are mutated and decayed every tick, but `snapshot_data()` and `state_hash()` never include them. A snapshot taken after a smoke grenade restores without the gas; replay verification would pass despite the divergence. `fog_map` is never written anywhere except `reset_overlays` (`fill(255)`), so `overlay_get(&"fog", cell) >= 255` (`scripts/planning/planning_root.gd`) is always true and `== 0` (`scripts/ui/combat_status_strip.gd` — now under `tests/`) is never true. PR-C left this untouched.
- **Exact change:** either (a) include `gas_map`/`damage_map`/`fog_map` in `snapshot_data()` and `state_hash()` and wire real `fog_map` writes (fog of war actually updating it), or (b) delete the dead fog overlay and its readers if fog is not a real mechanic. Pick (a) if fog is intended, (b) if it is not — document the choice in the PR body.
- **Acceptance:** a snapshot taken after a smoke grenade restores the gas; replay verification fails on overlay divergence; no dead overlay reads remain (grep `fog_map` / `overlay_get(&"fog"` repo-wide: zero unexplained hits).

### S8 — `mp_lobby_harness` stays in its separate workflow — blessed, not moved (PR-M decision D3)

- **Finding:** the WO originally implied moving `mp_lobby_harness` into headless CI. PR-M decision D3 blesses the separate `.github/workflows/mp-lobby-ci.yml` workflow instead (moving it is a workflow edit, token-blocked).
- **Exact change:** none — unless Glenn vetoes D3, in which case move the harness step into `headless-ci.yml` (workflow edit).
- **Acceptance:** if moved, both workflows stay green and the harness runs exactly once per push/PR (no duplicate or dropped run).
- **How:** Glenn's call + browser/token with workflow scope.

### S9 — Secondary / 2nd equipment slot / vehicle-drone prep picker not built (PR-M decision D7)

- **Finding:** PR-M decision D7 — prep still has 1 weapon + armor + 1 tool; no separate APPLY KIT TO SQUAD button (kit applies on DEPLOY).
- **Exact change:** if Glenn wants them, build a Secondary slot, a 2nd equipment slot, and a vehicle/drone prep picker (insertion vehicle NONE/VAN/BEARCAT/HELO per the WO) in `scripts/ui/mission_prep_screen.gd`, reusing the HQ Armory RP-spend path PR-M wired (`unlock_kit_item()` / `ProgressionSave.unlock_item()`).
- **Acceptance:** each new slot spends RP through the shared Armory path (no second economy); kit applies on DEPLOY as now; `mission_prep_flow_smoke` covers the new slots.
- **How:** Glenn's decision first — this is a scope call, not a bug fix.

### S10 — `Ambient` bus has no players (PR-K observation)

- **Finding:** PR-K — the breach duck and heartbeat low-pass act on the `Ambient` bus, but nothing plays through it, so both are currently inaudible.
- **Exact change:** if Glenn wants the duck/filter to matter, route BGM through `Ambient` (mix-design change) or move the duck/filter onto `Music`.
- **Acceptance:** breach duck / heartbeat low-pass is audible in-game on device; bus graph in `default_bus_layout.tres` + `BusGraph.ensure_buses()` updated consistently; `ui_audio_smoke` pins the new routing.
- **How:** Glenn's call — it changes the mix design.

### S11 — Footsteps (`resolve_anim_event`) unwired (PR-K observation)

- **Finding:** PR-K — `resolve_anim_event()` (footsteps etc.) has no live caller since PR-J removed `play_anim_event`; only the Phase C harness exercises the table. Bus names were updated to `SFX` for consistency.
- **Exact change:** wire footstep/animation events to `TacticalAudio` playback, or delete `resolve_anim_event()` and its table if the events are genuinely dead.
- **Acceptance:** footsteps audible in-game (if wired) with the Randomizer variation, or zero references to `resolve_anim_event` repo-wide (if deleted); CI green either way.

### S12 — Seven audio files need a wire-or-drop decision (PR-K SPEC)

- **Finding:** PR-K — seven files under `assets/audio/` have no live player: `sfx_alert_sting`, `sfx_flashbang`, `sfx_glass_break`, `sfx_gocode_chime`, `sfx_heartbeat`, `sfx_radio_squelch`, `sfx_ui_blip` (base; the numbered `sfx_ui_blip_01`–`04` are live).
- **Exact change:** per file, wire a player (and say where) or delete the file (+ its `.import` if any) after a zero-reference check.
- **Acceptance:** every remaining file under `assets/audio/` has a live player, or is deleted; `verify_assets.py --game` stays green.

### S13 — Fourth ROE system `FriendlyReflexAi.RoeMode` untouched (PR-D follow-up)

- **Finding:** PR-D — `scripts/sim/ai/friendly_reflex_ai.gd` carries its own `RoeMode`, which the audit did not cite in PR-D. Left untouched and flagged in PR #18's body.
- **Exact change:** reconcile it with the live string ROE modes (PR-D m53/m54) or delete it if dead — verify callers first.
- **Acceptance:** one ROE story repo-wide (grep `RoeMode` / `roe` shows the string modes + this one resolved, not a parallel system); ROE harnesses green.

### S14 — Real enemy door-breach interaction (PR-E follow-up)

- **Finding:** PR-E fix-up 2 — enemy AI has no door-interaction ability at all, so it opts into `through_doors=true` (like player planned routes) as a documented deviation from M18's blanket door-blocking. Player bare moves stay door-blocked; planned routes still inject `BREACH_CHARGE`.
- **Exact change:** give enemy AI a real door interaction (breach/lockpick with a cost/cooldown, mirroring the player path) and remove the blanket `through_doors=true` opt-in for AI movement/positioning (`ai_coordinator.gd` `_follow_tactical_path` / `_follow_grid_path`, `squad_tactics.gd:279` flank-goal evaluation, `influence_map.gd` `best_cover_cell` / `best_throw_cell`).
- **Acceptance:** enemies breach doors at a cost instead of passing through them free; op01 defenders are no longer sealed in spawn rooms by closed doors without an interaction; scene smoke + determinism harnesses green.

### S15 — AI path silent-drop unchanged (PR-E follow-up)

- **Finding:** PR-E — AI `_follow_grid_path` / `_follow_tactical_path` silent-drop unchanged; enemies re-plan via GOAP, noted as follow-up in PR #17's body.
- **Exact change:** journal or surface the drop (like M20's `move_unreachable` for player moves) if Glenn wants AI path failures visible; otherwise leave it and record the decision.
- **Acceptance:** AI path failures are either journaled or explicitly documented as by-design.

### S16 — `loading.tscn` / `loading_screen.gd` still on disk, route removed (PR-J M6 leftover)

- **Finding:** PR-J removed the `Stage.LOADING` route (nothing loads asynchronously; a timer-driven progress bar would be dishonest theater). The files `scenes/loading.tscn` + `scripts/ui/loading_screen.gd` (+ `.uid`) still exist and are still smoke-tested. PR-J deferred deletion to PR-I; PR-I did not delete them.
- **Exact change:** delete the scene + script (+ `.uid`) after verifying the only references are the scene smoke, or keep them and record the decision. If deleted, remove them from the scene-smoke list too.
- **Acceptance:** zero references to `loading_screen` / `Stage.LOADING` outside the deleted files (or an explicit keep-decision recorded); CI green.

### S17 — `WO-25D-ENGINE-5FT-TILESET-ARCHITECTURE.md` staleness (PR-L follow-up)

- **Finding:** PR-L — the file has the same staleness m49 fixed in WO-VAULT (references `addons/godot4-asset-vault/themes/<theme_id>/` and the vault `TilesetTheme` contract) but was outside m49's file list; flagged in PR #22's body, not fixed.
- **Exact change:** supersede or correct it like WO-VAULT (marked SUPERSEDED in PR-L with a pointer to the vendored pack under `addons/tacplanshooter_hd/` + `addons/tacplanshooter_themes/`).
- **Acceptance:** no live doc in `blueprints/` prescribes the removed submodule paths (grep `godot4-asset-vault` in `blueprints/` returns only the SUPERSEDED WO-VAULT record and the reconciled Session 21 WO's deletion note).

### S18 — 30 live pack sprites/tilesets still lack `.import` files (audit m48, PR-I documented)

- **Finding:** PR-I (m48) — the 30 live pack sprites/tilesets under `addons/tacplanshooter_hd/` keep their missing `.import` files. No Godot binary exists on the VM, and `.import` metadata (uids, imported-path hashes) cannot be hand-written trustworthily. Documented in `tools/verify_assets.py` (m48 comment).
- **Exact change:** on a machine with Godot 4.7.2, open the project, let the editor import the pack, commit the real editor-generated `.import` files, then move the pack into `IMPORT_STRICT_ROOTS` in `tools/verify_assets.py` so the strict check covers it.
- **Acceptance:** committed `.import` files exist for all 30 files; `verify_assets.py --game` strict check covers the pack and passes; CI green.

### S19 — Greybox/practice and two-player missions still persist nothing (audit M22(b), by design)

- **Finding:** PR-G — greybox/practice and two-player missions persist nothing; the AAR now shows this honestly as `BANKED +0 RP · FORFEITED N RP`.
- **Exact change:** none, unless Glenn wants them to persist — that would be new policy work (define what greybox/practice persistence means first).
- **Acceptance:** if built, the AAR shows banked RP for those modes and `ProgressionSave` covers them; `meta_progression_harness` covers the new paths.

### S20 — op09 free-standing door at (6,2) (pre-existing, map author)

- **Finding:** PR #2 (24 Nov 2026) — op09 has a free-standing door at (6,2) not on any wall. Left for the map author; untouched by this wave.
- **Exact change:** map author decides: move the door onto a wall, delete it, or document it as intentional.
- **Acceptance:** op09 validates with no free-standing door, or the door is documented in the map JSON.

### S21 — Vault follow-up (different repo: godot4-asset-vault)

- **Finding:** vault PR #1 (30 Nov 2026) fixed the relative-path pattern only for `tacplanshooter_hd`. The same latent pattern exists in `sovereign_nodes_hd` (18 files) and `pathfinder_god_hd` (showcase only).
- **Exact change:** apply the same relative-ext_resource-path fix in the vault repo for those packs (see vault PR #1: branch `fix/tacplanshooter-hd-relative-paths`, merge `bad5ad88`).
- **Acceptance:** zero `res://sovereign_nodes_hd/` / `res://pathfinder_god_hd/` absolute references in the fixed files; a load check proves them loadable from a consuming project.
- **How:** vault repo work, not this thread's. Glenn's call.

### S22 — Session 21: Glenn's call

- **Finding:** PR-M reconciled the WO (renamed targets to shipped names, rewrote the gate list — Headless CI is 30 gates, Godot 4.7.2, the WO's "13/13" is dead — marked 13 items done, built CommitReveal exchange + ready-check, Kit RP-spend via shared HQ Armory path, Roster bars/health/portraits-as-initials-tiles, Intel counts, Team leaders). The reconciled record is `blueprints/WO-SESSION-21-PREP-FLOW-AND-2P-LOBBY.md` on main — cite it, not the pre-reconciliation text.
- **Exact change:** none from here. Glenn decides whether Session 21 is complete/unblocked; the remaining gates are S6 (device test) and his veto points D3 (S8) and D7 (S9).
- **Acceptance:** Glenn confirms Session 21 done or names the next items.

## Open threads not from the audit (recorded, not actioned)

- Dirty `vision-engine-audit/repo` working tree (17 files, 67 behind) — Glenn never answered whether to inspect it. Not this repo; not touched.
- `~/workspace/tacplan-recon/` holds the wave's working files (`pr-a/` … `pr-m/`, fix-up dirs, `rebase.py`, `recursion-check.sh` + log, `main-tree/` tarball extract of final main). `~/workspace/loadcheck/` holds the PR #10 vault-load-check files.
- Execution-risk hold on `~/workspace/repos/TacPlanShooter` still stands for running/opening code; fetch + ff-only sync is the only permitted local operation, and it was used for the final sync above.
