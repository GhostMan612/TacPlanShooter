#!/usr/bin/env python3
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
import argparse
import hashlib
import json
import os
import re
import struct
import subprocess
import sys
import zlib
from pathlib import Path

ASSET_SUFFIXES = {".png", ".jpg", ".jpeg", ".svg", ".wav"}
REFERENCE_FILES = [
    "scripts/tileset_theme_registry.gd", "scripts/ui/icon_registry.gd",
    "scripts/audio/tactical_audio.gd", "scripts/view3d/world_view_3d.gd",
]
# m48: roots whose files must ship a committed .import (fail if missing).
# "themes" does not exist in the tree (themes live under addons/); it is
# kept so a future themes/ directory is gated the same way assets/ is.
IMPORT_STRICT_ROOTS = ("assets", "themes", "addons/tacplanshooter_themes")
# m48: the vendored pack. 30 of its importable files ship with NO
# committed .import, so a missing .import here is REPORTED, not failed:
# "MISSING IMPORT (known, PR-I)". PR-I deleted the other 12 (the pack's
# android_icons/raw/screens files, all unreferenced) but did NOT commit
# generated .import files for the 30 live sprites/tilesets: there is no
# Godot binary on the build VM, and .import metadata (uids, imported-path
# hashes) cannot be hand-written trustworthily. First-import behavior is
# therefore DOCUMENTED, not fixed: both CI workflows run two --headless
# --editor import passes that regenerate imports in-workspace, so a fresh
# clone/export depends on first-import defaults (e.g. no committed
# normal/specular import flags for the _n/_s textures). If a future run
# commits real editor-generated .import files for these 30, move this entry
# into IMPORT_STRICT_ROOTS so the gate fails on any regression. Until then
# a strict scan would turn CI red on the current tree for a known,
# pre-existing gap.
IMPORT_REPORT_ROOTS = ("addons/tacplanshooter_hd",)
# m36 (reverse check): directories whose contents are loaded by string
# construction rather than by a literal res:// path, so a literal scan
# cannot see the references. Verified in code: TacticalAudio builds
# res://assets/audio/<name>.wav (tactical_audio.gd) and IconRegistry builds
# res://assets/icons/<name>.svg (icon_registry.gd).
# PR-I removed the assets/icons/svg/ entry with that directory: the svg/
# fallback was deleted from IconRegistry, so nothing constructs an svg/
# path any more. A new dynamic loader must add its directory here or its
# assets will be reported as unreferenced.
CONSTRUCTED_PATH_DIRS = (
    "res://assets/audio/",
    "res://assets/icons/",
)
# PF-I (P-m5): asset-budget linter. Hard-fail assertions — the gate fails
# the job (both CI invocations are bare `python3 tools/verify_assets.py
# --game`, no `|| true`). These checks FAIL on the pre-PF-C / pre-PF-J tree
# by design: 3D textures are still Lossless (PF-C flips them to VRAM
# Compressed) and the P-m6 tilesets are still duplicated (PF-J dedupes
# them). Do NOT weaken the thresholds to pass the current tree — this PR
# merges after PF-C + PF-J, and the acceptance fixture (flip one texture
# back to compress/mode=0) proves the gate bites.
MAX_TEXTURE_SIDE_PX = 2048
VRAM_COMPRESS_MODE = 2  # Godot compress/mode: 0 Lossless, 1 Lossy, 2 VRAM
MAX_AUDIO_TOTAL_BYTES = 10 * 1024 * 1024
MAX_SINGLE_WAV_BYTES = 5 * 1024 * 1024
MAX_MESH_TRIS = 5000  # book's per-prop budget, 2k-5k tris
# Roots whose files ship (export_filter=all_resources, minus
# tests/tools/blueprints/docs). Budget scans cover these roots.
BUDGET_SCAN_ROOTS = ("assets", "themes", "addons")
TEXTURE_SUFFIXES = {".png", ".jpg", ".jpeg", ".svg"}
MESH_SUFFIXES = {".obj", ".gltf", ".glb", ".fbx", ".dae"}
AUDIO_SUFFIXES = {".wav", ".ogg", ".mp3"}
# m36: file types scanned for res:// references. Docs (.md) and scripts
# (.py/.ps1) are deliberately excluded: a mention in a blueprint is not a
# reference by the game.
REVERSE_SCAN_SUFFIXES = {".gd", ".tscn", ".tres", ".json", ".godot"}


def tracked(root: Path, rel: Path) -> bool:
    repo = root
    result = subprocess.run(["git", "-C", str(repo), "ls-files", "--error-unmatch", rel.as_posix()], capture_output=True)
    return result.returncode == 0


def png_alpha(path: Path) -> tuple:
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        return (False, 255)
    pos, ihdr, idat = 8, None, bytearray()
    while pos + 8 <= len(data):
        size = struct.unpack(">I", data[pos:pos + 4])[0]
        kind = data[pos + 4:pos + 8]
        chunk = data[pos + 8:pos + 8 + size]
        if kind == b"IHDR":
            ihdr = struct.unpack(">IIBBBBB", chunk)
        elif kind == b"IDAT":
            idat.extend(chunk)
        pos += 12 + size
    if ihdr is None:
        return (False, 255)
    width, height, depth, color, _, _, interlace = ihdr
    if depth != 8 or color != 6 or interlace != 0:
        return (False, 255)
    raw = zlib.decompress(bytes(idat))
    return (True, raw[4])


def _collect_references(root: Path) -> set:
    """Every literal res:// path mentioned in code/scene/resource/data files.

    Only exact paths are collected: a directory mention such as
    "res://assets/icons/" does not by itself mark the files under it as
    referenced (see CONSTRUCTED_PATH_DIRS for the verified exceptions).
    """
    pattern = re.compile(r"res://[A-Za-z0-9_./-]+")
    refs = set()
    for path in root.rglob("*"):
        if not path.is_file() or path.suffix.lower() not in REVERSE_SCAN_SUFFIXES:
            continue
        if ".git" in path.parts or ".godot" in path.parts:
            continue
        try:
            text = path.read_text(encoding="utf-8", errors="ignore")
        except OSError:
            continue
        refs.update(pattern.findall(text))
    return refs


def _is_dynamic_prefix(root: Path, rel_path: str) -> int:
    """Count of real files built from a dynamic path stem, or 0.

    Code that builds a path with a format string (e.g.
    "res://assets/audio/sfx_ui_squelch_%02d.wav") leaves only the literal
    stem ("res://assets/audio/sfx_ui_squelch_") in the source, and the
    --game regex captures that stem, which names no real file. Such a stem
    is a live dynamic prefix — not a missing reference — when at least one
    real file in the same directory starts with it. The rule is
    deliberately narrow so it cannot mask a real failure:

    - a match ending in "/" is a directory reference, never a stem;
    - a match ending in a file extension (".wav", ".svg", ...) is a
      complete filename, never a stem — if it does not exist, it fails;
    - only files (not directories) in the stem's own directory count, and
      ".import" sidecars do not count (they share the stem but are not
      files the code builds a path to).
    """
    if rel_path.endswith("/"):
        return 0
    stem = Path(rel_path)
    if stem.suffix:
        return 0
    parent = root / stem.parent
    if not parent.is_dir():
        return 0
    return sum(1 for child in parent.iterdir()
               if child.is_file() and not child.name.endswith(".import")
               and child.name.startswith(stem.name))


def _png_dims(path: Path):
    """(width, height) from a PNG IHDR, or None if unreadable."""
    try:
        data = path.read_bytes()
    except OSError:
        return None
    if len(data) < 24 or data[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    return struct.unpack(">II", data[16:24])


def _jpg_dims(path: Path):
    """(width, height) from a JPEG SOF0/1/2 marker, or None if unreadable."""
    try:
        data = path.read_bytes()
    except OSError:
        return None
    if len(data) < 4 or data[0:2] != b"\xff\xd8":
        return None
    i = 2
    while i + 9 <= len(data):
        if data[i] != 0xFF:
            i += 1
            continue
        marker = data[i + 1]
        if marker in (0xC0, 0xC1, 0xC2):
            height, width = struct.unpack(">HH", data[i + 5:i + 9])
            return (width, height)
        if marker in (0xD8, 0xD9) or 0xD0 <= marker <= 0xD7:
            i += 2
            continue
        length = struct.unpack(">H", data[i + 2:i + 4])[0]
        i += 2 + length
    return None


def _svg_dims(path: Path):
    """(width, height) from an SVG width/height or viewBox, or None."""
    try:
        text = path.read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return None
    head = text[:2048]
    w = re.search(r'width="([\d.]+)(?:px)?"', head)
    h = re.search(r'height="([\d.]+)(?:px)?"', head)
    if w and h:
        return (float(w.group(1)), float(h.group(1)))
    vb = re.search(r'viewBox="([\d.\s-]+)"', head)
    if vb:
        parts = vb.group(1).split()
        if len(parts) == 4:
            return (float(parts[2]), float(parts[3]))
    return None


def _texture_dims(path: Path):
    """(width, height) of a texture file, or None if it cannot be read."""
    suffix = path.suffix.lower()
    if suffix == ".png":
        return _png_dims(path)
    if suffix in (".jpg", ".jpeg"):
        return _jpg_dims(path)
    if suffix == ".svg":
        return _svg_dims(path)
    return None


def _import_params(path: Path) -> dict:
    """key -> value pairs from a Godot .import file (all sections)."""
    params = {}
    try:
        text = path.read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return params
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("[") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        params[key.strip()] = value.strip().strip('"')
    return params


def _collect_3d_textures(root: Path) -> set:
    """Repo-relative posix paths of raster textures used by a 3D material.

    File-level heuristic, deliberate: a texture named in a file that
    declares or uses StandardMaterial3D is treated as 3D-used. That
    matches the repo today — world_view_3d.gd loads the floor textures and
    names the unit/glow sprite paths, vfx_3d.gd loads the glow sprites,
    and the two HD .tres StandardMaterial3D files reference their sprites
    by relative ExtResource paths (resolved here). A 2D-only texture named
    in such a file would be a false positive — none exists today; if one
    appears, narrow the scan instead of weakening the check. SVGs are
    excluded (vector imports have no compress/mode) and missing files are
    the --game reference check's job, not this one's.
    """
    res_pat = re.compile(r"res://[A-Za-z0-9_./-]+\.(?:png|jpg|jpeg|svg)")
    ext_block = re.compile(r"\[ext_resource[^\]]*\]")
    refs = set()
    for path in root.rglob("*"):
        if not path.is_file() or path.suffix.lower() not in {".gd", ".tscn", ".tres"}:
            continue
        if ".git" in path.parts or ".godot" in path.parts:
            continue
        try:
            text = path.read_text(encoding="utf-8", errors="ignore")
        except OSError:
            continue
        if "StandardMaterial3D" not in text:
            continue
        for match in res_pat.findall(text):
            refs.add(match.replace("res://", ""))
        for block in ext_block.findall(text):
            if 'type="Texture2D"' not in block:
                continue
            pm = re.search(r'path="([^"]+)"', block)
            if not pm:
                continue
            target = pm.group(1)
            if target.startswith("res://"):
                refs.add(target.replace("res://", ""))
                continue
            cand = Path(os.path.normpath(path.parent / target))
            try:
                refs.add(cand.relative_to(root).as_posix())
            except ValueError:
                continue
    out = set()
    for rel in refs:
        if Path(rel).suffix.lower() == ".svg":
            continue
        if (root / rel).is_file():
            out.add(rel)
    return out


def _obj_tri_count(path: Path):
    """Triangle count of a Wavefront .obj (faces triangulated as n-2)."""
    try:
        text = path.read_text(encoding="utf-8", errors="ignore")
    except OSError:
        return None
    tris = 0
    for line in text.splitlines():
        if not line.startswith("f "):
            continue
        verts = line.split()[1:]
        if len(verts) >= 3:
            tris += len(verts) - 2
    return tris


def _gltf_tri_count(path: Path):
    """Triangle count of a .gltf (JSON) or .glb (JSON chunk) file."""
    try:
        if path.suffix.lower() == ".glb":
            data = path.read_bytes()
            if len(data) < 20 or data[0:4] != b"glTF":
                return None
            json_len = struct.unpack("<I", data[12:16])[0]
            payload = json.loads(data[20:20 + json_len])
        else:
            payload = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError, struct.error):
        return None
    accessors = payload.get("accessors", [])
    tris = 0
    for mesh in payload.get("meshes", []):
        for prim in mesh.get("primitives", []):
            if prim.get("mode", 4) != 4:  # 4 = TRIANGLES; skip lines/points
                continue
            try:
                if "indices" in prim:
                    count = accessors[prim["indices"]]["count"]
                else:
                    count = accessors[prim["attributes"]["POSITION"]]["count"]
            except (IndexError, KeyError, TypeError):
                return None
            tris += count // 3
    return tris


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=str(Path(__file__).resolve().parent.parent))
    ap.add_argument("--game", action="store_true")
    ap.add_argument("--fail-on-unreferenced", action="store_true",
                    help="m36: fail the gate on unreferenced assets instead of "
                    "only reporting them (off by default; do not flip on until "
                    "the check follows .tres-relative references — the vendored "
                    "pack's live files are reported as unreferenced today)")
    args = ap.parse_args()
    root = Path(args.root).resolve()
    failures = 0
    warnings = 0
    search_roots = [root / p for p in ("assets", "themes") if (root / p).exists()]
    # m48: strict .import scan. This covers addons/tacplanshooter_themes/
    # (its media files were deleted by PR-I as dead, so the directory now
    # holds only registry.json and the scan is a no-op there until a theme
    # ships media again).
    for base in [root / p for p in IMPORT_STRICT_ROOTS if (root / p).exists()]:
        for path in base.rglob("*"):
            if not path.is_file() or path.suffix.lower() not in ASSET_SUFFIXES:
                continue
            imp = Path(str(path) + ".import")
            if not imp.exists():
                print(f"MISSING IMPORT {path.relative_to(root)}")
                failures += 1
            elif not tracked(root, path.relative_to(root)) or not tracked(root, imp.relative_to(root)):
                print(f"UNTRACKED {path.relative_to(root)}")
                failures += 1
    # m48: report-only .import scan for the vendored pack (see
    # IMPORT_REPORT_ROOTS). Missing .import files are printed so the gap
    # stays visible in the log, but they do not fail the gate.
    for base in [root / p for p in IMPORT_REPORT_ROOTS if (root / p).exists()]:
        for path in base.rglob("*"):
            if not path.is_file() or path.suffix.lower() not in ASSET_SUFFIXES:
                continue
            if not Path(str(path) + ".import").exists():
                print(f"MISSING IMPORT (known, PR-I) {path.relative_to(root)}")
                warnings += 1
    for base in search_roots:
        for path in base.rglob("*.png"):
            if "sprites" not in path.parts:
                continue
            try:
                rgba, corner_alpha = png_alpha(path)
                if not rgba:
                    print(f"NOT RGBA {path.relative_to(root)}")
                    failures += 1
                elif corner_alpha != 0:
                    print(f"OPAQUE EDGE {path.relative_to(root)}")
                    failures += 1
            except Exception as exc:
                print(f"BAD IMAGE {path.relative_to(root)} {exc}")
                failures += 1
    # PF-I (P-m5): asset budgets. Hard failures — see the constants at the
    # top of this file. These run on every invocation, not just --game:
    # they are about shipped assets, not game references.
    # (a) No texture over 2048 px on a side.
    n_textures = 0
    for base in [root / p for p in BUDGET_SCAN_ROOTS if (root / p).exists()]:
        for path in base.rglob("*"):
            if not path.is_file() or path.suffix.lower() not in TEXTURE_SUFFIXES:
                continue
            n_textures += 1
            dims = _texture_dims(path)
            if dims is None:
                print(f"DIMS UNKNOWN {path.relative_to(root)}")
                warnings += 1
                continue
            if max(dims) > MAX_TEXTURE_SIDE_PX:
                print(f"TEXTURE TOO LARGE {path.relative_to(root)} "
                      f"{dims[0]:g}x{dims[1]:g} (max side {MAX_TEXTURE_SIDE_PX})")
                failures += 1
    # (b) Any texture referenced from a 3D material / StandardMaterial3D
    # must be VRAM Compressed with mipmaps. A referenced texture with no
    # .import at all is a WARNING, not a failure (m48: the 30 vendored HD
    # PNGs ship with no committed .import and are report-only until real
    # editor-generated .import files land — but the day one lands, this
    # check reads it).
    three_d = _collect_3d_textures(root)
    n_vram_unverified = 0
    for rel in sorted(three_d):
        imp = root / (rel + ".import")
        if not imp.exists():
            print(f"VRAM MODE UNVERIFIED {rel} (no .import; first-import defaults apply)")
            warnings += 1
            n_vram_unverified += 1
            continue
        params = _import_params(imp)
        mode = params.get("compress/mode")
        if mode != str(VRAM_COMPRESS_MODE):
            print(f"VRAM MODE {rel} compress/mode={mode} (want {VRAM_COMPRESS_MODE})")
            failures += 1
        gen = params.get("mipmaps/generate")
        if gen != "true":
            print(f"VRAM MIPMAPS {rel} mipmaps/generate={gen} (want true)")
            failures += 1
    # (c) No duplicate blob: the same content under two paths (catches the
    # P-m6 duplicated tilesets). Compares file bytes, not names.
    seen_hashes = {}
    for base in [root / p for p in BUDGET_SCAN_ROOTS if (root / p).exists()]:
        for path in sorted(base.rglob("*")):
            if not path.is_file() or path.suffix.lower() not in ASSET_SUFFIXES:
                continue
            try:
                digest = hashlib.sha256(path.read_bytes()).hexdigest()
            except OSError:
                continue
            seen_hashes.setdefault(digest, []).append(path.relative_to(root).as_posix())
    dup_groups = 0
    for digest in sorted(seen_hashes, key=lambda d: min(seen_hashes[d])):
        paths = seen_hashes[digest]
        if len(paths) > 1:
            print(f"DUPLICATE BLOB {digest[:12]} {' '.join(paths)}")
            failures += 1
            dup_groups += 1
    # (d) Shipped audio budget: total <= 10 MB, no single WAV > 5 MB.
    audio_total = 0
    for base in [root / p for p in BUDGET_SCAN_ROOTS if (root / p).exists()]:
        for path in base.rglob("*"):
            if not path.is_file() or path.suffix.lower() not in AUDIO_SUFFIXES:
                continue
            size = path.stat().st_size
            audio_total += size
            if path.suffix.lower() == ".wav" and size > MAX_SINGLE_WAV_BYTES:
                print(f"WAV TOO LARGE {path.relative_to(root)} {size} bytes "
                      f"(max {MAX_SINGLE_WAV_BYTES})")
                failures += 1
    if audio_total > MAX_AUDIO_TOTAL_BYTES:
        print(f"AUDIO TOTAL TOO LARGE {audio_total} bytes (max {MAX_AUDIO_TOTAL_BYTES})")
        failures += 1
    # (e) Mesh tri-count guard. Vacuous today (zero mesh files in the repo)
    # and meant to stay that way until the first import: it blocks the
    # first bad mesh instead of discovering it after the fact. .fbx/.dae
    # cannot be tri-counted with the stdlib, so they warn for a hand check.
    mesh_count = 0
    mesh_max_tris = 0
    for base in [root / p for p in BUDGET_SCAN_ROOTS if (root / p).exists()]:
        for path in base.rglob("*"):
            if not path.is_file() or path.suffix.lower() not in MESH_SUFFIXES:
                continue
            mesh_count += 1
            rel = path.relative_to(root)
            if path.suffix.lower() == ".obj":
                tris = _obj_tri_count(path)
            elif path.suffix.lower() in (".gltf", ".glb"):
                tris = _gltf_tri_count(path)
            else:
                print(f"MESH TRI COUNT UNVERIFIED {rel} (format not parsed; check by hand)")
                warnings += 1
                continue
            if tris is None:
                print(f"MESH UNREADABLE {rel}")
                failures += 1
                continue
            mesh_max_tris = max(mesh_max_tris, tris)
            if tris > MAX_MESH_TRIS:
                print(f"MESH TOO MANY TRIS {rel} {tris} tris (max {MAX_MESH_TRIS})")
                failures += 1
    if args.game:
        # M8: non-capturing group. With a capturing group, findall() returned
        # only the directory prefix ("assets", "addons/..."), which always
        # exists, so MISSING REFERENCE could never print. With (?:...) it
        # returns the full res:// path, and the existence check below is real.
        pattern = re.compile(r'res://(?:assets|addons/tacplanshooter_hd|addons/tacplanshooter_themes)/[A-Za-z0-9_./-]+')
        for rel in REFERENCE_FILES:
            f = root / rel
            if not f.exists():
                continue
            for match in pattern.findall(f.read_text(encoding="utf-8")):
                target = root / match.replace("res://", "")
                if target.exists():
                    continue
                # A format-string stem (e.g. sfx_ui_squelch_%02d) names no
                # real file by itself: the files built from it live beside
                # it. _is_dynamic_prefix() distinguishes that live stem
                # from a genuinely missing reference.
                built = _is_dynamic_prefix(root, match.replace("res://", ""))
                if built:
                    print(f"DYNAMIC PREFIX {match} in {rel} ({built} files)")
                    continue
                print(f"MISSING REFERENCE {match} in {rel}")
                failures += 1
        # m36: reverse dead-asset check. The forward check above proves
        # referenced paths exist; this proves assets are referenced at all.
        # REPORT-ONLY by default: PR-I deleted the audit's known-dead sets
        # (per-theme atlases, raster icons, screen refs, portraits,
        # vehicle/drone sprites, the pack's android_icons/raw/screens
        # files), but the vendored pack's live sprites/tilesets are still
        # reported: the check only sees literal res:// paths, and the pack
        # is referenced through relative .tres chains, not res:// paths.
        # Pass --fail-on-unreferenced (or move the flip into CI) once the
        # check learns to follow .tres-relative references. An asset counts
        # as referenced if its exact res:// path appears in a scanned file,
        # or if it sits under a CONSTRUCTED_PATH_DIRS directory (dynamic
        # loading, verified).
        refs = _collect_references(root)
        unreferenced = []
        for base in [root / "assets", root / "addons/tacplanshooter_themes",
                     root / "addons/tacplanshooter_hd"]:
            if not base.exists():
                continue
            for path in base.rglob("*"):
                if not path.is_file() or path.suffix.lower() not in ASSET_SUFFIXES:
                    continue
                rel = "res://" + path.relative_to(root).as_posix()
                if rel in refs:
                    continue
                if any(rel.startswith(d) for d in CONSTRUCTED_PATH_DIRS):
                    continue
                unreferenced.append(rel)
        for rel in sorted(unreferenced):
            print(f"UNREFERENCED ASSET {rel}")
        if unreferenced:
            print(f"UNREFERENCED ASSET count={len(unreferenced)} (report-only; pack files are .tres-relative references, see m36 comment)")
            if args.fail_on_unreferenced:
                failures += len(unreferenced)
            else:
                warnings += len(unreferenced)
    if not (root / "PROVENANCE.md").exists() and not (root / "THIRD_PARTY_LICENSES.md").exists():
        print("MISSING PROVENANCE.md")
        failures += 1
    print(f"BUDGETS textures={n_textures} vram_3d_checked={len(three_d)} "
          f"vram_unverified={n_vram_unverified} dup_groups={dup_groups} "
          f"audio_mb={audio_total / 1048576:.2f} meshes={mesh_count} "
          f"mesh_max_tris={mesh_max_tris}")
    print(f"VERIFY_ASSETS {'PASS' if failures == 0 else 'FAIL'} failures={failures} warnings={warnings}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())


