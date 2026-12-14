class_name EnemyBase
extends CharacterBody3D

signal enemy_died(enemy: EnemyBase)
signal boss_hp_changed(cur_hp: float, max_hp: float, boss_name: String)

enum Archetype {
	SKELETON_WARRIOR,
	BONE_ARCHER,
	STONE_BRUTE,
	CRYPT_HOUND,
	FLOATING_IMP,
	PIT_FIEND,
	ASHEN_OVERLORD,
	ASHEN_ACOLYTE,
}

enum State { DORMANT, CHASE, TELEGRAPH, ATTACK, STAGGER, DEAD }
enum DeathStyle { EXPLODE, BURN_ASH, MELT, ARCANE_SHATTER }

const CONFIG := {
	Archetype.SKELETON_WARRIOR: {
		"name": "Skeleton Warrior",
		"model": "res://assets/models/enemies/skeleton_warrior.glb",
		"hp": 72.0, "speed": 4.4, "damage": 14.0, "range": 2.35, "preferred": 1.8,
		"telegraph": 0.42, "cooldown": 1.1, "radius": 0.48, "height": 1.85,
		"ranged": false, "flying": false, "sound": "skel_rattle", "gib_col": Color(0.76, 0.72, 0.62),
	},
	Archetype.BONE_ARCHER: {
		"name": "Bone Archer",
		"model": "res://assets/models/enemies/bone_archer.glb",
		"hp": 58.0, "speed": 4.2, "damage": 13.0, "range": 19.0, "preferred": 11.0,
		"telegraph": 0.55, "cooldown": 1.85, "radius": 0.45, "height": 1.85,
		"ranged": true, "flying": false, "sound": "skel_rattle", "gib_col": Color(0.72, 0.70, 0.60),
		"proj_col": Color(0.25, 1.0, 0.48), "proj_spd": 22.0, "proj_bolt": true,
	},
	Archetype.STONE_BRUTE: {
		"name": "Stone Brute",
		"model": "res://assets/models/enemies/stone_brute.glb",
		"hp": 190.0, "speed": 3.1, "damage": 26.0, "range": 3.0, "preferred": 2.2,
		"telegraph": 0.62, "cooldown": 1.75, "radius": 0.78, "height": 2.25,
		"ranged": false, "flying": false, "sound": "brute_roar", "gib_col": Color(0.36, 0.34, 0.32),
	},
	Archetype.CRYPT_HOUND: {
		"name": "Crypt Hound",
		"model": "res://assets/models/enemies/crypt_hound.glb",
		"hp": 52.0, "speed": 6.6, "damage": 11.0, "range": 2.25, "preferred": 1.6,
		"telegraph": 0.28, "cooldown": 0.95, "radius": 0.48, "height": 1.05,
		"ranged": false, "flying": false, "sound": "hound_snarl", "gib_col": Color(0.45, 0.12, 0.10),
	},
	Archetype.FLOATING_IMP: {
		"name": "Floating Imp",
		"model": "res://assets/models/enemies/floating_imp.glb",
		"hp": 76.0, "speed": 4.2, "damage": 15.0, "range": 21.0, "preferred": 10.5,
		"telegraph": 0.52, "cooldown": 1.95, "radius": 0.50, "height": 1.95,
		"ranged": true, "flying": true, "sound": "imp_screech", "gib_col": Color(0.55, 0.14, 0.12),
		"proj_col": Color(1.0, 0.45, 0.08), "proj_spd": 16.5, "proj_bolt": false,
	},
	Archetype.PIT_FIEND: {
		"name": "Pit Fiend, Lord of Ash",
		"model": "res://assets/models/enemies/pit_fiend.glb",
		"hp": 640.0, "speed": 4.0, "damage": 30.0, "range": 22.0, "preferred": 4.5,
		"telegraph": 0.58, "cooldown": 1.45, "radius": 0.95, "height": 2.95,
		"ranged": true, "flying": false, "sound": "boss_roar", "gib_col": Color(0.42, 0.08, 0.06),
		"proj_col": Color(1.0, 0.28, 0.04), "proj_spd": 18.0, "proj_bolt": false,
	},
	Archetype.ASHEN_OVERLORD: {
		"name": "Malakor, the Ashen Overlord",
		"model": "res://assets/models/enemies/ashen_overlord.glb",
		"hp": 1350.0, "speed": 4.4, "damage": 36.0, "range": 26.0, "preferred": 5.5,
		"telegraph": 0.54, "cooldown": 1.25, "radius": 1.15, "height": 3.55,
		"ranged": true, "flying": false, "sound": "boss_roar", "gib_col": Color(0.32, 0.04, 0.06),
		"proj_col": Color(1.0, 0.18, 0.04), "proj_spd": 20.5, "proj_bolt": false,
	},
	Archetype.ASHEN_ACOLYTE: {
		"name": "Ashen Acolyte",
		"model": "res://assets/models/enemies/ashen_acolyte.glb",
		"hp": 68.0, "speed": 3.6, "damage": 12.0, "range": 17.5, "preferred": 12.5,
		"telegraph": 0.55, "cooldown": 2.20, "radius": 0.46, "height": 1.88,
		"ranged": true, "flying": false, "sound": "imp_screech", "gib_col": Color(0.58, 0.14, 0.16),
		"proj_col": Color(1.0, 0.22, 0.28), "proj_spd": 17.0, "proj_bolt": false,
	},
}

var archetype: int = Archetype.SKELETON_WARRIOR
var sector_id: int = 0
var state: int = State.DORMANT
var hp: float = 70.0
var max_hp: float = 70.0
var is_boss: bool = false
var boss_role: String = ""
var display_name: String = ""
var guard_active: bool = false

var player: PlayerExplorer
var dungeon: DungeonBuilder
var combat_manager: CombatManager
var combat_audio: CombatAudio
var encounter_manager: Node

var _cfg: Dictionary = {}
var _model_root: Node3D
var _limbs: Dictionary = {}
var _pbr_mats: Array[ShaderMaterial] = []
var _extra_meshes: Array[MeshInstance3D] = []
var _tele_light: OmniLight3D
var last_death_style: int = -1

static var _tex_cache: Dictionary = {}
static var _enemy_shader: Shader = null

var _state_timer: float = 0.0
var _attack_cd: float = 0.0
var _anim_t: float = 0.0
var _stride_phase: float = 0.0
var _run_blend: float = 0.0
var _telegraph_total: float = 0.55
var _hit_flash: float = 0.0
var _strafe_sign: float = 1.0
var _boss_attack_idx: int = 0
var _base_hover_y: float = 0.0
var _boss_origin: Vector3 = Vector3.ZERO
var _guard_timer: float = 0.0
var _burn_timer: float = 0.0
var _burn_dps: float = 0.0
var _burn_tick: float = 0.0
var _buff_timer: float = 0.0
var _summon_cd: float = 6.0
var _teleport_cd: float = 5.5


func setup(p_archetype: int, p_pos: Vector3, p_sector_id: int, p_force_boss: bool = false, p_boss_name: String = "", p_hp_mult: float = 1.0, p_boss_role: String = "") -> void:
	archetype = p_archetype
	sector_id = p_sector_id
	_cfg = CONFIG[archetype]
	max_hp = float(_cfg.hp) * p_hp_mult
	hp = max_hp
	is_boss = p_force_boss or (archetype == Archetype.PIT_FIEND) or (archetype == Archetype.ASHEN_OVERLORD)
	boss_role = p_boss_role
	if is_boss and boss_role.is_empty():
		boss_role = "malakor" if archetype == Archetype.ASHEN_OVERLORD else "pit_fiend"
	display_name = p_boss_name if not p_boss_name.is_empty() else String(_cfg.name)
	global_position = p_pos
	_base_hover_y = p_pos.y
	_boss_origin = p_pos
	_strafe_sign = 1.0 if randf() > 0.5 else -1.0
	_stride_phase = randf() * TAU

	collision_layer = 4
	collision_mask = 1

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = float(_cfg.radius)
	cap.height = float(_cfg.height)
	col.shape = cap
	col.position = Vector3(0.0, float(_cfg.height) * 0.5, 0.0)
	add_child(col)

	var scene := load(String(_cfg.model)) as PackedScene
	if scene:
		_model_root = scene.instantiate() as Node3D
		add_child(_model_root)
		for lname in ["Torso", "Head", "ArmL", "ArmR", "LegL", "LegR", "KneeL", "KneeR", "FootL", "FootR", "WingL", "WingR", "Tail"]:
			var found := _model_root.find_child(lname, true, false)
			if found is Node3D:
				_limbs[lname] = found
		_apply_enemy_pbr_recursive(_model_root)

	_tele_light = OmniLight3D.new()
	_tele_light.position = Vector3(0.0, float(_cfg.height) * 0.72, -0.35)
	_tele_light.light_color = Color(1.0, 0.35, 0.08)
	_tele_light.light_energy = 0.0
	_tele_light.omni_range = 4.5
	_tele_light.shadow_enabled = false
	add_child(_tele_light)


func wake_up() -> void:
	if state == State.DORMANT:
		state = State.CHASE
		if combat_audio:
			combat_audio.play_3d(String(_cfg.sound), global_position, 0.12, 0.0 if is_boss else -3.0)
		if is_boss:
			emit_signal("boss_hp_changed", hp, max_hp, display_name)


func get_limb_names() -> Array:
	return _limbs.keys()


static func _get_tex_set(folder: String) -> Dictionary:
	if _tex_cache.has(folder):
		return _tex_cache[folder]
	var base := "res://assets/textures/enemies/" + folder + "/"
	var d := {
		"albedo": load(base + "albedo.png") as Texture2D,
		"normal": load(base + "normal.png") as Texture2D,
		"roughness": load(base + "roughness.png") as Texture2D,
		"ao": load(base + "ao.png") as Texture2D,
	}
	_tex_cache[folder] = d
	return d


func _make_pbr_mat(folder: String, tint: Color, uv_s: float, nrm_s: float, met: float, rgh_s: float, rim_col: Color) -> ShaderMaterial:
	if _enemy_shader == null:
		_enemy_shader = load("res://assets/shaders/enemy_pbr.gdshader") as Shader
	var sm := ShaderMaterial.new()
	sm.shader = _enemy_shader
	var ts := _get_tex_set(folder)
	sm.set_shader_parameter("albedo_tex", ts.albedo)
	sm.set_shader_parameter("normal_tex", ts.normal)
	sm.set_shader_parameter("roughness_tex", ts.roughness)
	sm.set_shader_parameter("ao_tex", ts.ao)
	sm.set_shader_parameter("tint", tint)
	sm.set_shader_parameter("uv_scale", uv_s)
	sm.set_shader_parameter("normal_strength", nrm_s)
	sm.set_shader_parameter("metallic_val", met)
	sm.set_shader_parameter("roughness_scale", rgh_s)
	sm.set_shader_parameter("rim_color", rim_col)
	sm.set_shader_parameter("rim_strength", 0.32)
	_pbr_mats.append(sm)
	return sm


func _apply_enemy_pbr_recursive(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var orig: Material = node.mesh.surface_get_material(0)
		var mname: String = orig.resource_name if orig else ""
		var sm: ShaderMaterial = null
		match mname:
			"Bone", "SpikesBone":
				sm = _make_pbr_mat("aged_bone", Color(1.05, 1.02, 0.96), 2.4, 1.45, 0.0, 0.95, Color(0.55, 0.48, 0.38))
			"ImpHorn", "DemonHorn":
				sm = _make_pbr_mat("aged_bone", Color(0.28, 0.22, 0.20), 2.2, 1.55, 0.12, 0.72, Color(0.45, 0.25, 0.20))
			"DarkIron", "ShackleIron":
				sm = _make_pbr_mat("tarnished_iron", Color(0.82, 0.84, 0.90), 2.6, 1.35, 0.85, 0.90, Color(0.52, 0.56, 0.65))
			"SteelBlade":
				sm = _make_pbr_mat("tarnished_iron", Color(1.25, 1.28, 1.35), 2.8, 1.05, 0.94, 0.62, Color(0.75, 0.80, 0.88))
			"TatteredCloth":
				sm = _make_pbr_mat("tattered_cloth", Color(1.10, 0.48, 0.44), 3.2, 1.35, 0.0, 1.05, Color(0.42, 0.22, 0.20))
			"DarkCloak":
				sm = _make_pbr_mat("tattered_cloth", Color(0.62, 0.82, 0.74), 2.8, 1.40, 0.0, 1.05, Color(0.28, 0.42, 0.36))
			"BowWood":
				sm = _make_pbr_mat("aged_bone", Color(0.52, 0.34, 0.20), 2.8, 1.25, 0.0, 0.85, Color(0.42, 0.30, 0.18))
			"GraniteFlesh":
				sm = _make_pbr_mat("granite_flesh", Color(1.08, 1.04, 1.00), 1.35, 1.85, 0.06, 1.02, Color(0.55, 0.38, 0.26))
			"FlayedHide":
				sm = _make_pbr_mat("demon_hide", Color(0.95, 0.75, 0.72), 2.2, 1.65, 0.04, 0.86, Color(0.55, 0.22, 0.18))
			"ImpSkin", "FiendHide":
				sm = _make_pbr_mat("demon_hide", Color(1.18, 0.88, 0.82), 1.75, 1.60, 0.08, 0.82, Color(0.68, 0.26, 0.14))
			"WingMembrane":
				sm = _make_pbr_mat("demon_hide", Color(0.58, 0.34, 0.38), 1.6, 1.40, 0.0, 0.92, Color(0.48, 0.18, 0.22))
			"ObsidianArmor":
				sm = _make_pbr_mat("obsidian_plate", Color(1.10, 1.05, 1.22), 1.8, 1.55, 0.82, 0.78, Color(0.55, 0.35, 0.65))
		if sm != null:
			node.material_override = sm
		else:
			_extra_meshes.append(node)
	for c in node.get_children():
		_apply_enemy_pbr_recursive(c)


func is_headshot_pos(hit_pos: Vector3) -> bool:
	if hit_pos == Vector3.ZERO or archetype == Archetype.CRYPT_HOUND:
		return false
	return hit_pos.y >= global_position.y + float(_cfg.height) * 0.72


func apply_burn(dps: float, duration: float) -> void:
	_burn_dps = maxf(_burn_dps, dps)
	_burn_timer = maxf(_burn_timer, duration)


func break_guard() -> void:
	if not guard_active:
		return
	guard_active = false
	_guard_timer = 0.0
	state = State.STAGGER
	_state_timer = 0.65
	_tele_light.light_energy = 0.0
	if combat_manager:
		combat_manager.spawn_spark_burst(global_position + Vector3(0, float(_cfg.height) * 0.55, 0), Vector3.UP, Color(1.0, 0.85, 0.30), 26, 0.45)
	if combat_audio:
		combat_audio.play_3d("mace_hit", global_position, 0.08, 1.0)


func receive_acolyte_heal(amount: float) -> void:
	if state == State.DEAD:
		return
	hp = minf(max_hp, hp + amount)
	_buff_timer = 4.0
	if is_boss:
		emit_signal("boss_hp_changed", hp, max_hp, display_name)
	if combat_manager:
		combat_manager.spawn_spark_burst(global_position + Vector3(0, float(_cfg.height) * 0.6, 0), Vector3.UP, Color(1.0, 0.24, 0.30), 12, 0.30)


func take_damage(amount: float, knockback: Vector3 = Vector3.ZERO, hit_pos: Vector3 = Vector3.ZERO, force_death_style: int = -1) -> bool:
	if state == State.DEAD:
		return false
	if state == State.DORMANT:
		wake_up()

	if guard_active:
		var blocked := false
		if boss_role == "warden":
			var fwd := -global_transform.basis.z
			var incoming := Vector3(knockback.x, 0.0, knockback.z)
			if incoming.length_squared() < 0.01 or fwd.dot(incoming.normalized()) < -0.15:
				blocked = true
				amount *= 0.25
		elif boss_role == "archon":
			blocked = true
			amount *= 0.40
		if blocked and combat_manager:
			combat_manager.spawn_spark_burst(hit_pos if hit_pos != Vector3.ZERO else global_position + Vector3(0, 1.3, 0), Vector3.UP, Color(0.85, 0.90, 1.0), 10, 0.22)

	var is_crit := is_headshot_pos(hit_pos)
	if is_crit:
		amount *= 1.75

	hp = maxf(0.0, hp - amount)
	_hit_flash = 0.20 if is_crit else 0.14
	var kb_scale := 0.25 if (is_boss or archetype == Archetype.STONE_BRUTE) else 0.75
	velocity += knockback * kb_scale

	if is_boss:
		emit_signal("boss_hp_changed", hp, max_hp, display_name)

	if is_crit and combat_audio:
		combat_audio.play_2d("headshot_crunch", 0.08, -1.5)

	if hp <= 0.0:
		_die(force_death_style)
		return true

	if combat_audio:
		combat_audio.play_3d("enemy_hit", hit_pos if hit_pos != Vector3.ZERO else global_position, 0.14, -2.0)

	if not is_boss and state != State.STAGGER and amount >= 28.0:
		state = State.STAGGER
		_state_timer = 0.24
		_tele_light.light_energy = 0.0
	return false


func _pick_death_style() -> int:
	var w_exp: float = 1.0
	var w_burn: float = 1.0
	var w_melt: float = 1.0
	var w_arc: float = 1.0
	if player != null:
		match player.active_weapon:
			PlayerExplorer.WeaponId.ASTRAL_STAFF:
				w_arc += 2.4
			PlayerExplorer.WeaponId.MACHINEGUN:
				w_exp += 0.55
				w_burn += 0.40
			PlayerExplorer.WeaponId.MORTAR:
				w_exp += 0.8
				w_arc += 0.6
			PlayerExplorer.WeaponId.CROSSBOW:
				w_burn += 0.7
			PlayerExplorer.WeaponId.SHOTGUN:
				w_exp += 0.5
			PlayerExplorer.WeaponId.REVOLVER:
				w_exp += 0.3
			PlayerExplorer.WeaponId.MACE:
				w_exp += 0.35
				w_melt += 0.35
	var total := w_exp + w_burn + w_melt + w_arc
	var r := randf() * total
	if r < w_exp:
		return DeathStyle.EXPLODE
	r -= w_exp
	if r < w_burn:
		return DeathStyle.BURN_ASH
	r -= w_burn
	if r < w_melt:
		return DeathStyle.MELT
	return DeathStyle.ARCANE_SHATTER


func _set_death_shader(mode: int, progress: float, origin: Vector3, tint_col: Color) -> void:
	for sm in _pbr_mats:
		sm.set_shader_parameter("death_mode", mode)
		sm.set_shader_parameter("death_progress", progress)
		sm.set_shader_parameter("enemy_origin", origin)
		sm.set_shader_parameter("death_tint", tint_col)
		sm.set_shader_parameter("hit_flash", 0.0)
		sm.set_shader_parameter("telegraph_glow", 0.0)


func _set_death_progress(p: float) -> void:
	for sm in _pbr_mats:
		sm.set_shader_parameter("death_progress", p)


func _hide_extra_meshes() -> void:
	for m in _extra_meshes:
		if is_instance_valid(m):
			m.visible = false


func _die(force_style: int = -1) -> void:
	state = State.DEAD
	collision_layer = 0
	collision_mask = 0
	_tele_light.light_energy = 0.0
	emit_signal("enemy_died", self)

	var style := force_style if (force_style >= 0 and force_style <= DeathStyle.ARCANE_SHATTER) else _pick_death_style()
	last_death_style = style

	if _model_root == null:
		queue_free()
		return

	var floor_pos := Vector3(global_position.x, _base_hover_y if bool(_cfg.flying) else global_position.y, global_position.z)
	var h: float = float(_cfg.height)

	match style:
		DeathStyle.EXPLODE:
			_die_explode(floor_pos)
		DeathStyle.BURN_ASH:
			_die_burn_ash(floor_pos, h)
		DeathStyle.MELT:
			_die_melt(floor_pos)
		DeathStyle.ARCANE_SHATTER:
			_die_arcane_shatter(floor_pos, h)


func _die_explode(floor_pos: Vector3) -> void:
	# Brief volatile overcharge swell, then detonate into gibs & shockwave
	for sm in _pbr_mats:
		sm.set_shader_parameter("hit_flash", 1.0)
	var swell_t := 0.18 if is_boss else 0.08
	var tw := create_tween()
	tw.tween_property(_model_root, "scale", Vector3.ONE * (1.28 if is_boss else 1.18), swell_t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if is_instance_valid(_model_root):
			_model_root.visible = false
		if combat_audio:
			combat_audio.play_3d("death_explode", floor_pos, 0.12, 2.0 if is_boss else -0.5)
		if combat_manager:
			combat_manager.spawn_death_explosion(floor_pos, Color(_cfg.gib_col), is_boss)
	)
	tw.tween_callback(queue_free)


func _die_burn_ash(floor_pos: Vector3, h: float) -> void:
	var dur := 1.85 if is_boss else 1.35
	_set_death_shader(1, 0.0, floor_pos, Color(1.0, 0.42, 0.06))
	if combat_audio:
		combat_audio.play_3d("death_burn", floor_pos, 0.10, 1.5 if is_boss else -1.0)
	if combat_manager:
		combat_manager.spawn_death_burn_vfx(floor_pos, h, is_boss)

	var tw := create_tween()
	tw.tween_method(_set_death_progress, 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(_model_root, "rotation:y", _model_root.rotation.y + randf_range(-0.45, 0.45), dur * 0.65)
	tw.parallel().tween_property(_model_root, "rotation:x", -0.18, dur * 0.55)
	var hide_tw := create_tween()
	hide_tw.tween_interval(dur * 0.32)
	hide_tw.tween_callback(_hide_extra_meshes)
	tw.tween_callback(queue_free)


func _die_melt(floor_pos: Vector3) -> void:
	var dur := 1.95 if is_boss else 1.45
	var is_demonic := (archetype == Archetype.FLOATING_IMP or archetype == Archetype.PIT_FIEND or archetype == Archetype.ASHEN_OVERLORD)
	var melt_col := Color(1.0, 0.34, 0.05) if is_demonic else Color(0.24, 0.92, 0.32)
	_set_death_shader(2, 0.0, floor_pos, melt_col)
	if combat_audio:
		combat_audio.play_3d("death_melt", floor_pos, 0.10, 1.5 if is_boss else -1.0)
	if combat_manager:
		combat_manager.spawn_death_melt_vfx(floor_pos, melt_col, is_boss)

	var tw := create_tween()
	tw.tween_method(_set_death_progress, 0.0, 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	var hide_tw := create_tween()
	hide_tw.tween_interval(dur * 0.35)
	hide_tw.tween_callback(_hide_extra_meshes)
	tw.tween_callback(queue_free)


func _die_arcane_shatter(floor_pos: Vector3, h: float) -> void:
	var charge_t := 0.52 if is_boss else 0.32
	_set_death_shader(3, 0.0, floor_pos, Color(0.45, 0.85, 1.0))
	if combat_audio:
		combat_audio.play_3d("enemy_death", floor_pos, 0.16, -2.5)

	var tw := create_tween()
	tw.tween_method(_set_death_progress, 0.0, 1.0, charge_t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		if is_instance_valid(_model_root):
			_model_root.visible = false
		_hide_extra_meshes()
		if combat_audio:
			combat_audio.play_3d("death_shatter", floor_pos, 0.10, 2.0 if is_boss else -0.5)
		if combat_manager:
			combat_manager.spawn_death_shatter_vfx(floor_pos, h, is_boss)
	)
	tw.tween_callback(queue_free)


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return

	_anim_t += delta
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_hit_flash = maxf(0.0, _hit_flash - delta)
	_buff_timer = maxf(0.0, _buff_timer - delta)
	if _guard_timer > 0.0:
		_guard_timer -= delta
		if _guard_timer <= 0.0:
			guard_active = false
	if _burn_timer > 0.0:
		_burn_timer -= delta
		_burn_tick -= delta
		if _burn_tick <= 0.0:
			_burn_tick = 0.50
			if combat_manager:
				combat_manager.spawn_spark_burst(global_position + Vector3(0, float(_cfg.height) * 0.55, 0), Vector3.UP, Color(1.0, 0.42, 0.08), 5, 0.25)
			take_damage(_burn_dps * 0.50)
			if state == State.DEAD:
				return
	var flash_v := clampf(_hit_flash / 0.14, 0.0, 1.0)
	var tele_v := (0.65 + 0.35 * sin(_anim_t * 24.0)) if (state == State.TELEGRAPH or guard_active) else (0.28 if _buff_timer > 0.0 else 0.0)
	for sm in _pbr_mats:
		sm.set_shader_parameter("hit_flash", flash_v)
		sm.set_shader_parameter("telegraph_glow", tele_v)

	if state == State.DORMANT or player == null or player.is_dead:
		_animate_limbs(delta, 0.0, 0.0)
		return

	var to_player := player.global_position - global_position
	var flat_to := Vector3(to_player.x, 0.0, to_player.z)
	var dist := flat_to.length()
	var dir := flat_to.normalized() if dist > 0.01 else Vector3.FORWARD

	# Target yaw toward player (Bone Archer turns into its run direction during CHASE)
	var player_yaw := atan2(-dir.x, -dir.z)
	var cur_h_speed := Vector2(velocity.x, velocity.z).length()
	var target_yaw := player_yaw
	var turn_rate := 8.0
	if archetype == Archetype.BONE_ARCHER:
		if state == State.CHASE and cur_h_speed > 0.55:
			target_yaw = atan2(-velocity.x, -velocity.z)
			turn_rate = 9.5
		else:
			turn_rate = 11.5
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * turn_rate, 0.0, 1.0))

	var is_flying: bool = bool(_cfg.flying)
	var speed: float = float(_cfg.speed) * MenuUI.get_speed_scale()
	if _buff_timer > 0.0:
		speed *= 1.22
	if is_boss and hp < max_hp * 0.5:
		speed *= 1.24
	if guard_active and boss_role == "warden":
		speed *= 0.65

	# Bone Archon periodic teleportation & skeleton summoning timers
	if is_boss and boss_role == "archon" and state == State.CHASE:
		_teleport_cd -= delta
		_summon_cd -= delta
		if _teleport_cd <= 0.0:
			_teleport_cd = 4.8 if hp < max_hp * 0.5 else 6.5
			_archon_blink()

	match state:
		State.STAGGER:
			_state_timer -= delta
			velocity.x = lerpf(velocity.x, 0.0, delta * 8.0)
			velocity.z = lerpf(velocity.z, 0.0, delta * 8.0)
			if _state_timer <= 0.0:
				state = State.CHASE

		State.CHASE:
			var move_dir := Vector3.ZERO
			var pref: float = float(_cfg.preferred)
			var atk_range: float = float(_cfg.range)
			var has_los := _has_line_of_sight()

			if dist > pref or not has_los:
				move_dir = dir
			elif bool(_cfg.ranged) and dist < pref * 0.65:
				move_dir = -dir * 0.65 + dir.cross(Vector3.UP) * _strafe_sign * 0.55
			elif bool(_cfg.ranged):
				move_dir = dir.cross(Vector3.UP) * _strafe_sign * 0.6

			move_dir = _apply_separation(move_dir)
			if move_dir.length_squared() > 0.001:
				move_dir = move_dir.normalized()

			# Avoid walking into lava or solid walls
			if dungeon and not is_flying:
				var probe := global_position + move_dir * (float(_cfg.radius) + 0.65)
				if not dungeon.is_walkable_world(probe, false):
					# Try strafing around obstacle/lava
					var left_d := move_dir.rotated(Vector3.UP, PI * 0.45)
					var right_d := move_dir.rotated(Vector3.UP, -PI * 0.45)
					if dungeon.is_walkable_world(global_position + left_d * 0.9, false):
						move_dir = left_d
					elif dungeon.is_walkable_world(global_position + right_d * 0.9, false):
						move_dir = right_d
					else:
						move_dir = Vector3.ZERO

			velocity.x = lerpf(velocity.x, move_dir.x * speed, clampf(delta * 7.0, 0.0, 1.0))
			velocity.z = lerpf(velocity.z, move_dir.z * speed, clampf(delta * 7.0, 0.0, 1.0))

			# Attack trigger check
			var can_attack := (_attack_cd <= 0.0 and dist <= atk_range and has_los)
			if is_boss and dist <= 4.2 and _attack_cd <= 0.0:
				can_attack = true
			if can_attack:
				state = State.TELEGRAPH
				_state_timer = float(_cfg.telegraph) * (0.78 if (is_boss and hp < max_hp * 0.5) else 1.0)
				_telegraph_total = maxf(0.05, _state_timer)
				_tele_light.light_energy = 4.2
				if combat_audio:
					combat_audio.play_3d(String(_cfg.sound), global_position, 0.14, 0.5 if is_boss else -2.5)

		State.TELEGRAPH:
			_state_timer -= delta
			velocity.x = lerpf(velocity.x, 0.0, delta * 9.0)
			velocity.z = lerpf(velocity.z, 0.0, delta * 9.0)
			_tele_light.light_energy = 3.5 + sin(_anim_t * 28.0) * 1.5
			if _state_timer <= 0.0:
				_execute_attack(dist, dir)
				state = State.ATTACK
				_state_timer = 0.28
				_tele_light.light_energy = 0.0
				_attack_cd = float(_cfg.cooldown) * MenuUI.get_aggression_scale() * (0.76 if (is_boss and hp < max_hp * 0.5) else 1.0)

		State.ATTACK:
			_state_timer -= delta
			velocity.x = lerpf(velocity.x, 0.0, delta * 8.0)
			velocity.z = lerpf(velocity.z, 0.0, delta * 8.0)
			if _state_timer <= 0.0:
				state = State.CHASE
				if archetype == Archetype.BONE_ARCHER and randf() < 0.45:
					_strafe_sign = -_strafe_sign

	if is_flying:
		var target_y := _base_hover_y + 0.35 + sin(_anim_t * 2.8) * 0.25
		velocity.y = (target_y - global_position.y) * 4.0
	else:
		if not is_on_floor():
			velocity.y -= 18.0 * delta

	move_and_slide()
	var aim_yaw_diff := wrapf(player_yaw - rotation.y, -PI, PI)
	_animate_limbs(delta, Vector2(velocity.x, velocity.z).length(), aim_yaw_diff)


func _archon_blink() -> void:
	if dungeon == null:
		return
	var offsets := [
		Vector3(5.2, 0.0, 0.0), Vector3(-5.2, 0.0, 0.0),
		Vector3(0.0, 0.0, 5.2), Vector3(0.0, 0.0, -5.2),
		Vector3(4.2, 0.0, 4.2), Vector3(-4.2, 0.0, -4.2),
	]
	offsets.shuffle()
	for off in offsets:
		var cand: Vector3 = _boss_origin + off
		if dungeon.is_walkable_world(cand, false) and cand.distance_to(global_position) > 3.5:
			if combat_manager:
				combat_manager.spawn_spark_burst(global_position + Vector3(0, 1.4, 0), Vector3.UP, Color(0.55, 0.22, 1.0), 22, 0.40)
			global_position = Vector3(cand.x, global_position.y, cand.z)
			if combat_manager:
				combat_manager.spawn_spark_burst(global_position + Vector3(0, 1.4, 0), Vector3.UP, Color(0.55, 0.22, 1.0), 22, 0.40)
			if combat_audio:
				combat_audio.play_3d("astral_cast", global_position, 0.10, -1.0)
			return


func _execute_attack(dist: float, dir: Vector3) -> void:
	var dmg: float = float(_cfg.damage)
	var proj_scale: float = MenuUI.get_proj_speed_scale()
	if is_boss:
		_boss_attack_idx = (_boss_attack_idx + 1) % 3
		match boss_role:
			"warden":
				# Level 2: Catacomb Warden — Flail sweep, jumpable shockwave ring, and Front-Guard stance
				if _boss_attack_idx == 1 and not guard_active:
					guard_active = true
					_guard_timer = 2.6
					_tele_light.light_color = Color(1.0, 0.85, 0.30)
					_tele_light.light_energy = 3.6
					if combat_audio:
						combat_audio.play_3d("brute_roar", global_position, 0.10, 0.5)
					return
				if dist <= 4.2 and player:
					player.take_damage(dmg, dir)
				if combat_manager:
					combat_manager.spawn_shockwave_ring(global_position, 14.0, 11.5 * proj_scale, dmg * 0.80, Color(0.95, 0.65, 0.22))
					combat_manager.spawn_spark_burst(global_position + dir * 1.4 + Vector3(0, 0.3, 0), Vector3.UP, Color(1.0, 0.68, 0.20), 22, 0.45)
				if combat_audio:
					combat_audio.play_3d("mortar_explode", global_position, 0.12, 0.4)
				return

			"ignis":
				# Level 3: Ignis, Forge Fiend — Lingering magma pools, sweeping flame cone & sub-50% lava surges
				if dist <= 7.2 and _boss_attack_idx == 1:
					if combat_manager:
						combat_manager.spawn_flame_cone(global_position, dir, 7.8, dmg * 0.85)
					if combat_audio:
						combat_audio.play_3d("death_burn", global_position, 0.10, 0.8)
				else:
					var origin := global_position + Vector3(0, 2.0, 0) + dir * 0.9
					var aim := ((player.global_position + Vector3(0, 0.6, 0)) - origin).normalized()
					var angs := [-0.20, 0.0, 0.20] if hp >= max_hp * 0.5 else [-0.28, -0.10, 0.10, 0.28]
					for ang in angs:
						var v := (aim.rotated(Vector3.UP, ang) + Vector3(0, 0.22, 0)).normalized() * (15.5 * proj_scale)
						if combat_manager:
							var pr := combat_manager.spawn_projectile(origin, v, dmg * 0.65, false, Color(1.0, 0.34, 0.04), 0.72, 2.0, false, 0.22)
							pr.leave_magma_pool = true
					if hp < max_hp * 0.5 and combat_manager and player:
						combat_manager.spawn_magma_pool(Vector3(player.global_position.x, player.global_position.y + 0.04, player.global_position.z), 2.5, 5.2, 16.0)
					if combat_audio:
						combat_audio.play_3d("mortar_launch", origin, 0.10, 0.5)
				return

			"archon":
				# Level 4: The Bone Archon — Destructible homing necrotic skulls + Skeleton summoning behind Bone Shield
				if _summon_cd <= 0.0 and encounter_manager and encounter_manager.has_method("spawn_minion"):
					_summon_cd = 13.5
					guard_active = true
					_guard_timer = 4.5
					for sx in [-2.0, 2.0]:
						var spos := global_position + Vector3(sx, 0.0, 1.4)
						if dungeon == null or dungeon.is_walkable_world(spos, false):
							encounter_manager.spawn_minion(Archetype.SKELETON_WARRIOR, spos, sector_id)
					if combat_manager:
						combat_manager.spawn_spark_burst(global_position + Vector3(0, 1.6, 0), Vector3.UP, Color(0.55, 0.95, 0.45), 26, 0.45)
					if combat_audio:
						combat_audio.play_3d("boss_roar", global_position, 0.10, 0.4)
					return
				var origin := global_position + Vector3(0, 2.1, 0) + dir * 0.9
				var aim := ((player.global_position + Vector3(0, 1.1, 0)) - origin).normalized()
				var skull_angs := [-0.22, 0.22] if hp >= max_hp * 0.5 else [-0.30, 0.0, 0.30]
				for ang in skull_angs:
					var v := aim.rotated(Vector3.UP, ang) * (12.5 * proj_scale)
					if combat_manager:
						var pr := combat_manager.spawn_projectile(origin, v, dmg * 0.70, false, Color(0.52, 1.0, 0.38), 0.0, 0.0, false, 0.20)
						pr.homing_target = player
						pr.homing_turn = 2.4
						pr.make_destructible(18.0)
				if combat_audio:
					combat_audio.play_3d("astral_cast", origin, 0.10, 0.2)
				return

			_:
				# Level 1 Pit Fiend & Level 5 Malakor, the Ashen Overlord
				var is_final := (boss_role == "malakor" or archetype == Archetype.ASHEN_OVERLORD)
				if dist <= (5.0 if is_final else 4.3):
					if player:
						player.take_damage(dmg, dir)
					if combat_manager:
						combat_manager.spawn_spark_burst(global_position + dir * 1.8 + Vector3(0, 0.4, 0), Vector3.UP, Color(1.0, 0.28, 0.05), 32 if is_final else 24, 0.5)
						if is_final:
							combat_manager.spawn_shockwave_ring(global_position, 15.0, 12.5 * proj_scale, dmg * 0.72, Color(1.0, 0.22, 0.08))
					if combat_audio:
						combat_audio.play_3d("mortar_explode", global_position, 0.12, 0.5)
				else:
					var origin := global_position + Vector3(0, 2.3 if is_final else 1.9, 0) + dir * 0.9
					var aim := ((player.global_position + Vector3(0, 1.1, 0)) - origin).normalized()
					var spread_angles := [-0.16, 0.0, 0.16]
					if is_final and hp < max_hp * 0.35:
						spread_angles = [-0.36, -0.24, -0.12, 0.0, 0.12, 0.24, 0.36]
						if combat_manager:
							combat_manager.spawn_shockwave_ring(global_position, 16.0, 13.0 * proj_scale, dmg * 0.65, Color(1.0, 0.18, 0.08))
					elif hp < max_hp * (0.65 if is_final else 0.50):
						spread_angles = [-0.24, -0.12, 0.0, 0.12, 0.24]
					var p_col: Color = Color(_cfg.get("proj_col", Color(1.0, 0.32, 0.06)))
					var p_spd: float = float(_cfg.get("proj_spd", 18.0)) * proj_scale
					for ang in spread_angles:
						var v := aim.rotated(Vector3.UP, ang) * p_spd
						if combat_manager:
							combat_manager.spawn_projectile(origin, v, dmg * 0.65, false, p_col, 0.0, 2.4, false, 0.22)
					if combat_audio:
						combat_audio.play_3d("mortar_launch", origin, 0.10, 0.5)
				return

	# Ashen Acolyte priority-target support AI: heal & buff injured nearby allies
	if archetype == Archetype.ASHEN_ACOLYTE and encounter_manager and encounter_manager.has_method("get_living_enemies"):
		var best_ally: EnemyBase = null
		var best_ratio := 0.96
		for other in encounter_manager.get_living_enemies():
			if other == self or other.archetype == Archetype.ASHEN_ACOLYTE:
				continue
			if global_position.distance_to(other.global_position) <= 13.5:
				var r: float = float(other.hp) / maxf(1.0, float(other.max_hp))
				if r < best_ratio or (best_ally == null and other._buff_timer <= 0.0 and global_position.distance_to(other.global_position) <= 10.5):
					best_ratio = r
					best_ally = other
		if best_ally != null:
			best_ally.receive_acolyte_heal(20.0)
			if combat_manager:
				combat_manager._spawn_lightning_arc(global_position + Vector3(0, 1.45, 0), best_ally.global_position + Vector3(0, 1.15, 0), Color(1.0, 0.20, 0.28))
			if combat_audio:
				combat_audio.play_3d("astral_cast", global_position, 0.10, -2.5)
			return

	if bool(_cfg.ranged):
		var origin := global_position + Vector3(0, float(_cfg.height) * 0.70, 0) + dir * 0.6
		var aim := ((player.global_position + Vector3(0, 1.15, 0)) - origin).normalized()
		if combat_manager:
			combat_manager.spawn_projectile(
				origin, aim * float(_cfg.proj_spd) * proj_scale, dmg, false,
				Color(_cfg.proj_col), 0.0, 0.0, bool(_cfg.proj_bolt), 0.14
			)
		if combat_audio:
			combat_audio.play_3d("crossbow_twang" if bool(_cfg.proj_bolt) else "mortar_launch", origin, 0.12, -2.0)
	else:
		# Melee strike / lunge
		velocity += dir * (8.5 if archetype == Archetype.CRYPT_HOUND else 4.5)
		if dist <= float(_cfg.range) + 0.85 and player:
			player.take_damage(dmg, dir)
		if archetype == Archetype.STONE_BRUTE and combat_manager:
			combat_manager.spawn_spark_burst(global_position + dir * 1.2 + Vector3(0, 0.2, 0), Vector3.UP, Color(1.0, 0.45, 0.10), 16, 0.35)


func _has_line_of_sight() -> bool:
	if player == null:
		return false
	var space := get_world_3d().direct_space_state
	var a := global_position + Vector3(0, float(_cfg.height) * 0.65, 0)
	var b := player.global_position + Vector3(0, 1.25, 0)
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	var hit := space.intersect_ray(q)
	return hit.is_empty()


func _apply_separation(wish: Vector3) -> Vector3:
	if encounter_manager == null or not encounter_manager.has_method("get_living_enemies"):
		return wish
	var sep := Vector3.ZERO
	var my_r: float = float(_cfg.radius)
	for other in encounter_manager.get_living_enemies():
		if other == self:
			continue
		var diff: Vector3 = global_position - other.global_position
		diff.y = 0.0
		var d := diff.length()
		var min_d := my_r + 0.85
		if d > 0.001 and d < min_d:
			sep += (diff / d) * ((min_d - d) / min_d) * 1.6
	return wish + sep


func _animate_articulated_leg(leg: Node3D, knee: Node3D, foot: Node3D, phase: float, is_left: bool, delta: float) -> void:
	var s := sin(phase)
	var c := cos(phase)

	# Biomechanical running cycle: strong forward thigh drive, knee tuck on recovery swing, flat foot plant
	var hip_run := (s * 0.78 if s >= 0.0 else s * 0.62) + 0.08
	var swing_bend := maxf(0.0, c) * 0.92 + maxf(0.0, -s) * 0.28 + 0.12
	var knee_run := -clampf(swing_bend, 0.10, 1.12)
	var stance_w := clampf(-c, 0.0, 1.0)
	var foot_swing := 0.18 if s >= -0.2 else -0.26
	var foot_stance := clampf(-(hip_run + knee_run), -0.38, 0.42)
	var foot_run := lerpf(foot_swing, foot_stance, stance_w)

	# Grounded archery stance when stopped / drawing / firing
	var is_aiming := (state == State.TELEGRAPH or state == State.ATTACK)
	var hip_idle: float
	var knee_idle: float
	if is_left:
		hip_idle = 0.24 if is_aiming else 0.08
		knee_idle = -0.24 if is_aiming else -0.10
	else:
		hip_idle = -0.24 if is_aiming else -0.06
		knee_idle = -0.22 if is_aiming else -0.10
	var foot_idle := clampf(-(hip_idle + knee_idle), -0.35, 0.35)

	var hip_t := lerpf(hip_idle, hip_run, _run_blend)
	var knee_t := lerpf(knee_idle, knee_run, _run_blend)
	var foot_t := lerpf(foot_idle, foot_run, _run_blend)

	var rate := clampf(delta * 15.0, 0.0, 1.0)
	leg.rotation.x = lerpf(leg.rotation.x, hip_t, rate)
	knee.rotation.x = lerpf(knee.rotation.x, knee_t, rate)
	if foot != null:
		foot.rotation.x = lerpf(foot.rotation.x, foot_t, rate)


func _animate_limbs(delta: float, h_speed: float, aim_yaw_diff: float = 0.0) -> void:
	var max_spd := maxf(1.5, float(_cfg.speed))
	var target_blend := clampf(h_speed / max_spd, 0.0, 1.0) if h_speed > 0.15 else 0.0
	_run_blend = lerpf(_run_blend, target_blend, clampf(delta * 10.0, 0.0, 1.0))

	var stride_rate := 2.40 if archetype == Archetype.CRYPT_HOUND else (2.25 if archetype == Archetype.BONE_ARCHER else 1.95)
	_stride_phase += h_speed * delta * stride_rate
	var stride := sin(_stride_phase) * clampf(h_speed * 0.16, 0.0, 0.78)

	# Articulated 3-joint legs (Bone Archer) vs 1-joint fallback legs
	if _limbs.has("LegL") and _limbs.has("LegR") and _limbs.has("KneeL") and _limbs.has("KneeR"):
		_animate_articulated_leg(_limbs["LegL"], _limbs["KneeL"], _limbs.get("FootL", null), _stride_phase, true, delta)
		_animate_articulated_leg(_limbs["LegR"], _limbs["KneeR"], _limbs.get("FootR", null), _stride_phase + PI, false, delta)
	else:
		if _limbs.has("LegL"):
			_limbs["LegL"].rotation.x = lerpf(_limbs["LegL"].rotation.x, stride, clampf(delta * 12.0, 0.0, 1.0))
		if _limbs.has("LegR"):
			_limbs["LegR"].rotation.x = lerpf(_limbs["LegR"].rotation.x, -stride, clampf(delta * 12.0, 0.0, 1.0))

	# Full-body vertical stride bob & lateral weight shift for grounded enemies
	if _model_root != null and not bool(_cfg.flying):
		var bob_amp := 0.068 if archetype == Archetype.BONE_ARCHER else 0.035
		var bob_y := (absf(sin(_stride_phase)) - 0.35) * bob_amp * _run_blend
		if archetype == Archetype.BONE_ARCHER and (state == State.TELEGRAPH or state == State.ATTACK):
			bob_y -= 0.042
		var sway_x := cos(_stride_phase) * 0.030 * _run_blend if archetype == Archetype.BONE_ARCHER else 0.0
		_model_root.position.y = lerpf(_model_root.position.y, bob_y, clampf(delta * 14.0, 0.0, 1.0))
		_model_root.position.x = lerpf(_model_root.position.x, sway_x, clampf(delta * 12.0, 0.0, 1.0))

	var torso_yaw_applied := 0.0
	if archetype == Archetype.BONE_ARCHER:
		# Archer-specific bow-ready running pose, side-angled draw stance, and follow-through
		var arm_l_x := -0.20 + sin(_stride_phase) * 0.13 * _run_blend
		var arm_l_y := -0.16
		var arm_r_x := -0.26 - sin(_stride_phase) * 0.18 * _run_blend
		var arm_r_y := -0.08
		if state == State.TELEGRAPH:
			var draw_t := clampf(1.0 - _state_timer / maxf(0.05, _telegraph_total), 0.0, 1.0)
			arm_l_x = 0.06
			arm_l_y = -0.28
			arm_r_x = 0.08
			arm_r_y = lerpf(-0.10, -0.82, draw_t)
		elif state == State.ATTACK:
			arm_l_x = 0.20
			arm_l_y = -0.20
			arm_r_x = -0.04
			arm_r_y = -1.05
		elif state == State.STAGGER:
			arm_l_x = -0.35
			arm_l_y = 0.15
			arm_r_x = -0.45
			arm_r_y = -0.25

		var arate := clampf(delta * 14.0, 0.0, 1.0)
		if _limbs.has("ArmL"):
			_limbs["ArmL"].rotation.x = lerpf(_limbs["ArmL"].rotation.x, arm_l_x, arate)
			_limbs["ArmL"].rotation.y = lerpf(_limbs["ArmL"].rotation.y, arm_l_y, arate)
		if _limbs.has("ArmR"):
			_limbs["ArmR"].rotation.x = lerpf(_limbs["ArmR"].rotation.x, arm_r_x, arate)
			_limbs["ArmR"].rotation.y = lerpf(_limbs["ArmR"].rotation.y, arm_r_y, arate)

		if _limbs.has("Torso"):
			var breathe := sin(_anim_t * 2.4) * 0.032
			var tilt := -0.22 if state == State.STAGGER else (0.10 if state == State.ATTACK else (0.05 if state == State.TELEGRAPH else (0.20 * _run_blend + breathe)))
			var tyaw := 0.34 if state == State.TELEGRAPH else (0.22 if state == State.ATTACK else clampf(aim_yaw_diff * 0.58, -0.62, 0.62) - sin(_stride_phase) * 0.14 * _run_blend)
			var troll := sin(_stride_phase) * 0.055 * _run_blend
			var trate := clampf(delta * 11.0, 0.0, 1.0)
			_limbs["Torso"].rotation.x = lerpf(_limbs["Torso"].rotation.x, tilt, trate)
			_limbs["Torso"].rotation.y = lerpf(_limbs["Torso"].rotation.y, tyaw, trate)
			_limbs["Torso"].rotation.z = lerpf(_limbs["Torso"].rotation.z, troll, trate)
			torso_yaw_applied = _limbs["Torso"].rotation.y
	else:
		var arm_r_target := -stride * 0.7
		var arm_l_target := stride * 0.7
		if state == State.TELEGRAPH:
			arm_r_target = -1.55
			arm_l_target = -1.15 if archetype == Archetype.STONE_BRUTE else -0.45
		elif state == State.ATTACK:
			arm_r_target = 0.95
			arm_l_target = 0.75 if archetype == Archetype.STONE_BRUTE else 0.2
		elif state == State.STAGGER:
			arm_r_target = -0.6

		if _limbs.has("ArmR"):
			_limbs["ArmR"].rotation.x = lerpf(_limbs["ArmR"].rotation.x, arm_r_target, clampf(delta * 14.0, 0.0, 1.0))
		if _limbs.has("ArmL"):
			_limbs["ArmL"].rotation.x = lerpf(_limbs["ArmL"].rotation.x, arm_l_target, clampf(delta * 14.0, 0.0, 1.0))

		if _limbs.has("Torso"):
			var breathe := sin(_anim_t * 2.4) * 0.035
			var tilt := -0.24 if state == State.STAGGER else (0.14 if state == State.ATTACK else (0.10 * _run_blend + breathe))
			_limbs["Torso"].rotation.x = lerpf(_limbs["Torso"].rotation.x, tilt, clampf(delta * 10.0, 0.0, 1.0))

	if _limbs.has("WingL") and _limbs.has("WingR"):
		var flap := sin(_anim_t * 9.2) * 0.45
		_limbs["WingL"].rotation.y = flap
		_limbs["WingR"].rotation.y = -flap

	if _limbs.has("Head") and player != null and state != State.DORMANT:
		var head_node: Node3D = _limbs["Head"]
		var dy := clampf((player.global_position.y + 1.3 - (global_position.y + float(_cfg.height) * 0.8)) * 0.12, -0.35, 0.35)
		head_node.rotation.x = lerpf(head_node.rotation.x, dy, clampf(delta * 8.0, 0.0, 1.0))
		if archetype == Archetype.BONE_ARCHER:
			var hyaw := clampf(aim_yaw_diff - torso_yaw_applied, -0.55, 0.55)
			head_node.rotation.y = lerpf(head_node.rotation.y, hyaw, clampf(delta * 10.0, 0.0, 1.0))
