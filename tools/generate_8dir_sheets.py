#!/usr/bin/env python3
import math
import struct
import zlib
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "assets" / "sprites" / "8dir"
OUT.mkdir(parents=True, exist_ok=True)

SHEETS = {
    "op_pointman_8dir": ((38, 54, 74, 255), (90, 200, 255, 255), (110, 130, 150, 255), "carbine", False),
    "op_breacher_8dir": ((42, 42, 48, 255), (255, 150, 60, 255), (130, 130, 138, 255), "shotgun", False),
    "op_shield_8dir": ((52, 58, 66, 255), (120, 190, 255, 255), (150, 155, 165, 255), "carbine", True),
    "op_tech_8dir": ((28, 66, 70, 255), (80, 240, 210, 255), (90, 110, 116, 255), "pdw", False),
    "hostile_sentry_8dir": ((72, 34, 38, 255), (255, 80, 70, 255), (90, 96, 64, 255), "rifle", False),
    "hostage_8dir": ((190, 175, 40, 255), (90, 225, 245, 255), (220, 215, 120, 255), "none", False),
}

IMPORT_TEMPLATE = """[remap]

importer="texture"
type="CompressedTexture2D"
uid="uid://p5{name}"
path="res://.godot/imported/{name}.png-8dir.ctex"
metadata={{
"vram_texture": false
}}

[deps]

source_file="res://assets/sprites/8dir/{name}.png"
dest_files=["res://.godot/imported/{name}.png-8dir.ctex"]

[params]

compress/mode=0
compress/high_quality=false
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=false
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=1
"""


def chunk(tag: bytes, data: bytes) -> bytes:
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)


def write_png(path: Path, pixels: bytearray, width: int, height: int) -> None:
    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)
        raw.extend(pixels[y * stride:(y + 1) * stride])
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    blob = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    path.write_bytes(blob)


class Canvas:
    def __init__(self, width: int, height: int):
        self.w = width
        self.h = height
        self.px = bytearray(width * height * 4)

    def set(self, x: int, y: int, color: tuple[int, int, int, int]) -> None:
        if 0 <= x < self.w and 0 <= y < self.h:
            i = (y * self.w + x) * 4
            self.px[i:i + 4] = bytes(color)

    def circle(self, cx: int, cy: int, r: int, color: tuple[int, int, int, int]) -> None:
        for y in range(cy - r, cy + r + 1):
            for x in range(cx - r, cx + r + 1):
                if (x - cx) * (x - cx) + (y - cy) * (y - cy) <= r * r:
                    self.set(x, y, color)

    def line(self, a: tuple[int, int], b: tuple[int, int], color: tuple[int, int, int, int], width: int = 1) -> None:
        x0, y0 = a
        x1, y1 = b
        steps = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(steps + 1):
            x = int(round(x0 + (x1 - x0) * i / steps))
            y = int(round(y0 + (y1 - y0) * i / steps))
            for dy in range(width):
                self.set(x, y + dy, color)

    def polygon(self, pts: list[tuple[int, int]], color: tuple[int, int, int, int]) -> None:
        ys = [p[1] for p in pts]
        for y in range(min(ys), max(ys) + 1):
            xs = []
            for i in range(len(pts)):
                ax, ay = pts[i]
                bx, by = pts[(i + 1) % len(pts)]
                if ay == by:
                    continue
                if min(ay, by) <= y < max(ay, by):
                    xs.append(int(round(ax + (y - ay) * (bx - ax) / (by - ay))))
            xs.sort()
            for i in range(0, len(xs) - 1, 2):
                for x in range(xs[i], xs[i + 1] + 1):
                    self.set(x, y, color)


def rotate(local: tuple[int, int], angle: float) -> tuple[int, int]:
    x, y = local
    c = math.cos(angle)
    s = math.sin(angle)
    return (int(round(32 + x * c - y * s)), int(round(32 + x * s + y * c)))


def draw_frame(c: Canvas, angle: float, spec: tuple) -> None:
    body, visor, gear, weapon, shield = spec
    shoulder = [rotate(p, angle) for p in [(-9, -11), (8, -11), (12, 0), (8, 11), (-9, 11), (-13, 0)]]
    c.polygon(shoulder, body)
    helm = rotate((6, 0), angle)
    c.circle(helm[0], helm[1], 7, gear)
    vp = rotate((11, 0), angle)
    c.circle(vp[0], vp[1], 3, visor)
    if weapon != "none":
        length = 22 if weapon == "shotgun" else 18
        c.line(rotate((10, -4), angle), rotate((10 + length, -4), angle), gear, 3 if weapon == "shotgun" else 2)
    if shield:
        c.line(rotate((15, -13), angle), rotate((15, 13), angle), (90, 170, 235, 255), 5)
    c.line(rotate((-10, -8), angle), rotate((-10, 8), angle), (18, 22, 28, 255), 3)


def build(name: str, spec: tuple) -> None:
    sheet = Canvas(512, 64)
    for i in range(8):
        frame = Canvas(64, 64)
        draw_frame(frame, math.radians(i * 45), spec)
        for y in range(64):
            src = y * 64 * 4
            dst = (y * 512 + i * 64) * 4
            sheet.px[dst:dst + 256] = frame.px[src:src + 256]
    write_png(OUT / (name + ".png"), sheet.px, 512, 64)
    (OUT / (name + ".png.import")).write_text(IMPORT_TEMPLATE.format(name=name), encoding="utf-8")
    print(f"{name}: 512x64 frames=8")


if __name__ == "__main__":
    for key, value in SHEETS.items():
        build(key, value)
