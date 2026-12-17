class_name DungeonBuilder
extends Node3D

const GRID_W := 72
const GRID_H := 72
const CELL_SIZE := 2.6

enum CellType { SOLID, FLOOR, LAVA, STAIRS_N, STAIRS_S, STAIRS_E, STAIRS_W, PILLAR, LOCKED_GATE, SECRET_WALL, DOOR, WINDOW }
enum MatId { STONE_BRICK, FLAGSTONE, MOSS_STONE, OBSIDIAN_RUNE, FORGED_IRON, LAVA, DARK_SLATE, CONCRETE_WALL, FACILITY_FLOOR, STEEL_PANEL, HAZARD_FLOOR, WET_ASPHALT }

const LEVEL_META := {
	-4: {
		"episode": "SURFACE OUTPOST",
		"code": "S0",
		"title": "Perimeter Approach",
		"theme": "facility",
		"exit_mode": "exit_switch",
		"ambient": "facility",
		"has_sky": true,
		"dusk_storm": true,
	},
	-3: {
		"episode": "SURFACE OUTPOST",
		"code": "S1",
		"title": "Outpost Blackspire",
		"theme": "facility",
		"exit_mode": "exit_switch",
		"ambient": "facility",
		"has_sky": true,
	},
	-2: {
		"episode": "SURFACE OUTPOST",
		"code": "S2",
		"title": "Relay Station Delta",
		"theme": "facility",
		"exit_mode": "exit_switch",
		"ambient": "facility",
		"has_sky": true,
	},
	-1: {
		"episode": "SURFACE OUTPOST",
		"code": "S3",
		"title": "Cryo-Research Wing",
		"theme": "facility",
		"exit_mode": "exit_switch",
		"ambient": "facility",
		"has_sky": true,
	},
	0: {
		"episode": "SURFACE OUTPOST",
		"code": "S4",
		"title": "Excavation Power Core",
		"theme": "facility",
		"exit_mode": "exit_switch",
		"ambient": "facility",
		"has_sky": true,
	},
	1: {
		"episode": "THE CRYPTS",
		"code": "L1",
		"title": "The Ashen Crypts",
		"theme": "dungeon",
		"exit_mode": "boss",
		"ambient": "cavern",
		"has_sky": false,
	},
	2: {
		"episode": "THE CRYPTS",
		"code": "L2",
		"title": "The Sunken Catacombs",
		"theme": "dungeon",
		"exit_mode": "boss",
		"ambient": "cavern",
		"has_sky": false,
	},
	3: {
		"episode": "THE CRYPTS",
		"code": "L3",
		"title": "The Obsidian Foundry",
		"theme": "dungeon",
		"exit_mode": "boss",
		"ambient": "cavern",
		"has_sky": false,
	},
	4: {
		"episode": "THE CRYPTS",
		"code": "L4",
		"title": "The Ossuary Spire",
		"theme": "dungeon",
		"exit_mode": "boss",
		"ambient": "cavern",
		"has_sky": false,
	},
	5: {
		"episode": "THE CRYPTS",
		"code": "L5",
		"title": "The Throne of Ash & Iron",
		"theme": "dungeon",
		"exit_mode": "boss",
		"ambient": "cavern",
		"has_sky": false,
	},
}

const LEVEL_TITLES := [
	"The Ashen Crypts",
	"The Sunken Catacombs",
	"The Obsidian Foundry",
	"The Ossuary Spire",
	"The Throne of Ash & Iron",
]

const SURFACE_SECTOR_NAMES := {
	-4: ["Perimeter Roadblock", "Outer Compound Yard", "Generator Yard", "Watchtower Catwalk", "East Guardhouse", "Main Blast Gate", "Entry Airlock"],
	-3: ["Surface Courtyard", "Security Checkpoint", "Research Wing", "Armory Corridor", "Power Substation", "Excavation Airlock", "Excavation Lift Bay"],
	-2: ["Relay Courtyard", "Perimeter Ring", "Comms Array", "Security Bay", "Control Corridor", "Airlock Gate", "Relay Lift Bay"],
	-1: ["Cryo Entry", "Central Holo-Hub", "Containment Lab", "Server Vault", "Specimen Wing", "Quarantine Gate", "Research Lift Bay"],
	0: ["Reactor Approach", "Turbine Hall", "Power Substation", "Control Wing", "Breach Sector", "Excavation Seal", "Deep Descent Lift"],
}

const LEVEL_SECTOR_NAMES := [
	["Entrance Crypt", "Pillared Nave", "Mossy Catacombs", "Lava Chasm", "Bone Ossuary", "Iron Gate Corridor", "Vaulted Pit Fiend Arena"],
	["Sunken Entry", "Flooded Cloister", "Fungal Crypts", "Abyssal Trench", "Ossuary Wing", "Rusted Portcullis", "Catacomb Sanctum"],
	["Smelter Entry", "Crucible Hall", "Slag Vaults", "Lava Bridges", "Blast Gallery", "Forge Gate", "The Molten Foundry"],
	["Spire Vestibule", "Nave of Skulls", "West Transept", "East Transept", "Chasm of Echoes", "Obsidian Gate", "Spire Sanctum"],
	["Ashen Antechamber", "Hall of Fallen Kings", "West Armory", "East Armory", "Gauntlet of Ash", "The Iron Seal", "The Throne of Ash & Iron"],
]

const SECTOR_NAMES := [
	"Entrance Crypt",
	"Pillared Nave",
	"Mossy Catacombs",
	"Lava Chasm",
	"Bone Ossuary",
	"Iron Gate Corridor",
	"Vaulted Pit Fiend Arena",
]

var current_level: int = 1
var active_sector_names: Array = SECTOR_NAMES
var cells: Array = []
var player_start: Vector3 = Vector3.ZERO
var secret_pos: Vector3 = Vector3.ZERO
var gate_pos: Vector3 = Vector3.ZERO
var key_pos: Vector3 = Vector3.ZERO
var boss_pos: Vector3 = Vector3.ZERO
var exit_pos: Vector3 = Vector3.ZERO
var emergency_case_pos: Vector3 = Vector3.ZERO
var power_switch_pos: Vector3 = Vector3.ZERO
var power_restored: bool = true
var exit_activated: bool = false
var _power_beacon_light: OmniLight3D = null
var _gate_beacon_light: OmniLight3D = null
var _power_switch_node: Node3D = null
var _exit_switch_node: Node3D = null
var _exit_beacon_light: OmniLight3D = null
var _sign_fonts: Dictionary = {}
var _sign_plate_mats: Dictionary = {}
var _power_floodlights: Array = []
var _powered_door_cells: Dictionary = {}
var sleeper_corpse_candidates: Array[Dictionary] = []

var enemy_spawns: Array = []
var pickup_spawns: Array = []
var weapon_spawns: Array = []
var urn_spawns: Array = []
var trap_spawns: Array = []
var water_zones: Array = []
var furnace_vents: Array = []
var jump_pads: Array = []
var lava_ramps: Dictionary = {}
var boss_info: Dictionary = {}
var _level_braziers: Array = []
var _level_fills: Array = []
var _level_lava_lights: Array = []

var custom_map_mode: bool = false
var custom_theme: String = "dungeon"
var custom_title: String = ""
var custom_exit_mode: String = "exit_switch"
var custom_lights: Array = []
var custom_props: Array = []
var custom_doors: Array = []
var crucible_switches: Array = []
var crucible_powerup_spawns: Array = []
var _open_door_cells: Dictionary = {}
var _reach_cache_key: String = ""
var _reach_cache_cells: Dictionary = {}

var gate_open: bool = false
var secret_open: bool = false
var _gate_node: Node3D
var _gate_col: StaticBody3D
var _secret_node: Node3D
var _secret_col: StaticBody3D
var _secret_drop_h: float = 4.2
var _secret_rune_mats: Array[StandardMaterial3D] = []
var _secret_rune_light: OmniLight3D = null
var _secret_reveal_val: float = 0.0
var lore_terminals: Array[Dictionary] = []
var _flicker_lights: Array[Dictionary] = []

var _materials: Dictionary = {}
var _models: Dictionary = {}
var _skel_scene: PackedScene = null
var _bip01_skel_scene: PackedScene = null
var _bip01_bone_mat: ShaderMaterial = null
var _skel_bone_meshes: Dictionary = {}
var _skel_pbr_mats: Dictionary = {}
var _skel_sword_scene: PackedScene = null
var _skel_shield_scene: PackedScene = null
var _torch_count: int = 0
var _prop_count: int = 0
var _env_decal_count: int = 0
var _dread_prop_count: int = 0
var _facility_aging_applied: bool = false
var _dungeon_aging_applied: bool = false


func _idx(x: int, z: int) -> int:
	return z * GRID_W + x


func _in_bounds(x: int, z: int) -> bool:
	return x >= 0 and x < GRID_W and z >= 0 and z < GRID_H


func cell_center(gx: int, gz: int) -> Vector3:
	var fy := 0.0
	if _in_bounds(gx, gz):
		fy = cells[_idx(gx, gz)].floor_h
	return Vector3((gx + 0.5) * CELL_SIZE, fy, (gz + 0.5) * CELL_SIZE)


func get_sector_id_at(pos: Vector3) -> int:
	var gx := int(floor(pos.x / CELL_SIZE))
	var gz := int(floor(pos.z / CELL_SIZE))
	if not _in_bounds(gx, gz):
		return 0
	return int(cells[_idx(gx, gz)].sector_id)


static func get_level_meta(lvl: int) -> Dictionary:
	return LEVEL_META.get(lvl, LEVEL_META[1])


static func is_level_facility(lvl: int) -> bool:
	return String(get_level_meta(lvl).get("theme", "dungeon")) == "facility"


static func get_level_title_for(lvl: int) -> String:
	return String(get_level_meta(lvl).get("title", "The Ashen Crypts"))


func is_facility_theme() -> bool:
	if custom_map_mode:
		return custom_theme == "facility"
	return is_level_facility(current_level)


func is_exit_switch_level() -> bool:
	if custom_map_mode:
		return custom_exit_mode == "exit_switch" or (boss_info.is_empty() and exit_pos != Vector3.ZERO)
	return String(get_level_meta(current_level).get("exit_mode", "boss")) == "exit_switch"


func get_level_title() -> String:
	if custom_map_mode and not custom_title.is_empty():
		return custom_title
	return get_level_title_for(current_level)


func get_sector_name_at(pos: Vector3) -> String:
	var sid := get_sector_id_at(pos)
	if sid >= 0 and sid < active_sector_names.size():
		return String(active_sector_names[sid])
	return "Crypts"


func is_walkable_cell(gx: int, gz: int, allow_lava: bool = false) -> bool:
	if not _in_bounds(gx, gz):
		return false
	var t: int = cells[_idx(gx, gz)].type
	if t == CellType.SOLID or t == CellType.PILLAR or t == CellType.WINDOW:
		return false
	if t == CellType.DOOR and not _open_door_cells.has(_idx(gx, gz)):
		return false
	if t == CellType.LOCKED_GATE and not gate_open:
		return false
	if t == CellType.SECRET_WALL and not secret_open:
		return false
	if t == CellType.LAVA and not allow_lava:
		return false
	return true


func is_walkable_world(pos: Vector3, allow_lava: bool = false) -> bool:
	var gx := int(floor(pos.x / CELL_SIZE))
	var gz := int(floor(pos.z / CELL_SIZE))
	return is_walkable_cell(gx, gz, allow_lava)


func is_solid_void_at(pos: Vector3) -> bool:
	var gx := int(floor(pos.x / CELL_SIZE))
	var gz := int(floor(pos.z / CELL_SIZE))
	if not _in_bounds(gx, gz):
		return true
	return cells[_idx(gx, gz)].type == CellType.SOLID


func is_pos_reachable_open(from_pos: Vector3, to_pos: Vector3, max_steps: int = 24) -> bool:
	# Bounded grid BFS over currently open cells: guarantees enemies behind closed doors/gates/secrets never wake prematurely
	var sx := clampi(int(floor(from_pos.x / CELL_SIZE)), 0, GRID_W - 1)
	var sz := clampi(int(floor(from_pos.z / CELL_SIZE)), 0, GRID_H - 1)
	var tx := clampi(int(floor(to_pos.x / CELL_SIZE)), 0, GRID_W - 1)
	var tz := clampi(int(floor(to_pos.z / CELL_SIZE)), 0, GRID_H - 1)
	var key := "%d:%d:%d:%s:%s:%d" % [sx, sz, _open_door_cells.size(), str(gate_open), str(secret_open), max_steps]
	if key != _reach_cache_key:
		_reach_cache_key = key
		_reach_cache_cells.clear()
		var start_idx := _idx(sx, sz)
		_reach_cache_cells[start_idx] = 0
		var queue: Array[Vector3i] = [Vector3i(sx, sz, 0)]
		var head := 0
		while head < queue.size():
			var cur := queue[head]
			head += 1
			if cur.z >= max_steps:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var dv: Vector2i = d
				var nx: int = cur.x + dv.x
				var nz: int = cur.y + dv.y
				if not _in_bounds(nx, nz):
					continue
				var nidx := _idx(nx, nz)
				if _reach_cache_cells.has(nidx):
					continue
				if is_walkable_cell(nx, nz, true):
					_reach_cache_cells[nidx] = cur.z + 1
					queue.append(Vector3i(nx, nz, cur.z + 1))
	return _reach_cache_cells.has(_idx(tx, tz))


func is_lava_at(pos: Vector3) -> bool:
	var gx := int(floor(pos.x / CELL_SIZE))
	var gz := int(floor(pos.z / CELL_SIZE))
	if not _in_bounds(gx, gz):
		return false
	var idx := _idx(gx, gz)
	if lava_ramps.has(idx):
		return false
	var c: Dictionary = cells[idx]
	return c.type == CellType.LAVA and pos.y <= c.floor_h + 0.65


func is_water_at(pos: Vector3) -> bool:
	var gx := int(floor(pos.x / CELL_SIZE))
	var gz := int(floor(pos.z / CELL_SIZE))
	for wz in water_zones:
		if gx >= int(wz[0]) and gx <= int(wz[2]) and gz >= int(wz[1]) and gz <= int(wz[3]) and pos.y <= float(wz[4]) + 0.55:
			return true
	return false


func get_water_zone_at(pos: Vector3) -> Array:
	var gx := int(floor(pos.x / CELL_SIZE))
	var gz := int(floor(pos.z / CELL_SIZE))
	for wz in water_zones:
		if gx >= int(wz[0]) and gx <= int(wz[2]) and gz >= int(wz[1]) and gz <= int(wz[3]) and pos.y <= float(wz[4]) + 1.2:
			return wz
	return []


func get_surface_type_at(pos: Vector3) -> String:
	if is_water_at(pos):
		return "water"
	if is_facility_theme():
		var gx := int(floor(pos.x / CELL_SIZE))
		var gz := int(floor(pos.z / CELL_SIZE))
		if _in_bounds(gx, gz):
			var c: Dictionary = cells[_idx(gx, gz)]
			var fm := int(c.get("floor_mat", MatId.FACILITY_FLOOR))
			if float(c.get("floor_h", 0.0)) >= 0.65 or fm == MatId.STEEL_PANEL or fm == MatId.HAZARD_FLOOR:
				return "steel"
		return "concrete"
	return "stone"


func get_floor_height_at(pos: Vector3) -> float:
	var gx := int(floor(pos.x / CELL_SIZE))
	var gz := int(floor(pos.z / CELL_SIZE))
	if not _in_bounds(gx, gz):
		return 0.0
	return float(cells[_idx(gx, gz)].floor_h)


func is_open_sky_at(pos: Vector3) -> bool:
	var gx := int(floor(pos.x / CELL_SIZE))
	var gz := int(floor(pos.z / CELL_SIZE))
	if not _in_bounds(gx, gz):
		return false
	return bool(cells[_idx(gx, gz)].get("open_sky", false))


func _attach_veil_runes(sec_mesh: MeshInstance3D) -> void:
	# Diegetic Occult Veil Lantern runes: invisible until the player shines their [F] Lantern nearby!
	_secret_rune_mats.clear()
	_secret_reveal_val = 0.0
	var sigil_set := DecalLibrary.get_set(DecalLibrary.Kind.SECRET_HINT)
	var half := CELL_SIZE * 0.5 + 0.025
	var faces := [
		[Vector3(0, 0, half), Vector3(0, 0, 0)],
		[Vector3(0, 0, -half), Vector3(0, PI, 0)],
		[Vector3(half, 0, 0), Vector3(0, PI * 0.5, 0)],
		[Vector3(-half, 0, 0), Vector3(0, -PI * 0.5, 0)],
	]
	var quad := QuadMesh.new()
	quad.size = Vector2(2.15, 2.15)
	for f in faces:
		var rm := MeshInstance3D.new()
		rm.mesh = quad
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		if sigil_set.albedo:
			mat.albedo_texture = sigil_set.albedo
		mat.albedo_color = Color(0.68, 0.52, 1.0, 0.0)
		mat.emission_enabled = true
		mat.emission = Color(0.62, 0.42, 1.0)
		mat.emission_energy_multiplier = 0.0
		rm.material_override = mat
		rm.position = f[0]
		rm.rotation = f[1]
		rm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sec_mesh.add_child(rm)
		_secret_rune_mats.append(mat)
	var rl := OmniLight3D.new()
	rl.light_color = Color(0.68, 0.45, 1.0)
	rl.light_energy = 0.0
	rl.omni_range = 6.5
	rl.shadow_enabled = false
	sec_mesh.add_child(rl)
	_secret_rune_light = rl


func update_veil_lantern(player_pos: Vector3, lantern_on: bool, delta: float) -> float:
	if secret_open or secret_pos == Vector3.ZERO or _secret_rune_mats.is_empty():
		return 0.0
	var dist := player_pos.distance_to(secret_pos)
	var target := 0.0
	if lantern_on and dist < 14.0:
		target = clampf(1.0 - (dist - 3.5) / 10.5, 0.15, 1.0)
	_secret_reveal_val = lerpf(_secret_reveal_val, target, clampf(delta * 4.5, 0.0, 1.0))
	var pulse := 0.85 + 0.15 * sin(float(Time.get_ticks_msec()) * 0.006)
	for mat in _secret_rune_mats:
		mat.albedo_color.a = _secret_reveal_val * 0.92
		mat.emission_energy_multiplier = _secret_reveal_val * 3.8 * pulse
	if _secret_rune_light and is_instance_valid(_secret_rune_light):
		_secret_rune_light.light_energy = _secret_reveal_val * 2.4 * pulse
	return _secret_reveal_val


func get_interact_prompt(pos: Vector3, forward: Vector3, has_key: bool = false) -> String:
	# Contextual HUD prompt when the player is within interact range & roughly facing an interactable
	var f2 := Vector2(forward.x, forward.z).normalized() if Vector2(forward.x, forward.z).length_squared() > 0.001 else Vector2(0.0, -1.0)
	var is_facing := func(target: Vector3, max_d: float) -> bool:
		var d := pos.distance_to(target)
		if d > max_d:
			return false
		if d < 1.35:
			return true
		var to_t := Vector2(target.x - pos.x, target.z - pos.z).normalized()
		return f2.dot(to_t) > 0.25

	if not power_restored and power_switch_pos != Vector3.ZERO and is_facing.call(power_switch_pos, 4.0):
		return "[E] RESTORE AUXILIARY POWER"
	for sw in crucible_switches:
		if not bool(sw.activated) and is_facing.call(sw.pos, 3.8):
			return "[E] FLIP %s" % String(sw.label)
	for d in custom_doors:
		if not bool(d.is_open) and is_facing.call(d.pos, 3.6):
			var lock_sw := String(d.get("locked_by_switch", ""))
			if not lock_sw.is_empty():
				return "[SEALED] %s" % String(d.get("locked_hint", "FIND OVERRIDE SWITCH"))
			if bool(d.get("requires_power", false)) and not power_restored:
				return "[UNPOWERED] RESTORE GENERATOR BREAKER IN WEST YARD"
			return "[E] OPEN BLAST DOOR" if is_facility_theme() else "[E] OPEN IRON DOOR"
	if is_exit_switch_level() and not exit_activated and exit_pos != Vector3.ZERO and is_facing.call(exit_pos, 4.2):
		if current_level == -4:
			return "[E] ENTER OUTPOST BLACKSPIRE"
		return "[E] ACTIVATE DESCENT LIFT" if is_facility_theme() else "[E] ACTIVATE EXIT SWITCH"
	if not gate_open and gate_pos != Vector3.ZERO and is_facing.call(gate_pos, 4.5):
		if not power_restored:
			return "[UNPOWERED] RESTORE GENERATOR BREAKER FIRST"
		if not has_key:
			if current_level == -4:
				return "[LOCKED] REQUIRES PERIMETER KEYCARD"
			return "[LOCKED] REQUIRES SECURITY KEYCARD" if is_facility_theme() else "[LOCKED] REQUIRES IRON KEY"
		return "[E] OPEN EXCAVATION AIRLOCK" if is_facility_theme() else "[E] RAISE IRON PORTCULLIS"
	if not secret_open and secret_pos != Vector3.ZERO and is_facing.call(secret_pos, 3.6):
		return "[E] INSPECT MAINTENANCE PANEL" if is_facility_theme() else "[E] PRESS HIDDEN STONE"
	for term in lore_terminals:
		if is_facing.call(term.pos, 3.6):
			return "[E] READ %s" % String(term.label)
	return ""


func _carve_rect(x0: int, z0: int, x1: int, z1: int, floor_h: float, ceil_h: float,
		sector_id: int, wall_mat: int, floor_mat: int, ceil_mat: int, ctype: int = CellType.FLOOR,
		open_sky: bool = false) -> void:
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			if not _in_bounds(x, z):
				continue
			cells[_idx(x, z)] = {
				"type": ctype,
				"floor_h": floor_h,
				"ceil_h": ceil_h,
				"sector_id": sector_id,
				"wall_mat": wall_mat,
				"floor_mat": floor_mat,
				"ceil_mat": ceil_mat,
				"open_sky": open_sky,
			}


func _load_tex(path: String) -> Texture2D:
	return load(path) as Texture2D


func _make_triplanar_mat(folder: String, uv_scale: float, tint: Color = Color.WHITE,
		normal_str: float = 1.15, metallic: float = 0.0, rough_scale: float = 1.0,
		has_emissive: bool = false, em_energy: float = 2.6) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/triplanar_pbr.gdshader")
	var base := "res://assets/textures/" + folder + "/"
	mat.set_shader_parameter("albedo_tex", _load_tex(base + "albedo.png"))
	mat.set_shader_parameter("normal_tex", _load_tex(base + "normal.png"))
	mat.set_shader_parameter("roughness_tex", _load_tex(base + "roughness.png"))
	mat.set_shader_parameter("ao_tex", _load_tex(base + "ao.png"))
	mat.set_shader_parameter("macro_noise_tex", FacilityMaterials.get_macro_noise_tex())
	mat.set_shader_parameter("pom_depth", 0.028 if folder in ["stone_brick", "flagstone", "moss_stone"] else 0.018)
	mat.set_shader_parameter("uv_scale", uv_scale)
	mat.set_shader_parameter("albedo_tint", tint)
	mat.set_shader_parameter("normal_strength", normal_str)
	mat.set_shader_parameter("metallic_val", metallic)
	mat.set_shader_parameter("roughness_scale", rough_scale)
	mat.set_shader_parameter("use_emissive", has_emissive)
	if has_emissive:
		mat.set_shader_parameter("emissive_tex", _load_tex(base + "emissive.png"))
		mat.set_shader_parameter("emissive_energy", em_energy)
	return mat


func _apply_crypt_patina(mat: ShaderMaterial, boost: float, weather: float, streak: float,
		patina: Color, grime_h: float, grime_s: float, soot: float, damp: float) -> ShaderMaterial:
	mat.set_shader_parameter("albedo_boost", boost)
	mat.set_shader_parameter("weathering_strength", weather)
	mat.set_shader_parameter("streak_strength", streak)
	mat.set_shader_parameter("patina_color", patina)
	mat.set_shader_parameter("floor_grime_height", grime_h)
	mat.set_shader_parameter("floor_grime_strength", grime_s)
	mat.set_shader_parameter("ceiling_soot_strength", soot)
	mat.set_shader_parameter("damp_sheen_strength", damp)
	return mat


func _init_materials_and_models() -> void:
	# Biome-aware crypt patina color (damp moss/ash in crypts/catacombs, scorched rust/soot in foundry/throne)
	var stone_pat := Color(0.14, 0.26, 0.16) if current_level == 2 else (
		Color(0.28, 0.14, 0.09) if (current_level == 3 or current_level == 5) else Color(0.20, 0.22, 0.15)
	)
	var is_damp_crypt := (current_level == 2)
	_materials[MatId.STONE_BRICK] = _apply_crypt_patina(
		_make_triplanar_mat("crypt_stone_brick", 0.24, Color(0.92, 0.90, 0.88), 1.55, 0.0, 1.02),
		1.14, 0.88, 0.85, stone_pat, 2.15, 0.65, 0.68, 0.64
	)
	_materials[MatId.FLAGSTONE] = _apply_crypt_patina(
		_make_triplanar_mat("wet_rocks" if is_damp_crypt else "flagstone", 0.26, Color(0.88, 0.88, 0.86), 1.52, 0.0, 0.88 if is_damp_crypt else 0.98),
		1.14, 0.88, 0.0, Color(0.16, 0.20, 0.16) if is_damp_crypt else Color(0.19, 0.17, 0.13), 1.65, 0.56, 0.0, 0.86 if is_damp_crypt else 0.74
	)
	_materials[MatId.MOSS_STONE] = _apply_crypt_patina(
		_make_triplanar_mat("wet_cobblestone" if is_damp_crypt else "moss_stone", 0.26, Color(0.88, 0.92, 0.86), 1.58, 0.0, 0.88 if is_damp_crypt else 1.04),
		1.12, 0.92, 0.82, Color(0.12, 0.26, 0.11), 2.25, 0.70, 0.60, 0.86 if is_damp_crypt else 0.72
	)
	var obs_tint := Color(0.94, 0.72, 0.68) if current_level == 5 else Color(0.84, 0.82, 0.92)
	var obs_em := 2.4 if current_level == 5 else (1.9 if current_level >= 3 else 1.7)
	_materials[MatId.OBSIDIAN_RUNE] = _apply_crypt_patina(
		_make_triplanar_mat("obsidian_rune", 0.24, obs_tint, 1.45, 0.15, 0.90, true, obs_em),
		1.18, 0.72, 0.64, Color(0.22, 0.12, 0.10), 1.85, 0.60, 0.62, 0.48
	)
	_materials[MatId.FORGED_IRON] = _apply_crypt_patina(
		_make_triplanar_mat("forged_iron", 0.55, Color(0.88, 0.86, 0.90), 1.25, 0.62, 0.88),
		1.14, 0.84, 0.76, Color(0.36, 0.16, 0.07), 1.75, 0.62, 0.52, 0.34
	)
	_materials[MatId.DARK_SLATE] = _apply_crypt_patina(
		_make_triplanar_mat("crypt_stone_brick", 0.20, Color(0.48, 0.48, 0.52), 1.40, 0.0, 1.10),
		1.14, 0.84, 0.72, Color(0.15, 0.15, 0.13), 1.95, 0.64, 0.74, 0.54
	)

	var lava_mat := ShaderMaterial.new()
	lava_mat.shader = load("res://assets/shaders/lava_flow.gdshader")
	lava_mat.set_shader_parameter("albedo_tex", _load_tex("res://assets/textures/magma_lava/albedo.png"))
	lava_mat.set_shader_parameter("normal_tex", _load_tex("res://assets/textures/magma_lava/normal.png"))
	lava_mat.set_shader_parameter("emissive_tex", _load_tex("res://assets/textures/magma_lava/emissive.png"))
	lava_mat.set_shader_parameter("lava_noise_tex", FacilityMaterials.get_lava_noise_tex())
	lava_mat.set_shader_parameter("emissive_energy", 4.2 if current_level == 5 else 3.6)
	_materials[MatId.LAVA] = lava_mat
	_materials[MatId.CONCRETE_WALL] = _apply_crypt_patina(
		_make_triplanar_mat("facility_concrete", 0.28, Color(0.90, 0.90, 0.89), 1.35, 0.02, 0.98),
		1.06, 0.58, 0.62, Color(0.30, 0.26, 0.20), 1.55, 0.42, 0.32, 0.35
	)
	_materials[MatId.FACILITY_FLOOR] = _apply_crypt_patina(
		_make_triplanar_mat("facility_tile", 0.34, Color(0.88, 0.90, 0.92), 1.25, 0.05, 0.94),
		1.04, 0.46, 0.0, Color(0.22, 0.21, 0.18), 1.45, 0.36, 0.0, 0.42
	)
	_materials[MatId.STEEL_PANEL]    = FacilityMaterials.get_material("steel_panel")
	_materials[MatId.HAZARD_FLOOR]   = FacilityMaterials.get_material("hazard_floor")
	_materials[MatId.WET_ASPHALT] = _apply_crypt_patina(
		_make_triplanar_mat("wet_asphalt", 0.28, Color(0.86, 0.88, 0.92), 1.40, 0.04, 0.82),
		1.05, 0.44, 0.0, Color(0.16, 0.18, 0.20), 1.35, 0.30, 0.0, 0.72
	)

	for mname in [
		"gothic_pillar", "vault_arch", "wall_sconce", "standing_brazier",
		"iron_portcullis", "hanging_chain", "stone_sarcophagus", "bone_cluster",
		"hanging_cage", "fallen_challenger", "ritual_altar", "skull_pile_brazier",
		"facility_console", "supply_crate", "server_rack", "fluorescent_fixture", "emergency_case",
		"wall_monitor_bank", "holo_table", "cryo_containment_pod", "lab_workstation", "power_generator", "comm_terminal",
		"industrial_switch", "concrete_barrier", "crypt_chest", "dungeon_candle", "bulkhead_lamp", "hanging_lamp",
	]:
		_models[mname] = load("res://assets/models/" + mname + ".glb") as PackedScene
	for fname: String in [
		"factory_roof_truss", "factory_pipe_boiler", "factory_pipe_arch",
		"factory_pipe_column", "factory_pipe_manifold", "factory_pipe_wall",
		"factory_tank", "factory_crates",
	]:
		var fpath: String = "res://assets/models/old_factory/" + fname + ".glb"
		if ResourceLoader.exists(fpath):
			_models[fname] = load(fpath) as PackedScene


func _apply_mat_recursive(node: Node, mat: Material, skip_name_substr: String = "") -> void:
	if node is MeshInstance3D:
		if skip_name_substr.is_empty() or not node.name.contains(skip_name_substr):
			node.material_override = mat
	for c in node.get_children():
		_apply_mat_recursive(c, mat, skip_name_substr)


func _set_gi_static_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		node.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	for c in node.get_children():
		_set_gi_static_recursive(c)


func _ensure_realistic_bone_cache() -> void:
	if not _skel_bone_meshes.is_empty():
		return
	if _skel_scene == null and ResourceLoader.exists("res://assets/models/enemies/skeleton_warrior.glb"):
		_skel_scene = load("res://assets/models/enemies/skeleton_warrior.glb") as PackedScene
	if _bip01_skel_scene == null and ResourceLoader.exists("res://models/skeleton-animated/source/Skeleton animated.fbx"):
		_bip01_skel_scene = load("res://models/skeleton-animated/source/Skeleton animated.fbx") as PackedScene
	if _skel_sword_scene == null and ResourceLoader.exists("res://assets/models/weapons/skeleton_rusty_sword.glb"):
		_skel_sword_scene = load("res://assets/models/weapons/skeleton_rusty_sword.glb") as PackedScene
	if _skel_shield_scene == null and ResourceLoader.exists("res://assets/models/weapons/skeleton_viking_shield.glb"):
		_skel_shield_scene = load("res://assets/models/weapons/skeleton_viking_shield.glb") as PackedScene

	var sh := load("res://assets/shaders/enemy_pbr.gdshader") as Shader
	if sh:
		var make_mat := func(folder: String, tint: Color, uv_s: float, nrm_s: float, met: float, rgh_s: float, rim_col: Color) -> ShaderMaterial:
			var sm := ShaderMaterial.new()
			sm.shader = sh
			var base := "res://assets/textures/enemies/" + folder + "/"
			sm.set_shader_parameter("albedo_tex", load(base + "albedo.png") as Texture2D)
			sm.set_shader_parameter("normal_tex", load(base + "normal.png") as Texture2D)
			sm.set_shader_parameter("roughness_tex", load(base + "roughness.png") as Texture2D)
			sm.set_shader_parameter("ao_tex", load(base + "ao.png") as Texture2D)
			sm.set_shader_parameter("tint", tint)
			sm.set_shader_parameter("uv_scale", uv_s)
			sm.set_shader_parameter("normal_strength", nrm_s)
			sm.set_shader_parameter("metallic_val", met)
			sm.set_shader_parameter("roughness_scale", rgh_s)
			sm.set_shader_parameter("rim_color", rim_col)
			sm.set_shader_parameter("rim_strength", 0.06)
			sm.set_shader_parameter("vertex_ao_strength", 1.0)
			return sm
		var bone_m: ShaderMaterial = make_mat.call("aged_bone", Color(0.80, 0.74, 0.64), 3.0, 1.75, 0.0, 1.08, Color(0.28, 0.24, 0.20))
		bone_m.set_shader_parameter("cavity_color", Color(0.032, 0.022, 0.015))
		bone_m.set_shader_parameter("grime_color", Color(0.062, 0.050, 0.036))
		bone_m.set_shader_parameter("ridge_highlight", 0.26)
		bone_m.set_shader_parameter("mottle_strength", 0.74)
		_skel_pbr_mats["Bone"] = bone_m
		_skel_pbr_mats["SpikesBone"] = bone_m
		var cav_m: ShaderMaterial = make_mat.call("aged_bone", Color(0.010, 0.008, 0.007), 1.0, 0.15, 0.0, 1.6, Color(0.0, 0.0, 0.0))
		cav_m.set_shader_parameter("rim_strength", 0.0)
		_skel_pbr_mats["DarkCavity"] = cav_m
		var iron_m: ShaderMaterial = make_mat.call("tarnished_iron", Color(0.52, 0.45, 0.40), 3.0, 1.65, 0.80, 1.10, Color(0.30, 0.26, 0.24))
		iron_m.set_shader_parameter("cavity_color", Color(0.14, 0.052, 0.022))
		iron_m.set_shader_parameter("grime_color", Color(0.06, 0.042, 0.028))
		iron_m.set_shader_parameter("ridge_highlight", 0.34)
		iron_m.set_shader_parameter("mottle_strength", 0.48)
		_skel_pbr_mats["DarkIron"] = iron_m
		_skel_pbr_mats["ShackleIron"] = iron_m
		var cloth_m: ShaderMaterial = make_mat.call("tattered_cloth", Color(0.56, 0.22, 0.18), 3.8, 1.55, 0.0, 1.22, Color(0.20, 0.10, 0.08))
		_skel_pbr_mats["TatteredCloth"] = cloth_m

		# 2K UV PBR material matching live SKELETON_WARRIOR (Skeleton animated.fbx) so fallen/sleeper
		# skeletons look identical before and after waking up
		var bip_base := "res://models/skeleton-animated/textures/"
		if ResourceLoader.exists(bip_base + "Skeleton_Body_BaseColor.png"):
			var bsm := ShaderMaterial.new()
			bsm.shader = sh
			bsm.set_shader_parameter("use_uv_maps", true)
			bsm.set_shader_parameter("albedo_tex", load(bip_base + "Skeleton_Body_BaseColor.png") as Texture2D)
			bsm.set_shader_parameter("normal_tex", load(bip_base + "Skeleton_Body_Normal.png") as Texture2D)
			bsm.set_shader_parameter("roughness_tex", load(bip_base + "Skeleton_Body_Roughness.png") as Texture2D)
			bsm.set_shader_parameter("ao_tex", load(bip_base + "Skeleton_Body_AO.png") as Texture2D)
			bsm.set_shader_parameter("tint", Color(0.92, 0.88, 0.82))
			bsm.set_shader_parameter("rim_color", Color(0.32, 0.30, 0.28))
			bsm.set_shader_parameter("normal_strength", 1.45)
			bsm.set_shader_parameter("metallic_val", 0.0)
			bsm.set_shader_parameter("roughness_scale", 1.05)
			bsm.set_shader_parameter("rim_strength", 0.06)
			bsm.set_shader_parameter("mottle_strength", 0.25)
			_bip01_bone_mat = bsm

	if _skel_scene != null:
		var tmp := _skel_scene.instantiate()
		for part_name in ["Ribcage", "Skull", "SkullCavity", "JawMesh", "ArmR_Bone", "ForearmR_Bone", "LegL_Femur", "KneeL_Shin"]:
			var found := tmp.find_child(part_name, true, false)
			if found is MeshInstance3D and found.mesh != null:
				_skel_bone_meshes[part_name] = found.mesh
		tmp.free()


func _apply_realistic_skel_mats(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var orig: Material = node.mesh.surface_get_material(0)
		var mname: String = orig.resource_name if orig else ""
		var sm: Material = _skel_pbr_mats.get(mname, _skel_pbr_mats.get("Bone", null))
		if sm != null:
			node.material_override = sm
	for c in node.get_children():
		_apply_realistic_skel_mats(c)


func _spawn_realistic_bone_cluster(pos: Vector3, rot_y: float, scl: Vector3) -> Node3D:
	_ensure_realistic_bone_cache()
	if _skel_bone_meshes.is_empty():
		return null
	var root := Node3D.new()
	root.name = "RealisticBoneCluster"
	root.position = pos
	root.rotation.y = rot_y
	root.scale = scl
	var bone_mat: Material = _skel_pbr_mats.get("Bone", null)
	var cav_mat: Material = _skel_pbr_mats.get("DarkCavity", null)

	var rng := RandomNumberGenerator.new()
	rng.seed = int(abs(pos.x * 73.0 + pos.z * 197.0 + rot_y * 31.0)) + 1337
	var variant := rng.randi() % 3

	var add_bone := func(mkey: String, p: Vector3, r: Vector3, s: float = 1.0, mat: Material = bone_mat) -> void:
		var m: Mesh = _skel_bone_meshes.get(mkey, null)
		if m == null:
			return
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.position = p
		mi.rotation = r
		mi.scale = Vector3.ONE * s
		if mat != null:
			mi.material_override = mat
		mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
		root.add_child(mi)

	# Detailed sculpted skull + dark inner cavity tilted naturally on the floor
	var skull_p := Vector3(rng.randf_range(-0.22, 0.22), 0.065, rng.randf_range(-0.18, 0.18))
	var skull_r := Vector3(rng.randf_range(-0.42, 0.38), rng.randf_range(-PI, PI), rng.randf_range(-0.48, 0.48))
	var skull_s := rng.randf_range(0.95, 1.12)
	add_bone.call("Skull", skull_p, skull_r, skull_s, bone_mat)
	add_bone.call("SkullCavity", skull_p, skull_r, skull_s, cav_mat)
	# Detached mandible resting nearby
	add_bone.call("JawMesh", skull_p + Vector3(rng.randf_range(-0.22, 0.22), -0.02, rng.randf_range(-0.22, 0.22)),
		Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(-PI, PI), rng.randf_range(-0.3, 0.3)), skull_s, bone_mat)

	# Partially collapsed ribcage on 2 of 3 variants
	if variant != 2:
		var rib_p := Vector3(rng.randf_range(-0.26, 0.26), 0.13, rng.randf_range(-0.24, 0.24))
		var rib_r := Vector3(PI * 0.5 + rng.randf_range(-0.18, 0.18), rng.randf_range(-PI, PI), rng.randf_range(-0.45, 0.45))
		add_bone.call("Ribcage", rib_p, rib_r, rng.randf_range(0.86, 1.02), bone_mat)

	# 4-5 scattered femurs, shins, and arm bones resting flat on the floor
	var limb_keys := ["LegL_Femur", "KneeL_Shin", "ArmR_Bone", "ForearmR_Bone", "LegL_Femur"]
	var limb_count := 4 if variant != 2 else 5
	for i in limb_count:
		var lk: String = limb_keys[i % limb_keys.size()]
		var ang := (float(i) / float(limb_count)) * TAU + rng.randf_range(-0.45, 0.45)
		var dist := rng.randf_range(0.18, 0.46)
		var lp := Vector3(cos(ang) * dist, 0.038 + float(i % 2) * 0.012, sin(ang) * dist)
		var lr := Vector3(PI * 0.5 + rng.randf_range(-0.08, 0.08), rng.randf_range(-PI, PI), rng.randf_range(-0.12, 0.12))
		if lk == "ForearmR_Bone":
			lr.x = rng.randf_range(-0.12, 0.12)
		add_bone.call(lk, lp, lr, rng.randf_range(0.88, 1.08), bone_mat)

	add_child(root)
	_prop_count += 1
	return root


func _apply_mat_override_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for c in node.get_children():
		_apply_mat_override_recursive(c, mat)


func _find_node_by_type(node: Node, cls: String) -> Node:
	if node.get_class() == cls:
		return node
	for c in node.get_children():
		var found := _find_node_by_type(c, cls)
		if found != null:
			return found
	return null


func _pose_bip01_bone(skel3d: Skeleton3D, bname: String, euler_deg: Vector3) -> void:
	var idx := skel3d.find_bone(bname)
	if idx < 0:
		return
	var rest_q := skel3d.get_bone_rest(idx).basis.orthonormalized().get_rotation_quaternion()
	var dq := Quaternion.from_euler(Vector3(deg_to_rad(euler_deg.x), deg_to_rad(euler_deg.y), deg_to_rad(euler_deg.z)))
	skel3d.set_bone_pose_rotation(idx, (rest_q * dq).normalized())


func _spawn_realistic_fallen_skeleton(pos: Vector3, rot_y: float, scl: Vector3) -> Node3D:
	_ensure_realistic_bone_cache()
	if _bip01_skel_scene == null and _skel_scene == null:
		return null
	var root := Node3D.new()
	root.name = "RealisticFallenSkeleton"
	root.position = pos
	root.rotation.y = rot_y
	root.scale = scl

	var rng := RandomNumberGenerator.new()
	rng.seed = int(abs(pos.x * 53.0 + pos.z * 131.0)) + 42
	var pose_id := rng.randi() % 3

	if _bip01_skel_scene != null:
		# Use the exact same Bip01 anatomical skeleton model & 2K PBR bone material as live SKELETON_WARRIOR
		# so decoys and waking ambushers match seamlessly with zero model swap pop!
		var skel := _bip01_skel_scene.instantiate() as Node3D
		var ap := _find_node_by_type(skel, "AnimationPlayer") as AnimationPlayer
		if ap != null:
			ap.stop()
		if _bip01_bone_mat != null:
			_apply_mat_override_recursive(skel, _bip01_bone_mat)

		var skel3d := _find_node_by_type(skel, "Skeleton3D") as Skeleton3D
		if pose_id == 0:
			# Sprawled on back, head lolled to one side, limbs relaxed
			skel.position = Vector3(0.0, 0.14, 0.0)
			skel.rotation = Vector3(-PI * 0.5, PI, 0.08)
			if skel3d != null:
				_pose_bip01_bone(skel3d, "Bip01_Head1", Vector3(14.0, 26.0, 12.0))
				_pose_bip01_bone(skel3d, "Bip01_L_UpperArm", Vector3(12.0, -18.0, 42.0))
				_pose_bip01_bone(skel3d, "Bip01_L_Forearm", Vector3(0.0, 24.0, 12.0))
				_pose_bip01_bone(skel3d, "Bip01_R_UpperArm", Vector3(-14.0, 20.0, -48.0))
				_pose_bip01_bone(skel3d, "Bip01_R_Forearm", Vector3(0.0, -28.0, -10.0))
				_pose_bip01_bone(skel3d, "Bip01_L_Thigh", Vector3(8.0, 10.0, 12.0))
				_pose_bip01_bone(skel3d, "Bip01_L_Calf", Vector3(0.0, 0.0, -18.0))
				_pose_bip01_bone(skel3d, "Bip01_R_Thigh", Vector3(6.0, -8.0, -10.0))
				_pose_bip01_bone(skel3d, "Bip01_R_Calf", Vector3(0.0, 0.0, -10.0))
		elif pose_id == 1:
			# Curled on side
			skel.position = Vector3(0.0, 0.16, 0.0)
			skel.rotation = Vector3(-PI * 0.48, PI, 1.38)
			if skel3d != null:
				_pose_bip01_bone(skel3d, "Bip01_Spine1", Vector3(0.0, 12.0, 10.0))
				_pose_bip01_bone(skel3d, "Bip01_Head1", Vector3(18.0, -22.0, -14.0))
				_pose_bip01_bone(skel3d, "Bip01_L_UpperArm", Vector3(-22.0, -14.0, 26.0))
				_pose_bip01_bone(skel3d, "Bip01_R_UpperArm", Vector3(-30.0, 12.0, -28.0))
				_pose_bip01_bone(skel3d, "Bip01_R_Forearm", Vector3(0.0, -42.0, 0.0))
				_pose_bip01_bone(skel3d, "Bip01_L_Thigh", Vector3(0.0, 8.0, 28.0))
				_pose_bip01_bone(skel3d, "Bip01_L_Calf", Vector3(0.0, 0.0, -42.0))
				_pose_bip01_bone(skel3d, "Bip01_R_Thigh", Vector3(0.0, -6.0, 14.0))
				_pose_bip01_bone(skel3d, "Bip01_R_Calf", Vector3(0.0, 0.0, -24.0))
		else:
			# Collapsed face-down sprawl
			skel.position = Vector3(0.0, 0.14, 0.0)
			skel.rotation = Vector3(PI * 0.5, PI, -0.06)
			if skel3d != null:
				_pose_bip01_bone(skel3d, "Bip01_Head1", Vector3(-12.0, -38.0, 14.0))
				_pose_bip01_bone(skel3d, "Bip01_L_UpperArm", Vector3(-10.0, -14.0, 38.0))
				_pose_bip01_bone(skel3d, "Bip01_R_UpperArm", Vector3(14.0, 12.0, -56.0))
				_pose_bip01_bone(skel3d, "Bip01_L_Thigh", Vector3(-6.0, 8.0, 10.0))
				_pose_bip01_bone(skel3d, "Bip01_R_Thigh", Vector3(-8.0, -8.0, -8.0))
				_pose_bip01_bone(skel3d, "Bip01_R_Calf", Vector3(0.0, 0.0, -16.0))
		root.add_child(skel)
	else:
		var skel := _skel_scene.instantiate() as Node3D
		var hide_names := ["Eyes", "SwordHilt", "SwordBlade", "BucklerWood", "BucklerIron"]
		for hn in hide_names:
			var ch := skel.find_child(hn, true, false)
			if ch is Node3D:
				ch.visible = false
		_apply_realistic_skel_mats(skel)
		skel.position = Vector3(0.0, 0.15, 0.0)
		skel.rotation = Vector3(-PI * 0.5, 0.0, 0.08)
		skel.scale = Vector3.ONE * 0.94
		root.add_child(skel)

	# Scatter the upgraded rusty sword & viking shield beside the fallen warrior
	if _skel_sword_scene != null:
		var sw := _skel_sword_scene.instantiate() as Node3D
		sw.position = Vector3(0.46, 0.035, 0.18)
		sw.rotation = Vector3(PI * 0.5, 0.65, 0.12)
		sw.scale = Vector3.ONE * 1.05
		root.add_child(sw)
	if _skel_shield_scene != null:
		var sh_inst := _skel_shield_scene.instantiate() as Node3D
		sh_inst.position = Vector3(-0.52, 0.04, -0.14)
		sh_inst.rotation = Vector3(-PI * 0.5 + 0.10, -0.42, 0.08)
		sh_inst.scale = Vector3.ONE * 0.32
		root.add_child(sh_inst)

	_set_gi_static_recursive(root)
	add_child(root)
	_prop_count += 1
	sleeper_corpse_candidates.append({
		"node": root,
		"pos": pos,
		"rot_y": rot_y,
		"sector_id": get_sector_id_at(pos),
	})
	return root


func _sprinkle_fallen_skeletons(target_total: int = 8) -> void:
	if cells.is_empty():
		return
	var open_spots: Array[Vector3] = []
	for gz in range(1, GRID_H - 1):
		for gx in range(1, GRID_W - 1):
			var c: Dictionary = cells[_idx(gx, gz)]
			if int(c.type) != CellType.FLOOR:
				continue
			# Require at least 3 open cardinal neighbors so the prone body never clips into walls or narrow doorways
			var open_n := 0
			for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
				var nc: Dictionary = cells[_idx(gx + int(d[0]), gz + int(d[1]))]
				if int(nc.type) == CellType.FLOOR and absf(float(nc.floor_h) - float(c.floor_h)) < 0.35:
					open_n += 1
			if open_n < 3:
				continue
			var p := cell_center(gx, gz)
			if player_start != Vector3.ZERO and p.distance_to(player_start) < 6.0:
				continue
			if exit_pos != Vector3.ZERO and p.distance_to(exit_pos) < 3.0:
				continue
			if boss_pos != Vector3.ZERO and p.distance_to(boss_pos) < 3.5:
				continue
			if key_pos != Vector3.ZERO and p.distance_to(key_pos) < 2.2:
				continue
			open_spots.append(p)

	if open_spots.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(abs(current_level * 997 + 1337 + open_spots.size() * 31))
	for i in range(open_spots.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Vector3 = open_spots[i]
		open_spots[i] = open_spots[j]
		open_spots[j] = tmp

	for p in open_spots:
		if sleeper_corpse_candidates.size() >= target_total:
			break
		var too_close := false
		for existing in sleeper_corpse_candidates:
			var ep: Vector3 = existing.pos
			if ep.distance_to(p) < 5.5:
				too_close = true
				break
		if too_close:
			continue
		var jitter := Vector3(rng.randf_range(-0.35, 0.35), 0.0, rng.randf_range(-0.35, 0.35))
		_spawn_model("fallen_challenger", p + jitter, rng.randf_range(0.0, TAU))


func _spawn_model(mname: String, pos: Vector3, rot_y: float = 0.0, scl: Vector3 = Vector3.ONE,
		override_mat: Material = null, skip_substr: String = "") -> Node3D:
	if mname == "bone_cluster":
		var bc := _spawn_realistic_bone_cluster(pos, rot_y, scl)
		if bc != null:
			return bc
	elif mname == "fallen_challenger":
		var fc := _spawn_realistic_fallen_skeleton(pos, rot_y, scl)
		if fc != null:
			return fc
	var scene: PackedScene = _models.get(mname, null)
	if scene == null:
		return null
	var inst := scene.instantiate() as Node3D
	inst.position = pos
	inst.rotation.y = rot_y
	inst.scale = scl
	if override_mat != null:
		_apply_mat_recursive(inst, override_mat, skip_substr)
	_set_gi_static_recursive(inst)
	add_child(inst)
	_prop_count += 1
	return inst


func build_crucible_arena() -> void:
	# 3-Tier Vertical Industrial Foundry Colosseum for Crucible Endless Arena Mode!
	# - GROUND FLOOR (fh=0.0): Central Smelter Arena, West Pipe Gallery, East Boiler Corridor, North Machinery Wing
	# - 2ND FLOOR (fh=+3.2): Full West/North/East Upper Catwalk Ring, Command Control Deck, Smelter Purge Switch & Relic Vault
	# - BASEMENT (fh=-1.6 -> -3.2): Sub-Floor Maintenance Tunnels, Deep Smelter Reactor Cavern, Slag Trenches & Forbidden Forge Vault
	var cmap: Dictionary = {}
	var put_cell := func(gx: int, gz: int, ct: int, fh: float, ch: float, sid: int, wm: int, fm: int, cm: int) -> void:
		cmap["%d,%d" % [gx, gz]] = {
			"x": gx, "z": gz, "t": ct,
			"fh": fh, "ch": ch, "sid": sid,
			"wm": wm, "fm": fm, "cm": cm,
		}

	# === TIER 1: GROUND FLOOR (fh = 0.0m, ch = 11.2m central hall) ===
	var pillars := {"19,19": true, "27,19": true, "19,27": true, "27,27": true}
	for gz in range(16, 31):
		for gx in range(16, 31):
			var key := "%d,%d" % [gx, gz]
			var is_balcony := (gx <= 17 or gx >= 29) and (gz <= 17 or gz >= 29)
			var is_lava := (gx >= 22 and gx <= 24 and gz >= 22 and gz <= 24)
			var ct: int = CellType.PILLAR if pillars.has(key) else (CellType.LAVA if is_lava else CellType.FLOOR)
			var fh := 1.6 if is_balcony else (-0.55 if is_lava else 0.0)
			var wm: int = MatId.FORGED_IRON if pillars.has(key) else (MatId.OBSIDIAN_RUNE if (is_balcony or is_lava) else MatId.CONCRETE_WALL)
			var fm: int = MatId.LAVA if is_lava else (MatId.STEEL_PANEL if is_balcony else MatId.FLAGSTONE)
			put_cell.call(gx, gz, ct, fh, 11.2, 0, wm, fm, MatId.DARK_SLATE)

	# Ground -> Mid-Balcony Stairs (0.0 -> 1.6)
	put_cell.call(18, 16, CellType.STAIRS_W, 0.0, 11.2, 0, MatId.FORGED_IRON, MatId.STEEL_PANEL, MatId.DARK_SLATE)
	put_cell.call(28, 16, CellType.STAIRS_E, 0.0, 11.2, 0, MatId.FORGED_IRON, MatId.STEEL_PANEL, MatId.DARK_SLATE)
	put_cell.call(18, 30, CellType.STAIRS_W, 0.0, 11.2, 0, MatId.FORGED_IRON, MatId.STEEL_PANEL, MatId.DARK_SLATE)
	put_cell.call(28, 30, CellType.STAIRS_E, 0.0, 11.2, 0, MatId.FORGED_IRON, MatId.STEEL_PANEL, MatId.DARK_SLATE)

	# West Pipe Gallery (gx=12..14, gz=17..29) + 3 Archways + Switch #1 Alcove
	for gz in range(17, 30):
		for gx in range(12, 15):
			put_cell.call(gx, gz, CellType.FLOOR, 0.0, 5.2, 1, MatId.CONCRETE_WALL, MatId.FACILITY_FLOOR, MatId.STEEL_PANEL)
	for gz in [19, 20, 23, 26, 27]:
		put_cell.call(15, gz, CellType.FLOOR, 0.0, 4.6, 1, MatId.FORGED_IRON, MatId.HAZARD_FLOOR, MatId.STEEL_PANEL)
	put_cell.call(11, 23, CellType.FLOOR, 0.0, 3.8, 1, MatId.FORGED_IRON, MatId.HAZARD_FLOOR, MatId.STEEL_PANEL)

	# East Boiler Corridor (gx=32..34, gz=17..29) + 3 Archways + Secret #2 Pushable Wall & Soul Alcove
	for gz in range(17, 30):
		for gx in range(32, 35):
			put_cell.call(gx, gz, CellType.FLOOR, 0.0, 5.2, 2, MatId.CONCRETE_WALL, MatId.FACILITY_FLOOR, MatId.STEEL_PANEL)
	for gz in [19, 20, 23, 26, 27]:
		put_cell.call(31, gz, CellType.FLOOR, 0.0, 4.6, 2, MatId.FORGED_IRON, MatId.HAZARD_FLOOR, MatId.STEEL_PANEL)
	put_cell.call(35, 23, CellType.SECRET_WALL, 0.0, 4.0, 2, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for gz in range(22, 25):
		for gx in range(36, 38):
			put_cell.call(gx, gz, CellType.FLOOR, 0.0, 4.0, 2, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)

	# North Machinery Wing (gx=19..27, gz=12..14) + Twin Passages + Secret #1 North Armory Vault
	for gz in range(12, 15):
		for gx in range(19, 28):
			put_cell.call(gx, gz, CellType.FLOOR, 0.0, 6.2, 3, MatId.CONCRETE_WALL, MatId.FACILITY_FLOOR, MatId.STEEL_PANEL)
	for gx in [20, 21, 25, 26]:
		put_cell.call(gx, 15, CellType.FLOOR, 0.0, 5.2, 3, MatId.FORGED_IRON, MatId.HAZARD_FLOOR, MatId.STEEL_PANEL)
	put_cell.call(23, 11, CellType.DOOR, 0.0, 4.2, 3, MatId.FORGED_IRON, MatId.HAZARD_FLOOR, MatId.STEEL_PANEL)
	for gz in range(9, 11):
		for gx in range(22, 25):
			put_cell.call(gx, gz, CellType.FLOOR, 0.0, 4.2, 3, MatId.OBSIDIAN_RUNE, MatId.STEEL_PANEL, MatId.DARK_SLATE)

	# === TIER 2: 2ND FLOOR — UPPER CATWALK RING & NORTH COMMAND DECK (fh = +3.2m) ===
	# NW Ascent from NW Mid-Balcony (16,16 @ 1.6) -> (15,16 @ 1.6) -> stair (14,16 @ 1.6->3.2) -> (11..13, 15..16 @ 3.2)
	put_cell.call(15, 16, CellType.FLOOR, 1.6, 9.2, 5, MatId.FORGED_IRON, MatId.STEEL_PANEL, MatId.DARK_SLATE)
	put_cell.call(14, 16, CellType.STAIRS_W, 1.6, 9.2, 5, MatId.FORGED_IRON, MatId.STEEL_PANEL, MatId.DARK_SLATE)
	for gz in range(15, 17):
		for gx in range(11, 14):
			put_cell.call(gx, gz, CellType.FLOOR, 3.2, 9.2, 5, MatId.CONCRETE_WALL, MatId.STEEL_PANEL, MatId.DARK_SLATE)

	# NE Ascent from NE Mid-Balcony (30,16 @ 1.6) -> (31,16 @ 1.6) -> stair (32,16 @ 1.6->3.2) -> (33..38, 15..16 @ 3.2)
	put_cell.call(31, 16, CellType.FLOOR, 1.6, 9.2, 5, MatId.FORGED_IRON, MatId.STEEL_PANEL, MatId.DARK_SLATE)
	put_cell.call(32, 16, CellType.STAIRS_E, 1.6, 9.2, 5, MatId.FORGED_IRON, MatId.STEEL_PANEL, MatId.DARK_SLATE)
	for gz in range(15, 17):
		for gx in range(33, 39):
			put_cell.call(gx, gz, CellType.FLOOR, 3.2, 9.2, 5, MatId.CONCRETE_WALL, MatId.STEEL_PANEL, MatId.DARK_SLATE)

	# West 2nd Floor Catwalk Gallery (gx=7..10, gz=15..29) + West Upper Connector (gx=9..11, gz=6..14)
	for gz in range(15, 30):
		for gx in range(7, 11):
			put_cell.call(gx, gz, CellType.FLOOR, 3.2, 9.0, 5, MatId.CONCRETE_WALL, MatId.STEEL_PANEL, MatId.DARK_SLATE)
	for gz in range(6, 15):
		for gx in range(9, 12):
			put_cell.call(gx, gz, CellType.FLOOR, 3.2, 8.8, 5, MatId.CONCRETE_WALL, MatId.STEEL_PANEL, MatId.DARK_SLATE)

	# East 2nd Floor Catwalk Gallery (gx=39..41, gz=15..29) + East Upper Connector (gx=38..40, gz=6..14)
	for gz in range(15, 30):
		for gx in range(39, 42):
			put_cell.call(gx, gz, CellType.FLOOR, 3.2, 9.0, 5, MatId.CONCRETE_WALL, MatId.STEEL_PANEL, MatId.DARK_SLATE)
	for gz in range(6, 15):
		for gx in range(38, 41):
			put_cell.call(gx, gz, CellType.FLOOR, 3.2, 8.8, 5, MatId.CONCRETE_WALL, MatId.STEEL_PANEL, MatId.DARK_SLATE)

	# 2nd Floor North Command Bridge (gx=12..37, gz=5..7) + Secret #4 Relic Vault (door at 23,4 -> 22..24, 2..3)
	for gz in range(5, 8):
		for gx in range(12, 38):
			var is_cmd := (gx >= 20 and gx <= 26)
			put_cell.call(gx, gz, CellType.FLOOR, 3.2, 8.8, 6, MatId.FORGED_IRON if is_cmd else MatId.CONCRETE_WALL, MatId.HAZARD_FLOOR if is_cmd else MatId.STEEL_PANEL, MatId.DARK_SLATE)
	put_cell.call(23, 4, CellType.DOOR, 3.2, 7.6, 6, MatId.FORGED_IRON, MatId.HAZARD_FLOOR, MatId.STEEL_PANEL)
	for gz in range(2, 4):
		for gx in range(22, 25):
			put_cell.call(gx, gz, CellType.FLOOR, 3.2, 7.6, 6, MatId.OBSIDIAN_RUNE, MatId.STEEL_PANEL, MatId.DARK_SLATE)

	# === TIER 3: MID-SUBFLOOR TUNNELS (fh = -1.6m) & DEEP BASEMENT REACTOR (fh = -3.2m) ===
	# West & East Descents (0.0 -> -1.6)
	put_cell.call(13, 30, CellType.STAIRS_N, -1.6, 4.2, 4, MatId.FORGED_IRON, MatId.STEEL_PANEL, MatId.DARK_SLATE)
	put_cell.call(13, 31, CellType.FLOOR, -1.6, 3.0, 4, MatId.CONCRETE_WALL, MatId.MOSS_STONE, MatId.STEEL_PANEL)
	put_cell.call(33, 30, CellType.STAIRS_N, -1.6, 4.2, 4, MatId.FORGED_IRON, MatId.STEEL_PANEL, MatId.DARK_SLATE)
	put_cell.call(33, 31, CellType.FLOOR, -1.6, 3.0, 4, MatId.CONCRETE_WALL, MatId.MOSS_STONE, MatId.STEEL_PANEL)
	# Sub-Floor Tunnel Loop (gx=13..33, gz=32..33, fh=-1.6)
	for gz in range(32, 34):
		for gx in range(13, 34):
			var is_sump := (gx >= 22 and gx <= 24)
			var tch := 4.8 if is_sump else 2.8
			put_cell.call(gx, gz, CellType.FLOOR, -1.6, tch, 4, MatId.CONCRETE_WALL, MatId.HAZARD_FLOOR if is_sump else MatId.MOSS_STONE, MatId.STEEL_PANEL)
	put_cell.call(23, 31, CellType.STAIRS_N, -1.6, 5.2, 4, MatId.FORGED_IRON, MatId.STEEL_PANEL, MatId.DARK_SLATE)
	# Secret #3: Switch #2 Niche (16,34) + South Sub-Floor Haste Vault (door 30,34 -> 29..31, 35..36)
	put_cell.call(16, 34, CellType.FLOOR, -1.6, 2.8, 4, MatId.FORGED_IRON, MatId.HAZARD_FLOOR, MatId.STEEL_PANEL)
	put_cell.call(30, 34, CellType.DOOR, -1.6, 2.8, 4, MatId.FORGED_IRON, MatId.HAZARD_FLOOR, MatId.STEEL_PANEL)
	for gz in range(35, 37):
		for gx in range(29, 32):
			put_cell.call(gx, gz, CellType.FLOOR, -1.6, 3.2, 4, MatId.OBSIDIAN_RUNE, MatId.STEEL_PANEL, MatId.DARK_SLATE)

	# Deep Basement Descents (-1.6 -> -3.2) on West (13,34) & East (33,34)
	put_cell.call(13, 34, CellType.STAIRS_N, -3.2, 2.6, 7, MatId.FORGED_IRON, MatId.STEEL_PANEL, MatId.DARK_SLATE)
	for gz in range(35, 38):
		for gx in range(13, 15):
			put_cell.call(gx, gz, CellType.FLOOR, -3.2, 2.4, 7, MatId.CONCRETE_WALL, MatId.MOSS_STONE, MatId.DARK_SLATE)
	put_cell.call(33, 34, CellType.STAIRS_N, -3.2, 2.6, 7, MatId.FORGED_IRON, MatId.STEEL_PANEL, MatId.DARK_SLATE)
	for gz in range(35, 38):
		for gx in range(33, 35):
			put_cell.call(gx, gz, CellType.FLOOR, -3.2, 2.4, 7, MatId.CONCRETE_WALL, MatId.MOSS_STONE, MatId.DARK_SLATE)

	# Deep Basement Smelter Reactor Cavern (gx=13..34, gz=38..45, fh=-3.2, ch=2.6 -> 5.8m tall cavern!)
	for gz in range(38, 46):
		for gx in range(13, 35):
			var is_slag := ((gx >= 17 and gx <= 19) or (gx >= 27 and gx <= 29)) and (gz >= 40 and gz <= 42)
			var is_dais := (gx >= 21 and gx <= 25 and gz >= 40 and gz <= 43)
			var ct := CellType.LAVA if is_slag else CellType.FLOOR
			var fh := -3.75 if is_slag else -3.2
			var fm := MatId.LAVA if is_slag else (MatId.HAZARD_FLOOR if is_dais else MatId.FLAGSTONE)
			var wm := MatId.OBSIDIAN_RUNE if (is_slag or is_dais) else MatId.CONCRETE_WALL
			put_cell.call(gx, gz, ct, fh, 2.6, 7, wm, fm, MatId.DARK_SLATE)
	# Basement Switch #4 Alcove (12, 42) + Secret #5 Forbidden Forge Vault (door 23,46 -> 21..25, 47..49)
	put_cell.call(12, 42, CellType.FLOOR, -3.2, 1.8, 7, MatId.FORGED_IRON, MatId.HAZARD_FLOOR, MatId.STEEL_PANEL)
	put_cell.call(23, 46, CellType.DOOR, -3.2, 1.8, 7, MatId.FORGED_IRON, MatId.HAZARD_FLOOR, MatId.STEEL_PANEL)
	for gz in range(47, 50):
		for gx in range(21, 26):
			put_cell.call(gx, gz, CellType.FLOOR, -3.2, 2.0, 7, MatId.OBSIDIAN_RUNE, MatId.STEEL_PANEL, MatId.DARK_SLATE)

	var cs_list: Array = cmap.values()
	var to_p := func(gx: int, gz: int, y: float = 0.0) -> Array:
		return [(gx + 0.5) * CELL_SIZE, y, (gz + 0.5) * CELL_SIZE]

	var jps: Array = []
	for jp in [
		[18, 18, 0.0, 12.6], [28, 18, 0.0, 12.6], [18, 28, 0.0, 12.6], [28, 28, 0.0, 12.6],
		[22, 32, -1.6, 13.8], [24, 32, -1.6, 13.8],
		[15, 39, -3.2, 13.2], [31, 39, -3.2, 13.2],
	]:
		jps.append({"pos": to_p.call(int(jp[0]), int(jp[1]), float(jp[2])), "vel_y": float(jp[3])})
	var trps: Array = []
	for tp in [[23, 19, 0.0], [23, 27, 0.0], [19, 23, 0.0], [27, 23, 0.0], [21, 41, -3.2], [25, 41, -3.2]]:
		trps.append(to_p.call(int(tp[0]), int(tp[1]), float(tp[2])))
	var urns_arr: Array = []
	for ui in [
		[17, 23, 0.0], [29, 23, 0.0], [23, 17, 0.0], [13, 19, 0.0], [13, 27, 0.0],
		[33, 19, 0.0], [33, 27, 0.0], [21, 13, 0.0], [25, 13, 0.0],
		[19, 32, -1.6], [27, 32, -1.6],
		[9, 18, 3.2], [9, 26, 3.2], [40, 18, 3.2], [40, 26, 3.2], [16, 6, 3.2], [30, 6, 3.2],
		[15, 43, -3.2], [31, 43, -3.2], [23, 39, -3.2],
	]:
		urns_arr.append({"pos": to_p.call(int(ui[0]), int(ui[1]), float(ui[2])), "loot": PickupItem.Kind.HEALTH if int(ui[0]) % 2 == 0 else PickupItem.Kind.AMMO})

	# Weapons placed across all 3 floors (grants unlock, Akimbo Dual-Wield for Pistol/SMG, or reserve ammo!)
	var wpns: Array = [
		{"pos": to_p.call(23, 14, 0.0),  "weapon_id": PlayerExplorer.WeaponId.REVOLVER},    # Ground Floor North Machinery Wing -> Dual Revolvers!
		{"pos": to_p.call(23, 42, -3.2), "weapon_id": PlayerExplorer.WeaponId.SHOTGUN},     # Basement Reactor Dais
		{"pos": to_p.call(8, 22, 3.2),   "weapon_id": PlayerExplorer.WeaponId.MACHINEGUN},  # 2nd Floor West Gallery -> Dual SMGs!
		{"pos": to_p.call(40, 22, 3.2),  "weapon_id": PlayerExplorer.WeaponId.CROSSBOW},    # 2nd Floor East Gallery
		{"pos": to_p.call(18, 6, 3.2),   "weapon_id": PlayerExplorer.WeaponId.MORTAR},      # 2nd Floor North Command Deck
		{"pos": to_p.call(23, 2, 3.2),   "weapon_id": PlayerExplorer.WeaponId.ASTRAL_STAFF},# Secret #4: 2nd Floor Relic Vault
	]

	# Secret vault & multi-tier pickups (all powerups & weapons also recharge every 3 waves!)
	var pks: Array = [
		# Secret #1 — North Armory Vault (Ground Floor)
		{"pos": to_p.call(23, 9, 0.0), "kind": PickupItem.Kind.OVERCHARGE},
		{"pos": to_p.call(22, 10, 0.0), "kind": PickupItem.Kind.ARMOR},
		{"pos": to_p.call(24, 10, 0.0), "kind": PickupItem.Kind.AMMO},
		# Secret #2 — East Smelter Soul Alcove (Ground Floor)
		{"pos": to_p.call(37, 23, 0.0), "kind": PickupItem.Kind.MEGA_SOUL},
		{"pos": to_p.call(36, 22, 0.0), "kind": PickupItem.Kind.AMMO},
		# Secret #3 — South Sub-Floor Haste Vault (Mid-Subfloor)
		{"pos": to_p.call(30, 36, -1.6), "kind": PickupItem.Kind.HASTE},
		{"pos": to_p.call(29, 35, -1.6), "kind": PickupItem.Kind.HEALTH},
		{"pos": to_p.call(31, 35, -1.6), "kind": PickupItem.Kind.AMMO},
		# Secret #4 — 2nd Floor Command Relic Vault
		{"pos": to_p.call(22, 3, 3.2), "kind": PickupItem.Kind.OVERCHARGE},
		{"pos": to_p.call(24, 3, 3.2), "kind": PickupItem.Kind.AMMO},
		# Secret #5 — Deep Basement Forbidden Forge Vault (JACKPOT!)
		{"pos": to_p.call(23, 48, -3.2), "kind": PickupItem.Kind.MEGA_SOUL},
		{"pos": to_p.call(22, 48, -3.2), "kind": PickupItem.Kind.OVERCHARGE},
		{"pos": to_p.call(24, 48, -3.2), "kind": PickupItem.Kind.HASTE},
		{"pos": to_p.call(21, 47, -3.2), "kind": PickupItem.Kind.ARMOR},
		{"pos": to_p.call(25, 47, -3.2), "kind": PickupItem.Kind.AMMO},
		# 2nd Floor & Basement Tactical Supplies
		{"pos": to_p.call(28, 6, 3.2), "kind": PickupItem.Kind.ARMOR},
		{"pos": to_p.call(8, 28, 3.2), "kind": PickupItem.Kind.HEALTH},
		{"pos": to_p.call(15, 44, -3.2), "kind": PickupItem.Kind.HEALTH},
		{"pos": to_p.call(31, 44, -3.2), "kind": PickupItem.Kind.AMMO},
	]

	var lts: Array = []
	for br in [[17, 20], [17, 26], [29, 20], [29, 26], [20, 17], [26, 17], [20, 29], [26, 29]]:
		lts.append({"kind": "torch", "pos": to_p.call(int(br[0]), int(br[1]), 0.6)})

	var data := {
		"version": 1,
		"title": "The Mega Foundry Crucible",
		"theme": "dungeon",
		"exit_mode": "boss",
		"player_start": to_p.call(23, 28, 0.0),
		"key_pos": [0.0, 0.0, 0.0],
		"exit_pos": [0.0, 0.0, 0.0],
		"gate_pos": [0.0, 0.0, 0.0],
		"secret_pos": to_p.call(35, 23, 0.0),
		"boss_info": {},
		"cells": cs_list,
		"enemy_spawns": [],
		"pickup_spawns": pks,
		"weapon_spawns": wpns,
		"urn_spawns": urns_arr,
		"trap_spawns": trps,
		"jump_pads": jps,
		"lights": lts,
		"props": [],
	}
	build_from_dict(data, false)
	current_level = 5
	gate_open = true
	active_sector_names = [
		"Central Smelter", "West Pipe Gallery", "East Boiler Corridor",
		"North Machinery Wing", "Sub-Floor Tunnels", "2F Upper Catwalks",
		"2F Command Deck", "Basement Reactor"
	]
	crucible_powerup_spawns = [
		{"pos": cell_center(23, 9),  "kind": PickupItem.Kind.OVERCHARGE},
		{"pos": cell_center(37, 23), "kind": PickupItem.Kind.MEGA_SOUL},
		{"pos": cell_center(30, 36), "kind": PickupItem.Kind.HASTE},
		{"pos": cell_center(22, 3),  "kind": PickupItem.Kind.OVERCHARGE},
		{"pos": cell_center(23, 48), "kind": PickupItem.Kind.MEGA_SOUL},
		{"pos": cell_center(22, 48), "kind": PickupItem.Kind.OVERCHARGE},
		{"pos": cell_center(24, 48), "kind": PickupItem.Kind.HASTE},
	]
	_dress_crucible_factory()


func rearm_smelter_purge() -> bool:
	for sw in crucible_switches:
		if String(sw.id) == "smelter_purge" and bool(sw.activated):
			sw.activated = false
			var bl: OmniLight3D = sw.beacon_light
			if bl and is_instance_valid(bl):
				bl.light_color = Color(1.0, 0.36, 0.12)
				bl.light_energy = 3.6
			return true
	return false


func _add_simple_box_collider(pos: Vector3, size: Vector3, rot_y: float = 0.0) -> void:
	var sb := StaticBody3D.new()
	sb.position = pos + Vector3(0.0, size.y * 0.5, 0.0)
	sb.rotation.y = rot_y
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	sb.add_child(cs)
	add_child(sb)


func _dress_crucible_factory() -> void:
	# 1. Lock all 4 secret vault doors so their respective override switches unseal them
	var door_locks := {
		_idx(23, 11): ["north_vault",    "FLIP OVERRIDE SWITCH IN WEST PIPE GALLERY"],
		_idx(30, 34): ["south_vault",    "FLIP BYPASS SWITCH IN SOUTH SUB-FLOOR TUNNEL"],
		_idx(23, 4):  ["upper_relic",    "FLIP RELIC SWITCH IN 2F EAST CATWALK GALLERY"],
		_idx(23, 46): ["basement_vault", "FLIP REACTOR OVERRIDE IN WEST BASEMENT ALCOVE"],
	}
	for d in custom_doors:
		var ci := int(d.cidx)
		if door_locks.has(ci):
			d["locked_by_switch"] = String(door_locks[ci][0])
			d["locked_hint"] = String(door_locks[ci][1])

	# 2. Spawn 5 Interactive Crucible Switches (4 Secret Vaults + 1 Tactical Smelter Purge!)
	var add_sw := func(sw_id: String, cell_pos: Vector3, wall_off: Vector3, rot_y: float, lbl: String, plaque_txt: String, v_pos: Vector3, v_col: Color, msg: String, beacon_col: Color = Color(1.0, 0.22, 0.16)) -> void:
		var sw_pos := cell_pos + wall_off
		var sw_node := _spawn_industrial_switch(sw_pos, rot_y, 0.85)
		var wall_n := Vector3(sin(rot_y), 0.0, cos(rot_y))
		var plaque_pos := Vector3(cell_pos.x, cell_pos.y + 2.08, cell_pos.z) - wall_n * (CELL_SIZE * 0.5 - 0.02)
		_spawn_mounted_sign(plaque_pos, plaque_txt, Color(0.72, 0.44, 0.18), rot_y, 1.48, 0.52, false, 0.4, "foundry")
		var sw_lt := OmniLight3D.new()
		sw_lt.light_color = beacon_col
		sw_lt.light_energy = 3.0
		sw_lt.omni_range = 7.0
		sw_lt.position = cell_pos + Vector3(0.0, 1.85, 0.0)
		add_child(sw_lt)
		crucible_switches.append({
			"id": sw_id, "pos": cell_pos, "label": lbl, "activated": false,
			"switch_node": sw_node, "beacon_light": sw_lt,
			"vault_light_pos": v_pos, "vault_light_color": v_col, "unlock_msg": msg,
		})

	add_sw.call("north_vault", cell_center(11, 23), Vector3(-1.35, 1.35, 0.0), PI * 0.5,
		"NORTH ARMORY OVERRIDE", "NORTH ARMORY\nVAULT OVERRIDE",
		cell_center(23, 9) + Vector3(0, 2.4, 0), Color(1.0, 0.36, 0.16),
		"SECRET #1 FOUND! — NORTH ARMORY VAULT UNSEALED (OVERCHARGE INSIDE)!")
	add_sw.call("south_vault", cell_center(16, 34), Vector3(0.0, 1.35, 1.35), PI,
		"SMELTER SUMP BYPASS", "SMELTER SUMP\nBYPASS VALVE",
		cell_center(30, 36) + Vector3(0, 2.2, 0), Color(0.28, 0.88, 1.0),
		"SECRET #3 FOUND! — SUB-FLOOR HASTE CACHE UNSEALED!")
	add_sw.call("upper_relic", cell_center(41, 29), Vector3(1.35, 1.35, 0.0), -PI * 0.5,
		"2F COMMAND RELIC SEAL", "COMMAND DECK\nRELIC SEAL",
		cell_center(23, 2) + Vector3(0, 2.4, 0), Color(0.42, 0.88, 1.0),
		"SECRET #4 FOUND! — 2F RELIC VAULT UNSEALED (ASTRAL STAFF + OVERCHARGE)!")
	add_sw.call("basement_vault", cell_center(12, 42), Vector3(-1.35, 1.35, 0.0), PI * 0.5,
		"BASEMENT REACTOR OVERRIDE", "REACTOR CORE\nVAULT OVERRIDE",
		cell_center(23, 48) + Vector3(0, 2.2, 0), Color(1.0, 0.72, 0.22),
		"SECRET #5 FOUND! — FORBIDDEN FORGE JACKPOT VAULT UNSEALED!")
	add_sw.call("smelter_purge", cell_center(23, 7), Vector3(0.0, 1.35, 1.35), PI,
		"SMELTER FURNACE PURGE (ARENA BLAST)", "SMELTER FURNACE\nPURGE CONTROL",
		Vector3.ZERO, Color(1.0, 0.45, 0.12),
		"SMELTER_PURGE_ACTIVATED", Color(1.0, 0.48, 0.12))

	# 3. Overhead old-factory-free Steel Roof Trusses & Skylight Monitors (Ground, 2F Command Deck & Basement!)
	_spawn_model("factory_roof_truss", cell_center(20, 23) + Vector3(0.0, 7.8, 0.0), 0.0, Vector3(1.18, 0.92, 1.34))
	_spawn_model("factory_roof_truss", cell_center(26, 23) + Vector3(0.0, 7.8, 0.0), 0.0, Vector3(1.18, 0.92, 1.34))
	_spawn_model("factory_roof_truss", cell_center(23, 13) + Vector3(0.0, 3.8, 0.0), PI * 0.5, Vector3(0.92, 0.68, 0.82))
	_spawn_model("factory_roof_truss", cell_center(24, 6) + Vector3(0.0, 3.4, 0.0), PI * 0.5, Vector3(0.88, 0.62, 1.35))
	_spawn_model("factory_roof_truss", cell_center(23, 41) + Vector3(0.0, 3.6, 0.0), PI * 0.5, Vector3(1.05, 0.60, 1.25))

	# 4. Monumental Industrial Pipe Arches (Ground Arena + Deep Basement Reactor!)
	_spawn_model("factory_pipe_arch", cell_center(23, 16) + Vector3(0.0, 0.0, -0.95), 0.0, Vector3(1.12, 1.02, 1.0))
	_spawn_model("factory_pipe_arch", cell_center(23, 30) + Vector3(0.0, 0.0, 0.95), PI, Vector3(1.12, 1.02, 1.0))
	_spawn_model("factory_pipe_arch", cell_center(23, 38) + Vector3(0.0, 0.0, -0.85), 0.0, Vector3(1.10, 0.86, 1.0))

	# 5. Wall-Mounted Factory Pipe Racks (Ground, 2F Galleries, Sub-Floor & Basement)
	for gz in [19, 23, 27]:
		_spawn_model("factory_pipe_wall", Vector3(12.0 * CELL_SIZE + 0.24, 0.15, (gz + 0.5) * CELL_SIZE), 0.0, Vector3(1.15, 1.12, 1.15))
		_spawn_model("factory_pipe_wall", Vector3(7.0 * CELL_SIZE + 0.24, 3.35, (gz + 0.5) * CELL_SIZE), 0.0, Vector3(1.15, 1.12, 1.15))
		_spawn_model("factory_pipe_wall", Vector3(42.0 * CELL_SIZE - 0.24, 3.35, (gz + 0.5) * CELL_SIZE), PI, Vector3(1.15, 1.12, 1.15))
	for gz in [19, 27]:
		_spawn_model("factory_pipe_wall", Vector3(35.0 * CELL_SIZE - 0.24, 0.15, (gz + 0.5) * CELL_SIZE), PI, Vector3(1.15, 1.12, 1.15))
	for gx in [18, 28]:
		_spawn_model("factory_pipe_wall", Vector3((gx + 0.5) * CELL_SIZE, -1.55, 34.0 * CELL_SIZE - 0.22), PI * 0.5, Vector3(1.0, 0.78, 1.25))
		_spawn_model("factory_pipe_wall", Vector3((gx + 0.5) * CELL_SIZE, -3.05, 46.0 * CELL_SIZE - 0.24), PI * 0.5, Vector3(1.1, 1.05, 1.25))

	# 6. Boilers, Exhaust Columns & Pipe Manifolds across all 3 tiers
	_spawn_model("factory_pipe_column", cell_center(19, 19) + Vector3(-1.75, 0.0, 0.0), 0.0, Vector3(1.05, 1.22, 1.05))
	_spawn_model("factory_pipe_column", cell_center(27, 19) + Vector3(1.75, 0.0, 0.0), PI, Vector3(1.05, 1.22, 1.05))
	_spawn_model("factory_pipe_column", cell_center(19, 27) + Vector3(-1.75, 0.0, 0.0), 0.0, Vector3(1.05, 1.22, 1.05))
	_spawn_model("factory_pipe_column", cell_center(27, 27) + Vector3(1.75, 0.0, 0.0), PI, Vector3(1.05, 1.22, 1.05))

	_spawn_model("factory_pipe_boiler", cell_center(19, 12) + Vector3(-0.95, 0.0, -0.75), PI * 0.5, Vector3(1.25, 1.25, 1.25))
	_spawn_model("factory_pipe_boiler", cell_center(27, 12) + Vector3(0.95, 0.0, -0.75), -PI * 0.5, Vector3(1.25, 1.25, 1.25))
	_spawn_model("factory_pipe_boiler", cell_center(14, 44) + Vector3(-0.85, 0.0, 0.85), 0.0, Vector3(1.25, 1.15, 1.25))
	_spawn_model("factory_pipe_boiler", cell_center(33, 44) + Vector3(0.85, 0.0, 0.85), PI, Vector3(1.25, 1.15, 1.25))

	for mpos in [
		[cell_center(12, 17) + Vector3(-0.65, 0.0, -0.85), 0.0],
		[cell_center(34, 17) + Vector3(0.65, 0.0, -0.85), PI],
		[cell_center(12, 29) + Vector3(-0.65, 0.0, 0.85), 0.0],
		[cell_center(34, 29) + Vector3(0.65, 0.0, 0.85), PI],
		[cell_center(7, 29) + Vector3(-0.55, 0.0, 0.85), 0.0],
		[cell_center(41, 15) + Vector3(0.55, 0.0, -0.85), PI],
	]:
		_spawn_model("factory_pipe_manifold", mpos[0], float(mpos[1]), Vector3(1.1, 1.1, 1.1))

	# 7. 2nd Floor Command Deck Consoles & Holo-Table
	_spawn_model("facility_console", cell_center(21, 5) + Vector3(0.0, 0.0, -0.8), 0.0, Vector3.ONE * 1.15)
	_spawn_model("facility_console", cell_center(25, 5) + Vector3(0.0, 0.0, -0.8), 0.0, Vector3.ONE * 1.15)
	_spawn_model("holo_table", cell_center(23, 6), 0.0, Vector3.ONE * 1.05)
	_add_simple_box_collider(cell_center(23, 6), Vector3(1.6, 1.0, 1.6), 0.0)

	# 8. Industrial Smelter Tanks & Stacked Crate Cover (with clean StaticBody3D colliders)
	for tpos in [
		cell_center(20, 13) + Vector3(-0.3, 0.0, -0.4),
		cell_center(26, 13) + Vector3(0.3, 0.0, -0.4),
		cell_center(15, 40) + Vector3(0.0, 0.0, 0.0),
		cell_center(31, 40) + Vector3(0.0, 0.0, 0.0),
		cell_center(40, 18) + Vector3(0.4, 0.0, 0.0),
	]:
		_spawn_model("factory_tank", tpos, PI * 0.5, Vector3(0.68, 0.92, 0.68))
		_add_simple_box_collider(tpos, Vector3(2.5, 1.45, 2.0), 0.0)

	var crate_spots := [
		[cell_center(13, 21), 0.0], [cell_center(13, 25), PI],
		[cell_center(33, 21), PI],  [cell_center(33, 25), 0.0],
		[cell_center(23, 13), PI * 0.5],
		[cell_center(9, 20), 0.0],  [cell_center(9, 25), PI],
		[cell_center(40, 25), PI],  [cell_center(15, 6), PI * 0.5],
		[cell_center(31, 6), PI * 0.5],
		[cell_center(21, 39), PI * 0.5], [cell_center(25, 39), PI * 0.5],
	]
	for cs_item in crate_spots:
		var cpos: Vector3 = cs_item[0]
		var crot: float = float(cs_item[1])
		_spawn_model("factory_crates", cpos, crot, Vector3(1.08, 1.05, 0.92))
		_add_simple_box_collider(cpos, Vector3(0.75, 1.38, 2.45), crot)

	# 9. Atmospheric Foundry Lighting across all 3 Tiers!
	for hl in [
		cell_center(20, 20) + Vector3(0.0, 7.6, 0.0),
		cell_center(26, 20) + Vector3(0.0, 7.6, 0.0),
		cell_center(20, 26) + Vector3(0.0, 7.6, 0.0),
		cell_center(26, 26) + Vector3(0.0, 7.6, 0.0),
		cell_center(23, 13) + Vector3(0.0, 4.4, 0.0),
		cell_center(23, 6)  + Vector3(0.0, 4.2, 0.0),
		cell_center(23, 42) + Vector3(0.0, 4.4, 0.0),
	]:
		_spawn_model("hanging_lamp", hl, 0.0, Vector3.ONE * 1.15)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.72, 0.36)
		l.light_energy = 3.2
		l.omni_range = 17.5
		l.position = hl + Vector3(0.0, -0.6, 0.0)
		add_child(l)

	# Gallery, 2nd Floor Catwalk, Sub-Floor Tunnel & Deep Basement Reactor Lights
	for p_lt in [
		[cell_center(13, 19) + Vector3(0, 3.6, 0), Color(1.0, 0.62, 0.28), 2.4, 12.0],
		[cell_center(13, 23) + Vector3(0, 3.6, 0), Color(1.0, 0.58, 0.24), 2.4, 12.0],
		[cell_center(13, 27) + Vector3(0, 3.6, 0), Color(1.0, 0.62, 0.28), 2.4, 12.0],
		[cell_center(33, 19) + Vector3(0, 3.6, 0), Color(1.0, 0.62, 0.28), 2.4, 12.0],
		[cell_center(33, 23) + Vector3(0, 3.6, 0), Color(1.0, 0.58, 0.24), 2.4, 12.0],
		[cell_center(33, 27) + Vector3(0, 3.6, 0), Color(1.0, 0.62, 0.28), 2.4, 12.0],
		# 2nd Floor Catwalk & Command Deck cool-amber industrial lighting
		[cell_center(8, 17)  + Vector3(0, 3.8, 0), Color(0.82, 0.88, 1.0), 2.5, 13.5],
		[cell_center(8, 23)  + Vector3(0, 3.8, 0), Color(1.0, 0.72, 0.38), 2.6, 13.5],
		[cell_center(8, 28)  + Vector3(0, 3.8, 0), Color(0.82, 0.88, 1.0), 2.5, 13.5],
		[cell_center(40, 17) + Vector3(0, 3.8, 0), Color(0.82, 0.88, 1.0), 2.5, 13.5],
		[cell_center(40, 23) + Vector3(0, 3.8, 0), Color(1.0, 0.72, 0.38), 2.6, 13.5],
		[cell_center(40, 28) + Vector3(0, 3.8, 0), Color(0.82, 0.88, 1.0), 2.5, 13.5],
		[cell_center(16, 6)  + Vector3(0, 3.8, 0), Color(0.76, 0.88, 1.0), 2.8, 14.0],
		[cell_center(30, 6)  + Vector3(0, 3.8, 0), Color(0.76, 0.88, 1.0), 2.8, 14.0],
		# Sub-Floor Tunnels
		[cell_center(15, 32) + Vector3(0, 2.0, 0), Color(1.0, 0.46, 0.18), 2.2, 11.0],
		[cell_center(23, 32) + Vector3(0, 3.0, 0), Color(1.0, 0.54, 0.22), 2.8, 12.5],
		[cell_center(31, 32) + Vector3(0, 2.0, 0), Color(1.0, 0.46, 0.18), 2.2, 11.0],
		# Deep Basement Reactor fiery red-orange glow
		[cell_center(15, 41) + Vector3(0, 3.2, 0), Color(1.0, 0.38, 0.14), 3.0, 14.5],
		[cell_center(23, 41) + Vector3(0, 3.4, 0), Color(1.0, 0.46, 0.16), 3.4, 15.5],
		[cell_center(31, 41) + Vector3(0, 3.2, 0), Color(1.0, 0.38, 0.14), 3.0, 14.5],
		[cell_center(18, 44) + Vector3(0, 2.8, 0), Color(1.0, 0.34, 0.12), 2.6, 13.0],
		[cell_center(28, 44) + Vector3(0, 2.8, 0), Color(1.0, 0.34, 0.12), 2.6, 13.0],
	]:
		var tl := OmniLight3D.new()
		tl.light_color = p_lt[1]
		tl.light_energy = float(p_lt[2])
		tl.omni_range = float(p_lt[3])
		tl.position = p_lt[0]
		add_child(tl)
	_sprinkle_fallen_skeletons(10)


func build_dungeon(level_num: int = 1) -> void:
	var lv := clampi(level_num, -4, 5)
	# Surface S2-S4 (-2, -1, 0) and Crypts L1-L5 (1..5) load curated, editable procedural campaign JSONs
	# Surface S1 (-3: Outpost Blackspire) remains our handcrafted intro level
	var cpath := ""
	if lv >= 1:
		cpath = "res://levels/campaign/level_%d.json" % lv
	elif lv >= -2 and lv <= 0:
		cpath = "res://levels/campaign/surface_%d.json" % (lv + 4)
	if not cpath.is_empty() and FileAccess.file_exists(cpath):
		var raw := FileAccess.get_file_as_string(cpath)
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			build_from_dict(parsed, false)
			custom_map_mode = false
			current_level = lv
			if SURFACE_SECTOR_NAMES.has(lv):
				active_sector_names = SURFACE_SECTOR_NAMES[lv]
			else:
				active_sector_names = LEVEL_SECTOR_NAMES[clampi(lv - 1, 0, LEVEL_SECTOR_NAMES.size() - 1)]
			_dress_hellscape_and_signposting()
			return

	custom_map_mode = false
	custom_theme = "dungeon"
	custom_title = ""
	custom_exit_mode = "boss"
	custom_lights.clear()
	custom_props.clear()
	crucible_switches.clear()
	crucible_powerup_spawns.clear()
	sleeper_corpse_candidates.clear()
	custom_doors.clear()
	_open_door_cells.clear()
	current_level = lv
	if SURFACE_SECTOR_NAMES.has(current_level):
		active_sector_names = SURFACE_SECTOR_NAMES[current_level]
	else:
		active_sector_names = LEVEL_SECTOR_NAMES[clampi(current_level - 1, 0, LEVEL_SECTOR_NAMES.size() - 1)]
	enemy_spawns.clear()
	pickup_spawns.clear()
	weapon_spawns.clear()
	urn_spawns.clear()
	trap_spawns.clear()
	lava_ramps.clear()
	_level_braziers.clear()
	_level_fills.clear()
	_level_lava_lights.clear()
	water_zones.clear()
	furnace_vents.clear()
	jump_pads.clear()
	custom_props.clear()
	crucible_switches.clear()
	crucible_powerup_spawns.clear()
	boss_info = {}
	exit_pos = Vector3.ZERO
	emergency_case_pos = Vector3.ZERO
	power_switch_pos = Vector3.ZERO
	power_restored = true
	_power_beacon_light = null
	_gate_beacon_light = null
	_power_switch_node = null
	_exit_switch_node = null
	_exit_beacon_light = null
	_power_floodlights.clear()
	_powered_door_cells.clear()
	exit_activated = false
	gate_open = false
	secret_open = false
	_torch_count = 0
	_prop_count = 0
	_env_decal_count = 0
	_dread_prop_count = 0
	_facility_aging_applied = false
	_dungeon_aging_applied = false

	_init_materials_and_models()
	cells.resize(GRID_W * GRID_H)
	for i in cells.size():
		cells[i] = {
			"type": CellType.SOLID,
			"floor_h": 0.0,
			"ceil_h": 4.2,
			"sector_id": 0,
			"wall_mat": MatId.STONE_BRICK,
			"floor_mat": MatId.FLAGSTONE,
			"ceil_mat": MatId.DARK_SLATE,
			"open_sky": false,
		}

	match current_level:
		-4: _carve_level_s0()
		-3: _carve_level_0()
		0: _carve_level_0()
		1: _carve_level_1()
		2: _carve_level_2()
		3: _carve_level_3()
		4: _carve_level_4()
		5: _carve_level_5()

	_place_lava_escape_ramps()
	_extrude_world_geometry()
	_build_water_zones()
	_dress_architecture_and_lighting()
	_dress_hellscape_and_signposting()
	_spawn_sector_reflection_probes()


class BreakableWindowPane extends StaticBody3D:
	var pane_mesh: MeshInstance3D
	var broken: bool = false

	func take_damage(_amount: float, _knock: Vector3 = Vector3.ZERO, _hit_pos: Vector3 = Vector3.ZERO, _force_death: int = -1) -> bool:
		if broken:
			return false
		broken = true
		var main_node := get_tree().current_scene
		if main_node != null:
			if main_node.get("combat_audio") != null:
				main_node.combat_audio.play_3d("urn_shatter", global_position, 0.14, 0.0)
			if main_node.get("combat") != null:
				main_node.combat.spawn_gibs(global_position, Color(0.64, 0.86, 0.96), 10, 1.15, 0.3, Color(0.75, 0.95, 1.0))
				main_node.combat.spawn_spark_burst(global_position, Vector3.UP, Color(0.72, 0.92, 1.0), 16, 0.32)
		if pane_mesh != null and is_instance_valid(pane_mesh):
			pane_mesh.queue_free()
		queue_free()
		return true


func _build_water_zones() -> void:
	if water_zones.is_empty():
		return
	var wmat := ShaderMaterial.new()
	wmat.shader = load("res://assets/shaders/water_surface.gdshader") as Shader
	wmat.set_shader_parameter("ripple_tex", FacilityMaterials.get_macro_noise_tex())
	for wz in water_zones:
		var x0: float = float(wz[0]) * CELL_SIZE
		var z0: float = float(wz[1]) * CELL_SIZE
		var x1: float = float(int(wz[2]) + 1) * CELL_SIZE
		var z1: float = float(int(wz[3]) + 1) * CELL_SIZE
		var fy: float = float(wz[4]) + 0.14
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(x1 - x0, z1 - z0)
		pm.subdivide_width = maxi(4, int((x1 - x0) / 1.3))
		pm.subdivide_depth = maxi(4, int((z1 - z0) / 1.3))
		mi.mesh = pm
		mi.material_override = wmat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.position = Vector3((x0 + x1) * 0.5, fy, (z0 + z1) * 0.5)


func _carve_level_s0() -> void:
	# Act I Prologue, Surface S0: Perimeter Approach — stormy dusk exterior infiltration
	# Player must restore auxiliary power in the West Generator Shed, then retrieve the
	# Perimeter Keycard from the East Guardhouse to breach the Main Blast Gate into S1.
	power_restored = false

	# Sector 0: Perimeter Roadblock (Open-sky south approach, safe spawn sightline through dusk fog)
	_carve_rect(15, 36, 23, 44, 0.0, 7.2, 0, MatId.CONCRETE_WALL, MatId.FACILITY_FLOOR, MatId.CONCRETE_WALL, CellType.FLOOR, true)
	_carve_rect(17, 35, 21, 35, 0.0, 7.2, 0, MatId.CONCRETE_WALL, MatId.HAZARD_FLOOR, MatId.CONCRETE_WALL, CellType.FLOOR, true)
	player_start = cell_center(19, 42)

	# Sector 1: Outer Compound Yard (Wide open-sky foggy courtyard, 2 prowling Crypt Hounds)
	_carve_rect(11, 25, 28, 34, 0.0, 7.6, 1, MatId.CONCRETE_WALL, MatId.FACILITY_FLOOR, MatId.CONCRETE_WALL, CellType.FLOOR, true)
	for p in [[14, 29], [25, 29], [16, 33], [22, 33]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR

	# Sector 3: Watchtower Catwalk (Elevated open-sky concrete overlook on NW side of yard)
	_carve_rect(12, 22, 16, 24, 1.2, 7.6, 3, MatId.CONCRETE_WALL, MatId.STEEL_PANEL, MatId.CONCRETE_WALL, CellType.FLOOR, true)
	cells[_idx(13, 25)].type = CellType.STAIRS_N
	cells[_idx(13, 25)].floor_mat = MatId.HAZARD_FLOOR
	cells[_idx(14, 25)].type = CellType.STAIRS_N
	cells[_idx(14, 25)].floor_mat = MatId.HAZARD_FLOOR

	# Sector 2: West Generator Yard (open-sky alley) + Roofed Generator Shed + Auxiliary Breaker Switch
	_carve_rect(7, 26, 10, 32, 0.0, 6.8, 2, MatId.CONCRETE_WALL, MatId.FACILITY_FLOOR, MatId.CONCRETE_WALL, CellType.FLOOR, true)
	_carve_rect(3, 21, 9, 25, 0.0, 4.2, 2, MatId.STEEL_PANEL, MatId.HAZARD_FLOOR, MatId.STEEL_PANEL, CellType.FLOOR, false)
	# Secret Maintenance Culvert behind Generator Shed
	_carve_rect(1, 21, 1, 24, 0.0, 3.6, 2, MatId.STEEL_PANEL, MatId.HAZARD_FLOOR, MatId.STEEL_PANEL, CellType.FLOOR, false)
	cells[_idx(2, 23)] = {
		"type": CellType.SECRET_WALL, "floor_h": 0.0, "ceil_h": 3.6, "sector_id": 2,
		"wall_mat": MatId.STEEL_PANEL, "floor_mat": MatId.HAZARD_FLOOR, "ceil_mat": MatId.STEEL_PANEL,
		"open_sky": false,
	}
	secret_pos = cell_center(2, 23)
	power_switch_pos = cell_center(4, 22)

	# Sector 4: East Guardhouse & Loading Dock (Roofed building; viewports face yard; powered shutter blocks entry)
	_carve_rect(30, 24, 36, 32, 0.0, 4.2, 4, MatId.CONCRETE_WALL, MatId.FACILITY_FLOOR, MatId.STEEL_PANEL, CellType.FLOOR, false)
	# Glass viewports along x = 29 so player can spot the glowing Keycard inside before restoring power
	for wz in [26, 28]:
		cells[_idx(29, wz)] = {
			"type": CellType.WINDOW, "floor_h": 0.0, "ceil_h": 4.2, "sector_id": 4,
			"wall_mat": MatId.CONCRETE_WALL, "floor_mat": MatId.FACILITY_FLOOR, "ceil_mat": MatId.STEEL_PANEL,
			"open_sky": false,
		}
	# Powered Security Shutter at (29, 30) — requires Auxiliary Breaker Switch in West Generator Shed
	cells[_idx(29, 30)] = {
		"type": CellType.DOOR, "floor_h": 0.0, "ceil_h": 4.2, "sector_id": 4,
		"wall_mat": MatId.STEEL_PANEL, "floor_mat": MatId.HAZARD_FLOOR, "ceil_mat": MatId.STEEL_PANEL,
		"open_sky": false,
	}
	_powered_door_cells[_idx(29, 30)] = true
	key_pos = cell_center(34, 25)

	# Sector 5: Main Blast Gate (N/S passage requiring Power Restored + Perimeter Keycard)
	_carve_rect(18, 20, 20, 24, 0.0, 4.6, 5, MatId.STEEL_PANEL, MatId.HAZARD_FLOOR, MatId.STEEL_PANEL, CellType.FLOOR, false)
	for x in range(18, 21):
		cells[_idx(x, 21)].type = CellType.LOCKED_GATE
	gate_pos = cell_center(19, 21)

	# Sector 6: Entry Airlock (Inside the facility perimeter — transition switch into S1 Outpost Blackspire)
	_carve_rect(15, 13, 23, 19, 0.0, 4.8, 6, MatId.CONCRETE_WALL, MatId.FACILITY_FLOOR, MatId.STEEL_PANEL, CellType.FLOOR, false)
	_carve_rect(18, 13, 20, 15, 0.0, 4.8, 6, MatId.STEEL_PANEL, MatId.HAZARD_FLOOR, MatId.STEEL_PANEL, CellType.FLOOR, false)
	for p in [[16, 17], [22, 17]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR
	exit_pos = cell_center(19, 14)
	boss_pos = exit_pos
	boss_info = {}

	# Tense & sparse exterior infiltration: 7 enemies total (4 Skeleton Warriors + 3 Crypt Hounds)
	enemy_spawns = [
		# Sector 1: 2 Crypt Hounds prowling the fog-shrouded outer yard
		[3, cell_center(17, 29), 1], [3, cell_center(23, 27), 1],
		# Sector 2: 2 Skeleton Warriors guarding the Generator Yard & Shed
		[0, cell_center(9, 28), 2], [0, cell_center(6, 23), 2],
		# Sector 4: 1 Skeleton Warrior + 1 Crypt Hound inside the East Guardhouse
		[0, cell_center(33, 27), 4], [3, cell_center(34, 30), 4],
		# Sector 6: 1 Skeleton Warrior ambushing inside the Entry Airlock
		[0, cell_center(19, 17), 6],
	]

	weapon_spawns = []

	pickup_spawns = [
		[1, cell_center(16, 40)], [2, cell_center(22, 40)],
		[1, cell_center(14, 23)],
		[2, cell_center(1, 22)], [1, cell_center(1, 23)],
		[1, cell_center(31, 25)], [2, cell_center(35, 31)],
		[1, cell_center(16, 15)],
	]

	urn_spawns = [
		[cell_center(16, 38), 1], [cell_center(22, 38), 2],
		[cell_center(12, 33), 1], [cell_center(27, 33), 3],
		[cell_center(8, 31), 1], [cell_center(4, 24), 2],
		[cell_center(31, 31), 3], [cell_center(35, 28), 1],
	]

	trap_spawns = []


func _carve_level_0() -> void:
	# Act I, Surface S1: Outpost Blackspire — bright above-ground military/research facility
	# Sector 0: Open-sky Surface Courtyard (Daylight, 0 enemies — movement & acclimation)
	_carve_rect(4, 33, 13, 40, 0.0, 6.2, 0, MatId.CONCRETE_WALL, MatId.FACILITY_FLOOR, MatId.CONCRETE_WALL, CellType.FLOOR, true)
	_carve_rect(7, 30, 10, 32, 0.0, 3.8, 0, MatId.STEEL_PANEL, MatId.HAZARD_FLOOR, MatId.STEEL_PANEL)
	player_start = cell_center(8, 38) + Vector3(0.5 * CELL_SIZE, 0.05, 0.0)

	# Sector 1: Reception & Security Checkpoint (Bright fluorescents, 0 enemies, "IN CASE OF EMERGENCY" Revolver Box)
	_carve_rect(4, 21, 13, 29, 0.0, 4.2, 1, MatId.CONCRETE_WALL, MatId.FACILITY_FLOOR, MatId.CONCRETE_WALL)
	for p in [[6, 23], [11, 23], [6, 27], [11, 27]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR
	emergency_case_pos = cell_center(8, 25) + Vector3(0.5 * CELL_SIZE, 0.0, 0.0)

	# Sector 2: Research Wing & Containment Lab (Flickering tube, 1st lone Skeleton, Secret maintenance panel)
	_carve_rect(7, 18, 10, 20, 0.0, 3.8, 2, MatId.CONCRETE_WALL, MatId.FACILITY_FLOOR, MatId.CONCRETE_WALL)
	_carve_rect(3, 10, 14, 17, 0.0, 4.6, 2, MatId.CONCRETE_WALL, MatId.FACILITY_FLOOR, MatId.CONCRETE_WALL)
	cells[_idx(6, 13)].type = CellType.PILLAR
	cells[_idx(11, 13)].type = CellType.PILLAR
	_carve_rect(1, 12, 1, 15, 0.0, 3.8, 2, MatId.STEEL_PANEL, MatId.HAZARD_FLOOR, MatId.STEEL_PANEL)
	cells[_idx(2, 13)] = {
		"type": CellType.SECRET_WALL, "floor_h": 0.0, "ceil_h": 3.8, "sector_id": 2,
		"wall_mat": MatId.STEEL_PANEL, "floor_mat": MatId.HAZARD_FLOOR, "ceil_mat": MatId.STEEL_PANEL,
		"open_sky": false,
	}
	secret_pos = cell_center(2, 13)

	# Sector 3: Armory & Firing Corridor (Clean sightlines, 3 enemies, Security Keycard)
	_carve_rect(15, 13, 18, 15, 0.0, 3.8, 3, MatId.CONCRETE_WALL, MatId.FACILITY_FLOOR, MatId.CONCRETE_WALL)
	_carve_rect(19, 10, 29, 18, 0.0, 4.8, 3, MatId.CONCRETE_WALL, MatId.FACILITY_FLOOR, MatId.STEEL_PANEL)
	key_pos = cell_center(27, 11)

	# Sector 4: Power Substation & Breach Corridor (Concrete cracking into ancient stone, emergency red lights, 4 enemies)
	_carve_rect(23, 19, 26, 21, 0.0, 4.0, 4, MatId.STEEL_PANEL, MatId.HAZARD_FLOOR, MatId.STEEL_PANEL)
	_carve_rect(19, 22, 30, 30, 0.0, 5.2, 4, MatId.CONCRETE_WALL, MatId.FACILITY_FLOOR, MatId.STEEL_PANEL)
	_carve_rect(25, 25, 30, 30, 0.0, 5.2, 4, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for p in [[21, 24], [28, 24], [21, 28], [28, 28]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR

	# Sector 5: Excavation Airlock (Locked Blast Gate — N/S passage matching iron_portcullis orientation)
	_carve_rect(23, 31, 25, 34, 0.0, 4.4, 5, MatId.STEEL_PANEL, MatId.HAZARD_FLOOR, MatId.STEEL_PANEL)
	for x in range(23, 26):
		cells[_idx(x, 32)].type = CellType.LOCKED_GATE
	gate_pos = cell_center(24, 32)

	# Sector 6: Excavation Lift Bay (Floodlit dig site, 3 guards, non-boss Descent Lift Switch)
	_carve_rect(19, 35, 30, 41, 0.0, 7.0, 6, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE)
	_carve_rect(22, 39, 26, 41, 0.0, 7.0, 6, MatId.STEEL_PANEL, MatId.HAZARD_FLOOR, MatId.DARK_SLATE)
	for p in [[21, 36], [28, 36]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR
	exit_pos = cell_center(24, 40)
	boss_pos = exit_pos
	boss_info = {}

	# Sparse, back-loaded enemy placement (11 total; 0 in Sectors 0 & 1)
	enemy_spawns = [
		# Sector 2: 1 lone scouting Skeleton Warrior
		[0, cell_center(12, 12), 2],
		# Sector 3: 2 Skeletons + 1 Bone Archer downrange
		[0, cell_center(22, 14), 3], [0, cell_center(26, 15), 3], [1, cell_center(28, 13), 3],
		# Sector 4: 2 Crypt Hounds + 1 Skeleton + 1 Floating Imp
		[3, cell_center(22, 26), 4], [3, cell_center(27, 24), 4], [0, cell_center(27, 29), 4], [4, cell_center(24, 28) + Vector3(0, 1.3, 0), 4],
		# Sector 6: 2 Skeletons + 1 Floating Imp guarding the Descent Lift
		[0, cell_center(21, 38), 6], [0, cell_center(27, 38), 6], [4, cell_center(24, 37) + Vector3(0, 1.5, 0), 6],
	]

	# Revolver inside the "SECURITY // IN CASE OF EMERGENCY" case in Sector 1
	weapon_spawns = [
		[1, emergency_case_pos],
	]

	pickup_spawns = [
		[3, cell_center(6, 36)], [1, cell_center(11, 36)],
		[3, cell_center(5, 25)], [2, cell_center(12, 25)],
		[2, cell_center(1, 13)], [3, cell_center(1, 14)],
		[1, cell_center(20, 16)], [3, cell_center(28, 16)],
		[1, cell_center(20, 29)], [2, cell_center(29, 26)],
		[3, cell_center(20, 39)], [1, cell_center(28, 39)],
	]

	urn_spawns = [
		[cell_center(5, 34), 3], [cell_center(12, 34), 1],
		[cell_center(4, 22), 3], [cell_center(13, 22), 2],
		[cell_center(4, 11), 3], [cell_center(20, 11), 1],
	]
	trap_spawns = []


func _carve_level_1() -> void:
	# Level 1: The Ashen Crypts (classic 7-sector starter dungeon)
	_carve_rect(4, 34, 9, 39, 0.0, 4.6, 0, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE)
	_carve_rect(6, 31, 7, 33, 0.0, 4.2, 0, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE)
	player_start = cell_center(6, 37) + Vector3(0.5 * CELL_SIZE, 0.05, 0.0)

	_carve_rect(3, 20, 14, 30, 0.0, 6.8, 1, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for p in [[5, 22], [12, 22], [5, 25], [12, 25], [5, 28], [12, 28]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR

	_carve_rect(6, 17, 7, 19, 0.0, 4.2, 2, MatId.MOSS_STONE, MatId.MOSS_STONE, MatId.DARK_SLATE)
	_carve_rect(3, 9, 12, 16, 0.0, 5.0, 2, MatId.MOSS_STONE, MatId.MOSS_STONE, MatId.DARK_SLATE)
	cells[_idx(6, 12)].type = CellType.PILLAR
	cells[_idx(9, 12)].type = CellType.PILLAR
	_carve_rect(1, 10, 1, 13, 0.0, 3.8, 2, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	cells[_idx(2, 11)] = {
		"type": CellType.SECRET_WALL, "floor_h": 0.0, "ceil_h": 3.8, "sector_id": 2,
		"wall_mat": MatId.OBSIDIAN_RUNE, "floor_mat": MatId.FLAGSTONE, "ceil_mat": MatId.DARK_SLATE
	}
	secret_pos = cell_center(2, 11)

	_carve_rect(15, 24, 16, 26, 0.0, 5.6, 3, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE)
	_carve_rect(17, 20, 28, 30, -1.8, 7.6, 3, MatId.STONE_BRICK, MatId.LAVA, MatId.DARK_SLATE, CellType.LAVA)
	_carve_rect(17, 24, 28, 26, 0.0, 7.6, 3, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE)
	_carve_rect(22, 21, 23, 23, 0.0, 7.6, 3, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE)
	_carve_rect(19, 20, 26, 21, 0.0, 7.6, 3, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE)
	_carve_rect(13, 12, 22, 14, 0.0, 4.4, 3, MatId.MOSS_STONE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	_carve_rect(21, 15, 23, 19, 0.0, 4.8, 3, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE)

	_carve_rect(29, 24, 29, 26, 0.0, 5.8, 4, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE, CellType.STAIRS_E)
	_carve_rect(30, 24, 30, 26, 0.8, 6.2, 4, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE, CellType.STAIRS_E)
	_carve_rect(31, 20, 40, 32, 1.6, 7.0, 4, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for p in [[33, 22], [38, 22], [33, 29], [38, 29]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR
	key_pos = cell_center(35, 31)

	_carve_rect(34, 19, 36, 19, 0.8, 6.0, 5, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE, CellType.STAIRS_S)
	_carve_rect(34, 18, 36, 18, 0.0, 5.2, 5, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE, CellType.STAIRS_S)
	_carve_rect(34, 14, 36, 17, 0.0, 4.8, 5, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for x in range(34, 37):
		cells[_idx(x, 16)].type = CellType.LOCKED_GATE
	gate_pos = cell_center(35, 16)

	_carve_rect(26, 2, 41, 13, 0.0, 9.2, 6, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	_carve_rect(26, 2, 27, 3, -1.2, 9.2, 6, MatId.OBSIDIAN_RUNE, MatId.LAVA, MatId.DARK_SLATE, CellType.LAVA)
	_carve_rect(40, 2, 41, 3, -1.2, 9.2, 6, MatId.OBSIDIAN_RUNE, MatId.LAVA, MatId.DARK_SLATE, CellType.LAVA)
	_carve_rect(26, 12, 27, 13, -1.2, 9.2, 6, MatId.OBSIDIAN_RUNE, MatId.LAVA, MatId.DARK_SLATE, CellType.LAVA)
	_carve_rect(40, 12, 41, 13, -1.2, 9.2, 6, MatId.OBSIDIAN_RUNE, MatId.LAVA, MatId.DARK_SLATE, CellType.LAVA)
	for p in [[30, 5], [37, 5], [30, 10], [37, 10]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR
	boss_pos = cell_center(33, 6) + Vector3(0.5 * CELL_SIZE, 0.0, 0.0)

	enemy_spawns = [
		[0, cell_center(6, 32), 0],
		[0, cell_center(7, 27), 1], [0, cell_center(10, 24), 1], [1, cell_center(4, 23), 1], [1, cell_center(13, 23), 1],
		[3, cell_center(5, 14), 2], [3, cell_center(10, 14), 2], [3, cell_center(8, 10), 2], [2, cell_center(7, 11), 2],
		[1, cell_center(22, 20), 3], [4, cell_center(20, 23) + Vector3(0, 1.4, 0), 3], [4, cell_center(25, 27) + Vector3(0, 1.4, 0), 3], [4, cell_center(19, 13) + Vector3(0, 1.2, 0), 3],
		[2, cell_center(34, 25), 4], [2, cell_center(37, 28), 4], [0, cell_center(32, 28), 4], [7, cell_center(39, 25), 4], [4, cell_center(35, 29) + Vector3(0, 1.4, 0), 4],
		[4, cell_center(29, 7) + Vector3(0, 1.5, 0), 6], [4, cell_center(38, 7) + Vector3(0, 1.5, 0), 6],
	]
	boss_info = {"arch": 5, "pos": boss_pos, "name": "Pit Fiend, Lord of Ash", "hp_mult": 1.0, "role": "pit_fiend"}
	pickup_spawns = [
		[3, cell_center(8, 29)], [1, cell_center(4, 29)], [1, cell_center(11, 10)],
		[2, cell_center(1, 11)], [3, cell_center(1, 12)], [3, cell_center(22, 22)], [1, cell_center(17, 13)],
		[2, cell_center(39, 21)], [1, cell_center(32, 21)], [3, cell_center(39, 31)],
		[1, cell_center(29, 11)], [3, cell_center(38, 11)], [2, cell_center(33, 3)],
		[2, cell_center(36, 26)], [3, cell_center(7, 13)],
	]
	weapon_spawns = [
		[PlayerExplorer.WeaponId.SHOTGUN, cell_center(8, 26)],
		[PlayerExplorer.WeaponId.CROSSBOW, cell_center(1, 13)],
	]
	urn_spawns = [
		[cell_center(4, 36), 3], [cell_center(9, 36), 1], [cell_center(4, 26), 3], [cell_center(13, 27), 1],
		[cell_center(4, 15), 2], [cell_center(11, 14), 3], [cell_center(20, 21), 1], [cell_center(32, 26), 3],
		[cell_center(39, 27), 1], [cell_center(29, 3), 2],
	]
	trap_spawns = [
		cell_center(6, 31) + Vector3(0.5 * CELL_SIZE, 0, 0),
		cell_center(6, 18) + Vector3(0.5 * CELL_SIZE, 0, 0),
		cell_center(22, 25),
		cell_center(35, 17),
	]


func _carve_level_2() -> void:
	# Level 2: The Sunken Catacombs (mossy cloisters, flooded trenches, east ossuary wing)
	_carve_rect(18, 36, 24, 40, 0.0, 4.6, 0, MatId.MOSS_STONE, MatId.MOSS_STONE, MatId.DARK_SLATE)
	_carve_rect(20, 34, 22, 35, 0.0, 4.4, 0, MatId.MOSS_STONE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	player_start = cell_center(21, 39) + Vector3(0, 0.05, 0)

	_carve_rect(14, 24, 28, 33, 0.0, 6.6, 1, MatId.MOSS_STONE, MatId.MOSS_STONE, MatId.DARK_SLATE)
	for p in [[16, 26], [26, 26], [16, 31], [26, 31], [21, 28]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR

	_carve_rect(12, 27, 13, 29, 0.0, 4.4, 2, MatId.MOSS_STONE, MatId.MOSS_STONE, MatId.DARK_SLATE)
	_carve_rect(4, 23, 11, 33, 0.0, 5.4, 2, MatId.MOSS_STONE, MatId.MOSS_STONE, MatId.DARK_SLATE)
	cells[_idx(7, 26)].type = CellType.PILLAR
	cells[_idx(7, 30)].type = CellType.PILLAR
	_carve_rect(1, 26, 2, 29, 0.0, 4.0, 2, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	cells[_idx(3, 28)] = {"type": CellType.SECRET_WALL, "floor_h": 0.0, "ceil_h": 4.0, "sector_id": 2, "wall_mat": MatId.OBSIDIAN_RUNE, "floor_mat": MatId.FLAGSTONE, "ceil_mat": MatId.DARK_SLATE}
	secret_pos = cell_center(3, 28)

	_carve_rect(29, 27, 29, 29, 0.0, 5.6, 4, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE, CellType.STAIRS_E)
	_carve_rect(30, 27, 30, 29, 0.8, 6.0, 4, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE, CellType.STAIRS_E)
	_carve_rect(31, 22, 40, 34, 1.6, 6.8, 4, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for p in [[33, 24], [38, 24], [33, 31], [38, 31]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR
	key_pos = cell_center(36, 32)

	_carve_rect(15, 16, 27, 23, -1.6, 7.2, 3, MatId.MOSS_STONE, MatId.LAVA, MatId.DARK_SLATE, CellType.LAVA)
	_carve_rect(20, 16, 22, 23, 0.0, 7.2, 3, MatId.MOSS_STONE, MatId.FLAGSTONE, MatId.DARK_SLATE)

	_carve_rect(20, 12, 22, 15, 0.0, 4.8, 5, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for x in range(20, 23):
		cells[_idx(x, 14)].type = CellType.LOCKED_GATE
	gate_pos = cell_center(21, 14)

	_carve_rect(12, 2, 30, 11, 0.0, 8.6, 6, MatId.MOSS_STONE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for p in [[15, 5], [27, 5], [15, 9], [27, 9]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR
	boss_pos = cell_center(21, 5)

	var em := Color(0.28, 0.95, 0.56)
	var wm := Color(1.0, 0.62, 0.24)
	_level_braziers = [[19, 37, em, 16.0], [23, 37, em, 16.0], [17, 28, em, 20.0], [25, 28, em, 20.0], [6, 28, em, 18.0], [35, 28, wm, 20.0], [17, 6, em, 22.0], [25, 6, em, 22.0]]
	_level_fills = [[cell_center(21, 38) + Vector3(0, 3.6, 0), em, 2.6, 18.0], [cell_center(21, 28) + Vector3(0, 5.4, 0), em, 3.8, 28.0], [cell_center(7, 28) + Vector3(0, 4.4, 0), em, 3.0, 22.0], [cell_center(36, 28) + Vector3(0, 5.2, 0), wm, 3.4, 24.0], [cell_center(21, 6) + Vector3(0, 6.8, 0), Color(0.45, 0.95, 0.65), 4.2, 30.0]]
	_level_lava_lights = [cell_center(17, 19), cell_center(25, 19)]

	enemy_spawns = [
		[3, cell_center(21, 35), 0],
		[3, cell_center(18, 30), 1], [3, cell_center(24, 30), 1], [1, cell_center(15, 25), 1], [1, cell_center(27, 25), 1], [0, cell_center(21, 26), 1],
		[2, cell_center(8, 28), 2], [3, cell_center(6, 25), 2], [3, cell_center(9, 31), 2], [1, cell_center(5, 31), 2],
		[4, cell_center(17, 19) + Vector3(0, 1.6, 0), 3], [4, cell_center(25, 19) + Vector3(0, 1.6, 0), 3], [1, cell_center(21, 17), 3],
		[2, cell_center(35, 26), 4], [2, cell_center(37, 30), 4], [7, cell_center(32, 28), 4], [1, cell_center(39, 26), 4], [4, cell_center(36, 24) + Vector3(0, 1.5, 0), 4],
		[3, cell_center(17, 8), 6], [3, cell_center(25, 8), 6], [1, cell_center(14, 4), 6], [1, cell_center(28, 4), 6],
	]
	boss_info = {"arch": 2, "pos": boss_pos, "name": "Catacomb Warden", "hp_mult": 2.9, "role": "warden"}
	pickup_spawns = [
		[3, cell_center(19, 32)], [1, cell_center(23, 32)], [2, cell_center(1, 27)], [3, cell_center(1, 28)],
		[1, cell_center(9, 24)], [3, cell_center(21, 21)], [1, cell_center(32, 23)], [2, cell_center(39, 23)], [3, cell_center(39, 32)],
		[1, cell_center(14, 10)], [3, cell_center(28, 10)], [2, cell_center(21, 3)],
		[2, cell_center(36, 27)], [3, cell_center(21, 30)],
	]
	weapon_spawns = [
		[PlayerExplorer.WeaponId.CROSSBOW, cell_center(7, 27)],
		[PlayerExplorer.WeaponId.MORTAR, cell_center(2, 27)],
	]
	water_zones = [
		[15, 25, 27, 32, 0.0],
		[5, 24, 10, 32, 0.0],
	]
	urn_spawns = [
		[cell_center(19, 39), 3], [cell_center(23, 39), 1], [cell_center(15, 32), 3], [cell_center(27, 32), 1],
		[cell_center(5, 24), 2], [cell_center(10, 32), 3], [cell_center(32, 32), 1], [cell_center(39, 29), 3],
		[cell_center(14, 7), 1], [cell_center(28, 7), 2],
	]
	trap_spawns = [cell_center(21, 34), cell_center(13, 28), cell_center(21, 19), cell_center(21, 15)]


func _carve_level_3() -> void:
	# Level 3: The Obsidian Foundry (volcanic lava bridges & iron crucibles)
	_carve_rect(3, 35, 9, 40, 0.0, 4.8, 0, MatId.FORGED_IRON, MatId.FLAGSTONE, MatId.DARK_SLATE)
	player_start = cell_center(5, 38) + Vector3(0, 0.05, 0)

	_carve_rect(10, 36, 11, 38, 0.0, 4.8, 1, MatId.FORGED_IRON, MatId.FLAGSTONE, MatId.DARK_SLATE)
	_carve_rect(12, 31, 24, 40, -1.6, 7.2, 1, MatId.STONE_BRICK, MatId.LAVA, MatId.DARK_SLATE, CellType.LAVA)
	_carve_rect(12, 35, 24, 38, 0.0, 7.2, 1, MatId.FORGED_IRON, MatId.FLAGSTONE, MatId.DARK_SLATE)
	_carve_rect(17, 31, 19, 40, 0.0, 7.2, 1, MatId.FORGED_IRON, MatId.FLAGSTONE, MatId.DARK_SLATE)

	_carve_rect(25, 35, 26, 37, 0.0, 4.8, 2, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE)
	_carve_rect(27, 30, 38, 40, 0.0, 5.8, 2, MatId.FORGED_IRON, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for p in [[30, 33], [35, 33], [30, 37], [35, 37]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR
	_carve_rect(40, 33, 41, 36, 0.0, 4.2, 2, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	cells[_idx(39, 34)] = {"type": CellType.SECRET_WALL, "floor_h": 0.0, "ceil_h": 4.2, "sector_id": 2, "wall_mat": MatId.OBSIDIAN_RUNE, "floor_mat": MatId.FLAGSTONE, "ceil_mat": MatId.DARK_SLATE}
	secret_pos = cell_center(39, 34)

	_carve_rect(14, 18, 30, 29, -1.8, 8.2, 3, MatId.OBSIDIAN_RUNE, MatId.LAVA, MatId.DARK_SLATE, CellType.LAVA)
	_carve_rect(17, 29, 19, 30, 0.0, 7.2, 3, MatId.FORGED_IRON, MatId.FLAGSTONE, MatId.DARK_SLATE)
	_carve_rect(17, 22, 24, 29, 0.0, 8.2, 3, MatId.FORGED_IRON, MatId.FLAGSTONE, MatId.DARK_SLATE)
	_carve_rect(14, 22, 30, 24, 0.0, 8.2, 3, MatId.FORGED_IRON, MatId.FLAGSTONE, MatId.DARK_SLATE)
	_carve_rect(20, 18, 23, 24, 0.0, 8.2, 3, MatId.FORGED_IRON, MatId.FLAGSTONE, MatId.DARK_SLATE)

	_carve_rect(13, 22, 13, 24, 0.0, 5.8, 4, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE, CellType.STAIRS_W)
	_carve_rect(12, 22, 12, 24, 0.8, 6.2, 4, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE, CellType.STAIRS_W)
	_carve_rect(3, 16, 11, 28, 1.6, 6.8, 4, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for p in [[5, 19], [9, 19], [5, 25], [9, 25]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR
	key_pos = cell_center(5, 17)

	_carve_rect(20, 13, 23, 17, 0.0, 5.0, 5, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for x in range(20, 24):
		cells[_idx(x, 15)].type = CellType.LOCKED_GATE
	gate_pos = cell_center(21, 15) + Vector3(0.5 * CELL_SIZE, 0, 0)

	_carve_rect(12, 2, 32, 12, 0.0, 9.2, 6, MatId.FORGED_IRON, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for lc in [[12, 2, 14, 4], [30, 2, 32, 4], [12, 10, 14, 12], [30, 10, 32, 12]]:
		_carve_rect(lc[0], lc[1], lc[2], lc[3], -1.4, 9.2, 6, MatId.OBSIDIAN_RUNE, MatId.LAVA, MatId.DARK_SLATE, CellType.LAVA)
	for p in [[17, 5], [27, 5], [17, 9], [27, 9]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR
	boss_pos = cell_center(22, 6)

	var hl := Color(1.0, 0.36, 0.08)
	var wm := Color(1.0, 0.60, 0.20)
	_level_braziers = [[7, 37, wm, 16.0], [18, 36, hl, 20.0], [32, 35, wm, 20.0], [21, 23, hl, 22.0], [7, 22, wm, 20.0], [18, 6, hl, 24.0], [26, 6, hl, 24.0]]
	_level_fills = [[cell_center(6, 37) + Vector3(0, 3.6, 0), wm, 2.6, 18.0], [cell_center(18, 36) + Vector3(0, 5.4, 0), hl, 3.6, 26.0], [cell_center(32, 35) + Vector3(0, 4.8, 0), wm, 3.2, 24.0], [cell_center(7, 22) + Vector3(0, 5.2, 0), wm, 3.4, 24.0], [cell_center(22, 6) + Vector3(0, 7.2, 0), hl, 4.4, 30.0]]
	_level_lava_lights = [cell_center(15, 33), cell_center(22, 33), cell_center(16, 20), cell_center(27, 20), cell_center(27, 27)]

	enemy_spawns = [
		[0, cell_center(10, 37), 0],
		[0, cell_center(16, 36), 1], [4, cell_center(14, 33) + Vector3(0, 1.6, 0), 1], [4, cell_center(22, 33) + Vector3(0, 1.6, 0), 1], [1, cell_center(23, 36), 1],
		[2, cell_center(32, 35), 2], [0, cell_center(29, 32), 2], [0, cell_center(36, 38), 2], [3, cell_center(33, 38), 2],
		[4, cell_center(16, 20) + Vector3(0, 1.7, 0), 3], [4, cell_center(27, 20) + Vector3(0, 1.7, 0), 3], [4, cell_center(27, 27) + Vector3(0, 1.7, 0), 3], [1, cell_center(21, 20), 3],
		[2, cell_center(7, 21), 4], [2, cell_center(7, 25), 4], [1, cell_center(4, 22), 4], [7, cell_center(10, 22), 4], [4, cell_center(7, 18) + Vector3(0, 1.6, 0), 4],
		[4, cell_center(16, 7) + Vector3(0, 1.6, 0), 6], [4, cell_center(28, 7) + Vector3(0, 1.6, 0), 6], [7, cell_center(22, 9), 6],
	]
	boss_info = {"arch": 5, "pos": boss_pos, "name": "Ignis, Forge Fiend", "hp_mult": 1.25, "role": "ignis"}
	pickup_spawns = [
		[3, cell_center(13, 36)], [1, cell_center(22, 37)], [2, cell_center(40, 34)], [3, cell_center(40, 35)],
		[1, cell_center(28, 31)], [3, cell_center(21, 23)], [1, cell_center(4, 27)], [2, cell_center(10, 17)], [3, cell_center(10, 27)],
		[1, cell_center(16, 11)], [3, cell_center(28, 11)], [2, cell_center(22, 3)],
		[2, cell_center(7, 22)], [3, cell_center(33, 35)],
	]
	weapon_spawns = [
		[PlayerExplorer.WeaponId.MORTAR, cell_center(21, 25)],
		[PlayerExplorer.WeaponId.MACHINEGUN, cell_center(41, 35)],
	]
	furnace_vents = [
		[cell_center(17, 36), Vector3.UP],
		[cell_center(19, 26), Vector3.UP],
		[cell_center(24, 23), Vector3.UP],
		[cell_center(21, 20), Vector3.UP],
	]
	urn_spawns = [
		[cell_center(4, 36), 3], [cell_center(8, 39), 1], [cell_center(28, 39), 3], [cell_center(37, 31), 1],
		[cell_center(15, 23), 2], [cell_center(28, 23), 3], [cell_center(4, 18), 1], [cell_center(10, 26), 3],
		[cell_center(16, 4), 1], [cell_center(28, 4), 2],
	]
	trap_spawns = [cell_center(11, 37), cell_center(25, 36), cell_center(21, 23), cell_center(21, 16)]


func _carve_level_4() -> void:
	# Level 4: The Ossuary Spire (symmetrical grand Gothic cathedral of bone & arcane obsidian)
	_carve_rect(18, 36, 25, 41, 0.0, 5.2, 0, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	player_start = cell_center(21, 39) + Vector3(0.5 * CELL_SIZE, 0.05, 0)

	_carve_rect(17, 22, 26, 35, 0.0, 8.4, 1, MatId.STONE_BRICK, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for p in [[19, 24], [24, 24], [19, 28], [24, 28], [19, 32], [24, 32]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR

	_carve_rect(15, 26, 16, 28, 0.0, 5.0, 2, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	_carve_rect(4, 22, 14, 32, 0.0, 6.2, 2, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for p in [[7, 25], [11, 25], [7, 29], [11, 29]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR
	_carve_rect(1, 25, 2, 29, 0.0, 4.2, 2, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	cells[_idx(3, 27)] = {"type": CellType.SECRET_WALL, "floor_h": 0.0, "ceil_h": 4.2, "sector_id": 2, "wall_mat": MatId.OBSIDIAN_RUNE, "floor_mat": MatId.FLAGSTONE, "ceil_mat": MatId.DARK_SLATE}
	secret_pos = cell_center(3, 27)

	_carve_rect(27, 26, 27, 28, 0.0, 5.8, 3, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE, CellType.STAIRS_E)
	_carve_rect(28, 26, 28, 28, 0.8, 6.2, 3, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE, CellType.STAIRS_E)
	_carve_rect(29, 22, 39, 32, 1.6, 7.2, 3, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for p in [[32, 25], [36, 25], [32, 29], [36, 29]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR
	key_pos = cell_center(38, 27)

	_carve_rect(15, 15, 28, 21, -1.8, 8.2, 4, MatId.OBSIDIAN_RUNE, MatId.LAVA, MatId.DARK_SLATE, CellType.LAVA)
	_carve_rect(20, 15, 23, 21, 0.0, 8.2, 4, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)

	_carve_rect(20, 12, 23, 14, 0.0, 5.2, 5, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for x in range(20, 24):
		cells[_idx(x, 13)].type = CellType.LOCKED_GATE
	gate_pos = cell_center(21, 13) + Vector3(0.5 * CELL_SIZE, 0, 0)

	_carve_rect(11, 2, 32, 11, 0.0, 9.6, 6, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for p in [[15, 5], [28, 5], [15, 9], [28, 9]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR
	boss_pos = cell_center(21, 5) + Vector3(0.5 * CELL_SIZE, 0, 0)

	var arc := Color(0.68, 0.34, 1.0)
	var wm := Color(1.0, 0.62, 0.28)
	_level_braziers = [[19, 38, arc, 18.0], [24, 38, arc, 18.0], [20, 30, arc, 20.0], [23, 26, arc, 20.0], [9, 27, arc, 20.0], [34, 27, wm, 20.0], [17, 6, arc, 24.0], [26, 6, arc, 24.0]]
	_level_fills = [[cell_center(21, 38) + Vector3(0, 4.0, 0), arc, 2.8, 18.0], [cell_center(21, 28) + Vector3(0, 6.4, 0), arc, 3.8, 28.0], [cell_center(9, 27) + Vector3(0, 5.0, 0), arc, 3.2, 24.0], [cell_center(34, 27) + Vector3(0, 5.4, 0), wm, 3.4, 24.0], [cell_center(21, 6) + Vector3(0, 7.6, 0), arc, 4.4, 32.0]]
	_level_lava_lights = [cell_center(17, 18), cell_center(26, 18)]

	enemy_spawns = [
		[1, cell_center(21, 35), 0],
		[0, cell_center(20, 30), 1], [0, cell_center(23, 30), 1], [1, cell_center(18, 25), 1], [1, cell_center(25, 25), 1], [4, cell_center(21, 26) + Vector3(0, 1.6, 0), 1],
		[2, cell_center(9, 27), 2], [1, cell_center(6, 23), 2], [1, cell_center(12, 31), 2], [3, cell_center(9, 24), 2], [3, cell_center(9, 30), 2],
		[2, cell_center(34, 27), 3], [0, cell_center(31, 24), 3], [7, cell_center(31, 30), 3], [1, cell_center(37, 24), 3], [4, cell_center(35, 29) + Vector3(0, 1.6, 0), 3],
		[4, cell_center(17, 18) + Vector3(0, 1.7, 0), 4], [4, cell_center(26, 18) + Vector3(0, 1.7, 0), 4], [1, cell_center(21, 16), 4],
		[1, cell_center(14, 4), 6], [1, cell_center(29, 4), 6], [7, cell_center(18, 8), 6], [4, cell_center(25, 8) + Vector3(0, 1.6, 0), 6],
	]
	boss_info = {"arch": 5, "pos": boss_pos, "name": "The Bone Archon", "hp_mult": 1.45, "role": "archon"}
	pickup_spawns = [
		[3, cell_center(18, 34)], [1, cell_center(25, 34)], [2, cell_center(1, 26)], [3, cell_center(1, 28)],
		[1, cell_center(5, 31)], [3, cell_center(21, 20)], [1, cell_center(30, 23)], [2, cell_center(38, 23)], [3, cell_center(38, 31)],
		[1, cell_center(13, 10)], [3, cell_center(30, 10)], [2, cell_center(21, 3)],
		[2, cell_center(34, 27)], [3, cell_center(21, 31)],
	]
	weapon_spawns = [
		[PlayerExplorer.WeaponId.MACHINEGUN, cell_center(9, 27)],
		[PlayerExplorer.WeaponId.ASTRAL_STAFF, cell_center(2, 27)],
	]
	jump_pads = [
		[cell_center(21, 32), 13.5],
		[cell_center(12, 27), 13.5],
		[cell_center(17, 7), 13.5],
		[cell_center(26, 7), 13.5],
	]
	urn_spawns = [
		[cell_center(19, 40), 3], [cell_center(24, 40), 1], [cell_center(18, 33), 3], [cell_center(25, 33), 1],
		[cell_center(5, 23), 2], [cell_center(13, 31), 3], [cell_center(30, 31), 1], [cell_center(38, 24), 3],
		[cell_center(13, 6), 1], [cell_center(30, 6), 2],
	]
	trap_spawns = [cell_center(21, 34), cell_center(15, 27), cell_center(21, 18), cell_center(21, 14)]


func _carve_level_5() -> void:
	# Level 5: The Throne of Ash & Iron (Final Citadel & Colossal Malakor Boss Arena)
	_carve_rect(18, 37, 25, 41, 0.0, 5.4, 0, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	player_start = cell_center(21, 40) + Vector3(0.5 * CELL_SIZE, 0.05, 0)

	_carve_rect(14, 27, 29, 36, 0.0, 8.8, 1, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for p in [[17, 29], [26, 29], [17, 34], [26, 34]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR

	_carve_rect(12, 30, 13, 32, 0.0, 5.0, 2, MatId.FORGED_IRON, MatId.FLAGSTONE, MatId.DARK_SLATE)
	_carve_rect(4, 28, 11, 34, 0.0, 5.8, 2, MatId.FORGED_IRON, MatId.FLAGSTONE, MatId.DARK_SLATE)
	_carve_rect(1, 29, 2, 33, 0.0, 4.4, 2, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	cells[_idx(3, 31)] = {"type": CellType.SECRET_WALL, "floor_h": 0.0, "ceil_h": 4.4, "sector_id": 2, "wall_mat": MatId.OBSIDIAN_RUNE, "floor_mat": MatId.FLAGSTONE, "ceil_mat": MatId.DARK_SLATE}
	secret_pos = cell_center(3, 31)

	_carve_rect(30, 30, 31, 32, 0.0, 5.0, 3, MatId.FORGED_IRON, MatId.FLAGSTONE, MatId.DARK_SLATE)
	_carve_rect(32, 28, 39, 34, 0.0, 5.8, 3, MatId.FORGED_IRON, MatId.FLAGSTONE, MatId.DARK_SLATE)
	key_pos = cell_center(37, 31)

	_carve_rect(10, 18, 33, 26, -2.0, 9.2, 4, MatId.OBSIDIAN_RUNE, MatId.LAVA, MatId.DARK_SLATE, CellType.LAVA)
	_carve_rect(19, 18, 24, 26, 0.0, 9.2, 4, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)

	_carve_rect(20, 15, 23, 17, 0.0, 5.4, 5, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for x in range(20, 24):
		cells[_idx(x, 16)].type = CellType.LOCKED_GATE
	gate_pos = cell_center(21, 16) + Vector3(0.5 * CELL_SIZE, 0, 0)

	_carve_rect(8, 2, 35, 14, 0.0, 11.2, 6, MatId.OBSIDIAN_RUNE, MatId.FLAGSTONE, MatId.DARK_SLATE)
	for lc in [[8, 2, 10, 4], [33, 2, 35, 4], [8, 12, 10, 14], [33, 12, 35, 14]]:
		_carve_rect(lc[0], lc[1], lc[2], lc[3], -1.6, 11.2, 6, MatId.OBSIDIAN_RUNE, MatId.LAVA, MatId.DARK_SLATE, CellType.LAVA)
	for p in [[14, 5], [29, 5], [14, 11], [29, 11], [19, 11], [24, 11]]:
		cells[_idx(p[0], p[1])].type = CellType.PILLAR
	boss_pos = cell_center(21, 6) + Vector3(0.5 * CELL_SIZE, 0, 0)

	var cr := Color(1.0, 0.22, 0.08)
	var gd := Color(1.0, 0.68, 0.22)
	_level_braziers = [[19, 39, cr, 18.0], [24, 39, cr, 18.0], [19, 31, cr, 22.0], [24, 31, cr, 22.0], [7, 31, gd, 18.0], [36, 31, gd, 18.0], [16, 6, cr, 26.0], [27, 6, cr, 26.0], [16, 10, cr, 24.0], [27, 10, cr, 24.0]]
	_level_fills = [[cell_center(21, 39) + Vector3(0, 4.2, 0), cr, 2.8, 20.0], [cell_center(21, 31) + Vector3(0, 6.8, 0), cr, 4.0, 30.0], [cell_center(7, 31) + Vector3(0, 4.6, 0), gd, 3.0, 22.0], [cell_center(36, 31) + Vector3(0, 4.6, 0), gd, 3.0, 22.0], [cell_center(21, 7) + Vector3(0, 9.0, 0), Color(1.0, 0.42, 0.28), 5.0, 38.0]]
	_level_lava_lights = [cell_center(14, 22), cell_center(29, 22), cell_center(9, 3), cell_center(34, 3)]

	enemy_spawns = [
		[0, cell_center(21, 36), 0],
		[2, cell_center(19, 31), 1], [2, cell_center(24, 31), 1], [1, cell_center(16, 28), 1], [1, cell_center(27, 28), 1], [3, cell_center(21, 33), 1],
		[0, cell_center(7, 30), 2], [0, cell_center(7, 32), 2], [1, cell_center(5, 31), 2],
		[2, cell_center(35, 31), 3], [3, cell_center(34, 29), 3], [7, cell_center(34, 33), 3], [4, cell_center(37, 31) + Vector3(0, 1.6, 0), 3],
		[4, cell_center(15, 22) + Vector3(0, 1.8, 0), 4], [4, cell_center(28, 22) + Vector3(0, 1.8, 0), 4], [1, cell_center(21, 20), 4], [7, cell_center(22, 23), 4],
		[4, cell_center(13, 8) + Vector3(0, 1.8, 0), 6], [4, cell_center(30, 8) + Vector3(0, 1.8, 0), 6],
	]
	boss_info = {"arch": 6, "pos": boss_pos, "name": "Malakor, the Ashen Overlord", "hp_mult": 1.0, "role": "malakor"}
	pickup_spawns = [
		[3, cell_center(19, 38)], [2, cell_center(24, 38)], [2, cell_center(1, 30)], [3, cell_center(1, 32)],
		[1, cell_center(5, 29)], [3, cell_center(5, 33)], [1, cell_center(38, 29)], [3, cell_center(38, 33)],
		[1, cell_center(12, 10)], [3, cell_center(31, 10)], [2, cell_center(21, 13)], [1, cell_center(12, 5)], [3, cell_center(31, 5)],
		[2, cell_center(2, 31)], [3, cell_center(21, 33)],
	]
	weapon_spawns = [
		[PlayerExplorer.WeaponId.ASTRAL_STAFF, cell_center(35, 31)],
	]
	furnace_vents = [
		[cell_center(20, 22), Vector3.UP],
		[cell_center(23, 22), Vector3.UP],
	]
	jump_pads = [
		[cell_center(17, 9), 13.5],
		[cell_center(26, 9), 13.5],
	]
	urn_spawns = [
		[cell_center(18, 40), 3], [cell_center(25, 40), 1], [cell_center(15, 35), 3], [cell_center(28, 35), 1],
		[cell_center(6, 29), 2], [cell_center(36, 33), 3], [cell_center(11, 8), 1], [cell_center(32, 8), 3],
		[cell_center(16, 3), 1], [cell_center(27, 3), 2],
	]
	trap_spawns = [cell_center(21, 35), cell_center(21, 24), cell_center(21, 20), cell_center(21, 17)]


func _place_lava_escape_ramps() -> void:
	# Flood-fill every connected lava basin and carve 1-2 stone escape ramps so
	# falling into any lava pit or chasm always has a clear climb-out route.
	var visited: Dictionary = {}
	var dirs: Array = [[1, 0], [-1, 0], [0, 1], [0, -1]]

	for gz in GRID_H:
		for gx in GRID_W:
			var start_idx := _idx(gx, gz)
			if visited.has(start_idx) or cells[start_idx].type != CellType.LAVA:
				continue

			# BFS to collect this connected lava pool
			var pool: Array = []
			var queue: Array = [[gx, gz]]
			visited[start_idx] = true
			while not queue.is_empty():
				var cur: Array = queue.pop_front()
				var cx: int = cur[0]
				var cz: int = cur[1]
				pool.append(cur)
				for d in dirs:
					var nx: int = cx + int(d[0])
					var nz: int = cz + int(d[1])
					if not _in_bounds(nx, nz):
						continue
					var nidx := _idx(nx, nz)
					if not visited.has(nidx) and cells[nidx].type == CellType.LAVA:
						visited[nidx] = true
						queue.append([nx, nz])

			# Collect candidate ramp placements on lava cells bordering a walkable FLOOR ledge
			var preferred: Array = []
			var fallback: Array = []
			for pt in pool:
				var lx: int = pt[0]
				var lz: int = pt[1]
				var lc: Dictionary = cells[_idx(lx, lz)]
				var lfy: float = float(lc.floor_h)
				for d in dirs:
					var dx: int = int(d[0])
					var dz: int = int(d[1])
					var tx: int = lx + dx
					var tz: int = lz + dz
					if not _in_bounds(tx, tz):
						continue
					var tc: Dictionary = cells[_idx(tx, tz)]
					if tc.type != CellType.FLOOR or float(tc.floor_h) <= lfy + 0.15:
						continue
					var bx: int = lx - dx
					var bz: int = lz - dz
					var clear_entry: bool = _in_bounds(bx, bz) and cells[_idx(bx, bz)].type == CellType.LAVA
					var cand := {"gx": lx, "gz": lz, "dx": dx, "dz": dz, "top_y": float(tc.floor_h)}
					if clear_entry:
						preferred.append(cand)
					else:
						fallback.append(cand)

			var cands: Array = preferred if not preferred.is_empty() else fallback
			if cands.is_empty():
				continue

			# Pick 1 ramp for small/medium pools, or 2 ramps on opposite ends for large chasms
			var first: Dictionary = cands[0]
			lava_ramps[_idx(int(first.gx), int(first.gz))] = {
				"dx": int(first.dx), "dz": int(first.dz), "top_y": float(first.top_y)
			}
			if pool.size() >= 14 and cands.size() > 1:
				var best_far: Dictionary = {}
				var best_d2 := -1
				for c in cands:
					var cd: Dictionary = c
					var cgx: int = int(cd.gx)
					var cgz: int = int(cd.gz)
					if cgx == int(first.gx) and cgz == int(first.gz):
						continue
					var d2: int = (cgx - int(first.gx)) * (cgx - int(first.gx)) + (cgz - int(first.gz)) * (cgz - int(first.gz))
					if d2 > best_d2:
						best_d2 = d2
						best_far = cd
				if not best_far.is_empty() and best_d2 >= 9:
					lava_ramps[_idx(int(best_far.gx), int(best_far.gz))] = {
						"dx": int(best_far.dx), "dz": int(best_far.dz), "top_y": float(best_far.top_y)
					}


func _add_quad_cw(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	st.set_normal(n)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)


func _add_tri_cw(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	st.set_normal(n)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


func _extrude_world_geometry() -> void:
	var builders: Dictionary = {}
	for mid in _materials.keys():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		builders[mid] = st

	# Smooth collision ramp builder for stairs so CharacterBody3D glides effortlessly
	var col_faces := PackedVector3Array()
	var nav_faces := PackedVector3Array()
	var clerestory_glass_st := SurfaceTool.new()
	clerestory_glass_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var clerestory_count := [0]
	var is_true_exterior := func(gx0: int, gz0: int, dx: int, dz: int) -> bool:
		var k := 1
		while true:
			var tx := gx0 + k * dx
			var tz := gz0 + k * dz
			if not _in_bounds(tx, tz):
				return true
			if cells[_idx(tx, tz)].type != CellType.SOLID:
				return false
			# Check side-cone for first 4 cells so oblique glances never see an adjacent room backface
			if k <= 4:
				for side: int in [-1, 1]:
					var sx: int = tx + side * (-dz)
					var sz: int = tz + side * dx
					if _in_bounds(sx, sz) and cells[_idx(sx, sz)].type != CellType.SOLID:
						return false
			k += 1
		return true
	var add_col_quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		col_faces.append(a); col_faces.append(b); col_faces.append(c)
		col_faces.append(a); col_faces.append(c); col_faces.append(d)
	var add_col_tri := func(a: Vector3, b: Vector3, c: Vector3) -> void:
		col_faces.append(a); col_faces.append(b); col_faces.append(c)
	var add_nav_quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		nav_faces.append(a); nav_faces.append(b); nav_faces.append(c)
		nav_faces.append(a); nav_faces.append(c); nav_faces.append(d)

	for gz in GRID_H:
		for gx in GRID_W:
			var cidx := _idx(gx, gz)
			var c: Dictionary = cells[cidx]
			if c.type == CellType.SOLID:
				continue
			var x0 := gx * CELL_SIZE
			var x1 := (gx + 1) * CELL_SIZE
			var z0 := gz * CELL_SIZE
			var z1 := (gz + 1) * CELL_SIZE
			var fy: float = c.floor_h
			var cy: float = c.ceil_h

			# Floor / Stairs / Lava Escape Ramps
			var is_stair: bool = c.type in [CellType.STAIRS_N, CellType.STAIRS_S, CellType.STAIRS_E, CellType.STAIRS_W]
			var stair_rise := 0.8
			var stair_tx := -999
			var stair_tz := -999
			if is_stair:
				if c.type == CellType.STAIRS_E: stair_tx = gx + 1; stair_tz = gz
				elif c.type == CellType.STAIRS_W: stair_tx = gx - 1; stair_tz = gz
				elif c.type == CellType.STAIRS_S: stair_tx = gx; stair_tz = gz + 1
				elif c.type == CellType.STAIRS_N: stair_tx = gx; stair_tz = gz - 1
				if _in_bounds(stair_tx, stair_tz):
					var dest_c: Dictionary = cells[_idx(stair_tx, stair_tz)]
					if dest_c.type != CellType.SOLID:
						var diff: float = float(dest_c.floor_h) - fy
						if diff > 0.15 and diff <= 2.45:
							stair_rise = diff

			var fmat_id: int = MatId.LAVA if c.type == CellType.LAVA else (
				MatId.WET_ASPHALT if (int(c.floor_mat) == MatId.FACILITY_FLOOR and bool(c.get("open_sky", false))) else int(c.floor_mat)
			)
			var floor_st: SurfaceTool = builders[fmat_id]
			if is_stair:
				var steps := clampi(int(round(stair_rise / 0.16)), 4, 15)
				var rise := stair_rise / float(steps)
				for s in steps:
					var t0 := float(s) / float(steps)
					var t1 := float(s + 1) / float(steps)
					var y_bot := fy + s * rise
					var y_top := fy + (s + 1) * rise
					var sx0 := x0; var sx1 := x1; var sz0 := z0; var sz1 := z1
					if c.type == CellType.STAIRS_E:
						sx0 = lerpf(x0, x1, t0); sx1 = lerpf(x0, x1, t1)
						_add_quad_cw(floor_st, Vector3(sx0, y_bot, z0), Vector3(sx0, y_top, z0), Vector3(sx0, y_top, z1), Vector3(sx0, y_bot, z1), Vector3(-1, 0, 0))
					elif c.type == CellType.STAIRS_W:
						sx1 = lerpf(x1, x0, t0); sx0 = lerpf(x1, x0, t1)
						_add_quad_cw(floor_st, Vector3(sx1, y_bot, z1), Vector3(sx1, y_top, z1), Vector3(sx1, y_top, z0), Vector3(sx1, y_bot, z0), Vector3(1, 0, 0))
					elif c.type == CellType.STAIRS_S:
						sz0 = lerpf(z0, z1, t0); sz1 = lerpf(z0, z1, t1)
						_add_quad_cw(floor_st, Vector3(x1, y_bot, sz0), Vector3(x1, y_top, sz0), Vector3(x0, y_top, sz0), Vector3(x0, y_bot, sz0), Vector3(0, 0, -1))
					elif c.type == CellType.STAIRS_N:
						sz1 = lerpf(z1, z0, t0); sz0 = lerpf(z1, z0, t1)
						_add_quad_cw(floor_st, Vector3(x0, y_bot, sz1), Vector3(x0, y_top, sz1), Vector3(x1, y_top, sz1), Vector3(x1, y_bot, sz1), Vector3(0, 0, 1))
					_add_quad_cw(floor_st, Vector3(sx0, y_top, sz0), Vector3(sx1, y_top, sz0), Vector3(sx1, y_top, sz1), Vector3(sx0, y_top, sz1), Vector3.UP)
				# Solid side skirts & smooth collision ramp for stairs
				var side_st: SurfaceTool = builders[c.wall_mat]
				if c.type == CellType.STAIRS_E:
					add_col_quad.call(Vector3(x0, fy, z0), Vector3(x1, fy + stair_rise, z0), Vector3(x1, fy + stair_rise, z1), Vector3(x0, fy, z1))
					add_nav_quad.call(Vector3(x0, fy, z0), Vector3(x1, fy + stair_rise, z0), Vector3(x1, fy + stair_rise, z1), Vector3(x0, fy, z1))
					_add_tri_cw(side_st, Vector3(x1, fy, z0), Vector3(x1, fy + stair_rise, z0), Vector3(x0, fy, z0), Vector3(0, 0, -1))
					add_col_tri.call(Vector3(x1, fy, z0), Vector3(x1, fy + stair_rise, z0), Vector3(x0, fy, z0))
					_add_tri_cw(side_st, Vector3(x0, fy, z1), Vector3(x1, fy + stair_rise, z1), Vector3(x1, fy, z1), Vector3(0, 0, 1))
					add_col_tri.call(Vector3(x0, fy, z1), Vector3(x1, fy + stair_rise, z1), Vector3(x1, fy, z1))
				elif c.type == CellType.STAIRS_W:
					add_col_quad.call(Vector3(x0, fy + stair_rise, z0), Vector3(x1, fy, z0), Vector3(x1, fy, z1), Vector3(x0, fy + stair_rise, z1))
					add_nav_quad.call(Vector3(x0, fy + stair_rise, z0), Vector3(x1, fy, z0), Vector3(x1, fy, z1), Vector3(x0, fy + stair_rise, z1))
					_add_tri_cw(side_st, Vector3(x1, fy, z0), Vector3(x0, fy + stair_rise, z0), Vector3(x0, fy, z0), Vector3(0, 0, -1))
					add_col_tri.call(Vector3(x1, fy, z0), Vector3(x0, fy + stair_rise, z0), Vector3(x0, fy, z0))
					_add_tri_cw(side_st, Vector3(x0, fy, z1), Vector3(x0, fy + stair_rise, z1), Vector3(x1, fy, z1), Vector3(0, 0, 1))
					add_col_tri.call(Vector3(x0, fy, z1), Vector3(x0, fy + stair_rise, z1), Vector3(x1, fy, z1))
				elif c.type == CellType.STAIRS_S:
					add_col_quad.call(Vector3(x0, fy, z0), Vector3(x1, fy, z0), Vector3(x1, fy + stair_rise, z1), Vector3(x0, fy + stair_rise, z1))
					add_nav_quad.call(Vector3(x0, fy, z0), Vector3(x1, fy, z0), Vector3(x1, fy + stair_rise, z1), Vector3(x0, fy + stair_rise, z1))
					_add_tri_cw(side_st, Vector3(x0, fy, z0), Vector3(x0, fy + stair_rise, z1), Vector3(x0, fy, z1), Vector3(-1, 0, 0))
					add_col_tri.call(Vector3(x0, fy, z0), Vector3(x0, fy + stair_rise, z1), Vector3(x0, fy, z1))
					_add_tri_cw(side_st, Vector3(x1, fy, z1), Vector3(x1, fy + stair_rise, z1), Vector3(x1, fy, z0), Vector3(1, 0, 0))
					add_col_tri.call(Vector3(x1, fy, z1), Vector3(x1, fy + stair_rise, z1), Vector3(x1, fy, z0))
				elif c.type == CellType.STAIRS_N:
					add_col_quad.call(Vector3(x0, fy + stair_rise, z0), Vector3(x1, fy + stair_rise, z0), Vector3(x1, fy, z1), Vector3(x0, fy, z1))
					add_nav_quad.call(Vector3(x0, fy + stair_rise, z0), Vector3(x1, fy + stair_rise, z0), Vector3(x1, fy, z1), Vector3(x0, fy, z1))
					_add_tri_cw(side_st, Vector3(x0, fy, z0), Vector3(x0, fy + stair_rise, z0), Vector3(x0, fy, z1), Vector3(-1, 0, 0))
					add_col_tri.call(Vector3(x0, fy, z0), Vector3(x0, fy + stair_rise, z0), Vector3(x0, fy, z1))
					_add_tri_cw(side_st, Vector3(x1, fy, z1), Vector3(x1, fy + stair_rise, z0), Vector3(x1, fy, z0), Vector3(1, 0, 0))
					add_col_tri.call(Vector3(x1, fy, z1), Vector3(x1, fy + stair_rise, z0), Vector3(x1, fy, z0))
			elif c.type == CellType.LAVA and lava_ramps.has(cidx):
				# Sloped stone escape ramp rising from magma floor up to the adjacent ledge
				var rinfo: Dictionary = lava_ramps[cidx]
				var rdx: int = int(rinfo.dx)
				var rdz: int = int(rinfo.dz)
				var top_y: float = float(rinfo.top_y)
				var ramp_top_st: SurfaceTool = builders[MatId.FLAGSTONE]
				var ramp_side_st: SurfaceTool = builders[MatId.STONE_BRICK]
				var rise_h := top_y - fy
				if rdx == 1:
					var rn := Vector3(-rise_h, CELL_SIZE, 0.0).normalized()
					var ra := Vector3(x0, fy, z0); var rb := Vector3(x1, top_y, z0)
					var rc := Vector3(x1, top_y, z1); var rd := Vector3(x0, fy, z1)
					_add_quad_cw(ramp_top_st, ra, rb, rc, rd, rn)
					add_col_quad.call(ra, rb, rc, rd)
					_add_tri_cw(ramp_side_st, Vector3(x1, fy, z0), Vector3(x1, top_y, z0), Vector3(x0, fy, z0), Vector3(0, 0, -1))
					add_col_tri.call(Vector3(x1, fy, z0), Vector3(x1, top_y, z0), Vector3(x0, fy, z0))
					_add_tri_cw(ramp_side_st, Vector3(x0, fy, z1), Vector3(x1, top_y, z1), Vector3(x1, fy, z1), Vector3(0, 0, 1))
					add_col_tri.call(Vector3(x0, fy, z1), Vector3(x1, top_y, z1), Vector3(x1, fy, z1))
				elif rdx == -1:
					var rn := Vector3(rise_h, CELL_SIZE, 0.0).normalized()
					var ra := Vector3(x0, top_y, z0); var rb := Vector3(x1, fy, z0)
					var rc := Vector3(x1, fy, z1); var rd := Vector3(x0, top_y, z1)
					_add_quad_cw(ramp_top_st, ra, rb, rc, rd, rn)
					add_col_quad.call(ra, rb, rc, rd)
					_add_tri_cw(ramp_side_st, Vector3(x1, fy, z0), Vector3(x0, top_y, z0), Vector3(x0, fy, z0), Vector3(0, 0, -1))
					add_col_tri.call(Vector3(x1, fy, z0), Vector3(x0, top_y, z0), Vector3(x0, fy, z0))
					_add_tri_cw(ramp_side_st, Vector3(x0, fy, z1), Vector3(x0, top_y, z1), Vector3(x1, fy, z1), Vector3(0, 0, 1))
					add_col_tri.call(Vector3(x0, fy, z1), Vector3(x0, top_y, z1), Vector3(x1, fy, z1))
				elif rdz == 1:
					var rn := Vector3(0.0, CELL_SIZE, -rise_h).normalized()
					var ra := Vector3(x0, fy, z0); var rb := Vector3(x1, fy, z0)
					var rc := Vector3(x1, top_y, z1); var rd := Vector3(x0, top_y, z1)
					_add_quad_cw(ramp_top_st, ra, rb, rc, rd, rn)
					add_col_quad.call(ra, rb, rc, rd)
					_add_tri_cw(ramp_side_st, Vector3(x0, fy, z0), Vector3(x0, top_y, z1), Vector3(x0, fy, z1), Vector3(-1, 0, 0))
					add_col_tri.call(Vector3(x0, fy, z0), Vector3(x0, top_y, z1), Vector3(x0, fy, z1))
					_add_tri_cw(ramp_side_st, Vector3(x1, fy, z1), Vector3(x1, top_y, z1), Vector3(x1, fy, z0), Vector3(1, 0, 0))
					add_col_tri.call(Vector3(x1, fy, z1), Vector3(x1, top_y, z1), Vector3(x1, fy, z0))
				elif rdz == -1:
					var rn := Vector3(0.0, CELL_SIZE, rise_h).normalized()
					var ra := Vector3(x0, top_y, z0); var rb := Vector3(x1, top_y, z0)
					var rc := Vector3(x1, fy, z1); var rd := Vector3(x0, fy, z1)
					_add_quad_cw(ramp_top_st, ra, rb, rc, rd, rn)
					add_col_quad.call(ra, rb, rc, rd)
					_add_tri_cw(ramp_side_st, Vector3(x0, fy, z0), Vector3(x0, top_y, z0), Vector3(x0, fy, z1), Vector3(-1, 0, 0))
					add_col_tri.call(Vector3(x0, fy, z0), Vector3(x0, top_y, z0), Vector3(x0, fy, z1))
					_add_tri_cw(ramp_side_st, Vector3(x1, fy, z1), Vector3(x1, top_y, z0), Vector3(x1, fy, z0), Vector3(1, 0, 0))
					add_col_tri.call(Vector3(x1, fy, z1), Vector3(x1, top_y, z0), Vector3(x1, fy, z0))
			elif c.type == CellType.LAVA:
				# Subdivide lava surface (4x4 per cell) so 3D magma swells undulate smoothly
				var sub := 4
				for sz in sub:
					for sx in sub:
						var lx0 := lerpf(x0, x1, float(sx) / float(sub))
						var lx1 := lerpf(x0, x1, float(sx + 1) / float(sub))
						var lz0 := lerpf(z0, z1, float(sz) / float(sub))
						var lz1 := lerpf(z0, z1, float(sz + 1) / float(sub))
						_add_quad_cw(floor_st, Vector3(lx0, fy, lz0), Vector3(lx1, fy, lz0), Vector3(lx1, fy, lz1), Vector3(lx0, fy, lz1), Vector3.UP)
				add_col_quad.call(Vector3(x0, fy, z0), Vector3(x1, fy, z0), Vector3(x1, fy, z1), Vector3(x0, fy, z1))
			else:
				var fa := Vector3(x0, fy, z0); var fb := Vector3(x1, fy, z0)
				var fc := Vector3(x1, fy, z1); var fd := Vector3(x0, fy, z1)
				_add_quad_cw(floor_st, fa, fb, fc, fd, Vector3.UP)
				add_col_quad.call(fa, fb, fc, fd)
				if c.type != CellType.PILLAR and c.type != CellType.WINDOW:
					add_nav_quad.call(fa, fb, fc, fd)

			# Ceiling (skipped on open_sky exterior courtyard cells)
			if not bool(c.get("open_sky", false)):
				var ceil_st: SurfaceTool = builders[c.ceil_mat]
				_add_quad_cw(ceil_st, Vector3(x0, cy, z1), Vector3(x1, cy, z1), Vector3(x1, cy, z0), Vector3(x0, cy, z0), Vector3.DOWN)
				add_col_quad.call(Vector3(x0, cy, z1), Vector3(x1, cy, z1), Vector3(x1, cy, z0), Vector3(x0, cy, z0))

			# Adjacent walls (N, S, W, E) + Theme-Aware Baseboards, Ceiling Cornices & 45° Corner Buttresses
			var wall_st: SurfaceTool = builders[c.wall_mat]
			var trim_mid: int = MatId.STEEL_PANEL if is_facility_theme() else MatId.OBSIDIAN_RUNE
			var trim_st: SurfaceTool = builders[trim_mid]
			var is_open := bool(c.get("open_sky", false))
			var check_wall := func(nx: int, nz: int, p0: Vector3, p1: Vector3, n: Vector3) -> void:
				var solid_n: bool = (not _in_bounds(nx, nz)) or cells[_idx(nx, nz)].type == CellType.SOLID
				if solid_n:
					var wa := Vector3(p0.x, fy, p0.z); var wb := Vector3(p0.x, cy, p0.z)
					var wc := Vector3(p1.x, cy, p1.z); var wd := Vector3(p1.x, fy, p1.z)
					add_col_quad.call(wa, wb, wc, wd)
					var make_clerestory := false
					var wy0 := maxf(fy + 2.25, cy - 1.45)
					var wy1 := cy - 0.34
					if is_facility_theme() and not is_open and c.type == CellType.FLOOR and (cy - fy) >= 3.4 and (wy1 - wy0) >= 0.72 and ((gx + gz) % 2 == 0):
						if is_true_exterior.call(gx, gz, nx - gx, nz - gz):
							make_clerestory = true
					if make_clerestory:
						clerestory_count[0] += 1
						var w_dir := (p1 - p0).normalized()
						var mx := 0.55
						var q0 := p0 + w_dir * mx
						var q1 := p1 - w_dir * mx
						# Lower wall, upper lintel, and left/right jambs around rectangular opening
						_add_quad_cw(wall_st, Vector3(p0.x, fy, p0.z), Vector3(p0.x, wy0, p0.z), Vector3(p1.x, wy0, p1.z), Vector3(p1.x, fy, p1.z), n)
						_add_quad_cw(wall_st, Vector3(p0.x, wy1, p0.z), Vector3(p0.x, cy, p0.z), Vector3(p1.x, cy, p1.z), Vector3(p1.x, wy1, p1.z), n)
						_add_quad_cw(wall_st, Vector3(p0.x, wy0, p0.z), Vector3(p0.x, wy1, p0.z), Vector3(q0.x, wy1, q0.z), Vector3(q0.x, wy0, q0.z), n)
						_add_quad_cw(wall_st, Vector3(q1.x, wy0, q1.z), Vector3(q1.x, wy1, q1.z), Vector3(p1.x, wy1, p1.z), Vector3(p1.x, wy0, p1.z), n)
						# Recessed industrial steel window frame (sill, header, left/right reveals)
						var out_off := -n * 0.24
						_add_quad_cw(trim_st, Vector3(q0.x, wy0, q0.z), Vector3(q0.x, wy0, q0.z) + out_off, Vector3(q1.x, wy0, q1.z) + out_off, Vector3(q1.x, wy0, q1.z), Vector3.UP)
						_add_quad_cw(trim_st, Vector3(q0.x, wy1, q0.z), Vector3(q1.x, wy1, q1.z), Vector3(q1.x, wy1, q1.z) + out_off, Vector3(q0.x, wy1, q0.z) + out_off, Vector3.DOWN)
						_add_quad_cw(trim_st, Vector3(q0.x, wy0, q0.z), Vector3(q0.x, wy1, q0.z), Vector3(q0.x, wy1, q0.z) + out_off, Vector3(q0.x, wy0, q0.z) + out_off, w_dir)
						_add_quad_cw(trim_st, Vector3(q1.x, wy0, q1.z), Vector3(q1.x, wy0, q1.z) + out_off, Vector3(q1.x, wy1, q1.z) + out_off, Vector3(q1.x, wy1, q1.z), -w_dir)
						# Central vertical steel mullion dividing the window into twin armored panes
						var qmid := (q0 + q1) * 0.5
						var m0 := qmid - w_dir * 0.055 - n * 0.09
						var m1 := qmid + w_dir * 0.055 - n * 0.09
						var m_off := -n * 0.09
						_add_quad_cw(trim_st, Vector3(m0.x, wy0, m0.z), Vector3(m0.x, wy1, m0.z), Vector3(m1.x, wy1, m1.z), Vector3(m1.x, wy0, m1.z), n)
						_add_quad_cw(trim_st, Vector3(m0.x, wy0, m0.z), Vector3(m0.x, wy0, m0.z) + m_off, Vector3(m0.x, wy1, m0.z) + m_off, Vector3(m0.x, wy1, m0.z), -w_dir)
						_add_quad_cw(trim_st, Vector3(m1.x, wy0, m1.z), Vector3(m1.x, wy1, m1.z), Vector3(m1.x, wy1, m1.z) + m_off, Vector3(m1.x, wy0, m1.z) + m_off, w_dir)
						# Recessed translucent armored glass pane
						var g_off := -n * 0.14
						_add_quad_cw(clerestory_glass_st, Vector3(q0.x, wy0, q0.z) + g_off, Vector3(q0.x, wy1, q0.z) + g_off, Vector3(q1.x, wy1, q1.z) + g_off, Vector3(q1.x, wy0, q1.z) + g_off, n)
					else:
						_add_quad_cw(wall_st, wa, wb, wc, wd, n)
					# Architectural Wall Baseboard Plinth (0.28m tall, 0.09m inset along n)
					if c.type != CellType.LAVA and (cy - fy) > 1.8:
						var bh := 0.28
						var bd := 0.09
						var off := n * bd
						var b0 := Vector3(p0.x, fy, p0.z) + off
						var b1 := Vector3(p0.x, fy + bh, p0.z) + off
						var b2 := Vector3(p1.x, fy + bh, p1.z) + off
						var b3 := Vector3(p1.x, fy, p1.z) + off
						_add_quad_cw(trim_st, b0, b1, b2, b3, n)
						_add_quad_cw(trim_st, Vector3(p0.x, fy + bh, p0.z), b1, b2, Vector3(p1.x, fy + bh, p1.z), Vector3.UP)
						# Upper Ceiling Cornice Molding on enclosed rooms
						if not is_open and (cy - fy) >= 2.8:
							var ch_t := 0.24
							var cd_t := 0.11
							var coff := n * cd_t
							var c0 := Vector3(p0.x, cy - ch_t, p0.z) + coff
							var c1 := Vector3(p0.x, cy, p0.z) + coff
							var c2 := Vector3(p1.x, cy, p1.z) + coff
							var c3 := Vector3(p1.x, cy - ch_t, p1.z) + coff
							_add_quad_cw(trim_st, c0, c1, c2, c3, n)
							_add_quad_cw(trim_st, c0, Vector3(p0.x, cy - ch_t, p0.z), Vector3(p1.x, cy - ch_t, p1.z), c3, Vector3.DOWN)
				else:
					var nc: Dictionary = cells[_idx(nx, nz)]
					var skip_step := false
					if lava_ramps.has(cidx):
						var ri: Dictionary = lava_ramps[cidx]
						if nx == gx + int(ri.dx) and nz == gz + int(ri.dz):
							skip_step = true
					if is_stair and nx == stair_tx and nz == stair_tz and float(nc.floor_h) <= fy + stair_rise + 0.05:
						skip_step = true
					if nc.floor_h > fy + 0.01 and not skip_step:
						var sa := Vector3(p0.x, fy, p0.z); var sb := Vector3(p0.x, nc.floor_h, p0.z)
						var sc := Vector3(p1.x, nc.floor_h, p1.z); var sd := Vector3(p1.x, fy, p1.z)
						_add_quad_cw(wall_st, sa, sb, sc, sd, n)
						add_col_quad.call(sa, sb, sc, sd)
					if nc.ceil_h < cy - 0.01:
						var la := Vector3(p0.x, nc.ceil_h, p0.z); var lb := Vector3(p0.x, cy, p0.z)
						var lc := Vector3(p1.x, cy, p1.z); var ld := Vector3(p1.x, nc.ceil_h, p1.z)
						_add_quad_cw(wall_st, la, lb, lc, ld, n)
						add_col_quad.call(la, lb, lc, ld)

			check_wall.call(gx, gz - 1, Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(0, 0, 1))
			check_wall.call(gx, gz + 1, Vector3(x1, 0, z1), Vector3(x0, 0, z1), Vector3(0, 0, -1))
			check_wall.call(gx - 1, gz, Vector3(x0, 0, z1), Vector3(x0, 0, z0), Vector3(1, 0, 0))
			check_wall.call(gx + 1, gz, Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(-1, 0, 0))

			# 45-degree Chamfered Corner Buttresses on interior concave 90-degree wall corners
			if c.type != CellType.LAVA and (cy - fy) > 1.8:
				var s_n: bool = (not _in_bounds(gx, gz - 1)) or cells[_idx(gx, gz - 1)].type == CellType.SOLID
				var s_s: bool = (not _in_bounds(gx, gz + 1)) or cells[_idx(gx, gz + 1)].type == CellType.SOLID
				var s_w: bool = (not _in_bounds(gx - 1, gz)) or cells[_idx(gx - 1, gz)].type == CellType.SOLID
				var s_e: bool = (not _in_bounds(gx + 1, gz)) or cells[_idx(gx + 1, gz)].type == CellType.SOLID
				var ch_w := 0.28
				if s_n and s_w:
					var cn := Vector3(1, 0, 1).normalized()
					_add_quad_cw(trim_st, Vector3(x0, fy, z0 + ch_w), Vector3(x0, cy, z0 + ch_w), Vector3(x0 + ch_w, cy, z0), Vector3(x0 + ch_w, fy, z0), cn)
				if s_n and s_e:
					var cn := Vector3(-1, 0, 1).normalized()
					_add_quad_cw(trim_st, Vector3(x1 - ch_w, fy, z0), Vector3(x1 - ch_w, cy, z0), Vector3(x1, cy, z0 + ch_w), Vector3(x1, fy, z0 + ch_w), cn)
				if s_s and s_w:
					var cn := Vector3(1, 0, -1).normalized()
					_add_quad_cw(trim_st, Vector3(x0 + ch_w, fy, z1), Vector3(x0 + ch_w, cy, z1), Vector3(x0, cy, z1 - ch_w), Vector3(x0, fy, z1 - ch_w), cn)
				if s_s and s_e:
					var cn := Vector3(-1, 0, -1).normalized()
					_add_quad_cw(trim_st, Vector3(x1, fy, z1 - ch_w), Vector3(x1, cy, z1 - ch_w), Vector3(x1 - ch_w, cy, z1), Vector3(x1 - ch_w, fy, z1), cn)

	# Commit each material mesh
	var world_root := Node3D.new()
	world_root.name = "WorldGeometry"
	add_child(world_root)
	for mid in builders.keys():
		var st: SurfaceTool = builders[mid]
		var mesh := st.commit()
		if mesh and mesh.get_surface_count() > 0:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.material_override = _materials[mid]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
			world_root.add_child(mi)

	if clerestory_count[0] > 0:
		clerestory_glass_st.generate_normals()
		var g_mesh := clerestory_glass_st.commit()
		if g_mesh != null and g_mesh.get_surface_count() > 0:
			var g_mi := MeshInstance3D.new()
			g_mi.name = "ClerestoryGlass"
			g_mi.mesh = g_mesh
			var g_mat := StandardMaterial3D.new()
			g_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g_mat.albedo_color = Color(0.68, 0.78, 0.88, 0.13)
			g_mat.roughness = 0.12
			g_mat.metallic = 0.18
			g_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			g_mi.material_override = g_mat
			g_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			world_root.add_child(g_mi)

	# Commit world static collision
	var sb := StaticBody3D.new()
	sb.name = "WorldCollision"
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(col_faces)
	var col := CollisionShape3D.new()
	col.shape = shape
	sb.add_child(col)
	add_child(sb)
	_build_navigation_mesh(nav_faces)
	_build_custom_doors_and_windows()
	_build_architectural_dressing()


func _build_navigation_mesh(nav_faces: PackedVector3Array) -> void:
	if nav_faces.is_empty():
		return
	var nav_reg := NavigationRegion3D.new()
	nav_reg.name = "DungeonNavRegion"
	var nav_mesh := NavigationMesh.new()
	nav_mesh.agent_radius = 0.50
	nav_mesh.agent_height = 2.0
	nav_mesh.agent_max_climb = 0.40
	nav_mesh.agent_max_slope = 50.0
	nav_mesh.cell_size = 0.25
	nav_mesh.cell_height = 0.20
	var src_geo := NavigationMeshSourceGeometryData3D.new()
	src_geo.add_faces(nav_faces, Transform3D.IDENTITY)
	NavigationServer3D.bake_from_source_geometry_data(nav_mesh, src_geo)
	nav_reg.navigation_mesh = nav_mesh
	add_child(nav_reg)


func _build_architectural_dressing() -> void:
	lore_terminals.clear()
	_flicker_lights.clear()
	var is_fac := is_facility_theme()

	# 1. Crypt Lava Heat-Shimmer rising planes over magma pits (capped for 144+ FPS)
	if not is_fac:
		var shimmer_shader := load("res://assets/shaders/heat_shimmer.gdshader") as Shader
		if shimmer_shader:
			var smat := ShaderMaterial.new()
			smat.shader = shimmer_shader
			var quad := QuadMesh.new()
			quad.size = Vector2(CELL_SIZE * 1.15, 2.6)
			var placed_shimmer := 0
			for gz in range(1, GRID_H - 1, 2):
				for gx in range(1, GRID_W - 1, 2):
					if placed_shimmer >= 14:
						break
					var c: Dictionary = cells[_idx(gx, gz)]
					if c.type == CellType.LAVA and not lava_ramps.has(_idx(gx, gz)):
						var mi := MeshInstance3D.new()
						mi.mesh = quad
						mi.material_override = smat
						mi.position = Vector3((gx + 0.5) * CELL_SIZE, float(c.floor_h) + 1.25, (gz + 0.5) * CELL_SIZE)
						mi.rotation.y = float((gx * 37 + gz * 17) % 180) * PI / 180.0
						mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						add_child(mi)
						placed_shimmer += 1
				if placed_shimmer >= 14:
					break
		return

	# 2. Facility Blackspire Security Terminals (diegetic Excavation Breach lore logs)
	var log_by_level := {
		-4: ["PERIMETER TERMINAL 01", "BLACKSPIRE LOG 01: SUB-LEVEL -400M EXCAVATION SEAL FAILED AT 02:14. LOCKDOWN ACTIVE — RESTORE WEST GENERATOR."],
		-3: ["SECURITY TERMINAL 02", "BLACKSPIRE LOG 02: ANCIENT ENTITIES BREACHED LIFT SHAFT. SECURITY ARMS INEFFECTIVE — ISSUE HEAVY ORDNANCE."],
		-2: ["RELAY TERMINAL 03", "BLACKSPIRE LOG 03: SURFACE COMMS SEVERED BY THERMAL SURGE FROM THE DIG. CRYO WING STILL HOLDING SPECIMENS."],
		-1: ["CRYO LAB TERMINAL 04", "BLACKSPIRE LOG 04: WARNING — PRESSURIZED CRYO PODS RUPTURE UNDER BALLISTIC IMPACT. USE FLASH-FREEZE ON HOSTILES."],
		0: ["EXCAVATION CORE LOG 05", "BLACKSPIRE LOG 05: BEDROCK FRACTURING BELOW POWER CORE. DESCENT LIFT LOCKED TO -400M ASHEN CRYPTS."],
	}
	var log_entry: Array = log_by_level.get(current_level, ["BLACKSPIRE TERMINAL", "BLACKSPIRE LOG: CONTAINMENT BREACH ACTIVE — PROCEED TO DESCENT LIFT."])
	var term_placed := false
	for gz in range(2, GRID_H - 2):
		if term_placed:
			break
		for gx in range(2, GRID_W - 2):
			var c: Dictionary = cells[_idx(gx, gz)]
			if c.type != CellType.FLOOR:
				continue
			var cc := Vector3((gx + 0.5) * CELL_SIZE, float(c.floor_h), (gz + 0.5) * CELL_SIZE)
			var d_start := cc.distance_to(player_start)
			if d_start < 4.5 or d_start > 15.0:
				continue
			# Find an adjacent solid wall to mount the terminal cleanly against
			var dirs := [[0, -1, 0.0], [0, 1, PI], [-1, 0, PI * 0.5], [1, 0, -PI * 0.5]]
			for dir in dirs:
				var nx := gx + int(dir[0])
				var nz := gz + int(dir[1])
				if _in_bounds(nx, nz) and cells[_idx(nx, nz)].type == CellType.SOLID:
					var wall_pt := cc + Vector3(float(dir[0]) * (CELL_SIZE * 0.46), 1.38, float(dir[1]) * (CELL_SIZE * 0.46))
					_spawn_lore_terminal(wall_pt, float(dir[2]), String(log_entry[0]), String(log_entry[1]))
					term_placed = true
					break
			if term_placed:
				break

	# 3. Flickering Damaged Fluorescent Ceiling Strips (S1–S4 indoor hallways)
	if current_level > -4:
		var fl_count := 0
		for gz in range(3, GRID_H - 3, 4):
			for gx in range(3, GRID_W - 3, 4):
				if fl_count >= 3:
					break
				var c: Dictionary = cells[_idx(gx, gz)]
				if c.type == CellType.FLOOR and not bool(c.get("open_sky", false)) and (float(c.ceil_h) - float(c.floor_h)) >= 3.0:
					var fp := Vector3((gx + 0.5) * CELL_SIZE, float(c.ceil_h) - 0.14, (gz + 0.5) * CELL_SIZE)
					var strip := MeshInstance3D.new()
					var bm := BoxMesh.new()
					bm.size = Vector3(1.65, 0.08, 0.24)
					strip.mesh = bm
					var smat := StandardMaterial3D.new()
					smat.albedo_color = Color(0.86, 0.94, 1.0)
					smat.emission_enabled = true
					smat.emission = Color(0.75, 0.90, 1.0)
					smat.emission_energy_multiplier = 3.2
					strip.material_override = smat
					strip.position = fp
					add_child(strip)
					var fl := OmniLight3D.new()
					fl.light_color = Color(0.78, 0.90, 1.0)
					fl.light_energy = 1.65
					fl.omni_range = 7.5
					fl.shadow_enabled = false
					fl.position = fp + Vector3(0, -0.35, 0)
					add_child(fl)
					_flicker_lights.append({"light": fl, "mat": smat, "phase": float(fl_count) * 2.3})
					fl_count += 1
			if fl_count >= 3:
				break

	# 4. Excavation Breach Volcanic Fissures breaking up through S3 & S4 concrete floors!
	if current_level == -1 or current_level == 0:
		var fis_count := 0
		var fis_mat := StandardMaterial3D.new()
		fis_mat.albedo_color = Color(0.08, 0.05, 0.05)
		fis_mat.emission_enabled = true
		fis_mat.emission = Color(1.0, 0.34, 0.06)
		fis_mat.emission_energy_multiplier = 3.6
		fis_mat.roughness = 0.45
		var fis_mesh := BoxMesh.new()
		fis_mesh.size = Vector3(1.85, 0.035, 0.22)
		for gz in range(4, GRID_H - 4, 5):
			for gx in range(4, GRID_W - 4, 5):
				if fis_count >= 6:
					break
				var c: Dictionary = cells[_idx(gx, gz)]
				if c.type == CellType.FLOOR and not bool(c.get("open_sky", false)):
					var fp := Vector3((gx + 0.5) * CELL_SIZE, float(c.floor_h) + 0.018, (gz + 0.5) * CELL_SIZE)
					if fp.distance_to(player_start) < 6.0:
						continue
					var root_f := Node3D.new()
					root_f.position = fp
					root_f.rotation.y = float((gx * 29 + gz * 53) % 180) * PI / 180.0
					add_child(root_f)
					for k in 2:
						var fm := MeshInstance3D.new()
						fm.mesh = fis_mesh
						fm.material_override = fis_mat
						fm.rotation.y = 0.0 if k == 0 else 0.72
						fm.position = Vector3(0.25 * float(k), 0.0, -0.18 * float(k))
						fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						root_f.add_child(fm)
					if fis_count < 3:
						var fl := OmniLight3D.new()
						fl.light_color = Color(1.0, 0.38, 0.10)
						fl.light_energy = 1.4
						fl.omni_range = 4.8
						fl.shadow_enabled = false
						fl.position = Vector3(0, 0.35, 0)
						root_f.add_child(fl)
					fis_count += 1
			if fis_count >= 6:
				break


func _spawn_lore_terminal(pos: Vector3, yaw: float, label_txt: String, log_txt: String) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	add_child(root)

	var frame := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.92, 0.68, 0.14)
	frame.mesh = fm
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.14, 0.16, 0.20)
	fmat.metallic = 0.80
	fmat.roughness = 0.38
	frame.material_override = fmat
	root.add_child(frame)

	var scr := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.76, 0.48, 0.03)
	scr.mesh = sm
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.18, 0.85, 1.0)
	smat.emission_enabled = true
	smat.emission = Color(0.22, 0.88, 1.0)
	smat.emission_energy_multiplier = 2.8
	scr.material_override = smat
	scr.position = Vector3(0, 0.02, 0.075)
	root.add_child(scr)

	var tl := OmniLight3D.new()
	tl.light_color = Color(0.25, 0.86, 1.0)
	tl.light_energy = 1.25
	tl.omni_range = 4.2
	tl.shadow_enabled = false
	tl.position = Vector3(0, 0, 0.35)
	root.add_child(tl)

	lore_terminals.append({"pos": pos, "label": label_txt, "log_text": log_txt, "read": false})


func _process(delta: float) -> void:
	if _flicker_lights.is_empty():
		return
	var t := float(Time.get_ticks_msec()) * 0.001
	for fl_info in _flicker_lights:
		var lt: OmniLight3D = fl_info.light
		var mt: StandardMaterial3D = fl_info.mat
		if not is_instance_valid(lt):
			continue
		var ph: float = float(fl_info.phase)
		var wave := sin(t * 7.3 + ph) * sin(t * 23.1 + ph * 1.7)
		var on_v := 0.22 if wave > 0.72 else 1.0
		lt.light_energy = 1.65 * on_v
		mt.emission_energy_multiplier = 3.2 * on_v


func _cell_axis_ns(gx: int, gz: int, c: Dictionary) -> bool:
	# Returns true if the barrier/opening spans along Z (blocking E-W travel), false if along X (blocking N-S)
	if c.has("rot"):
		return (int(c.rot) % 2) == 1
	var solid_w: bool = (not _in_bounds(gx - 1, gz)) or cells[_idx(gx - 1, gz)].type == CellType.SOLID
	var solid_e: bool = (not _in_bounds(gx + 1, gz)) or cells[_idx(gx + 1, gz)].type == CellType.SOLID
	var solid_n: bool = (not _in_bounds(gx, gz - 1)) or cells[_idx(gx, gz - 1)].type == CellType.SOLID
	var solid_s: bool = (not _in_bounds(gx, gz + 1)) or cells[_idx(gx, gz + 1)].type == CellType.SOLID
	if (solid_n or solid_s) and not (solid_w or solid_e):
		return true
	return false


func _build_custom_doors_and_windows() -> void:
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.52, 0.76, 0.88, 0.28)
	glass_mat.roughness = 0.08
	glass_mat.metallic = 0.15
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.24, 0.85, 0.95) if is_facility_theme() else Color(0.86, 0.62, 0.22)
	trim_mat.emission_enabled = true
	trim_mat.emission = trim_mat.albedo_color
	trim_mat.emission_energy_multiplier = 1.6

	for gz in GRID_H:
		for gx in GRID_W:
			var cidx := _idx(gx, gz)
			var c: Dictionary = cells[cidx]
			if c.type != CellType.DOOR and c.type != CellType.WINDOW:
				continue
			var fy: float = float(c.floor_h)
			var cy: float = float(c.ceil_h)
			var cc := Vector3((gx + 0.5) * CELL_SIZE, fy, (gz + 0.5) * CELL_SIZE)
			var axis_ns := _cell_axis_ns(gx, gz, c)
			var rot_y := PI * 0.5 if axis_ns else 0.0
			var wall_mat: Material = _materials.get(int(c.wall_mat), _materials[MatId.STONE_BRICK])

			if c.type == CellType.WINDOW:
				var wroot := Node3D.new()
				wroot.position = cc
				wroot.rotation.y = rot_y
				add_child(wroot)

				var sill_h := 1.05
				var open_top := minf(cy - fy - 0.35, 2.55)
				var lintel_h := maxf(0.25, (cy - fy) - open_top)

				# Lower sill
				var sill := MeshInstance3D.new()
				var sbox := BoxMesh.new()
				sbox.size = Vector3(CELL_SIZE, sill_h, 0.36)
				sill.mesh = sbox
				sill.material_override = wall_mat
				sill.position = Vector3(0.0, sill_h * 0.5, 0.0)
				wroot.add_child(sill)

				# Upper lintel
				var lint := MeshInstance3D.new()
				var lbox := BoxMesh.new()
				lbox.size = Vector3(CELL_SIZE, lintel_h, 0.36)
				lint.mesh = lbox
				lint.material_override = wall_mat
				lint.position = Vector3(0.0, open_top + lintel_h * 0.5, 0.0)
				wroot.add_child(lint)

				# Side jambs
				var open_h := maxf(0.4, open_top - sill_h)
				for sx in [-1.0, 1.0]:
					var jamb := MeshInstance3D.new()
					var jbox := BoxMesh.new()
					jbox.size = Vector3(0.24, open_h, 0.38)
					jamb.mesh = jbox
					jamb.material_override = wall_mat
					jamb.position = Vector3(sx * (CELL_SIZE * 0.5 - 0.12), sill_h + open_h * 0.5, 0.0)
					wroot.add_child(jamb)

				if is_facility_theme():
					var pane := MeshInstance3D.new()
					var pbox := BoxMesh.new()
					pbox.size = Vector3(CELL_SIZE - 0.44, open_h, 0.05)
					pane.mesh = pbox
					pane.material_override = glass_mat
					pane.position = Vector3(0.0, sill_h + open_h * 0.5, 0.0)
					wroot.add_child(pane)
					# Shatterable glass pane hitbox (layer 4 = shootable; sill still blocks walking!)
					var gbody := BreakableWindowPane.new()
					gbody.pane_mesh = pane
					gbody.collision_layer = 4
					gbody.collision_mask = 0
					gbody.position = pane.position
					var gcs := CollisionShape3D.new()
					var gbshape := BoxShape3D.new()
					gbshape.size = Vector3(CELL_SIZE - 0.40, open_h, 0.16)
					gcs.shape = gbshape
					gbody.add_child(gcs)
					wroot.add_child(gbody)
				else:
					# Forged iron window bars
					for bi in range(-3, 4):
						var bar := MeshInstance3D.new()
						var bcyl := CylinderMesh.new()
						bcyl.top_radius = 0.028
						bcyl.bottom_radius = 0.028
						bcyl.height = open_h
						bar.mesh = bcyl
						bar.material_override = _materials[MatId.FORGED_IRON]
						bar.position = Vector3(float(bi) * 0.30, sill_h + open_h * 0.5, 0.0)
						wroot.add_child(bar)

				# Lower sill + upper lintel solid colliders (lets bullets pass through shattered facility glass!)
				var wsb := StaticBody3D.new()
				var sill_cs := CollisionShape3D.new()
				var sill_shape := BoxShape3D.new()
				sill_shape.size = Vector3(CELL_SIZE, sill_h, 0.42)
				sill_cs.shape = sill_shape
				sill_cs.position = Vector3(0.0, sill_h * 0.5, 0.0)
				wsb.add_child(sill_cs)
				var lint_cs := CollisionShape3D.new()
				var lint_shape := BoxShape3D.new()
				lint_shape.size = Vector3(CELL_SIZE, lintel_h, 0.42)
				lint_cs.shape = lint_shape
				lint_cs.position = Vector3(0.0, open_top + lintel_h * 0.5, 0.0)
				wsb.add_child(lint_cs)
				wroot.add_child(wsb)

			elif c.type == CellType.DOOR:
				var dframe := Node3D.new()
				dframe.position = cc
				dframe.rotation.y = rot_y
				add_child(dframe)

				var door_h := minf(cy - fy - 0.25, 2.85)
				var top_h := maxf(0.25, (cy - fy) - door_h)
				# Doorframe lintel & jambs
				var dlint := MeshInstance3D.new()
				var dlbox := BoxMesh.new()
				dlbox.size = Vector3(CELL_SIZE, top_h, 0.42)
				dlint.mesh = dlbox
				dlint.material_override = wall_mat
				dlint.position = Vector3(0.0, door_h + top_h * 0.5, 0.0)
				dframe.add_child(dlint)
				for sx in [-1.0, 1.0]:
					var dj := MeshInstance3D.new()
					var djbox := BoxMesh.new()
					djbox.size = Vector3(0.24, door_h, 0.44)
					dj.mesh = djbox
					dj.material_override = wall_mat
					dj.position = Vector3(sx * (CELL_SIZE * 0.5 - 0.12), door_h * 0.5, 0.0)
					dframe.add_child(dj)

				# Sliding interactive door leaf
				var leaf := Node3D.new()
				leaf.position = Vector3(0.0, 0.0, 0.0)
				dframe.add_child(leaf)

				var panel := MeshInstance3D.new()
				var pbox := BoxMesh.new()
				pbox.size = Vector3(CELL_SIZE - 0.44, door_h, 0.18)
				panel.mesh = pbox
				panel.material_override = _materials[MatId.STEEL_PANEL] if is_facility_theme() else _materials[MatId.FORGED_IRON]
				panel.position = Vector3(0.0, door_h * 0.5, 0.0)
				leaf.add_child(panel)

				var strip := MeshInstance3D.new()
				var stbox := BoxMesh.new()
				stbox.size = Vector3(CELL_SIZE - 0.60, 0.10, 0.22)
				strip.mesh = stbox
				strip.material_override = trim_mat
				strip.position = Vector3(0.0, door_h * 0.52, 0.0)
				leaf.add_child(strip)

				var dsb := StaticBody3D.new()
				var dcs := CollisionShape3D.new()
				var dbshape := BoxShape3D.new()
				dbshape.size = Vector3(CELL_SIZE - 0.36, door_h, 0.32)
				dcs.shape = dbshape
				dcs.position = Vector3(0.0, door_h * 0.5, 0.0)
				dsb.add_child(dcs)
				dframe.add_child(dsb)

				custom_doors.append({
					"cidx": cidx,
					"pos": cc,
					"node": leaf,
					"col": dsb,
					"door_h": door_h,
					"is_open": false,
					"requires_power": _powered_door_cells.has(cidx),
				})


func _spawn_wall_torch(gx: int, gz: int, ox: float, oz: float, rot_y: float, col: Color,
		lrange: float, shadows: bool) -> void:
	if not _in_bounds(gx, gz):
		return
	var base := cell_center(gx, gz)
	var pos := Vector3(base.x + ox, base.y + 2.35, base.z + oz)
	_spawn_model("wall_sconce", pos, rot_y, Vector3.ONE)

	# Torch flame sits over the sconce brazier cup (0.34m forward along local -Z in glTF Y-up)
	var fwd := Vector3(sin(rot_y), 0.0, cos(rot_y)) * -0.34
	var fx := TorchFX.new()
	fx.light_color = col
	fx.light_energy = 7.6
	fx.light_range = lrange + 5.0
	fx.cast_shadows = shadows
	fx.flame_scale = 0.92
	fx.position = pos + fwd + Vector3(0.0, 0.14, 0.0)
	add_child(fx)
	_torch_count += 1


func _spawn_brazier(gx: int, gz: int, col: Color, lrange: float, shadows: bool) -> void:
	if not _in_bounds(gx, gz):
		return
	var pos := cell_center(gx, gz)
	_spawn_model("standing_brazier", pos, randf() * TAU, Vector3.ONE, _materials[MatId.FORGED_IRON], "Ember")
	var fx := TorchFX.new()
	fx.light_color = col
	fx.light_energy = 9.5
	fx.light_range = lrange + 6.0
	fx.cast_shadows = shadows
	fx.flame_scale = 1.35
	fx.position = pos + Vector3(0.0, 1.24, 0.0)
	add_child(fx)
	_torch_count += 1


func _dress_architecture_and_lighting() -> void:
	# 1. Pillars (Blender Gothic fluted columns + cylinder collision), Chains & Bone Clusters
	for gz in GRID_H:
		for gx in GRID_W:
			var c: Dictionary = cells[_idx(gx, gz)]
			var center := cell_center(gx, gz)
			if c.type == CellType.PILLAR:
				var h: float = c.ceil_h - c.floor_h
				if is_facility_theme() and c.sector_id < 6:
					_spawn_industrial_column(center, h)
				else:
					_spawn_model("gothic_pillar", center, 0.0, Vector3(1.0, h / 4.5, 1.0))
				# Pillar collider
				var psb := StaticBody3D.new()
				psb.position = center + Vector3(0, h * 0.5, 0)
				var pc := CollisionShape3D.new()
				var cyl := CylinderShape3D.new()
				cyl.radius = 0.72
				cyl.height = h
				pc.shape = cyl
				psb.add_child(pc)
				add_child(psb)
			elif c.type == CellType.FLOOR and not is_facility_theme():
				if c.ceil_h >= 6.4 and ((gx * 7 + gz * 13) % 23 == 0):
					_spawn_model("hanging_chain", Vector3(center.x, c.ceil_h, center.z), randf() * TAU, Vector3.ONE, _materials[MatId.FORGED_IRON])
				elif c.ceil_h >= 4.2 and c.ceil_h < 6.4 and ((gx * 13 + gz * 7) % 31 == 0):
					_spawn_model("hanging_lamp", Vector3(center.x, c.ceil_h, center.z), randf() * TAU, Vector3.ONE)
				if (c.sector_id in [0, 2, 4]) and ((gx * 11 + gz * 5) % 19 == 0):
					_spawn_model("bone_cluster", center, randf() * TAU, Vector3.ONE)
				elif (c.sector_id in [1, 3, 5]) and ((gx * 17 + gz * 23) % 41 == 0):
					_spawn_facility_prop("crypt_chest", center, float((gx + gz) % 4) * PI * 0.5)

	# 2. Pointed Gothic Vault Arches & Sarcophagi (or Facility Architecture on Surface Levels)
	var stone_mat: Material = _materials[MatId.STONE_BRICK]
	var moss_mat: Material = _materials[MatId.MOSS_STONE]
	var obs_mat: Material = _materials[MatId.OBSIDIAN_RUNE]
	if is_facility_theme():
		if current_level == -4:
			_dress_facility_level_s0()
		else:
			_dress_facility_level_0()
	elif current_level == 1:
		_spawn_model("vault_arch", Vector3(7.0 * CELL_SIZE, 2.2, 33.5 * CELL_SIZE), 0.0, Vector3(1.0, 1.0, 1.0), stone_mat)
		_spawn_model("vault_arch", Vector3(7.0 * CELL_SIZE, 2.2, 31.0 * CELL_SIZE), 0.0, Vector3(1.0, 1.0, 1.0), stone_mat)
		for pz in [22, 25, 28]:
			_spawn_model("vault_arch", Vector3(9.0 * CELL_SIZE, 4.4, (pz + 0.5) * CELL_SIZE), 0.0, Vector3(3.4, 1.15, 1.25), stone_mat)
		_spawn_model("vault_arch", Vector3(7.0 * CELL_SIZE, 2.2, 19.5 * CELL_SIZE), 0.0, Vector3(1.0, 1.0, 1.0), moss_mat)
		_spawn_model("vault_arch", Vector3(15.5 * CELL_SIZE, 3.2, 25.5 * CELL_SIZE), PI * 0.5, Vector3(1.5, 1.15, 1.2), stone_mat)
		_spawn_model("vault_arch", Vector3(35.5 * CELL_SIZE, 2.7, 16.0 * CELL_SIZE), 0.0, Vector3(1.5, 1.05, 1.2), obs_mat)
		for az in [5, 10]:
			_spawn_model("vault_arch", Vector3(34.0 * CELL_SIZE, 6.2, (az + 0.5) * CELL_SIZE), 0.0, Vector3(3.5, 1.45, 1.4), obs_mat)
		_spawn_model("stone_sarcophagus", cell_center(5, 38), PI * 0.5, Vector3.ONE, stone_mat)
		_spawn_model("stone_sarcophagus", cell_center(8, 38), PI * 0.5, Vector3.ONE, stone_mat)
		_spawn_model("stone_sarcophagus", key_pos, 0.0, Vector3(1.15, 1.1, 1.15), obs_mat)
		_spawn_model("stone_sarcophagus", cell_center(1, 11) + Vector3(0, 0, 0.4), PI * 0.5, Vector3(0.85, 0.9, 0.85), obs_mat)
	else:
		_spawn_model("vault_arch", gate_pos + Vector3(0, 2.7, 0), 0.0, Vector3(1.6, 1.1, 1.2), obs_mat)
		_spawn_model("stone_sarcophagus", key_pos, 0.0, Vector3(1.15, 1.1, 1.15), obs_mat)

	# 4. Interactive Iron Portcullis / Airlock Gate & Secret Wall
	var gate_override: Material = _materials[MatId.STEEL_PANEL] if is_facility_theme() else null
	_gate_node = _spawn_model("iron_portcullis", gate_pos, 0.0, Vector3.ONE, gate_override)
	_gate_col = StaticBody3D.new()
	_gate_col.position = gate_pos + Vector3(0, 2.3, 0)
	var gcs := CollisionShape3D.new()
	var gbox := BoxShape3D.new()
	gbox.size = Vector3(CELL_SIZE * 3.0, 4.6, 0.4)
	gcs.shape = gbox
	_gate_col.add_child(gcs)
	add_child(_gate_col)

	var sec_mesh := MeshInstance3D.new()
	var sbox_m := BoxMesh.new()
	sbox_m.size = Vector3(CELL_SIZE, 3.8, CELL_SIZE)
	sec_mesh.mesh = sbox_m
	sec_mesh.material_override = _materials[MatId.STEEL_PANEL if is_facility_theme() else MatId.OBSIDIAN_RUNE]
	sec_mesh.position = secret_pos + Vector3(0, 1.9, 0)
	add_child(sec_mesh)
	_secret_node = sec_mesh
	_attach_veil_runes(sec_mesh)

	_secret_col = StaticBody3D.new()
	_secret_col.position = secret_pos + Vector3(0, 1.9, 0)
	var scs := CollisionShape3D.new()
	var sbox := BoxShape3D.new()
	sbox.size = Vector3(CELL_SIZE, 3.8, CELL_SIZE)
	scs.shape = sbox
	_secret_col.add_child(scs)
	add_child(_secret_col)

	if is_facility_theme():
		return

	# 5. Curated Dramatic Lighting (Level 1 hand-tuned vs Levels 2-5 themed palettes)
	if current_level > 1:
		for i in _level_braziers.size():
			var b: Array = _level_braziers[i]
			_spawn_brazier(int(b[0]), int(b[1]), b[2], float(b[3]), i % 2 == 0)
		for fill in _level_fills:
			var fl := OmniLight3D.new()
			fl.position = fill[0]
			fl.light_color = fill[1]
			fl.light_energy = fill[2]
			fl.omni_range = fill[3]
			fl.omni_attenuation = 1.0
			fl.shadow_enabled = false
			fl.light_volumetric_fog_energy = 0.45
			add_child(fl)
		for lpos in _level_lava_lights:
			var ll := OmniLight3D.new()
			ll.position = lpos + Vector3(0, 1.4, 0)
			ll.light_color = Color(1.0, 0.34, 0.07)
			ll.light_energy = 5.4
			ll.omni_range = 19.0
			ll.omni_attenuation = 1.1
			ll.shadow_enabled = false
			ll.light_volumetric_fog_energy = 1.5
			add_child(ll)
		return

	var warm := Color(1.0, 0.56, 0.22)
	var green := Color(0.32, 0.95, 0.48)
	var hell := Color(1.0, 0.30, 0.08)
	var arcane := Color(0.68, 0.36, 1.0)

	# Entrance Crypt
	_spawn_wall_torch(4, 36, -1.25, 0.0, -PI * 0.5, warm, 16.0, true)
	_spawn_wall_torch(9, 36,  1.25, 0.0,  PI * 0.5, warm, 16.0, true)

	# Pillared Nave (4 standing braziers + wall sconces)
	_spawn_brazier(6, 28, warm, 18.0, true)
	_spawn_brazier(11, 28, warm, 18.0, false)
	_spawn_brazier(6, 22, warm, 18.0, false)
	_spawn_brazier(11, 22, warm, 18.0, true)

	# Mossy Catacombs & Secret Alcove
	_spawn_wall_torch(3, 14, -1.25, 0.0, -PI * 0.5, green, 16.0, true)
	_spawn_wall_torch(12, 11, 1.25, 0.0,  PI * 0.5, green, 16.0, false)
	_spawn_brazier(1, 12, arcane, 12.0, false)

	# Lava Chasm braziers + glowing magma uplights + rising ember plumes
	_spawn_brazier(18, 25, hell, 20.0, true)
	_spawn_brazier(26, 25, hell, 20.0, false)
	for lpos in [cell_center(20, 22), cell_center(25, 28), cell_center(22, 28), cell_center(22, 22)]:
		var ll := OmniLight3D.new()
		ll.light_color = Color(1.0, 0.36, 0.08)
		ll.light_energy = 8.5
		ll.omni_range = 22.0
		ll.omni_attenuation = 1.15
		ll.light_volumetric_fog_energy = 2.0
		ll.position = lpos + Vector3(0, 1.8, 0)
		add_child(ll)

		# Rising magma ember sparks over lava pits
		var lp := GPUParticles3D.new()
		lp.amount = 24
		lp.lifetime = 3.2
		lp.position = lpos + Vector3(0, 0.25, 0)
		var lproc := ParticleProcessMaterial.new()
		lproc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		lproc.emission_box_extents = Vector3(3.8, 0.15, 3.8)
		lproc.direction = Vector3(0, 1, 0)
		lproc.spread = 22.0
		lproc.gravity = Vector3(0, 0.25, 0)
		lproc.initial_velocity_min = 0.45
		lproc.initial_velocity_max = 1.35
		lproc.scale_min = 0.04
		lproc.scale_max = 0.09
		lproc.color = Color(1.0, 0.55, 0.14, 0.95)
		lp.process_material = lproc
		var lmesh := QuadMesh.new()
		lmesh.size = Vector2(0.14, 0.14)
		var lmat := StandardMaterial3D.new()
		lmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		lmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		lmat.vertex_color_use_as_albedo = true
		lmat.albedo_texture = TorchFX.create_soft_particle_tex()
		lmesh.material = lmat
		lp.draw_pass_1 = lmesh
		add_child(lp)

	# Subtle vaulted-ceiling fill lights so Gothic arches & fluted columns read cleanly
	for fill in [
		[cell_center(6, 37) + Vector3(1.3, 3.6, 0), Color(0.75, 0.72, 0.85), 2.4, 18.0],
		[cell_center(8, 25) + Vector3(0, 5.4, 0),   Color(0.85, 0.78, 0.72), 3.6, 26.0],
		[cell_center(7, 13) + Vector3(0, 4.0, 0),   Color(0.62, 0.88, 0.72), 2.8, 20.0],
		[cell_center(35, 26) + Vector3(0, 5.4, 0),  Color(0.85, 0.78, 0.72), 3.4, 24.0],
		[cell_center(33, 7) + Vector3(0, 7.2, 0),   Color(0.95, 0.62, 0.52), 4.2, 30.0],
	]:
		var fl := OmniLight3D.new()
		fl.position = fill[0]
		fl.light_color = fill[1]
		fl.light_energy = fill[2]
		fl.omni_range = fill[3]
		fl.omni_attenuation = 1.0
		fl.shadow_enabled = false
		fl.light_volumetric_fog_energy = 0.45
		add_child(fl)

	# Bone Ossuary
	_spawn_brazier(32, 24, warm, 18.0, true)
	_spawn_brazier(39, 24, warm, 18.0, false)
	_spawn_brazier(35, 30, arcane, 16.0, true)

	# Iron Gate Corridor & Vaulted Pit Fiend Arena
	_spawn_wall_torch(34, 15, -1.25, 0.0, -PI * 0.5, hell, 15.0, false)
	_spawn_wall_torch(36, 15,  1.25, 0.0,  PI * 0.5, hell, 15.0, false)
	_spawn_brazier(31, 6, hell, 22.0, true)
	_spawn_brazier(36, 6, hell, 22.0, false)
	_spawn_brazier(31, 9, hell, 22.0, false)
	_spawn_brazier(36, 9, hell, 22.0, true)


func _spawn_industrial_switch(pos: Vector3, rot_y: float = 0.0, scl: float = 0.80) -> Node3D:
	var inst := _spawn_model("industrial_switch", pos, rot_y, Vector3.ONE * scl)
	if inst != null:
		var lever := inst.find_child("SwitchLever", true, false) as Node3D
		if lever != null:
			lever.rotation.x = 0.55 # Lever angled DOWN = OFF
	return inst


func _flip_industrial_switch(sw: Node3D) -> void:
	if sw == null or not is_instance_valid(sw):
		return
	var lever := sw.find_child("SwitchLever", true, false) as Node3D
	if lever != null:
		var tw := create_tween()
		tw.tween_property(lever, "rotation:x", -0.55, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _spawn_facility_light(pos: Vector3, col: Color, energy: float, lrange: float,
		rot_y: float = 0.0, with_fixture: bool = true, fixture_kind: String = "fluorescent_fixture") -> void:
	var spawn_pos := pos
	var is_sky := is_open_sky_at(pos)
	if with_fixture and not is_sky:
		# Snap ceiling fixture flush to the cell's actual ceiling height so lights never float in mid-air
		var gx := int(floor(pos.x / CELL_SIZE))
		var gz := int(floor(pos.z / CELL_SIZE))
		if _in_bounds(gx, gz):
			var c: Dictionary = cells[_idx(gx, gz)]
			if c.type != CellType.SOLID:
				spawn_pos.y = float(c.ceil_h)
		_spawn_model(fixture_kind, spawn_pos, rot_y)
	var l := OmniLight3D.new()
	l.position = spawn_pos + Vector3(0, -0.35, 0)
	l.light_color = col
	l.light_energy = energy
	l.omni_range = lrange
	l.omni_attenuation = 0.95
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 28.0
	l.distance_fade_length = 10.0
	l.light_volumetric_fog_energy = 0.25
	add_child(l)
	_torch_count += 1


func _get_sign_font(style: String) -> Font:
	var key := "crypt" if style == "crypt" else "industrial"
	if _sign_fonts.has(key):
		return _sign_fonts[key] as Font
	var path := "res://assets/fonts/LiberationSerif-Bold.ttf" if key == "crypt" else "res://assets/fonts/LiberationSansNarrow-Bold.ttf"
	var f: Font = load(path) as Font
	_sign_fonts[key] = f
	return f


func _get_sign_plate_mat(style: String, band_col: Color) -> StandardMaterial3D:
	var ckey := "%s_%02x%02x%02x" % [style, int(band_col.r * 255.0), int(band_col.g * 255.0), int(band_col.b * 255.0)]
	if _sign_plate_mats.has(ckey):
		return _sign_plate_mats[ckey] as StandardMaterial3D

	var w := 256
	var h := 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = ckey.hash()

	var base_col := Color(0.16, 0.18, 0.19)
	if style == "foundry":
		base_col = Color(0.15, 0.13, 0.12)
	elif style == "crypt":
		base_col = Color(0.17, 0.16, 0.15)
	var muted_band := band_col.darkened(0.42).lerp(base_col, 0.25)

	for y in range(h):
		var edge_y := minf(float(y) / 14.0, float(h - 1 - y) / 14.0)
		var v_grad := 1.0 - float(y) / float(h) * 0.18
		for x in range(w):
			var edge_x := minf(float(x) / 18.0, float(w - 1 - x) / 18.0)
			var vig := clampf(minf(edge_x, edge_y), 0.0, 1.0)
			var grain := (rng.randf() - 0.5) * (0.065 if style == "crypt" else 0.042)
			var streak := sin(float(x) * 0.09 + float(y) * 0.03) * 0.014
			var col := base_col

			if style == "foundry" and y < 14:
				# Weathered diagonal industrial hazard stripe along top edge
				var stripe := int(floor(float(x + y) / 12.0)) % 2 == 0
				col = Color(0.44, 0.30, 0.10) if stripe else Color(0.09, 0.09, 0.09)
			elif style == "industrial" and y < 12:
				# Matte painted industrial header band
				col = muted_band
			elif style == "industrial" and (y == 12 or y == h - 6):
				col = base_col.darkened(0.35)
			elif style == "crypt" and (x < 6 or x >= w - 6 or y < 6 or y >= h - 6):
				col = Color(0.11, 0.10, 0.10)

			# Subtle rust / grime patches near edges & corners
			var grime := (1.0 - vig) * 0.24
			if style != "crypt":
				col = col.lerp(Color(0.24, 0.14, 0.09), grime * (0.55 if style == "foundry" else 0.35))
			else:
				col = col.lerp(Color(0.09, 0.09, 0.08), grime * 0.55)

			col.r = clampf(col.r * v_grad + grain + streak, 0.02, 0.92)
			col.g = clampf(col.g * v_grad + grain + streak, 0.02, 0.92)
			col.b = clampf(col.b * v_grad + grain + streak, 0.02, 0.92)
			col.a = 1.0
			img.set_pixel(x, y, col)

	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.metallic = 0.08 if style == "crypt" else (0.52 if style == "foundry" else 0.34)
	mat.roughness = 0.90 if style == "crypt" else (0.76 if style == "foundry" else 0.68)
	_sign_plate_mats[ckey] = mat
	return mat


func _spawn_mounted_sign(pos: Vector3, text: String, accent_col: Color, rot_y: float = 0.0,
		width: float = 1.9, height: float = 0.68, with_posts: bool = false, post_len: float = 0.52,
		style: String = "industrial") -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rot_y
	add_child(root)

	# Outer weathered steel or chiseled stone bezel frame
	var frame_mat := StandardMaterial3D.new()
	if style == "crypt":
		frame_mat.albedo_color = Color(0.15, 0.14, 0.14)
		frame_mat.metallic = 0.12
		frame_mat.roughness = 0.92
	elif style == "foundry":
		frame_mat.albedo_color = Color(0.17, 0.14, 0.12)
		frame_mat.metallic = 0.68
		frame_mat.roughness = 0.72
	else:
		frame_mat.albedo_color = Color(0.18, 0.19, 0.21)
		frame_mat.metallic = 0.65
		frame_mat.roughness = 0.60

	var frame := MeshInstance3D.new()
	var fbox := BoxMesh.new()
	fbox.size = Vector3(width + 0.09, height + 0.09, 0.034)
	frame.mesh = fbox
	frame.material_override = frame_mat
	frame.position = Vector3(0.0, 0.0, 0.017)
	frame.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	root.add_child(frame)

	# Weathered procedural enamel / iron / carved stone backing plate
	var plate := MeshInstance3D.new()
	var pbox := BoxMesh.new()
	pbox.size = Vector3(width, height, 0.024)
	plate.mesh = pbox
	plate.material_override = _get_sign_plate_mat(style, accent_col)
	plate.position = Vector3(0.0, 0.0, 0.036)
	plate.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	root.add_child(plate)

	# 4 corner mounting rivets / bolts (for metal plaques)
	if style != "crypt":
		var bolt_mesh := CylinderMesh.new()
		bolt_mesh.top_radius = 0.017
		bolt_mesh.bottom_radius = 0.017
		bolt_mesh.height = 0.020
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var bolt := MeshInstance3D.new()
				bolt.mesh = bolt_mesh
				bolt.material_override = frame_mat
				bolt.rotation.x = PI * 0.5
				bolt.position = Vector3(sx * (width * 0.5 - 0.055), sy * (height * 0.5 - 0.055), 0.048)
				root.add_child(bolt)

	# Optional steel mounting stanchions for freestanding equipment plaques
	if with_posts:
		var post_mesh := CylinderMesh.new()
		post_mesh.top_radius = 0.022
		post_mesh.bottom_radius = 0.026
		post_mesh.height = post_len
		for sx in [-1.0, 1.0]:
			var post := MeshInstance3D.new()
			post.mesh = post_mesh
			post.material_override = frame_mat
			post.position = Vector3(sx * minf(width * 0.34, 0.44), -(height * 0.5 + post_len * 0.5 - 0.03), 0.016)
			root.add_child(post)

	# Scene-lit stenciled / chiseled text flush on the plaque face (no unlit neon UI glow)
	var lbl := Label3D.new()
	lbl.text = text
	lbl.font = _get_sign_font(style)
	lbl.position = Vector3(0.0, -0.025 if style != "crypt" else 0.0, 0.051)
	lbl.pixel_size = clampf(height * 0.0052, 0.0026, 0.0042)
	lbl.font_size = 38
	lbl.outline_size = 4
	lbl.outline_modulate = Color(0.03, 0.03, 0.04, 0.85)
	if style == "crypt":
		lbl.modulate = Color(0.76, 0.72, 0.64)
	elif style == "foundry":
		lbl.modulate = Color(0.86, 0.80, 0.68)
	else:
		lbl.modulate = Color(0.84, 0.83, 0.78)
	lbl.shaded = true
	lbl.double_sided = false
	lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	root.add_child(lbl)
	return root


func _spawn_world_label(pos: Vector3, text: String, col: Color, rot_y: float = 0.0, pixel_sz: float = 0.005) -> void:
	_spawn_mounted_sign(pos, text, col, rot_y, maxf(1.5, pixel_sz * 340.0), maxf(0.56, pixel_sz * 120.0), false)


func _spawn_industrial_column(center: Vector3, h: float) -> void:
	var root := Node3D.new()
	root.position = center
	add_child(root)
	# Hazard-striped concrete plinth base
	var plinth := MeshInstance3D.new()
	var pb := BoxMesh.new()
	pb.size = Vector3(1.26, 0.42, 1.26)
	plinth.mesh = pb
	plinth.material_override = _materials[MatId.HAZARD_FLOOR]
	plinth.position = Vector3(0.0, 0.21, 0.0)
	plinth.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	root.add_child(plinth)
	# Reinforced poured-concrete shaft
	var shaft_h := maxf(0.6, h - 0.74)
	var shaft := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(1.06, shaft_h, 1.06)
	shaft.mesh = sb
	shaft.material_override = _materials[MatId.CONCRETE_WALL]
	shaft.position = Vector3(0.0, 0.42 + shaft_h * 0.5, 0.0)
	shaft.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	root.add_child(shaft)
	# Steel capital collar at ceiling
	var cap := MeshInstance3D.new()
	var cb := BoxMesh.new()
	cb.size = Vector3(1.24, 0.32, 1.24)
	cap.mesh = cb
	cap.material_override = _materials[MatId.STEEL_PANEL]
	cap.position = Vector3(0.0, h - 0.16, 0.0)
	cap.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	root.add_child(cap)
	_prop_count += 1


func _spawn_facility_prop(kind: String, pos: Vector3, rot_y: float = 0.0, add_collision: bool = true) -> Node3D:
	var override_m: Material = null
	if kind == "stone_sarcophagus":
		override_m = _materials[MatId.STONE_BRICK]
	elif kind == "hanging_chain":
		override_m = _materials[MatId.FORGED_IRON]
	var inst := _spawn_model(kind, pos, rot_y, Vector3.ONE, override_m)
	if inst == null:
		return null
	var needs_col := add_collision and not (kind in ["bone_cluster", "hanging_chain", "fallen_challenger"])
	if needs_col:
		var box_sz := Vector3(1.1, 1.2, 0.9)
		match kind:
			"facility_console":      box_sz = Vector3(1.52, 1.32, 0.78)
			"supply_crate":          box_sz = Vector3(1.12, 0.78, 0.82)
			"server_rack":           box_sz = Vector3(0.96, 2.22, 0.74)
			"wall_monitor_bank":     box_sz = Vector3(2.00, 2.12, 0.48)
			"holo_table":            box_sz = Vector3(1.42, 1.05, 1.42)
			"cryo_containment_pod":  box_sz = Vector3(1.06, 2.36, 1.06)
			"lab_workstation":       box_sz = Vector3(1.70, 1.44, 0.82)
			"power_generator":       box_sz = Vector3(1.62, 1.72, 1.04)
			"comm_terminal":         box_sz = Vector3(0.72, 1.90, 0.56)
			"stone_sarcophagus":     box_sz = Vector3(1.15, 0.95, 2.15)
			"ritual_altar":          box_sz = Vector3(1.45, 1.10, 1.15)
			"skull_pile_brazier":    box_sz = Vector3(1.05, 1.25, 1.05)
			"concrete_barrier":      box_sz = Vector3(2.45, 1.05, 0.45)
			"crypt_chest":           box_sz = Vector3(1.18, 0.55, 0.58)
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = box_sz
		cs.shape = bs
		cs.position = Vector3(0.0, box_sz.y * 0.5, 0.0)
		sb.add_child(cs)
		inst.add_child(sb)
	# Subtle local accent glow on high-tech screens/holograms/cores
	var glow_col := Color.BLACK
	var glow_y := 1.4
	var glow_energy := 0.0
	var glow_range := 4.8
	match kind:
		"holo_table":
			glow_col = Color(0.18, 0.88, 1.0); glow_y = 1.55; glow_energy = 1.65; glow_range = 6.2
		"cryo_containment_pod":
			glow_col = Color(0.16, 0.92, 0.80); glow_y = 1.35; glow_energy = 1.45; glow_range = 5.4
		"wall_monitor_bank":
			glow_col = Color(0.24, 0.82, 1.0); glow_y = 1.55; glow_energy = 1.10; glow_range = 5.0
		"power_generator":
			glow_col = Color(0.25, 0.80, 1.0); glow_y = 1.05; glow_energy = 1.15; glow_range = 4.6
	if glow_energy > 0.0:
		var l := OmniLight3D.new()
		l.position = Vector3(0.0, glow_y, 0.25)
		l.light_color = glow_col
		l.light_energy = glow_energy
		l.omni_range = glow_range
		l.omni_attenuation = 1.25
		l.shadow_enabled = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = 20.0
		l.distance_fade_length = 8.0
		l.light_volumetric_fog_energy = 0.22
		inst.add_child(l)
	return inst


func _spawn_floodlight_tower(base_pos: Vector3, target_pos: Vector3, col: Color,
		spot_energy: float = 11.5, spot_range: float = 34.0, spot_angle: float = 42.0,
		starts_on: bool = true) -> SpotLight3D:
	# Industrial floodlight pole + housing + downward volumetric beam
	var pole := MeshInstance3D.new()
	var pmesh := CylinderMesh.new()
	pmesh.top_radius = 0.09
	pmesh.bottom_radius = 0.14
	pmesh.height = 6.2
	pole.mesh = pmesh
	pole.material_override = _materials[MatId.FORGED_IRON]
	pole.position = base_pos + Vector3(0.0, 3.1, 0.0)
	add_child(pole)

	var head := MeshInstance3D.new()
	var hmesh := BoxMesh.new()
	hmesh.size = Vector3(0.72, 0.34, 0.42)
	head.mesh = hmesh
	var lens_mat := StandardMaterial3D.new()
	lens_mat.albedo_color = col
	lens_mat.emission_enabled = true
	lens_mat.emission = col
	lens_mat.emission_energy_multiplier = 4.2 if starts_on else 0.25
	head.material_override = lens_mat
	head.position = base_pos + Vector3(0.0, 6.25, 0.0)
	add_child(head)
	head.look_at(target_pos, Vector3.UP)

	var spot := SpotLight3D.new()
	spot.position = base_pos + Vector3(0.0, 6.1, 0.0)
	spot.light_color = col
	spot.light_energy = spot_energy
	spot.light_volumetric_fog_energy = 2.8
	spot.spot_range = spot_range
	spot.spot_attenuation = 1.15
	spot.spot_angle = spot_angle
	spot.spot_angle_attenuation = 1.6
	spot.shadow_enabled = true
	spot.visible = starts_on
	add_child(spot)
	spot.look_at(target_pos, Vector3.UP)
	if not starts_on:
		_power_floodlights.append(spot)
	return spot


func _dress_facility_level_s0() -> void:
	# 1. Sector 0: Perimeter Roadblock — crates, security kiosk, warning sign & roadblock floodlight
	for cp in [
		[cell_center(16, 41), 0.15], [cell_center(22, 41), -0.22],
		[cell_center(16, 37), 0.08], [cell_center(22, 37), -0.15],
	]:
		_spawn_facility_prop("supply_crate", cp[0], float(cp[1]))
	# Tactical concrete perimeter barriers with razor wire across roadblock & yard
	for bp in [
		[cell_center(17, 39), 0.06], [cell_center(21, 39), -0.06],
		[cell_center(16, 32), 0.12], [cell_center(23, 32), -0.12],
	]:
		_spawn_facility_prop("concrete_barrier", bp[0], float(bp[1]))
	_spawn_facility_prop("comm_terminal", cell_center(17, 36) + Vector3(0.0, 0.0, 0.35), 0.0)
	_spawn_facility_prop("facility_console", cell_center(21, 36) + Vector3(0.0, 0.0, 0.35), 0.0)
	# Bolted concrete-wall signs flanking the perimeter roadblock opening (flush on z = 36 wall face)
	_spawn_mounted_sign(Vector3(16.5 * CELL_SIZE, 2.35, 36.0 * CELL_SIZE + 0.02),
		"OUTPOST BLACKSPIRE\nPERIMETER CHECKPOINT", Color(0.45, 0.52, 0.58), 0.0, 2.10, 0.72, false, 0.5, "industrial")
	_spawn_mounted_sign(Vector3(22.5 * CELL_SIZE, 2.35, 36.0 * CELL_SIZE + 0.02),
		"AUXILIARY POWER\nWEST GENERATOR YARD", Color(0.76, 0.46, 0.20), 0.0, 2.00, 0.70, false, 0.5, "industrial")

	# 2. Sector 1: Outer Compound Yard — cover crates, perimeter signposting & floodlight towers
	for cp in [
		[cell_center(13, 31), 0.25], [cell_center(26, 31), -0.2],
		[cell_center(15, 26), 0.1], [cell_center(24, 26), -0.35],
		[cell_center(19, 30), 0.4],
	]:
		_spawn_facility_prop("supply_crate", cp[0], float(cp[1]))

	# Main Blast Gate sign bolted flush to the concrete wall beside the gate & above the lintel
	_spawn_mounted_sign(Vector3(19.5 * CELL_SIZE, 5.15, 25.0 * CELL_SIZE + 0.02),
		"MAIN FACILITY GATE\nAUTHORIZED ACCESS ONLY", Color(0.72, 0.24, 0.18), 0.0, 2.55, 0.80, false, 0.5, "industrial")
	_spawn_mounted_sign(Vector3(17.5 * CELL_SIZE, 2.15, 25.0 * CELL_SIZE + 0.02),
		"GATE INTERLOCK\nAUX POWER REQUIRED", Color(0.72, 0.28, 0.18), 0.0, 1.75, 0.62, false, 0.5, "industrial")
	_gate_beacon_light = OmniLight3D.new()
	_gate_beacon_light.position = gate_pos + Vector3(0.0, 3.4, 1.8)
	_gate_beacon_light.light_color = Color(1.0, 0.22, 0.14)
	_gate_beacon_light.light_energy = 3.8
	_gate_beacon_light.omni_range = 12.0
	_gate_beacon_light.shadow_enabled = false
	add_child(_gate_beacon_light)

	# 3. Sector 2: West Generator Yard & Shed — generators, server rack & Auxiliary Breaker Switch
	_spawn_facility_prop("power_generator", cell_center(4, 24), PI * 0.5)
	_spawn_facility_prop("power_generator", cell_center(6, 21), 0.0)
	_spawn_facility_prop("server_rack", cell_center(8, 21), 0.0)
	_spawn_facility_prop("supply_crate", cell_center(8, 30), 0.2)
	_spawn_facility_prop("facility_console", power_switch_pos + Vector3(0.0, 0.0, -0.45), 0.0)
	_power_switch_node = _spawn_industrial_switch(power_switch_pos + Vector3(0.42, 0.90, -0.26), 0.0, 0.78)
	# Weathered industrial wall plaque mounted flush on the north steel wall behind the generator breaker
	_spawn_mounted_sign(Vector3(4.5 * CELL_SIZE, 2.35, 21.0 * CELL_SIZE + 0.02),
		"GENERATOR CONTROL\nAUX POWER BREAKER", Color(0.76, 0.36, 0.18), 0.0, 1.85, 0.64, false, 0.5, "industrial")
	_power_beacon_light = OmniLight3D.new()
	_power_beacon_light.position = power_switch_pos + Vector3(0.0, 2.2, 0.2)
	_power_beacon_light.light_color = Color(1.0, 0.22, 0.14)
	_power_beacon_light.light_energy = 4.4
	_power_beacon_light.omni_range = 12.0
	_power_beacon_light.shadow_enabled = false
	add_child(_power_beacon_light)
	# Subtle light inside secret culvert
	_spawn_facility_light(Vector3(1.5 * CELL_SIZE, 3.4, 22.5 * CELL_SIZE), Color(0.42, 0.80, 0.96), 2.2, 9.0, PI * 0.5, false)

	# 4. Sector 3: Watchtower Catwalk
	_spawn_facility_prop("comm_terminal", cell_center(15, 22) + Vector3(0.0, 1.2, -0.35), 0.0)
	_spawn_facility_prop("supply_crate", cell_center(12, 22) + Vector3(0.0, 1.2, 0.0), 0.3)

	# 5. Sector 4: East Guardhouse — security desks, monitors, Perimeter Keycard & wall-mounted shutter sign
	_spawn_facility_prop("wall_monitor_bank", cell_center(33, 24) + Vector3(0.0, 0.0, -0.65), 0.0)
	_spawn_facility_prop("facility_console", key_pos + Vector3(0.0, 0.0, -0.55), 0.0)
	_spawn_facility_prop("comm_terminal", cell_center(35, 29), -PI * 0.5)
	_spawn_facility_prop("lab_workstation", cell_center(32, 31), PI)
	# Flush on the exterior West concrete wall of the Guardhouse beside the powered shutter
	_spawn_mounted_sign(Vector3(29.0 * CELL_SIZE - 0.02, 2.25, 31.5 * CELL_SIZE),
		"EAST GUARDHOUSE\nSECURITY SHUTTER", Color(0.66, 0.48, 0.22), -PI * 0.5, 1.90, 0.66, false, 0.5, "industrial")

	# 6. Sector 6: Entry Airlock — inner console & wall-mounted transition sign into S1 Outpost Blackspire
	_spawn_facility_prop("facility_console", exit_pos + Vector3(0.0, 0.0, -0.45), 0.0)
	_exit_switch_node = _spawn_industrial_switch(exit_pos + Vector3(0.42, 0.90, -0.26), 0.0, 0.78)
	_spawn_facility_prop("wall_monitor_bank", exit_pos + Vector3(-3.0, 0.0, -0.2), PI * 0.15)
	_spawn_facility_prop("comm_terminal", exit_pos + Vector3(3.0, 0.0, -0.2), -PI * 0.15)
	_spawn_mounted_sign(Vector3(19.5 * CELL_SIZE, 2.55, 13.0 * CELL_SIZE + 0.02),
		"AIRLOCK CONTROL\nOUTPOST BLACKSPIRE", Color(0.28, 0.62, 0.48), 0.0, 2.35, 0.72, false, 0.5, "industrial")
	var airlock_light := OmniLight3D.new()
	airlock_light.position = exit_pos + Vector3(0.0, 2.5, 0.3)
	airlock_light.light_color = Color(0.28, 1.0, 0.56)
	airlock_light.light_energy = 5.0
	airlock_light.omni_range = 14.0
	airlock_light.shadow_enabled = false
	add_child(airlock_light)

	# 7. Stormy Dusk Outdoor Floodlights (Volumetric beams slicing through heavy fog!)
	var sodium := Color(1.0, 0.78, 0.48)
	var halogen := Color(0.86, 0.92, 1.0)
	# Always-on emergency battery floodlights (Roadblock + Main Gate + Generator Yard hint)
	_spawn_floodlight_tower(cell_center(15, 36), cell_center(19, 40), sodium, 10.5, 32.0, 44.0, true)
	_spawn_floodlight_tower(cell_center(23, 35), cell_center(19, 31), halogen, 11.0, 34.0, 42.0, true)
	_spawn_floodlight_tower(cell_center(12, 24) + Vector3(0.0, 1.2, 0.0), cell_center(19, 27), halogen, 13.0, 38.0, 45.0, true)
	_spawn_floodlight_tower(cell_center(10, 26), cell_center(6, 26), sodium, 9.5, 26.0, 44.0, true)

	# Auxiliary-powered floodlights (dark until player throws the Breaker Switch -> compound lights up!)
	_spawn_floodlight_tower(cell_center(27, 25), cell_center(21, 25), halogen, 14.0, 38.0, 46.0, false)
	_spawn_floodlight_tower(cell_center(28, 33), cell_center(29, 29), sodium, 12.5, 34.0, 44.0, false)

	# Interior room lighting (Guardhouse dimly lit through windows so Keycard is visible; brightens on power)
	_spawn_facility_light(Vector3(33.5 * CELL_SIZE, 4.1, 26.5 * CELL_SIZE), Color(0.95, 0.76, 0.46), 2.4, 15.0, 0.0, true, "bulkhead_lamp")
	var guard_boost := OmniLight3D.new()
	guard_boost.position = Vector3(33.5 * CELL_SIZE, 3.8, 29.5 * CELL_SIZE)
	guard_boost.light_color = halogen
	guard_boost.light_energy = 3.2
	guard_boost.omni_range = 16.0
	guard_boost.visible = false
	add_child(guard_boost)
	_power_floodlights.append(guard_boost)

	# Entry Airlock interior fluorescents
	_spawn_facility_light(Vector3(17.5 * CELL_SIZE, 4.6, 16.5 * CELL_SIZE), Color(0.86, 0.92, 0.90), 2.8, 16.0)
	_spawn_facility_light(Vector3(21.5 * CELL_SIZE, 4.6, 16.5 * CELL_SIZE), Color(0.86, 0.92, 0.90), 2.8, 16.0)


func _dress_facility_level_0() -> void:
	# 1. Surface Courtyard crates, checkpoint kiosk & facility entrance sign
	for cp in [
		[cell_center(5, 39), 0.15], [cell_center(12, 39), -0.2],
		[cell_center(5, 35), 0.0], [cell_center(12, 35), 0.3],
	]:
		_spawn_facility_prop("supply_crate", cp[0], float(cp[1]))
	_spawn_facility_prop("concrete_barrier", cell_center(7, 37), 0.05)
	_spawn_facility_prop("concrete_barrier", cell_center(10, 37), -0.05)
	_spawn_facility_prop("comm_terminal", cell_center(6, 33) + Vector3(0.0, 0.0, 0.45), 0.0)
	_spawn_facility_prop("comm_terminal", cell_center(11, 33) + Vector3(0.0, 0.0, 0.45), 0.0)
	_spawn_mounted_sign(Vector3(9.0 * CELL_SIZE, 4.45, 33.0 * CELL_SIZE + 0.02),
		"OUTPOST BLACKSPIRE\nSECTOR A — CHECKPOINT", Color(0.45, 0.54, 0.62), 0.0, 2.65, 0.78, false, 0.5, "industrial")

	# 2. Sector 1: Security Checkpoint — consoles, monitor banks & "SECURITY // IN CASE OF EMERGENCY" Revolver Box
	_spawn_facility_prop("facility_console", cell_center(5, 28), 0.4)
	_spawn_facility_prop("facility_console", cell_center(12, 28), -0.4)
	_spawn_facility_prop("wall_monitor_bank", cell_center(4, 25) + Vector3(-0.65, 0.0, 0.0), PI * 0.5)
	_spawn_facility_prop("wall_monitor_bank", cell_center(13, 25) + Vector3(0.65, 0.0, 0.0), -PI * 0.5)
	_spawn_facility_prop("comm_terminal", cell_center(5, 22), 0.2)
	_spawn_facility_prop("comm_terminal", cell_center(12, 22), -0.2)
	_spawn_model("emergency_case", emergency_case_pos + Vector3(0, 0, -0.18), 0.0)
	_spawn_mounted_sign(emergency_case_pos + Vector3(0, 1.56, -0.22),
		"SECURITY SIDEARM\nEMERGENCY USE ONLY", Color(0.72, 0.22, 0.18), 0.0, 1.24, 0.46, true, 0.34, "industrial")

	# 3. Sector 2: Research Wing — central Holo-Table, Cryo Containment Pods, Lab Workstations & Server Racks
	for rx in [4, 5, 12, 13]:
		_spawn_facility_prop("server_rack", cell_center(rx, 11), 0.0)
	_spawn_facility_prop("holo_table", cell_center(8, 13) + Vector3(0.5 * CELL_SIZE, 0.0, 0.0), 0.0)
	_spawn_facility_prop("cryo_containment_pod", cell_center(3, 11), PI * 0.5)
	_spawn_facility_prop("cryo_containment_pod", cell_center(3, 15), PI * 0.5)
	_spawn_facility_prop("cryo_containment_pod", cell_center(14, 11), -PI * 0.5)
	_spawn_facility_prop("lab_workstation", cell_center(6, 16), PI)
	_spawn_facility_prop("lab_workstation", cell_center(11, 16), PI)
	_spawn_facility_prop("wall_monitor_bank", cell_center(8, 10) + Vector3(0.5 * CELL_SIZE, 0.0, -0.65), 0.0)
	_spawn_facility_prop("supply_crate", cell_center(4, 16), 0.25)

	# 4. Sector 3: Armory Corridor — tactical cover crates, monitor bank & keycard desk
	for cp in [
		[cell_center(21, 12), 0.1], [cell_center(24, 16), -0.15],
		[cell_center(25, 12), 0.25], [cell_center(21, 16), 0.0],
	]:
		_spawn_facility_prop("supply_crate", cp[0], float(cp[1]))
	_spawn_facility_prop("wall_monitor_bank", cell_center(24, 10) + Vector3(0.0, 0.0, -0.65), 0.0)
	_spawn_facility_prop("lab_workstation", cell_center(28, 16), -PI * 0.5)
	_spawn_facility_prop("facility_console", key_pos + Vector3(0, 0, -0.55), 0.0)
	_spawn_facility_prop("comm_terminal", cell_center(28, 13), -PI * 0.5)

	# 5. Sector 4: Power Substation — Power Generators, Server Banks & Crates near the rock breach
	_spawn_facility_prop("server_rack", cell_center(20, 23), PI * 0.5)
	_spawn_facility_prop("server_rack", cell_center(20, 25), PI * 0.5)
	_spawn_facility_prop("power_generator", cell_center(20, 27), PI * 0.5)
	_spawn_facility_prop("power_generator", cell_center(23, 23), 0.0)
	_spawn_facility_prop("power_generator", cell_center(26, 23), 0.0)
	_spawn_facility_prop("supply_crate", cell_center(23, 25), 0.4)

	# 6. Sector 6: Excavation Lift Bay — illuminated Descent Lift Console, Monitor Bank & Comm Terminals
	_spawn_facility_prop("facility_console", exit_pos + Vector3(0, 0, 0.35), PI)
	_exit_switch_node = _spawn_industrial_switch(exit_pos + Vector3(-0.42, 0.90, 0.16), PI, 0.78)
	_spawn_facility_prop("wall_monitor_bank", exit_pos + Vector3(-3.2, 0.0, 0.2), PI * 0.85)
	_spawn_facility_prop("comm_terminal", exit_pos + Vector3(3.0, 0.0, 0.2), -PI * 0.85)
	# Mounted flush on the south shaft wall directly behind the Excavation Lift console
	_spawn_mounted_sign(Vector3(24.5 * CELL_SIZE, 2.45, 42.0 * CELL_SIZE - 0.02),
		"ELEVATOR CONTROL\nSUB-LEVEL 1 LIFT", Color(0.28, 0.62, 0.48), PI, 2.25, 0.70, false, 0.5, "industrial")
	var lift_light := OmniLight3D.new()
	lift_light.position = exit_pos + Vector3(0, 2.4, -0.3)
	lift_light.light_color = Color(0.28, 1.0, 0.56)
	lift_light.light_energy = 5.2
	lift_light.omni_range = 14.0
	lift_light.shadow_enabled = false
	add_child(lift_light)

	# 7. Progressive Facility Lighting (Aged Industrial Fluorescent -> Warning Amber -> Emergency Red -> Floodlit Dig Site)
	var cool := Color(0.88, 0.92, 0.89)
	var warn_amber := Color(0.96, 0.58, 0.22)
	var emerg_red := Color(0.95, 0.22, 0.14)
	var flood := Color(0.90, 0.91, 0.92)

	# Sector 1: Industrial fluorescent hall (grounded, non-blown-out)
	_spawn_facility_light(Vector3(6.5 * CELL_SIZE, 4.2, 27.0 * CELL_SIZE), cool, 2.7, 17.0)
	_spawn_facility_light(Vector3(11.5 * CELL_SIZE, 4.2, 27.0 * CELL_SIZE), cool, 2.7, 17.0)
	_spawn_facility_light(Vector3(9.0 * CELL_SIZE, 4.2, 25.0 * CELL_SIZE), cool, 3.0, 17.0)
	_spawn_facility_light(Vector3(6.5 * CELL_SIZE, 4.2, 22.5 * CELL_SIZE), cool, 2.6, 17.0)
	_spawn_facility_light(Vector3(11.5 * CELL_SIZE, 4.2, 22.5 * CELL_SIZE), cool, 2.6, 17.0)

	# Sector 2: Research Wing (West side industrial white, amber warning near breach)
	_spawn_facility_light(Vector3(6.0 * CELL_SIZE, 4.6, 14.5 * CELL_SIZE), cool, 2.6, 17.0)
	_spawn_facility_light(Vector3(11.5 * CELL_SIZE, 4.6, 14.0 * CELL_SIZE), warn_amber, 2.6, 16.0)
	_spawn_facility_light(Vector3(1.5 * CELL_SIZE, 3.8, 13.5 * CELL_SIZE), Color(0.45, 0.82, 0.95), 2.1, 10.0, PI * 0.5, false)

	# Sector 3: Armory Corridor
	_spawn_facility_light(Vector3(21.5 * CELL_SIZE, 4.8, 14.0 * CELL_SIZE), cool, 2.8, 18.0)
	_spawn_facility_light(Vector3(26.5 * CELL_SIZE, 4.8, 14.0 * CELL_SIZE), cool, 2.8, 18.0)

	# Sector 4: Power Substation (power failing — amber + emergency red breach glow)
	_spawn_facility_light(Vector3(22.0 * CELL_SIZE, 5.2, 24.5 * CELL_SIZE), warn_amber, 2.7, 17.0)
	_spawn_facility_light(Vector3(27.5 * CELL_SIZE, 5.2, 27.5 * CELL_SIZE), emerg_red, 3.4, 18.0)

	# Sector 5 & 6: Airlock & Excavation Lift Bay (industrial floodlights)
	_spawn_facility_light(Vector3(24.5 * CELL_SIZE, 4.4, 32.5 * CELL_SIZE), warn_amber, 2.5, 14.0)
	_spawn_facility_light(Vector3(21.5 * CELL_SIZE, 7.0, 37.5 * CELL_SIZE), flood, 3.4, 21.0)
	_spawn_facility_light(Vector3(27.5 * CELL_SIZE, 7.0, 37.5 * CELL_SIZE), flood, 3.4, 21.0)


func try_interact(pos: Vector3, has_key: bool = true) -> String:
	# Check Auxiliary Power Breaker Switch (e.g., S0 Perimeter Approach)
	if not power_restored and power_switch_pos != Vector3.ZERO and pos.distance_to(power_switch_pos) < 4.0:
		power_restored = true
		if _power_beacon_light and is_instance_valid(_power_beacon_light):
			_power_beacon_light.light_color = Color(0.24, 1.0, 0.52)
			_power_beacon_light.light_energy = 4.6
		_flip_industrial_switch(_power_switch_node)
		if _gate_beacon_light and is_instance_valid(_gate_beacon_light):
			_gate_beacon_light.light_color = Color(1.0, 0.72, 0.22)
			_gate_beacon_light.light_energy = 4.2
		for fl in _power_floodlights:
			if fl is Light3D and is_instance_valid(fl):
				fl.visible = true
		# Auto-open any powered security shutters now that auxiliary power is online
		for d in custom_doors:
			if bool(d.get("requires_power", false)) and not bool(d.is_open):
				d.is_open = true
				_open_door_cells[int(d.cidx)] = true
				if d.col and is_instance_valid(d.col):
					d.col.queue_free()
					d.col = null
				var dnode_p: Node3D = d.node
				if dnode_p and is_instance_valid(dnode_p):
					var tw_p := create_tween()
					tw_p.tween_property(dnode_p, "position:y", dnode_p.position.y + float(d.door_h) - 0.15, 0.85).set_trans(Tween.TRANS_SINE)
		return "AUXILIARY POWER RESTORED — FLOODLIGHTS & GUARDHOUSE SHUTTER ONLINE!"
	# Check interactive Blackspire Security Lore Terminals
	for term in lore_terminals:
		if pos.distance_to(term.pos) < 3.8:
			term.read = true
			return String(term.log_text)
	# Check Crucible Foundry Override Switches (vault unlocks + repeatable Smelter Purge)
	for sw in crucible_switches:
		if not bool(sw.activated) and pos.distance_to(sw.pos) < 3.8:
			sw.activated = true
			_flip_industrial_switch(sw.switch_node)
			var bl: OmniLight3D = sw.beacon_light
			if bl and is_instance_valid(bl):
				bl.light_color = Color(0.24, 1.0, 0.52)
				bl.light_energy = 4.2
			var target_id := String(sw.id)
			if target_id == "smelter_purge":
				return "SMELTER_PURGE_ACTIVATED"
			for d in custom_doors:
				if String(d.get("locked_by_switch", "")) == target_id and not bool(d.is_open):
					d.is_open = true
					_open_door_cells[int(d.cidx)] = true
					if d.col and is_instance_valid(d.col):
						d.col.queue_free()
						d.col = null
					var dnode_sw: Node3D = d.node
					if dnode_sw and is_instance_valid(dnode_sw):
						var tw_sw := create_tween()
						tw_sw.tween_property(dnode_sw, "position:y", dnode_sw.position.y + float(d.door_h) - 0.15, 0.85).set_trans(Tween.TRANS_SINE)
			var vpos: Vector3 = sw.get("vault_light_pos", Vector3.ZERO)
			if vpos != Vector3.ZERO:
				var vlt := OmniLight3D.new()
				vlt.light_color = sw.get("vault_light_color", Color(1.0, 0.72, 0.28))
				vlt.light_energy = 3.6
				vlt.omni_range = 11.5
				vlt.position = vpos
				add_child(vlt)
			return String(sw.unlock_msg)
	# Check standard interactive doors first
	for d in custom_doors:
		if not bool(d.is_open) and pos.distance_to(d.pos) < 3.5:
			var lock_sw := String(d.get("locked_by_switch", ""))
			if not lock_sw.is_empty():
				return "VAULT SEALED — %s!" % String(d.get("locked_hint", "FIND OVERRIDE SWITCH"))
			if bool(d.get("requires_power", false)) and not power_restored:
				return "SECURITY SHUTTER UNPOWERED — RESTORE GENERATOR BREAKER IN WEST YARD"
			d.is_open = true
			_open_door_cells[int(d.cidx)] = true
			if d.col and is_instance_valid(d.col):
				d.col.queue_free()
				d.col = null
			var dnode: Node3D = d.node
			if dnode and is_instance_valid(dnode):
				var tw_d := create_tween()
				tw_d.tween_property(dnode, "position:y", dnode.position.y + float(d.door_h) - 0.15, 0.65).set_trans(Tween.TRANS_SINE)
			return "BLAST DOOR OPENED!" if is_facility_theme() else "IRON DOOR OPENED!"
	if is_exit_switch_level() and not exit_activated and exit_pos != Vector3.ZERO and pos.distance_to(exit_pos) < 4.2:
		exit_activated = true
		_flip_industrial_switch(_exit_switch_node)
		if _exit_beacon_light and is_instance_valid(_exit_beacon_light):
			_exit_beacon_light.light_color = Color(0.24, 1.0, 0.52)
			_exit_beacon_light.light_energy = 4.2
		return "EXIT_SWITCH_ACTIVATED"
	if not secret_open and secret_pos != Vector3.ZERO and pos.distance_to(secret_pos) < 4.0:
		secret_open = true
		if _secret_col and is_instance_valid(_secret_col):
			_secret_col.queue_free()
			_secret_col = null
		if _secret_node and is_instance_valid(_secret_node):
			var tw := create_tween()
			tw.tween_property(_secret_node, "position:y", _secret_node.position.y - _secret_drop_h, 1.2).set_trans(Tween.TRANS_SINE)
		var sec_lt := OmniLight3D.new()
		sec_lt.light_color = Color(0.76, 0.68, 1.0) if not is_facility_theme() else Color(0.68, 0.90, 1.0)
		sec_lt.light_energy = 2.8
		sec_lt.omni_range = 9.0
		sec_lt.position = secret_pos + Vector3(0.0, 2.2, 0.0)
		add_child(sec_lt)
		return "MAINTENANCE PANEL OPENED!" if is_facility_theme() else "SECRET ALCOVE UNCOVERED!"
	if not gate_open and gate_pos != Vector3.ZERO and pos.distance_to(gate_pos) < 4.5:
		if not power_restored:
			return "MAIN GATE UNPOWERED — RESTORE GENERATOR BREAKER IN WEST YARD"
		if not has_key:
			if current_level == -4:
				return "MAIN GATE SEALED — FIND PERIMETER KEYCARD IN EAST GUARDHOUSE"
			if is_facility_theme():
				return "AIRLOCK SEALED — FIND THE SECURITY KEYCARD IN THE ARMORY"
			return "IRON GATE LOCKED — FIND THE IRON KEY IN THE BONE OSSUARY"
		gate_open = true
		if _gate_col and is_instance_valid(_gate_col):
			_gate_col.queue_free()
			_gate_col = null
		if _gate_node and is_instance_valid(_gate_node):
			var tw := create_tween()
			tw.tween_property(_gate_node, "position:y", _gate_node.position.y + 4.2, 1.3).set_trans(Tween.TRANS_SINE)
		if current_level == -4:
			return "PERIMETER BLAST GATE OPENED!"
		return "EXCAVATION AIRLOCK OPENED!" if is_facility_theme() else "IRON PORTCULLIS RAISED!"
	return ""


func _stamp_env_decal(pos: Vector3, normal: Vector3, kind: int, size_m: float = 2.0,
		em_energy: float = 0.0, rot_y: float = 0.0, alpha: float = 0.90) -> Decal:
	var tset := DecalLibrary.get_set(kind)
	var d := Decal.new()
	d.texture_albedo = tset.albedo
	if tset.orm != null:
		d.texture_orm = tset.orm
	if tset.emission != null and em_energy > 0.0:
		d.texture_emission = tset.emission
		d.emission_energy = em_energy
	d.size = Vector3(size_m, 0.55, size_m)
	d.modulate = Color(1, 1, 1, alpha)
	d.cull_mask = 1
	d.position = pos + normal * 0.04
	add_child(d)
	if absf(normal.y) < 0.92:
		d.look_at(d.position + normal, Vector3.UP)
		d.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	if absf(rot_y) > 0.001:
		d.rotate_object_local(Vector3.UP, rot_y)
	_env_decal_count += 1
	return d


func _find_nearby_floor(world_pos: Vector3, offsets: Array) -> Vector3:
	var gx0 := int(floor(world_pos.x / CELL_SIZE))
	var gz0 := int(floor(world_pos.z / CELL_SIZE))
	for off in offsets:
		var nx: int = gx0 + int(off[0])
		var nz: int = gz0 + int(off[1])
		if is_walkable_cell(nx, nz, false):
			return cell_center(nx, nz)
	return Vector3.ZERO


func _dress_hellscape_and_signposting() -> void:
	if is_facility_theme():
		# Restrained, suspenseful surface storytelling: subtle secret hint, fallen guards & dried blood only in Sectors 2+
		var sgx0 := int(floor(secret_pos.x / CELL_SIZE))
		var sgz0 := int(floor(secret_pos.z / CELL_SIZE))
		for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
			var nx0: int = sgx0 + int(d[0])
			var nz0: int = sgz0 + int(d[1])
			if is_walkable_cell(nx0, nz0, false):
				var hp0 := cell_center(nx0, nz0)
				_stamp_env_decal(hp0, Vector3.UP, DecalLibrary.Kind.TRAP_WARNING, 1.65, 0.35, 0.0, 0.78)
				break
		# Fallen security personnel & dried bloodstains
		if current_level == -3:
			var lab_fallen := _find_nearby_floor(cell_center(11, 13), [[1, 0], [0, -1], [-1, 0]])
			if lab_fallen != Vector3.ZERO:
				_spawn_model("fallen_challenger", lab_fallen, 1.1)
				_dread_prop_count += 1
				_stamp_env_decal(lab_fallen + Vector3(0.2, 0.0, 0.1), Vector3.UP, DecalLibrary.Kind.DRIED_BLOOD, 1.35, 0.0, 0.5, 0.78)
			_stamp_env_decal(cell_center(27, 27), Vector3.UP, DecalLibrary.Kind.SCORCH, 2.8, 0.0, 0.3, 0.85)
		var airlock_fallen := _find_nearby_floor(gate_pos, [[-1, -1], [1, -1], [0, -2], [1, 1], [-1, 1]])
		if airlock_fallen != Vector3.ZERO:
			_spawn_model("fallen_challenger", airlock_fallen, -0.7)
			_dread_prop_count += 1
			_stamp_env_decal(airlock_fallen, Vector3.UP, DecalLibrary.Kind.DRIED_BLOOD, 1.55, 0.0, 1.8, 0.82)
		_apply_facility_aging_pass()
		_sprinkle_fallen_skeletons(8)
		return

	var hell_tier := current_level - 1 # 0..4 (L1..L5)
	_apply_dungeon_aging_pass()

	# 1. Massive Boss Arena Summoning Sigil (escalates size & emission L1 -> L5)
	var boss_sigil_sz := 7.6 if hell_tier <= 1 else (9.0 if hell_tier <= 3 else 11.2)
	var boss_sigil_em := 0.85 if hell_tier <= 1 else (1.75 if hell_tier <= 3 else 2.85)
	_stamp_env_decal(boss_pos, Vector3.UP, DecalLibrary.Kind.SIGIL_BOSS, boss_sigil_sz, boss_sigil_em, 0.0, 0.94)

	# 2. Weapon Shrine Runic Circles
	for ws in weapon_spawns:
		var wpos: Vector3 = ws[1]
		_stamp_env_decal(wpos, Vector3.UP, DecalLibrary.Kind.SIGIL_SHRINE, 2.85, 1.15 + hell_tier * 0.15, 0.0, 0.92)

	# 3. Enemy Spawn Summoning Rings (subtle charred soot on L1-L2; active ember on L3-L5)
	var spawn_em := 0.0 if hell_tier <= 1 else (0.75 if hell_tier <= 3 else 1.45)
	var spawn_step := 3 if hell_tier <= 1 else 2
	for i in enemy_spawns.size():
		var sp: Array = enemy_spawns[i]
		var arch: int = int(sp[0])
		var sp_pos: Vector3 = sp[1]
		var is_notable := (arch == 2 or arch == 4 or arch == 5 or arch == 7) or (i % spawn_step == 0)
		if is_notable and is_walkable_world(sp_pos, false):
			var floor_p := Vector3(sp_pos.x, get_floor_height_at(sp_pos), sp_pos.z)
			_stamp_env_decal(floor_p, Vector3.UP, DecalLibrary.Kind.SIGIL_SPAWN, 2.25, spawn_em, float(i) * 0.7, 0.82)

	# 4. Trap Warning Runes + Matte Dried Bloodstains around spike grates
	for i in trap_spawns.size():
		var tpos: Vector3 = trap_spawns[i]
		_stamp_env_decal(tpos, Vector3.UP, DecalLibrary.Kind.TRAP_WARNING, 2.35, 0.45, 0.0, 0.86)
		var off_a := Vector3(0.85 if (i % 2 == 0) else -0.85, 0.0, 0.65)
		_stamp_env_decal(tpos + off_a, Vector3.UP, DecalLibrary.Kind.DRIED_BLOOD, 1.25, 0.0, float(i) * 1.3, 0.82)

	# 5. Secret Alcove Environmental Hint (ash/blood smear + single mismatched rune aimed at secret wall)
	var sgx := int(floor(secret_pos.x / CELL_SIZE))
	var sgz := int(floor(secret_pos.z / CELL_SIZE))
	for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
		var nx: int = sgx + int(d[0])
		var nz: int = sgz + int(d[1])
		if is_walkable_cell(nx, nz, false):
			var hint_pos := cell_center(nx, nz)
			var to_sec := Vector3(secret_pos.x - hint_pos.x, 0.0, secret_pos.z - hint_pos.z)
			var yaw := atan2(-to_sec.x, -to_sec.z)
			_stamp_env_decal(hint_pos, Vector3.UP, DecalLibrary.Kind.SECRET_HINT, 1.95, 0.65, yaw, 0.88)
			break

	# 6. Fallen Challengers (low, slumped, matte) near Iron Gate & Boss Approach
	var gate_fallen := _find_nearby_floor(gate_pos, [[-1, 1], [1, 1], [-1, -1], [1, -1], [0, 2]])
	if gate_fallen != Vector3.ZERO:
		_spawn_model("fallen_challenger", gate_fallen, 0.65)
		_dread_prop_count += 1
		_stamp_env_decal(gate_fallen + Vector3(0.25, 0.0, 0.15), Vector3.UP, DecalLibrary.Kind.DRIED_BLOOD, 1.55, 0.0, 0.4, 0.85)
	var boss_fallen := _find_nearby_floor(boss_pos, [[-2, 2], [2, 2], [-2, -2], [2, -2]])
	if boss_fallen != Vector3.ZERO:
		_spawn_model("fallen_challenger", boss_fallen, -1.2)
		_dread_prop_count += 1
		_stamp_env_decal(boss_fallen, Vector3.UP, DecalLibrary.Kind.DRIED_BLOOD, 1.45, 0.0, 2.1, 0.82)

	# 7. Hanging Iron Cages over Lava Chasms & High Vaulted Ceilings (escalates L1 -> L5)
	var cage_cap := 3 if hell_tier <= 1 else (7 if hell_tier <= 3 else 10)
	var cage_mod := 13 if hell_tier <= 1 else (7 if hell_tier <= 3 else 5)
	var cages_placed := 0
	for gz in GRID_H:
		if cages_placed >= cage_cap:
			break
		for gx in GRID_W:
			if cages_placed >= cage_cap:
				break
			var c: Dictionary = cells[_idx(gx, gz)]
			var over_lava: bool = (c.type == CellType.LAVA and c.ceil_h >= 4.8)
			var high_vault: bool = (c.type == CellType.FLOOR and c.ceil_h >= 6.8 and hell_tier >= 2)
			if (over_lava or high_vault) and ((gx * 11 + gz * 17 + current_level * 3) % cage_mod == 0):
				var cc := cell_center(gx, gz)
				_spawn_model("hanging_cage", Vector3(cc.x, c.ceil_h, cc.z), float((gx + gz) % 6) * 1.05)
				_dread_prop_count += 1
				cages_placed += 1

	# 8. Ritual Altars & Skull-Pile Braziers / L5 Bone-and-Iron Monuments (L3-L5 escalation)
	if hell_tier >= 2:
		var altar_pos := _find_nearby_floor(key_pos, [[2, 0], [-2, 0], [0, 2], [0, -2]])
		if altar_pos != Vector3.ZERO:
			_spawn_model("ritual_altar", altar_pos, 0.0)
			_spawn_model("dungeon_candle", altar_pos + Vector3(0.0, 1.28, -0.35), 0.0)
			_dread_prop_count += 1
			_stamp_env_decal(altar_pos, Vector3.UP, DecalLibrary.Kind.SIGIL_SPAWN, 3.2, 1.05, 0.0, 0.88)

		var pyre_scale := Vector3(1.45, 1.55, 1.45) if hell_tier == 4 else Vector3.ONE
		for off in [[-3, 2], [3, 2], [-3, -2], [3, -2]]:
			var ppos := _find_nearby_floor(boss_pos, [off])
			if ppos != Vector3.ZERO and ppos.distance_to(boss_pos) > 4.5:
				_spawn_model("skull_pile_brazier", ppos, 0.0, pyre_scale)
				_dread_prop_count += 1
				if hell_tier == 4:
					_stamp_env_decal(ppos, Vector3.UP, DecalLibrary.Kind.DRIED_BLOOD, 2.0, 0.0, float(off[0]), 0.82)

		if hell_tier == 4:
			var throne_altar := _find_nearby_floor(boss_pos, [[0, -3], [0, -2], [-2, -3]])
			if throne_altar != Vector3.ZERO:
				_spawn_model("ritual_altar", throne_altar, 0.0, Vector3(1.25, 1.25, 1.25))
				_spawn_model("dungeon_candle", throne_altar + Vector3(0.0, 1.60, -0.42), 0.0)
				_dread_prop_count += 1
	_sprinkle_fallen_skeletons(8)


func _furnace_vents_to_arr() -> Array:
	var out: Array = []
	for fv in furnace_vents:
		if fv is Array and fv.size() >= 2:
			out.append({"pos": _vec3_to_arr(fv[0]), "phase": float(fv[1])})
		elif fv is Vector3:
			out.append({"pos": _vec3_to_arr(fv), "phase": 0.0})
	return out


func get_stats() -> Dictionary:
	return {
		"sectors": SECTOR_NAMES.size(),
		"materials": _materials.size(),
		"models": _models.size(),
		"props": _prop_count,
		"torches": _torch_count,
		"env_decals": _env_decal_count,
		"dread_props": _dread_prop_count,
	}


static func _vec3_to_arr(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


static func _arr_to_vec3(a: Variant) -> Vector3:
	if a is Vector3:
		return a
	if a is Array and a.size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


func export_to_dict() -> Dictionary:
	var cell_list: Array = []
	for gz in GRID_H:
		for gx in GRID_W:
			var c: Dictionary = cells[_idx(gx, gz)]
			if int(c.type) == CellType.SOLID:
				continue
			var entry := {
				"x": gx,
				"z": gz,
				"t": int(c.type),
				"fh": snappedf(float(c.floor_h), 0.01),
				"ch": snappedf(float(c.ceil_h), 0.01),
				"sid": int(c.sector_id),
				"wm": int(c.wall_mat),
				"fm": int(c.floor_mat),
				"cm": int(c.ceil_mat),
			}
			if bool(c.get("open_sky", false)):
				entry["sky"] = true
			if c.has("rot"):
				entry["rot"] = int(c.rot)
			cell_list.append(entry)

	var es_out: Array = []
	for sp in enemy_spawns:
		es_out.append({"arch": int(sp[0]), "pos": _vec3_to_arr(sp[1]), "sid": int(sp[2])})
	var pk_out: Array = []
	for pk in pickup_spawns:
		pk_out.append({"kind": int(pk[0]), "pos": _vec3_to_arr(pk[1])})
	var wp_out: Array = []
	for wp in weapon_spawns:
		wp_out.append({"wid": int(wp[0]), "pos": _vec3_to_arr(wp[1])})
	var urn_out: Array = []
	for u in urn_spawns:
		if u is Array and u.size() >= 2:
			urn_out.append({"pos": _vec3_to_arr(u[0]), "loot": int(u[1])})
		elif u is Vector3:
			urn_out.append({"pos": _vec3_to_arr(u), "loot": 0})
	var trap_out: Array = []
	for tr in trap_spawns:
		trap_out.append(_vec3_to_arr(tr))
	var jp_out: Array = []
	for jp in jump_pads:
		if jp is Array and jp.size() >= 2:
			jp_out.append({"pos": _vec3_to_arr(jp[0]), "vel_y": float(jp[1])})
		elif jp is Vector3:
			jp_out.append({"pos": _vec3_to_arr(jp), "vel_y": 14.5})
	var boss_out: Dictionary = {}
	if not boss_info.is_empty():
		boss_out = {
			"arch": int(boss_info.arch),
			"pos": _vec3_to_arr(boss_info.pos),
			"name": String(boss_info.name),
			"hp_mult": float(boss_info.get("hp_mult", 1.0)),
			"role": String(boss_info.get("role", "pit_fiend")),
		}

	var theme_str := custom_theme if custom_map_mode else ("facility" if is_facility_theme() else "dungeon")
	var exit_str := custom_exit_mode if custom_map_mode else ("exit_switch" if is_exit_switch_level() else "boss")
	return {
		"version": 1,
		"title": get_level_title(),
		"theme": theme_str,
		"exit_mode": exit_str,
		"player_start": _vec3_to_arr(player_start),
		"key_pos": _vec3_to_arr(key_pos),
		"exit_pos": _vec3_to_arr(exit_pos),
		"gate_pos": _vec3_to_arr(gate_pos),
		"secret_pos": _vec3_to_arr(secret_pos),
		"boss_info": boss_out,
		"cells": cell_list,
		"enemy_spawns": es_out,
		"pickup_spawns": pk_out,
		"weapon_spawns": wp_out,
		"urn_spawns": urn_out,
		"trap_spawns": trap_out,
		"jump_pads": jp_out,
		"water_zones": water_zones.duplicate(true),
		"furnace_vents": _furnace_vents_to_arr(),
		"lights": custom_lights.duplicate(true),
		"props": custom_props.duplicate(true),
	}


func build_from_dict(data: Dictionary, editor_mode: bool = false) -> void:
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()

	custom_map_mode = true
	custom_theme = String(data.get("theme", "dungeon"))
	custom_title = String(data.get("title", "Custom Level"))
	custom_exit_mode = String(data.get("exit_mode", "exit_switch"))
	current_level = 0 if custom_theme == "facility" else 1
	active_sector_names = [custom_title, custom_title, custom_title, custom_title, custom_title, custom_title, custom_title]

	enemy_spawns.clear()
	pickup_spawns.clear()
	weapon_spawns.clear()
	urn_spawns.clear()
	trap_spawns.clear()
	lava_ramps.clear()
	_level_braziers.clear()
	_level_fills.clear()
	_level_lava_lights.clear()
	water_zones.clear()
	furnace_vents.clear()
	jump_pads.clear()
	custom_lights.clear()
	custom_props.clear()
	crucible_switches.clear()
	crucible_powerup_spawns.clear()
	sleeper_corpse_candidates.clear()
	custom_doors.clear()
	_open_door_cells.clear()
	boss_info = {}
	player_start = _arr_to_vec3(data.get("player_start", [57.2, 0.0, 57.2]))
	key_pos = _arr_to_vec3(data.get("key_pos", [0.0, 0.0, 0.0]))
	exit_pos = _arr_to_vec3(data.get("exit_pos", [0.0, 0.0, 0.0]))
	gate_pos = _arr_to_vec3(data.get("gate_pos", [0.0, 0.0, 0.0]))
	secret_pos = _arr_to_vec3(data.get("secret_pos", [0.0, 0.0, 0.0]))
	emergency_case_pos = Vector3.ZERO
	power_switch_pos = Vector3.ZERO
	power_restored = true
	_power_beacon_light = null
	_gate_beacon_light = null
	_power_switch_node = null
	_exit_switch_node = null
	_exit_beacon_light = null
	_power_floodlights.clear()
	_powered_door_cells.clear()
	exit_activated = false
	gate_open = false
	secret_open = false
	_gate_node = null
	_gate_col = null
	_secret_node = null
	_secret_col = null
	_secret_rune_mats.clear()
	_secret_rune_light = null
	_secret_reveal_val = 0.0
	lore_terminals.clear()
	_flicker_lights.clear()
	_torch_count = 0
	_prop_count = 0
	_env_decal_count = 0
	_dread_prop_count = 0
	_facility_aging_applied = false
	_dungeon_aging_applied = false

	if _materials.is_empty():
		_init_materials_and_models()

	cells.resize(GRID_W * GRID_H)
	for i in cells.size():
		cells[i] = {
			"type": CellType.SOLID,
			"floor_h": 0.0,
			"ceil_h": 4.2,
			"sector_id": 0,
			"wall_mat": MatId.CONCRETE_WALL if custom_theme == "facility" else MatId.STONE_BRICK,
			"floor_mat": MatId.FACILITY_FLOOR if custom_theme == "facility" else MatId.FLAGSTONE,
			"ceil_mat": MatId.STEEL_PANEL if custom_theme == "facility" else MatId.DARK_SLATE,
			"open_sky": false,
		}

	var first_gate_pos := Vector3.ZERO
	var first_secret_pos := Vector3.ZERO
	for entry in data.get("cells", []):
		var gx: int = int(entry.get("x", -1))
		var gz: int = int(entry.get("z", -1))
		if not _in_bounds(gx, gz):
			continue
		var c: Dictionary = cells[_idx(gx, gz)]
		c.type = int(entry.get("t", CellType.FLOOR))
		c.floor_h = float(entry.get("fh", 0.0))
		c.ceil_h = float(entry.get("ch", 4.2))
		c.sector_id = int(entry.get("sid", 0))
		c.wall_mat = int(entry.get("wm", c.wall_mat))
		c.floor_mat = int(entry.get("fm", c.floor_mat))
		c.ceil_mat = int(entry.get("cm", c.ceil_mat))
		c.open_sky = bool(entry.get("sky", false))
		if entry.has("rot"):
			c["rot"] = int(entry.get("rot", 0))
		if bool(entry.get("req_power", false)):
			_powered_door_cells[_idx(gx, gz)] = true
		if c.type == CellType.LOCKED_GATE and first_gate_pos == Vector3.ZERO:
			first_gate_pos = Vector3((gx + 0.5) * CELL_SIZE, c.floor_h, (gz + 0.5) * CELL_SIZE)
		elif c.type == CellType.SECRET_WALL and first_secret_pos == Vector3.ZERO:
			first_secret_pos = Vector3((gx + 0.5) * CELL_SIZE, c.floor_h, (gz + 0.5) * CELL_SIZE)

	if gate_pos == Vector3.ZERO and first_gate_pos != Vector3.ZERO:
		gate_pos = first_gate_pos
	if secret_pos == Vector3.ZERO and first_secret_pos != Vector3.ZERO:
		secret_pos = first_secret_pos

	for sp in data.get("enemy_spawns", []):
		enemy_spawns.append([int(sp.get("arch", 0)), _arr_to_vec3(sp.get("pos", [0, 0, 0])), int(sp.get("sid", 0))])
	for pk in data.get("pickup_spawns", []):
		pickup_spawns.append([int(pk.get("kind", 0)), _arr_to_vec3(pk.get("pos", [0, 0, 0]))])
	for wp in data.get("weapon_spawns", []):
		weapon_spawns.append([int(wp.get("wid", 1)), _arr_to_vec3(wp.get("pos", [0, 0, 0]))])
	for u in data.get("urn_spawns", []):
		if u is Dictionary:
			var uloot: int = int(u.get("loot", PickupItem.Kind.AMMO))
			if uloot == PickupItem.Kind.IRON_KEY:
				uloot = PickupItem.Kind.AMMO
			urn_spawns.append([_arr_to_vec3(u.get("pos", [0, 0, 0])), uloot])
		else:
			urn_spawns.append([_arr_to_vec3(u), PickupItem.Kind.AMMO])
	for tr in data.get("trap_spawns", []):
		trap_spawns.append(_arr_to_vec3(tr))
	for jp in data.get("jump_pads", []):
		if jp is Dictionary:
			jump_pads.append([_arr_to_vec3(jp.get("pos", [0, 0, 0])), float(jp.get("vel_y", 14.5))])
		else:
			jump_pads.append([_arr_to_vec3(jp), 14.5])
	for wz in data.get("water_zones", []):
		if wz is Array and wz.size() >= 5:
			water_zones.append([int(wz[0]), int(wz[1]), int(wz[2]), int(wz[3]), float(wz[4])])
	var fv_idx := 0
	for fv in data.get("furnace_vents", []):
		if fv is Dictionary:
			furnace_vents.append([_arr_to_vec3(fv.get("pos", [0, 0, 0])), float(fv.get("phase", float(fv_idx) * 1.1))])
		else:
			furnace_vents.append([_arr_to_vec3(fv), float(fv_idx) * 1.1])
		fv_idx += 1
	var bi: Variant = data.get("boss_info", {})
	if bi is Dictionary and not bi.is_empty():
		boss_info = {
			"arch": int(bi.get("arch", 5)),
			"pos": _arr_to_vec3(bi.get("pos", [0, 0, 0])),
			"name": String(bi.get("name", "Pit Fiend, Lord of Ash")),
			"hp_mult": float(bi.get("hp_mult", 1.0)),
			"role": String(bi.get("role", "pit_fiend")),
		}
		boss_pos = boss_info.pos
	for lt in data.get("lights", []):
		if lt is Dictionary:
			custom_lights.append(lt.duplicate(true))
	for pr in data.get("props", []):
		if pr is Dictionary:
			custom_props.append(pr.duplicate(true))

	_place_lava_escape_ramps()
	_extrude_world_geometry()
	_build_water_zones()
	_dress_custom_map(editor_mode)
	if not editor_mode:
		_spawn_sector_reflection_probes()


func _spawn_sector_reflection_probes() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var sec_bounds: Dictionary = {}
	for gz in GRID_H:
		for gx in GRID_W:
			var c: Dictionary = cells[_idx(gx, gz)]
			if int(c.type) == CellType.SOLID:
				continue
			var sid: int = int(c.sector_id)
			var pmin := Vector3(gx * CELL_SIZE, float(c.floor_h), gz * CELL_SIZE)
			var pmax := Vector3((gx + 1) * CELL_SIZE, float(c.ceil_h), (gz + 1) * CELL_SIZE)
			var open_s := bool(c.get("open_sky", false))
			if not sec_bounds.has(sid):
				sec_bounds[sid] = {"min": pmin, "max": pmax, "sky": open_s}
			else:
				var b: Dictionary = sec_bounds[sid]
				b.min = (b.min as Vector3).min(pmin)
				b.max = (b.max as Vector3).max(pmax)
				b.sky = bool(b.sky) or open_s

	var probes_root := Node3D.new()
	probes_root.name = "ReflectionProbes"
	add_child(probes_root)
	for sid in sec_bounds.keys():
		var b: Dictionary = sec_bounds[sid]
		var mn: Vector3 = b.min
		var mx: Vector3 = b.max
		var sz: Vector3 = (mx - mn) + Vector3(2.2, 1.8, 2.2)
		var rp := ReflectionProbe.new()
		rp.name = "Probe_Sector_%d" % int(sid)
		rp.position = (mn + mx) * 0.5
		rp.size = Vector3(clampf(sz.x, 6.0, 56.0), clampf(sz.y, 4.5, 22.0), clampf(sz.z, 6.0, 56.0))
		rp.box_projection = true
		rp.interior = not bool(b.sky)
		rp.intensity = 0.78 if is_facility_theme() else 0.92
		rp.update_mode = ReflectionProbe.UPDATE_ONCE
		rp.enable_shadows = false
		probes_root.add_child(rp)


func _dress_custom_map(_editor_mode: bool) -> void:
	# Spawn pillars, locked gates, secret walls, exit pedestal, and placed lights
	for gz in GRID_H:
		for gx in GRID_W:
			var c: Dictionary = cells[_idx(gx, gz)]
			var cc := Vector3((gx + 0.5) * CELL_SIZE, c.floor_h, (gz + 0.5) * CELL_SIZE)
			if c.type == CellType.PILLAR:
				var h_scale: float = (float(c.ceil_h) - float(c.floor_h)) / 4.2
				if is_facility_theme():
					_spawn_industrial_column(cc, float(c.ceil_h) - float(c.floor_h))
				else:
					_spawn_model("gothic_pillar", cc, 0.0, Vector3(1.0, h_scale, 1.0))
				var psb := StaticBody3D.new()
				var pcs := CollisionShape3D.new()
				var pb := BoxShape3D.new()
				pb.size = Vector3(1.18, c.ceil_h - c.floor_h, 1.18)
				pcs.shape = pb
				pcs.position = Vector3(cc.x, cc.y + (c.ceil_h - c.floor_h) * 0.5, cc.z)
				psb.add_child(pcs)
				add_child(psb)
			elif c.type == CellType.FLOOR and not is_facility_theme():
				if float(c.ceil_h) - float(c.floor_h) >= 5.2 and ((gx * 7 + gz * 13) % 21 == 0):
					_spawn_model("hanging_chain", Vector3(cc.x, float(c.ceil_h), cc.z), float((gx + gz) % 6), Vector3.ONE, _materials[MatId.FORGED_IRON])
			elif c.type == CellType.DOOR and not is_facility_theme():
				var d_ns := _cell_axis_ns(gx, gz, c)
				_spawn_model("vault_arch", cc + Vector3(0.0, 2.2, 0.0), PI * 0.5 if d_ns else 0.0, Vector3(1.05, 1.05, 1.05), _materials[int(c.wall_mat)])
			elif c.type == CellType.LOCKED_GATE and _gate_node == null:
				gate_pos = cc
				var axis_ns := _cell_axis_ns(gx, gz, c)
				var grot := PI * 0.5 if axis_ns else 0.0
				var gmat: Material = _materials[MatId.STEEL_PANEL] if is_facility_theme() else null
				_gate_node = _spawn_model("iron_portcullis", cc, grot, Vector3(1.0, (float(c.ceil_h) - float(c.floor_h)) / 4.2, 1.0), gmat)
				if not is_facility_theme():
					_spawn_model("vault_arch", cc + Vector3(0.0, 2.5, 0.0), grot, Vector3(1.35, 1.12, 1.18), _materials[MatId.OBSIDIAN_RUNE])
				if _gate_node != null:
					var lstrip := MeshInstance3D.new()
					var lsbox := BoxMesh.new()
					lsbox.size = Vector3(CELL_SIZE - 0.5, 0.14, 0.26)
					lstrip.mesh = lsbox
					var lsmat := StandardMaterial3D.new()
					lsmat.albedo_color = Color(1.0, 0.35, 0.12)
					lsmat.emission_enabled = true
					lsmat.emission = Color(1.0, 0.32, 0.08)
					lsmat.emission_energy_multiplier = 2.6
					lstrip.material_override = lsmat
					lstrip.position = Vector3(0.0, 1.5, 0.0)
					_gate_node.add_child(lstrip)
				_gate_col = StaticBody3D.new()
				var gcs := CollisionShape3D.new()
				var gb := BoxShape3D.new()
				gb.size = Vector3(0.45, c.ceil_h - c.floor_h, CELL_SIZE) if axis_ns else Vector3(CELL_SIZE, c.ceil_h - c.floor_h, 0.45)
				gcs.shape = gb
				gcs.position = Vector3(cc.x, cc.y + (c.ceil_h - c.floor_h) * 0.5, cc.z)
				_gate_col.add_child(gcs)
				add_child(_gate_col)
			elif c.type == CellType.SECRET_WALL and _secret_node == null:
				secret_pos = cc
				var wall_h := float(c.ceil_h) - float(c.floor_h)
				_secret_drop_h = wall_h + 0.25
				var smi := MeshInstance3D.new()
				var sbox := BoxMesh.new()
				sbox.size = Vector3(CELL_SIZE, wall_h, CELL_SIZE)
				smi.mesh = sbox
				smi.material_override = _materials[int(c.wall_mat)]
				smi.position = Vector3(cc.x, cc.y + wall_h * 0.5, cc.z)
				add_child(smi)
				_secret_node = smi
				_attach_veil_runes(smi)
				_secret_col = StaticBody3D.new()
				var scs := CollisionShape3D.new()
				var sb := BoxShape3D.new()
				sb.size = sbox.size
				scs.shape = sb
				scs.position = smi.position
				_secret_col.add_child(scs)
				add_child(_secret_col)

	# Placed custom lights (torches / braziers / facility overhead lights) — enable hero shadows on up to 8 key torches
	var shadow_budget := 8
	var shadow_stride := maxi(1, int(ceil(float(maxi(1, custom_lights.size())) / float(shadow_budget))))
	for li in custom_lights.size():
		var lt: Dictionary = custom_lights[li]
		var lpos := _arr_to_vec3(lt.get("pos", [0, 0, 0]))
		var kind := String(lt.get("kind", "torch"))
		var use_shadow := (not _editor_mode) and (li % shadow_stride == 0) and shadow_budget > 0
		if kind == "facility":
			if is_open_sky_at(lpos):
				_spawn_facility_light(Vector3(lpos.x, lpos.y + 3.4, lpos.z), Color(0.88, 0.92, 0.89), 2.7, 16.0, 0.0, false)
			else:
				_spawn_facility_light(Vector3(lpos.x, lpos.y + 3.4, lpos.z), Color(0.88, 0.92, 0.89), 2.7, 16.0)
		else:
			_spawn_model("standing_brazier", lpos, float(li) * 0.9, Vector3.ONE, _materials[MatId.FORGED_IRON], "Ember")
			var fx := TorchFX.new()
			fx.position = Vector3(lpos.x, lpos.y + 1.15, lpos.z)
			fx.light_color = Color(1.0, 0.56, 0.16)
			fx.light_energy = 7.8
			fx.light_range = 19.0
			fx.cast_shadows = use_shadow
			if use_shadow:
				shadow_budget -= 1
			add_child(fx)
			_torch_count += 1

	# Placed set-dressing props (facility terminals, monitors, holo-table, cryo pods, crates, etc.)
	for pr in custom_props:
		var pkind := String(pr.get("kind", "facility_console"))
		var ppos := _arr_to_vec3(pr.get("pos", [0, 0, 0]))
		var prot := float(pr.get("rot", 0.0))
		_spawn_facility_prop(pkind, ppos, prot, not _editor_mode)

	# Exit switch pedestal if placed on exit_switch levels
	if exit_pos != Vector3.ZERO and custom_exit_mode == "exit_switch":
		var ep := MeshInstance3D.new()
		var ebox := BoxMesh.new()
		ebox.size = Vector3(0.75, 1.25, 0.75)
		ep.mesh = ebox
		ep.material_override = _materials[MatId.STEEL_PANEL] if is_facility_theme() else _materials[MatId.FORGED_IRON]
		ep.position = Vector3(exit_pos.x, exit_pos.y + 0.625, exit_pos.z)
		add_child(ep)
		_exit_switch_node = _spawn_industrial_switch(Vector3(exit_pos.x, exit_pos.y + 0.92, exit_pos.z + 0.38), 0.0, 0.82)
		_exit_beacon_light = OmniLight3D.new()
		_exit_beacon_light.position = Vector3(exit_pos.x, exit_pos.y + 1.8, exit_pos.z + 0.3)
		_exit_beacon_light.light_color = Color(1.0, 0.36, 0.22)
		_exit_beacon_light.light_energy = 2.6
		_exit_beacon_light.omni_range = 7.5
		add_child(_exit_beacon_light)

		# Diegetic wall plaque near exit switch (or compact pedestal plaque if freestanding)
		var is_fac := is_facility_theme()
		var sign_style := "industrial" if is_fac else "crypt"
		var sign_text := "ELEVATOR CONTROL\nDESCENT LIFT" if is_fac else "SANCTUM SEAL\nEXIT MECHANISM"
		var sign_col := Color(0.28, 0.62, 0.48) if is_fac else Color(0.45, 0.42, 0.38)
		var egx := int(floor(exit_pos.x / CELL_SIZE))
		var egz := int(floor(exit_pos.z / CELL_SIZE))
		var wall_mounted := false
		for dir_info in [
			[0, -1, Vector3(0.0, 0.0, -(CELL_SIZE * 0.5 - 0.02)), 0.0],
			[0,  1, Vector3(0.0, 0.0,  (CELL_SIZE * 0.5 - 0.02)), PI],
			[-1, 0, Vector3(-(CELL_SIZE * 0.5 - 0.02), 0.0, 0.0), PI * 0.5],
			[ 1, 0, Vector3( (CELL_SIZE * 0.5 - 0.02), 0.0, 0.0), -PI * 0.5],
		]:
			var nx: int = egx + int(dir_info[0])
			var nz: int = egz + int(dir_info[1])
			if nx >= 0 and nx < GRID_W and nz >= 0 and nz < GRID_H:
				if int(cells[_idx(nx, nz)].type) == CellType.SOLID:
					var wpos := Vector3((float(egx) + 0.5) * CELL_SIZE, exit_pos.y + 2.25, (float(egz) + 0.5) * CELL_SIZE) + (dir_info[2] as Vector3)
					_spawn_mounted_sign(wpos, sign_text, sign_col, float(dir_info[3]), 1.85, 0.62, false, 0.4, sign_style)
					wall_mounted = true
					break
		if not wall_mounted:
			_spawn_mounted_sign(Vector3(exit_pos.x, exit_pos.y + 1.62, exit_pos.z - 0.28),
				sign_text, sign_col, 0.0, 1.32, 0.46, true, 0.36, sign_style)

	if is_facility_theme():
		_apply_facility_aging_pass()
	else:
		_apply_dungeon_aging_pass()


func _apply_facility_aging_pass() -> void:
	if _facility_aging_applied or not is_facility_theme():
		return
	_facility_aging_applied = true

	var rng := RandomNumberGenerator.new()
	rng.seed = int(abs(current_level * 9973 + custom_title.hash() + custom_props.size() * 31 + 1337))

	var wall_candidates: Array = []
	var floor_candidates: Array = []
	var hazard_candidates: Array = []
	var dirs: Array = [[1, 0, Vector3(-1, 0, 0)], [-1, 0, Vector3(1, 0, 0)], [0, 1, Vector3(0, 0, -1)], [0, -1, Vector3(0, 0, 1)]]

	for gz in range(1, GRID_H - 1):
		for gx in range(1, GRID_W - 1):
			var c: Dictionary = cells[_idx(gx, gz)]
			if c.type != CellType.FLOOR:
				continue
			var cc := cell_center(gx, gz)
			var is_sky := bool(c.get("open_sky", false))
			var adj_walls := 0
			for d in dirs:
				var nx: int = gx + int(d[0])
				var nz: int = gz + int(d[1])
				var nc: Dictionary = cells[_idx(nx, nz)]
				if nc.type == CellType.SOLID:
					adj_walls += 1
					var wmat := int(c.wall_mat)
					if wmat == MatId.CONCRETE_WALL or wmat == MatId.STEEL_PANEL:
						var face_normal: Vector3 = d[2]
						var wall_pos := Vector3(
							cc.x - face_normal.x * (CELL_SIZE * 0.5),
							float(c.floor_h),
							cc.z - face_normal.z * (CELL_SIZE * 0.5)
						)
						wall_candidates.append({
							"pos": wall_pos,
							"normal": face_normal,
							"wall_h": float(c.ceil_h) - float(c.floor_h),
							"open_sky": is_sky,
						})
			floor_candidates.append({
				"pos": cc,
				"open_sky": is_sky,
				"corner": adj_walls >= 2,
			})
			if int(c.floor_mat) == MatId.HAZARD_FLOOR or adj_walls >= 2:
				hazard_candidates.append(cc)

	# 1. Vertical rust & rainwater runoff streaks on concrete/steel walls (stronger on open-sky courtyards)
	var wall_count := 0
	var max_wall_streaks := 28
	for idx in wall_candidates.size():
		if wall_count >= max_wall_streaks:
			break
		var pick_idx: int = (idx * 7 + rng.randi_range(0, 5)) % wall_candidates.size()
		var wc: Dictionary = wall_candidates[pick_idx]
		var chance := 0.24 if bool(wc.open_sky) else 0.11
		if rng.randf() > chance:
			continue
		var wh: float = clampf(float(wc.wall_h), 3.0, 7.0)
		var h_frac := rng.randf_range(0.46, 0.70)
		var wpos: Vector3 = wc.pos + Vector3(0.0, wh * h_frac, 0.0)
		var sz := rng.randf_range(1.75, 2.65)
		var alpha := rng.randf_range(0.50, 0.72) if bool(wc.open_sky) else rng.randf_range(0.38, 0.58)
		_stamp_env_decal(wpos, wc.normal, DecalLibrary.Kind.RUST_STREAK, sz, 0.0, 0.0, alpha)
		wall_count += 1

	# 2. Floor concrete cracks & weathered damp/soot grime patches
	var floor_count := 0
	var max_floor_decals := 26
	for idx in floor_candidates.size():
		if floor_count >= max_floor_decals:
			break
		var pick_idx: int = (idx * 11 + rng.randi_range(0, 7)) % floor_candidates.size()
		var fc: Dictionary = floor_candidates[pick_idx]
		var chance := 0.16 if (bool(fc.open_sky) or bool(fc.corner)) else 0.07
		if rng.randf() > chance:
			continue
		var fpos: Vector3 = fc.pos + Vector3(rng.randf_range(-0.45, 0.45), 0.0, rng.randf_range(-0.45, 0.45))
		var rot := rng.randf_range(0.0, TAU)
		if rng.randf() < 0.48:
			_stamp_env_decal(fpos, Vector3.UP, DecalLibrary.Kind.CONCRETE_CRACK, rng.randf_range(1.65, 2.55), 0.0, rot, rng.randf_range(0.44, 0.66))
		else:
			_stamp_env_decal(fpos, Vector3.UP, DecalLibrary.Kind.GRIME_PATCH, rng.randf_range(2.2, 3.4), 0.0, rot, rng.randf_range(0.40, 0.62))
		floor_count += 1

	# 3. Oil & grease spills around industrial machinery, supply crates & hazard floors
	var oil_count := 0
	var max_oils := 14
	for pr in custom_props:
		if oil_count >= max_oils:
			break
		var pk := String(pr.get("kind", ""))
		if pk == "power_generator" or pk == "supply_crate" or pk == "server_rack" or pk == "cryo_containment_pod" or pk == "lab_workstation":
			if rng.randf() < 0.42:
				var ppos := _arr_to_vec3(pr.get("pos", [0, 0, 0]))
				var off := Vector3(rng.randf_range(-0.6, 0.6), 0.0, rng.randf_range(-0.6, 0.6))
				_stamp_env_decal(ppos + off, Vector3.UP, DecalLibrary.Kind.OIL_SPILL, rng.randf_range(1.35, 2.15), 0.0, rng.randf_range(0.0, TAU), rng.randf_range(0.48, 0.72))
				oil_count += 1
	for hp in hazard_candidates:
		if oil_count >= max_oils:
			break
		if rng.randf() < 0.08:
			var off := Vector3(rng.randf_range(-0.4, 0.4), 0.0, rng.randf_range(-0.4, 0.4))
			_stamp_env_decal(hp + off, Vector3.UP, DecalLibrary.Kind.OIL_SPILL, rng.randf_range(1.3, 2.0), 0.0, rng.randf_range(0.0, TAU), rng.randf_range(0.42, 0.64))
			oil_count += 1


func _apply_dungeon_aging_pass() -> void:
	if _dungeon_aging_applied or is_facility_theme():
		return
	_dungeon_aging_applied = true

	var rng := RandomNumberGenerator.new()
	rng.seed = int(abs(current_level * 12377 + custom_title.hash() + custom_props.size() * 41 + 4219))

	var wall_candidates: Array = []
	var floor_candidates: Array = []
	var dirs: Array = [[1, 0, Vector3(-1, 0, 0)], [-1, 0, Vector3(1, 0, 0)], [0, 1, Vector3(0, 0, -1)], [0, -1, Vector3(0, 0, 1)]]

	for gz in range(1, GRID_H - 1):
		for gx in range(1, GRID_W - 1):
			var c: Dictionary = cells[_idx(gx, gz)]
			if c.type != CellType.FLOOR:
				continue
			var cc := cell_center(gx, gz)
			var adj_walls := 0
			for d in dirs:
				var nx: int = gx + int(d[0])
				var nz: int = gz + int(d[1])
				var nc: Dictionary = cells[_idx(nx, nz)]
				if nc.type == CellType.SOLID:
					adj_walls += 1
					var wmat := int(c.wall_mat)
					if wmat == MatId.STONE_BRICK or wmat == MatId.MOSS_STONE or wmat == MatId.DARK_SLATE or wmat == MatId.OBSIDIAN_RUNE:
						var face_normal: Vector3 = d[2]
						var wall_pos := Vector3(
							cc.x - face_normal.x * (CELL_SIZE * 0.5),
							float(c.floor_h),
							cc.z - face_normal.z * (CELL_SIZE * 0.5)
						)
						wall_candidates.append({
							"pos": wall_pos,
							"normal": face_normal,
							"wall_h": float(c.ceil_h) - float(c.floor_h),
						})
			floor_candidates.append({
				"pos": cc,
				"corner": adj_walls >= 2,
			})

	# 1. Heavy damp mineral seepage streaks, soot stains & fractured masonry cracks on crypt walls
	var wall_count := 0
	var max_wall_decals := 72
	for idx in wall_candidates.size():
		if wall_count >= max_wall_decals:
			break
		var pick_idx: int = (idx * 7 + rng.randi_range(0, 5)) % wall_candidates.size()
		var wc: Dictionary = wall_candidates[pick_idx]
		if rng.randf() > 0.30:
			continue
		var wh: float = clampf(float(wc.wall_h), 3.2, 7.5)
		var roll := rng.randf()
		if roll < 0.46:
			var wpos: Vector3 = wc.pos + Vector3(0.0, wh * rng.randf_range(0.36, 0.74), 0.0)
			_stamp_env_decal(wpos, wc.normal, DecalLibrary.Kind.RUST_STREAK, rng.randf_range(2.2, 3.5), 0.0, 0.0, rng.randf_range(0.62, 0.88))
		elif roll < 0.74:
			var wpos: Vector3 = wc.pos + Vector3(0.0, wh * rng.randf_range(0.24, 0.64), 0.0)
			_stamp_env_decal(wpos, wc.normal, DecalLibrary.Kind.CONCRETE_CRACK, rng.randf_range(1.85, 2.95), 0.0, rng.randf_range(-0.4, 0.4), rng.randf_range(0.62, 0.86))
		elif roll < 0.90:
			var wpos: Vector3 = wc.pos + Vector3(0.0, wh * rng.randf_range(0.50, 0.84), 0.0)
			_stamp_env_decal(wpos, wc.normal, DecalLibrary.Kind.SCORCH, rng.randf_range(2.0, 3.2), 0.0, rng.randf_range(0.0, TAU), rng.randf_range(0.54, 0.78))
		else:
			var wpos: Vector3 = wc.pos + Vector3(0.0, wh * rng.randf_range(0.14, 0.36), 0.0)
			_stamp_env_decal(wpos, wc.normal, DecalLibrary.Kind.GRIME_PATCH, rng.randf_range(2.2, 3.4), 0.0, rng.randf_range(0.0, TAU), rng.randf_range(0.58, 0.84))
		wall_count += 1

	# 2. Heavy fractured flagstones, caked mud/ash grime patches & ancient dried bloodstains on crypt floors
	var floor_count := 0
	var max_floor_decals := 78
	for idx in floor_candidates.size():
		if floor_count >= max_floor_decals:
			break
		var pick_idx: int = (idx * 11 + rng.randi_range(0, 7)) % floor_candidates.size()
		var fc: Dictionary = floor_candidates[pick_idx]
		var chance := 0.38 if bool(fc.corner) else 0.22
		if rng.randf() > chance:
			continue
		var fpos: Vector3 = fc.pos + Vector3(rng.randf_range(-0.6, 0.6), 0.0, rng.randf_range(-0.6, 0.6))
		var rot := rng.randf_range(0.0, TAU)
		var roll := rng.randf()
		if roll < 0.38:
			_stamp_env_decal(fpos, Vector3.UP, DecalLibrary.Kind.CONCRETE_CRACK, rng.randf_range(2.0, 3.2), 0.0, rot, rng.randf_range(0.62, 0.86))
		elif roll < 0.82:
			_stamp_env_decal(fpos, Vector3.UP, DecalLibrary.Kind.GRIME_PATCH, rng.randf_range(2.6, 4.2), 0.0, rot, rng.randf_range(0.60, 0.86))
		else:
			_stamp_env_decal(fpos, Vector3.UP, DecalLibrary.Kind.DRIED_BLOOD, rng.randf_range(1.6, 2.7), 0.0, rot, rng.randf_range(0.55, 0.80))
		floor_count += 1

	# 3. Heavy soot, filth & dried blood around crypt props (sarcophagi, altars, cages, bone clusters)
	var prop_decals := 0
	var max_prop_decals := 32
	for pr in custom_props:
		if prop_decals >= max_prop_decals:
			break
		var pk := String(pr.get("kind", ""))
		if pk == "stone_sarcophagus" or pk == "ritual_altar" or pk == "bone_cluster" or pk == "hanging_cage" or pk == "fallen_challenger":
			if rng.randf() < 0.78:
				var ppos := _arr_to_vec3(pr.get("pos", [0, 0, 0]))
				var off := Vector3(rng.randf_range(-0.75, 0.75), 0.0, rng.randf_range(-0.75, 0.75))
				var kind := DecalLibrary.Kind.DRIED_BLOOD if rng.randf() < 0.55 else DecalLibrary.Kind.GRIME_PATCH
				_stamp_env_decal(ppos + off, Vector3.UP, kind, rng.randf_range(1.8, 2.9), 0.0, rng.randf_range(0.0, TAU), rng.randf_range(0.62, 0.86))
				prop_decals += 1
