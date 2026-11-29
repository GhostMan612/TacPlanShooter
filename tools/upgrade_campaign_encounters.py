#!/usr/bin/env python3
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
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
    path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    for p in sorted(MAPS_DIR.glob("op*.json")):
        upgrade_map(p)
