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
	Vector3(0.36, -0.54, -0.48), # Mace: pivoted at lower grip/wrist so handle stays anchored bottom-right
	Vector3(0.24, -0.20, -0.46), # Big Iron .44 Revolver
	Vector3(0.24, -0.22, -0.44), # Sawed-Off Double-Barrel Shotgun
	Vector3(0.22, -0.22, -0.48), # Sechs Ender Heavy Crossbow
	Vector3(0.28, -0.22, -0.42), # BFG (RPG-7 Launcher)
	Vector3(0.24, -0.22, -0.46), # MAT-49 SMG
	Vector3(0.30, -0.28, -0.46), # Magma Staff
]

const WEAPON_REST_ROT := [
	Vector3(-0.22, -0.10, 0.14),
	Vector3(0.02, 0.06, -0.02),
	Vector3(0.0, 0.03, 0.0),
	Vector3(0.0, 0.02, 0.0),
	Vector3(0.04, 0.03, 0.0),
	Vector3(0.02, 0.04, 0.0),
	Vector3(0.05, 0.04, -0.04),
]

const WEAPON_ADS_POS := [
	Vector3(0.36, -0.54, -0.48),
	Vector3(0.0, -0.095, -0.38), # Big Iron .44 centered iron sights
	Vector3(0.24, -0.22, -0.44),
	Vector3(0.0, -0.145, -0.38), # Crossbow marksman sight alignment
	Vector3(0.0, -0.115, -0.34), # BFG (RPG-7) iron-sight optical zoom
	Vector3(0.0, -0.145, -0.40), # MAT-49 SMG braced shoulder sights
	Vector3(0.30, -0.28, -0.46),
]

const WEAPON_ADS_ROT := [
	Vector3(-0.22, -0.10, 0.14),
	Vector3(0.0, 0.0, 0.0),
	Vector3(0.0, 0.03, 0.0),
	Vector3(0.0, 0.0, 0.0),
	Vector3(0.0, 0.0, 0.0), # BFG (RPG-7) centered ADS
	Vector3(0.0, 0.0, 0.0),
	Vector3(0.05, 0.04, -0.04),
]

const VIEWMODEL_SCALE := 0.18 # Keeps weapon strictly inside 0.42m player capsule (zero wall clipping, pixel-identical perspective)

const WEAPON_MUZZLE_OFFSETS := [
	Vector3(0.20, -0.18, -0.68), # Mace
	Vector3(0.22, -0.14, -0.94), # Big Iron .44 Revolver
	Vector3(0.18, -0.16, -0.84), # Shotgun
	Vector3(0.16, -0.15, -0.82), # Crossbow
	Vector3(0.20, -0.18, -0.82), # Mortar
	Vector3(0.21, -0.17, -0.88), # Machine Gun
	Vector3(0.20, -0.14, -0.84), # Astral Staff
]

var _models: Array[Node3D] = []
var _dual_left_models: Dictionary = {}
var _dual_active: bool = false
var _katana_active: bool = false
var _mace_mesh_node: Node3D = null
var _katana_mesh_node: Node3D = null
var _recoil_left_t: float = 0.0
var _muzzle_flash_left: Node3D
var _vm_pivot: Node3D
var _muzzle_flash: Node3D
var _muzzle_flash_mat: StandardMaterial3D
var _smoke_wisps: Array[Dictionary] = []
var _smoke_tex: ImageTexture = null
var _rev_cyl: Node3D = null
var _rev_cyl_target_z: float = 0.0
var _rev_anim_player: AnimationPlayer = null
var _rev_left_anim_player: AnimationPlayer = null
var _rev_reload_end_played: bool = false
var _sg_skel: Skeleton3D = null
var _sg_reloader_bone: int = -1
var _sg_trigger_bone: int = -1
var _sg_hammer_bone: int = -1
var _sg_reloader_rest: Quaternion = Quaternion.IDENTITY
var _sg_trigger_rest: Quaternion = Quaternion.IDENTITY
var _sg_hammer_rest: Quaternion = Quaternion.IDENTITY
var _xbow_bolt: Node3D = null
var _xbow_anim_player: AnimationPlayer = null
var _bfg_rocket: Node3D = null
var _bfg_rocket_seated_pos := Vector3(0.0, 8.10, 15.63)
var _bfg_has_ammo: bool = true
var _mg_heat_mat: StandardMaterial3D = null
var _mg_heat: float = 0.0
var _staff_ring: Node3D = null
var _active_idx: int = 1
var _muzzle_light: OmniLight3D
var _muzzle_timer: float = 0.0

var _sway: Vector2 = Vector2.ZERO
var _bob_t: float = 0.0
var _recoil_t: float = 0.0
var _equip_t: float = 0.0
var _reload_timer: float = 0.0
var _reload_dur: float = 0.0
var _parry_timer: float = 0.0
var _parry_dur: float = 0.0
var _mace_combo: int = 0
var _land_dip: float = 0.0
var _sprint_blend: float = 0.0
var _slide_blend: float = 0.0
var _crouch_blend: float = 0.0


func _ready() -> void:
	_vm_pivot = Node3D.new()
	_vm_pivot.name = "ViewmodelNearSpace"
	_vm_pivot.scale = Vector3.ONE * VIEWMODEL_SCALE
	add_child(_vm_pivot)

	_smoke_tex = TorchFX.create_soft_particle_tex()
	for i in WEAPON_PATHS.size():
		var holder := Node3D.new()
		holder.name = "WeaponSlot_%d" % i
		var scene := load(WEAPON_PATHS[i]) as PackedScene
		if scene:
			var inst := scene.instantiate() as Node3D
			_disable_shadows_recursive(inst)
			_apply_weapon_pbr_recursive(inst)
			if i == PlayerExplorer.WeaponId.MACE:
				# Shift mesh up so slot origin is at the lower hand grip/wrist (natural physical pivot)
				inst.position = Vector3(0.0, 0.26, 0.0)
				_mace_mesh_node = inst
				# Also mount Crimson Katana inside Slot 0 (toggled via Right-Click!)
				var kpath := "res://assets/models/weapons/weapon_katana.glb"
				if ResourceLoader.exists(kpath):
					var kscene := load(kpath) as PackedScene
					if kscene:
						var kinst := kscene.instantiate() as Node3D
						_disable_shadows_recursive(kinst)
						# Stand blade upright (+X -> +Y), orient red cutting edge downward/forward, pitch forward & pull handle closer so tip is clearly visible
						kinst.rotation = Vector3(-0.58, 0.0, PI * 0.5)
						kinst.scale = Vector3.ONE * 0.046
						kinst.position = Vector3(-0.04, 0.16, 0.24)
						kinst.visible = false
						holder.add_child(kinst)
						_katana_mesh_node = kinst
			elif i == PlayerExplorer.WeaponId.REVOLVER:
				# Big Iron .44 GLB skinned pose points along +Z with +Y up; yaw 180 deg to point -Z forward
				inst.rotation = Vector3(0.0, PI, 0.0)
				inst.scale = Vector3.ONE * 1.42
				inst.position = Vector3(0.0, 0.052, 0.0)
				_rev_anim_player = _find_animation_player(inst)
				if _rev_anim_player and _rev_anim_player.has_animation("Cocked"):
					_rev_anim_player.play("Cocked")
			elif i == PlayerExplorer.WeaponId.SHOTGUN:
				# Sawed-Off Double-Barrel GLB already faces -Z with +Y up; scale for chunky boomer-shooter silhouette
				inst.scale = Vector3.ONE * 1.55
				inst.position = Vector3(0.0, 0.02, 0.0)
				_sg_skel = _find_skeleton(inst)
				if _sg_skel:
					_sg_reloader_bone = _sg_skel.find_bone("reloader_0")
					_sg_trigger_bone = _sg_skel.find_bone("trigger_1")
					_sg_hammer_bone = _sg_skel.find_bone("hammer_2")
					if _sg_reloader_bone >= 0:
						_sg_reloader_rest = _sg_skel.get_bone_rest(_sg_reloader_bone).basis.get_rotation_quaternion()
					if _sg_trigger_bone >= 0:
						_sg_trigger_rest = _sg_skel.get_bone_rest(_sg_trigger_bone).basis.get_rotation_quaternion()
					if _sg_hammer_bone >= 0:
						_sg_hammer_rest = _sg_skel.get_bone_rest(_sg_hammer_bone).basis.get_rotation_quaternion()
			elif i == PlayerExplorer.WeaponId.CROSSBOW:
				# Sechs Ender Heavy Crossbow: limbs point along +X, +Y up -> yaw +90 deg to point -Z forward
				inst.rotation = Vector3(0.0, PI * 0.5, 0.0)
				inst.scale = Vector3.ONE * 0.017
				inst.position = Vector3(0.0, 0.04, -0.05)
				_xbow_anim_player = _find_animation_player(inst)
				if _xbow_anim_player:
					_xbow_anim_player.stop()
			elif i == PlayerExplorer.WeaponId.MORTAR:
				# BFG (RPG-7): front muzzle points along +Z, +Y up -> yaw 180 deg to point -Z forward
				inst.rotation = Vector3(0.0, PI, 0.0)
				inst.scale = Vector3.ONE * 1.95
				inst.position = Vector3(0.0, -0.14, -0.08)
				_bfg_rocket = inst.find_child("rocket", true, false) as Node3D
				if _bfg_rocket:
					_bfg_rocket.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
					_bfg_rocket.position = _bfg_rocket_seated_pos
			elif i == PlayerExplorer.WeaponId.MACHINEGUN:
				# MAT-49 SMG: barrel & shroud point along +Z, +Y up -> yaw 180 deg to point -Z forward
				inst.rotation = Vector3(0.0, PI, 0.0)
				inst.scale = Vector3.ONE * 1.05
				inst.position = Vector3(0.0, -0.04, -0.04)
			elif i == PlayerExplorer.WeaponId.ASTRAL_STAFF:
				# Magma Staff: ornate head lies along -X -> roll -90 deg so head stands +Y up, lean slightly forward
				inst.rotation = Vector3(-0.30, 0.0, -PI * 0.5)
				inst.scale = Vector3.ONE * 0.62
				inst.position = Vector3(0.0, -0.08, -0.12)
			holder.add_child(inst)
		# Classic boomer-shooter weapon-only silhouette across the full PBR arsenal (no blocky procedural gauntlets)
		_attach_weapon_subparts(holder, i)
		holder.visible = (i == _active_idx)
		_vm_pivot.add_child(holder)
		_models.append(holder)

	_build_muzzle_flash()
	# Build mirrored left-hand Akimbo models (Revolver & SMG) + left muzzle flash
	for dw_id in [PlayerExplorer.WeaponId.REVOLVER, PlayerExplorer.WeaponId.MACHINEGUN]:
		var lholder := Node3D.new()
		lholder.name = "DualLeftSlot_%d" % dw_id
		var lscene := load(WEAPON_PATHS[dw_id]) as PackedScene
		if lscene:
			var linst := lscene.instantiate() as Node3D
			_disable_shadows_recursive(linst)
			_apply_weapon_pbr_recursive(linst)
			if dw_id == PlayerExplorer.WeaponId.REVOLVER:
				linst.rotation = Vector3(0.0, PI, 0.0)
				linst.scale = Vector3(-1.42, 1.42, 1.42)
				linst.position = Vector3(0.0, 0.052, 0.0)
				_rev_left_anim_player = _find_animation_player(linst)
				if _rev_left_anim_player and _rev_left_anim_player.has_animation("Cocked"):
					_rev_left_anim_player.play("Cocked")
			elif dw_id == PlayerExplorer.WeaponId.MACHINEGUN:
				linst.rotation = Vector3(0.0, PI, 0.0)
				linst.scale = Vector3(-1.05, 1.05, 1.05)
				linst.position = Vector3(0.0, -0.04, -0.04)
			lholder.add_child(linst)
		lholder.visible = false
		_vm_pivot.add_child(lholder)
		_dual_left_models[dw_id] = lholder
	if _muzzle_flash != null:
		_muzzle_flash_left = _muzzle_flash.duplicate() as Node3D
		_muzzle_flash_left.visible = false
		_vm_pivot.add_child(_muzzle_flash_left)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.position = Vector3(0.18, -0.14, -0.65)
	_muzzle_light.omni_range = 7.5
	_muzzle_light.light_energy = 0.0
	_muzzle_light.shadow_enabled = false
	add_child(_muzzle_light)


func _attach_fps_gauntlet(holder: Node3D, wid: int) -> void:
	# Stylized dark-iron armored forearm + tactical leather gripping glove inside near-space
	var sleeve_mat := StandardMaterial3D.new()
	sleeve_mat.albedo_color = Color(0.11, 0.11, 0.13)
	sleeve_mat.roughness = 0.78
	sleeve_mat.metallic = 0.15

	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color(0.24, 0.25, 0.29)
	iron_mat.metallic = 0.85
	iron_mat.roughness = 0.36

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.68, 0.52, 0.24)
	trim_mat.metallic = 0.88
	trim_mat.roughness = 0.32

	var arm_root := Node3D.new()
	arm_root.name = "FPSGauntlet"
	# Primary right-hand forearm angling smoothly into the weapon grip
	var arm := MeshInstance3D.new()
	var ac := CylinderMesh.new()
	ac.top_radius = 0.042
	ac.bottom_radius = 0.056
	ac.height = 0.44
	ac.radial_segments = 10
	arm.mesh = ac
	arm.material_override = sleeve_mat
	arm.position = Vector3(0.05, -0.15, 0.26)
	arm.rotation = Vector3(1.18, -0.18, -0.14)
	arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arm_root.add_child(arm)

	# Armored iron vambrace guard + brass cuff ring
	var vamb := MeshInstance3D.new()
	var vc := CylinderMesh.new()
	vc.top_radius = 0.047
	vc.bottom_radius = 0.055
	vc.height = 0.20
	vc.radial_segments = 10
	vamb.mesh = vc
	vamb.material_override = iron_mat
	vamb.position = Vector3(0.036, -0.11, 0.17)
	vamb.rotation = Vector3(1.18, -0.18, -0.14)
	vamb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arm_root.add_child(vamb)

	var cuff := MeshInstance3D.new()
	var cr := CylinderMesh.new()
	cr.top_radius = 0.051
	cr.bottom_radius = 0.051
	cr.height = 0.025
	cr.radial_segments = 10
	cuff.mesh = cr
	cuff.material_override = trim_mat
	cuff.position = Vector3(0.025, -0.075, 0.09)
	cuff.rotation = Vector3(1.18, -0.18, -0.14)
	cuff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arm_root.add_child(cuff)

	# Gripping armored hand & knuckle plate
	var hand := MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(0.088, 0.075, 0.105)
	hand.mesh = hb
	hand.material_override = iron_mat
	hand.position = Vector3(0.015, -0.055, 0.035)
	hand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arm_root.add_child(hand)

	# Two-handed off-hand support gauntlet for Shotgun, Crossbow, Mortar & Machine Gun
	if wid in [PlayerExplorer.WeaponId.SHOTGUN, PlayerExplorer.WeaponId.CROSSBOW, PlayerExplorer.WeaponId.MORTAR, PlayerExplorer.WeaponId.MACHINEGUN]:
		var l_arm := MeshInstance3D.new()
		l_arm.mesh = ac
		l_arm.material_override = sleeve_mat
		l_arm.position = Vector3(-0.20, -0.18, -0.02)
		l_arm.rotation = Vector3(1.12, 0.58, 0.28)
		l_arm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arm_root.add_child(l_arm)

		var l_hand := MeshInstance3D.new()
		l_hand.mesh = hb
		l_hand.material_override = iron_mat
		l_hand.position = Vector3(-0.045, -0.075, -0.22)
		l_hand.rotation = Vector3(0.0, 0.35, 0.15)
		l_hand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arm_root.add_child(l_hand)

	holder.add_child(arm_root)


func _attach_weapon_subparts(holder: Node3D, wid: int) -> void:
	match wid:
		PlayerExplorer.WeaponId.REVOLVER:
			# Big Iron .44 GLB has its own sculpted & animated cylinder; only attach fallback drum if no rig
			if _rev_anim_player == null:
				var cyl := MeshInstance3D.new()
				var cm := CylinderMesh.new()
				cm.top_radius = 0.036
				cm.bottom_radius = 0.036
				cm.height = 0.075
				cm.radial_segments = 6
				cyl.mesh = cm
				var cmat := StandardMaterial3D.new()
				cmat.albedo_color = Color(0.76, 0.58, 0.24)
				cmat.metallic = 0.90
				cmat.roughness = 0.28
				cyl.material_override = cmat
				cyl.rotation.x = PI * 0.5
				cyl.position = Vector3(0.0, 0.028, -0.10)
				cyl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder.add_child(cyl)
				_rev_cyl = cyl
		PlayerExplorer.WeaponId.CROSSBOW:
			# Glowing ember bolt sitting on the bow rail (hides during reload)
			var bolt := MeshInstance3D.new()
			var bm := CylinderMesh.new()
			bm.top_radius = 0.008
			bm.bottom_radius = 0.012
			bm.height = 0.26
			bm.radial_segments = 6
			bolt.mesh = bm
			var bmat := StandardMaterial3D.new()
			bmat.albedo_color = Color(1.0, 0.52, 0.14)
			bmat.emission_enabled = true
			bmat.emission = Color(1.0, 0.44, 0.08)
			bmat.emission_energy_multiplier = 3.2
			bolt.material_override = bmat
			bolt.rotation.x = PI * 0.5
			bolt.position = Vector3(0.0, 0.055, -0.18)
			bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(bolt)
			_xbow_bolt = bolt
		PlayerExplorer.WeaponId.MACHINEGUN:
			# MAT-49 SMG uses its own sculpted stamped-steel PBR barrel shroud (no glowing procedural overlay)
			pass
		PlayerExplorer.WeaponId.ASTRAL_STAFF:
			# Magma Staff uses its own sculpted glowing PBR emissive head (no floating procedural halo ring)
			pass


func _spawn_barrel_smoke(muzzle_pos: Vector3) -> void:
	if DisplayServer.get_name() == "headless" or _smoke_tex == null:
		return
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.09, 0.09)
	mi.mesh = qm
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _smoke_tex
	mat.albedo_color = Color(0.75, 0.74, 0.78, 0.34)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vm_pivot.add_child(mi)
	mi.position = muzzle_pos + Vector3(randf_range(-0.02, 0.02), 0.02, 0.0)
	_smoke_wisps.append({"node": mi, "mat": mat, "ttl": 0.55, "max_ttl": 0.55, "drift": randf_range(-0.18, 0.18)})


func _build_muzzle_flash() -> void:
	_muzzle_flash = Node3D.new()
	_muzzle_flash.visible = false
	_vm_pivot.add_child(_muzzle_flash)

	_muzzle_flash_mat = StandardMaterial3D.new()
	_muzzle_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_muzzle_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_muzzle_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_muzzle_flash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_muzzle_flash_mat.albedo_color = Color(1.0, 0.85, 0.45, 0.95)
	_muzzle_flash_mat.albedo_texture = TorchFX.create_soft_particle_tex()

	# Crossed star-burst additive flash planes at barrel tip
	for a in [0.0, PI * 0.5]:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.32, 0.14)
		q.mesh = qm
		q.material_override = _muzzle_flash_mat
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.rotation = Vector3(0.0, PI * 0.5, a)
		q.position = Vector3(0.0, 0.0, -0.12)
		_muzzle_flash.add_child(q)
	var front := MeshInstance3D.new()
	var fm := QuadMesh.new()
	fm.size = Vector2(0.24, 0.24)
	front.mesh = fm
	front.material_override = _muzzle_flash_mat
	front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_muzzle_flash.add_child(front)


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var found := _find_animation_player(c)
		if found != null:
			return found
	return null


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var found := _find_skeleton(c)
		if found != null:
			return found
	return null


func _reset_shotgun_bones() -> void:
	if _sg_skel == null or not is_instance_valid(_sg_skel):
		return
	if _sg_reloader_bone >= 0:
		_sg_skel.set_bone_pose_rotation(_sg_reloader_bone, _sg_reloader_rest)
	if _sg_trigger_bone >= 0:
		_sg_skel.set_bone_pose_rotation(_sg_trigger_bone, _sg_trigger_rest)
	if _sg_hammer_bone >= 0:
		_sg_skel.set_bone_pose_rotation(_sg_hammer_bone, _sg_hammer_rest)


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
	sm.set_shader_parameter("rim_color", Color(0.52, 0.48, 0.44))
	sm.set_shader_parameter("rim_strength", 0.08)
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
	_sync_dual_visibility()
	_equip_t = 1.0
	_recoil_t = 0.0
	_recoil_left_t = 0.0
	_reload_timer = 0.0
	_reload_dur = 0.0
	_rev_reload_end_played = false
	if _rev_anim_player and is_instance_valid(_rev_anim_player) and _rev_anim_player.has_animation("Cocked"):
		_rev_anim_player.play("Cocked")
	_reset_shotgun_bones()


func set_dual_wield(enabled: bool) -> void:
	_dual_active = enabled
	_sync_dual_visibility()


func set_katana_mode(enabled: bool) -> void:
	var changed := (_katana_active != enabled)
	_katana_active = enabled
	if _mace_mesh_node and is_instance_valid(_mace_mesh_node):
		_mace_mesh_node.visible = not enabled
	if _katana_mesh_node and is_instance_valid(_katana_mesh_node):
		_katana_mesh_node.visible = enabled
	if changed and _active_idx == PlayerExplorer.WeaponId.MACE:
		_equip_t = 0.82
		_recoil_t = 0.0


func _sync_dual_visibility() -> void:
	for k in _dual_left_models:
		var ln: Node3D = _dual_left_models[k]
		if ln and is_instance_valid(ln):
			ln.visible = _dual_active and (int(k) == _active_idx)
	if _muzzle_flash_left and is_instance_valid(_muzzle_flash_left) and not _dual_active:
		_muzzle_flash_left.visible = false


func trigger_reload_anim(duration: float) -> void:
	_reload_dur = maxf(0.1, duration)
	_reload_timer = _reload_dur
	_rev_reload_end_played = false
	if _active_idx == PlayerExplorer.WeaponId.REVOLVER and _rev_anim_player and is_instance_valid(_rev_anim_player):
		if _rev_anim_player.has_animation("Reload Start"):
			var anim_len: float = maxf(0.1, _rev_anim_player.get_animation("Reload Start").length)
			var spd := anim_len / maxf(0.15, _reload_dur * 0.52)
			_rev_anim_player.play("Reload Start", -1.0, spd)
			if _dual_active and _rev_left_anim_player and is_instance_valid(_rev_left_anim_player) and _rev_left_anim_player.has_animation("Reload Start"):
				_rev_left_anim_player.play("Reload Start", -1.0, spd)


func cancel_reload_anim() -> void:
	_reload_timer = 0.0
	_reload_dur = 0.0
	_rev_reload_end_played = false
	if _rev_anim_player and is_instance_valid(_rev_anim_player) and _rev_anim_player.has_animation("Cocked"):
		_rev_anim_player.play("Cocked")
	if _rev_left_anim_player and is_instance_valid(_rev_left_anim_player) and _rev_left_anim_player.has_animation("Cocked"):
		_rev_left_anim_player.play("Cocked")
	_reset_shotgun_bones()


func set_bfg_loaded(has_ammo: bool) -> void:
	_bfg_has_ammo = has_ammo
	if _bfg_rocket and is_instance_valid(_bfg_rocket) and _reload_timer <= 0.0:
		_bfg_rocket.visible = _bfg_has_ammo
		_bfg_rocket.position = _bfg_rocket_seated_pos


func trigger_parry_anim(duration: float = 0.38) -> void:
	_parry_dur = maxf(0.1, duration)
	_parry_timer = _parry_dur
	_recoil_t = 0.0


func add_landing_dip(amount: float) -> void:
	_land_dip = minf(0.10, _land_dip + amount * 0.065)


func add_sway(mouse_rel: Vector2) -> void:
	_sway.x = clampf(_sway.x - mouse_rel.x * 0.00055, -0.055, 0.055)
	_sway.y = clampf(_sway.y + mouse_rel.y * 0.00055, -0.045, 0.045)


func trigger_fire_anim(weapon_idx: int, combo_idx: int = 0, dual_both: bool = false, fire_side: int = 0) -> void:
	var side := 2 if dual_both else fire_side
	var fire_right := (side == 0 or side == 2)
	var fire_left := (side == 1 or side == 2)
	if fire_right:
		_recoil_t = 1.0
	if fire_left:
		_recoil_left_t = 1.0 if side == 1 else 0.96
	_parry_timer = 0.0
	if weapon_idx == PlayerExplorer.WeaponId.MACE:
		_mace_combo = combo_idx % 3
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
			_muzzle_light.light_color = Color(1.0, 0.62, 0.20)
			_muzzle_light.light_energy = 6.2
			_muzzle_timer = 0.105
		PlayerExplorer.WeaponId.MACHINEGUN:
			_muzzle_light.light_color = Color(1.0, 0.76, 0.25)
			_muzzle_light.light_energy = 4.0
			_muzzle_timer = 0.042
			_mg_heat = minf(1.0, _mg_heat + 0.11)
		PlayerExplorer.WeaponId.ASTRAL_STAFF:
			_muzzle_light.light_color = Color(1.0, 0.48, 0.10)
			_muzzle_light.light_energy = 7.5
			_muzzle_timer = 0.14
	if _muzzle_light != null:
		_muzzle_light.position.x = -0.18 if side == 1 else (0.0 if side == 2 else 0.18)
	if weapon_idx == PlayerExplorer.WeaponId.REVOLVER:
		if fire_right:
			_rev_cyl_target_z += TAU / 6.0
			if _rev_anim_player and is_instance_valid(_rev_anim_player) and _rev_anim_player.has_animation("Firing"):
				_rev_anim_player.stop()
				_rev_anim_player.play("Firing", -1.0, 2.4)
		if fire_left and _rev_left_anim_player and is_instance_valid(_rev_left_anim_player) and _rev_left_anim_player.has_animation("Firing"):
			_rev_left_anim_player.stop()
			_rev_left_anim_player.play("Firing", -1.0, 2.4)
	if _muzzle_flash != null and weapon_idx != PlayerExplorer.WeaponId.MACE:
		_muzzle_flash_mat.albedo_color = Color(_muzzle_light.light_color.r, _muzzle_light.light_color.g, _muzzle_light.light_color.b, 0.92)
		if fire_right:
			if weapon_idx == PlayerExplorer.WeaponId.REVOLVER and weapon_idx < _models.size():
				_muzzle_flash.position = _models[weapon_idx].position + Vector3(0.0, 0.056, -0.52)
			elif weapon_idx == PlayerExplorer.WeaponId.SHOTGUN and weapon_idx < _models.size():
				_muzzle_flash.position = _models[weapon_idx].position + Vector3(0.0, 0.045, -0.58)
			elif weapon_idx == PlayerExplorer.WeaponId.MORTAR and weapon_idx < _models.size():
				_muzzle_flash.position = _models[weapon_idx].position + Vector3(0.0, 0.04, -0.62)
			elif weapon_idx == PlayerExplorer.WeaponId.MACHINEGUN and weapon_idx < _models.size():
				_muzzle_flash.position = _models[weapon_idx].position + Vector3(0.0, 0.09, -0.46)
			elif weapon_idx == PlayerExplorer.WeaponId.ASTRAL_STAFF and weapon_idx < _models.size():
				_muzzle_flash.position = _models[weapon_idx].position + Vector3(0.0, 0.26, -0.32)
			else:
				_muzzle_flash.position = WEAPON_MUZZLE_OFFSETS[clampi(weapon_idx, 0, WEAPON_MUZZLE_OFFSETS.size() - 1)]
			_muzzle_flash.rotation.z = randf() * TAU
			var fscale := 1.45 if (weapon_idx == PlayerExplorer.WeaponId.SHOTGUN or weapon_idx == PlayerExplorer.WeaponId.ASTRAL_STAFF) else (1.25 if weapon_idx == PlayerExplorer.WeaponId.MORTAR else 0.92)
			_muzzle_flash.scale = Vector3.ONE * (fscale * randf_range(0.88, 1.15))
			_muzzle_flash.visible = true
			if weapon_idx in [PlayerExplorer.WeaponId.REVOLVER, PlayerExplorer.WeaponId.SHOTGUN, PlayerExplorer.WeaponId.MORTAR, PlayerExplorer.WeaponId.MACHINEGUN]:
				_spawn_barrel_smoke(_muzzle_flash.position)
		else:
			_muzzle_flash.visible = false
	if _muzzle_flash_left != null:
		if fire_left and _dual_left_models.has(weapon_idx):
			var lslot: Node3D = _dual_left_models[weapon_idx]
			var l_off := Vector3(0.0, 0.056, -0.52) if weapon_idx == PlayerExplorer.WeaponId.REVOLVER else Vector3(0.0, 0.09, -0.46)
			_muzzle_flash_left.position = lslot.position + l_off
			_muzzle_flash_left.rotation.z = randf() * TAU
			_muzzle_flash_left.scale = Vector3.ONE * (0.92 * randf_range(0.88, 1.15))
			_muzzle_flash_left.visible = true
			_spawn_barrel_smoke(_muzzle_flash_left.position)
		else:
			_muzzle_flash_left.visible = false


func update_viewmodel(delta: float, move_speed: float, on_floor: bool, is_sprinting: bool = false, is_crouching: bool = false, is_sliding: bool = false, ads_blend: float = 0.0) -> void:
	_sway = _sway.lerp(Vector2.ZERO, clampf(delta * 10.0, 0.0, 1.0))
	_equip_t = maxf(0.0, _equip_t - delta * 4.5)
	_land_dip = lerpf(_land_dip, 0.0, clampf(delta * 11.0, 0.0, 1.0))
	_sprint_blend = lerpf(_sprint_blend, 1.0 if (is_sprinting and on_floor and _recoil_t <= 0.05 and _reload_timer <= 0.0 and _parry_timer <= 0.0) else 0.0, clampf(delta * 9.0, 0.0, 1.0))
	_crouch_blend = lerpf(_crouch_blend, 1.0 if is_crouching else 0.0, clampf(delta * 10.0, 0.0, 1.0))
	_slide_blend = lerpf(_slide_blend, 1.0 if is_sliding else 0.0, clampf(delta * 12.0, 0.0, 1.0))
	var rec_decay := 4.2
	if _active_idx == PlayerExplorer.WeaponId.MACE:
		rec_decay = 3.4
	elif _active_idx == PlayerExplorer.WeaponId.MACHINEGUN:
		rec_decay = 12.0
	elif _active_idx == PlayerExplorer.WeaponId.ASTRAL_STAFF:
		rec_decay = 2.4
	_recoil_t = maxf(0.0, _recoil_t - delta * rec_decay)
	_recoil_left_t = maxf(0.0, _recoil_left_t - delta * rec_decay)

	if _reload_timer > 0.0:
		_reload_timer = maxf(0.0, _reload_timer - delta)
		if _active_idx == PlayerExplorer.WeaponId.REVOLVER and not _rev_reload_end_played and _reload_dur > 0.0:
			var rprog := 1.0 - (_reload_timer / _reload_dur)
			if rprog >= 0.55 and _rev_anim_player and is_instance_valid(_rev_anim_player) and _rev_anim_player.has_animation("Reload End"):
				_rev_reload_end_played = true
				var end_len: float = maxf(0.1, _rev_anim_player.get_animation("Reload End").length)
				var end_spd := end_len / maxf(0.15, _reload_dur * 0.44)
				_rev_anim_player.play("Reload End", -1.0, end_spd)
				if _dual_active and _rev_left_anim_player and is_instance_valid(_rev_left_anim_player) and _rev_left_anim_player.has_animation("Reload End"):
					_rev_left_anim_player.play("Reload End", -1.0, end_spd)
	if _parry_timer > 0.0:
		_parry_timer = maxf(0.0, _parry_timer - delta)

	# Animate articulated weapon sub-parts (Revolver drum, Crossbow bolt, MG heat, Staff ring)
	if _rev_cyl and is_instance_valid(_rev_cyl):
		if _active_idx == PlayerExplorer.WeaponId.REVOLVER and _reload_timer > 0.0:
			_rev_cyl_target_z += delta * 14.0
		_rev_cyl.rotation.y = lerpf(_rev_cyl.rotation.y, _rev_cyl_target_z, clampf(delta * 18.0, 0.0, 1.0))
	if _xbow_bolt and is_instance_valid(_xbow_bolt):
		_xbow_bolt.visible = not (_active_idx == PlayerExplorer.WeaponId.CROSSBOW and _reload_timer > 0.0)
	if _bfg_rocket and is_instance_valid(_bfg_rocket):
		if _active_idx == PlayerExplorer.WeaponId.MORTAR and _reload_timer > 0.0 and _reload_dur > 0.0:
			var rprog := clampf(1.0 - (_reload_timer / _reload_dur), 0.0, 1.0)
			if rprog < 0.40:
				# Barrel is visibly empty while recoiling and dropping down to reload
				_bfg_rocket.visible = false
			else:
				# Slide fresh PG-7V warhead smoothly back into the front muzzle
				_bfg_rocket.visible = true
				var slide_t := clampf((rprog - 0.40) / 0.45, 0.0, 1.0)
				var ease_t := slide_t * slide_t * (3.0 - 2.0 * slide_t)
				_bfg_rocket.position = (_bfg_rocket_seated_pos + Vector3(0.0, 0.0, 22.0)).lerp(_bfg_rocket_seated_pos, ease_t)
		elif _active_idx == PlayerExplorer.WeaponId.MORTAR and _recoil_t > 0.12:
			# Immediately hide rocket on fire so you see the warhead leave the tube even in god mode
			_bfg_rocket.visible = false
		else:
			_bfg_rocket.visible = _bfg_has_ammo
			_bfg_rocket.position = _bfg_rocket_seated_pos
	if _mg_heat_mat:
		_mg_heat = maxf(0.0, _mg_heat - delta * 0.28)
		_mg_heat_mat.albedo_color.a = _mg_heat * 0.65
		_mg_heat_mat.emission_energy_multiplier = _mg_heat * _mg_heat * 4.8
	if _staff_ring and is_instance_valid(_staff_ring):
		var spin := 12.0 if (_active_idx == PlayerExplorer.WeaponId.ASTRAL_STAFF and _recoil_t > 0.05) else 2.4
		_staff_ring.rotation.y += delta * spin
		_staff_ring.rotation.x += delta * spin * 0.65
	if _sg_skel and is_instance_valid(_sg_skel):
		var break_frac := 0.0
		if _active_idx == PlayerExplorer.WeaponId.SHOTGUN and _reload_timer > 0.0 and _reload_dur > 0.0:
			var rprog := clampf(1.0 - (_reload_timer / _reload_dur), 0.0, 1.0)
			if rprog < 0.22:
				break_frac = sin((rprog / 0.22) * PI * 0.5)
			elif rprog < 0.78:
				break_frac = 1.0
			else:
				var close_t := clampf((rprog - 0.78) / 0.22, 0.0, 1.0)
				break_frac = 1.0 - close_t * close_t * (3.0 - 2.0 * close_t)
		if _sg_reloader_bone >= 0:
			_sg_skel.set_bone_pose_rotation(_sg_reloader_bone, _sg_reloader_rest * Quaternion(Vector3.RIGHT, deg_to_rad(-48.0 * break_frac)))
		var sg_fire := sin(_recoil_t * PI) if (_active_idx == PlayerExplorer.WeaponId.SHOTGUN and _recoil_t > 0.0) else 0.0
		if _sg_trigger_bone >= 0:
			_sg_skel.set_bone_pose_rotation(_sg_trigger_bone, _sg_trigger_rest * Quaternion(Vector3.RIGHT, deg_to_rad(-20.0 * sg_fire)))
		if _sg_hammer_bone >= 0:
			_sg_skel.set_bone_pose_rotation(_sg_hammer_bone, _sg_hammer_rest * Quaternion(Vector3.RIGHT, deg_to_rad(-34.0 * sg_fire)))

	if _muzzle_timer > 0.0:
		_muzzle_timer = maxf(0.0, _muzzle_timer - delta)
		if _muzzle_timer <= 0.0:
			_muzzle_light.light_energy = 0.0
			if _muzzle_flash != null:
				_muzzle_flash.visible = false
			if _muzzle_flash_left != null:
				_muzzle_flash_left.visible = false

	# Update curling barrel smoke wisps
	var wi := _smoke_wisps.size() - 1
	while wi >= 0:
		var w: Dictionary = _smoke_wisps[wi]
		w.ttl = float(w.ttl) - delta
		var wn: Node3D = w.node
		if w.ttl <= 0.0 or not is_instance_valid(wn):
			if is_instance_valid(wn):
				wn.queue_free()
			_smoke_wisps.remove_at(wi)
		else:
			var frac := float(w.ttl) / float(w.max_ttl)
			wn.position.y += delta * 0.42
			wn.position.x += delta * float(w.drift)
			wn.scale = Vector3.ONE * (1.0 + (1.0 - frac) * 2.1)
			(w.mat as StandardMaterial3D).albedo_color.a = 0.34 * frac
		wi -= 1

	if on_floor and move_speed > 0.4 and not is_sliding:
		_bob_t += delta * (4.6 + move_speed * 0.55)

	var bob_x := cos(_bob_t) * 0.014 * minf(1.0, move_speed / 5.5) if (on_floor and not is_sliding) else 0.0
	var bob_y := absf(sin(_bob_t)) * -0.016 * minf(1.0, move_speed / 5.5) if (on_floor and not is_sliding) else 0.0

	if _active_idx < 0 or _active_idx >= _models.size():
		return
	var slot := _models[_active_idx]
	var base_p: Vector3 = WEAPON_REST_POS[_active_idx].lerp(WEAPON_ADS_POS[_active_idx], ads_blend)
	var base_r: Vector3 = WEAPON_REST_ROT[_active_idx].lerp(WEAPON_ADS_ROT[_active_idx], ads_blend)
	var ads_damp := lerpf(1.0, 0.24, ads_blend)
	bob_x *= ads_damp
	bob_y *= ads_damp

	var rec_p := Vector3.ZERO
	var rec_r := Vector3.ZERO
	if _recoil_t > 0.0:
		var s := sin(_recoil_t * PI)
		match _active_idx:
			PlayerExplorer.WeaponId.MACE:
				# 3-phase physical melee arc (windup -> snappy cleave -> heavy recovery)
				# pivoted at the lower right wrist so the handle stays grounded bottom-right.
				var prog := clampf(1.0 - _recoil_t, 0.0, 1.0)
				if _mace_combo == 0:
					# Right-to-left diagonal cleave
					if prog < 0.18:
						var w := sin((prog / 0.18) * PI * 0.5)
						rec_p = Vector3(0.04 * w, 0.05 * w, 0.04 * w)
						rec_r = Vector3(0.22 * w, -0.08 * w, -0.14 * w)
					elif prog < 0.52:
						var t := clampf((prog - 0.18) / 0.34, 0.0, 1.0)
						var e := 1.0 - pow(1.0 - t, 3.0)
						rec_p = Vector3(0.04, 0.05, 0.04).lerp(Vector3(-0.12, -0.06, -0.12), e)
						rec_r = Vector3(0.22, -0.08, -0.14).lerp(Vector3(-1.18, 0.22, 0.68), e)
					else:
						var r := clampf((prog - 0.52) / 0.48, 0.0, 1.0)
						var e := r * r * (3.0 - 2.0 * r)
						rec_p = Vector3(-0.12, -0.06, -0.12).lerp(Vector3.ZERO, e)
						rec_r = Vector3(-1.18, 0.22, 0.68).lerp(Vector3.ZERO, e)
				elif _mace_combo == 1:
					# Natural right-handed backhand sweep (head coils upper-left, whips cleanly right)
					if prog < 0.22:
						var w := sin((prog / 0.22) * PI * 0.5)
						rec_p = Vector3(-0.14 * w, 0.06 * w, -0.06 * w)
						rec_r = Vector3(-0.35 * w, 0.18 * w, 0.72 * w)
					elif prog < 0.56:
						var t := clampf((prog - 0.22) / 0.34, 0.0, 1.0)
						var e := 1.0 - pow(1.0 - t, 3.0)
						rec_p = Vector3(-0.14, 0.06, -0.06).lerp(Vector3(0.06, -0.04, -0.12), e)
						rec_r = Vector3(-0.35, 0.18, 0.72).lerp(Vector3(-0.95, -0.16, -0.22), e)
					else:
						var r := clampf((prog - 0.56) / 0.44, 0.0, 1.0)
						var e := r * r * (3.0 - 2.0 * r)
						rec_p = Vector3(0.06, -0.04, -0.12).lerp(Vector3.ZERO, e)
						rec_r = Vector3(-0.95, -0.16, -0.22).lerp(Vector3.ZERO, e)
				else:
					# Heavy vertical overhead skull-crusher
					if prog < 0.22:
						var w := sin((prog / 0.22) * PI * 0.5)
						rec_p = Vector3(-0.06 * w, 0.16 * w, 0.04 * w)
						rec_r = Vector3(0.42 * w, 0.04 * w, 0.18 * w)
					elif prog < 0.54:
						var t := clampf((prog - 0.22) / 0.32, 0.0, 1.0)
						var e := 1.0 - pow(1.0 - t, 3.0)
						rec_p = Vector3(-0.06, 0.16, 0.04).lerp(Vector3(-0.08, -0.14, -0.16), e)
						rec_r = Vector3(0.42, 0.04, 0.18).lerp(Vector3(-1.42, 0.08, 0.16), e)
					else:
						var r := clampf((prog - 0.54) / 0.46, 0.0, 1.0)
						var e := r * r * (3.0 - 2.0 * r)
						rec_p = Vector3(-0.08, -0.14, -0.16).lerp(Vector3.ZERO, e)
						rec_r = Vector3(-1.42, 0.08, 0.16).lerp(Vector3.ZERO, e)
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

	var parry_p := Vector3.ZERO
	var parry_r := Vector3.ZERO
	if _parry_timer > 0.0 and _parry_dur > 0.0:
		var ps := sin(clampf(1.0 - (_parry_timer / _parry_dur), 0.0, 1.0) * PI)
		# Diagonal guard with handle anchored on the lower-right
		parry_p = Vector3(-0.12 * ps, 0.06 * ps, -0.08 * ps)
		parry_r = Vector3(-0.18 * ps, 0.12 * ps, 0.88 * ps)

	var rel_p := Vector3.ZERO
	var rel_r := Vector3.ZERO
	if _reload_timer > 0.0 and _reload_dur > 0.0:
		var prog := clampf(1.0 - (_reload_timer / _reload_dur), 0.0, 1.0)
		var dip := sin(prog * PI)
		var work_bob := sin(prog * PI * 4.0) * 0.018 * dip
		if _active_idx == PlayerExplorer.WeaponId.ASTRAL_STAFF:
			rel_p = Vector3(-0.06 * dip, -0.05 * dip + work_bob, -0.04 * dip)
			rel_r = Vector3(0.28 * dip, 0.18 * dip, -0.35 * dip + sin(prog * TAU) * 0.12 * dip)
		elif _active_idx == PlayerExplorer.WeaponId.SHOTGUN:
			# Keep sawed-off angled cleanly in view so the break-action barrels cracking open are front and center
			rel_p = Vector3(-0.06 * dip, -0.09 * dip + work_bob, 0.04 * dip)
			rel_r = Vector3(0.14 * dip, 0.22 * dip, 0.26 * dip)
		elif _active_idx == PlayerExplorer.WeaponId.MORTAR:
			# BFG (RPG-7): brief empty-barrel beat, drop tube down to load fresh warhead, then hoist back up
			var drop_f := 0.0
			if prog < 0.14:
				drop_f = 0.0
			elif prog < 0.36:
				var dt := (prog - 0.14) / 0.22
				drop_f = dt * dt * (3.0 - 2.0 * dt)
			elif prog < 0.80:
				drop_f = 1.0
			else:
				var ut := (prog - 0.80) / 0.20
				drop_f = 1.0 - ut * ut * (3.0 - 2.0 * ut)
			var load_jolt := sin(clampf((prog - 0.72) / 0.14, 0.0, 1.0) * PI) * 0.032
			rel_p = Vector3(-0.06 * drop_f, -0.26 * drop_f + load_jolt, 0.06 * drop_f)
			rel_r = Vector3(-0.34 * drop_f + load_jolt * 1.4, 0.20 * drop_f, 0.28 * drop_f)
		else:
			rel_p = Vector3(-0.08 * dip, -0.22 * dip + work_bob, 0.05 * dip)
			rel_r = Vector3(-0.52 * dip, 0.24 * dip, 0.58 * dip)

	# Dynamic stance offsets (sprint cant, crouch tuck, momentum slide tilt)
	var stance_p := Vector3(-0.03 * _sprint_blend - 0.025 * _crouch_blend, -0.045 * _sprint_blend - 0.02 * _crouch_blend - _land_dip, 0.02 * _sprint_blend)
	var stance_r := Vector3(-0.14 * _sprint_blend, 0.24 * _sprint_blend, 0.18 * _sprint_blend + 0.28 * _slide_blend + 0.08 * _crouch_blend)

	var equip_drop := _equip_t * _equip_t * 0.35
	var rec_scale := lerpf(1.0, 0.55, ads_blend)
	var stance_scale := 1.0 - ads_blend
	var sway_rot_scale := 0.55 if _active_idx == PlayerExplorer.WeaponId.MACE else 1.0
	slot.position = base_p + Vector3(_sway.x * ads_damp + bob_x, _sway.y * ads_damp + bob_y - equip_drop, 0.0) + rec_p * rec_scale + rel_p + parry_p + stance_p * stance_scale
	slot.rotation = base_r + Vector3(-equip_drop * 1.1, _sway.x * 1.4 * ads_damp * sway_rot_scale, -_sway.x * 1.2 * ads_damp * sway_rot_scale) + rec_r * rec_scale + rel_r + parry_r + stance_r * stance_scale

	# Update mirrored left-hand Akimbo weapon when dual-wielding Revolver or SMG!
	if _dual_active and _dual_left_models.has(_active_idx):
		var lslot: Node3D = _dual_left_models[_active_idx]
		if lslot and is_instance_valid(lslot) and lslot.visible:
			var lbase_p := Vector3(-base_p.x, base_p.y, base_p.z)
			var lbase_r := Vector3(base_r.x, -base_r.y, -base_r.z)
			var lrec_p := Vector3.ZERO
			var lrec_r := Vector3.ZERO
			if _recoil_left_t > 0.0:
				var ls := sin(_recoil_left_t * PI)
				if _active_idx == PlayerExplorer.WeaponId.REVOLVER:
					lrec_p = Vector3(0.0, 0.032 * ls, 0.085 * ls)
					lrec_r = Vector3(0.42 * ls, 0.0, 0.08 * ls)
				elif _active_idx == PlayerExplorer.WeaponId.MACHINEGUN:
					lrec_p = Vector3(randf_range(-0.008, 0.008) * ls, 0.010 * ls, 0.055 * ls)
					lrec_r = Vector3(0.075 * ls, randf_range(-0.018, 0.018) * ls, 0.0)
			var lrel_p := Vector3(-rel_p.x, rel_p.y, rel_p.z)
			var lrel_r := Vector3(rel_r.x, -rel_r.y, -rel_r.z)
			var lstance_p := Vector3(-stance_p.x, stance_p.y, stance_p.z)
			var lstance_r := Vector3(stance_r.x, -stance_r.y, -stance_r.z)
			lslot.position = lbase_p + Vector3(_sway.x - bob_x, _sway.y + bob_y - equip_drop, 0.0) + lrec_p + lrel_p + lstance_p
			lslot.rotation = lbase_r + Vector3(-equip_drop * 1.1, _sway.x * 1.4, -_sway.x * 1.2) + lrec_r + lrel_r + lstance_r


func get_muzzle_world_pos() -> Vector3:
	var off: Vector3 = WEAPON_MUZZLE_OFFSETS[clampi(_active_idx, 0, WEAPON_MUZZLE_OFFSETS.size() - 1)]
	return to_global(off)
