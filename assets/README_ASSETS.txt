TacPlanShooter Art Pack
Unzip directly into your repo root (C:\TacPlan Shooter\).

Folders:
- assets/sprites/     (top-down operatives + full sheet; glow sprites for VFX)
- assets/icons/       (7 live SVG icons: 3 stances + 4 go-codes, via IconRegistry)
- assets/textures/    (shared tilesets + seamless textures used by every theme)
- assets/audio/       (synthesized placeholder WAVs — real recordings are PR-K)

Removed by PR-I (dead assets, 2026-12-04): assets/portraits/,
assets/screens/, assets/icons/raster/, assets/icons/svg/ and the unwired
top-level SVGs, vehicle/drone sprites, and per-theme atlases under
addons/tacplanshooter_themes/ (themes are palette swaps in registry.json).
Restore from git history if a future UI wires them.
