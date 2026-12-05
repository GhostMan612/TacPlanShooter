# WORK ORDER: SESSION 21 — Live Mission Prep Flow & 2-Player LAN Lockstep Lobby
# RECONCILED — PR-M (feat/session-21-reconciliation, base main 021038b)
Repo: GhostMan612/TacPlanShooter, branch: main, reconciled baseline: 021038b94dcc9907dc788f1453f532b6e9df8dcc (merge of PR #23, audio buses, 4 Dec 2026).
Original baseline: b22f33f. Godot 4.7.2 (not 4.0.4). CI: 30 Headless gates + 1 MP Lobby gate (not 13/13).
Governing Law: Read RULES.md first. Full files only. Typed GDScript everywhere. Pure autoload-free code under `scripts/sim/`.

## Reconciliation status (26 WO items, verified against current remote code)
BUILD-AS-WRITTEN 0 · ALREADY-DONE 13 · RECONCILED-BY-RENAME 5 · BUILT-IN-PR-M 7 · SPEC-ONLY 1 (device test).
Nothing in this file may be built literally under its original names: every target below is the
shipped name. A builder who follows the pre-reconciliation WO would duplicate the prep screen,
the lobby screen, the lobby harness, and the planning-root wiring.

## Shipped-name map (WO name -> current main)
- `scenes/mission_prep.tscn` -> `scenes/prep.tscn` (6-line `Control` wrapper, `15831fc`)
- `scripts/ui/mission_prep_screen.gd` -> same path, 5 tabs `BRIEF`/`INTEL`/`ROSTER`/`KIT`/`SQUAD` (WO said `Briefing`/`Team` — cosmetic)
- `scenes/mp_lobby.tscn` -> `scenes/two_player.tscn` (`15831fc`)
- `scripts/ui/mp_lobby_screen.gd` -> `scripts/ui/two_player_screen.gd`
- `mp_session: LockstepSession` -> `lockstep: LockstepSession` (`scripts/planning/planning_root.gd:27`)
- `LockstepSession.host()` / `connect_client()` -> still exist as wrappers; real API is `host_on_port` / `connect_on_port` (return error codes)
- `SquadConfig` + `OperativeProfile` + `KitCatalog` loadouts -> dict bridge: `mission_loadout: Array[Dictionary]` + `two_player_config` via `ScreenRouter` params (`planning_root.gd:29-30,1902-1913`)
- `KitCatalog` -> DELETED by PR-H (#16, `554708b`); kit data is now `ArmoryCatalog` + prep-local option tables
- `OperativeProfile` (5 traits / 5 skills / Health enum) -> DELETED by PR-H (#16); live profile is `UnitProfile` (4 trainable stats, no traits)
- `assets/portraits/opr_01..06.png` -> DELETED by PR-I (#21, `ec5d47f`); roster portraits are code-built initials tiles
- `mission_prep_flow_smoke` -> `tests/scene_smoke.gd:_mission_prep_flow_smoke()` (exists, extended by PR-M)
- `tests/mp_lobby_harness.gd` -> same path, runs in `.github/workflows/mp-lobby-ci.yml` (NOT in `headless-ci.yml` — see decision D3)

## TRACK 1 — Live N64 Mission Prep Flow & Armory RP Loop
Flow as shipped: `CampaignScreen` (select OP-01..OP-10) -> `MissionPrepScreen` (`BRIEF` -> `INTEL` -> `ROSTER` -> `KIT` -> `SQUAD`) -> `PlanningRoot` (`Planning` -> `Execute` -> `AarScreen` -> RP saved in `ProgressionSave`).

### Already done — do not rebuild
- T1a `mission_prep_screen.gd` (355 lines, 5 tabs, `build_loadout()`, `deploy_to_planning()`) — `15831fc`.
- T1b Campaign -> Prep routing: `campaign_screen.gd:_launch()` -> `Stage.PREP`; router `PREP` -> `prep.tscn` (`screen_router.gd:32-33`); Quick Operation still goes straight to `planning.tscn` (`title_screen.gd:_on_quick()`).
- T1c `mission_prep_flow_smoke` exists in `tests/scene_smoke.gd:191` (walks 6 stages, loads `prep.tscn`, `build_loadout()` 2 ops).
- T1d Briefing live from `opXX_*.json` (codename/objectives/floors/RP; `op01 rp_reward: 150` verified on current main).
- T1e `ProgressionSave` persists RP (`total_rp`, `unlock_item()`, `train_operative_stat()`, AAR award at `planning_root.gd:_show_result()`; PR-G #20 banks partial credit on failed missions and splits XP — see `planning_root.gd:_show_result()`).
- T1f `data/maps/opXX_*.json` all 10 present (verified on current main).
- T1g Quick Operation fast-launch bypass preserved (`title_screen.gd:_on_quick()` -> `IN_MISSION` directly).

### Reconciled — names / ownership (no code change beyond PR-M items below)
- T1h CREATE `scenes/mission_prep.tscn` -> RECONCILED to shipped `scenes/prep.tscn`. No CanvasLayer, no `NEXT >` button, no portrait `720x1612`/`1080x1920` layout requirement: the shipped UI is a code-built `Control`. Do not create a duplicate scene.
- T1i MODIFY `mission_prep_panels.gd` -> RECONCILED: live population lives in `mission_prep_screen.gd`; panels keeps the `intel_summary()` + `default_unit_kit()` statics. `load_panels()` placeholder strings corrected by PR-M to describe the shipped implementation (it has no prod caller).
- T1j MODIFY `planning_root.gd` acceptance clause -> RECONCILED to the shipped dict-based bridge (`mission_loadout` + `two_player_config` router params, default demo fallback). The three WO-named types are not referenced: `OperativeProfile` and `KitCatalog` were deleted by PR-H (#16); `SquadConfig` is used for squads/leadership, not loadout carriage.

### Built in PR-M
- T1k Intel hostage/jammer counts -> BUILT: `MissionPrepPanels.intel_summary()` now counts `hostage_spawns` and `jammer_nodes` per floor (`scripts/sim/greybox_map.gd:24-25`); the Intel tab shows them (`mission_prep_screen.gd:_populate_intel()`). Lighting was already shown in the header caption. (op01: 3 hostages, 1 jammer — verified.)
- T1l Roster trait/skill bars + health + portraits -> BUILT AS RECONCILED: each roster card shows the 4 live trainable stats (`UnitProfile.TRAINABLE_STATS`: firearms/demolitions/stealth/leadership) as `ProgressBar` bars with effective value + training tier, a health label, XP/ribbons, and a 2-letter initials tile. NOT built as written: the WO's 5-trait/5-skill spec has no live source (`OperativeProfile` deleted by PR-H; no trait data exists anywhere in `UnitProfile`), and the portrait PNGs were deleted by PR-I — no values were invented. Selection is 2-4 (not "up to 4": minimum 2 enforced by `toggle_operative()`). Health is a new persistent `UnitProfile.status` (`healthy`/`wounded`/`kia`, `scripts/meta/unit_profile.gd`), written by the AAR from `SimOperative.health` (`planning_root.gd:_show_result()`); KIA operatives are unselectable and can be reinstated in prep for 25 RP (`ProgressionSave.spend_rp()`, `mission_prep_screen.gd:reinstate_operative()`), so a dead roster can never soft-lock squad selection.
- T1m Kit RP-spend -> BUILT AS RECONCILED: the Kit tab shows available RP and `UNLOCK <item> (<cost> RP)` buttons for every locked weapon/armor/tool, spending through the SHARED HQ Armory path (`ProgressionSave.unlock_item()` + `ArmoryScreen.unlock_cost()` + `save_to_disk()`; `mission_prep_screen.gd:unlock_kit_item()`). No second economy was built. NOT built as written: no Secondary slot, no 2nd equipment slot, no vehicle/drone picker in prep (vehicles/drones are `ArmoryCatalog` categories unlocked in HQ Armory), and no separate `APPLY KIT TO SQUAD` button — kit applies on `DEPLOY TO PLANNING` via `build_loadout()`. Prep still kits 1 weapon + armor + 1 tool per operative, gated on unlocks.
- T1n Team leader promotion -> BUILT: each squad row has a `MAKE LEADER` / `LEADER` button (`mission_prep_screen.gd:_populate_squad()`); the per-squad caption shows the leader's `leadership` stat and the live Tap-In cooldown modifier (`SquadConfig.leadership_modifier()`). The choice is carried in `build_loadout()` as `"leader": bool` and applied in `PlanningRoot._ready()` (`squads.promote()` + `set_leader_leadership()`).

## TRACK 2 — 2-Player LAN Lockstep Lobby (Co-op & Blind-Planning PvP)
### Already done — do not rebuild
- T2a Mode picker: all three modes in `TwoPlayerScreen.MODES` (extraction added `a4a2988`; two entries share `key: "pvp"`, distinguished by `submode`).
- T2b Map picker: 10 built-ins + `CustomMapIo.list_custom_maps()` + procedural entry (`two_player_screen.gd:available_map_entries()`).
- T2c Planning Timer 60/90/120 + Fair-Play Equal-RP toggle (`PLAN_TIMERS = [60, 90, 120]`, default 90s; `equal_rp` default ON; both in `_match_config()`).
- T2d HOST LAN / JOIN LAN: `host()`/`connect_client()` preserved as wrappers over `host_on_port`/`connect_on_port`; UI shows LAN IP + UDP 7600, `HOST LAN`/`JOIN HOST` buttons, IP input. (Button reads `JOIN HOST`, not `JOIN LAN`/`CONNECT` — cosmetic.)
- T2e Title 2-PLAYER re-enabled (`15831fc`; routes to `Stage.TWO_PLAYER` / `two_player.tscn`).
- T2f `planning_root.gd` 2P support: `lockstep` field, `local_faction_id`, per-faction `FogLayer` isolation, pass-play `CommitReveal` lock-in, `process_tick` lockstep in execution (`planning_root.gd:27-28,148-150,271-296,803-828`).
- T2g `tests/mp_lobby_harness.gd` exists (`a4a2988`) with the WO's 3 checks + a lobby scene check; extended by PR-M (see T2j).

### Reconciled — names (no code change)
- T2h CREATE `scenes/mp_lobby.tscn` -> RECONCILED to shipped `scenes/two_player.tscn`. Do not create a duplicate scene.
- T2i CREATE `scripts/ui/mp_lobby_screen.gd` -> RECONCILED to shipped `scripts/ui/two_player_screen.gd`. Modes/map/timer/fair-play/HOST/JOIN were already done there.

### Built in PR-M
- T2j Ready-check + `CommitReveal` SHA-256 exchange status -> BUILT: the lobby now performs a real LAN handshake exchange and shows the WO status chain (`WAITING FOR PEER` -> `PLANS LOCKED` -> `HASH VERIFIED` -> `DEPLOY`) in a dedicated `CommitRevealStatus` label (`two_player_screen.gd:_refresh_commit_label()`). On LAN connect each side sends `LockstepSession.send_handshake()` with the real mission SHA-256 (selected map file content, or the generated procedural map JSON), the real constants SHA-256 (`TacticalConstants.canonical_sha256()`), and the match RNG state (`DeterministicRng.from_seed(match_seed).to_state()`); the peer's handshake is verified on receipt and the exchange re-sends (max once per 2 s) until verified. This closes the gap the audit named: `send_handshake` previously had no production caller and prod computed no mission/constants hashes. `PlanningRoot` also sends the same handshake at LAN match start (`_load_session_configs()` -> `_send_lan_handshake()`, reusing the lobby's `mission_sha256` router param when present, else the map file hash) and announces `HASH VERIFIED` / `HASH MISMATCH` once in the status line (`_announce_lan_handshake()`). `LockstepSession.send_handshake()` now re-verifies a stashed remote handshake, closing the connect race where a peer's handshake arrives before the local commitment exists. Pass-and-Play `CommitReveal` (`_p1_commitment`, fixed salt `tacplan_p1`) is unchanged. Harness: `tests/mp_lobby_harness.gd:_check_lan_handshake()` covers the matching exchange, a constants tamper, and the late-local race; `_check_lobby_scene()` covers the lobby hash helpers and status label.

## Decisions (Glenn's-call defaults adopted for this wave; veto by reply)
- D1 CommitReveal: LAN lobby exchange + planning-root match-start handshake (above). Pass-play-only was the alternative; the lobby exchange is what the WO specified.
- D2 Kit RP-spend: shares HQ Armory's existing path (`unlock_item` + `unlock_cost`); no second economy in prep.
- D3 `mp_lobby_harness` placement: the separate workflow `.github/workflows/mp-lobby-ci.yml` is BLESSED as-is. It was NOT moved into `headless-ci.yml`: that is a workflow edit, and workflow files cannot be edited via the git data API with this token (tree creation 404s on `.github/workflows/*`). Moving it is a one-line workflow edit for Glenn's browser if he prefers a single workflow.
- D4 Portraits: initials tiles (PNGs deleted by PR-I; no binary assets re-added).
- D5 Traits: WO's 5-trait/5-skill bars reduced to the 4 live trainable stats; no invented values.
- D6 KIA: persists across missions; reinstate costs 25 RP in prep (prevents roster soft-lock).
- D7 Secondary weapon / 2nd equipment slot / vehicle-drone picker in prep: NOT built (see T1m). If Glenn wants them, they are a follow-up, not a silent scope cut — the Kit tab still cycles 1 weapon + armor + 1 tool.

## VERIFICATION GATES (rewritten — the WO's gate list was dead)
1. `HYGIENE_COMMENTS=0` is a release-script gate (`tools/build_release.ps1`), NOT a CI gate; it is not run by either workflow. PR-M adds zero comment lines to `.gd` files.
2. Parse gate, scene smoke (incl. extended `mission_prep_flow_smoke`), determinism harness, `mp_lobby_harness`, and all existing harnesses pass in CI. No local Godot binary exists on the build VM — CI is the gate; green is never claimed unseen.
3. Push the PR and verify all GitHub Actions gates green on the PR head: Headless CI — 30 gates (34 steps: Cache Godot, Download Godot 4.7.2, Import pass 1, Import pass 2, then Campaign balance, Release readiness, Secret/binary hygiene, Asset pipeline integrity, Parse gate, Boot smoke, Scene smoke, Determinism, Replay manifest, Hostage ROE, AAA AI, REA patterns, Meta progression, UI polish audit, Map validation, Tileset theme contract, UI audio smoke, Map editor, View3D combat/planning, Fog layer cache/mask, SimClock probe, Wave 2 Phase A–E, GOD-TIER P3 CQB/ghost, P4 doctrine/loadout, P5 8-dir/FoF, P6 perf stress + Android 16KB ELF auditor); MP Lobby CI — 1 gate (`[MP_LOBBY] RESULT PASS failures=0`). The WO's "13/13" figure is dead (it matched `headless-ci.yml` at `b22f33f`: 16 steps = 4 setup + 12 gates).
4. Build & verify Route A debug APK (`builds/TacPlan-debug.apk`, untracked) and test on **BLU `B160V`**: Campaign -> Mission Prep (`BRIEF`..`SQUAD`) -> `OP-01` -> AAR RP persistence, plus `Title -> 2-PLAYER -> Host/Join Lobby` screen layout. SPEC-ONLY: device-side, Glenn only; not verifiable from this VM. (PR-B #12 added the real Android export preset; the device run itself is still open.)

## Deliberately left out (out of PR-M scope)
- No determinism/combat/ROE/save-policy/audio changes. The only save-schema change is the additive, backward-compatible, optional `UnitProfile.status` field (old saves load as `healthy`; no version bump, no migration).
- No workflow edits, no new workflows (see D3).
- No Secondary/2nd-slot/vehicle/drone prep picker, no 5-trait display (see D5, D7).
- No `scenes/mission_prep.tscn` or `scenes/mp_lobby.tscn` duplicates, no `mp_lobby_screen.gd` duplicate, no second RP economy.
