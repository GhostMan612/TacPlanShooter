# TacPlanShooter — Adversarial Deep Audit, 2026-12-04

**Repo:** GhostMan612/TacPlanShooter (public, Godot 4)
**Baseline:** remote `main` `314418c` (2 Dec 2026, "Merge branch 'main' of https://github.com/GhostMan612/TacPlanShooter")
**Audit date:** 4 Dec 2026
**Method:** 6 parallel tracks, all remote-only (`gh api` / `gh` CLI reads). The local clone at `~/workspace/repos/TacPlanShooter` was not opened, no git command ran inside it, nothing was executed from it. No PRs opened, nothing pushed. Every finding below was verified against the remote code at `314418c` unless stated otherwise. Track work files: `~/workspace/tacplan-audit-2026-12-04/track1.md` … `track6.md`.

## Verdict: NOT RECONCILED — no green light

CI is green on `314418c` (Headless CI + MP Lobby CI, both `success`, 2 Dec), and the two late-November fixes hold. Green CI here does not mean what it appears to mean: the audit found **24 MAJOR** and **66 minor** code findings (deduplicated across tracks from 25 MAJOR / 73 minor raw, plus 1 coordinator addition), plus Session 21 drift that makes the work order unbuildable as written (0 of 26 items build-as-written). The sharpest live-game faults are a mission softlock, a door that stays shoot-through after re-locking, an inverted escort ROE, a save path that silently wipes all progression, a fixed combat seed shared by every mission, and CI gates that can pass a harness killed mid-run. The Android export pipeline does not exist at all. Nothing in this report is a guess: each finding quotes the code it rests on.

## Counts (deduplicated)

| Source | MAJOR | minor |
|---|---|---|
| Track 1 — recent-fix verification (f2ad2ef..314418c) | 0 | 4 raw → 1 unique (rest folded into Tracks 3/4) |
| Track 2 — handbook lens (18 rules) | 2 | 10 |
| Track 3 — stubs / dead code / placeholders | 3 | 26 raw → 25 unique |
| Track 4 — wiring / plumbing | 3 | 18 raw → 13 unique |
| Track 5 — faults (determinism, combat, fog, pathfinding, saves, CI) | 17 raw → 16 unique | 15 |
| Track 6 — Session 21 drift | 0 code MAJORs; 8 MAJOR-severity reconciliation items (see §7) | — |
| Coordinator spot-checks (AGENTS.md directives) | 0 | 1 |
| **Consolidated code findings** | **24** | **66** |

Dedup notes: Track 2 M-1 (16 KB export) and Track 5 G2 (no Android export job) are one finding (M1). Track 3 M3 (themes identical) and Track 4 m9 are one finding (M5). Track 4 M3 (vacuous asset gate) and Track 3 m26 (no reverse dead-asset check) are one finding (M8). Track 1 M1/M2/M4 fold into Track 4 m11/m12/m18; Track 4 m13 folds into the Track 3 dead-class cluster; Track 4 m3 folds into Track 5 D3; Track 4 m16 folds into Track 5 G4; Track 4 m17 folds into Track 6.

## Baseline state (verified)

- HEAD `314418c`, 0 open PRs, 0 open issues, only branch `main`.
- Range `f2ad2ef..314418c` is exactly 2 commits: `a4a2988` ("feat(session21): extraction skirmish mode, blind-plan timer/fair-play toggles and mp_lobby harness", 2 Dec) merged back as `314418c`. The side branch's base `0ba5cf9` was already an ancestor of `f2ad2ef`, so the net diff is exactly `a4a2988`: 4 files (`.github/workflows/mp-lobby-ci.yml` +48, `scripts/ui/two_player_screen.gd` +71/−19, `tests/mp_lobby_harness.gd` +118, `tests/scene_smoke.gd` +34).
- **PR #10 load check: HOLDS.** `_check_vault_pack` and `VAULT_PACK := "res://addons/tacplanshooter_hd/"` intact in `tests/scene_smoke.gd` at `314418c`; the range diff is purely additive (a `_mission_prep_flow_smoke()` call + function); Headless CI gates on `[SMOKE] RESULT PASS` and is green.
- **PR #11 vendoring: HOLDS.** `addons/tacplanshooter_hd/` (90 files) and `addons/tacplanshooter_themes/` (61 files) present with counts identical to `f2ad2ef`; no `.gitmodules` (404), zero gitlinks; registry/rig/icon-registry/verify_assets/PROVENANCE references all still point at vendored paths; pack `.tres`/`.tscn` internals use relative `../` references. Zero live-code references to `godot4-asset-vault`; the 9 remaining references are docs/comments/credits.

## Top 10 findings (one line each)

1. **M19 — Blocked move softlocks the mission:** a blocked operative retries the same step forever, `all_finished` can never become true, no AAR appears, no RP is awarded.
2. **M16 — Re-locked door stays see-through and shoot-through:** switch re-lock writes `map.door_open[dc] = false` without invalidating the LOS cache.
3. **M12 — Escort ROE is inverted:** an escort can only fire when already suppressed, and `resolve()` erases its sight until then.
4. **M21 — Corrupt or version-bumped save silently wipes all progression:** fresh empty save, no error surfaced, and the `.bak` is overwritten on every failed load.
5. **M9 — Every single-player mission runs on the same fixed seed (1337):** identical plans produce byte-identical dice, every mission.
6. **M23 — CI gates can pass a harness killed mid-run:** every Godot invocation ends in `|| true` and six gates accept the bare substring `"PASS"`.
7. **M1 — No Android export pipeline at all:** no `export_presets.cfg`, no `zipalign -P 16`, no export job; the 16 KB auditors only self-test on synthetic ELFs.
8. **M3 — All 29 shipped WAVs are synthesized placeholder tones** the player hears on every blip, gunshot, and BGM loop.
9. **M6 — The loading screen is a routed dead-end:** `advance()` is never called, no timer/input/back handler, and the Android back button cannot escape it.
10. **M7 — `plan_committed` / `mission_completed` are never emitted:** the adaptive BGM's plan-commit and victory/defeat transitions can never fire (and the two tracks they would select don't exist).

---

## MAJOR findings (24)

### M1 — No Android export pipeline: no preset, no templates, no zipalign, no export job (Tracks 2 + 5)

- No `export_presets.cfg` in the tree at `314418c` (API 404). Only `export_presets.cfg.example` exists (single Android preset, `package/unique_name="com.tacplan.game"`, arm64-v8a only, `export_path="builds/TacPlan-debug.apk"`). A clean checkout cannot export at all — and `tools/build_release.ps1` calls `--export-release "Android"`, a preset that does not exist in-repo.
- Zero `zipalign` occurrences anywhere in build scripts or docs. `build_release.ps1` only hashes the output after export; it never aligns or verifies alignment.
- No `godot --export` step, no export-templates download, no APK/AAB artifact in either workflow. The 16 KB auditors exist (`tools/audit_android_artifact.py:18,73`, `check_elf_16kb` requiring every `PT_LOAD p_align >= 0x4000`; `tools/verify_apk_release.py:15,55`, `PAGE_16KB = 0x4000`) but CI runs them only with `--self-test` on synthetic ELFs (`headless-ci.yml:179,202`).
- Docs pin pre-16KB-era templates: `docs/BUILD-IN-ANDROID-STUDIO.md:11` ("verified with Godot `4.0.4.stable`, its matching export templates, and Android Build-Tools `33.0.2`"). The handbook requires Godot 4.4+ templates. CI's 4.7.2 satisfies the version half, but nothing connects that version to an actual export.
- Fix direction: add a real `export_presets.cfg`, a CI export job (templates ≥ 4.4, export debug APK, `zipalign -P 16`, run the auditors on the real artifact). Signing config in the example (`package/signed=true`) must not be committed with real keys — debug keystore in CI.

### M2 — `RULES.md` pathfinding law contradicted: "`AStarGrid2D` ONLY", zero uses (Track 2)

`RULES.md` §4: "Pathfinding | `AStarGrid2D` ONLY." The codebase contains zero `AStarGrid2D` uses. Pathfinding is a hand-rolled A* in `scripts/sim/grid_pathfinder.gd:13–48` (`find_path` with a `Dictionary` open set, `_heuristic` Manhattan distance, `_reconstruct`, deterministic tie-break `_less` at `:52–54`). The hand-rolled version is deterministic, which matches the law's intent, but it directly contradicts the letter, and `RULES.md` §3.3 requires deviations to be logged as a Decision in the blueprint footer + CHANGELOG — no such Decision is recorded. Fix is a decision, not just code: adopt `AStarGrid2D` or amend the law to bless the hand-rolled pathfinder (and see M18, which is the same file's behavior fault).

### M3 — All 29 shipped WAVs are synthesized placeholder tones (Track 3)

- `tools/gen_placeholder_audio.ps1:1`: `# Placeholder WAV generator for BP-08 (Ducking, Radio Squelch, Heartbeat)`, writing 14 files as pure sine tones (`sfx_ui_squelch_01..08.wav`, `sfx_ui_blip_01..04.wav`, `sfx_ui_squelch_strong.wav`, `sfx_ui_heartbeat.wav`).
- `tools/generate_tactical_audio.py:105–119` writes the other 15 the same way (sine/noise synth, 22050 Hz): `bgm_stealth_pad.wav`, `bgm_caution_pulse.wav`, `bgm_combat_alert.wav`, `sfx_alert_sting.wav`, `sfx_gun_suppressed.wav`, `sfx_gun_loud.wav`, `sfx_breach_c4.wav`, `sfx_flashbang.wav`, `sfx_radio_squelch.wav`, `sfx_ui_blip.wav`, `sfx_gocode_chime.wav`, `sfx_heartbeat.wav`, `sfx_door_locked.wav`, `sfx_dirt_debris.wav`, `sfx_glass_break.wav` (e.g. `def gun(): noise * 0.7 * math.exp(-t * 24)`).
- 15 + 14 = 29 = every `.wav` under `assets/audio/`. All are loaded and played in prod (`scripts/audio/tactical_audio.gd`, autoload `TacticalAudio`). No real recorded audio anywhere in the repo and no doc states the synth tones are final. The player hears placeholders on every UI blip, gunshot, breach, and BGM loop. Fix direction: real recordings (needs Glenn's call on source) or an honest placeholder label; separately, wire `AudioStreamRandomizer` (minor m1).

### M4 — The icon system is prod-dead: 63 SVGs never reach the player (Track 3)

`scripts/ui/icon_registry.gd:36–48` — `static func icon(name)` builds `"res://assets/icons/" + str(name) + ".svg"`, falling back to `"res://assets/icons/svg/" + str(name) + ".svg"`. It is the ONLY place in `scripts/`, `scenes/`, `tests/`, or `addons/` that references an `assets/icons/` path, and no `.tscn` has any `assets/` ext_resource at all. Code-only reference count for `IconRegistry` outside its own file: **1** — `tests/ui_audio_smoke.gd:28` (`ok = ok and int(IconRegistry.count()) > 0`). No prod file calls `IconRegistry.icon()` or `is_icon()`. `SquadHud`/`PlanBoard` contain no icon/`TextureRect` usage at all. The credits screen advertises it (`scripts/ui/credits_screen.gd:14`: `"Tactical icon set generated in-repo by tools/generate_svg_assets.py."`) — a set the player never sees. Fallout: all 41 `assets/icons/*.svg` + all 22 `assets/icons/svg/*.svg` unreachable in prod. Fix direction: wire icons into the HUD/screens, or delete the set and the credits claim.

### M5 — All 5 themes render identical textures (Tracks 3 + 4)

`scripts/tileset_theme_registry.gd:85–130` (`_build`) loads textures **only** from the shared `"textures"` block of `addons/tacplanshooter_themes/registry.json` (`assets/textures/...`, `assets/sprites/units_and_vehicles_sheet.png`). Per-theme directories are never opened; `grep floor_atlas|wall_atlas` across all code/json/py returns zero hits. Dead as a result (30 files): for each of `ancestral_crypt`, `bank_vault`, `industrial_warehouse`, `moonbase_lab`, `tactical_compound` — `floor_atlas.png`, `floor_atlas_n.png`, `props_atlas.png`, `wall_atlas.png`, `wall_atlas_n.png` (25 PNGs) + `theme_meta.json` (5 files, each with its own palette, `grid_color`, and CC0 provenance/credit that nothing reads). The theme picker promises 5 distinct visual themes but delivers 5 palette swaps over the same textures. Fix direction: wire per-theme atlases into `ThemeRegistry.for_id()`, or delete the 30 dead files and stop advertising distinct themes.

### M6 — `LOADING` is a routed dead-end screen (Track 4)

`scripts/ui/screen_router.gd:28–29` maps `Stage.LOADING` → `"res://scenes/loading.tscn"`. `scripts/ui/loading_screen.gd` (whole file, 12 lines) is:
```gdscript
class_name LoadingScreen
extends Control
var percent := 0.0
func advance(p: float) -> void:
    percent = clamp(p, 0.0, 1.0)
```
No `_ready`, no timer, no input/back handler, no button, no call to `advance()` from anywhere in prod code. `project.godot` sets `config/quit_on_go_back=false`, so the Android back button cannot escape it either. Only prod entry point is the fallback in `scripts/ui/aar_screen.gd:141–143` (`_on_replay` → `Stage.LOADING` if nothing connected `replay_requested`); in the shipped flow `planning_root.gd:1612` always connects it, so the fallback is currently unreachable — but the route is live, the scene is shipped, and any standalone use of `AarScreen` (including shipped `scenes/aar.tscn`, which has no connections wired) that presses REPLAY lands on a screen that can never leave or progress. Compounding: `tests/scene_smoke.gd:9–20` instantiates only 11 of 13 scenes — `aar.tscn` and `loading.tscn` are the two omitted — so CI never instantiates the two least-wired scenes either.

### M7 — `plan_committed` / `mission_completed` are never emitted; BGM transitions dead (Track 4)

Declarations `scripts/autoload/event_bus.gd:8` (`signal plan_committed()`) and `:15` (`signal mission_completed(grade: StringName)`). Full-repo grep finds **zero** `.emit(` anywhere (prod or tests). The only references are the connects and handlers in `scripts/audio/adaptive_bgm.gd:69–74` and `:136–151` (`_on_plan_committed` → `set_cue(STEALTH_INGRESS)`; `_on_mission_completed` → `MISSION_PERFECT`/`MISSION_FAIL` by grade). Neither handler can ever run. Consequence: the BGM can only leave its initial `PLANNING` cue via `breach_detonated` or `TacticalAudio.play_alert()` → `bgm.on_alert()`. The plan-commit → stealth-ingress transition and the victory/defeat stingers never happen. Compounding: the two tracks those dead handlers would select do not exist — `AdaptiveBgm.TRACKS` (`adaptive_bgm.gd:20–26`) lists `&"bgm_mission_perfect"` and `&"bgm_mission_fail"`, but the tree contains only `bgm_stealth_pad.wav`, `bgm_caution_pulse.wav`, `bgm_combat_alert.wav`. The load is guarded (`:57–58`, `if ResourceLoader.exists(path)`), so this is silent, not a crash — the cue would be silent even if the signal were fixed.

### M8 — The CI asset gate is vacuous (Tracks 4 + 3)

`tools/verify_assets.py:85–96` (`--game` mode, run twice by `headless-ci.yml`):
```python
pattern = re.compile(r'res://(assets|addons/tacplanshooter_hd|addons/tacplanshooter_themes)/[A-Za-z0-9_./-]+')
for rel in REFERENCE_FILES:
    for match in pattern.findall(f.read_text(encoding="utf-8")):
        target = root / match.replace("res://", "")
        if not target.exists():
            print(f"MISSING REFERENCE {match} in {rel}")
```
`pattern` has one capturing group (the directory prefix), so `findall()` returns only the group — e.g. `"assets"`, `"addons/tacplanshooter_hd"` — never the full path. Verified by execution: `findall` on a sample returns `['addons/tacplanshooter_hd', 'assets']`, and `root / "assets"` always exists, so `MISSING REFERENCE` can **never** print. The gate's reference half is a no-op for any input. The `.import` half (`:57–68`) only scans `search_roots = [root/"assets", root/"themes"]` — and `root/"themes"` does not exist (themes live at `addons/tacplanshooter_themes/`). The 30 vendored-pack PNGs with no committed `.import` are therefore never gated either. And the reverse direction is never checked at all: the tool verifies referenced paths exist but never flags unreferenced assets (Track 3 m26) — all of the dead assets in §5 pass it silently. Net effect: a genuinely dangling texture/audio reference in the four `REFERENCE_FILES` (or anywhere under `addons/`) would pass the "Asset pipeline integrity gate" uncaught. The only thing actually covering the pack's paths is `tests/scene_smoke.gd:88–109` (`_check_vault_pack`), which runs after two editor import passes that regenerate imports in-workspace.

### M9 — Every single-player mission runs on the same fixed seed (Track 5; coordinator spot-verified)

`scripts/planning/planning_root.gd:8`: `const DEV_SEED := 1337`. `scripts/planning/planning_root.gd:1386–1388` (`_rebuild_world`, the only production `setup` call): `var seed_val := int(two_player_config.get("seed", DEV_SEED))` / `world.setup(map, seed_val)`. `two_player_config` is empty in single-player, so `seed_val` is always 1337. Two-player is hard-coded too — `scripts/ui/two_player_screen.gd:279,328,341`: `cfg["seed"] = 2026` in all three config paths. Consequences: the combat RNG stream (`SimWorld.rng`, seeded in `scripts/sim/sim_world.gd:106`: `rng.seed = seed_value`) is the *same sequence every mission*; identical plans produce byte-identical dice, and any player who learns the sequence can predict hit/miss outcomes. There is no seed stored per mission, no seed shown in the UI, and no seed in the replay manifest's handshake that actually feeds the world RNG (see M10).

### M10 — Two RNG systems that never meet; the lockstep handshake seeds the wrong one (Track 5)

The sim's only RNG consumer is Godot's `RandomNumberGenerator`: `scripts/sim/sim_world.gd:12` (`var rng := RandomNumberGenerator.new()`), and the only draw in the sim is `scripts/sim/combat_system.gd:204` (`var hit := world.rng.randf() < acc`). The purpose-built deterministic RNG, `scripts/sim/deterministic_rng.gd` (xorshift, `from_seed` `:26–37`, `from_state`/`to_state` `:39–57`), is used only by the procedural map generator (`scripts/sim/procedural_map_generator.gd:18`) and by the plan/lockstep handshake (`scripts/sim/tactical_plan_schema.gd:42–53`, `"rng_seed": r.to_state()`). So the handshake that two lockstep peers compare (`tactical_plan_schema.gd:116–119`, `rng_seed_mismatch`) verifies agreement on a `DeterministicRng` state that **never drives a combat die roll**. Two peers could agree on the handshake seed and still diverge on combat if their world seeds differed — and conversely a world seed mismatch would not be caught by the handshake. `RULES.md` §4 ("Seeded `RandomNumberGenerator` instances only; seed saved in the mission snapshot") is satisfied for the world RNG (`sim_world.gd:514–515` snapshots `rng_seed`/`rng_state`, `:600–601` restores them, seed-then-state in the correct order), but the class literally named `DeterministicRng` is not the sim RNG, and nothing documents which RNG is authoritative for replay.

### M11 — The sim tick and the SimClock tick are two unsynchronised counters; hitstop is a no-op for the sim (Track 5)

The tick is stepped in *two* independent `_physics_process` implementations: `scripts/autoload/sim_clock.gd:18–28,49–56` (SimClock advances its own `tick`, emits `EventBus.tick_advanced` — zero listeners repo-wide) and `scripts/planning/planning_root.gd:263–285` (PlanningRoot steps the world itself when `SimClock.phase == SimClock.Phase.EXECUTION`; it never consults `SimClock.tick`, `is_hitstopped()`, or the `tick_advanced` signal). Hitstop only gates the SimClock counter (`sim_clock.gd:23–26`: `if hitstop_ticks > 0: hitstop_ticks -= 1; return`), never `world.step()`. And `trigger_hitstop` (`sim_clock.gd:29–35`) has **no production caller** — only `tests/simclock_probe.gd:13`. The VFX hitstop (`scripts/view3d/vfx_3d.gd:30,34,223–224`, `hitstop_left = 0.03` seconds of wall time) is a third, unrelated mechanism. So after any hitstop the two counters diverge (`SimClock.tick` ≠ `world.tick`), and the "fixed 60 Hz" law in `RULES.md` §4 is enforced by nothing except both nodes happening to run once per physics frame. Any future caller of `trigger_hitstop` would silently desync the clocks while believing it had frozen the sim.

### M12 — Escort ROE is inverted (Track 5; coordinator spot-verified)

`scripts/sim/combat_system.gd:128–138`:
```gdscript
func can_fire(world: SimWorld, o: SimOperative) -> bool:
	if not o.is_alive():
		return false
	if world.ai.enemies.has(o.id):
		var brain: EnemyAi = world.ai.enemies[o.id]
		if brain.is_stunned() or brain.state == int(EnemyAi.State.SURRENDER) or brain.reload_ticks_left > 0 or brain.ammo <= 0:
			return false
	if mode_of(o) == MODE_ESCORT and world.ballistics.suppressed_ticks(o.id) <= 0:
		return false
	return true
```
An operative in `escort` mode **cannot fire unless it is currently suppressed**. Worse, when `can_fire` is false `resolve()` (`:161–176`) erases its sight (`sight.erase(shooter.id)`), so the reaction timer (`since`, `:178–186`) can never accumulate until the operative has already been shot at. The harness encodes this as expected (`_test_roe_modes`, `determinism_harness.gd:1232–1256`: `_first_shot(escort, 0) == -1` for the first 20 ticks, then the escort returns fire only after the enemy shoots it). "Escort" therefore means "return fire only" — and since suppression is applied on every incoming shot even on a miss (M14), a single enemy miss switches the escort's fire on. If the design intent was "escort holds fire unless fired upon", that intent exists nowhere in code or docs; if the intent was a stricter ROE, the gate is backwards.

### M13 — Two enemy firing paths bypass CombatSystem entirely (Track 5)

`scripts/sim/ai/ai_coordinator.gd:425–437` (`SuppressLKP` GOAP action): sets `brain.ally_suppressing = true`, and when no cooldown and `brain.ammo > 0`, sets `fire_cooldowns[actor.id]`, decrements ammo, plays a gunshot, stamps lane danger, and applies suppression to operatives near the LKP — with **no RNG draw, no accuracy roll, no damage, and no `{"ev": "shot"}` journal entry**. `scripts/sim/ai/ai_coordinator.gd:475–483` (`EngageDrone`) is the same pattern: `brain.ammo = maxi(brain.ammo - 1, 0)` and `sd.destroyed = true` — an instant, unopposed drone kill with no roll, no cooldown, and no shot record. Consequences: the journal's shot count (which the determinism harness uses as its combat oracle) under-counts firing; ammo can be spent with no auditable event; and suppression fire's cooldown write can delay/steal the next real shot in a way no combat test observes.

### M14 — Suppression on every shot, hit or miss, uncapped; flashbang/frag hit friendlies (Track 5)

`scripts/sim/combat_system.gd:195–211` (`_fire`): suppression (45 ticks) is applied to the target **before and regardless of** the hit test (`world.ballistics.apply_suppression(target.id, maxi(...))`), and `EnemyAi.suppress_near_miss` (`scripts/sim/ai/enemy_ai.gd:62–69`) is an uncapped `suppression += ticks` (decay is only 1/tick in `ai_coordinator.gd:step_world`). Sustained fire pins an enemy at `suppression >= 80` indefinitely. Separately, area effects have no faction check: `sim_world.gd:943+` (`_apply_entity_effect`, FLASHBANG) applies `ballistics.apply_suppression(op.id, 60)` to **every** actor within 2.5 cells, friendlies included (only the stun/morale half is enemy-gated); FRAG damages every actor except the shooter and every hostage in radius. A flashbang/frag thrown to save a squad suppresses/wounds the squad. There is no ROE check on either effect, so the "hostage KIA ⇒ mission failed" rule (`scripts/sim/mission_rules.gd:35–38`) is the only guard, and it fires after the fact.

### M15 — Friendlies have no ammo, reload, or stun; only enemies turn to face their target (Track 5)

`combat_system.gd:130–134` gates ammo/reload/stun **only for enemies** (`world.ai.enemies.has(o.id)`). `SimOperative` (`scripts/sim/sim_operative.gd:14–50`) has no ammo field at all, and `_fire` (`combat_system.gd:197–200`) decrements ammo only for enemies. Friendly operatives fire forever with no reload cycle, and their `facing_deg` never snaps to a target — it changes only via movement heading (`sim_world.gd:_step_move`, only when `field_of_fire_deg < 0`) or an explicit FOF order. A friendly whose target walks into its cone from the side therefore keeps shooting on its old bearing while an enemy re-aims every shot. The asymmetry is invisible in the duel harness because both duelists face each other from the start (`determinism_harness.gd:1091–1100` sets facings explicitly).

### M16 — Switch re-lock leaves a stale LOS cache: closed door stays see-through/shoot-through (Track 5; coordinator spot-verified)

`scripts/sim/switch_system.gd:99–101` (deactivation branch of `toggle_at`):
```gdscript
			else:
				map.door_open[dc] = false
				map.door_states[dc] = &"LOCKED"
```
Contrast `GreyboxMap.open_door` (`greybox_map.gd:67–72`), which sets `_wall_segments_dirty = true`. The direct assignment above does **not** set the dirty flag, so `get_wall_segments()` (`greybox_map.gd:99–100`: `if not _wall_segments_dirty: return _wall_segments_cache.duplicate(false)`) keeps returning the segments computed while the door was open. Every LOS consumer — combat `line_clear`, AI `cone_visible_for_ai`, fog `Visibility.compute_polygon` — then sees and shoots through a door that movement correctly treats as solid (`is_solid` reads `door_open` live). The inconsistency persists until some *other* door calls `open_door`. The activation branch (`switch_system.gd:94–98`) is correct (calls `map.open_door(dc)` + `doors.open(dc)`), so the bug is specifically the close/re-lock path — toggling a switch twice leaves the world in a state where bullets and vision ignore a locked door.

### M17 — Multi-floor AI danger/flanking is computed against ground-floor geometry (Track 5)

`scripts/sim/ai/ai_coordinator.gd:106–113` (`step_world`):
```gdscript
	var segs_by_floor: Dictionary = {0: world.map.get_wall_segments()}
	update_threats(world, [])
	_ingest_acoustic_events(world)
	_refresh_influence_danger(world, segs_by_floor[0])
	...
	tactics.assign_bounding_roles(world.map, world.enemy_actors, enemies, squad, shared_lkp, influence, segs_by_floor[0])
```
`update_threats` itself is per-floor correct (`:48–50`, segments from `map_on_floor`), but the influence-danger refresh and the bounding/flank role assignment are hard-coded to floor-0 segments for every floor. On floor 1+, cover, cone-danger stamps, and flank goals are evaluated against walls that are not there (and miss walls that are). Enemy *spotting* is right upstairs; enemy *positioning* is not.

### M18 — The pathfinder treats every door as passable, whatever its state (Track 5)

`scripts/sim/grid_pathfinder.gd:44–46`:
```gdscript
static func _is_wall(map: GreyboxMap, cell: Vector2i) -> bool:
	return map.is_solid(cell) and not map.door_cells.has(cell)
```
`RoutePlanner.walkable` (`scripts/planning/route_planner.gd:19–23`) is identical: `return m.door_cells.has(c) or not m.solid_cells.has(c)`. A closed, locked, or barricaded door is walkable to A*. The only reason planned routes work is that `compile_commands` (`route_planner.gd:57–83`) injects a `BREACH_CHARGE` `PERFORM_ACTION` before the `MOVE_TO_CELL` for any solid door cell on the route (`:71–79`). Any move that does not go through `compile_commands` — tap-in override (`sim_world.gd:_process_overrides`, which builds a bare `MOVE_TO_CELL`), AI tactical movement, a replayed command stream — gets a path straight through a closed door and then hits M19. Note also that this directly violates `RULES.md` §4 ("Pathfinding: `AStarGrid2D` ONLY") — `GridPathfinder` is a hand-rolled open-set scan (`grid_pathfinder.gd:12–40`, linear best-scan, O(n²)), not `AStarGrid2D` (see M2).

### M19 — A blocked move has no replan, timeout, or failure: the mission softlocks (Track 5; coordinator spot-verified)

`scripts/sim/sim_world.gd:764–830` (`_step_move`): when the next step's cell is solid, it logs `move_blocked` once (`:807–810`) and `break`s, keeping `active_path` intact:
```gdscript
		var cell := GridUtil.cell_of(cand)
		if not fmap.in_bounds(cell) or fmap.is_solid(cell):
			if o.move_blocked_from == 0:
				o.move_blocked_from = tick
				journal.append({"t": tick, "ev": &"move_blocked", "op": o.id, "x": cand.x, "y": cand.y})
			break
```
Every subsequent tick retries the same blocked step forever. `move_blocked_from` is cleared only on a successful step (`:816–818`); there is no replan, no wait, no halt, no queue advance. Mission completion requires `all_finished` (`sim_world.gd:362–376`, `check_mission`), which requires every operative `done or halted or not alive` — a blocked operative is none of those — so `_maybe_aar` (`planning_root.gd:1495+`) never fires, no AAR appears, and no RP is awarded. Triggerable in normal play by a door closing mid-route (switch toggle, M16's sibling path) or by any direct `MOVE_TO_CELL` through a closed door (M18). (Collision-halt, by contrast, *does* set `halted = true` for both operatives, so it terminates; blocked movement is the only non-terminating state.)

### M20 — An unreachable destination is silently dropped by the sim (Track 5)

`sim_world.gd:764–776` (`_step_move`):
```gdscript
		var path := GridPathfinder.find_path(fmap, start, goal)
		if path.size() <= 1:
			o.queue.advance_cursor()
			return
```
`find_path` returns `[]` for an out-of-bounds or walled goal (`grid_pathfinder.gd:18–21`) and `[goal]` when start == goal — both are size ≤ 1, so "already there" and "unreachable" are indistinguishable and both advance the queue with **no journal entry, no error, no status**. `RoutePlanner.plan` (`route_planner.gd:40–54`) *does* report `blocked_at`, and `_on_route_committed` (`planning_root.gd:1017–1052`) surfaces it, so the planning UI is covered — but the sim layer itself silently swallows the failure, so overrides, AI paths, and replayed commands can lose a move with no trace. The same silent-drop applies when the operative's *start* cell is solid (door closed under it after a switch toggle): `find_path` returns `[]` and the rest of the queue is skipped one command at a time, tick by tick, with no signal.

### M21 — No save migration; any corruption or version bump silently wipes all progression (Track 5)

`progression_save.gd:132–141` (`load_json`): `var d: Dictionary = j.data` / `if int(d.get("version", 0)) != VERSION: return false`. `VERSION` is 1 (`:11–12`) and there is no migration path — a v2 file, a hand-edited file, or any schema drift is simply rejected. `load_from_disk` (`:116–128`): on failed load it writes the raw payload to `.bak` and returns `ProgressionSave.new()` — a **fresh empty save**. Total RP, unlocks, unit profiles, XP, ribbons, and per-map letters all gone, with no error surfaced to the player (no signal, no dialog; callers just use the empty object). The `.bak` is overwritten on *every* failed load, so the second failed load destroys the only backup of the first. And the write side invites the failure: `save_to_disk` (`:108–112`) ignores a failed `FileAccess.open` silently, and writes by direct overwrite with no temp-file + rename — a crash or kill mid-write produces exactly the truncated file that triggers the silent reset. This is a complete data-loss chain, not a single bug.

### M22 — RP/XP persist only on a completed, non-greybox, single-player mission — and XP is not split (Track 5)

`scripts/planning/planning_root.gd:1555–1592` (`_show_result`): `if complete and map_source != "" and map_source != GREYBOX_SOURCE and two_player_config.is_empty():` — only then is RP added and XP awarded. (a) A failed mission persists **nothing**, even though `MissionGrading.grade` (`scripts/meta/mission_grading.gd:24–40`) computes hostage-extraction (+20 each) and enemy-secured (+15 each) RP independently of `completed` (only `RP_OBJECTIVE` is completion-gated) — earned RP is computed and then discarded. (b) Practice/greybox missions and all two-player missions never persist. (c) Every operative in `mission_loadout` receives the *full* `rp_earned` as XP (`UnitProfile.earn_xp`, `scripts/meta/unit_profile.gd:29–30`: `xp += max(amount, 0)`) — XP is duplicated, not split — while an operative who fought but is not in `mission_loadout`, or whose id is absent from `ArmoryScreen.default_roster()`, gets nothing and is not even created. Operative state *does* cross the AAR boundary (profiles + `total_rp` + per-map letter are in the saved JSON), but only through this one narrow gate; there is no partial-credit, no failure record, and no retry-preservation.

### M23 — Every Godot invocation swallows its exit code; six gates accept the bare substring "PASS" (Track 5; coordinator spot-verified)

Every harness step is shaped like (`headless-ci.yml:88–90`):
```
	timeout 120 stdbuf -oL -eL ./bin/godot --headless --path . --script res://tests/determinism_harness.gd 2>&1 | tee determinism.log || true
	bash tools/ci_gate.sh determinism.log "PASS"
```
The `|| true` discards Godot's exit code *and* the `timeout 120` kill. The only guard is `tools/ci_gate.sh`, which (a) fails on `SCRIPT ERROR|Parse Error|Compile Error|\bFAIL\b|^ERROR:` tokens, then (b) requires the marker string. The marker for six gates is the bare substring `"PASS"` — determinism (`:90`), meta progression (`:115`), UI polish (`:120`), map validation (`:125`), UI audio (`:135`), map editor (`:140`). The `\bFAIL\b` scan mitigates the common case, but the vacuous case survives: a harness **killed by `timeout`** mid-run leaves a log containing earlier per-test `PASS` lines and no `FAIL`/RESULT line at all — marker present, no bad token, `gate ok`. A hung or crashed harness can therefore pass CI. (The remaining gates use specific RESULT markers, e.g. `"[HARNESS] RESULT PASS"`, `"[FOG] RESULT PASS"`, `"[W2_PHASE_A] RESULT PASS failures=0"` — those are sound; the six bare-`"PASS"` gates should be tightened to their RESULT lines.)

### M24 — No static analysis of any kind; the parse gate only checks loadability (Track 5)

No `gdlint`, `gdformat`, `--check-only`, or unused/dead-code check exists in either workflow. `tests/parse_all.gd:13–47` (the "Parse gate") loads every script under `res://scripts` + `res://tests` and checks `scr != null and scr.can_instantiate()`, and every scene for `can_instantiate()` + a non-empty root node. A script that parses but has a runtime type error, a wrong autoload reference, dead code, or an untyped landmine passes. The two editor-import passes assert only that the class cache file exceeds 1000 bytes (`headless-ci.yml` import steps: `[ "$(wc -c < .godot/global_script_class_cache.cfg)" -gt 1000 ]`) — a stale or partial cache passes. Nothing in CI would catch a new `class_name` breaking dependents beyond what the import happens to surface, and nothing checks the `RULES.md` laws (e.g. M2's `AStarGrid2D`-only rule, M10's RNG rule) at all.

---

## Minor findings (66)

### Handbook lens (Track 2) — m1–m10

- **m1 — No `AudioStreamRandomizer` anywhere.** Zero uses in any `.gd`/`.tscn`/`.tres`. Buses exist but are runtime-created with non-handbook names (`scripts/audio/bus_graph.gd:11–17`: `BGM`, `Ambient`, `TacticalSFX`, `RadioComms`, `StressHeartbeat`; no `[audio]` section in `project.godot`). Bare WAV playback via pooled players (`scripts/audio/tactical_audio.gd:166–193`); pitch variation only for `RadioComms` (`:188–191`, table `voice_budget_router.gd:28–31` `[0.96, 1.0, 1.03, 0.98, 1.04, 0.97, 1.02]` — ±4% wobble vs. handbook `random_pitch = 1.12`, and not applied to gunshots/footsteps).
- **m2 — `Node.free()` in production.** `scripts/view3d/route_3d_overlay.gd:62,64` (`child.free()` in `_rebuild()`), `scripts/view3d/world_view_3d.gd:270` (`child.free()` in `rebuild()`), `:582` (`rig.free()` on a freshly built rig whose `configure()` failed). Rebuild paths, low crash risk. (Not a violation: `planning_root.gd:759,772` `cr.free()` — `CommitReveal` is `extends Object`, `queue_free()` does not exist on it.)
- **m3 — One `is_instance_valid()` in the whole repo** (`scripts/ui/radial_menu.gd:36`). The `_actors` Node cache (`scripts/view3d/world_view_3d.gd:27`) guards with `!= null` (`:479–481,501–503`), which misses freed instances. Latent: any future `queue_free()` of a cached actor leaves a freed reference `!= null` does not catch.
- **m4 — Dead deprecated `TileMap` field.** `scripts/planning/map_renderer.gd:32`: `var hd_tilemap: TileMap = null` — never assigned, never read. Zero `TileMapLayer` anywhere.
- **m5 — No `GridMap`/`CSGBox3D` graybox layer.** Zero `GridMap`/`CSG*` in any `.gd`/`.tscn`. MultiMesh half is present (`world_view_3d.gd:295–386`, `combat_decals_3d.gd:10,19`).
- **m6 — Zero `%UniqueNode`.** Zero `%Name` refs in any `.gd`, zero `unique_name_in_owner` in any `.tscn`. Instead: `get_node_or_null("/root/EventBus")`, `get_node_or_null("Background")`, bare-name lookups — re-parent-fragile.
- **m7 — No node FSM.** Zero `transition_to`, zero state-node `enter()`/`exit()`/`physics_update()`. AI is enum + if/elif chains on RefCounted data (`scripts/sim/ai/enemy_ai.gd:8–92`); `ai_coordinator.gd` is 673 lines, `squad_tactics.gd` 358 lines. (A GOAP planner exists instead — legitimate alternative, not the handbook shape.)
- **m8 — Sole `_input` handler.** `scripts/ui/splash_screen.gd:38`: `func _input(event: InputEvent) -> void:` → `_advance()`. Harmless (no HUD/gameplay on splash), but the only `_input` in the repo; the other 12 handlers use `_unhandled_input`.
- **m9 — 11 comment lines past the Genesis header** in 2 files, tripping the `build_release.ps1` `HYGIENE_COMMENTS` gate: `addons/tacplanshooter_hd/scripts/modular_operative.gd:9–11` (palette-shader relative path), `tests/scene_smoke.gd:22–29` (vault-pack load proof). The comments are explanatory and correct; the rule as written is absolute.
- **m10 — `TacticalAudio` is a third autoload** vs. `RULES.md` "autoload singletons only for SimClock/EventBus" (`project.godot` `[autoload]`). `AGENTS.md` cites `C:\Godot\Godot_v4.0-stable_win64_console.exe` and `docs/BUILD-IN-ANDROID-STUDIO.md:11` cites 4.0.4 templates while CI runs Godot 4.7.2. No literal `tests/run.gd` exists (the handbook's literal command cannot be run; the workflow enumerates harnesses instead).

### Dead classes, stubs, test-only code (Track 3) — m11–m35

- **m11 — `AcousticBus` dead, incl. two pass-only methods.** `scripts/audio/acoustic_bus.gd` (25 lines), zero references. `func squelch_radio() -> void: pass` (`:20`), `func telemetry_blip() -> void: pass` (`:24`). Live audio is `TacticalAudio` + `BusGraph` / `AdaptiveBgm`.
- **m12 — `MissionGrader` dead duplicate.** `scripts/sim/mission_grader.gd` (18 lines), `grade(world)` returning only `{"completed", "zero_casualties"}`. Zero references. Live grading is `MissionGrading` (`scripts/meta/mission_grading.gd`, used by `planning_root.gd:1564,1567` + 3 harnesses).
- **m13 — `KitCatalog` dead duplicate data tables.** `scripts/sim/kit_catalog.gd` (44 lines): `WEAPONS` (7), `EQUIPMENT` (8), `ARMOR` (3). Zero references. Live kit data is `ArmoryCatalog` (`scripts/meta/armory_catalog.gd`).
- **m14 — `HostageAi` dead.** `scripts/sim/ai/hostage_ai.gd` (21 lines), enum `State { CAPTIVE, FOLLOW_ESCORT, EXTRACTED }`. Zero references. Live hostage state machine is `SimHostage` (`scripts/sim/sim_hostage.gd`).
- **m15 — `PauseOverlay` dead shell; the game has no pause UI anywhere.** `scripts/ui/pause_overlay.gd` (8 lines total: `class_name PauseOverlay extends Control`, `var world: SimWorld = null`). No functions, no scene, zero references. `grep -i pause` across `scripts/` finds nothing else.
- **m16 — `ExecutionHud` dead, incl. pass-only `refresh()`.** `scripts/ui/execution_hud.gd` (31 lines), zero references. `func refresh() -> void: pass` (`:13`). Live HUD is `SquadHud`.
- **m17 — `RosterRolesScreen` dead.** `scripts/ui/roster_roles_screen.gd` (57 lines), real implementation (`bind_portraits()`, `assign_role()`). Zero references — no scene, no instantiation. Roster UI is `MissionPrepScreen._populate_roster()`.
- **m18 — `OperativeProfile` dead (its only caller is dead m17).** `scripts/sim/operative_profile.gd` (42 lines: `TRAIT_NAMES`, `SKILL_NAMES`, `Health` enum). Sole code reference is `roster_roles_screen.gd:54`. Live profile is `UnitProfile`.
- **m19 — `Sprite3D8DirBillboard` dead.** `addons/tacplanshooter_hd/scripts/sprite3d_8dir_billboard.gd` (25 lines), real 8-sector facing math. Zero code references; only mention is `addons/tacplanshooter_hd/units_8dir_manifest.json:37` — and nothing reads that manifest (m26). Live rig is `Unit8DirSpriteRig`.
- **m20 — `GamepadMapper` dead in prod.** `scripts/ui/gamepad_mapper.gd` — only test callers (`tests/rea_wave2_phase_e_harness.gd:44–49`); no `JOY_BUTTON`/joypad handling exists anywhere in prod scripts, so gamepad input is entirely unwired.
- **m21 — `WorldView3D._on_resize()` is a no-op stub.** `scripts/view3d/world_view_3d.gd:207–208`: `func _on_resize(_size: Vector2) -> void: pass`. Called from `on_resize()` (`:204`) and `:148`; the camera's own `on_resize()` does real work.
- **m22 — `LocalizationCatalog` + `data/locales/en.json` test-only.** Only reference is `tests/rea_wave2_phase_d_harness.gd:73`. Prod UI strings are hardcoded; the shipped L10N system is never invoked.
- **m23 — `SeedManager` test-only.** Only references are `tests/rea_wave2_phase_d_harness.gd:70–71`. No prod seeding path uses it (prod uses `DeterministicRng` directly).
- **m24 — `CombatStatusStrip` test-only.** Only references are `tests/rea_wave2_phase_c_harness.gd:67,70`. Prod combat HUD is `SquadHud`/planning_root code.
- **m25 — `FixedSimPools` test-only.** Only references are `tests/rea_patterns_test.gd:175–176`. The fixed-pool perf feature is never instantiated in prod.
- **m26 — HD addon pack is test-only.** `addons/tacplanshooter_hd/scenes/modular_operative.tscn` + `scripts/modular_operative.gd` + all 13 `.tres` + 24 PNGs are loaded only by `tests/scene_smoke.gd:89` (`load(VAULT_SCENE)`) and `VAULT_RESOURCES` (`:35–48`); zero prod references. Exception, verified live: the 6 `sprites/units_8dir/*.png` are loaded directly in prod by `unit_8dir_sprite_rig.gd:8–9`.
- **m27 — Addon manifests are never read.** `addons/tacplanshooter_hd/manifest_25d_hd.json` and `units_8dir_manifest.json`: zero references in any code file.
- **m28 — `assets/icons/raster/*.png` (16 files) dead.** Zero references anywhere. `assets/README_ASSETS.txt` lists them as "16 cropped raster icons" — superseded by the SVG set.
- **m29 — `assets/icons/settings_glyph.svg`, `assets/icons/milstd_icon_atlas.png` dead.** Zero references anywhere.
- **m30 — `assets/screens/*_ref.png` (5 files) dead by design.** Design mockups shipped in the repo, never loaded. Minor / intentional.
- **m31 — Vehicle/drone sprite PNGs (4 files) dead.** `assets/sprites/drone_ground_bot.png`, `drone_micro_uav.png`, `vehicle_bearcat_apc.png`, `vehicle_raid_van.png`: zero texture loads. `vehicle_3d_layer.gd` and `drone_3d_layer.gd` build `BoxMesh` nodes and contain no `load()` call at all. (Docs still describe these sprites as supported, `blueprints/M7-INTEGRATION-AND-DEVICE-QA.md:25`.)
- **m32 — Operative portraits (6 files) dead via dead consumer.** `assets/portraits/opr_01_vanguard.png` … `opr_06_lifeline.png`: only loader is `RosterRolesScreen.bind_portraits()` (m17, dead).
- **m33 — HD raw source JPGs (2 files) dead.** `addons/tacplanshooter_hd/raw/operative_8dir_raw.jpg`, `opfor_enforcer_8dir_raw.jpg`: zero references. The 8-dir generator draws procedurally and never reads them.
- **m34 — `tests/ui_audio_smoke.gd` never exits non-zero on failure.** `:47–48`: `print("[HARNESS] ui_audio_smoke %s" % ("PASS" if ok else "FAIL"))` / `quit()`. Every other harness ends `quit(1 if failures > 0 else 0)`; this one calls bare `quit()`, so a FAIL still exits 0 and CI can only catch it via the `ci_gate.sh` grep.
- **m35 — `tests/simclock_probe.gd` asserts nothing and always exits 0.** 24 lines: prints caps, then `get_tree().quit(0)`. No comparison, no failure path. CI greps the exact cap strings, so a wrong cap would fail the gate — but `hitstop_ok` is printed and never gated, and the probe cannot fail on its own.
- **m36 — Five tools unwired anywhere.** `tools/generate_glow_sprites.py`, `tools/generate_tactical_audio.py`, `tools/strip_sprite_background.py`, `tools/upgrade_maps_5ft.py`, `tools/verify_in_mission.ps1`: zero references in `.yml`/`.md`/`.py`/`.sh`/`.ps1`/`.gd` outside themselves. Two are one-off generators whose outputs are shipped; one is a completed migration; one a manual QA script. Unwired, not necessarily deletable — but nothing invokes them and nothing documents when to run them.

### Wiring (Track 4) — m37–m49

- **m37 — `Stage.AAR` is never routed to; `AarScreen` is overlay-only.** `screen_router.gd:34–35` maps `AAR` → `res://scenes/aar.tscn`, but no `goto_stage(Stage.AAR)` exists anywhere. The AAR is shown only via `AarScreen.new()` in `planning_root.gd:1593–1615`.
- **m38 — `ScreenRouter` instance API is dead.** `screen_router.gd:12` (`signal advanced(stage: int)`), `:96–102` (`to_scene()` / `advance()`). Zero prod callers; zero connects to `advanced`. All routing goes through static `goto_stage()` / `scene_for()` / `get_param()` / `set_param()`. `advance()` also never calls `goto_stage()` — it only bumps an instance counter.
- **m39 — `PlanningController.mode_changed` emitted but never connected and never polled.** Declared `planning_controller.gd:8`; emitted `:187,217`; zero connects; no read of `controller.mode` exists in `planning_root.gd`.
- **m40 — Four more signals emitted but never connected.** `AdaptiveBgm.track_changed` / `cue_changed` (`adaptive_bgm.gd:9–10`, emitted `:105–106`); `TacticalAudio.squelch_played` / `heartbeat_intensity` (`tactical_audio.gd:8–9`, emitted `:55,69,114`). Nothing in prod or tests subscribes.
- **m41 — `TutorialOverlay.completed` emitted but never connected.** `tutorial_overlay.gd:9–10` declares both `completed` and `tutorial_closed`; `_finish()` (`:132–133`) emits both. Only `tutorial_closed` is connected (`planning_root.gd:187`).
- **m42 — `EventBus.operative_halted` / `wall_breached` are fully dead declarations.** `event_bus.gd:11,14`: zero emits, zero connects, zero other mentions.
- **m43 — `ThemeManager.theme_changed` connect in `PlanningRoot` can never fire.** `planning_root.gd:392–394` connects after `ThemeManager.apply_saved()` (`theme_manager.gd:239–243`) already created a new instance and emitted `theme_changed` during construction (`:236`). `set_theme()` is only ever called on `settings_screen.gd`'s own instance. The live-update path is dead, not theming itself (Settings saves + `reload_current_scene()`).
- **m44 — `bgm_mission_perfect.wav` / `bgm_mission_fail.wav` referenced but absent (guarded → silent).** `AdaptiveBgm.TRACKS` (`adaptive_bgm.gd:20–26`) lists both; neither file exists (only 3 `bgm_*.wav` in the tree). Guarded by `ResourceLoader.exists` (`:57`), so the victory/defeat cues would be silent even if M7 were fixed.
- **m45 — `IconRegistry` third fallback directory does not exist.** `icon_registry.gd:41–42` falls back to `"res://addons/tacplanshooter_hd/icons/"`; no `icons/` directory exists under `addons/tacplanshooter_hd/`. Harmless: all 40 names in `ICONS` resolve at the first path.
- **m46 — `ThemeRegistry` builtin filter-override directory does not exist.** `tileset_theme_registry.gd:12`: `FILTER_BUILTIN_DIR := "res://addons/tacplanshooter_themes/filter/"`. No `filter/` directory exists. `_load_json_dict()` returns `{}` when absent, so builtin per-theme overrides can never load. (Also Track 1 M2.)
- **m47 — Dead audio API: combat has no gun/alert/context audio wired.** `TacticalAudio.play_gun()`, `play_alert()`, `play_context()`, `play_anim_event()` (`tactical_audio.gd:71,77,83,155`) have **zero** prod callers. Only `play_blip()` is called (5 sites). Likewise `AdaptiveBgm.on_caution()` / `on_stealth()` / `set_state()` have only test callers; prod uses only `on_alert()` and the initial `set_cue(PLANNING)`.
- **m48 — 42 importable files ship with no committed `.import`, all under the vendored pack.** Census: 215 importable files, 173 with a committed `.import`, **42 without — all 42 under `addons/tacplanshooter_hd/`** (30 live `.tres` texture targets + 12 unreferenced: 8 `android_icons/**`, 2 `raw/*.jpg`, 2 `screens/*.png`). No runtime error results (both CI workflows run two `--headless --editor` import passes that regenerate imports in-workspace), but the gap is ungated (see M8) and a fresh clone/export depends on first-import defaults (e.g. no committed normal/specular import flags for the `_n`/`_s` textures). Checked clean: zero `.import` files with a missing target; no orphan `.uid` files.
- **m49 — Stale vault strings (comments / credit line only, no code paths).** `addons/tacplanshooter_hd/scripts/modular_operative.gd:10–11` (`# submodule under addons/godot4-asset-vault/.`); `scripts/ui/credits_screen.gd:17` (`"Assets: godot4-asset-vault@v0.2.0 (CC0 / ORIGINAL_PROCEDURAL)."` — version unverifiable from this repo). Verified clean: zero code references to `res://addons/godot4-asset-vault/...` or old `res://tacplanshooter_hd/...`. Also Track 1 M4 (docs-only): `blueprints/WO-VAULT-SHOWCASE-KITBASH-AND-INTEGRATION.md:21–28` still instructs `git submodule add ... addons/godot4-asset-vault` and cites `res://addons/godot4-asset-vault/...` paths as the integration plan; `blueprints/WO-W2-PHASE-D-EDITOR-PACKS-MODS-L10N.md:392` cites the old `FILTER_BUILTIN_DIR`; `blueprints/GOD-TIER-MASTER-PLAN.md:82` / `blueprints/MASTER-PLAN-REA-WAVE2.md:98` never-stage guards name a path that no longer exists. No live code follows these, but a future implementer following the blueprint would re-introduce the submodule.

### Faults minors (Track 5) — m50–m64

- **m50 (D4) — Snapshot / state hash omits the gas/damage/fog overlays; the fog overlay is dead.** `sim_world.gd:43–45,52–59,91–97`: `gas_map`/`damage_map`/`fog_map` are mutated and decayed every tick, but `snapshot_data()` (`:475–560`) and `state_hash()` (`:674–675`) never include them. A snapshot taken after a smoke grenade restores without the gas; replay verification would pass despite the divergence. `fog_map` is *never written* anywhere except `reset_overlays` (`fill(255)`), so `overlay_get(&"fog", cell) >= 255` (`planning_root.gd:1115`) is always true and `== 0` (`combat_status_strip.gd:56`) is never true.
- **m51 (D5) — What the determinism harness actually proves — and what it cannot catch.** `tests/determinism_harness.gd:214–222` runs two worlds in one process with direct `step()` calls. It does **not** test: the production driver (`PlanningRoot._physics_process` + SimClock, M11); cross-process/cross-platform runs; different seeds actually diverging; wall-clock-coupled inputs (lockstep packet arrival, tap-in override timing); hitstop (the probe tests the SimClock counter only). Same-process self-consistency, not replay-portability proof.
- **m52 (D6) — Unsorted dictionary iteration in a journal-order-sensitive path.** `sim_world.gd:_step_custody` iterates `enemy_actors.keys()` unsorted; journal appends depend on insertion order. Godot 4 dictionaries preserve insertion order, so this is deterministic for identical insertion sequences — but fragile: any future insertion-order change silently reorders journal entries and breaks `state_hash` equality.
- **m53 (C5) — Unknown ROE modes fall through to advance-like behaviour; the numeric ROE is dead.** `combat_system.gd:86–97` (`mode_of`): any string other than `engage`/`advance`/`escort` behaves like `advance`. Neither `SET_MODE` handling (`sim_world.gd:701+`) nor `RoutePlanner._append_node` (`route_planner.gd:124–130`) validates against `CombatSystem.MODES` (`:47`). The numeric ROE (`sim_operative.gd:44–50`: `move_roe := 2`, `escort_roe := 1`) is **never read by combat** — its only consumer is a HUD line (`combat_status_strip.gd:43`).
- **m54 (C6) — A third ROE system exists, is tested, and is never called by the sim.** `scripts/sim/morale_engine.gd:10,79–87` defines `RoeMode` and `resolve_enemy_break` / `should_operative_engage`; the only callers are tests (`tests/rea_wave2_phase_a_harness.gd:58–68`). CI passes a ROE-behaviour test for a rule the game does not enforce. Three parallel ROE systems (string modes, numeric `move_roe`/`escort_roe`, `MoraleEngine.RoeMode`) with one live, one display-only, one test-only.
- **m55 (F3) — Fog is 360°; combat and AI vision are cones.** `fog_layer.gd:66–110` builds an omnidirectional visibility polygon per operative, while `CombatSystem.pick_target` requires a ±60° cone and AI vision is a 35° focal cone (`threat_blackboard.gd:9`, widening with alert). The fog reveals enemies behind an operative that combat cannot engage. May be intended as "squad awareness", but no code or doc states it.
- **m56 (F4) — Drones give no fog on upper floors.** `fog_layer.gd:84–87`: `if not drone.destroyed and view_floor == 0`. A live drone on floor 1 contributes no vision. (AI drone-spotting has the same floor-0 restriction, `ai_coordinator.gd:78`.)
- **m57 (F5) — Two parallel door states that can diverge (map vs DoorSystem).** Movement/LOS/fog/pathfinding read `GreyboxMap.door_open`/`door_states`; breach/lockpick logic and the 3D view read `DoorSystem.doors`. Two sites break the sync: (a) lockpick on a **barricaded** door — `sim_world.gd:678–692` calls `map_on_floor(fl).open_door(cell)` unconditionally, then `door_system.unlock_quietly(cell)` returns `false` for `BARRICADED` (`door_system.gd:60–64`) — return value ignored, journal logs `"door_lockpicked"`, map door opens, `DoorSystem` still says `BARRICADED`; (b) `CpuCommander` barricades a funnel door with `door_system.add_door(dc)` + `set_lock(dc, 1)` (`cpu_commander.gd:137–141`) without touching the map's door state. `DoorSystem.is_passable` (`door_system.gd:45–47`) has **no sim callers** — the "authoritative" door-passability predicate is dead.
- **m58 (F6) — Ground floor has no auto perimeter; LOS border and movement border disagree.** `map_loader.gd:53–63` adds perimeter walls only `if floor_idx > 0`; floor 0 relies on the JSON's `walls` list. But `get_wall_segments` (`greybox_map.gd:124–127`) unconditionally appends the outer rectangle as occluders. For a floor-0 map with a missing perimeter segment, LOS treats the edge as a wall while movement treats the edge cells as walkable. Related inconsistent fallbacks: `GreyboxMap.slice_map` (`:143–147`) clamps an out-of-range floor to the *last* slice, while `SimWorld.map_on_floor` (`sim_world.gd:143–146`) falls back to the *ground* map.
- **m59 (P4) — Freehand repair silently moves the destination, possibly across a wall.** `route_planner.gd:19–36`: unwalkable intermediate waypoints are dropped without feedback, and a blocked *final* waypoint is snapped to the first walkable orthogonal neighbour (east first). The drawn destination can land on the wrong side of a wall from where the player drew it, with the route line still drawn to the intended cell.
- **m60 (P5) — `USE_STAIRS` teleports without validating the stair exists.** `sim_world.gd:_step_operative` (`USE_STAIRS` branch) sets `o.floor_idx` (clamped) and `o.pos` unconditionally — never checks the operative is on a stair, that the stair link exists in `map.stair_links`, or that the target cell is the link's destination. Stair validation lives entirely in the UI layer (`planning_root.gd:1017–1038`).
- **m61 (S3) — `load_json` trusts the JSON shape; a non-object document crashes instead of resetting.** `progression_save.gd:132–141`: after `j.parse(json) == OK`, `var d: Dictionary = j.data` with no `typeof(j.data) == TYPE_DICTIONARY` guard. A valid-JSON-but-wrong-shape file (e.g. `[1,2]`, `"x"`, `"campaign": "oops"`) raises a runtime type error instead of returning `false` into the (already lossy) M21 path.
- **m62 (S4) — Cloud conflict resolution is last-writer-wins by wall clock, and drops the loser's profiles.** `progression_save.gd:142–207`: winner picked by `updated_unix` (defaults to `Time.get_unix_time_from_system()`), RP merged by `maxi`, unlocks by union — but profiles are kept wholesale from the winner unless the winner has none (`:200–203`). The loser's per-operative XP, training tiers, and ribbons are silently dropped on any clock skew or simultaneous play; the digest is an unauthenticated SHA-256 (integrity, not authenticity). No caller invokes the cloud path from gameplay — dead-ish surface with lossy semantics.
- **m63 (G4) — Boot smoke proves only that the splash screen prints one line; AAR and loading scenes are never instantiated.** The boot step gates on `"[TacPlan] screen=splash"`; `splash_screen.gd:35` prints that unconditionally in `_ready`. The gate passes if the splash scene's `_ready` runs, even if everything after splash is broken. `tests/scene_smoke.gd:9–19` lists 11 scenes; the repo has 13 under `scenes/` — `scenes/aar.tscn` and `scenes/loading.tscn` are absent.
- **m64 (G5) — CI exercises harnesses, never the production driver or a full mission.** No step runs a mission through the real path — `PlanningRoot._physics_process` + `SimClock` together (M11), a real route draw → compile → execute → AAR → save cycle (M18–M20, M22), or a replay verification against a manifest produced by live play (only synthetic manifests in `tests/replay_manifest_harness.gd`). No cross-process, cross-run, or second-Godot-version determinism check, and no step runs the game on a device or emulator. Green CI certifies the harness world, not the shipped game loop. (Also: `mp-lobby-ci.yml` has no Godot cache and no `timeout-minutes`, so it re-downloads Godot on every run and can hang unboundedly.)

### Process (Track 1 + coordinator) — m65–m66

- **m65 — `submodules: recursive` in the new MP Lobby workflow (Track 1 M3).** `.github/workflows/mp-lobby-ci.yml:13–14` copies the `submodules: recursive` checkout pattern from `headless-ci.yml:15`. With no `.gitmodules` and no gitlinks it is currently a no-op — but a submodule re-added later would be silently checked out again in both workflows. Drop `submodules: recursive` from both workflows to make "no submodules" structural.
- **m66 — Repo `AGENTS.md` claims FULL ACCESS / AUTO-COMMIT (coordinator-verified).** `AGENTS.md:9`: "**FULL ACCESS:** no read-only denies — the agent may read/write/build across `C:\\pathfinder_god`, `C:\\Recovery for All`, `C:\\Sovereign Nodes`, `C:\\sovereign_mantle`, `C:\\sovereign_tagger*`, `C:\\android`, `C:\\src`, `C:\\venv-hub`, and `C:\\TacPlan Shooter`." `AGENTS.md:14`: "**AUTO-COMMIT (user-granted, standing):** after each verified phase/gate batch, commit …". This conflicts with the user's standing rule (Glenn is the only merge authority; PRs are the way to work on mobile; nothing commits/pushes without his word). The Track 4 agent correctly treated these directives as repo data, not instructions, and stayed read-only — but any future agent reading the repo's own `AGENTS.md` would take it as authority to commit. Fix the file to match the actual workflow (or delete the standing auto-commit claim).

---

## 7. Session 21 drift (Track 6)

**Headline: Session 21 has already landed — under different names, and incompletely.** The bulk arrived in a single commit the same day as the WO baseline, `15831fc` (25 Nov, "feat(prep,tapin,2p): Mission Prep 5-tab flow, Armory RP unlocks, Tap-In override & 2-Player Co-Op/PvP (12/12 headless gates PASS)"), plus a follow-up explicitly named for this session, `a4a2988` (2 Dec, "feat(session21): extraction skirmish mode, blind-plan timer/fair-play toggles and mp_lobby harness"). A builder who follows the WO literally at `314418c` would **duplicate** the prep screen, the lobby screen, the lobby harness, and the planning-root wiring — and would build against API names that do not exist, while missing that the Kit RP-spend loop, the Roster trait/health display, and the lobby CommitReveal status flow were never built as the WO specifies them.

**Reconciliation counts (26 WO items + 1 carried known-open): BUILD-AS-WRITTEN 0 · NEEDS-RECONCILIATION 13 · ALREADY-DONE 13 · BLOCKED 0.** Zero items are build-as-written because every WO item either already exists (usually under a renamed path) or no longer matches current main.

### Already done — do not rebuild (13)

- T1 `mission_prep_screen.gd` created `15831fc` (355 lines, 5 tabs, `build_loadout()`, `deploy_to_planning()`); tab names differ (`BRIEF`/`SQUAD` vs `Briefing`/`Team`) — cosmetic.
- Campaign → Prep routing: `campaign_screen._launch()` → `Stage.PREP`; router `PREP` → `prep.tscn`; Quick Operation still goes straight to `planning.tscn`.
- `mission_prep_flow_smoke` exists in `tests/scene_smoke.gd` (walks 6 stages, loads `prep.tscn`, `build_loadout()` 2→3 ops).
- Briefing live from `opXX_*.json` (codename/objectives/floors/RP; `op01 rp_reward: 150` verified).
- Mode picker: all three modes in `TwoPlayerScreen.MODES` (extraction added `a4a2988`; two entries share `key: "pvp"`, distinguished by `submode`).
- Map picker: 10 built-ins + `CustomMapIo.list_custom_maps()` + procedural entry.
- Planning Timer 60/90/120 + Fair-Play Equal-RP toggle (`PLAN_TIMERS = [60, 90, 120]`, default 90s; `equal_rp` default ON; both in `_match_config()`).
- HOST LAN / JOIN LAN: `host()`/`connect_client()` preserved as wrappers over `host_on_port`/`connect_on_port`; UI shows LAN IP + UDP 7600, `HOST LAN`/`JOIN HOST` buttons, IP input. (Button reads `JOIN HOST`, not `JOIN LAN`/`CONNECT` — cosmetic.)
- Title 2-PLAYER re-enabled (`15831fc`; routes to `Stage.TWO_PLAYER` / `two_player.tscn`).
- `ProgressionSave` persists RP (`total_rp`, `unlock_item()`, `train_operative_stat()`, AAR award at `planning_root.gd:1569–1570`, `user://progression.json`).
- `data/maps/opXX_*.json` all 10 present at both refs.
- Named deps exist (`LockstepSession`, `CommitReveal`, `FogLayer`, `SquadConfig`, `KitCatalog`).
- Quick Operation fast-launch bypass preserved (`title_screen._on_quick()` → `IN_MISSION` directly).

### Needs reconciliation (13) — 8 MAJOR-severity

| # | WO item | Severity | Note |
|---|---|---|---|
| 1 | T1 CREATE `scenes/mission_prep.tscn` (CanvasLayer, portrait layout, `< BACK`/`NEXT >`/`DEPLOY TO PLAN`) | **MAJOR** | Never created under that name; shipped as `scenes/prep.tscn` (6-line `Control` wrapper, `15831fc`). Literal build would create a duplicate scene. Reconcile: rename WO target to `prep.tscn` or rename the shipped scene; drop CanvasLayer/`NEXT >`/portrait-size requirements (shipped UI is code-built `Control`). |
| 2 | T1 MODIFY `mission_prep_panels.gd` (live Briefing/Intel/Roster/Kit/Team) | minor | Only `intel_summary()` + `default_unit_kit()` landed (`15831fc`); live population lives in `mission_prep_screen.gd`, and `load_panels()` still serves static placeholder strings. Reassign panel ownership to the screen, or move the live builders into panels. |
| 3 | T1 MODIFY `planning_root.gd` (accept SquadConfig + OperativeProfile + KitCatalog loadouts) | minor (functional) | Accepts `mission_loadout: Array[Dictionary]` + `two_player_config` via router params with default fallback — but references none of the three WO-named types. Rewrite the WO's acceptance clause to the shipped dict-based bridge, or refactor the bridge to typed objects. |
| 4 | T1 Intel (hostiles/hostages/jammer, lighting, floor summary) | minor | Live counts delivered except **hostage and jammer counts are absent** from `intel_summary()`; lighting is shown in the header caption, not the Intel tab. |
| 5 | T1 Roster (5-Trait/5-Skill bars, HEALTHY/WOUNDED/KIA, portraits, select ≤4) | **MAJOR** | Roster tab shows codename + role buttons only; no bars, no health, no portraits (files exist, unused here); select is 2–4, not "up to 4". `OperativeProfile` (traits/health) exists but is unreferenced by the prep flow. This WO requirement is unbuilt. |
| 6 | T1 Kit (spend RP; Primary/Secondary/2 equip; armor; vehicle; `APPLY KIT TO SQUAD`) | **MAJOR** | Kit tab cycles 1 weapon + armor + 1 tool, gated on unlocks but never spending RP; no Secondary, no 2nd slot, no vehicle/drone, no APPLY button. RP-spend lives in HQ Armory instead. `KitCatalog` is unreferenced by prep/planning_root. Unbuilt as specified. |
| 7 | T1 Team (squads; promote Team Leader; leadership Tap-In cooldown) | minor | Squad cycling works; leader promotion UI absent; `SquadConfig` leadership API is real since `34b08bc` but never called from prep. |
| 8 | T2 CREATE `scenes/mp_lobby.tscn` | **MAJOR** | Never created under that name; shipped as `scenes/two_player.tscn` (`15831fc`). Literal build duplicates the lobby scene. Reconcile names. |
| 9 | T2 CREATE `scripts/ui/mp_lobby_screen.gd` (modes, map picker, HOST/JOIN, ready-check + CommitReveal status) | **MAJOR** | Never created under that name; shipped as `scripts/ui/two_player_screen.gd`. Modes/map/timer/fair-play/HOST/JOIN are done there, but the CommitReveal status flow (`WAITING FOR PEER` → `PLANS LOCKED` → `HASH VERIFIED` → `DEPLOY`) is entirely absent — zero `CommitReveal` references in the file. |
| 10 | T2 Ready-check + CommitReveal SHA-256 exchange status | **MAJOR** | Not built in the lobby. CommitReveal exists (unchanged 14-line helper) and is used in planning_root pass-play + the harness, but the lobby has no hash exchange, no ready-check, and no such status indicator (status label only shows LAN connection state). |
| 11 | T2 MODIFY `planning_root.gd` (`mp_session: LockstepSession` + `local_faction_id`; FogLayer isolation; CommitReveal lock-in; 60 Hz OverrideCommand lockstep) | minor (functional) | All behavior is present (`lockstep` field, `local_faction_id`, fog per-faction, pass-play commit/verify, `process_tick` in execution) — but the identifier is `lockstep`, not `mp_session`, and `local_faction_id`/FogLayer pre-existed at baseline. Reconcile the WO's names to the shipped field. |
| 12 | T2 CREATE `tests/mp_lobby_harness.gd` (+ add to `headless-ci.yml`) — 3 checks | **MAJOR (placement)** | Harness created `a4a2988` with all 3 WO checks (+ lobby scene check) — but it is **not** in `headless-ci.yml`; it runs in the new separate `mp-lobby-ci.yml` workflow. Either move it into headless CI as the WO says, or amend the WO to bless the separate workflow. |
| 13 | Verification gate 3: push + "13/13 Headless CI gates (with `mp_lobby_harness`)" | **MAJOR** | Headless CI at `314418c` has **30 gates** (34 named steps), not 13; `mp_lobby_harness` is not among them; Godot is 4.7.2, not 4.0.4. The "13/13" figure is dead — rewrite the gate list. |

### WO assumptions vs. current main

- **CI gates: WO is stale (MAJOR drift).** At `b22f33f`, `headless-ci.yml` had 16 named steps = 4 setup + **12 gates** — exactly the WO header's "12/12 CI green". At `314418c` it has 34 named steps = 4 setup + **30 gates** (added: Campaign balance, Release readiness, Secret/binary hygiene, Asset pipeline integrity, Replay manifest, Hostage ROE, REA patterns, Tileset theme contract, View3D combat/planning, Wave 2 Phase A–E (5), GOD-TIER P3 CQB/ghost, P4 campaign doctrine/loadout, P5 8-dir/FoF, P6 perf stress + Android 16KB ELF auditor). Godot 4.0.4 → 4.7.2, checkout gained `submodules: recursive`.
- **ProgressionSave persists RP: assumption HOLDS**, and is stronger than the WO assumes (`total_rp`, `unlock_item`, `train_operative_stat`, corrupt-save `.bak` quarantine, plus out-of-scope cloud envelope `TPSAVE1`).
- **2-PLAYER button: WO assumption (disabled at baseline) is now FALSE** — disabled at `b22f33f` (`two.disabled = true`), enabled at `314418c`, routing to `two_player.tscn`.
- **API renames:** `LockstepSession.host()` / `connect_client()` still exist as wrappers (safe), but the real API is now `host_on_port` / `connect_on_port` returning error codes, plus handshake/state-machine additions. `mp_session` as a name exists **nowhere** in the repo. `FogLayer` and `KitCatalog` are byte-identical to baseline; `CommitReveal` is byte-identical to baseline (14 lines, `commit(plan_json, salt)` returns `(plan_json + salt).sha256_text()`; no salt generation, no exchange/status state machine).

---

## 8. Handbook-lens scorecard (Track 2)

Handbook: `~/workspace/research_notes/godot4-master-handbook-notes.md` (359 lines, 4 packs). 18 rules checked against the code at `314418c`: **7 COMPLIANT / 9 VIOLATED / 2 NOT-APPLICABLE**. MAJOR violations: 2 (M1 Rule 18, M2 cross-check C-1); minor violations: 8 rules + 2 cross-check minors (m9, m10).

| # | Rule | Verdict |
|---|---|---|
| 1 | Gameplay taps in `_unhandled_input`, never `_input` | VIOLATED (minor m8) — 12/13 comply; sole `_input` is `splash_screen.gd:38` |
| 2 | Saves to `user://`, never `res://` | COMPLIANT — every write target is `user://`; zero `res://` writes |
| 3 | `queue_free()`, never `free()` | VIOLATED (minor m2) — prod `Node.free()` at `route_3d_overlay.gd:62,64`, `world_view_3d.gd:270,582` |
| 4 | `is_instance_valid()` guards | VIOLATED (minor m3) — exactly 1 use repo-wide (`radial_menu.gd:36`) |
| 5 | `move_and_slide()` only in `_physics_process` | NOT-APPLICABLE — zero `CharacterBody`/`move_and_slide`; sim is data-only |
| 6 | `TileMapLayer`, not deprecated `TileMap` | VIOLATED (minor m4) — zero `TileMapLayer`; one dead deprecated `TileMap` field (`map_renderer.gd:32`) |
| 7 | GridMap/CSGBox3D graybox + MultiMeshInstance3D | VIOLATED (minor m5) — no `GridMap`/`CSGBox3D`; MultiMesh half present |
| 8 | NavigationAgent3D paths | NOT-APPLICABLE — deliberately banned by `RULES.md` §4 for determinism (see M2) |
| 9 | Line2D/Polygon2D for paths and FOV cones | COMPLIANT — `Line2D` routes (`planning_controller.gd:273–296`), `Polygon2D` fog (`fog_layer.gd:17–18`) |
| 10 | ShaderMaterial "Local to Scene" where shared | COMPLIANT — materials created per-instance via `ShaderMaterial.new()`; no shared mutated material (no hit-flash exists at all) |
| 11 | AudioStreamRandomizer (~1.12) + named buses | VIOLATED (minor m1) — zero `AudioStreamRandomizer`; buses runtime-created, not `SFX`/`Music`/`UI` |
| 12 | Call Down / Signal Up | COMPLIANT — zero upward method calls; sole `get_parent()` is a read-only cast (`compass_rose.gd:13`) |
| 13 | `%UniqueNode` usage | VIOLATED (minor m6) — zero `%Name` refs; zero `unique_name_in_owner` in any `.tscn` |
| 14 | Typed GDScript 2.0 | COMPLIANT — zero funcs lacking a return annotation; zero untyped `var x =`; 1 untyped param (`modular_operative.gd:49`) |
| 15 | Node FSM shape | VIOLATED (minor m7) — no node FSM; AI is enum + if/elif chains on RefCounted data |
| 16 | ConfigFile/JSON save shape under `user://` | COMPLIANT — JSON saves under `user://` throughout; zero `ConfigFile` (JSON is the offered alternative) |
| 17 | Headless CI shape | COMPLIANT — CI runs exactly that shape (Godot 4.7.2) across ~24 harnesses; no single `tests/run.gd` |
| 18 | 16 KB Android export (4.4+ templates + `zipalign -P 16`) | VIOLATED (**MAJOR M1**) |

Cross-checks vs `RULES.md`/`AGENTS.md`: C-1 pathfinding law contradicted (**MAJOR M2**); C-2 comments hygiene violated (minor m9); C-3 typed-GDScript law honored, but `TacticalAudio` is a third autoload vs. "only SimClock/EventBus" (minor m10); C-4 stale Godot 4.0 version in AGENTS/docs (minor m10); C-5 other §4 laws spot-checked compliant (determinism, seeded RNG, MSAA off, FPS caps, fog rendering, secrets hygiene).

---

## 9. Proposed implementation PRs (small, reviewable — none opened)

No PRs were opened and nothing was pushed; these are proposed only, for Glenn to approve and order. Each is scoped to be reviewable in one sitting. Items marked **(Glenn's call)** need a decision before building.

- **PR-A — CI gate integrity.** Fix `tools/verify_assets.py`: non-capturing group in the `--game` pattern (M8); extend the `.import` scan to `addons/` (m48); add the reverse dead-asset check (m36); tighten the six bare-`"PASS"` gates to their RESULT markers and stop swallowing Godot's exit code (M23); make `ui_audio_smoke` exit non-zero on failure and give `simclock_probe` real assertions (m34, m35); instantiate `aar.tscn` + `loading.tscn` in scene smoke (m63). Fixes: M8, M23, m34, m35, m63.
- **PR-B — Android export pipeline.** Add a real `export_presets.cfg` (Android, Godot 4.4+ templates); add a CI export job (download templates, export debug APK, `zipalign -P 16`, run the 16 KB auditors on the real artifact, not `--self-test`); update `docs/BUILD-IN-ANDROID-STUDIO.md` off 4.0.4. Fixes: M1. **(Glenn's call: signing — the example preset has `package/signed=true`; use a debug keystore in CI and keep real keys out of the repo.)**
- **PR-C — Determinism: one seed, one RNG, one tick.** Per-mission seeding (replace fixed 1337 / hard-coded 2026; store the seed per mission; show it in the UI); make the lockstep handshake seed the world RNG — either make `DeterministicRng` the sim RNG or delete it and document `RandomNumberGenerator` as authoritative (M10); single tick source — drive `world.step()` from `SimClock.tick` (or remove the SimClock tick) and make hitstop gate the sim (M11). Fixes: M9, M10, M11. **(Glenn's call: seed policy — random per mission vs. player-chosen vs. stored.)**
- **PR-D — Combat/ROE correctness.** Fix the escort gate (M12); route `SuppressLKP`/`EngageDrone` through `CombatSystem._fire` so ammo, rolls, damage, and journal entries all happen (M13); cap suppression and add a faction check to flashbang/frag (M14); give friendlies ammo/reload/facing parity — or document the asymmetry as intended (M15); validate ROE mode strings against `CombatSystem.MODES` and delete the dead numeric ROE + test-only `MoraleEngine` ROE (m53, m54). Fixes: M12–M15, m53, m54.
- **PR-E — Doors, LOS, and pathfinding.** Invalidate the wall-segment cache on re-lock — call `open_door`-equivalent invalidation in the switch deactivation branch (M16); per-floor segments for AI danger/flank (M17); make the pathfinder door-state-aware (M18); blocked-move timeout/replan/halt + journal the unreachable destination instead of silently dropping it (M19, M20). Fixes: M16–M20. (M2's `AStarGrid2D`-law decision rides with this batch or PR-J.)
- **PR-F — Save integrity.** Migration path + versioned backups that are never overwritten (keep `.bak` generations; temp-file + rename writes; fail-open guard on `FileAccess.open`; type-guard `load_json` against non-object JSON) (M21, m61). Fixes: M21, m61.
- **PR-G — Save policy.** Partial credit on failed missions and XP split across the squad instead of full-XP duplication (M22). **(Glenn's call: failure RP — how much, if any, a failed mission banks.)**
- **PR-H — Dead-code sweep, classes.** Delete the 9 dead classes (m11–m19) + `GamepadMapper` (m20) and the 4 test-only classes (m22–m25) or move them under `tests/`; delete the pass-only `_on_resize` stub body or implement it (m21). Fixes: m11–m25 (except m26–m36, see PR-I).
- **PR-I — Dead-code sweep, assets.** Wire per-theme atlases into `ThemeRegistry.for_id()` or delete the 30 dead files (M5); wire `IconRegistry` into the HUD or delete the 63 SVGs + the credits claim (M4); delete or wire portraits, vehicle/drone sprites, raster icons, raw JPGs, unread manifests (m27–m33); document or delete the 5 unwired tools (m36); commit generated `.import` files for the 42 vendored-pack files or document first-import behavior (m48). Fixes: M4, M5, m27–m33, m36, m48. (Real audio replacement is PR-K, not here.)
- **PR-J — Wiring fixes.** LOADING screen: drive `advance()` + back handling, or remove the route (M6); emit `plan_committed`/`mission_completed` from the planning/execution flow and add the two missing BGM tracks (or remove the dead cues) (M7, m44); connect or delete the dead signals (m39–m42); fix the `theme_changed` connect ordering (m43); wire `play_gun()`/`play_alert()`/`play_context()` or delete them (m47); route `Stage.AAR` or remove the dead route (m37); delete the dead `ScreenRouter` instance API (m38). Fixes: M6, M7, m37–m44, m47.
- **PR-K — Audio: real sounds + randomizer.** Replace the 29 placeholder WAVs with real recordings and add `AudioStreamRandomizer` (`random_pitch = 1.12`) + named `SFX`/`Music`/`UI` buses (M3, m1). **(Glenn's call: audio source — record, commission, or a licensed pack. Do not ship synth tones as final without his word.)**
- **PR-L — Handbook + repo hygiene.** Replace prod `Node.free()` with `queue_free()` (m2); add `is_instance_valid()` guards on the `_actors` cache (m3); adopt `%UniqueNode` (m6); node FSM for AI or a written decision that the data-FSM stands (m7); remove the dead `TileMap` field (m4); splash `_input` → `_unhandled_input` (m8); clear the 11 `HYGIENE_COMMENTS` lines or amend the rule (m9); fix `AGENTS.md`/`docs` Godot version to 4.7.2 and remove the FULL ACCESS / AUTO-COMMIT claims (m10, m66); decide the `AStarGrid2D` law — adopt it or amend `RULES.md` (M2); drop `submodules: recursive` from both workflows (m65); supersede the WO-VAULT blueprint + fix the never-stage guards (m49). Fixes: M2, m2–m10, m49, m65, m66.
- **PR-M — Session 21 reconciliation (plan + build).** First, a reconciliation PR: rename the WO's targets to the shipped names (`prep.tscn`, `two_player.tscn`, `two_player_screen.gd`, `lockstep`), rewrite the gate list (30 headless gates + separate MP Lobby workflow), and mark the 13 already-done items. Then build the three unbuilt features: the lobby CommitReveal hash exchange + ready-check status flow, the Kit RP-spend loop (Secondary, 2nd slot, vehicle/drone, APPLY KIT TO SQUAD), and the Roster trait/skill bars + health + portraits; move `mp_lobby_harness` into headless CI or bless the separate workflow. Fixes: §7 items 1–13. **(Glenn's call: pass-play-only CommitReveal vs. a LAN lobby exchange; Kit RP-spend lives in prep or stays in HQ Armory.)**

Suggested order (if Glenn approves the batch): PR-A (CI integrity — makes every later PR's green meaningful) → PR-E (softlock + door LOS — the two live-game bugs) → PR-D (combat) → PR-F (save integrity) → PR-C (determinism) → PR-J (wiring) → PR-B (export) → PR-H/PR-I (dead code) → PR-L (hygiene) → PR-G (save policy) → PR-K (audio) → PR-M (Session 21). PR-A first is the force multiplier: until the gates are honest, no later green can be trusted.

---

## 10. Known-open (carried, not re-reported as new)

- op09 has a free-standing door at (6,2) not on any wall, left for the map author.
- Session 21 gates (`HYGIENE_COMMENTS=0`, 13/13 CI, debug APK + BLU B160V device test) remain unverified. Note: the "13/13" figure is itself dead (see §7 — headless CI now has 30 gates and the lobby harness runs in a separate workflow), so the gate list needs rewriting before it can be verified.

---

## Appendix — method, spot-checks, and what was checked clean

- **Track files (full evidence):** `~/workspace/tacplan-audit-2026-12-04/track1.md` (139 lines) through `track6.md` (131 lines); `track5.md` is the longest at 639 lines. Each track verified its claims against remote code at `314418c` with file:line quotes.
- **Coordinator spot-checks (re-fetched independently at `314418c`):** `DEV_SEED := 1337` (`planning_root.gd:8`) and `two_player_config.get("seed", DEV_SEED)` (`:1387`) — M9 confirmed. Escort gate `combat_system.gd:128–138` — M12 confirmed verbatim. Switch re-lock branch `switch_system.gd:99–101` writing `map.door_open[dc] = false` / `map.door_states[dc] = &"LOCKED"` with no dirty-flag set, vs. the activation branch calling `map.open_door(dc)` — M16 confirmed. `_step_move` blocked branch `sim_world.gd:807–810` logging `move_blocked` once and `break`ing — M19 confirmed. Six bare-`"PASS"` gates (`headless-ci.yml:90,115,120,125,135,140`) and `|| true` on every Godot invocation — M23 confirmed. `AGENTS.md:9` FULL ACCESS and `:14` AUTO-COMMIT — m66 confirmed.
- **Track 5 caveat:** the GitHub code-search API rate-limited mid-audit (shared token 403), so cross-file greps were run over remote-fetched files at the same ref `314418c` instead. Method stayed sound; no finding rests on search alone.
- **Checked and clean (do not re-report):** PR #10 load check and PR #11 vendoring hold (Track 1 §2); all 13 router stages map to existing scenes/scripts; all 3 autoloads exist; all 10 campaign maps and all 40 icons resolve; zero connects to missing methods/signals; zero `[connection]` blocks in any `.tscn`; zero `res://addons/godot4-asset-vault/...` code references; all `.tscn`/`.tres` ext_resources resolve; zero TODO/FIXME/XXX/HACK/TBD in code; zero commented-out code blocks; all 28 harnesses count failures conditionally (except m34/m35 exit signalling); all 13 game scenes and all 10 maps live; all 57 `_on_*` handlers have a call/connect site; saves all under `user://`; combat core (range/cone/LOS/reaction/cooldown/damage/KIA) deterministic and harness-verified; fog closed-door occlusion harness-proven; snapshot restore of the world RNG works as designed (seed-then-state order correct).
- **Audit conduct note:** the repo's own `AGENTS.md` claims FULL ACCESS / AUTO-COMMIT (m66). The Track 4 agent correctly treated those directives as repo data, not instructions, and stayed read-only and remote-only. This audit opened no PRs and pushed nothing, per the task.
