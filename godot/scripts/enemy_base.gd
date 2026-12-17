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
		"model": "res://models/skeleton-animated/source/Skeleton animated.fbx",
		"hp": 95.0, "speed": 4.4, "damage": 17.0, "range": 2.35, "preferred": 1.8,
		"telegraph": 0.42, "cooldown": 1.1, "radius": 0.48, "height": 1.85,
		"ranged": false, "flying": false, "sound": "skel_rattle", "gib_col": Color(0.76, 0.72, 0.62),
	},
	Archetype.BONE_ARCHER: {
		"name": "Bone Archer",
		"model": "res://models/skeleton-animated/source/Skeleton animated.fbx",
		"hp": 78.0, "speed": 4.2, "damage": 16.0, "range": 19.0, "preferred": 11.0,
		"telegraph": 0.55, "cooldown": 1.85, "radius": 0.45, "height": 1.85,
		"ranged": true, "flying": false, "sound": "skel_rattle", "gib_col": Color(0.72, 0.70, 0.60),
		"proj_col": Color(0.25, 1.0, 0.48), "proj_spd": 22.0, "proj_bolt": true,
	},
	Archetype.STONE_BRUTE: {
		"name": "Stone Brute",
		"model": "res://assets/models/enemies/stone_brute.glb",
		"hp": 260.0, "speed": 3.1, "damage": 30.0, "range": 3.0, "preferred": 2.2,
		"telegraph": 0.62, "cooldown": 1.75, "radius": 0.78, "height": 2.25,
		"ranged": false, "flying": false, "sound": "brute_roar", "gib_col": Color(0.36, 0.34, 0.32),
	},
	Archetype.CRYPT_HOUND: {
		"name": "Crypt Hound",
		"model": "res://assets/models/enemies/crypt_hound.glb",
		"hp": 135.0, "speed": 6.6, "damage": 14.0, "range": 2.25, "preferred": 1.6,
		"telegraph": 0.28, "cooldown": 0.95, "radius": 0.48, "height": 1.05,
		"ranged": false, "flying": false, "sound": "hound_snarl", "gib_col": Color(0.45, 0.12, 0.10),
	},
	Archetype.FLOATING_IMP: {
		"name": "Floating Imp",
		"model": "res://assets/models/enemies/floating_imp.glb",
		"hp": 105.0, "speed": 4.2, "damage": 18.0, "range": 21.0, "preferred": 10.5,
		"telegraph": 0.52, "cooldown": 1.95, "radius": 0.50, "height": 1.95,
		"ranged": true, "flying": true, "sound": "imp_screech", "gib_col": Color(0.55, 0.14, 0.12),
		"proj_col": Color(1.0, 0.45, 0.08), "proj_spd": 16.5, "proj_bolt": false,
	},
	Archetype.PIT_FIEND: {
		"name": "Pit Fiend, Lord of Ash",
		"model": "res://assets/models/enemies/pit_fiend.glb",
		"hp": 780.0, "speed": 4.0, "damage": 34.0, "range": 22.0, "preferred": 4.5,
		"telegraph": 0.58, "cooldown": 1.45, "radius": 0.95, "height": 2.95,
		"ranged": true, "flying": false, "sound": "boss_roar", "gib_col": Color(0.42, 0.08, 0.06),
		"proj_col": Color(1.0, 0.28, 0.04), "proj_spd": 18.0, "proj_bolt": false,
	},
	Archetype.ASHEN_OVERLORD: {
		"name": "Malakor, the Ashen Overlord",
		"model": "res://assets/models/enemies/ashen_overlord.glb",
		"hp": 1550.0, "speed": 4.4, "damage": 40.0, "range": 26.0, "preferred": 5.5,
		"telegraph": 0.54, "cooldown": 1.25, "radius": 1.15, "height": 3.55,
		"ranged": true, "flying": false, "sound": "boss_roar", "gib_col": Color(0.32, 0.04, 0.06),
		"proj_col": Color(1.0, 0.18, 0.04), "proj_spd": 20.5, "proj_bolt": false,
	},
	Archetype.ASHEN_ACOLYTE: {
		"name": "Ashen Acolyte",
		"model": "res://assets/models/enemies/ashen_acolyte.glb",
		"hp": 92.0, "speed": 3.6, "damage": 15.0, "range": 17.5, "preferred": 12.5,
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
var resurrected: bool = false
var _resurrecting: bool = false
var _wrath_light: OmniLight3D = null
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
var is_ophanim: bool = false
var _ophanim_ap: AnimationPlayer = null
var _ophanim_iris: Node3D = null
var _ophanim_aura: OmniLight3D = null

# Bip01 FBX Skeletal Rig state (Skeleton Warrior Option B)
var _bip_skel: Skeleton3D = null
var _bip_ap: AnimationPlayer = null
var _bip_bones: Dictionary = {}
var _bip_rest_global_inv: Dictionary = {}
var _bip_rest_local_q: Dictionary = {}
var _bip_cur_eulers: Dictionary = {}
var _bip_base_y: float = 0.46
var _bip_bow_node: Node3D = null
var _bip_arrow_node: Node3D = null

# Quadruped Skinned Rig state (Ember Hellhound / Crypt Hound)
var _quad_skel: Skeleton3D = null
var _quad_bones: Dictionary = {}
var _quad_cur_eulers: Dictionary = {}

# Biped Skinned Demon Rig state (Black Demon / Stone Brute / Krovath / Malakor)
var _demon_skel: Skeleton3D = null
var _demon_bones: Dictionary = {}
var _demon_cur_eulers: Dictionary = {}

# Flying Skinned Imp Rig state (Fat Imp / Floating Imp)
var _imp_skel: Skeleton3D = null
var _imp_bones: Dictionary = {}
var _imp_cur_eulers: Dictionary = {}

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
var _freeze_timer: float = 0.0
var _cripple_timer: float = 0.0
var _death_vel: Vector3 = Vector3.ZERO
var _death_floor_y: float = 0.0
var _death_tumble: float = 0.0
var _buff_timer: float = 0.0
var _summon_cd: float = 6.0
var _teleport_cd: float = 5.5
var _charge_cd: float = 4.5
var _brute_charging: bool = false
var _brute_charge_t: float = 0.0
var _brute_charge_dir: Vector3 = Vector3.ZERO
var _phase2_triggered: bool = false
var _archer_glint_done: bool = false
var _wake_hesitate: float = 0.0
var _nav_agent: NavigationAgent3D = null
var _nav_refresh_t: float = 0.0

const DEAGGRO_LOST_LOS_SEC := 7.5
const SEARCH_PAUSE_SEC := 2.2
const SEARCH_ARRIVE_DIST := 1.35

var has_deaggroed: bool = false
var _last_known_pos: Vector3 = Vector3.ZERO
var _has_last_known_pos: bool = false
var _lost_los_timer: float = 0.0
var _search_pause_timer: float = 0.0
var _search_base_yaw: float = 0.0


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
	is_ophanim = (is_boss and boss_role == "archon")
	if is_ophanim and (p_boss_name.is_empty() or p_boss_name == "The Bone Archon"):
		display_name = "Ophanim, the All-Seeing"
	else:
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
	if is_ophanim:
		cap.radius = 1.45
		cap.height = 3.9
		col.shape = cap
		col.position = Vector3(0.0, 2.35, 0.0)
	else:
		cap.radius = float(_cfg.radius)
		cap.height = float(_cfg.height)
		col.shape = cap
		col.position = Vector3(0.0, float(_cfg.height) * 0.5, 0.0)
	add_child(col)

	var model_path := "res://assets/models/enemies/ophanim_angel.glb" if (is_ophanim and ResourceLoader.exists("res://assets/models/enemies/ophanim_angel.glb")) else String(_cfg.model)
	var scene := load(model_path) as PackedScene
	if scene:
		if is_ophanim and model_path.ends_with("ophanim_angel.glb"):
			_model_root = Node3D.new()
			_model_root.name = "OphanimRoot"
			add_child(_model_root)
			var oph := scene.instantiate() as Node3D
			# Scale ~0.27 -> towering ~3.7m x 4.3m angelic wheel hovering above the sanctum floor;
			# rotate +PI/2 so the central eye/iris (native +X) stares directly along -Z at the player!
			oph.position = Vector3(0.0, 2.35, 0.0)
			oph.rotation.y = PI * 0.5
			oph.scale = Vector3.ONE * 0.27
			_model_root.add_child(oph)
			_ophanim_iris = oph.find_child("Object_55", true, false) as Node3D
			_ophanim_ap = _find_node_by_class(oph, "AnimationPlayer") as AnimationPlayer
			if _ophanim_ap != null and _ophanim_ap.get_animation_list().size() > 0:
				var aname: String = _ophanim_ap.get_animation_list()[0]
				var anim: Animation = _ophanim_ap.get_animation(aname)
				if anim != null:
					anim.loop_mode = Animation.LOOP_LINEAR
				_ophanim_ap.play(aname)
				_ophanim_ap.speed_scale = 1.15
			_ophanim_aura = OmniLight3D.new()
			_ophanim_aura.position = Vector3(0.0, 2.35, 0.0)
			_ophanim_aura.light_color = Color(1.0, 0.80, 0.36)
			_ophanim_aura.light_energy = 4.6
			_ophanim_aura.omni_range = 14.5
			_ophanim_aura.shadow_enabled = false
			_model_root.add_child(_ophanim_aura)
		else:
			_model_root = scene.instantiate() as Node3D
			add_child(_model_root)
			var skel_node := _find_node_by_class(_model_root, "Skeleton3D") as Skeleton3D
			if skel_node != null and skel_node.find_bone("Bip01_Pelvis") >= 0:
				_setup_bip01_skeleton(skel_node)
			elif skel_node != null and skel_node.find_bone("FrontLegL") >= 0:
				_setup_quad_skeleton(skel_node)
			elif skel_node != null and skel_node.find_bone("DemonPelvis") >= 0:
				_setup_demon_skeleton(skel_node)
			elif skel_node != null and skel_node.find_bone("ImpTorso") >= 0:
				_setup_imp_skeleton(skel_node)
			else:
				for lname in ["Torso", "Head", "Jaw", "ArmL", "ArmR", "ForearmL", "ForearmR", "LegL", "LegR", "KneeL", "KneeR", "FootL", "FootR", "WingL", "WingR", "Tail"]:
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

	if not bool(_cfg.flying):
		_nav_agent = NavigationAgent3D.new()
		_nav_agent.path_desired_distance = 0.65
		_nav_agent.target_desired_distance = 0.90
		_nav_agent.path_max_distance = 2.0
		add_child(_nav_agent)


func wake_up(delay_sec: float = 0.0) -> void:
	if state == State.DORMANT:
		state = State.CHASE
		_lost_los_timer = 0.0
		_search_pause_timer = 0.0
		_nav_refresh_t = 0.0
		if player != null:
			_last_known_pos = player.global_position
			_has_last_known_pos = true
		if not is_boss:
			_wake_hesitate = maxf(0.0, delay_sec)
			_attack_cd = maxf(_attack_cd, delay_sec + randf_range(0.45, 0.90))
		if combat_audio:
			combat_audio.play_3d(String(_cfg.sound), global_position, 0.12, 0.5 if is_boss else -3.0)
		if is_boss:
			emit_signal("boss_hp_changed", hp, max_hp, display_name)
			if combat_audio:
				combat_audio.play_2d("boss_braam", 0.04, -3.5)
			if player:
				player.add_screen_shake(0.36)
			if combat_manager:
				combat_manager.spawn_spark_burst(global_position + Vector3(0, 1.8, 0), Vector3.UP, Color(_cfg.get("proj_col", Color(1.0, 0.38, 0.10))), 28, 0.55)
			if encounter_manager and encounter_manager.has_signal("banner_requested"):
				var wake_msg := "%s AWAKENS! — STRIKE THE IRIS!" % display_name.to_upper() if is_ophanim else "%s AWAKENS!" % display_name.to_upper()
				encounter_manager.emit_signal("banner_requested", wake_msg, 3.6 if is_ophanim else 3.0)


func trigger_ambush_rise(corpse_rot_y: float, target_pos: Vector3) -> void:
	# Dramatic scramble-up from a feigning-dead floor pose with a fair reaction telegraph
	state = State.STAGGER
	_state_timer = 0.56
	_attack_cd = 0.72
	_lost_los_timer = 0.0
	_search_pause_timer = 0.0
	_nav_refresh_t = 0.0
	_last_known_pos = target_pos
	_has_last_known_pos = true
	var to_t := target_pos - global_position
	to_t.y = 0.0
	if to_t.length_squared() > 0.01:
		rotation.y = atan2(-to_t.x, -to_t.z)
	else:
		rotation.y = corpse_rot_y
	if _model_root != null:
		var stand_y := _bip_base_y if _bip_skel != null else 0.0
		_model_root.rotation.x = -PI * 0.48
		_model_root.position.y = 0.16
		var tw := create_tween()
		tw.tween_property(_model_root, "rotation:x", 0.0, 0.50).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(_model_root, "position:y", stand_y, 0.46).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if _tele_light != null:
		_tele_light.light_color = Color(1.0, 0.22, 0.12)
		_tele_light.light_energy = 4.2
		var ltw := create_tween()
		ltw.tween_property(_tele_light, "light_energy", 0.0, 0.65)
	if combat_audio:
		combat_audio.play_3d("skel_rattle", global_position, 0.15, 0.5)
	if combat_manager:
		combat_manager.spawn_spark_burst(global_position + Vector3(0.0, 0.35, 0.0), Vector3.UP, Color(0.76, 0.72, 0.60), 14, 0.38)


func _can_deaggro() -> bool:
	if is_boss:
		return false
	if encounter_manager != null and bool(encounter_manager.get("crucible_active")):
		return false
	return true


func refresh_alert_pos(pos: Vector3) -> void:
	_last_known_pos = pos
	_has_last_known_pos = true
	_lost_los_timer = 0.0
	_search_pause_timer = 0.0
	_nav_refresh_t = 0.0


func _deaggro_to_dormant() -> void:
	state = State.DORMANT
	has_deaggroed = true
	velocity = Vector3.ZERO
	_lost_los_timer = 0.0
	_search_pause_timer = 0.0
	_has_last_known_pos = false
	_brute_charging = false
	guard_active = false
	if _tele_light:
		_tele_light.light_energy = 0.0
	if dungeon != null:
		var cur_sid := dungeon.get_sector_id_at(global_position)
		if cur_sid >= 0:
			sector_id = cur_sid


func get_limb_names() -> Array:
	if _bip_skel != null:
		return _bip_bones.keys()
	if _quad_skel != null:
		return _quad_bones.keys()
	if _demon_skel != null:
		return _demon_bones.keys()
	if _imp_skel != null:
		return _imp_bones.keys()
	return _limbs.keys()


func _find_node_by_class(node: Node, cls_name: String) -> Node:
	if node.get_class() == cls_name:
		return node
	for c in node.get_children():
		var found := _find_node_by_class(c, cls_name)
		if found != null:
			return found
	return null


static func _get_bip01_tex_set() -> Dictionary:
	const KEY := "__bip01_skeleton_2k"
	if _tex_cache.has(KEY):
		return _tex_cache[KEY]
	var base := "res://models/skeleton-animated/textures/"
	var d := {
		"albedo": load(base + "Skeleton_Body_BaseColor.png") as Texture2D,
		"normal": load(base + "Skeleton_Body_Normal.png") as Texture2D,
		"roughness": load(base + "Skeleton_Body_Roughness.png") as Texture2D,
		"ao": load(base + "Skeleton_Body_AO.png") as Texture2D,
	}
	_tex_cache[KEY] = d
	return d


func _setup_bip01_skeleton(skel: Skeleton3D) -> void:
	_bip_skel = skel
	# Bip01 FBX faces +Z; rotate PI around Y so it faces -Z (Godot enemy forward)
	_model_root.rotation.y = PI

	_bip_ap = _find_node_by_class(_model_root, "AnimationPlayer") as AnimationPlayer
	if _bip_ap != null:
		_bip_ap.stop()

	var names := [
		"Bip01_Pelvis", "Bip01_Spine", "Bip01_Spine1", "Bip01_Spine2", "Bip01_Spine4",
		"Bip01_Neck1", "Bip01_Head1",
		"Bip01_L_UpperArm", "Bip01_L_Forearm", "Bip01_L_Hand",
		"Bip01_R_UpperArm", "Bip01_R_Forearm", "Bip01_R_Hand",
		"Bip01_L_Thigh", "Bip01_L_Calf", "Bip01_L_Foot",
		"Bip01_R_Thigh", "Bip01_R_Calf", "Bip01_R_Foot",
	]
	for bn in names:
		var idx := _bip_skel.find_bone(bn)
		if idx >= 0:
			_bip_bones[bn] = idx
			_bip_rest_global_inv[bn] = _bip_skel.get_bone_global_rest(idx).basis.orthonormalized().inverse()
			_bip_rest_local_q[bn] = _bip_skel.get_bone_rest(idx).basis.orthonormalized().get_rotation_quaternion()
			_bip_cur_eulers[bn] = Vector3.ZERO

	# Ground feet cleanly on y = 0 using Bip01 rest pose scale (0.0254 in->m)
	var fl := _bip_skel.find_bone("Bip01_L_Foot")
	var fr := _bip_skel.find_bone("Bip01_R_Foot")
	if fl >= 0 and fr >= 0:
		var bip_node := _bip_skel.get_parent() as Node3D
		var bip_xf := bip_node.transform if bip_node != null else Transform3D.IDENTITY
		var ly := (bip_xf * _bip_skel.get_bone_global_rest(fl).origin).y
		var ry := (bip_xf * _bip_skel.get_bone_global_rest(fr).origin).y
		_bip_base_y = -(minf(ly, ry) - 0.085)
	_model_root.position.y = _bip_base_y

	# Apply 2K UV PBR material to the anatomical skeleton mesh (distinct tint for Archer vs Warrior)
	if _enemy_shader == null:
		_enemy_shader = load("res://assets/shaders/enemy_pbr.gdshader") as Shader
	var ts := _get_bip01_tex_set()
	var bone_sm := ShaderMaterial.new()
	bone_sm.shader = _enemy_shader
	bone_sm.set_shader_parameter("use_uv_maps", true)
	bone_sm.set_shader_parameter("albedo_tex", ts.albedo)
	bone_sm.set_shader_parameter("normal_tex", ts.normal)
	bone_sm.set_shader_parameter("roughness_tex", ts.roughness)
	bone_sm.set_shader_parameter("ao_tex", ts.ao)
	if archetype == Archetype.BONE_ARCHER:
		bone_sm.set_shader_parameter("tint", Color(0.76, 0.75, 0.68))
		bone_sm.set_shader_parameter("rim_color", Color(0.24, 0.36, 0.30))
	else:
		bone_sm.set_shader_parameter("tint", Color(0.92, 0.88, 0.82))
		bone_sm.set_shader_parameter("rim_color", Color(0.32, 0.30, 0.28))
	bone_sm.set_shader_parameter("normal_strength", 1.45)
	bone_sm.set_shader_parameter("metallic_val", 0.0)
	bone_sm.set_shader_parameter("roughness_scale", 1.05)
	bone_sm.set_shader_parameter("rim_strength", 0.06)
	bone_sm.set_shader_parameter("mottle_strength", 0.25)
	_pbr_mats.append(bone_sm)
	_apply_mat_to_meshes(_model_root, bone_sm)

	# Attach archetype-specific wargear via BoneAttachment3D
	if archetype == Archetype.BONE_ARCHER:
		_attach_bip01_archer_gear()
	else:
		_attach_bip01_gear()


func _apply_mat_to_meshes(node: Node, sm: ShaderMaterial) -> void:
	if node is MeshInstance3D:
		node.material_override = sm
	for c in node.get_children():
		_apply_mat_to_meshes(c, sm)


func _attach_bip01_gear() -> void:
	var steel_mat := _make_pbr_mat("tarnished_iron", Color(0.86, 0.85, 0.84), 3.2, 1.35, 0.92, 0.68, Color(0.45, 0.46, 0.50))
	steel_mat.set_shader_parameter("rim_strength", 0.10)
	var iron_mat := _make_pbr_mat("tarnished_iron", Color(0.46, 0.40, 0.36), 3.0, 1.60, 0.82, 1.05, Color(0.32, 0.28, 0.24))
	iron_mat.set_shader_parameter("rim_strength", 0.08)
	var wood_mat := _make_pbr_mat("aged_bone", Color(0.36, 0.24, 0.14), 3.4, 1.65, 0.0, 1.15, Color(0.22, 0.16, 0.10))
	wood_mat.set_shader_parameter("rim_strength", 0.06)

	if _bip_skel.find_bone("Bip01_R_Hand") >= 0:
		var ba_r := BoneAttachment3D.new()
		ba_r.bone_name = "Bip01_R_Hand"
		_bip_skel.add_child(ba_r)
		var sword := Node3D.new()
		sword.position = Vector3(3.1, 0.3, 0.0)
		sword.rotation_degrees = Vector3(-82.0, 0.0, 0.0)
		sword.scale = Vector3(39.37, 39.37, 39.37)
		ba_r.add_child(sword)

		var sword_path := "res://assets/models/weapons/skeleton_rusty_sword.glb"
		if ResourceLoader.exists(sword_path):
			var sw_scene := load(sword_path) as PackedScene
			if sw_scene:
				var sw_inst := sw_scene.instantiate() as Node3D
				# Flip 180 deg around Z so handle/crossguard sits in hand (-Y) and blade tip extends +Y
				sw_inst.rotation_degrees = Vector3(0.0, 0.0, 180.0)
				sw_inst.scale = Vector3.ONE * 1.18
				sw_inst.position = Vector3(0.0, 0.40, 0.0)
				sword.add_child(sw_inst)

	if _bip_skel.find_bone("Bip01_L_Forearm") >= 0:
		var ba_l := BoneAttachment3D.new()
		ba_l.bone_name = "Bip01_L_Forearm"
		_bip_skel.add_child(ba_l)
		var sh := Node3D.new()
		sh.position = Vector3(7.4, 0.0, 2.5)
		sh.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		sh.scale = Vector3(39.37, 39.37, 39.37)
		ba_l.add_child(sh)

		var shield_path := "res://assets/models/weapons/skeleton_viking_shield.glb"
		if ResourceLoader.exists(shield_path):
			var sh_scene := load(shield_path) as PackedScene
			if sh_scene:
				var sh_inst := sh_scene.instantiate() as Node3D
				# Rotate -90 deg X so front boss (+Z) faces outward (+Y) away from forearm; 2.0m * 0.31 = 0.62m diameter
				sh_inst.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
				sh_inst.scale = Vector3.ONE * 0.31
				sh_inst.position = Vector3(0.0, 0.02, 0.0)
				sh.add_child(sh_inst)


func _attach_bip01_archer_gear() -> void:
	var wood_mat := _make_pbr_mat("aged_bone", Color(0.42, 0.28, 0.16), 3.4, 1.55, 0.0, 1.05, Color(0.24, 0.20, 0.14))
	wood_mat.set_shader_parameter("rim_strength", 0.06)
	var iron_mat := _make_pbr_mat("tarnished_iron", Color(0.46, 0.42, 0.38), 3.0, 1.55, 0.84, 0.98, Color(0.30, 0.32, 0.30))
	iron_mat.set_shader_parameter("rim_strength", 0.08)
	var cloak_mat := _make_pbr_mat("tattered_cloth", Color(0.36, 0.48, 0.42), 3.4, 1.50, 0.0, 1.15, Color(0.20, 0.30, 0.26))
	cloak_mat.set_shader_parameter("rim_strength", 0.05)

	# 1. Recurve Bone/Wood Bow in Bip01_L_Hand
	# In Bip01_L_Hand, +X = wrist->fingers, +Z = character forward, +Y = outward/up.
	if _bip_skel.find_bone("Bip01_L_Hand") >= 0:
		var ba_l := BoneAttachment3D.new()
		ba_l.bone_name = "Bip01_L_Hand"
		_bip_skel.add_child(ba_l)
		var bow := Node3D.new()
		bow.position = Vector3(3.0, -0.4, 0.6) # centered in left fist
		bow.rotation_degrees = Vector3(0.0, 0.0, -24.0)
		bow.scale = Vector3(39.37, 39.37, 39.37)
		ba_l.add_child(bow)
		_bip_bow_node = bow

		# Wrapped central riser grip
		var grip := MeshInstance3D.new()
		var gm := CylinderMesh.new()
		gm.top_radius = 0.017
		gm.bottom_radius = 0.017
		gm.height = 0.20
		grip.mesh = gm
		grip.material_override = iron_mat
		bow.add_child(grip)

		# Upper & lower recurve limbs (sweeping back toward archer along -Z)
		for sy in [-1.0, 1.0]:
			var limb1 := MeshInstance3D.new()
			var m1 := CylinderMesh.new()
			m1.top_radius = 0.013 if sy > 0.0 else 0.017
			m1.bottom_radius = 0.017 if sy > 0.0 else 0.013
			m1.height = 0.38
			limb1.mesh = m1
			limb1.position = Vector3(0.0, sy * 0.27, -0.05)
			limb1.rotation_degrees = Vector3(sy * -16.0, 0.0, 0.0)
			limb1.material_override = wood_mat
			bow.add_child(limb1)

			var limb2 := MeshInstance3D.new()
			var m2 := CylinderMesh.new()
			m2.top_radius = 0.007 if sy > 0.0 else 0.013
			m2.bottom_radius = 0.013 if sy > 0.0 else 0.007
			m2.height = 0.30
			limb2.mesh = m2
			limb2.position = Vector3(0.0, sy * 0.56, -0.15)
			limb2.rotation_degrees = Vector3(sy * -26.0, 0.0, 0.0)
			limb2.material_override = wood_mat
			bow.add_child(limb2)

		# Taut bowstring connecting upper & lower tips
		var bstr := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.003
		sm.bottom_radius = 0.003
		sm.height = 1.32
		bstr.mesh = sm
		bstr.position = Vector3(0.0, 0.0, -0.21)
		bstr.material_override = iron_mat
		bow.add_child(bstr)

	# 2. Necrotic Broadhead Arrow in Bip01_R_Hand (points forward along -Z of Bip01_R_Hand)
	if _bip_skel.find_bone("Bip01_R_Hand") >= 0:
		var ba_r := BoneAttachment3D.new()
		ba_r.bone_name = "Bip01_R_Hand"
		_bip_skel.add_child(ba_r)
		var arrow := Node3D.new()
		arrow.position = Vector3(3.1, 0.2, 0.0)
		arrow.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		arrow.scale = Vector3(39.37, 39.37, 39.37)
		ba_r.add_child(arrow)

		var shaft := MeshInstance3D.new()
		var shm := CylinderMesh.new()
		shm.top_radius = 0.006
		shm.bottom_radius = 0.006
		shm.height = 0.78
		shaft.mesh = shm
		shaft.position = Vector3(0.0, 0.34, 0.0)
		shaft.material_override = wood_mat
		arrow.add_child(shaft)

		var head := MeshInstance3D.new()
		var hm := PrismMesh.new()
		hm.size = Vector3(0.036, 0.085, 0.012)
		head.mesh = hm
		head.position = Vector3(0.0, 0.76, 0.0)
		var glow_mat := StandardMaterial3D.new()
		glow_mat.albedo_color = Color(0.28, 1.0, 0.50)
		glow_mat.emission_enabled = true
		glow_mat.emission = Color(0.25, 1.0, 0.48)
		glow_mat.emission_energy_multiplier = 2.6
		head.material_override = glow_mat
		arrow.add_child(head)
		_extra_meshes.append(head)
		_bip_arrow_node = arrow

	# 3. Leather Quiver + Tattered Ranger Mantle on Bip01_Spine2
	# In Bip01_Spine2, +X = up along spine, +Y = forward, +Z = left.
	if _bip_skel.find_bone("Bip01_Spine2") >= 0:
		var ba_s := BoneAttachment3D.new()
		ba_s.bone_name = "Bip01_Spine2"
		_bip_skel.add_child(ba_s)
		var back_gear := Node3D.new()
		back_gear.position = Vector3(4.0, -5.2, 0.0) # behind upper thoracic spine
		back_gear.scale = Vector3(39.37, 39.37, 39.37)
		ba_s.add_child(back_gear)

		# Diagonal quiver slung across back
		var quiv := Node3D.new()
		quiv.rotation_degrees = Vector3(0.0, 0.0, -68.0)
		back_gear.add_child(quiv)
		var qbody := MeshInstance3D.new()
		var qm := CylinderMesh.new()
		qm.top_radius = 0.055
		qm.bottom_radius = 0.042
		qm.height = 0.46
		qbody.mesh = qm
		qbody.material_override = wood_mat
		quiv.add_child(qbody)
		for fi in range(4):
			var fa := MeshInstance3D.new()
			var fm := CylinderMesh.new()
			fm.top_radius = 0.007
			fm.bottom_radius = 0.005
			fm.height = 0.14
			fa.mesh = fm
			var ang := fi * 1.57
			fa.position = Vector3(cos(ang) * 0.024, 0.27, sin(ang) * 0.024)
			fa.material_override = iron_mat
			quiv.add_child(fa)

		# Draped tattered cloak strips hanging behind spine
		for ci in [-1.0, 0.0, 1.0]:
			var strip := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.58 - absf(ci) * 0.08, 0.014, 0.14)
			strip.mesh = bm
			strip.position = Vector3(-0.22, -0.04, ci * 0.13)
			strip.rotation_degrees = Vector3(0.0, 0.0, 8.0)
			strip.material_override = cloak_mat
			back_gear.add_child(strip)


func _lerp_bip_bone(bone_name: String, target_euler: Vector3, rate: float) -> void:
	if not _bip_bones.has(bone_name):
		return
	var cur: Vector3 = _bip_cur_eulers[bone_name]
	cur = cur.lerp(target_euler, rate)
	_bip_cur_eulers[bone_name] = cur
	var idx: int = _bip_bones[bone_name]
	var inv_b: Basis = _bip_rest_global_inv[bone_name]
	var rest_q: Quaternion = _bip_rest_local_q[bone_name]
	var q_char := Quaternion.from_euler(cur)
	var axis := q_char.get_axis()
	var angle := q_char.get_angle()
	if absf(angle) < 0.0001 or axis.length_squared() < 0.0001:
		_bip_skel.set_bone_pose_rotation(idx, rest_q)
		return
	var local_axis := (inv_b * axis).normalized()
	_bip_skel.set_bone_pose_rotation(idx, rest_q * Quaternion(local_axis, angle))


static func _get_hellhound_tex_set() -> Dictionary:
	const KEY := "__ember_hellhound"
	if _tex_cache.has(KEY):
		return _tex_cache[KEY]
	var base := "res://models/ember-hellhound-dark-fantasy-demon-hound/textures/Zyklus10_Zeile3_"
	var d := {
		"albedo": load(base + "basecolor.jpeg") as Texture2D,
		"normal": load(base + "normal.jpeg") as Texture2D,
		"roughness": load(base + "roughness.jpeg") as Texture2D,
		"ao": load(base + "roughness.jpeg") as Texture2D,
	}
	_tex_cache[KEY] = d
	return d


func _setup_quad_skeleton(skel: Skeleton3D) -> void:
	_quad_skel = skel
	var names := [
		"Pelvis", "Spine", "Chest", "Neck", "Head",
		"FrontLegL", "FrontShinL", "FrontLegR", "FrontShinR",
		"BackLegL", "BackShinL", "BackLegR", "BackShinR",
		"Tail1", "Tail2",
	]
	for bn in names:
		var idx := _quad_skel.find_bone(bn)
		if idx >= 0:
			_quad_bones[bn] = idx
			_quad_cur_eulers[bn] = Vector3.ZERO

	if _enemy_shader == null:
		_enemy_shader = load("res://assets/shaders/enemy_pbr.gdshader") as Shader
	var ts := _get_hellhound_tex_set()
	var sm := ShaderMaterial.new()
	sm.shader = _enemy_shader
	sm.set_shader_parameter("use_uv_maps", true)
	sm.set_shader_parameter("albedo_tex", ts.albedo)
	sm.set_shader_parameter("normal_tex", ts.normal)
	sm.set_shader_parameter("roughness_tex", ts.roughness)
	sm.set_shader_parameter("ao_tex", ts.ao)
	sm.set_shader_parameter("tint", Color(1.08, 0.98, 0.92))
	sm.set_shader_parameter("normal_strength", 1.45)
	sm.set_shader_parameter("metallic_val", 0.12)
	sm.set_shader_parameter("roughness_scale", 0.94)
	sm.set_shader_parameter("rim_color", Color(0.95, 0.32, 0.08))
	sm.set_shader_parameter("rim_strength", 0.14)
	_pbr_mats.append(sm)
	_apply_mat_to_meshes(_model_root, sm)


func _lerp_quad_bone(bone_name: String, target_euler: Vector3, rate: float) -> void:
	if not _quad_bones.has(bone_name):
		return
	var cur: Vector3 = _quad_cur_eulers[bone_name]
	cur = cur.lerp(target_euler, rate)
	_quad_cur_eulers[bone_name] = cur
	_quad_skel.set_bone_pose_rotation(_quad_bones[bone_name], Quaternion.from_euler(cur))


func _animate_quad_limbs(delta: float, h_speed: float, aim_yaw_diff: float = 0.0) -> void:
	var max_spd := maxf(1.5, float(_cfg.speed))
	var target_blend := clampf(h_speed / max_spd, 0.0, 1.0) if h_speed > 0.15 else 0.0
	_run_blend = lerpf(_run_blend, target_blend, clampf(delta * 12.0, 0.0, 1.0))
	# Readable, powerful canine bounding cadence (~1.75 bounds/sec at full sprint)
	_stride_phase += h_speed * delta * 1.65

	# Fast response so high-amplitude leg swings aren't damped out by low-pass lag
	var rate := clampf(delta * 26.0, 0.0, 1.0)
	var ph := _stride_phase
	var s := sin(ph)
	var c := cos(ph)

	# Grounded body height (subtle stride rise, deep crouch on telegraph, forward pounce on attack)
	if _model_root != null:
		var hop_y := maxf(0.0, s) * 0.038 * _run_blend
		if state == State.TELEGRAPH:
			hop_y = -0.11
		elif state == State.ATTACK:
			hop_y = 0.09
		_model_root.position.y = lerpf(_model_root.position.y, hop_y, clampf(delta * 16.0, 0.0, 1.0))

	# Canine coiled-spring spine flexion (arches when legs gather, extends when legs stretch)
	var spine_x := -s * 0.18 * _run_blend
	var chest_x := s * 0.12 * _run_blend + sin(_anim_t * 3.0) * 0.03
	var neck_x := -0.06 - s * 0.08 * _run_blend
	var head_x := 0.06 + sin(_anim_t * 2.4) * 0.03
	var head_y := clampf(aim_yaw_diff * 0.55, -0.55, 0.55)
	if state == State.TELEGRAPH:
		spine_x = 0.22
		chest_x = -0.24
		neck_x = 0.18
		head_x = -0.08
		head_y += sin(_anim_t * 28.0) * 0.08 # snarling tremble
	elif state == State.ATTACK:
		spine_x = -0.28
		chest_x = 0.30
		neck_x = -0.20
		head_x = 0.18
	elif state == State.STAGGER:
		spine_x = -0.22
		chest_x = -0.20
		head_x = 0.30

	_lerp_quad_bone("Pelvis", Vector3(spine_x * 0.35, 0.0, c * 0.05 * _run_blend), rate)
	_lerp_quad_bone("Spine", Vector3(spine_x, 0.0, 0.0), rate)
	_lerp_quad_bone("Chest", Vector3(chest_x, 0.0, 0.0), rate)
	_lerp_quad_bone("Neck", Vector3(neck_x, head_y * 0.45, 0.0), rate)
	_lerp_quad_bone("Head", Vector3(head_x, head_y * 0.55, 0.0), rate)

	# Front Legs: wide reach forward (+1.05 rad) -> sweep back (-0.88 rad) + deep knee/elbow tuck (-1.15 rad)
	for is_left in [true, false]:
		var fp := ph + (0.0 if is_left else 0.65)
		var sf := sin(fp)
		var cf := cos(fp)
		var leg_x := (sf * 0.98 + 0.08) * _run_blend
		var shin_x := -(maxf(0.0, cf) * 1.15 + maxf(0.0, -sf) * 0.35) * _run_blend
		if state == State.TELEGRAPH:
			leg_x = 0.42
			shin_x = -0.78
		elif state == State.ATTACK:
			leg_x = 1.12 if is_left else 0.85
			shin_x = -0.22
		var suf := "L" if is_left else "R"
		_lerp_quad_bone("FrontLeg" + suf, Vector3(leg_x, 0.0, 0.0), rate)
		_lerp_quad_bone("FrontShin" + suf, Vector3(shin_x, 0.0, 0.0), rate)

	# Hind Legs: explosive opposing drive (-0.98 rad push-off -> +0.92 rad gather) + hock bend
	for is_left in [true, false]:
		var bp := ph + PI + (0.0 if is_left else 0.65)
		var sb := sin(bp)
		var cb := cos(bp)
		var leg_x := (sb * 0.95 - 0.04) * _run_blend
		var shin_x := (maxf(0.0, cb) * 0.92 + maxf(0.0, sb) * 0.28) * _run_blend
		if state == State.TELEGRAPH:
			leg_x = 0.48
			shin_x = 0.65
		elif state == State.ATTACK:
			leg_x = -0.88
			shin_x = -0.25
		var suf := "L" if is_left else "R"
		_lerp_quad_bone("BackLeg" + suf, Vector3(leg_x, 0.0, 0.0), rate)
		_lerp_quad_bone("BackShin" + suf, Vector3(shin_x, 0.0, 0.0), rate)

	# Whipping Demon Tail
	var tail_wag := sin(_anim_t * (9.5 if _run_blend > 0.2 else 4.2))
	_lerp_quad_bone("Tail1", Vector3(0.08 + s * 0.22 * _run_blend, tail_wag * 0.36, 0.0), rate)
	_lerp_quad_bone("Tail2", Vector3(0.06, tail_wag * 0.52, 0.0), rate)


static func _get_demon_tex_set() -> Dictionary:
	const KEY := "__black_demon"
	if _tex_cache.has(KEY):
		return _tex_cache[KEY]
	var base := "res://models/black-demon/textures/demon_"
	var d := {
		"albedo": load(base + "Albedo.png") as Texture2D,
		"normal": load(base + "Normal.png") as Texture2D,
		"roughness": load(base + "Roughness.png") as Texture2D,
		"ao": load(base + "AO.png") as Texture2D,
	}
	_tex_cache[KEY] = d
	return d


static func _get_krovath_tex_set() -> Dictionary:
	const KEY := "__krovath_pitfiend"
	if _tex_cache.has(KEY):
		return _tex_cache[KEY]
	var base := "res://models/krovath-the-bloodhorn-tyrant/textures/"
	var d := {
		"albedo": load(base + "gltf_embedded_0.jpeg") as Texture2D,
		"normal": load(base + "krovath_Normal.png") as Texture2D,
		"roughness": load(base + "krovath_Roughness.png") as Texture2D,
		"ao": load(base + "krovath_AO.png") as Texture2D,
	}
	_tex_cache[KEY] = d
	return d


static func _get_malakor_tex_set() -> Dictionary:
	const KEY := "__malakor_vazkryn"
	if _tex_cache.has(KEY):
		return _tex_cache[KEY]
	var base := "res://models/vazkyrn_nemesis/textures/malakor_"
	var d := {
		"albedo": load(base + "BaseColor.jpg") as Texture2D,
		"normal": load(base + "Normal.jpg") as Texture2D,
		"roughness": load(base + "Roughness.png") as Texture2D,
		"ao": load(base + "Roughness.png") as Texture2D,
		"emissive": load(base + "Emissive.jpg") as Texture2D,
	}
	_tex_cache[KEY] = d
	return d


static func _get_fat_imp_tex_set() -> Dictionary:
	const KEY := "__fat_imp"
	if _tex_cache.has(KEY):
		return _tex_cache[KEY]
	var base := "res://models/fat-imp/textures/DefaultMaterial_"
	var d := {
		"albedo": load(base + "Base_color.png") as Texture2D,
		"normal": load(base + "Normal_OpenGL.png") as Texture2D,
		"roughness": load(base + "Roughness.png") as Texture2D,
		"ao": load(base + "Mixed_AO.png") as Texture2D,
	}
	_tex_cache[KEY] = d
	return d


func _setup_imp_skeleton(skel: Skeleton3D) -> void:
	_imp_skel = skel
	for bn in ["ImpTorso", "ImpHead", "ImpWingL", "ImpWingTipL", "ImpWingR", "ImpWingTipR"]:
		var idx := _imp_skel.find_bone(bn)
		if idx >= 0:
			_imp_bones[bn] = idx
			_imp_cur_eulers[bn] = Vector3.ZERO

	if _enemy_shader == null:
		_enemy_shader = load("res://assets/shaders/enemy_pbr.gdshader") as Shader
	var ts := _get_fat_imp_tex_set()
	var sm := ShaderMaterial.new()
	sm.shader = _enemy_shader
	sm.set_shader_parameter("use_uv_maps", true)
	sm.set_shader_parameter("albedo_tex", ts.albedo)
	sm.set_shader_parameter("normal_tex", ts.normal)
	sm.set_shader_parameter("roughness_tex", ts.roughness)
	sm.set_shader_parameter("ao_tex", ts.ao)
	sm.set_shader_parameter("tint", Color(1.06, 0.96, 0.92))
	sm.set_shader_parameter("normal_strength", 1.35)
	sm.set_shader_parameter("metallic_val", 0.06)
	sm.set_shader_parameter("roughness_scale", 0.95)
	sm.set_shader_parameter("rim_color", Color(0.95, 0.36, 0.14))
	sm.set_shader_parameter("rim_strength", 0.14)
	_pbr_mats.append(sm)
	_apply_mat_to_meshes(_model_root, sm)


func _lerp_imp_bone(bone_name: String, target_euler: Vector3, rate: float) -> void:
	if not _imp_bones.has(bone_name):
		return
	var cur: Vector3 = _imp_cur_eulers[bone_name]
	cur = cur.lerp(target_euler, rate)
	_imp_cur_eulers[bone_name] = cur
	_imp_skel.set_bone_pose_rotation(_imp_bones[bone_name], Quaternion.from_euler(cur))


func _animate_imp_limbs(delta: float, h_speed: float, aim_yaw_diff: float = 0.0) -> void:
	var rate := clampf(delta * 20.0, 0.0, 1.0)
	var flap_spd := 12.5 if (state == State.TELEGRAPH or h_speed > 2.0) else 8.8
	var flap := sin(_anim_t * flap_spd)
	var tip_lag := sin(_anim_t * flap_spd - 0.85) # secondary wing-tip whip lag!

	var pitch := -0.14 * clampf(h_speed / 4.0, 0.0, 1.0) + sin(_anim_t * 3.1) * 0.05
	if state == State.TELEGRAPH:
		pitch = 0.22 # rear back to spit fireball
	elif state == State.ATTACK:
		pitch = -0.32 # lunge forward
	elif state == State.STAGGER:
		pitch = 0.35

	var head_yaw := clampf(aim_yaw_diff * 0.55, -0.55, 0.55)
	_lerp_imp_bone("ImpTorso", Vector3(pitch, 0.0, sin(_anim_t * 2.2) * 0.06), rate)
	_lerp_imp_bone("ImpHead", Vector3(-pitch * 0.5, head_yaw, 0.0), rate)

	# Smooth 2-stage bat-wing flapping (roll around Z + subtle forward sweep around Y)
	_lerp_imp_bone("ImpWingL", Vector3(0.0, -flap * 0.24, -flap * 0.62), rate)
	_lerp_imp_bone("ImpWingTipL", Vector3(0.0, -tip_lag * 0.18, -tip_lag * 0.48), rate)
	_lerp_imp_bone("ImpWingR", Vector3(0.0, flap * 0.24, flap * 0.62), rate)
	_lerp_imp_bone("ImpWingTipR", Vector3(0.0, tip_lag * 0.18, tip_lag * 0.48), rate)


func _setup_demon_skeleton(skel: Skeleton3D) -> void:
	_demon_skel = skel
	var names := [
		"DemonPelvis", "DemonSpine", "DemonChest", "DemonNeck", "DemonHead",
		"DemonUpperArmL", "DemonForearmL", "DemonHandL",
		"DemonUpperArmR", "DemonForearmR", "DemonHandR",
		"DemonThighL", "DemonShinL", "DemonFootL",
		"DemonThighR", "DemonShinR", "DemonFootR",
	]
	for bn in names:
		var idx := _demon_skel.find_bone(bn)
		if idx >= 0:
			_demon_bones[bn] = idx
			_demon_cur_eulers[bn] = Vector3.ZERO

	if _enemy_shader == null:
		_enemy_shader = load("res://assets/shaders/enemy_pbr.gdshader") as Shader
	var is_krovath := (archetype == Archetype.PIT_FIEND)
	var is_malakor := (archetype == Archetype.ASHEN_OVERLORD)
	var ts := _get_malakor_tex_set() if is_malakor else (_get_krovath_tex_set() if is_krovath else _get_demon_tex_set())
	var sm := ShaderMaterial.new()
	sm.shader = _enemy_shader
	sm.set_shader_parameter("use_uv_maps", true)
	sm.set_shader_parameter("albedo_tex", ts.albedo)
	sm.set_shader_parameter("normal_tex", ts.normal)
	sm.set_shader_parameter("roughness_tex", ts.roughness)
	sm.set_shader_parameter("ao_tex", ts.ao)
	if is_malakor:
		sm.set_shader_parameter("tint", Color(1.08, 1.02, 1.12))
		sm.set_shader_parameter("normal_strength", 1.50)
		sm.set_shader_parameter("metallic_val", 0.28)
		sm.set_shader_parameter("roughness_scale", 0.88)
		sm.set_shader_parameter("rim_color", Color(0.75, 0.30, 1.0))
		sm.set_shader_parameter("rim_strength", 0.18)
		sm.set_shader_parameter("use_emissive_map", true)
		sm.set_shader_parameter("emissive_tex", ts.emissive)
		sm.set_shader_parameter("emissive_strength", 2.4)
	elif is_krovath:
		sm.set_shader_parameter("tint", Color(1.06, 0.96, 0.94))
		sm.set_shader_parameter("normal_strength", 1.50)
		sm.set_shader_parameter("metallic_val", 0.16)
		sm.set_shader_parameter("roughness_scale", 0.92)
		sm.set_shader_parameter("rim_color", Color(1.0, 0.32, 0.08))
		sm.set_shader_parameter("rim_strength", 0.16)
	else:
		# Subtle lift so obsidian-black skin reads crisply in dark torchlit crypts
		sm.set_shader_parameter("tint", Color(1.35, 1.28, 1.32))
		sm.set_shader_parameter("normal_strength", 1.55)
		sm.set_shader_parameter("metallic_val", 0.14)
		sm.set_shader_parameter("roughness_scale", 0.90)
		sm.set_shader_parameter("rim_color", Color(0.85, 0.28, 0.16))
		sm.set_shader_parameter("rim_strength", 0.18)
	_pbr_mats.append(sm)
	_apply_mat_to_meshes(_model_root, sm)


func _lerp_demon_bone(bone_name: String, target_euler: Vector3, rate: float) -> void:
	if not _demon_bones.has(bone_name):
		return
	var cur: Vector3 = _demon_cur_eulers[bone_name]
	cur = cur.lerp(target_euler, rate)
	_demon_cur_eulers[bone_name] = cur
	_demon_skel.set_bone_pose_rotation(_demon_bones[bone_name], Quaternion.from_euler(cur))


func _animate_demon_limbs(delta: float, h_speed: float, aim_yaw_diff: float = 0.0) -> void:
	var max_spd := maxf(1.2, float(_cfg.speed))
	var target_blend := clampf(h_speed / max_spd, 0.0, 1.0) if h_speed > 0.15 else 0.0
	_run_blend = lerpf(_run_blend, target_blend, clampf(delta * 10.0, 0.0, 1.0))
	_stride_phase += h_speed * delta * 1.45 # Heavy, lumbering monster stomp

	var rate := clampf(delta * 16.0, 0.0, 1.0)
	var ph := _stride_phase
	var s := sin(ph)
	var c := cos(ph)

	# Weighty stomping bob & lateral lumbering sway
	if _model_root != null:
		var bob_y := (absf(s) - 0.35) * 0.055 * _run_blend
		var sway_x := c * 0.055 * _run_blend
		_model_root.position.y = lerpf(_model_root.position.y, bob_y, rate)
		_model_root.position.x = lerpf(_model_root.position.x, sway_x, rate)

	# Hulking hunched torso + roar/windup lean + smash follow-through
	var hunch := -0.14 - 0.12 * _run_blend + sin(_anim_t * 1.9) * 0.025
	var spine_yaw := s * 0.18 * _run_blend
	var spine_roll := c * 0.08 * _run_blend
	if state == State.TELEGRAPH:
		var wt := clampf(1.0 - _state_timer / maxf(0.05, _telegraph_total), 0.0, 1.0)
		hunch = lerpf(-0.10, 0.24, wt) # rear back for massive two-handed smash
		spine_yaw = 0.0
	elif state == State.ATTACK:
		hunch = -0.44 # slam forward!
		spine_yaw = 0.0
	elif state == State.STAGGER:
		hunch = 0.26

	var head_yaw := clampf(aim_yaw_diff * 0.55, -0.55, 0.55)
	_lerp_demon_bone("DemonPelvis", Vector3(0.0, -s * 0.08 * _run_blend, -spine_roll * 0.4), rate)
	_lerp_demon_bone("DemonSpine", Vector3(hunch * 0.55, spine_yaw * 0.5, spine_roll * 0.5), rate)
	_lerp_demon_bone("DemonChest", Vector3(hunch * 0.55, spine_yaw * 0.5, spine_roll * 0.5), rate)
	_lerp_demon_bone("DemonNeck", Vector3(-hunch * 0.35, head_yaw * 0.4, 0.0), rate)
	_lerp_demon_bone("DemonHead", Vector3(-hunch * 0.45, head_yaw * 0.6, sin(_anim_t * 1.7) * 0.04), rate)

	# Heavy 3-joint stomping legs (+X swings thigh forward, -X bends knee backward)
	for is_left in [true, false]:
		var lp := ph + (0.0 if is_left else PI)
		var sl := sin(lp)
		var cl := cos(lp)
		var thigh_x := (sl * 0.58 + 0.08) * _run_blend
		var shin_x := -(maxf(0.0, cl) * 0.72 + maxf(0.0, -sl) * 0.22 + 0.10) * _run_blend
		var foot_x := clampf(-(thigh_x + shin_x), -0.35, 0.35)
		var suf := "L" if is_left else "R"
		_lerp_demon_bone("DemonThigh" + suf, Vector3(thigh_x, 0.0, 0.0), rate)
		_lerp_demon_bone("DemonShin" + suf, Vector3(shin_x, 0.0, 0.0), rate)
		_lerp_demon_bone("DemonFoot" + suf, Vector3(foot_x, 0.0, 0.0), rate)

	# Massive Brawler Arms (relax A-pose downward into hulking stance, raise high for overhead smash)
	for is_left in [true, false]:
		var side := -1.0 if is_left else 1.0
		var swing := (s if is_left else -s) * 0.52 * _run_blend
		var arm_x := 0.22 + swing
		var arm_y := -side * 0.14
		var arm_z := -side * 0.26 # pull down from A-pose toward ribs
		var fore_x := 0.55 + maxf(0.0, swing) * 0.25
		if state == State.TELEGRAPH:
			var wt := clampf(1.0 - _state_timer / maxf(0.05, _telegraph_total), 0.0, 1.0)
			arm_x = lerpf(0.45, 2.35, wt) # hoist both claws high overhead!
			arm_z = lerpf(-side * 0.20, side * 0.12, wt)
			fore_x = lerpf(0.55, 0.75, wt)
		elif state == State.ATTACK:
			arm_x = 0.65 # smash down hard in front!
			arm_z = -side * 0.36
			fore_x = 0.25
		elif state == State.STAGGER:
			arm_x = -0.35
			arm_z = side * 0.28
			fore_x = 0.30
		var suf := "L" if is_left else "R"
		_lerp_demon_bone("DemonUpperArm" + suf, Vector3(arm_x, arm_y, arm_z), rate)
		_lerp_demon_bone("DemonForearm" + suf, Vector3(fore_x, 0.0, 0.0), rate)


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


static func _get_abbadon_tex_set(prefix: String) -> Dictionary:
	var key := "__abbadon_" + prefix
	if _tex_cache.has(key):
		return _tex_cache[key]
	var base := "res://models/abbadon-the-destroyer/textures/" + prefix
	var d := {
		"albedo": load(base + "_BaseColor.tga.png") as Texture2D,
		"normal": load(base + "_Normal.tga.png") as Texture2D,
		"roughness": load(base + "_Roughness.tga.png") as Texture2D,
		"ao": load(base + "_Ambient.tga.png") as Texture2D,
	}
	_tex_cache[key] = d
	return d


func _make_abbadon_uv_mat(prefix: String, tint: Color, nrm_s: float, rgh_s: float, rim_col: Color) -> ShaderMaterial:
	if _enemy_shader == null:
		_enemy_shader = load("res://assets/shaders/enemy_pbr.gdshader") as Shader
	var sm := ShaderMaterial.new()
	sm.shader = _enemy_shader
	var ts := _get_abbadon_tex_set(prefix)
	sm.set_shader_parameter("use_uv_maps", true)
	sm.set_shader_parameter("albedo_tex", ts.albedo)
	sm.set_shader_parameter("normal_tex", ts.normal)
	sm.set_shader_parameter("roughness_tex", ts.roughness)
	sm.set_shader_parameter("ao_tex", ts.ao)
	sm.set_shader_parameter("tint", tint)
	sm.set_shader_parameter("normal_strength", nrm_s)
	sm.set_shader_parameter("metallic_val", 0.0)
	sm.set_shader_parameter("roughness_scale", rgh_s)
	sm.set_shader_parameter("rim_color", rim_col)
	sm.set_shader_parameter("rim_strength", 0.08)
	_pbr_mats.append(sm)
	return sm


func _apply_enemy_pbr_recursive(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var orig: Material = node.mesh.surface_get_material(0)
		var mname: String = orig.resource_name if orig else ""
		var sm: ShaderMaterial = null
		var is_horror_skel := (archetype == Archetype.SKELETON_WARRIOR)
		if is_horror_skel:
			match mname:
				"Bone", "SpikesBone":
					sm = _make_pbr_mat("aged_bone", Color(0.84, 0.78, 0.68), 3.0, 1.75, 0.0, 1.05, Color(0.32, 0.28, 0.24))
					sm.set_shader_parameter("rim_strength", 0.07)
					sm.set_shader_parameter("vertex_ao_strength", 1.0)
					sm.set_shader_parameter("cavity_color", Color(0.032, 0.022, 0.015))
					sm.set_shader_parameter("grime_color", Color(0.062, 0.050, 0.036))
					sm.set_shader_parameter("ridge_highlight", 0.28)
					sm.set_shader_parameter("mottle_strength", 0.72)
				"DarkCavity":
					sm = _make_pbr_mat("aged_bone", Color(0.010, 0.008, 0.007), 1.0, 0.15, 0.0, 1.6, Color(0.0, 0.0, 0.0))
					sm.set_shader_parameter("rim_strength", 0.0)
				"DarkIron", "ShackleIron":
					sm = _make_pbr_mat("tarnished_iron", Color(0.56, 0.49, 0.44), 3.0, 1.65, 0.80, 1.08, Color(0.34, 0.30, 0.28))
					sm.set_shader_parameter("rim_strength", 0.09)
					sm.set_shader_parameter("vertex_ao_strength", 1.0)
					sm.set_shader_parameter("cavity_color", Color(0.14, 0.052, 0.022))
					sm.set_shader_parameter("grime_color", Color(0.06, 0.042, 0.028))
					sm.set_shader_parameter("ridge_highlight", 0.36)
					sm.set_shader_parameter("mottle_strength", 0.45)
				"SteelBlade":
					sm = _make_pbr_mat("tarnished_iron", Color(0.92, 0.90, 0.88), 3.2, 1.35, 0.92, 0.74, Color(0.45, 0.46, 0.50))
					sm.set_shader_parameter("rim_strength", 0.12)
					sm.set_shader_parameter("vertex_ao_strength", 1.0)
					sm.set_shader_parameter("cavity_color", Color(0.16, 0.062, 0.028))
					sm.set_shader_parameter("ridge_highlight", 0.40)
				"AgedWood":
					sm = _make_pbr_mat("aged_bone", Color(0.40, 0.27, 0.17), 3.4, 1.65, 0.0, 1.15, Color(0.24, 0.18, 0.12))
					sm.set_shader_parameter("rim_strength", 0.06)
					sm.set_shader_parameter("vertex_ao_strength", 1.0)
					sm.set_shader_parameter("cavity_color", Color(0.04, 0.025, 0.015))
					sm.set_shader_parameter("mottle_strength", 0.55)
				"TatteredCloth":
					sm = _make_pbr_mat("tattered_cloth", Color(0.66, 0.26, 0.22), 3.8, 1.55, 0.0, 1.20, Color(0.24, 0.12, 0.10))
					sm.set_shader_parameter("rim_strength", 0.05)
					sm.set_shader_parameter("vertex_ao_strength", 1.0)
					sm.set_shader_parameter("cavity_color", Color(0.03, 0.018, 0.015))
					sm.set_shader_parameter("grime_color", Color(0.045, 0.038, 0.032))
					sm.set_shader_parameter("mottle_strength", 0.60)
		if sm == null and not is_horror_skel:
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
				"AB_Skull_Body":
					sm = _make_abbadon_uv_mat("AB_Skull_Body_low", Color(0.95, 0.90, 0.86), 1.35, 1.02, Color(0.52, 0.18, 0.16))
				"AB_Spine":
					sm = _make_abbadon_uv_mat("AB_Spinne_low", Color(0.92, 0.88, 0.84), 1.35, 1.02, Color(0.48, 0.16, 0.14))
				"AB_Rib_Pelvis":
					sm = _make_abbadon_uv_mat("AB_Rib_Pelvis_low", Color(0.94, 0.89, 0.84), 1.35, 1.02, Color(0.48, 0.16, 0.14))
				"AB_Cloth_Hand":
					sm = _make_abbadon_uv_mat("AB_Cloth_Hand_low", Color(0.88, 0.76, 0.78), 1.30, 1.08, Color(0.46, 0.14, 0.16))
		if sm != null:
			node.material_override = sm
		else:
			_extra_meshes.append(node)
	for c in node.get_children():
		_apply_enemy_pbr_recursive(c)


func _get_ophanim_iris_world_pos() -> Vector3:
	if _ophanim_iris != null and is_instance_valid(_ophanim_iris) and _ophanim_iris.is_inside_tree():
		return _ophanim_iris.global_position
	var bob_y := _model_root.position.y if _model_root != null else 0.0
	return global_position + Vector3(0.0, 2.35 + bob_y, 0.0)


func _is_ophanim_iris_hit(hit_pos: Vector3, ray_dir: Vector3 = Vector3.ZERO) -> bool:
	var iris_p := _get_ophanim_iris_world_pos()
	const OPHANIM_IRIS_RADIUS := 0.56
	if ray_dir.length_squared() > 0.0001:
		var rdir := ray_dir.normalized()
		var v := iris_p - hit_pos
		var perp := (v - rdir * v.dot(rdir)).length()
		return perp <= OPHANIM_IRIS_RADIUS
	return hit_pos.distance_to(iris_p) <= OPHANIM_IRIS_RADIUS


func _get_head_world_pos() -> Vector3:
	if is_ophanim:
		return _get_ophanim_iris_world_pos()
	if _bip_skel != null and _bip_bones.has("Bip01_Head1"):
		return _bip_skel.to_global(_bip_skel.get_bone_global_pose(_bip_bones["Bip01_Head1"]).origin)
	if _quad_skel != null and _quad_bones.has("Head"):
		return _quad_skel.to_global(_quad_skel.get_bone_global_pose(_quad_bones["Head"]).origin)
	if _demon_skel != null and _demon_bones.has("DemonHead"):
		return _demon_skel.to_global(_demon_skel.get_bone_global_pose(_demon_bones["DemonHead"]).origin)
	if _imp_skel != null and _imp_bones.has("ImpHead"):
		return _imp_skel.to_global(_imp_skel.get_bone_global_pose(_imp_bones["ImpHead"]).origin)
	if _limbs.has("Head") and is_instance_valid(_limbs["Head"]):
		return (_limbs["Head"] as Node3D).global_position
	return global_position + Vector3(0.0, float(_cfg.height) * 0.84, 0.0)


func is_headshot_pos(hit_pos: Vector3, ray_dir: Vector3 = Vector3.ZERO) -> bool:
	if hit_pos == Vector3.ZERO:
		return false
	if is_ophanim:
		return _is_ophanim_iris_hit(hit_pos, ray_dir)
	var head_p := _get_head_world_pos()
	var rad: float = float(_cfg.radius)
	var h: float = float(_cfg.height)
	# Compute lateral (perpendicular) offset from incoming shot ray so capsule surface depth doesn't break center skull shots
	var lat_off: float
	var flat_ray := Vector2(ray_dir.x, ray_dir.z)
	if flat_ray.length_squared() > 0.0001:
		flat_ray = flat_ray.normalized()
		var rel_h := Vector2(hit_pos.x - head_p.x, hit_pos.z - head_p.z)
		lat_off = absf(rel_h.x * flat_ray.y - rel_h.y * flat_ray.x)
	else:
		lat_off = Vector2(hit_pos.x - head_p.x, hit_pos.z - head_p.z).length()

	var skull_lat_lim := 0.38 if is_boss else (0.30 if archetype == Archetype.CRYPT_HOUND else maxf(0.24, rad * 0.54))
	if archetype == Archetype.CRYPT_HOUND:
		var max_3d := maxf(0.56, rad + 0.16)
		return lat_off <= skull_lat_lim and absf(hit_pos.y - head_p.y) <= 0.28 and hit_pos.distance_to(head_p) <= max_3d
	if lat_off <= skull_lat_lim and hit_pos.y >= head_p.y - 0.18 and hit_pos.y <= head_p.y + 0.34:
		return true
	return lat_off <= skull_lat_lim and hit_pos.y >= global_position.y + h * 0.82


func resolve_hit_zone(hit_pos: Vector3, ray_dir: Vector3 = Vector3.ZERO) -> String:
	if hit_pos == Vector3.ZERO:
		return "torso"
	if is_headshot_pos(hit_pos, ray_dir):
		return "head"
	var h: float = float(_cfg.height)
	if not bool(_cfg.flying) and hit_pos.y < global_position.y + h * 0.34:
		return "legs"
	# Outer silhouette rim (shoulders / arms / grazing edge perpendicular to shot line) deals glancing damage
	var rad: float = maxf(0.25, float(_cfg.radius))
	var flat_ray := Vector2(ray_dir.x, ray_dir.z)
	if flat_ray.length_squared() > 0.0001:
		flat_ray = flat_ray.normalized()
		var rel := Vector2(hit_pos.x - global_position.x, hit_pos.z - global_position.z)
		var lateral := absf(rel.x * flat_ray.y - rel.y * flat_ray.x)
		if lateral > rad * 0.68:
			return "glance"
	return "torso"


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


func is_frozen() -> bool:
	return _freeze_timer > 0.0


func apply_freeze(duration: float = 4.0) -> void:
	if state == State.DEAD:
		return
	if state == State.DORMANT:
		wake_up(0.0)
	if player != null:
		refresh_alert_pos(player.global_position)
	_wake_hesitate = 0.0
	_freeze_timer = maxf(_freeze_timer, duration * (0.52 if is_boss else 1.0))
	if not is_boss:
		state = State.STAGGER
		_state_timer = maxf(_state_timer, _freeze_timer)
	_tele_light.light_color = Color(0.35, 0.90, 1.0)
	_tele_light.light_energy = 2.6
	if combat_manager:
		combat_manager.spawn_spark_burst(global_position + Vector3(0, float(_cfg.height) * 0.55, 0), Vector3.UP, Color(0.55, 0.95, 1.0), 14, 0.35)


func take_damage(amount: float, knockback: Vector3 = Vector3.ZERO, hit_pos: Vector3 = Vector3.ZERO, force_death_style: int = -1) -> bool:
	if state == State.DEAD or _resurrecting:
		return false
	if state == State.DORMANT:
		wake_up(0.0)
	if player != null:
		refresh_alert_pos(player.global_position)
	_wake_hesitate = 0.0
	if MenuUI.crucible_mode and MenuUI.crucible_mutator == 2:
		amount *= 4.5 # Instagib Glass Cannon mutator!
	if player != null and player.overcharge_timer > 0.0:
		amount *= 2.0 # Crucible Overcharge 2x Damage powerup!

	# Brittle Frozen Shatter bonus: frozen enemies shatter for 2.2x damage on heavy hits or melee!
	if _freeze_timer > 0.0:
		var is_shatter_hit := (amount >= 28.0) or (player != null and player.active_weapon == PlayerExplorer.WeaponId.MACE)
		if is_shatter_hit:
			amount *= 2.2
			_freeze_timer = 0.0
			force_death_style = DeathStyle.ARCANE_SHATTER
			if combat_manager:
				combat_manager.spawn_spark_burst(hit_pos if hit_pos != Vector3.ZERO else global_position + Vector3(0, 1.1, 0), Vector3.UP, Color(0.62, 0.96, 1.0), 22, 0.42)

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

	# Ophanim Angel: outer spinning golden rings deflect all shots; only direct Iris strikes deal damage!
	if is_ophanim and hit_pos != Vector3.ZERO and amount < 5000.0:
		if not _is_ophanim_iris_hit(hit_pos, knockback):
			if combat_manager:
				combat_manager.spawn_spark_burst(hit_pos, (hit_pos - _get_ophanim_iris_world_pos()).normalized(), Color(1.0, 0.86, 0.36), 14, 0.28)
			if combat_audio:
				combat_audio.play_3d("mace_hit", hit_pos, 0.08, -2.5)
			return false

	var hit_zone := resolve_hit_zone(hit_pos, knockback)
	var is_crit := (hit_zone == "head")
	# Skeleton Warrior frontal iron buckler deflects light frontal body shots (bypassed by headshots, flanking, Mace, heavy weapons)
	if not is_crit and not is_boss and archetype == Archetype.SKELETON_WARRIOR and state == State.CHASE and _freeze_timer <= 0.0 and amount < 40.0:
		var fwd_s := -global_transform.basis.z
		var inc_s := Vector3(knockback.x, 0.0, knockback.z)
		if inc_s.length_squared() > 0.01 and fwd_s.dot(inc_s.normalized()) < -0.25:
			amount *= 0.42
			if combat_manager:
				combat_manager.spawn_spark_burst(hit_pos if hit_pos != Vector3.ZERO else global_position + Vector3(0, 1.15, 0), -inc_s.normalized(), Color(0.95, 0.90, 0.65), 10, 0.20)
			if combat_audio:
				combat_audio.play_3d("mace_hit", global_position, 0.14, -5.0)
	if is_crit:
		amount *= 2.0
	elif hit_zone == "glance":
		amount *= 0.58
	elif hit_zone == "legs" and not is_boss:
		amount *= 0.72
		_cripple_timer = maxf(_cripple_timer, 1.60)

	hp = maxf(0.0, hp - amount)
	_hit_flash = 0.20 if is_crit else 0.14
	var kb_scale := 0.25 if (is_boss or archetype == Archetype.STONE_BRUTE) else 0.75
	velocity += knockback * kb_scale

	if is_boss:
		emit_signal("boss_hp_changed", hp, max_hp, display_name)
		if not _phase2_triggered and hp > 0.0 and hp <= max_hp * 0.5:
			_phase2_triggered = true
			if combat_audio:
				combat_audio.play_3d("boss_roar", global_position, 0.06, 2.5)
				combat_audio.play_2d("boss_braam", 0.05, -2.5)
			if player:
				player.add_screen_shake(0.50)
			if combat_manager:
				combat_manager.spawn_spark_burst(global_position + Vector3(0, 1.8, 0), Vector3.UP, Color(1.0, 0.36, 0.08), 42, 0.65)
			if encounter_manager and encounter_manager.has_signal("banner_requested"):
				encounter_manager.emit_signal("banner_requested", "PHASE II — %s ENRAGED!" % display_name.to_upper(), 3.0)

	if is_crit and combat_audio:
		combat_audio.play_2d("headshot_crunch", 0.08, -1.5)

	if hp <= 0.0:
		if boss_role == "malakor" and not resurrected:
			_trigger_malakor_resurrection()
			return false
		if is_crit and combat_manager:
			# Headshot skull-pop bone splinter burst!
			combat_manager.spawn_spark_burst(_get_head_world_pos(), Vector3.UP, Color(0.92, 0.86, 0.74), 18, 0.36)
		_death_vel = knockback * (0.25 if is_boss else 0.95) + Vector3(0.0, 1.8 if not is_boss else 0.0, 0.0)
		_death_floor_y = dungeon.get_floor_height_at(global_position) if dungeon else global_position.y
		_death_tumble = 0.0
		_die(force_death_style)
		return true

	if combat_audio:
		combat_audio.play_3d("enemy_hit", hit_pos if hit_pos != Vector3.ZERO else global_position, 0.14, -2.0)

	if not is_boss and state != State.STAGGER and hit_zone != "glance" and amount >= 34.0:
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


func _trigger_malakor_resurrection() -> void:
	resurrected = true
	_resurrecting = true
	hp = 1.0
	state = State.STAGGER
	_state_timer = 2.4
	_tele_light.light_energy = 0.0
	emit_signal("boss_hp_changed", 0.0, max_hp, "")

	if DisplayServer.get_name() == "headless":
		_complete_malakor_resurrection()
		return

	if combat_audio:
		combat_audio.play_3d("boss_roar", global_position, 0.08, 2.0)
	if encounter_manager and encounter_manager.has_signal("banner_requested"):
		encounter_manager.emit_signal("banner_requested", "MALAKOR VANQUISHED...?", 1.6)
	if combat_manager:
		combat_manager.spawn_spark_burst(global_position + Vector3(0, 1.8, 0), Vector3.UP, Color(1.0, 0.38, 0.10), 34, 0.55)
	if _model_root:
		var tw_down := create_tween()
		tw_down.set_parallel(true)
		tw_down.tween_property(_model_root, "position:y", -0.58, 0.55).set_trans(Tween.TRANS_SINE)
		tw_down.tween_property(_model_root, "rotation:x", 0.24, 0.55).set_trans(Tween.TRANS_SINE)

	Engine.time_scale = 0.35
	var t_slow := get_tree().create_timer(0.55, true, false, true)
	t_slow.timeout.connect(func() -> void:
		Engine.time_scale = 1.0
		var t_rise := get_tree().create_timer(1.15, true, false, true)
		t_rise.timeout.connect(func() -> void:
			if is_instance_valid(self) and state != State.DEAD:
				_complete_malakor_resurrection()
		)
	)


func _complete_malakor_resurrection() -> void:
	_resurrecting = false
	display_name = "Malakor the Reborn — Wrath of Ash"
	max_hp = maxf(600.0, max_hp * 0.85)
	hp = max_hp
	_phase2_triggered = true
	state = State.CHASE
	_state_timer = 0.0
	_attack_cd = 0.75

	# Enraged visual transformation: blazing molten crimson-red body + searing gold-orange rim fire
	for sm in _pbr_mats:
		sm.set_shader_parameter("tint", Color(1.65, 0.20, 0.12, 1.0))
		sm.set_shader_parameter("rim_color", Color(1.0, 0.64, 0.10))
		sm.set_shader_parameter("rim_strength", 1.25)
		sm.set_shader_parameter("emissive_strength", 4.2)
		sm.set_shader_parameter("telegraph_color", Color(1.0, 0.14, 0.06))

	if _wrath_light == null:
		_wrath_light = OmniLight3D.new()
		_wrath_light.light_color = Color(1.0, 0.18, 0.08)
		_wrath_light.light_energy = 5.6
		_wrath_light.omni_range = 15.0
		_wrath_light.position = Vector3(0, 2.2, 0)
		add_child(_wrath_light)

	if _model_root:
		var tw_up := create_tween()
		tw_up.set_parallel(true)
		tw_up.tween_property(_model_root, "position:y", 0.0, 0.48).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw_up.tween_property(_model_root, "rotation:x", 0.0, 0.42).set_trans(Tween.TRANS_SINE)
		tw_up.tween_property(_model_root, "scale", _model_root.scale * 1.14, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# Full Health & Armor restoration for the Slayer to face the enraged boss!
	if player != null and not player.is_dead:
		player.health = player.max_health
		player.armor = player.max_armor
		for w_id in player.ammo.keys():
			var cur_a := int(player.ammo[w_id])
			var floor_a := 24 if int(w_id) == PlayerExplorer.WeaponId.SHOTGUN else (
				18 if int(w_id) == PlayerExplorer.WeaponId.CROSSBOW else (
				12 if int(w_id) == PlayerExplorer.WeaponId.MORTAR else (
				80 if int(w_id) == PlayerExplorer.WeaponId.MACHINEGUN else 36)))
			if cur_a < floor_a:
				player.ammo[w_id] = floor_a
		player.emit_signal("stats_changed")
		player.add_screen_shake(0.75)

	if combat_manager:
		combat_manager.spawn_spark_burst(global_position + Vector3(0, 2.2, 0), Vector3.UP, Color(1.0, 0.22, 0.06), 64, 0.85)
		combat_manager.spawn_shockwave_ring(global_position, 16.0, 14.0, 0.0, Color(1.0, 0.18, 0.08))
	if combat_audio:
		combat_audio.play_3d("boss_roar", global_position, 0.04, 3.0)
		combat_audio.play_2d("boss_braam", 0.02, -1.0)
		combat_audio.play_2d("key_chime", 0.04, -2.0)
	if encounter_manager and encounter_manager.has_signal("banner_requested"):
		encounter_manager.emit_signal("banner_requested", "THE ASH-CROWNED REFUSES TO DIE!  —  FULL HEALTH & ARMOR RESTORED!", 4.2)
	emit_signal("boss_hp_changed", hp, max_hp, display_name)


func _die(force_style: int = -1) -> void:
	if _wrath_light and is_instance_valid(_wrath_light):
		_wrath_light.light_energy = 0.0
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
	if _bip_ap != null and _bip_ap.has_animation("Take 001"):
		_bip_ap.play("Take 001")
		_bip_ap.seek(0.0, true)
		_bip_ap.speed_scale = 1.45
	if combat_audio:
		combat_audio.play_3d("death_burn", floor_pos, 0.10, 1.5 if is_boss else -1.0)
	if combat_manager:
		combat_manager.spawn_death_burn_vfx(floor_pos, h, is_boss)

	var tw := create_tween()
	tw.tween_method(_set_death_progress, 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	if _bip_ap == null:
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
	if _bip_ap != null and _bip_ap.has_animation("Take 001"):
		_bip_ap.play("Take 001")
		_bip_ap.seek(0.0, true)
		_bip_ap.speed_scale = 1.25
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
		# Momentum-driven physics death collapse (flies back along blast/shot & tumbles while death shader plays!)
		if not is_boss and _model_root and is_instance_valid(_model_root) and _model_root.visible:
			_death_vel.y -= 16.0 * delta
			var next_p := global_position + _death_vel * delta
			if dungeon == null or dungeon.is_walkable_world(Vector3(next_p.x, global_position.y, next_p.z), true):
				global_position.x = next_p.x
				global_position.z = next_p.z
				_death_floor_y = dungeon.get_floor_height_at(global_position) if dungeon else _death_floor_y
			else:
				_death_vel.x *= -0.25
				_death_vel.z *= -0.25
			global_position.y = maxf(_death_floor_y, next_p.y)
			if global_position.y <= _death_floor_y + 0.02:
				_death_vel.x = lerpf(_death_vel.x, 0.0, clampf(delta * 8.0, 0.0, 1.0))
				_death_vel.z = lerpf(_death_vel.z, 0.0, clampf(delta * 8.0, 0.0, 1.0))
				_death_vel.y = 0.0
			_death_tumble = minf(1.0, _death_tumble + delta * 3.2)
			_model_root.rotation.x = lerpf(_model_root.rotation.x, -1.32, clampf(delta * 6.5, 0.0, 1.0))
		return

	_anim_t += delta
	if is_ophanim and _model_root != null:
		_model_root.position.y = sin(_anim_t * 1.9) * 0.24
		if _ophanim_ap != null:
			_ophanim_ap.speed_scale = 2.1 if (state == State.TELEGRAPH or state == State.ATTACK) else (1.55 if hp < max_hp * 0.5 else 1.15)
		if _ophanim_aura != null:
			_ophanim_aura.light_energy = (7.2 if state == State.TELEGRAPH else 4.6) + sin(_anim_t * 5.2) * 0.65
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_hit_flash = maxf(0.0, _hit_flash - delta)
	_cripple_timer = maxf(0.0, _cripple_timer - delta)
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
	if _freeze_timer > 0.0:
		_freeze_timer = maxf(0.0, _freeze_timer - delta)
		if _freeze_timer <= 0.0:
			_tele_light.light_color = Color(_cfg.get("proj_col", Color(1.0, 0.38, 0.10)))
			_tele_light.light_energy = 0.0
		else:
			velocity.x = lerpf(velocity.x, 0.0, delta * 12.0)
			velocity.z = lerpf(velocity.z, 0.0, delta * 12.0)
			for sm in _pbr_mats:
				sm.set_shader_parameter("hit_flash", 0.38)
				sm.set_shader_parameter("telegraph_glow", 0.55)
			if not is_on_floor() and not bool(_cfg.flying):
				velocity.y -= 18.0 * delta
			move_and_slide()
			return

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
	var has_los := _has_line_of_sight()
	var can_deaggro := _can_deaggro()
	var searching_lkp := (state == State.CHASE and can_deaggro and not has_los)

	# Target yaw toward player (or movement/search heading when investigating last-known position out of sight)
	var player_yaw := atan2(-dir.x, -dir.z)
	var cur_h_speed := Vector2(velocity.x, velocity.z).length()
	var target_yaw := player_yaw
	var turn_rate := 8.0
	if searching_lkp:
		if cur_h_speed > 0.35:
			target_yaw = atan2(-velocity.x, -velocity.z)
			turn_rate = 8.5
		elif _search_pause_timer > 0.0:
			target_yaw = _search_base_yaw + sin(_search_pause_timer * 2.6) * 0.85
			turn_rate = 5.0
		else:
			target_yaw = rotation.y
	elif archetype == Archetype.BONE_ARCHER:
		if state == State.CHASE and cur_h_speed > 0.55:
			target_yaw = atan2(-velocity.x, -velocity.z)
			turn_rate = 9.5
		else:
			turn_rate = 11.5
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * turn_rate, 0.0, 1.0))

	var is_flying: bool = bool(_cfg.flying)
	var speed: float = float(_cfg.speed) * MenuUI.get_speed_scale()
	if _cripple_timer > 0.0:
		speed *= 0.52 # Hamstring leg-shot cripple!
	if _buff_timer > 0.0:
		speed *= 1.22
	if is_boss and (hp < max_hp * 0.5 or resurrected):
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
			_brute_charging = false
			_state_timer -= delta
			velocity.x = lerpf(velocity.x, 0.0, delta * 8.0)
			velocity.z = lerpf(velocity.z, 0.0, delta * 8.0)
			if _state_timer <= 0.0:
				state = State.CHASE

		State.CHASE:
			# Staggered room-breach alert beat: turns toward player briefly before mobilizing
			if _wake_hesitate > 0.0:
				_wake_hesitate = maxf(0.0, _wake_hesitate - delta)
				velocity.x = lerpf(velocity.x, 0.0, delta * 10.0)
				velocity.z = lerpf(velocity.z, 0.0, delta * 10.0)
				if not is_flying and not is_on_floor():
					velocity.y -= 18.0 * delta
				move_and_slide()
				_animate_limbs(delta, 0.0, wrapf(player_yaw - rotation.y, -PI, PI))
				return

			# Stone Brute pillar-stunnable bull charge!
			if archetype == Archetype.STONE_BRUTE and not is_boss:
				_charge_cd = maxf(0.0, _charge_cd - delta)
				if _brute_charging:
					_brute_charge_t -= delta
					velocity.x = _brute_charge_dir.x * (speed * 2.45)
					velocity.z = _brute_charge_dir.z * (speed * 2.45)
					if dist <= 1.85 and player and _has_line_of_sight():
						_brute_charging = false
						_charge_cd = 6.0
						if not _try_player_melee_parry(_brute_charge_dir):
							player.take_damage(float(_cfg.damage) * 1.15 * MenuUI.get_damage_scale(), _brute_charge_dir * 1.4)
						state = State.ATTACK
						_state_timer = 0.35
					elif _brute_charge_t <= 0.0:
						_brute_charging = false
						_charge_cd = 5.5
					else:
						# Check if the charging Brute slammed into a solid wall or stone pillar
						var hit_wall := false
						for ci in get_slide_collision_count():
							var c_n := get_slide_collision(ci).get_normal()
							if absf(c_n.y) < 0.35 and c_n.dot(_brute_charge_dir) < -0.45:
								hit_wall = true
								break
						if hit_wall:
							_brute_charging = false
							_charge_cd = 7.0
							state = State.STAGGER
							_state_timer = 2.2
							velocity = Vector3.ZERO
							if player:
								player.add_screen_shake(0.28)
							if combat_manager:
								combat_manager.spawn_spark_burst(global_position + Vector3(0, 1.2, 0), -_brute_charge_dir, Color(0.85, 0.78, 0.65), 24, 0.45)
							if combat_audio:
								combat_audio.play_3d("mortar_explode", global_position, 0.14, -2.5)
					if _brute_charging:
						if not is_on_floor():
							velocity.y -= 18.0 * delta
						move_and_slide()
						_animate_limbs(delta, speed * 2.4, 1.0)
						return
				elif _charge_cd <= 0.0 and dist >= 5.2 and dist <= 13.5 and _has_line_of_sight():
					_brute_charging = true
					_brute_charge_t = 1.15
					_brute_charge_dir = dir
					if combat_audio:
						combat_audio.play_3d("brute_roar", global_position, 0.10, 0.5)
					_tele_light.light_energy = 4.0

			var move_dir := Vector3.ZERO
			var pref: float = float(_cfg.preferred)
			var atk_range: float = float(_cfg.range)

			if has_los:
				_last_known_pos = player.global_position
				_has_last_known_pos = true
				_lost_los_timer = 0.0
				_search_pause_timer = 0.0
			elif can_deaggro:
				_lost_los_timer += delta
				if not _has_last_known_pos:
					_last_known_pos = global_position
					_has_last_known_pos = true
				if _lost_los_timer >= DEAGGRO_LOST_LOS_SEC:
					_deaggro_to_dormant()
					_animate_limbs(delta, 0.0, 0.0)
					return

			if searching_lkp:
				var to_lkp := Vector3(_last_known_pos.x - global_position.x, 0.0, _last_known_pos.z - global_position.z)
				var lkp_dist := to_lkp.length()
				var arrived := (lkp_dist <= SEARCH_ARRIVE_DIST)
				if not arrived:
					move_dir = to_lkp / lkp_dist
					if _nav_agent != null and not is_flying:
						_nav_refresh_t -= delta
						if _nav_refresh_t <= 0.0:
							_nav_refresh_t = 0.24
							_nav_agent.target_position = _last_known_pos
						if _nav_agent.is_navigation_finished() and lkp_dist <= 2.4:
							arrived = true
						elif not _nav_agent.is_navigation_finished():
							var wp := _nav_agent.get_next_path_position()
							var to_wp := Vector3(wp.x - global_position.x, 0.0, wp.z - global_position.z)
							if to_wp.length_squared() > 0.04:
								move_dir = to_wp.normalized()
				if arrived:
					move_dir = Vector3.ZERO
					if _search_pause_timer <= 0.0:
						_search_base_yaw = rotation.y
					_search_pause_timer += delta
					if _search_pause_timer >= SEARCH_PAUSE_SEC:
						_deaggro_to_dormant()
						_animate_limbs(delta, 0.0, 0.0)
						return
			elif dist > pref or not has_los:
				move_dir = dir
				# Use real NavigationServer3D pathfinding around walls, pillars, and corners
				if _nav_agent != null and not is_flying and (not has_los or dist > 3.2):
					_nav_refresh_t -= delta
					if _nav_refresh_t <= 0.0:
						_nav_refresh_t = 0.24
						_nav_agent.target_position = player.global_position
					if not _nav_agent.is_navigation_finished():
						var wp := _nav_agent.get_next_path_position()
						var to_wp := Vector3(wp.x - global_position.x, 0.0, wp.z - global_position.z)
						if to_wp.length_squared() > 0.04:
							move_dir = to_wp.normalized()
			elif bool(_cfg.ranged) and dist < pref * 0.65:
				move_dir = -dir * 0.65 + dir.cross(Vector3.UP) * _strafe_sign * 0.55
			elif bool(_cfg.ranged):
				move_dir = dir.cross(Vector3.UP) * _strafe_sign * 0.6

			# Crypt Hounds arc around pillars to flank from wider angles
			if archetype == Archetype.CRYPT_HOUND and has_los and dist > 3.5 and dist < 11.0:
				move_dir = (move_dir + dir.cross(Vector3.UP) * _strafe_sign * 0.42).normalized()

			move_dir = _apply_separation(move_dir)
			if move_dir.length_squared() > 0.001:
				move_dir = move_dir.normalized()

			# Keep bosses leashed inside their arena chamber so they never chase into approach hallways
			if is_boss:
				const BOSS_ARENA_RADIUS := 9.2
				var from_origin := Vector3(global_position.x - _boss_origin.x, 0.0, global_position.z - _boss_origin.z)
				var origin_dist := from_origin.length()
				if origin_dist > BOSS_ARENA_RADIUS:
					var out_dir := from_origin / origin_dist
					var outward := move_dir.dot(out_dir)
					if outward > 0.0:
						move_dir -= out_dir * outward
					if origin_dist > BOSS_ARENA_RADIUS + 0.8:
						move_dir = (-out_dir * 0.75 + move_dir * 0.25).normalized()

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
				_archer_glint_done = false
				_state_timer = float(_cfg.telegraph) * clampf(MenuUI.get_aggression_scale(), 0.78, 1.15) * (0.78 if (is_boss and hp < max_hp * 0.5) else 1.0)
				_telegraph_total = maxf(0.05, _state_timer)
				_tele_light.light_energy = 4.2
				if combat_audio:
					combat_audio.play_3d(String(_cfg.sound), global_position, 0.14, 0.5 if is_boss else -2.5)

		State.TELEGRAPH:
			_state_timer -= delta
			velocity.x = lerpf(velocity.x, 0.0, delta * 9.0)
			velocity.z = lerpf(velocity.z, 0.0, delta * 9.0)
			_tele_light.light_energy = 3.5 + sin(_anim_t * 28.0) * 1.5
			# Bone Archer necrotic laser-glint telegraph right before release
			if archetype == Archetype.BONE_ARCHER and not _archer_glint_done and _state_timer < _telegraph_total * 0.45 and combat_manager and player:
				_archer_glint_done = true
				var g_org := global_position + Vector3(0, float(_cfg.height) * 0.72, 0) + dir * 0.45
				combat_manager._spawn_tracer(g_org, g_org + ((player.global_position + Vector3(0, 1.1, 0)) - g_org).normalized() * minf(dist, 16.0), Color(0.45, 1.0, 0.35))
			if _state_timer <= 0.0:
				_execute_attack(dist, dir)
				state = State.ATTACK
				_state_timer = 0.28
				_tele_light.light_energy = 0.0
				_attack_cd = float(_cfg.cooldown) * MenuUI.get_aggression_scale() * (0.72 if resurrected else (0.76 if (is_boss and hp < max_hp * 0.5) else 1.0))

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
	var aim_yaw_diff := wrapf((target_yaw if searching_lkp else player_yaw) - rotation.y, -PI, PI)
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


func _try_player_melee_parry(attack_dir: Vector3) -> bool:
	if player == null or not player.is_parrying():
		return false
	var p_fwd := -player.camera.global_transform.basis.z
	p_fwd.y = 0.0
	if p_fwd.length_squared() < 0.001:
		return false
	if p_fwd.normalized().dot(-attack_dir) < 0.18:
		return false
	player.notify_parry_success()
	guard_active = false
	state = State.STAGGER
	_state_timer = 1.15 if not is_boss else 0.85
	_tele_light.light_energy = 0.0
	velocity -= attack_dir * (3.0 if is_boss else 7.5)
	if combat_manager:
		combat_manager._trigger_hitstop(0.055)
		combat_manager.spawn_spark_burst(global_position + Vector3(0, float(_cfg.height) * 0.55, 0), -attack_dir, Color(1.0, 0.88, 0.30), 28, 0.38)
	return true


func _aim_at_player(origin: Vector3, proj_speed: float, y_off: float = 1.15) -> Vector3:
	var tgt := player.global_position + Vector3(0, y_off, 0)
	var lead := MenuUI.get_lead_factor()
	if lead > 0.01 and proj_speed > 1.0:
		var t_flight := clampf(origin.distance_to(tgt) / proj_speed, 0.0, 0.75)
		var p_hvel := Vector3(player.velocity.x, 0.0, player.velocity.z)
		tgt += p_hvel * (t_flight * lead)
	return (tgt - origin).normalized()


func _execute_attack(dist: float, dir: Vector3) -> void:
	var dmg: float = float(_cfg.damage) * MenuUI.get_damage_scale()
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
				if dist <= 4.2 and player and absf(player.global_position.y - global_position.y) < 2.6 and _has_line_of_sight():
					if not _try_player_melee_parry(dir):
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
							pr.source_node = self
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
						pr.source_node = self
						pr.make_destructible(18.0)
				if combat_audio:
					combat_audio.play_3d("astral_cast", origin, 0.10, 0.2)
				return

			_:
				# Level 1 Pit Fiend & Level 5 Malakor, the Ashen Overlord
				var is_final := (boss_role == "malakor" or archetype == Archetype.ASHEN_OVERLORD)
				if dist <= (5.0 if is_final else 4.3):
					if player and absf(player.global_position.y - global_position.y) < 2.8 and _has_line_of_sight():
						if not _try_player_melee_parry(dir):
							player.take_damage(dmg, dir)
					if combat_manager:
						combat_manager.spawn_spark_burst(global_position + dir * 1.8 + Vector3(0, 0.4, 0), Vector3.UP, Color(1.0, 0.28, 0.05), 32 if is_final else 24, 0.5)
						if is_final:
							combat_manager.spawn_shockwave_ring(global_position, 15.0, 12.5 * proj_scale, dmg * 0.72, Color(1.0, 0.22, 0.08))
					if combat_audio:
						combat_audio.play_3d("mortar_explode", global_position, 0.12, 0.5)
				else:
					var origin := global_position + Vector3(0, 2.3 if is_final else 1.9, 0) + dir * 0.9
					var p_spd: float = float(_cfg.get("proj_spd", 18.0)) * proj_scale
					var aim := _aim_at_player(origin, p_spd, 1.1)
					var spread_angles := [-0.16, 0.0, 0.16]
					if is_final and hp < max_hp * 0.35:
						spread_angles = [-0.36, -0.24, -0.12, 0.0, 0.12, 0.24, 0.36]
						if combat_manager:
							combat_manager.spawn_shockwave_ring(global_position, 16.0, 13.0 * proj_scale, dmg * 0.65, Color(1.0, 0.18, 0.08))
					elif hp < max_hp * (0.65 if is_final else 0.50):
						spread_angles = [-0.24, -0.12, 0.0, 0.12, 0.24]
					var p_col: Color = Color(_cfg.get("proj_col", Color(1.0, 0.32, 0.06)))
					for ang in spread_angles:
						var v := aim.rotated(Vector3.UP, ang) * p_spd
						if combat_manager:
							var pr := combat_manager.spawn_projectile(origin, v, dmg * 0.65, false, p_col, 0.0, 2.4, false, 0.22)
							pr.source_node = self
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
		var p_spd := float(_cfg.proj_spd) * proj_scale
		var aim := _aim_at_player(origin, p_spd, 1.15)
		if combat_manager:
			var pr := combat_manager.spawn_projectile(
				origin, aim * p_spd, dmg, false,
				Color(_cfg.proj_col), 0.0, 0.0, bool(_cfg.proj_bolt), 0.14
			)
			pr.source_node = self
		if combat_audio:
			combat_audio.play_3d("crossbow_twang" if bool(_cfg.proj_bolt) else "mortar_launch", origin, 0.12, -2.0)
	else:
		# Melee strike / lunge (requires clear LOS, vertical reach & front facing; parryable!)
		velocity += dir * (8.5 if archetype == Archetype.CRYPT_HOUND else 4.5)
		var facing_ok := (-global_transform.basis.z).dot(dir) > 0.20
		if dist <= float(_cfg.range) + 0.85 and player and facing_ok and absf(player.global_position.y - global_position.y) < 2.2 and _has_line_of_sight():
			if not _try_player_melee_parry(dir):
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


func _animate_bip01_limbs(delta: float, h_speed: float, aim_yaw_diff: float = 0.0) -> void:
	var max_spd := maxf(1.5, float(_cfg.speed))
	var target_blend := clampf(h_speed / max_spd, 0.0, 1.0) if h_speed > 0.15 else 0.0
	_run_blend = lerpf(_run_blend, target_blend, clampf(delta * 10.0, 0.0, 1.0))
	_stride_phase += h_speed * delta * 2.05

	var s := sin(_stride_phase)
	var c := cos(_stride_phase)
	var rate := clampf(delta * 14.0, 0.0, 1.0)

	# Full-body vertical stride bob & subtle lateral sway around grounded _bip_base_y
	if _model_root != null:
		var bob_y := (absf(s) - 0.35) * 0.062 * _run_blend
		var sway_x := c * 0.032 * _run_blend
		_model_root.position.y = lerpf(_model_root.position.y, _bip_base_y + bob_y, rate)
		_model_root.position.x = lerpf(_model_root.position.x, sway_x, rate)

	var is_archer := (archetype == Archetype.BONE_ARCHER)

	# 1. Spine, Neck & Head
	var hunch := (0.08 + 0.08 * _run_blend if is_archer else 0.10 + 0.07 * _run_blend) + sin(_anim_t * 2.1) * 0.015
	var spine_yaw := -s * 0.14 * _run_blend
	if is_archer:
		if state == State.TELEGRAPH:
			var draw_t := clampf(1.0 - _state_timer / maxf(0.05, _telegraph_total), 0.0, 1.0)
			hunch = 0.05
			# Negative Y yaw turns LEFT shoulder FORWARD (+Z) toward target and RIGHT shoulder BACK (-Z)
			spine_yaw = lerpf(-0.28, -0.64, draw_t)
		elif state == State.ATTACK:
			hunch = 0.08
			spine_yaw = -0.48
		elif state == State.STAGGER:
			hunch = -0.18
			spine_yaw = 0.22
	else:
		if state == State.TELEGRAPH:
			var wt := clampf(1.0 - _state_timer / maxf(0.05, _telegraph_total), 0.0, 1.0)
			hunch = lerpf(0.08, -0.08, wt)
			spine_yaw = lerpf(0.0, -0.38, wt)
		elif state == State.ATTACK:
			hunch = 0.24
			spine_yaw = 0.44
		elif state == State.STAGGER:
			hunch = -0.18
			spine_yaw = -0.22

	var head_pitch := -hunch * 0.60
	var head_yaw := -spine_yaw * (0.85 if is_archer else 0.45)
	if player != null and state != State.DORMANT:
		var dy := clampf((player.global_position.y + 1.3 - (global_position.y + float(_cfg.height) * 0.8)) * 0.12, -0.30, 0.30)
		head_pitch -= dy
		head_yaw += clampf(aim_yaw_diff * 0.55, -0.50, 0.50)

	_lerp_bip_bone("Bip01_Pelvis", Vector3(0.04 * _run_blend, s * 0.08 * _run_blend, s * 0.04 * _run_blend), rate)
	_lerp_bip_bone("Bip01_Spine", Vector3(hunch * 0.45, spine_yaw * 0.35, 0.02), rate)
	_lerp_bip_bone("Bip01_Spine1", Vector3(hunch * 0.55, spine_yaw * 0.35, 0.0), rate)
	_lerp_bip_bone("Bip01_Spine2", Vector3(hunch * 0.65, spine_yaw * 0.30, 0.0), rate)
	_lerp_bip_bone("Bip01_Neck1", Vector3(-hunch * 0.50, head_yaw * 0.35, 0.04), rate)
	_lerp_bip_bone("Bip01_Head1", Vector3(head_pitch, head_yaw * 0.65, (0.04 if is_archer else 0.12) + sin(_anim_t * 1.85) * 0.04), rate)

	# 2. Articulated 3-joint Legs (blended between combat stance and running cycle)
	for is_left in [true, false]:
		var p := _stride_phase + (0.0 if is_left else PI)
		var sp := sin(p)
		var cp := cos(p)
		var hip_run := sp * 0.62 + 0.08
		var knee_run := maxf(0.0, cp) * 0.85 + maxf(0.0, -sp) * 0.22 + 0.14
		var foot_run := clampf(hip_run - knee_run, -0.35, 0.35)

		var hip_idle := (0.28 if is_left else -0.22) if is_archer else (0.22 if is_left else -0.14)
		var knee_idle := 0.26 if is_left else 0.22
		var foot_idle := -0.04 if is_left else -0.18

		var hip_t := lerpf(hip_idle, hip_run, _run_blend)
		var knee_t := lerpf(knee_idle, knee_run, _run_blend)
		var foot_t := lerpf(foot_idle, foot_run, _run_blend)

		var pre := "Bip01_L_" if is_left else "Bip01_R_"
		_lerp_bip_bone(pre + "Thigh", Vector3(-hip_t, (0.08 if is_left else -0.10) * (1.0 - _run_blend), 0.0), rate)
		_lerp_bip_bone(pre + "Calf", Vector3(knee_t, 0.0, 0.0), rate)
		_lerp_bip_bone(pre + "Foot", Vector3(foot_t, 0.0, 0.0), rate)

	if is_archer:
		# 3A. Archer Bow Arm (Left) + Draw Arm (Right)
		var l_arm := Vector3(-0.48 + s * 0.16 * _run_blend, -0.26, -0.34)
		var l_fore := Vector3(-0.28, -0.12, 0.0)
		var r_arm := Vector3(-0.28 - s * 0.20 * _run_blend, 0.12, 0.26)
		var r_fore := Vector3(-0.42, 0.22, 0.0)
		if state == State.TELEGRAPH:
			var draw_t := clampf(1.0 - _state_timer / maxf(0.05, _telegraph_total), 0.0, 1.0)
			# Extend left bow arm straight forward (+Z) at shoulder/eye level
			l_arm = Vector3(-1.64, -0.14, -0.56)
			l_fore = Vector3(-0.06, 0.0, 0.0)
			# Pull right draw hand back to cheek/jaw along horizontal firing line
			r_arm = Vector3(lerpf(-0.92, -1.18, draw_t), lerpf(-0.18, -0.78, draw_t), lerpf(0.28, 0.48, draw_t))
			r_fore = Vector3(lerpf(-0.55, -0.75, draw_t), lerpf(0.45, 1.38, draw_t), 0.0)
		elif state == State.ATTACK:
			# Snappy release follow-through
			l_arm = Vector3(-1.68, -0.10, -0.54)
			l_fore = Vector3(-0.04, 0.0, 0.0)
			r_arm = Vector3(-1.08, -0.96, 0.56)
			r_fore = Vector3(-0.68, 1.10, 0.0)
		elif state == State.STAGGER:
			l_arm = Vector3(-0.40, 0.25, -0.30)
			l_fore = Vector3(-0.30, -0.25, 0.0)
			r_arm = Vector3(-0.85, -0.45, 0.20)
			r_fore = Vector3(-0.25, 0.10, 0.0)

		_lerp_bip_bone("Bip01_L_UpperArm", l_arm, rate)
		_lerp_bip_bone("Bip01_L_Forearm", l_fore, rate)
		_lerp_bip_bone("Bip01_R_UpperArm", r_arm, rate)
		_lerp_bip_bone("Bip01_R_Forearm", r_fore, rate)

		# Align bow stave upright facing forward toward target, and aim arrow straight from draw hand to bow
		var enemy_fwd := -global_transform.basis.z.normalized()
		if _bip_bow_node != null:
			var bow_up := (Vector3.UP + global_transform.basis.x * 0.18).normalized()
			var bow_z := enemy_fwd
			var bow_x := bow_up.cross(bow_z).normalized()
			bow_up = bow_z.cross(bow_x).normalized()
			var target_basis := Basis(bow_x, bow_up, bow_z)
			_bip_bow_node.global_basis = target_basis.scaled(Vector3.ONE)
		if _bip_arrow_node != null:
			_bip_arrow_node.visible = (state != State.ATTACK)
			if _bip_arrow_node.visible:
				var aim_dir := enemy_fwd
				if state == State.TELEGRAPH and _bip_bow_node != null:
					var to_bow := _bip_bow_node.global_position - _bip_arrow_node.global_position
					if to_bow.length() > 0.12:
						aim_dir = to_bow.normalized()
				# Arrow mesh points along its local +Y axis
				var arr_y := aim_dir
				var ref_up := Vector3.UP if absf(arr_y.y) < 0.95 else Vector3.RIGHT
				var arr_x := ref_up.cross(arr_y).normalized()
				var arr_z := arr_x.cross(arr_y).normalized()
				_bip_arrow_node.global_basis = Basis(arr_x, arr_y, arr_z)
	else:
		# 3B. Warrior Sword Arm (Right) + Shield Arm (Left)
		var r_arm := Vector3(-0.38 - s * 0.38 * _run_blend, -0.18, -0.16)
		var r_fore := Vector3(-0.52 + s * 0.16 * _run_blend, 0.22, 0.0)
		if state == State.TELEGRAPH:
			var wt := clampf(1.0 - _state_timer / maxf(0.05, _telegraph_total), 0.0, 1.0)
			r_arm = Vector3(lerpf(-0.38, -2.15, wt), lerpf(-0.18, -0.45, wt), lerpf(-0.16, 0.25, wt))
			r_fore = Vector3(lerpf(-0.52, -0.78, wt), 0.22, 0.0)
		elif state == State.ATTACK:
			r_arm = Vector3(0.24, 0.54, -0.25)
			r_fore = Vector3(-0.18, 0.22, 0.0)
		elif state == State.STAGGER:
			r_arm = Vector3(-0.85, -0.45, 0.20)
			r_fore = Vector3(-0.25, 0.10, 0.0)

		_lerp_bip_bone("Bip01_R_UpperArm", r_arm, rate)
		_lerp_bip_bone("Bip01_R_Forearm", r_fore, rate)

		var l_arm := Vector3(-0.52 + s * 0.18 * _run_blend, 0.34, 0.22)
		var l_fore := Vector3(-0.78, -0.68, 0.0)
		if state == State.TELEGRAPH:
			l_arm = Vector3(-0.68, 0.42, 0.24)
			l_fore = Vector3(-0.82, -0.85, 0.0)
		elif state == State.STAGGER:
			l_arm = Vector3(-0.40, -0.25, 0.30)
			l_fore = Vector3(-0.30, -0.25, 0.0)

		_lerp_bip_bone("Bip01_L_UpperArm", l_arm, rate)
		_lerp_bip_bone("Bip01_L_Forearm", l_fore, rate)


func _animate_limbs(delta: float, h_speed: float, aim_yaw_diff: float = 0.0) -> void:
	if _bip_skel != null:
		_animate_bip01_limbs(delta, h_speed, aim_yaw_diff)
		return
	if _quad_skel != null:
		_animate_quad_limbs(delta, h_speed, aim_yaw_diff)
		return
	if _demon_skel != null:
		_animate_demon_limbs(delta, h_speed, aim_yaw_diff)
		return
	if _imp_skel != null:
		_animate_imp_limbs(delta, h_speed, aim_yaw_diff)
		return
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
		var bob_amp := 0.068 if (archetype == Archetype.BONE_ARCHER or archetype == Archetype.SKELETON_WARRIOR) else 0.035
		var bob_y := (absf(sin(_stride_phase)) - 0.35) * bob_amp * _run_blend
		if archetype == Archetype.BONE_ARCHER and (state == State.TELEGRAPH or state == State.ATTACK):
			bob_y -= 0.042
		var sway_x := cos(_stride_phase) * (0.036 if archetype == Archetype.SKELETON_WARRIOR else 0.030) * _run_blend if (archetype == Archetype.BONE_ARCHER or archetype == Archetype.SKELETON_WARRIOR) else 0.0
		_model_root.position.y = lerpf(_model_root.position.y, bob_y, clampf(delta * 14.0, 0.0, 1.0))
		_model_root.position.x = lerpf(_model_root.position.x, sway_x, clampf(delta * 12.0, 0.0, 1.0))

	var torso_yaw_applied := 0.0
	if archetype == Archetype.SKELETON_WARRIOR:
		# Articulated horror swordsman: hunched predatory stalk, braced buckler, 2-joint heavy cleave
		var arm_r_x := -0.18 - sin(_stride_phase) * 0.42 * _run_blend
		var arm_r_y := -0.14
		var fore_r_x := -0.34 + sin(_stride_phase) * 0.18 * _run_blend
		var arm_l_x := -0.38 + sin(_stride_phase) * 0.20 * _run_blend
		var arm_l_y := 0.34
		var fore_l_x := -0.44

		if state == State.TELEGRAPH:
			var wind_t := clampf(1.0 - _state_timer / maxf(0.05, _telegraph_total), 0.0, 1.0)
			arm_r_x = lerpf(-0.35, -1.82, wind_t)
			arm_r_y = lerpf(-0.12, -0.42, wind_t)
			fore_r_x = lerpf(-0.30, -0.62, wind_t)
			arm_l_x = -0.58
			arm_l_y = 0.52
			fore_l_x = -0.55
		elif state == State.ATTACK:
			arm_r_x = 0.96
			arm_r_y = 0.46
			fore_r_x = 0.16
			arm_l_x = -0.22
			arm_l_y = 0.12
			fore_l_x = -0.28
		elif state == State.STAGGER:
			arm_r_x = -0.75
			arm_r_y = -0.35
			fore_r_x = -0.18
			arm_l_x = -0.55
			arm_l_y = -0.28
			fore_l_x = -0.20

		var arate := clampf(delta * 15.0, 0.0, 1.0)
		if _limbs.has("ArmR"):
			_limbs["ArmR"].rotation.x = lerpf(_limbs["ArmR"].rotation.x, arm_r_x, arate)
			_limbs["ArmR"].rotation.y = lerpf(_limbs["ArmR"].rotation.y, arm_r_y, arate)
		if _limbs.has("ForearmR"):
			_limbs["ForearmR"].rotation.x = lerpf(_limbs["ForearmR"].rotation.x, fore_r_x, arate)
		if _limbs.has("ArmL"):
			_limbs["ArmL"].rotation.x = lerpf(_limbs["ArmL"].rotation.x, arm_l_x, arate)
			_limbs["ArmL"].rotation.y = lerpf(_limbs["ArmL"].rotation.y, arm_l_y, arate)
		if _limbs.has("ForearmL"):
			_limbs["ForearmL"].rotation.x = lerpf(_limbs["ForearmL"].rotation.x, fore_l_x, arate)

		if _limbs.has("Torso"):
			var breathe := sin(_anim_t * 2.1) * 0.032
			var tilt := -0.22 if state == State.STAGGER else (0.36 if state == State.ATTACK else (-0.12 if state == State.TELEGRAPH else (0.16 + 0.14 * _run_blend + breathe)))
			var tyaw := -0.36 if state == State.TELEGRAPH else (0.42 if state == State.ATTACK else (-sin(_stride_phase) * 0.18 * _run_blend + 0.08))
			var troll := sin(_stride_phase) * 0.075 * _run_blend + 0.04
			var trate := clampf(delta * 12.0, 0.0, 1.0)
			_limbs["Torso"].rotation.x = lerpf(_limbs["Torso"].rotation.x, tilt, trate)
			_limbs["Torso"].rotation.y = lerpf(_limbs["Torso"].rotation.y, tyaw, trate)
			_limbs["Torso"].rotation.z = lerpf(_limbs["Torso"].rotation.z, troll, trate)
			torso_yaw_applied = _limbs["Torso"].rotation.y
	elif archetype == Archetype.ASHEN_ACOLYTE:
		# Hovering Abbadon wraith: eerie float bob, billowing tattered robes, outstretched spell-casting thrust
		var rate := clampf(delta * 10.0, 0.0, 1.0)
		if _model_root != null:
			var hover_y := sin(_anim_t * 2.4) * 0.09 + 0.04
			var drift_x := cos(_anim_t * 1.5) * 0.045
			_model_root.position.y = lerpf(_model_root.position.y, hover_y, rate)
			_model_root.position.x = lerpf(_model_root.position.x, drift_x, rate)
		if _limbs.has("Torso"):
			var t_pitch := 0.16 * _run_blend + sin(_anim_t * 2.1) * 0.035
			var t_roll := cos(_anim_t * 1.6) * 0.055
			if state == State.TELEGRAPH:
				t_pitch = -0.14
			elif state == State.ATTACK:
				t_pitch = 0.24
			elif state == State.STAGGER:
				t_pitch = -0.26
			_limbs["Torso"].rotation.x = lerpf(_limbs["Torso"].rotation.x, t_pitch, rate)
			_limbs["Torso"].rotation.z = lerpf(_limbs["Torso"].rotation.z, t_roll, rate)
		if _limbs.has("ArmR"):
			var cast_x := sin(_anim_t * 2.6) * 0.08
			var cast_z := 0.0
			if state == State.TELEGRAPH:
				cast_x = -0.42 + sin(_anim_t * 18.0) * 0.05
				cast_z = 0.10
			elif state == State.ATTACK:
				cast_x = 0.36
			elif state == State.STAGGER:
				cast_x = -0.55
			_limbs["ArmR"].rotation.x = lerpf(_limbs["ArmR"].rotation.x, cast_x, clampf(delta * 14.0, 0.0, 1.0))
			_limbs["ArmR"].rotation.z = lerpf(_limbs["ArmR"].rotation.z, cast_z, clampf(delta * 14.0, 0.0, 1.0))
		if _limbs.has("Tail"):
			var robe_x := 0.18 * _run_blend + sin(_anim_t * 3.2) * 0.08
			var robe_z := cos(_anim_t * 2.5) * 0.07
			_limbs["Tail"].rotation.x = lerpf(_limbs["Tail"].rotation.x, robe_x, rate)
			_limbs["Tail"].rotation.z = lerpf(_limbs["Tail"].rotation.z, robe_z, rate)
	elif archetype == Archetype.BONE_ARCHER:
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
		elif archetype == Archetype.SKELETON_WARRIOR:
			var hyaw := clampf(aim_yaw_diff - torso_yaw_applied, -0.60, 0.60)
			# Uncanny off-kilter skeletal head cant + subtle twitch
			var cant := 0.14 + sin(_anim_t * 1.85) * 0.055 + sin(_anim_t * 11.3) * 0.015
			head_node.rotation.y = lerpf(head_node.rotation.y, hyaw, clampf(delta * 10.0, 0.0, 1.0))
			head_node.rotation.z = lerpf(head_node.rotation.z, cant, clampf(delta * 9.0, 0.0, 1.0))

	if _limbs.has("Jaw") and archetype == Archetype.SKELETON_WARRIOR:
		var jaw_node: Node3D = _limbs["Jaw"]
		var jaw_open := 0.07 + absf(sin(_anim_t * 2.6)) * 0.04
		if state == State.TELEGRAPH:
			jaw_open = 0.42 + sin(_anim_t * 28.0) * 0.08
		elif state == State.ATTACK:
			jaw_open = 0.52
		elif state == State.STAGGER:
			jaw_open = 0.34
		jaw_node.rotation.x = lerpf(jaw_node.rotation.x, jaw_open, clampf(delta * 18.0, 0.0, 1.0))
