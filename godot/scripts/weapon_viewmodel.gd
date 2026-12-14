class_name WeaponViewmodel
extends Node3D

const WEAPON_PATHS := [
	"res://assets/models/weapons/weapon_mace.glb",
	"res://assets/models/weapons/weapon_revolver.glb",
	"res://assets/models/weapons/weapon_shotgun.glb",
	"res://assets/models/weapons/weapon_crossbow.glb",
	"res://assets/models/weapons/weapon_mortar.glb",
	"res://assets/models/weapons/weapon_machinegun.glb",
	"res://assets/models/weapons/weapon_astral_staff.glb",
]

const WEAPON_REST_POS := [
	Vector3(0.32, -0.34, -0.46),
	Vector3(0.23, -0.22, -0.50),
	Vector3(0.24, -0.25, -0.48),
	Vector3(0.22, -0.24, -0.50),
	Vector3(0.26, -0.27, -0.48),
	Vector3(0.27, -0.27, -0.52),
	Vector3(0.26, -0.25, -0.48),
]

const WEAPON_REST_ROT := [
	Vector3(-0.18, -0.22, 0.16),
	Vector3(0.02, 0.06, -0.02),
	Vector3(0.0, 0.03, 0.0),
	Vector3(0.0, 0.02, 0.0),
	Vector3(0.04, 0.03, 0.0),
	Vector3(0.02, 0.04, 0.0),
	Vector3(0.05, 0.04, -0.04),
]

var _models: Array[Node3D] = []
var _active_idx: int = 1
var _muzzle_light: OmniLight3D
var _muzzle_timer: float = 0.0

var _sway: Vector2 = Vector2.ZERO
var _bob_t: float = 0.0
var _recoil_t: float = 0.0
var _equip_t: float = 0.0
var _reload_timer: float = 0.0
var _reload_dur: float = 0.0


func _ready() -> void:
	for i in WEAPON_PATHS.size():
		var holder := Node3D.new()
		holder.name = "WeaponSlot_%d" % i
		var scene := load(WEAPON_PATHS[i]) as PackedScene
		if scene:
			var inst := scene.instantiate() as Node3D
			_disable_shadows_recursive(inst)
			_apply_weapon_pbr_recursive(inst)
			holder.add_child(inst)
		holder.visible = (i == _active_idx)
		add_child(holder)
		_models.append(holder)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.position = Vector3(0.18, -0.14, -1.05)
	_muzzle_light.omni_range = 7.5
	_muzzle_light.light_energy = 0.0
	_muzzle_light.shadow_enabled = false
	add_child(_muzzle_light)


func _disable_shadows_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_disable_shadows_recursive(c)


func _make_wpn_pbr(folder: String, tint: Color, uv_s: float, nrm_s: float, met: float, rgh_s: float) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = load("res://assets/shaders/enemy_pbr.gdshader") as Shader
	var base := "res://assets/textures/enemies/" + folder + "/"
	sm.set_shader_parameter("albedo_tex", load(base + "albedo.png"))
	sm.set_shader_parameter("normal_tex", load(base + "normal.png"))
	sm.set_shader_parameter("roughness_tex", load(base + "roughness.png"))
	sm.set_shader_parameter("ao_tex", load(base + "ao.png"))
	sm.set_shader_parameter("tint", tint)
	sm.set_shader_parameter("uv_scale", uv_s)
	sm.set_shader_parameter("normal_strength", nrm_s)
	sm.set_shader_parameter("metallic_val", met)
	sm.set_shader_parameter("roughness_scale", rgh_s)
	sm.set_shader_parameter("rim_color", Color(0.65, 0.60, 0.54))
	sm.set_shader_parameter("rim_strength", 0.36)
	return sm


func _apply_weapon_pbr_recursive(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var orig: Material = node.mesh.surface_get_material(0)
		var mname: String = orig.resource_name if orig else ""
		var sm: ShaderMaterial = null
		match mname:
			"ForgedIron", "BluedSteel", "DarkSteel":
				sm = _make_wpn_pbr("tarnished_iron", Color(1.18, 1.24, 1.35), 4.5, 1.15, 0.78, 0.62)
			"AgedBrass", "DarkBronze":
				sm = _make_wpn_pbr("tarnished_iron", Color(1.50, 1.16, 0.56), 4.2, 1.05, 0.86, 0.54)
			"WalnutStock", "EbonyStock":
				sm = _make_wpn_pbr("aged_bone", Color(0.62, 0.38, 0.22), 3.8, 1.05, 0.0, 0.74)
			"LeatherGrip":
				sm = _make_wpn_pbr("tattered_cloth", Color(0.82, 0.54, 0.38), 5.5, 1.20, 0.0, 0.90)
			"ObsidianBody":
				sm = _make_wpn_pbr("obsidian_plate", Color(1.15, 1.08, 1.28), 3.6, 1.35, 0.76, 0.64)
		if sm != null:
			node.material_override = sm
	for c in node.get_children():
		_apply_weapon_pbr_recursive(c)


func set_active_weapon(idx: int) -> void:
	idx = clampi(idx, 0, _models.size() - 1)
	if idx == _active_idx:
		return
	_active_idx = idx
	for i in _models.size():
		_models[i].visible = (i == _active_idx)
	_equip_t = 1.0
	_recoil_t = 0.0
	_reload_timer = 0.0
	_reload_dur = 0.0


func trigger_reload_anim(duration: float) -> void:
	_reload_dur = maxf(0.1, duration)
	_reload_timer = _reload_dur


func cancel_reload_anim() -> void:
	_reload_timer = 0.0
	_reload_dur = 0.0


func add_sway(mouse_rel: Vector2) -> void:
	_sway.x = clampf(_sway.x - mouse_rel.x * 0.00055, -0.055, 0.055)
	_sway.y = clampf(_sway.y + mouse_rel.y * 0.00055, -0.045, 0.045)


func trigger_fire_anim(weapon_idx: int) -> void:
	_recoil_t = 1.0
	match weapon_idx:
		PlayerExplorer.WeaponId.REVOLVER:
			_muzzle_light.light_color = Color(1.0, 0.78, 0.34)
			_muzzle_light.light_energy = 4.2
			_muzzle_timer = 0.055
		PlayerExplorer.WeaponId.SHOTGUN:
			_muzzle_light.light_color = Color(1.0, 0.72, 0.28)
			_muzzle_light.light_energy = 5.5
			_muzzle_timer = 0.075
		PlayerExplorer.WeaponId.CROSSBOW:
			_muzzle_light.light_color = Color(1.0, 0.45, 0.12)
			_muzzle_light.light_energy = 3.2
			_muzzle_timer = 0.055
		PlayerExplorer.WeaponId.MORTAR:
			_muzzle_light.light_color = Color(0.75, 0.30, 1.0)
			_muzzle_light.light_energy = 5.0
			_muzzle_timer = 0.095
		PlayerExplorer.WeaponId.MACHINEGUN:
			_muzzle_light.light_color = Color(1.0, 0.76, 0.25)
			_muzzle_light.light_energy = 4.0
			_muzzle_timer = 0.042
		PlayerExplorer.WeaponId.ASTRAL_STAFF:
			_muzzle_light.light_color = Color(0.36, 0.86, 1.0)
			_muzzle_light.light_energy = 7.2
			_muzzle_timer = 0.14


func update_viewmodel(delta: float, move_speed: float, on_floor: bool) -> void:
	_sway = _sway.lerp(Vector2.ZERO, clampf(delta * 10.0, 0.0, 1.0))
	_equip_t = maxf(0.0, _equip_t - delta * 4.5)
	var rec_decay := 4.2
	if _active_idx == PlayerExplorer.WeaponId.MACE:
		rec_decay = 3.2
	elif _active_idx == PlayerExplorer.WeaponId.MACHINEGUN:
		rec_decay = 11.5
	elif _active_idx == PlayerExplorer.WeaponId.ASTRAL_STAFF:
		rec_decay = 2.4
	_recoil_t = maxf(0.0, _recoil_t - delta * rec_decay)

	if _reload_timer > 0.0:
		_reload_timer = maxf(0.0, _reload_timer - delta)

	if _muzzle_timer > 0.0:
		_muzzle_timer = maxf(0.0, _muzzle_timer - delta)
		if _muzzle_timer <= 0.0:
			_muzzle_light.light_energy = 0.0

	if on_floor and move_speed > 0.4:
		_bob_t += delta * (4.6 + move_speed * 0.55)

	var bob_x := cos(_bob_t) * 0.014 * minf(1.0, move_speed / 5.5) if on_floor else 0.0
	var bob_y := absf(sin(_bob_t)) * -0.016 * minf(1.0, move_speed / 5.5) if on_floor else 0.0

	if _active_idx < 0 or _active_idx >= _models.size():
		return
	var slot := _models[_active_idx]
	var base_p: Vector3 = WEAPON_REST_POS[_active_idx]
	var base_r: Vector3 = WEAPON_REST_ROT[_active_idx]

	var rec_p := Vector3.ZERO
	var rec_r := Vector3.ZERO
	if _recoil_t > 0.0:
		var s := sin(_recoil_t * PI)
		match _active_idx:
			PlayerExplorer.WeaponId.MACE:
				rec_p = Vector3(-0.34 * s, -0.06 * s, -0.22 * s)
				rec_r = Vector3(-1.15 * s, 0.65 * s, 0.92 * s)
			PlayerExplorer.WeaponId.REVOLVER:
				rec_p = Vector3(0.0, 0.032 * s, 0.085 * s)
				rec_r = Vector3(0.42 * s, 0.0, -0.08 * s)
			PlayerExplorer.WeaponId.SHOTGUN:
				rec_p = Vector3(0.0, 0.035 * s, 0.15 * s)
				rec_r = Vector3(0.32 * s, 0.0, 0.0)
			PlayerExplorer.WeaponId.CROSSBOW:
				rec_p = Vector3(0.0, 0.012 * s, 0.075 * s)
				rec_r = Vector3(0.11 * s, 0.0, 0.0)
			PlayerExplorer.WeaponId.MORTAR:
				rec_p = Vector3(0.0, 0.04 * s, 0.18 * s)
				rec_r = Vector3(0.26 * s, 0.0, 0.0)
			PlayerExplorer.WeaponId.MACHINEGUN:
				rec_p = Vector3(randf_range(-0.008, 0.008) * s, 0.010 * s, 0.055 * s)
				rec_r = Vector3(0.075 * s, randf_range(-0.018, 0.018) * s, 0.0)
			PlayerExplorer.WeaponId.ASTRAL_STAFF:
				rec_p = Vector3(-0.03 * s, 0.045 * s, -0.14 * s)
				rec_r = Vector3(-0.22 * s, 0.0, 0.18 * s)

	var rel_p := Vector3.ZERO
	var rel_r := Vector3.ZERO
	if _reload_timer > 0.0 and _reload_dur > 0.0:
		var prog := clampf(1.0 - (_reload_timer / _reload_dur), 0.0, 1.0)
		var dip := sin(prog * PI)
		var work_bob := sin(prog * PI * 4.0) * 0.018 * dip
		if _active_idx == PlayerExplorer.WeaponId.ASTRAL_STAFF:
			# Channeling arcane crystal lift & ritual swirl
			rel_p = Vector3(-0.06 * dip, -0.05 * dip + work_bob, -0.04 * dip)
			rel_r = Vector3(0.28 * dip, 0.18 * dip, -0.35 * dip + sin(prog * TAU) * 0.12 * dip)
		else:
			# Mechanical dip, cant sideways, and chamber/drum rack
			rel_p = Vector3(-0.08 * dip, -0.22 * dip + work_bob, 0.05 * dip)
			rel_r = Vector3(-0.52 * dip, 0.24 * dip, 0.58 * dip)

	var equip_drop := _equip_t * _equip_t * 0.35
	slot.position = base_p + Vector3(_sway.x + bob_x, _sway.y + bob_y - equip_drop, 0.0) + rec_p + rel_p
	slot.rotation = base_r + Vector3(-equip_drop * 1.1, _sway.x * 1.4, -_sway.x * 1.2) + rec_r + rel_r


func get_muzzle_world_pos() -> Vector3:
	return to_global(Vector3(0.16, -0.14, -0.78))
