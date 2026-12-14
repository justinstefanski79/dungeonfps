class_name DungeonBuilder
extends Node3D

const GRID_W := 44
const GRID_H := 44
const CELL_SIZE := 2.6

enum CellType { SOLID, FLOOR, LAVA, STAIRS_N, STAIRS_S, STAIRS_E, STAIRS_W, PILLAR, LOCKED_GATE, SECRET_WALL }
enum MatId { STONE_BRICK, FLAGSTONE, MOSS_STONE, OBSIDIAN_RUNE, FORGED_IRON, LAVA, DARK_SLATE }

const LEVEL_TITLES := [
	"The Ashen Crypts",
	"The Sunken Catacombs",
	"The Obsidian Foundry",
	"The Ossuary Spire",
	"The Throne of Ash & Iron",
]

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

var gate_open: bool = false
var secret_open: bool = false
var _gate_node: Node3D
var _gate_col: StaticBody3D
var _secret_node: Node3D
var _secret_col: StaticBody3D

var _materials: Dictionary = {}
var _models: Dictionary = {}
var _torch_count: int = 0
var _prop_count: int = 0
var _env_decal_count: int = 0
var _dread_prop_count: int = 0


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


func get_level_title() -> String:
	var i := clampi(current_level - 1, 0, LEVEL_TITLES.size() - 1)
	return LEVEL_TITLES[i]


func get_sector_name_at(pos: Vector3) -> String:
	var sid := get_sector_id_at(pos)
	if sid >= 0 and sid < active_sector_names.size():
		return String(active_sector_names[sid])
	return "Crypts"


func is_walkable_cell(gx: int, gz: int, allow_lava: bool = false) -> bool:
	if not _in_bounds(gx, gz):
		return false
	var t: int = cells[_idx(gx, gz)].type
	if t == CellType.SOLID or t == CellType.PILLAR:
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


func get_floor_height_at(pos: Vector3) -> float:
	var gx := int(floor(pos.x / CELL_SIZE))
	var gz := int(floor(pos.z / CELL_SIZE))
	if not _in_bounds(gx, gz):
		return 0.0
	return float(cells[_idx(gx, gz)].floor_h)


func _carve_rect(x0: int, z0: int, x1: int, z1: int, floor_h: float, ceil_h: float,
		sector_id: int, wall_mat: int, floor_mat: int, ceil_mat: int, ctype: int = CellType.FLOOR) -> void:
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


func _init_materials_and_models() -> void:
	_materials[MatId.STONE_BRICK] = _make_triplanar_mat("stone_brick", 0.24, Color(0.95, 0.93, 0.92), 1.35, 0.0, 1.0)
	_materials[MatId.FLAGSTONE]   = _make_triplanar_mat("flagstone",   0.26, Color(0.95, 0.94, 0.96), 1.25, 0.0, 0.95)
	_materials[MatId.MOSS_STONE]  = _make_triplanar_mat("moss_stone",  0.26, Color(0.92, 0.98, 0.90), 1.30, 0.0, 1.0)
	var obs_tint := Color(1.0, 0.78, 0.74) if current_level == 5 else Color(0.90, 0.88, 0.98)
	var obs_em := 4.6 if current_level == 5 else (3.6 if current_level >= 3 else 3.0)
	_materials[MatId.OBSIDIAN_RUNE] = _make_triplanar_mat("obsidian_rune", 0.24, obs_tint, 1.25, 0.15, 0.85, true, obs_em)
	_materials[MatId.FORGED_IRON] = _make_triplanar_mat("forged_iron", 0.55, Color(0.92, 0.92, 0.96), 1.0, 0.82, 0.85)
	_materials[MatId.DARK_SLATE]  = _make_triplanar_mat("stone_brick", 0.20, Color(0.50, 0.49, 0.55), 1.15, 0.0, 1.08)

	var lava_mat := ShaderMaterial.new()
	lava_mat.shader = load("res://assets/shaders/lava_flow.gdshader")
	lava_mat.set_shader_parameter("albedo_tex", _load_tex("res://assets/textures/magma_lava/albedo.png"))
	lava_mat.set_shader_parameter("normal_tex", _load_tex("res://assets/textures/magma_lava/normal.png"))
	lava_mat.set_shader_parameter("emissive_tex", _load_tex("res://assets/textures/magma_lava/emissive.png"))
	lava_mat.set_shader_parameter("emissive_energy", 4.2 if current_level == 5 else 3.6)
	_materials[MatId.LAVA] = lava_mat

	for mname in [
		"gothic_pillar", "vault_arch", "wall_sconce", "standing_brazier",
		"iron_portcullis", "hanging_chain", "stone_sarcophagus", "bone_cluster",
		"hanging_cage", "fallen_challenger", "ritual_altar", "skull_pile_brazier",
	]:
		_models[mname] = load("res://assets/models/" + mname + ".glb") as PackedScene


func _apply_mat_recursive(node: Node, mat: Material, skip_name_substr: String = "") -> void:
	if node is MeshInstance3D:
		if skip_name_substr.is_empty() or not node.name.contains(skip_name_substr):
			node.material_override = mat
	for c in node.get_children():
		_apply_mat_recursive(c, mat, skip_name_substr)


func _spawn_model(mname: String, pos: Vector3, rot_y: float = 0.0, scl: Vector3 = Vector3.ONE,
		override_mat: Material = null, skip_substr: String = "") -> Node3D:
	var scene: PackedScene = _models.get(mname, null)
	if scene == null:
		return null
	var inst := scene.instantiate() as Node3D
	inst.position = pos
	inst.rotation.y = rot_y
	inst.scale = scl
	if override_mat != null:
		_apply_mat_recursive(inst, override_mat, skip_substr)
	add_child(inst)
	_prop_count += 1
	return inst


func build_dungeon(level_num: int = 1) -> void:
	current_level = clampi(level_num, 1, 5)
	active_sector_names = LEVEL_SECTOR_NAMES[current_level - 1]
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
	_torch_count = 0
	_prop_count = 0
	_env_decal_count = 0
	_dread_prop_count = 0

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
		}

	match current_level:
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


func _build_water_zones() -> void:
	if water_zones.is_empty():
		return
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.06, 0.24, 0.22, 0.56)
	wmat.roughness = 0.14
	wmat.metallic = 0.15
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for wz in water_zones:
		var x0: float = float(wz[0]) * CELL_SIZE
		var z0: float = float(wz[1]) * CELL_SIZE
		var x1: float = float(int(wz[2]) + 1) * CELL_SIZE
		var z1: float = float(int(wz[3]) + 1) * CELL_SIZE
		var fy: float = float(wz[4]) + 0.14
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(x1 - x0, z1 - z0)
		mi.mesh = pm
		mi.material_override = wmat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		mi.position = Vector3((x0 + x1) * 0.5, fy, (z0 + z1) * 0.5)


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
	var add_col_quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		col_faces.append(a); col_faces.append(b); col_faces.append(c)
		col_faces.append(a); col_faces.append(c); col_faces.append(d)
	var add_col_tri := func(a: Vector3, b: Vector3, c: Vector3) -> void:
		col_faces.append(a); col_faces.append(b); col_faces.append(c)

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
			var floor_st: SurfaceTool = builders[MatId.LAVA if c.type == CellType.LAVA else c.floor_mat]
			if is_stair:
				var steps := 5
				var rise := 0.8 / float(steps)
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
				# Smooth collision ramp for stairs
				if c.type == CellType.STAIRS_E:
					add_col_quad.call(Vector3(x0, fy, z0), Vector3(x1, fy + 0.8, z0), Vector3(x1, fy + 0.8, z1), Vector3(x0, fy, z1))
				elif c.type == CellType.STAIRS_W:
					add_col_quad.call(Vector3(x0, fy + 0.8, z0), Vector3(x1, fy, z0), Vector3(x1, fy, z1), Vector3(x0, fy + 0.8, z1))
				elif c.type == CellType.STAIRS_S:
					add_col_quad.call(Vector3(x0, fy, z0), Vector3(x1, fy, z0), Vector3(x1, fy + 0.8, z1), Vector3(x0, fy + 0.8, z1))
				elif c.type == CellType.STAIRS_N:
					add_col_quad.call(Vector3(x0, fy + 0.8, z0), Vector3(x1, fy + 0.8, z0), Vector3(x1, fy, z1), Vector3(x0, fy, z1))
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

			# Ceiling
			var ceil_st: SurfaceTool = builders[c.ceil_mat]
			_add_quad_cw(ceil_st, Vector3(x0, cy, z1), Vector3(x1, cy, z1), Vector3(x1, cy, z0), Vector3(x0, cy, z0), Vector3.DOWN)
			add_col_quad.call(Vector3(x0, cy, z1), Vector3(x1, cy, z1), Vector3(x1, cy, z0), Vector3(x0, cy, z0))

			# Adjacent walls (N, S, W, E)
			var wall_st: SurfaceTool = builders[c.wall_mat]
			var check_wall := func(nx: int, nz: int, p0: Vector3, p1: Vector3, n: Vector3) -> void:
				var solid_n: bool = (not _in_bounds(nx, nz)) or cells[_idx(nx, nz)].type == CellType.SOLID
				if solid_n:
					var wa := Vector3(p0.x, fy, p0.z); var wb := Vector3(p0.x, cy, p0.z)
					var wc := Vector3(p1.x, cy, p1.z); var wd := Vector3(p1.x, fy, p1.z)
					_add_quad_cw(wall_st, wa, wb, wc, wd, n)
					add_col_quad.call(wa, wb, wc, wd)
				else:
					var nc: Dictionary = cells[_idx(nx, nz)]
					var skip_step := false
					if lava_ramps.has(cidx):
						var ri: Dictionary = lava_ramps[cidx]
						if nx == gx + int(ri.dx) and nz == gz + int(ri.dz):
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
			world_root.add_child(mi)

	# Commit world static collision
	var sb := StaticBody3D.new()
	sb.name = "WorldCollision"
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(col_faces)
	var col := CollisionShape3D.new()
	col.shape = shape
	sb.add_child(col)
	add_child(sb)


func _spawn_wall_torch(gx: int, gz: int, ox: float, oz: float, rot_y: float, col: Color,
		lrange: float, shadows: bool) -> void:
	if not _in_bounds(gx, gz):
		return
	var base := cell_center(gx, gz)
	var pos := Vector3(base.x + ox, base.y + 2.35, base.z + oz)
	_spawn_model("wall_sconce", pos, rot_y, Vector3.ONE, _materials[MatId.FORGED_IRON], "Ember")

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
				var pmat: Material = _materials[MatId.OBSIDIAN_RUNE if c.sector_id == 6 else (MatId.MOSS_STONE if c.sector_id == 2 else MatId.STONE_BRICK)]
				_spawn_model("gothic_pillar", center, 0.0, Vector3(1.0, h / 4.5, 1.0), pmat)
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
			elif c.type == CellType.FLOOR:
				if c.ceil_h >= 6.4 and ((gx * 7 + gz * 13) % 23 == 0):
					_spawn_model("hanging_chain", Vector3(center.x, c.ceil_h, center.z), randf() * TAU, Vector3.ONE, _materials[MatId.FORGED_IRON])
				if (c.sector_id in [0, 2, 4]) and ((gx * 11 + gz * 5) % 19 == 0):
					_spawn_model("bone_cluster", center, randf() * TAU, Vector3.ONE)

	# 2. Pointed Gothic Vault Arches & Sarcophagi (Level 1 hand-curated vs Levels 2-5 data-driven)
	var stone_mat: Material = _materials[MatId.STONE_BRICK]
	var moss_mat: Material = _materials[MatId.MOSS_STONE]
	var obs_mat: Material = _materials[MatId.OBSIDIAN_RUNE]
	if current_level == 1:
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

	# 4. Interactive Iron Portcullis & Secret Wall
	_gate_node = _spawn_model("iron_portcullis", gate_pos, 0.0, Vector3.ONE, _materials[MatId.FORGED_IRON])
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
	sec_mesh.material_override = _materials[MatId.OBSIDIAN_RUNE]
	sec_mesh.position = secret_pos + Vector3(0, 1.9, 0)
	add_child(sec_mesh)
	_secret_node = sec_mesh

	_secret_col = StaticBody3D.new()
	_secret_col.position = secret_pos + Vector3(0, 1.9, 0)
	var scs := CollisionShape3D.new()
	var sbox := BoxShape3D.new()
	sbox.size = Vector3(CELL_SIZE, 3.8, CELL_SIZE)
	scs.shape = sbox
	_secret_col.add_child(scs)
	add_child(_secret_col)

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


func try_interact(pos: Vector3, has_key: bool = true) -> String:
	if not secret_open and pos.distance_to(secret_pos) < 4.0:
		secret_open = true
		if _secret_col:
			_secret_col.queue_free()
			_secret_col = null
		var tw := create_tween()
		tw.tween_property(_secret_node, "position:y", _secret_node.position.y - 3.9, 1.2).set_trans(Tween.TRANS_SINE)
		return "SECRET ALCOVE UNCOVERED!"
	if not gate_open and pos.distance_to(gate_pos) < 4.5:
		if not has_key:
			return "IRON GATE LOCKED — FIND THE IRON KEY IN THE BONE OSSUARY"
		gate_open = true
		if _gate_col:
			_gate_col.queue_free()
			_gate_col = null
		var tw := create_tween()
		tw.tween_property(_gate_node, "position:y", _gate_node.position.y + 4.2, 1.3).set_trans(Tween.TRANS_SINE)
		return "IRON PORTCULLIS RAISED!"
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
	var hell_tier := current_level - 1 # 0..4 (L1..L5)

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
				_dread_prop_count += 1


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
