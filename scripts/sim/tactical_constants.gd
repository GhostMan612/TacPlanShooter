# ============================================================
# As Above, So Below. As Within, So Without.
# The Future Dictates the Past and the Past is Always Present.
# ============================================================
class_name TacticalConstants
extends Resource


@export_group("HealthAndIncap")
@export var max_health: int = 100
@export var incapacitation_threshold: int = 25
@export var lethal_bleedout_ticks: int = 360

@export_group("MovementAndStances")
@export var cell_size_px: int = SimConstants.GRID_CELL_SIZE_PX
@export var speed_blitz_px_per_sec: int = 102
@export var speed_normal_px_per_sec: int = 64
@export var speed_cautious_px_per_sec: int = 32
@export var operative_fov_rad: float = 1.80

@export_group("BreachAndOrdnance")
@export var breach_blast_radius_cells: int = 2
@export var breach_damage_wall_threshold: int = 3
@export var gas_max_density: int = 255
@export var gas_spread_interval_ticks: int = 15
@export var gas_decay_per_step: int = 8
@export var throw_min_speed_px: int = 180
@export var throw_max_speed_px: int = 420
@export var breach_hitstop_ticks: int = 4
@export var flashbang_hitstop_ticks: int = 3

@export_group("PoolsAndLockstep")
@export var max_projectiles: int = 128
@export var max_vfx: int = 360
@export var lockstep_input_delay_ticks: int = SimConstants.LOCKSTEP_INPUT_DELAY_TICKS


func to_dict() -> Dictionary:
	return {
		"max_health": max_health,
		"incapacitation_threshold": incapacitation_threshold,
		"lethal_bleedout_ticks": lethal_bleedout_ticks,
		"cell_size_px": cell_size_px,
		"speed_blitz_px_per_sec": speed_blitz_px_per_sec,
		"speed_normal_px_per_sec": speed_normal_px_per_sec,
		"speed_cautious_px_per_sec": speed_cautious_px_per_sec,
		"operative_fov_rad": snappedf(operative_fov_rad, 0.0001),
		"breach_blast_radius_cells": breach_blast_radius_cells,
		"breach_damage_wall_threshold": breach_damage_wall_threshold,
		"gas_max_density": gas_max_density,
		"gas_spread_interval_ticks": gas_spread_interval_ticks,
		"gas_decay_per_step": gas_decay_per_step,
		"throw_min_speed_px": throw_min_speed_px,
		"throw_max_speed_px": throw_max_speed_px,
		"breach_hitstop_ticks": breach_hitstop_ticks,
		"flashbang_hitstop_ticks": flashbang_hitstop_ticks,
		"max_projectiles": max_projectiles,
		"max_vfx": max_vfx,
		"lockstep_input_delay_ticks": lockstep_input_delay_ticks,
	}


static func from_dict(d: Dictionary) -> TacticalConstants:
	var c := TacticalConstants.new()
	c.max_health = int(d.get("max_health", c.max_health))
	c.incapacitation_threshold = int(d.get("incapacitation_threshold", c.incapacitation_threshold))
	c.lethal_bleedout_ticks = int(d.get("lethal_bleedout_ticks", c.lethal_bleedout_ticks))
	c.cell_size_px = int(d.get("cell_size_px", c.cell_size_px))
	c.speed_blitz_px_per_sec = int(d.get("speed_blitz_px_per_sec", c.speed_blitz_px_per_sec))
	c.speed_normal_px_per_sec = int(d.get("speed_normal_px_per_sec", c.speed_normal_px_per_sec))
	c.speed_cautious_px_per_sec = int(d.get("speed_cautious_px_per_sec", c.speed_cautious_px_per_sec))
	c.operative_fov_rad = float(d.get("operative_fov_rad", c.operative_fov_rad))
	c.breach_blast_radius_cells = int(d.get("breach_blast_radius_cells", c.breach_blast_radius_cells))
	c.breach_damage_wall_threshold = int(d.get("breach_damage_wall_threshold", c.breach_damage_wall_threshold))
	c.gas_max_density = int(d.get("gas_max_density", c.gas_max_density))
	c.gas_spread_interval_ticks = int(d.get("gas_spread_interval_ticks", c.gas_spread_interval_ticks))
	c.gas_decay_per_step = int(d.get("gas_decay_per_step", c.gas_decay_per_step))
	c.throw_min_speed_px = int(d.get("throw_min_speed_px", c.throw_min_speed_px))
	c.throw_max_speed_px = int(d.get("throw_max_speed_px", c.throw_max_speed_px))
	c.breach_hitstop_ticks = int(d.get("breach_hitstop_ticks", c.breach_hitstop_ticks))
	c.flashbang_hitstop_ticks = int(d.get("flashbang_hitstop_ticks", c.flashbang_hitstop_ticks))
	c.max_projectiles = int(d.get("max_projectiles", c.max_projectiles))
	c.max_vfx = int(d.get("max_vfx", c.max_vfx))
	c.lockstep_input_delay_ticks = int(d.get("lockstep_input_delay_ticks", c.lockstep_input_delay_ticks))
	return c


func canonical_sha256() -> String:
	return ReplayManifest.canonical(to_dict()).sha256_text()
