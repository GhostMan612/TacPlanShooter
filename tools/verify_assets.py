#!/usr/bin/env python3
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
import argparse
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
    print(f"VERIFY_ASSETS {'PASS' if failures == 0 else 'FAIL'} failures={failures} warnings={warnings}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())


