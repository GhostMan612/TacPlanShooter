#!/usr/bin/env python3
# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
import math
from pathlib import Path

from PIL import Image, ImageDraw

OUT = Path(r"C:\TacPlan Shooter\assets\sprites\8dir")
OUT.mkdir(parents=True, exist_ok=True)

SHEETS = {
    "op_pointman_8dir": ((38, 54, 74), (90, 200, 255), (110, 130, 150), "carbine", False),
    "op_breacher_8dir": ((42, 42, 48), (255, 150, 60), (130, 130, 138), "shotgun", False),
    "op_shield_8dir": ((52, 58, 66), (120, 190, 255), (150, 155, 165), "carbine", True),
    "op_tech_8dir": ((28, 66, 70), (80, 240, 210), (90, 110, 116), "pdw", False),
    "hostile_sentry_8dir": ((72, 34, 38), (255, 80, 70), (90, 96, 64), "rifle", False),
    "hostage_8dir": ((190, 175, 40), (90, 225, 245), (220, 215, 120), "none", False),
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


def rotate(local: tuple[int, int], angle: float) -> tuple[int, int]:
    x, y = local
    c = math.cos(angle)
    s = math.sin(angle)
    return (int(round(32 + x * c - y * s)), int(round(32 + x * s + y * c)))


def draw_frame(draw: ImageDraw.ImageDraw, angle: float, body, visor, gear, weapon: str, shield: bool) -> None:
    shoulder = [rotate(p, angle) for p in [(-9, -11), (8, -11), (12, 0), (8, 11), (-9, 11), (-13, 0)]]
    draw.polygon(shoulder, fill=(*body, 255), outline=(*gear, 255))
    helm = rotate((6, 0), angle)
    draw.ellipse([helm[0] - 7, helm[1] - 7, helm[0] + 7, helm[1] + 7], fill=(*gear, 255))
    visor_p = rotate((11, 0), angle)
    draw.ellipse([visor_p[0] - 3, visor_p[1] - 3, visor_p[0] + 3, visor_p[1] + 3], fill=(*visor, 255))
    if weapon != "none":
        barrel_len = 22 if weapon == "shotgun" else 18
        start = rotate((10, -4), angle)
        end = rotate((10 + barrel_len, -4), angle)
        draw.line([start, end], fill=(*gear, 255), width=3 if weapon == "shotgun" else 2)
    if shield:
        bar_a = rotate((15, -13), angle)
        bar_b = rotate((15, 13), angle)
        draw.line([bar_a, bar_b], fill=(90, 170, 235, 255), width=5)
    foot_a = rotate((-10, -8), angle)
    foot_b = rotate((-10, 8), angle)
    draw.line([foot_a, foot_b], fill=(18, 22, 28, 255), width=3)


def build(name: str, spec: tuple) -> None:
    body, visor, gear, weapon, shield = spec
    sheet = Image.new("RGBA", (512, 64), (0, 0, 0, 0))
    draw = ImageDraw.Draw(sheet)
    for i in range(8):
        frame = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
        draw_frame(ImageDraw.Draw(frame), math.radians(i * 45), body, visor, gear, weapon, shield)
        sheet.paste(frame, (i * 64, 0))
    sheet.save(OUT / (name + ".png"))
    imp = OUT / (name + ".png.import")
    imp.write_text(IMPORT_TEMPLATE.format(name=name), encoding="utf-8")
    print(f"{name}: {sheet.width}x{sheet.height} frames=8")


if __name__ == "__main__":
    for key, value in SHEETS.items():
        build(key, value)
