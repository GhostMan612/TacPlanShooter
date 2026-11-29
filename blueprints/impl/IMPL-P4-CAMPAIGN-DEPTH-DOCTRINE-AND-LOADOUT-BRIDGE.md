# PHASE 4 IMPLEMENTATION BLUEPRINT — Squad Doctrine Tree, RPG Loadout Bridge & `OP-02..OP-10` Encounter Overhaul (`CP-107`)

**Objective:** Close the full meta-to-tactical RPG loop (`UnitProfile` trained stats & `SquadDoctrine` perks -> `MissionPrepScreen` -> `PlanningRoot` -> `SimWorld` -> post-mission XP & ribbons) and upgrade `OP-02`..`OP-10` into full multi-archetype tactical compounds.

---

## Step 4.1 — Create `scripts/meta/squad_doctrine.gd`

```gdscript
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name SquadDoctrine
extends RefCounted


const BRANCHES: Array[StringName] = [&"cqb_assault", &"stealth_recon", &"coordinated_breach"]
const MAX_TIER: int = 2
const TIER_COSTS: Array[int] = [35, 60]
const LABELS := {
	&"cqb_assault": "CQB ASSAULT (FAST REACTION & FLASH)",
	&"stealth_recon": "STEALTH RECON (QUIET STEP & SENSOR)",
	&"coordinated_breach": "COORDINATED BREACH (+CP & GO-SYNC)",
}


static func tier_of(campaign_state: Dictionary, branch: StringName) -> int:
	var raw: Variant = campaign_state.get("doctrine", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return 0
	var d: Dictionary = raw as Dictionary
	return clampi(int(d.get(String(branch), 0)), 0, MAX_TIER)


static func next_cost(campaign_state: Dictionary, branch: StringName) -> int:
	if not BRANCHES.has(branch):
		return -1
	var t := tier_of(campaign_state, branch)
	if t >= MAX_TIER:
		return -1
	return int(TIER_COSTS[t])


static func unlock_next(campaign_state: Dictionary, branch: StringName) -> bool:
	var cost := next_cost(campaign_state, branch)
	if cost < 0:
		return false
	var rp := int(campaign_state.get("total_rp", 0))
	if rp < cost:
		return false
	campaign_state["total_rp"] = rp - cost
	var cur: Dictionary = {}
	var raw: Variant = campaign_state.get("doctrine", {})
	if typeof(raw) == TYPE_DICTIONARY:
		cur = (raw as Dictionary).duplicate(true)
	cur[String(branch)] = tier_of(campaign_state, branch) + 1
	campaign_state["doctrine"] = cur
	return true


static func bonus_tapin_cp(campaign_state: Dictionary) -> int:
	return tier_of(campaign_state, &"coordinated_breach")


static func extra_heartbeat_radius(campaign_state: Dictionary) -> int:
	return tier_of(campaign_state, &"stealth_recon")


static func bonus_firearms_stat(campaign_state: Dictionary) -> int:
	return tier_of(campaign_state, &"cqb_assault") * 8
```

---

## Step 4.2 — Wire Doctrine UI & Persistence (`scripts/ui/hq_armory_screen.gd`, `scripts/ui/mission_prep_screen.gd`, `scripts/planning/planning_root.gd`)

### A. Edit `scripts/ui/hq_armory_screen.gd`
In `_rebuild_ui()`, right after the roster loop (`col.add_child(_roster_card(p, pal, rp))`):
- Add `col.add_child(UiKit.heading("SQUAD DOCTRINE", pal, 44))`
- Render one button per `branch` in `SquadDoctrine.BRANCHES`:
  ```gdscript
  	col.add_child(UiKit.heading("SQUAD DOCTRINE", pal, 44))
  	var cstate := progression.campaign_state if progression != null else {}
  	for br in SquadDoctrine.BRANCHES:
  		var t := SquadDoctrine.tier_of(cstate, br)
  		var cost := SquadDoctrine.next_cost(cstate, br)
  		var label_str := String(SquadDoctrine.LABELS.get(br, String(br).to_upper()))
  		var btn_txt := "%s  [MAX T%d]" % [label_str, t] if cost < 0 else "%s  [T%d -> T%d · %d RP]" % [label_str, t, t + 1, cost]
  		var db := UiKit.button(btn_txt, _on_doctrine_pressed.bind(br), settings)
  		db.name = "Doctrine_" + String(br)
  		db.custom_minimum_size = Vector2(0, 56)
  		db.add_theme_font_size_override("font_size", 18)
  		db.clip_text = true
  		db.disabled = cost < 0 or rp < cost
  		col.add_child(db)
  ```
- Add handler:
  ```gdscript
  func _on_doctrine_pressed(branch: StringName) -> void:
  	if progression == null:
  		return
  	if SquadDoctrine.unlock_next(progression.campaign_state, branch):
  		progression.save_to_disk()
  		var ta := get_node_or_null("/root/TacticalAudio")
  		if ta != null:
  			ta.play_blip(&"")
  		_rebuild_ui.call_deferred()
  ```

### B. Edit `scripts/ui/mission_prep_screen.gd`
1. In `_ready()`: merge saved profiles from `ps.profiles` onto `roster` by `operative_id` (matching `ArmoryScreen._ready()`) so trained stats propagate into `MissionPrepScreen`:
   - **BEFORE:**
   ```gdscript
   	var ps := ProgressionSave.load_from_disk()
   	unlocked = ps.unlocked_items()
   	roster = ArmoryScreen.default_roster()
   ```
   - **AFTER:**
   ```gdscript
   	var ps := ProgressionSave.load_from_disk()
   	unlocked = ps.unlocked_items()
   	var base := ArmoryScreen.default_roster()
   	var by_id: Dictionary = {}
   	for sp in ps.profiles:
   		var up := sp as UnitProfile
   		if up != null:
   			by_id[up.operative_id] = up
   	roster.clear()
   	for b in base:
   		roster.append(by_id.get(b.operative_id, b))
   ```
2. In `build_loadout()`: embed trained skills and doctrine bonus snapshot per deployed operative:
   - **BEFORE:**
   ```gdscript
   		out.append({
   			"roster_id": idx,
   			"codename": String(prof.codename).to_upper(),
   			"squad": String(squad_choices.get(idx, "red")),
   			"caliber": String(w_opt["caliber"]),
   			"armor_class": String(a_opt["armor_class"]),
   			"heartbeat_radius": int(t_opt["heartbeat_radius"]),
   		})
   ```
   - **AFTER:**
   ```gdscript
   		var ps2 := ProgressionSave.load_from_disk()
   		var hb_extra := SquadDoctrine.extra_heartbeat_radius(ps2.campaign_state)
   		var aim_extra := SquadDoctrine.bonus_firearms_stat(ps2.campaign_state)
   		var cp_bonus := SquadDoctrine.bonus_tapin_cp(ps2.campaign_state)
   		out.append({
   			"roster_id": idx,
   			"operative_id": prof.operative_id,
   			"codename": String(prof.codename).to_upper(),
   			"squad": String(squad_choices.get(idx, "red")),
   			"caliber": String(w_opt["caliber"]),
   			"armor_class": String(a_opt["armor_class"]),
   			"heartbeat_radius": int(t_opt["heartbeat_radius"]) + hb_extra,
   			"skills": {
   				"firearms": clampi(prof.effective_stat(&"firearms", 50) + aim_extra, 0, 100),
   				"demolitions": prof.effective_stat(&"demolitions", 50),
   				"stealth": prof.effective_stat(&"stealth", 50),
   				"leadership": prof.effective_stat(&"leadership", 50),
   			},
   			"cp_bonus": cp_bonus,
   		})
   ```

### C. Edit `scripts/planning/planning_root.gd`
1. In `_populate_world()`: apply `"skills"` and `"cp_bonus"` from `mission_loadout` onto `op` and `squads`:
   - **BEFORE:**
   ```gdscript
   		if i < mission_loadout.size():
   			var cfg: Dictionary = mission_loadout[i]
   			op.armor_class = StringName(String(cfg.get("armor_class", "light")))
   			op.heartbeat_radius = int(cfg.get("heartbeat_radius", 0))
   			world.combat.calibers[op.id] = StringName(String(cfg.get("caliber", "5.56")))
   ```
   - **AFTER:**
   ```gdscript
   		if i < mission_loadout.size():
   			var cfg: Dictionary = mission_loadout[i]
   			op.armor_class = StringName(String(cfg.get("armor_class", "light")))
   			op.heartbeat_radius = int(cfg.get("heartbeat_radius", 0))
   			world.combat.calibers[op.id] = StringName(String(cfg.get("caliber", "5.56")))
   			var sk_raw: Variant = cfg.get("skills", {})
   			if typeof(sk_raw) == TYPE_DICTIONARY:
   				var sk: Dictionary = sk_raw as Dictionary
   				for sk_k in sk.keys():
   					op.skills[StringName(String(sk_k))] = int(sk[sk_k])
   				var sq_name := _assigned_squad_for(i)
   				if squads.is_leader(sq_name, i) and sk.has("leadership"):
   					squads.set_leader_leadership(sq_name, int(sk["leadership"]))
   			var bonus_cp := int(cfg.get("cp_bonus", 0))
   			if bonus_cp > 0 and i == 0:
   				world.tapin_points = maxi(world.tapin_points, SimConstants.TAPIN_COMMAND_POINTS_MAX + bonus_cp)
   ```
2. In `_show_result()`: persist earned XP and ribbons onto `ProgressionSave.profiles` whenever a campaign operation completes cleanly:
   - Right after `ps.campaign_state[map_source] = letter` in `_show_result()`, match deployed `mission_loadout` `operative_id` entries to `ps.profiles` (creating default `UnitProfile` entries from `ArmoryScreen.default_roster()` if missing), call `up.earn_xp(rp_earned)`, and append `&"RIBBON_S_RANK"` when `letter == "S"`.

---

## Step 4.3 — Create & Run `tools/upgrade_campaign_encounters.py`

Write `tools/upgrade_campaign_encounters.py` (Python 3 stdlib, deterministic seed per filename) and run it **once** during Phase 4 to upgrade `data/maps/op02_night_shift.json` .. `data/maps/op10_sovereign_citadel.json`:
- Rules enforced by the script so **0 existing tests break**:
  - Do NOT touch `walls`, `doors`, `stair_links`, `insertion_zones`, `extraction_zones`, or `objectives`.
  - Do NOT touch `op01_glass_house.json` (already hand-tuned 32x24 5-ft benchmark) and ensure `op05_penthouse_lock.json` F1/F2 paths tested by `scene_smoke.gd` and `replay_manifest_harness.gd` remain obstacle-free!
  - Collect solid cells cleanly using axis-aligned wall segment expansion (`wall["a"]` -> `wall["b"]`) per floor, exclude border cells, solids, doors, and insertion cells, and pick `5` (early ops) to `8` (late ops) well-spaced defender coordinates deterministically using `random.Random(crc32(map_id))`, cycling archetypes `["patrol_sentry", "room_anchor", "tactical_flanker", "heavy_gunner", "tech_jammer"]`.
  - Add 1–2 `jammer_nodes` on `op06_redline_terminal.json` and `op09_signal_tower.json` on walkable non-insertion cells.
  - Validate with `godot --headless --path . --script res://tests/map_validation_harness.gd`.

```python
import json
import random
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MAPS_DIR = ROOT / "data" / "maps"
ARCHETYPES = ["patrol_sentry", "room_anchor", "tactical_flanker", "heavy_gunner", "tech_jammer"]


def solid_set(data: dict, floor: int) -> set[tuple[int, int]]:
    solids: set[tuple[int, int]] = set()
    w = int(data.get("width_cells", 32))
    h = int(data.get("height_cells", 24))
    for x in range(w):
        solids.add((x, 0))
        solids.add((x, h - 1))
    for y in range(h):
        solids.add((0, y))
        solids.add((w - 1, y))
    doors = {tuple(d["cell"]) for d in data.get("doors", []) if int(d.get("floor", 0)) == floor}
    for wall in data.get("walls", []):
        if int(wall.get("floor", 0)) != floor:
            continue
        ax, ay = int(wall["a"][0]), int(wall["a"][1])
        bx, by = int(wall["b"][0]), int(wall["b"][1])
        dx = 0 if ax == bx else (1 if bx > ax else -1)
        dy = 0 if ay == by else (1 if by > ay else -1)
        steps = max(abs(bx - ax), abs(by - ay)) + 1
        cx, cy = ax, ay
        for _ in range(steps):
            if 0 <= cx < w and 0 <= cy < h and (cx, cy) not in doors:
                solids.add((cx, cy))
            cx += dx
            cy += dy
    return solids


def upgrade_map(path: Path) -> None:
    data = json.loads(path.read_text(encoding="utf-8"))
    map_id = str(data.get("map_id", path.stem))
    if map_id == "op01_glass_house":
        return
    rng = random.Random(zlib.crc32(map_id.encode("utf-8")))
    floors = max(1, int(data.get("floors", 1)))
    w = int(data.get("width_cells", 32))
    h = int(data.get("height_cells", 24))
    target_total = 6 if floors == 1 else 8
    existing = list(data.get("ai_spawns", []))
    used = {(int(e["cell"][0]), int(e["cell"][1]), int(e.get("floor", 0))) for e in existing}
    ins_cells = {
        (int(c[0]), int(c[1]), int(z.get("floor", 0)))
        for z in data.get("insertion_zones", [])
        for c in z.get("cells", [])
    }
    candidates: list[tuple[int, int, int]] = []
    for fl in range(floors):
        sol = solid_set(data, fl)
        for y in range(3, h - 3):
            for x in range(max(w // 3, 6), w - 3):
                if (x, y) not in sol and (x, y, fl) not in ins_cells and (x, y, fl) not in used:
                    candidates.append((x, y, fl))
    rng.shuffle(candidates)
    seq = len(existing) + 1
    for x, y, fl in candidates:
        if len(existing) >= target_total:
            break
        if any(abs(x - ux) + abs(y - uy) < 4 and ufl == fl for ux, uy, ufl in used):
            continue
        used.add((x, y, fl))
        arch = ARCHETYPES[seq % len(ARCHETYPES)]
        existing.append({
            "id": f"ai_u{seq:02d}",
            "archetype": arch,
            "floor": fl,
            "cell": [x, y],
            "facing_deg": rng.choice([0, 90, 180, 270]),
            "patrol": [],
        })
        seq += 1
    data["ai_spawns"] = existing
    if map_id in ("op06_redline_terminal", "op09_signal_tower") and not data.get("jammer_nodes"):
        if candidates:
            jx, jy, jfl = candidates[0]
            data["jammer_nodes"] = [{"id": "jam_u01", "floor": jfl, "cell": [jx, jy]}]
    path.write_text(json.dumps(data, indent="\t") + "\n", encoding="utf-8")


if __name__ == "__main__":
    for p in sorted(MAPS_DIR.glob("op*.json")):
        upgrade_map(p)
```

---

## Step 4.4 — Create `tests/campaign_doctrine_harness.gd` & Wire CI

Verify `SquadDoctrine` unlock progression, `MissionPrepScreen.build_loadout()` carrying `skills` & `cp_bonus`, `CombatSystem` reaction/accuracy difference on skilled vs. unskilled operatives, and all 10 `data/maps/op*.json` having `>= 5` AI spawns while passing `MapEditorValidator`. Append CI step (`[DOCTRINE] RESULT PASS`).

---

## Step 4.5 — Phase 4 Gates & Explicit Commit
1. Run `python tools/upgrade_campaign_encounters.py`.
2. Recipe A (`HYGIENE_COMMENTS=0`, `SIM_PURITY_BAD=0`).
3. Recipe B (`$ClassToken = "SquadDoctrine"`).
4. Recipe C (all headless harnesses + `verify_assets.py --game`).
5. Explicit commit:
   ```
   git add scripts/meta/squad_doctrine.gd scripts/ui/hq_armory_screen.gd scripts/ui/mission_prep_screen.gd scripts/planning/planning_root.gd tools/upgrade_campaign_encounters.py data/maps/op02_night_shift.json data/maps/op03_iron_shutter.json data/maps/op04_silent_relay.json data/maps/op05_penthouse_lock.json data/maps/op06_redline_terminal.json data/maps/op07_blackwater_pier.json data/maps/op08_cold_vault.json data/maps/op09_signal_tower.json data/maps/op10_sovereign_citadel.json tests/campaign_doctrine_harness.gd .github/workflows/headless-ci.yml
   git commit -m "feat(meta,campaign): SquadDoctrine, loadout-to-sim bridge and OP-02..OP-10 encounters (CP-107)"
   ```
