extends Node3D

# Interactive side-by-side comparison: Option A (Procedural Blender 5.0 + Vertex AO)
# vs Option B (Anatomical FBX Skeleton + 2K UV Normal/Roughness/AO PBR + Procedural & FBX Bip01 Rig)

var _cam: Camera3D
var _orbit_yaw := 0.0
var _orbit_pitch := -0.10
var _orbit_dist := 3.45
var _target := Vector3(0.0, 1.02, 0.0)
var _target_goal := Vector3(0.0, 1.02, 0.0)
var _dist_goal := 3.45
var _dragging := false

var _env_node: WorldEnvironment
var _key_light: OmniLight3D
var _rim_light: OmniLight3D
var _sun_light: DirectionalLight3D
var _lighting_mode := 0 # 0 = Crypt Torchlight, 1 = Surface Facility Daylight

var _opt_a_root: Node3D
var _opt_a_limbs: Dictionary = {}

var _opt_b_root: Node3D
var _opt_b_fbx: Node3D
var _opt_b_skel: Skeleton3D
var _opt_b_ap: AnimationPlayer
var _opt_b_anim_name := ""
var _opt_b_bones: Dictionary = {}
var _opt_b_rest_global_inv: Dictionary = {}
var _opt_b_rest_local_q: Dictionary = {}
var _opt_b_base_y := 0.50
var _opt_b_grounded := false
var _opt_b_gear: Array[Node3D] = []
var _opt_b_armed := true

# 0 = Idle, 1 = Stalk/Run, 2 = Attack (Windup + Cleave), 3 = Death (FBX Take 001 on Opt B)
var _anim_mode := 1
var _paused := false
var _time := 0.0
var _hud_label: Label
var _enemy_shader: Shader


func _ready() -> void:
	_enemy_shader = load("res://assets/shaders/enemy_pbr.gdshader") as Shader
	_build_environment()
	_build_stage()
	_build_camera()
	_build_option_a()
	_build_option_b()
	_build_hud()
	_apply_lighting_mode()
	_apply_anim_mode()


func _build_environment() -> void:
	_env_node = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.035, 0.032, 0.038)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.ssao_enabled = true
	env.ssao_radius = 0.85
	env.ssao_intensity = 1.85
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 1.35
	_env_node.environment = env
	add_child(_env_node)

	_key_light = OmniLight3D.new()
	_key_light.position = Vector3(-1.8, 2.35, 2.45)
	_key_light.light_color = Color(1.0, 0.72, 0.42)
	_key_light.light_energy = 4.6
	_key_light.omni_range = 14.0
	_key_light.shadow_enabled = true
	add_child(_key_light)

	_rim_light = OmniLight3D.new()
	_rim_light.position = Vector3(2.2, 2.6, -2.2)
	_rim_light.light_color = Color(0.55, 0.72, 1.0)
	_rim_light.light_energy = 2.4
	_rim_light.omni_range = 14.0
	_rim_light.shadow_enabled = false
	add_child(_rim_light)

	_sun_light = DirectionalLight3D.new()
	_sun_light.rotation_degrees = Vector3(-38.0, 28.0, 0.0)
	_sun_light.light_color = Color(0.95, 0.96, 0.98)
	_sun_light.light_energy = 0.0
	_sun_light.shadow_enabled = true
	add_child(_sun_light)


func _build_stage() -> void:
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(18.0, 18.0)
	floor_mesh.mesh = plane
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.14, 0.135, 0.13)
	fmat.roughness = 0.88
	floor_mesh.material_override = fmat
	add_child(floor_mesh)

	var back_wall := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(14.0, 5.5, 0.3)
	back_wall.mesh = bm
	back_wall.position = Vector3(0.0, 2.75, -2.8)
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.09, 0.09, 0.10)
	wmat.roughness = 0.92
	back_wall.material_override = wmat
	add_child(back_wall)

	for sx in [-1.05, 1.05]:
		var ped := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.68
		cyl.bottom_radius = 0.74
		cyl.height = 0.05
		ped.mesh = cyl
		ped.position = Vector3(sx, -0.024, 0.0)
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = Color(0.19, 0.18, 0.17)
		pmat.roughness = 0.82
		ped.material_override = pmat
		add_child(ped)

	_add_label3d("OPTION A\nProcedural Blender 5.0 + Vertex AO", Vector3(-1.05, 2.18, 0.0), Color(0.95, 0.82, 0.58))
	_add_label3d("OPTION B\nAnatomical FBX Rig + 2K UV PBR", Vector3(1.05, 2.18, 0.0), Color(0.62, 0.92, 1.0))


func _add_label3d(text: String, pos: Vector3, col: Color) -> void:
	var lbl := Label3D.new()
	lbl.text = text
	lbl.position = pos
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.font_size = 28
	lbl.pixel_size = 0.0045
	lbl.modulate = col
	lbl.outline_size = 6
	lbl.outline_modulate = Color(0.0, 0.0, 0.0, 0.85)
	add_child(lbl)


func _build_camera() -> void:
	_cam = Camera3D.new()
	_cam.fov = 44.0
	add_child(_cam)
	_update_camera(1.0)


func _make_tri_mat(folder: String, tint: Color, uv_s: float, nrm_s: float, met: float, rgh_s: float, rim_col: Color) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = _enemy_shader
	var base := "res://assets/textures/enemies/" + folder + "/"
	sm.set_shader_parameter("albedo_tex", load(base + "albedo.png"))
	sm.set_shader_parameter("normal_tex", load(base + "normal.png"))
	sm.set_shader_parameter("roughness_tex", load(base + "roughness.png"))
	sm.set_shader_parameter("ao_tex", load(base + "ao.png"))
	sm.set_shader_parameter("use_uv_maps", false)
	sm.set_shader_parameter("tint", tint)
	sm.set_shader_parameter("uv_scale", uv_s)
	sm.set_shader_parameter("normal_strength", nrm_s)
	sm.set_shader_parameter("metallic_val", met)
	sm.set_shader_parameter("roughness_scale", rgh_s)
	sm.set_shader_parameter("rim_color", rim_col)
	sm.set_shader_parameter("rim_strength", 0.07)
	return sm


func _apply_opt_a_mats(node: Node) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var orig: Material = node.mesh.surface_get_material(0)
		var mname: String = orig.resource_name if orig else ""
		var sm: ShaderMaterial = null
		match mname:
			"Bone":
				sm = _make_tri_mat("aged_bone", Color(0.84, 0.78, 0.68), 3.0, 1.75, 0.0, 1.05, Color(0.32, 0.28, 0.24))
				sm.set_shader_parameter("vertex_ao_strength", 1.0)
				sm.set_shader_parameter("cavity_color", Color(0.032, 0.022, 0.015))
				sm.set_shader_parameter("grime_color", Color(0.062, 0.050, 0.036))
				sm.set_shader_parameter("ridge_highlight", 0.28)
				sm.set_shader_parameter("mottle_strength", 0.72)
			"DarkCavity":
				sm = _make_tri_mat("aged_bone", Color(0.010, 0.008, 0.007), 1.0, 0.15, 0.0, 1.6, Color(0.0, 0.0, 0.0))
				sm.set_shader_parameter("rim_strength", 0.0)
			"DarkIron":
				sm = _make_tri_mat("tarnished_iron", Color(0.56, 0.49, 0.44), 3.0, 1.65, 0.80, 1.08, Color(0.34, 0.30, 0.28))
				sm.set_shader_parameter("rim_strength", 0.09)
				sm.set_shader_parameter("vertex_ao_strength", 1.0)
				sm.set_shader_parameter("cavity_color", Color(0.14, 0.052, 0.022))
				sm.set_shader_parameter("ridge_highlight", 0.36)
				sm.set_shader_parameter("mottle_strength", 0.45)
			"SteelBlade":
				sm = _make_tri_mat("tarnished_iron", Color(0.92, 0.90, 0.88), 3.2, 1.35, 0.92, 0.74, Color(0.45, 0.46, 0.50))
				sm.set_shader_parameter("rim_strength", 0.12)
				sm.set_shader_parameter("vertex_ao_strength", 1.0)
				sm.set_shader_parameter("cavity_color", Color(0.16, 0.062, 0.028))
				sm.set_shader_parameter("ridge_highlight", 0.40)
			"AgedWood":
				sm = _make_tri_mat("aged_bone", Color(0.40, 0.27, 0.17), 3.4, 1.65, 0.0, 1.15, Color(0.24, 0.18, 0.12))
				sm.set_shader_parameter("rim_strength", 0.06)
				sm.set_shader_parameter("vertex_ao_strength", 1.0)
				sm.set_shader_parameter("mottle_strength", 0.55)
			"TatteredCloth":
				sm = _make_tri_mat("tattered_cloth", Color(0.66, 0.26, 0.22), 3.8, 1.55, 0.0, 1.20, Color(0.24, 0.12, 0.10))
				sm.set_shader_parameter("rim_strength", 0.05)
				sm.set_shader_parameter("vertex_ao_strength", 1.0)
				sm.set_shader_parameter("mottle_strength", 0.60)
		if sm != null:
			node.material_override = sm
	for c in node.get_children():
		_apply_opt_a_mats(c)


func _build_option_a() -> void:
	_opt_a_root = Node3D.new()
	_opt_a_root.position = Vector3(-1.05, 0.0, 0.0)
	_opt_a_root.rotation.y = PI
	add_child(_opt_a_root)

	var ps := load("res://assets/models/enemies/skeleton_warrior.glb") as PackedScene
	if ps == null:
		return
	var inst := ps.instantiate() as Node3D
	_opt_a_root.add_child(inst)
	for lname in ["Torso", "Head", "Jaw", "ArmL", "ArmR", "ForearmL", "ForearmR", "LegL", "LegR", "KneeL", "KneeR", "FootL", "FootR"]:
		var found := inst.find_child(lname, true, false)
		if found is Node3D:
			_opt_a_limbs[lname] = found
	_apply_opt_a_mats(inst)


func _build_option_b() -> void:
	_opt_b_root = Node3D.new()
	_opt_b_root.position = Vector3(1.05, _opt_b_base_y, 0.0)
	add_child(_opt_b_root)

	var ps := load("res://models/skeleton-animated/source/Skeleton animated.fbx") as PackedScene
	if ps == null:
		push_error("Failed to load Skeleton animated.fbx")
		return
	_opt_b_fbx = ps.instantiate() as Node3D
	_opt_b_root.add_child(_opt_b_fbx)

	var tex_dir := "res://models/skeleton-animated/textures/"
	var sm := ShaderMaterial.new()
	sm.shader = _enemy_shader
	sm.set_shader_parameter("use_uv_maps", true)
	sm.set_shader_parameter("albedo_tex", load(tex_dir + "Skeleton_Body_BaseColor.png"))
	sm.set_shader_parameter("normal_tex", load(tex_dir + "Skeleton_Body_Normal.png"))
	sm.set_shader_parameter("roughness_tex", load(tex_dir + "Skeleton_Body_Roughness.png"))
	sm.set_shader_parameter("ao_tex", load(tex_dir + "Skeleton_Body_AO.png"))
	sm.set_shader_parameter("tint", Color(0.92, 0.88, 0.82))
	sm.set_shader_parameter("normal_strength", 1.45)
	sm.set_shader_parameter("metallic_val", 0.0)
	sm.set_shader_parameter("roughness_scale", 1.05)
	sm.set_shader_parameter("rim_color", Color(0.32, 0.30, 0.28))
	sm.set_shader_parameter("rim_strength", 0.05)
	sm.set_shader_parameter("mottle_strength", 0.25)

	_apply_opt_b_mat_recursive(_opt_b_fbx, sm)

	_opt_b_skel = _find_node_by_type(_opt_b_fbx, "Skeleton3D") as Skeleton3D
	_opt_b_ap = _find_node_by_type(_opt_b_fbx, "AnimationPlayer") as AnimationPlayer
	if _opt_b_ap != null:
		var anims := _opt_b_ap.get_animation_list()
		if anims.size() > 0:
			_opt_b_anim_name = anims[0]
			var anim := _opt_b_ap.get_animation(_opt_b_anim_name)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR
		_opt_b_ap.stop()

	if _opt_b_skel != null:
		_cache_opt_b_bones()
		_attach_opt_b_gear()


func _cache_opt_b_bones() -> void:
	var names := [
		"Bip01_Pelvis", "Bip01_Spine", "Bip01_Spine1", "Bip01_Spine2", "Bip01_Spine4",
		"Bip01_Neck1", "Bip01_Head1",
		"Bip01_L_UpperArm", "Bip01_L_Forearm", "Bip01_L_Hand",
		"Bip01_R_UpperArm", "Bip01_R_Forearm", "Bip01_R_Hand",
		"Bip01_L_Thigh", "Bip01_L_Calf", "Bip01_L_Foot",
		"Bip01_R_Thigh", "Bip01_R_Calf", "Bip01_R_Foot",
	]
	for bn in names:
		var idx := _opt_b_skel.find_bone(bn)
		if idx >= 0:
			_opt_b_bones[bn] = idx
			_opt_b_rest_global_inv[bn] = _opt_b_skel.get_bone_global_rest(idx).basis.orthonormalized().inverse()
			_opt_b_rest_local_q[bn] = _opt_b_skel.get_bone_rest(idx).basis.orthonormalized().get_rotation_quaternion()


func _set_bone_char_rot(bone_name: String, euler_xyz: Vector3) -> void:
	# Applies a character-space rotation (X=pitch, Y=yaw, Z=roll in Bip01 space where +Z=fwd, +Y=up, +X=left)
	if not _opt_b_bones.has(bone_name):
		return
	var idx: int = _opt_b_bones[bone_name]
	var inv_b: Basis = _opt_b_rest_global_inv[bone_name]
	var rest_q: Quaternion = _opt_b_rest_local_q[bone_name]
	var q_char := Quaternion.from_euler(euler_xyz)
	var axis := q_char.get_axis()
	var angle := q_char.get_angle()
	if absf(angle) < 0.0001 or axis.length_squared() < 0.0001:
		_opt_b_skel.set_bone_pose_rotation(idx, rest_q)
		return
	var local_axis := (inv_b * axis).normalized()
	_opt_b_skel.set_bone_pose_rotation(idx, rest_q * Quaternion(local_axis, angle))


func _apply_opt_b_mat_recursive(node: Node, sm: ShaderMaterial) -> void:
	if node is MeshInstance3D:
		node.material_override = sm
	for c in node.get_children():
		_apply_opt_b_mat_recursive(c, sm)


func _find_node_by_type(node: Node, type_name: String) -> Node:
	if node.get_class() == type_name:
		return node
	for c in node.get_children():
		var found := _find_node_by_type(c, type_name)
		if found != null:
			return found
	return null


func _attach_opt_b_gear() -> void:
	var steel_mat := _make_tri_mat("tarnished_iron", Color(0.86, 0.85, 0.84), 3.2, 1.35, 0.92, 0.68, Color(0.45, 0.46, 0.50))
	var iron_mat := _make_tri_mat("tarnished_iron", Color(0.46, 0.40, 0.36), 3.0, 1.60, 0.82, 1.05, Color(0.32, 0.28, 0.24))
	var wood_mat := _make_tri_mat("aged_bone", Color(0.36, 0.24, 0.14), 3.4, 1.65, 0.0, 1.15, Color(0.22, 0.16, 0.10))

	# 1. Rusted Broadsword in Bip01_R_Hand:
	# In Bip01_R_Hand, +X = wrist->fingers, -Z = character forward (out thumb side of fist).
	# Rotating -80 deg around X points local +Y (blade) forward & slightly up!
	if _opt_b_skel.find_bone("Bip01_R_Hand") >= 0:
		var ba_r := BoneAttachment3D.new()
		ba_r.bone_name = "Bip01_R_Hand"
		_opt_b_skel.add_child(ba_r)
		var sword := Node3D.new()
		sword.position = Vector3(3.1, 0.3, 0.0) # centered in palm (inches)
		sword.rotation_degrees = Vector3(-82.0, 0.0, 0.0)
		sword.scale = Vector3(39.37, 39.37, 39.37)
		ba_r.add_child(sword)

		# Grip centered at origin (in the fist)
		var grip := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.015
		cm.bottom_radius = 0.016
		cm.height = 0.16
		grip.mesh = cm
		grip.material_override = iron_mat
		sword.add_child(grip)

		# Heavy pommel below fist
		var pommel := MeshInstance3D.new()
		var pm := SphereMesh.new()
		pm.radius = 0.026
		pm.height = 0.048
		pommel.mesh = pm
		pommel.position = Vector3(0.0, -0.095, 0.0)
		pommel.material_override = iron_mat
		sword.add_child(pommel)

		# Gothic crossguard above fist
		var guard := MeshInstance3D.new()
		var gm := BoxMesh.new()
		gm.size = Vector3(0.20, 0.024, 0.028)
		guard.mesh = gm
		guard.position = Vector3(0.0, 0.085, 0.0)
		guard.material_override = iron_mat
		sword.add_child(guard)

		# Tapered blade extending forward/up (+Y)
		var blade := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.056, 0.72, 0.014)
		blade.mesh = bm
		blade.position = Vector3(0.0, 0.45, 0.0)
		blade.material_override = steel_mat
		sword.add_child(blade)

		var tip := MeshInstance3D.new()
		var tm := PrismMesh.new()
		tm.size = Vector3(0.056, 0.16, 0.014)
		tip.mesh = tm
		tip.position = Vector3(0.0, 0.89, 0.0)
		tip.material_override = steel_mat
		sword.add_child(tip)

		sword.visible = _opt_b_armed
		_opt_b_gear.append(sword)

	# 2. Iron-Rimmed Wooden Buckler strapped to outer lower Bip01_L_Forearm:
	# In Bip01_L_Forearm, +X = elbow(0)->wrist(10.6in), +Z = outward away from arm.
	# Position at (7.4, 0.0, 2.5) puts the shield flush OUTSIDE the lower forearm near the wrist!
	if _opt_b_skel.find_bone("Bip01_L_Forearm") >= 0:
		var ba_l := BoneAttachment3D.new()
		ba_l.bone_name = "Bip01_L_Forearm"
		_opt_b_skel.add_child(ba_l)
		var sh := Node3D.new()
		sh.position = Vector3(7.4, 0.0, 2.5)
		sh.rotation_degrees = Vector3(90.0, 0.0, 0.0) # local +Y faces +Z (outward away from arm)
		sh.scale = Vector3(39.37, 39.37, 39.37)
		ba_l.add_child(sh)

		var wood_disc := MeshInstance3D.new()
		var wd := CylinderMesh.new()
		wd.top_radius = 0.245
		wd.bottom_radius = 0.255
		wd.height = 0.026
		wood_disc.mesh = wd
		wood_disc.material_override = wood_mat
		sh.add_child(wood_disc)

		var iron_rim := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 0.232
		torus.outer_radius = 0.268
		iron_rim.mesh = torus
		iron_rim.material_override = iron_mat
		sh.add_child(iron_rim)

		var boss := MeshInstance3D.new()
		var bs := SphereMesh.new()
		bs.radius = 0.068
		bs.height = 0.072
		boss.mesh = bs
		boss.position = Vector3(0.0, 0.018, 0.0)
		boss.material_override = iron_mat
		sh.add_child(boss)

		var spike := MeshInstance3D.new()
		var sp := CylinderMesh.new()
		sp.top_radius = 0.003
		sp.bottom_radius = 0.018
		sp.height = 0.075
		spike.mesh = sp
		spike.position = Vector3(0.0, 0.068, 0.0)
		spike.material_override = iron_mat
		sh.add_child(spike)

		sh.visible = _opt_b_armed
		_opt_b_gear.append(sh)


func _build_hud() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)
	var panel := PanelContainer.new()
	panel.position = Vector2(14, 14)
	cl.add_child(panel)

	_hud_label = Label.new()
	_hud_label.add_theme_font_size_override("font_size", 15)
	panel.add_child(_hud_label)
	_update_hud()


func _update_hud() -> void:
	if _hud_label == null:
		return
	var light_str := "Crypt Torchlight" if _lighting_mode == 0 else "Surface Facility Daylight"
	var mode_str: String = ["Idle", "Stalk / Run", "Attack (Windup + Cleave)", "Death (FBX Take 001)"][_anim_mode]
	var gear_str := "Armed (Sword+Buckler)" if _opt_b_armed else "Bare Anatomy"
	_hud_label.text = (
		" SKELETON COMPARISON — Option A (Left) vs Option B (Right)\n"
		+ " Anim [A]: %s %s  |  Lighting [L]: %s  |  Opt-B Gear [G]: %s\n" % [mode_str, "(PAUSED)" if _paused else "", light_str, gear_str]
		+ " Camera: Drag=Orbit | Scroll/W-S=Zoom | 1=Both | 2=Skull Closeup | 3=Opt A | 4=Opt B | Space=Pause | Esc=Quit "
	)


func _apply_lighting_mode() -> void:
	var env := _env_node.environment
	if _lighting_mode == 0:
		env.background_color = Color(0.03, 0.028, 0.034)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.16, 0.14, 0.18)
		env.ambient_light_energy = 0.42
		env.tonemap_exposure = 1.05
		_key_light.light_energy = 5.0
		_rim_light.light_energy = 2.6
		_sun_light.light_energy = 0.0
	else:
		env.background_color = Color(0.26, 0.29, 0.31)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.46, 0.48, 0.50)
		env.ambient_light_energy = 0.52
		env.tonemap_exposure = 0.92
		_key_light.light_energy = 0.6
		_rim_light.light_energy = 0.5
		_sun_light.light_energy = 1.25
	_update_hud()


func _apply_anim_mode() -> void:
	if _opt_b_ap != null:
		if _anim_mode == 3 and _opt_b_anim_name != "":
			_opt_b_ap.play(_opt_b_anim_name)
			_opt_b_ap.seek(0.0, true)
			_opt_b_ap.speed_scale = 0.0 if _paused else 1.0
		else:
			_opt_b_ap.stop()
			if _opt_b_skel != null:
				_opt_b_skel.reset_bone_poses()
	_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_dist_goal = clampf(_dist_goal - 0.25, 0.85, 7.5)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_dist_goal = clampf(_dist_goal + 0.25, 0.85, 7.5)
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_orbit_yaw -= mm.relative.x * 0.008
		_orbit_pitch = clampf(_orbit_pitch - mm.relative.y * 0.006, -0.75, 0.45)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				get_tree().quit()
			KEY_1:
				_target_goal = Vector3(0.0, 1.02, 0.0)
				_dist_goal = 3.45
				_orbit_yaw = 0.0
				_orbit_pitch = -0.10
			KEY_2:
				_target_goal = Vector3(0.0, 1.56, 0.0)
				_dist_goal = 1.85
				_orbit_yaw = 0.0
				_orbit_pitch = -0.04
			KEY_3:
				_target_goal = Vector3(-1.05, 1.48, 0.0)
				_dist_goal = 1.25
				_orbit_yaw = 0.18
				_orbit_pitch = -0.05
			KEY_4:
				_target_goal = Vector3(1.05, 1.48, 0.0)
				_dist_goal = 1.25
				_orbit_yaw = -0.18
				_orbit_pitch = -0.05
			KEY_L:
				_lighting_mode = 1 - _lighting_mode
				_apply_lighting_mode()
			KEY_A:
				_anim_mode = (_anim_mode + 1) % 4
				_apply_anim_mode()
			KEY_G:
				_opt_b_armed = not _opt_b_armed
				for g in _opt_b_gear:
					g.visible = _opt_b_armed
				_update_hud()
			KEY_SPACE:
				_paused = not _paused
				if _opt_b_ap != null and _anim_mode == 3:
					_opt_b_ap.speed_scale = 0.0 if _paused else 1.0
				_update_hud()


func _process(delta: float) -> void:
	if Input.is_key_pressed(KEY_LEFT):
		_orbit_yaw -= delta * 1.4
	if Input.is_key_pressed(KEY_RIGHT):
		_orbit_yaw += delta * 1.4
	if Input.is_key_pressed(KEY_UP):
		_orbit_pitch = clampf(_orbit_pitch - delta * 0.9, -0.75, 0.45)
	if Input.is_key_pressed(KEY_DOWN):
		_orbit_pitch = clampf(_orbit_pitch + delta * 0.9, -0.75, 0.45)
	if Input.is_key_pressed(KEY_W):
		_dist_goal = clampf(_dist_goal - delta * 2.2, 0.85, 7.5)
	if Input.is_key_pressed(KEY_S):
		_dist_goal = clampf(_dist_goal + delta * 2.2, 0.85, 7.5)

	_update_camera(delta)

	# Auto-ground Option B in rest pose cleanly on y = 0
	if not _opt_b_grounded and _opt_b_skel != null:
		var fl := _opt_b_skel.find_bone("Bip01_L_Foot")
		var fr := _opt_b_skel.find_bone("Bip01_R_Foot")
		if fl >= 0 and fr >= 0:
			var wy_l := (_opt_b_skel.global_transform * _opt_b_skel.get_bone_global_rest(fl).origin).y
			var wy_r := (_opt_b_skel.global_transform * _opt_b_skel.get_bone_global_rest(fr).origin).y
			_opt_b_base_y = _opt_b_root.position.y - (minf(wy_l, wy_r) - 0.09)
			_opt_b_root.position.y = _opt_b_base_y
			_opt_b_grounded = true

	if not _paused:
		_time += delta
		if _lighting_mode == 0:
			_key_light.light_energy = 5.0 + sin(_time * 8.3) * 0.35 + sin(_time * 17.1) * 0.18
		_animate_option_a(delta)
		if _anim_mode != 3:
			_animate_option_b_procedural()

	_update_hud()


func _update_camera(delta: float) -> void:
	var k := clampf(delta * 10.0, 0.0, 1.0)
	_target = _target.lerp(_target_goal, k)
	_orbit_dist = lerpf(_orbit_dist, _dist_goal, k)
	var cp := cos(_orbit_pitch)
	var offset := Vector3(sin(_orbit_yaw) * cp, -sin(_orbit_pitch), cos(_orbit_yaw) * cp) * _orbit_dist
	_cam.position = _target + offset
	_cam.look_at(_target, Vector3.UP)


func _animate_option_b_procedural() -> void:
	if _opt_b_skel == null:
		return

	var phase := _time * 5.2
	var s := sin(phase)
	var c := cos(phase)
	var atk_cycle := fmod(_time, 1.65) / 1.65 # 0..0.55 windup, 0.55..0.78 cleave, 0.78..1.0 recover

	var run_b := 1.0 if _anim_mode == 1 else 0.0
	var bob_y := (absf(s) - 0.35) * 0.065 * run_b
	_opt_b_root.position.y = _opt_b_base_y + bob_y

	# 1. Spine, Neck & Head (hunched horror posture + eerie off-kilter head tilt)
	var hunch := 0.10 + 0.06 * run_b + sin(_time * 2.1) * 0.015
	var spine_yaw := -s * 0.14 * run_b
	if _anim_mode == 2:
		if atk_cycle < 0.55:
			var wt := smoothstep(0.0, 0.55, atk_cycle)
			hunch = lerpf(0.08, -0.06, wt)
			spine_yaw = lerpf(0.0, -0.36, wt)
		elif atk_cycle < 0.78:
			var ct := smoothstep(0.55, 0.74, atk_cycle)
			hunch = lerpf(-0.06, 0.22, ct)
			spine_yaw = lerpf(-0.36, 0.44, ct)
		else:
			var rt := smoothstep(0.78, 1.0, atk_cycle)
			hunch = lerpf(0.22, 0.08, rt)
			spine_yaw = lerpf(0.44, 0.0, rt)

	_set_bone_char_rot("Bip01_Pelvis", Vector3(0.04 * run_b, s * 0.08 * run_b, s * 0.04 * run_b))
	_set_bone_char_rot("Bip01_Spine", Vector3(hunch * 0.45, spine_yaw * 0.35, 0.02))
	_set_bone_char_rot("Bip01_Spine1", Vector3(hunch * 0.55, spine_yaw * 0.35, 0.0))
	_set_bone_char_rot("Bip01_Spine2", Vector3(hunch * 0.65, spine_yaw * 0.30, 0.0))
	_set_bone_char_rot("Bip01_Neck1", Vector3(-hunch * 0.55, -spine_yaw * 0.4, 0.06))
	_set_bone_char_rot("Bip01_Head1", Vector3(-hunch * 0.65, -spine_yaw * 0.5, 0.13 + sin(_time * 1.9) * 0.05))

	# 2. Legs (character-space X: -angle swings leg FORWARD (+Z), +angle bends knee BACKWARD (-Z))
	if _anim_mode == 1:
		for is_left in [true, false]:
			var p := phase + (0.0 if is_left else PI)
			var sp := sin(p)
			var cp := cos(p)
			var hip_fwd := sp * 0.62 + 0.08
			var knee_bend := maxf(0.0, cp) * 0.85 + maxf(0.0, -sp) * 0.22 + 0.14
			var foot_pitch := clampf(hip_fwd - knee_bend, -0.35, 0.35)
			var pre := "Bip01_L_" if is_left else "Bip01_R_"
			_set_bone_char_rot(pre + "Thigh", Vector3(-hip_fwd, 0.0, 0.0))
			_set_bone_char_rot(pre + "Calf", Vector3(knee_bend, 0.0, 0.0))
			_set_bone_char_rot(pre + "Foot", Vector3(foot_pitch, 0.0, 0.0))
	else:
		# Grounded combat stance (left foot forward, knees slightly bent)
		_set_bone_char_rot("Bip01_L_Thigh", Vector3(-0.22, 0.08, 0.04))
		_set_bone_char_rot("Bip01_L_Calf", Vector3(0.26, 0.0, 0.0))
		_set_bone_char_rot("Bip01_L_Foot", Vector3(-0.04, 0.0, 0.0))
		_set_bone_char_rot("Bip01_R_Thigh", Vector3(0.14, -0.10, -0.04))
		_set_bone_char_rot("Bip01_R_Calf", Vector3(0.22, 0.0, 0.0))
		_set_bone_char_rot("Bip01_R_Foot", Vector3(-0.18, 0.0, 0.0))

	# 3. Right Sword Arm (-X pitches arm forward/up, -Y swings arm outward/right, +Z rolls inward)
	var r_arm_x := -0.38 - s * 0.36 * run_b
	var r_arm_y := -0.18
	var r_arm_z := -0.16 # bring slightly down from A-pose
	var r_fore_x := -0.52 + s * 0.16 * run_b
	var r_fore_y := 0.22

	if _anim_mode == 2:
		if atk_cycle < 0.55:
			var wt := smoothstep(0.0, 0.55, atk_cycle)
			r_arm_x = lerpf(-0.38, -2.15, wt)
			r_arm_y = lerpf(-0.18, -0.45, wt)
			r_arm_z = lerpf(-0.16, 0.25, wt)
			r_fore_x = lerpf(-0.52, -0.78, wt)
		elif atk_cycle < 0.78:
			var ct := smoothstep(0.55, 0.74, atk_cycle)
			r_arm_x = lerpf(-2.15, 0.22, ct)
			r_arm_y = lerpf(-0.45, 0.52, ct)
			r_arm_z = lerpf(0.25, -0.25, ct)
			r_fore_x = lerpf(-0.78, -0.18, ct)
		else:
			var rt := smoothstep(0.78, 1.0, atk_cycle)
			r_arm_x = lerpf(0.22, -0.38, rt)
			r_arm_y = lerpf(0.52, -0.18, rt)
			r_arm_z = lerpf(-0.25, -0.16, rt)
			r_fore_x = lerpf(-0.18, -0.52, rt)

	_set_bone_char_rot("Bip01_R_UpperArm", Vector3(r_arm_x, r_arm_y, r_arm_z))
	_set_bone_char_rot("Bip01_R_Forearm", Vector3(r_fore_x, r_fore_y, 0.0))
	_set_bone_char_rot("Bip01_R_Hand", Vector3(0.0, 0.0, 0.0))

	# 4. Left Shield Arm (braced protectively across chest/front)
	var l_arm_x := -0.52 + s * 0.18 * run_b
	var l_arm_y := 0.34
	var l_arm_z := 0.22
	var l_fore_x := -0.78
	var l_fore_y := -0.68 # fold forearm across front so buckler faces forward!
	if _anim_mode == 2 and atk_cycle < 0.55:
		l_arm_x = -0.68
		l_fore_y = -0.85

	_set_bone_char_rot("Bip01_L_UpperArm", Vector3(l_arm_x, l_arm_y, l_arm_z))
	_set_bone_char_rot("Bip01_L_Forearm", Vector3(l_fore_x, l_fore_y, 0.0))
	_set_bone_char_rot("Bip01_L_Hand", Vector3(0.0, 0.0, 0.0))


func _animate_option_a(delta: float) -> void:
	var rate := clampf(delta * 12.0, 0.0, 1.0)
	var phase := _time * (5.2 if _anim_mode == 1 else 1.8)
	var run_b := 1.0 if _anim_mode == 1 else 0.0
	var atk_cycle := fmod(_time, 1.65) / 1.65
	var is_windup := (_anim_mode == 2 and atk_cycle < 0.55)
	var is_cleave := (_anim_mode == 2 and atk_cycle >= 0.55 and atk_cycle < 0.80)

	if _opt_a_limbs.has("Torso"):
		var t_x := 0.24 if _anim_mode == 1 else (-0.12 if is_windup else (0.36 if is_cleave else 0.14 + sin(_time * 2.1) * 0.03))
		var t_y := -sin(phase) * 0.16 * run_b if _anim_mode == 1 else (-0.34 if is_windup else (0.40 if is_cleave else 0.06))
		_opt_a_limbs["Torso"].rotation.x = lerpf(_opt_a_limbs["Torso"].rotation.x, t_x, rate)
		_opt_a_limbs["Torso"].rotation.y = lerpf(_opt_a_limbs["Torso"].rotation.y, t_y, rate)
	if _opt_a_limbs.has("Head"):
		_opt_a_limbs["Head"].rotation.z = 0.14 + sin(_time * 1.85) * 0.05
	if _opt_a_limbs.has("Jaw"):
		var jaw_o := 0.44 + sin(_time * 26.0) * 0.08 if (is_windup or is_cleave) else 0.08 + absf(sin(_time * 2.4)) * 0.04
		_opt_a_limbs["Jaw"].rotation.x = lerpf(_opt_a_limbs["Jaw"].rotation.x, jaw_o, rate)

	var ar_x := -1.75 if is_windup else (0.95 if is_cleave else (-0.18 - sin(phase) * 0.40 * run_b))
	var fr_x := -0.58 if is_windup else (0.16 if is_cleave else (-0.34 + sin(phase) * 0.16 * run_b))
	var al_x := -0.55 if is_windup else (-0.36 + sin(phase) * 0.18 * run_b)
	if _opt_a_limbs.has("ArmR"):
		_opt_a_limbs["ArmR"].rotation.x = lerpf(_opt_a_limbs["ArmR"].rotation.x, ar_x, rate)
	if _opt_a_limbs.has("ForearmR"):
		_opt_a_limbs["ForearmR"].rotation.x = lerpf(_opt_a_limbs["ForearmR"].rotation.x, fr_x, rate)
	if _opt_a_limbs.has("ArmL"):
		_opt_a_limbs["ArmL"].rotation.x = lerpf(_opt_a_limbs["ArmL"].rotation.x, al_x, rate)
		_opt_a_limbs["ArmL"].rotation.y = 0.34
	if _opt_a_limbs.has("ForearmL"):
		_opt_a_limbs["ForearmL"].rotation.x = -0.44

	for side_i in [0, 1]:
		var ln := "LegL" if side_i == 0 else "LegR"
		var kn := "KneeL" if side_i == 0 else "KneeR"
		var p := phase + (0.0 if side_i == 0 else PI)
		var hip := sin(p) * 0.55 * run_b + 0.06
		var knee := -(maxf(0.0, cos(p)) * 0.75 + 0.12) * run_b - 0.08
		if _opt_a_limbs.has(ln):
			_opt_a_limbs[ln].rotation.x = lerpf(_opt_a_limbs[ln].rotation.x, hip, rate)
		if _opt_a_limbs.has(kn):
			_opt_a_limbs[kn].rotation.x = lerpf(_opt_a_limbs[kn].rotation.x, knee, rate)
