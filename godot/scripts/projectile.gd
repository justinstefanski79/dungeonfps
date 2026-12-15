class_name Projectile
extends Node3D

static var _fire_shader: Shader = null
static var _particle_tex: ImageTexture = null

var velocity: Vector3 = Vector3.ZERO
var gravity_scale: float = 0.0
var damage: float = 24.0
var splash_radius: float = 0.0
var from_player: bool = true
var color: Color = Color(1.0, 0.5, 0.12)
var lifetime: float = 4.0
var radius: float = 0.14
var is_bolt: bool = false
var piercing: bool = false
var astral_chain: bool = false
var burn_dps: float = 0.0
var burn_duration: float = 0.0
var guard_break: bool = false
var leave_magma_pool: bool = false
var homing_target: Node3D = null
var homing_turn: float = 0.0
var destructible_hp: float = 0.0
var is_parried: bool = false
var is_mortar_shell: bool = false
var source_node: Node3D = null

var combat_manager: CombatManager
var _light: OmniLight3D
var _base_energy: float = 1.8
var _age: float = 0.0
var _phase: float = 0.0
var _core_mesh: MeshInstance3D
var _shell_mesh: MeshInstance3D
var _hit_rids: Array[RID] = []
var _whiz_played: bool = false


func setup(pos: Vector3, vel: Vector3, dmg: float, p_from_player: bool, p_color: Color,
		p_gravity: float = 0.0, p_splash: float = 0.0, p_bolt: bool = false, p_radius: float = 0.14,
		p_piercing: bool = false, p_astral_chain: bool = false) -> void:
	global_position = pos
	velocity = vel
	damage = dmg
	from_player = p_from_player
	color = p_color
	gravity_scale = p_gravity
	splash_radius = p_splash
	is_bolt = p_bolt
	radius = p_radius
	piercing = p_piercing
	astral_chain = p_astral_chain
	_phase = randf() * TAU

	if is_bolt:
		_build_bolt_visuals()
	else:
		_build_fireball_visuals()

	_light = OmniLight3D.new()
	_light.light_color = color
	_base_energy = 3.2 if splash_radius > 0.0 else 2.2
	_light.light_energy = _base_energy
	_light.omni_range = 7.2 if splash_radius > 0.0 else 5.2
	_light.omni_attenuation = 1.25
	_light.light_volumetric_fog_energy = 1.75
	_light.shadow_enabled = false
	add_child(_light)

	if velocity.length_squared() > 0.01:
		look_at(global_position + velocity.normalized(), Vector3.UP)


func make_destructible(hp_val: float = 18.0) -> void:
	destructible_hp = hp_val
	var sb := StaticBody3D.new()
	sb.collision_layer = 4
	sb.collision_mask = 0
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = maxf(0.32, radius * 1.9)
	cs.shape = sph
	sb.add_child(cs)
	sb.set_meta("projectile_owner", self)
	add_child(sb)


func take_damage(amount: float, _knock: Vector3 = Vector3.ZERO, _hit_pos: Vector3 = Vector3.ZERO, _force_death: int = -1) -> bool:
	if destructible_hp <= 0.0:
		return false
	destructible_hp -= amount
	if destructible_hp <= 0.0:
		if combat_manager:
			combat_manager.spawn_spark_burst(global_position, Vector3.UP, color, 16, 0.35)
		queue_free()
		return true
	return false


func _build_bolt_visuals() -> void:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.022
	cyl.bottom_radius = 0.032
	cyl.height = 0.68
	mi.mesh = cyl
	mi.rotation.x = PI * 0.5

	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 4.5
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _build_fireball_visuals() -> void:
	if _fire_shader == null:
		_fire_shader = load("res://assets/shaders/fireball.gdshader") as Shader
	if _particle_tex == null:
		_particle_tex = TorchFX.create_soft_particle_tex()

	var is_hellfire := color.r > color.b + 0.25
	var core_col := Color(1.0, 0.97, 0.78) if is_hellfire else color.lerp(Color.WHITE, 0.75)
	var mid_col := color
	var outer_col := Color(0.64, 0.05, 0.01) if is_hellfire else Color(color.r * 0.32, color.g * 0.14, color.b * 0.42)

	# 1. Churning incandescent flame core (vertex-displaced fire shader)
	var core_sph := SphereMesh.new()
	core_sph.radius = radius * 1.05
	core_sph.height = radius * 2.10
	core_sph.radial_segments = 18
	core_sph.rings = 12

	var core_mat := ShaderMaterial.new()
	core_mat.shader = _fire_shader
	core_mat.set_shader_parameter("core_color", core_col)
	core_mat.set_shader_parameter("mid_color", mid_col)
	core_mat.set_shader_parameter("outer_color", outer_col)
	core_mat.set_shader_parameter("emission_strength", 3.8)
	core_mat.set_shader_parameter("noise_scale", 2.6 / maxf(radius, 0.10))
	core_mat.set_shader_parameter("flow_speed", 6.8)
	core_mat.set_shader_parameter("displace_amp", radius * 0.34)
	core_mat.set_shader_parameter("is_shell", 0.0)

	_core_mesh = MeshInstance3D.new()
	_core_mesh.mesh = core_sph
	_core_mesh.material_override = core_mat
	_core_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_core_mesh)

	# 2. Outer alpha-eroded flame halo & whipping comet tail
	var shell_sph := SphereMesh.new()
	shell_sph.radius = radius * 1.42
	shell_sph.height = radius * 2.84
	shell_sph.radial_segments = 16
	shell_sph.rings = 10

	var shell_mat := ShaderMaterial.new()
	shell_mat.shader = _fire_shader
	shell_mat.set_shader_parameter("core_color", core_col)
	shell_mat.set_shader_parameter("mid_color", mid_col)
	shell_mat.set_shader_parameter("outer_color", outer_col)
	shell_mat.set_shader_parameter("emission_strength", 2.8)
	shell_mat.set_shader_parameter("noise_scale", 2.1 / maxf(radius, 0.10))
	shell_mat.set_shader_parameter("flow_speed", 8.5)
	shell_mat.set_shader_parameter("displace_amp", radius * 0.56)
	shell_mat.set_shader_parameter("is_shell", 1.0)

	_shell_mesh = MeshInstance3D.new()
	_shell_mesh.mesh = shell_sph
	_shell_mesh.material_override = shell_mat
	_shell_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shell_mesh)

	if DisplayServer.get_name() == "headless":
		return

	# 3. World-space billowing flame plume wake
	var flame_p := GPUParticles3D.new()
	flame_p.amount = 26
	flame_p.lifetime = 0.28
	flame_p.randomness = 0.35
	flame_p.local_coords = false

	var flame_proc := ParticleProcessMaterial.new()
	flame_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	flame_proc.emission_sphere_radius = radius * 0.65
	flame_proc.direction = Vector3(0.0, 0.35, 1.0)
	flame_proc.spread = 28.0
	flame_proc.gravity = Vector3(0.0, 1.6, 0.0)
	flame_proc.initial_velocity_min = 0.4
	flame_proc.initial_velocity_max = 1.5
	flame_proc.scale_min = radius * 1.6
	flame_proc.scale_max = radius * 2.9

	var grad := Gradient.new()
	grad.set_color(0, Color(core_col.r, core_col.g, core_col.b, 0.95))
	grad.add_point(0.32, Color(mid_col.r, mid_col.g, mid_col.b, 0.85))
	grad.add_point(0.72, Color(outer_col.r, outer_col.g, outer_col.b, 0.48))
	grad.set_color(1, Color(0.12, 0.04, 0.02, 0.0))
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = grad
	flame_proc.color_ramp = grad_tex
	flame_p.process_material = flame_proc

	var flame_quad := QuadMesh.new()
	flame_quad.size = Vector2(0.85, 0.85)
	var flame_mat := StandardMaterial3D.new()
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	flame_mat.vertex_color_use_as_albedo = true
	flame_mat.albedo_texture = _particle_tex
	flame_mat.emission_enabled = true
	flame_mat.emission = mid_col
	flame_mat.emission_energy_multiplier = 2.4
	flame_quad.material = flame_mat
	flame_p.draw_pass_1 = flame_quad
	add_child(flame_p)

	# 4. Crackling trailing ember sparks
	var ember_p := GPUParticles3D.new()
	ember_p.amount = 16
	ember_p.lifetime = 0.46
	ember_p.randomness = 0.55
	ember_p.local_coords = false

	var ember_proc := ParticleProcessMaterial.new()
	ember_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	ember_proc.emission_sphere_radius = radius * 0.9
	ember_proc.direction = Vector3(0.0, 0.25, 1.0)
	ember_proc.spread = 52.0
	ember_proc.gravity = Vector3(0.0, 1.8, 0.0)
	ember_proc.initial_velocity_min = 0.9
	ember_proc.initial_velocity_max = 2.6
	ember_proc.scale_min = 0.035
	ember_proc.scale_max = 0.085
	ember_proc.color = Color(1.0, 0.78, 0.30, 1.0) if is_hellfire else core_col
	ember_p.process_material = ember_proc

	var ember_quad := QuadMesh.new()
	ember_quad.size = Vector2(0.14, 0.14)
	var ember_mat := StandardMaterial3D.new()
	ember_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ember_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	ember_mat.vertex_color_use_as_albedo = true
	ember_mat.albedo_texture = _particle_tex
	ember_quad.material = ember_mat
	ember_p.draw_pass_1 = ember_quad
	add_child(ember_p)


func detonate_now(radius_mult: float = 1.0) -> void:
	if not is_inside_tree():
		return
	splash_radius = maxf(splash_radius, 3.6) * radius_mult
	if combat_manager:
		combat_manager.resolve_projectile_impact(self, global_position, Vector3.UP, null)
	queue_free()


func deflect_by_player(aim_dir: Vector3) -> void:
	if from_player or is_parried:
		return
	from_player = true
	is_parried = true
	damage *= 2.6
	guard_break = true
	splash_radius = maxf(splash_radius, 2.8)
	homing_target = source_node if (source_node != null and is_instance_valid(source_node)) else null
	homing_turn = 3.2 if homing_target != null else 0.0
	var spd := maxf(26.0, velocity.length() * 1.85)
	velocity = aim_dir.normalized() * spd
	lifetime = 4.0
	color = Color(1.0, 0.88, 0.28)
	if _light != null:
		_light.light_color = color
		_light.light_energy = 4.8
	if combat_manager:
		combat_manager.spawn_spark_burst(global_position, aim_dir, color, 26, 0.35)
		combat_manager._trigger_hitstop(0.055)


func _physics_process(delta: float) -> void:
	_age += delta
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
		return

	# Near-miss supersonic projectile whiz-by Foley!
	if not from_player and not _whiz_played and combat_manager != null and combat_manager.player != null and combat_manager.player.camera != null:
		var dist_cam := global_position.distance_to(combat_manager.player.camera.global_position)
		if dist_cam < 2.4 and dist_cam > 0.55:
			_whiz_played = true
			if combat_manager.combat_audio:
				combat_manager.combat_audio.play_3d("bullet_whiz", global_position, 0.16, -4.5)

	# Iron Parry projectile deflection check!
	if not from_player and not is_parried and combat_manager != null and combat_manager.player != null and combat_manager.player.is_parrying():
		var p := combat_manager.player
		var cam_p := p.camera.global_position
		var cam_f := -p.camera.global_transform.basis.z.normalized()
		var to_me := global_position - cam_p
		if to_me.length() <= 2.95 and cam_f.dot(to_me.normalized()) > 0.20:
			deflect_by_player(cam_f)
			p.notify_parry_success()

	if _core_mesh:
		_core_mesh.rotation.z += delta * 4.8
	if _shell_mesh:
		_shell_mesh.rotation.z -= delta * 6.8
	if _light:
		var flick := 1.0 + sin(_age * 28.0 + _phase) * 0.22 + sin(_age * 47.0 + _phase * 1.7) * 0.14
		_light.light_energy = _base_energy * flick

	if gravity_scale != 0.0:
		velocity.y -= 18.0 * gravity_scale * delta

	if homing_target != null and is_instance_valid(homing_target) and homing_turn > 0.0:
		var desired := ((homing_target.global_position + Vector3(0.0, 1.15, 0.0)) - global_position)
		if desired.length_squared() > 0.04:
			var spd := velocity.length()
			var new_dir := velocity.normalized().lerp(desired.normalized(), clampf(homing_turn * delta, 0.0, 1.0)).normalized()
			velocity = new_dir * spd

	var prev := global_position
	var next := prev + velocity * delta
	if velocity.length_squared() > 0.01:
		look_at(next, Vector3.UP)

	var space := get_world_3d().direct_space_state
	var mask := (1 | 4) if from_player else (1 | 2)
	var q := PhysicsRayQueryParameters3D.create(prev, next, mask)
	if not _hit_rids.is_empty():
		q.exclude = _hit_rids
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var hit_pos: Vector3 = hit.position
		var hit_norm: Vector3 = hit.normal
		var collider = hit.collider
		if piercing and collider and collider.has_method("take_damage"):
			var rid_val: RID = hit.rid
			if not _hit_rids.has(rid_val):
				_hit_rids.append(rid_val)
			if combat_manager:
				combat_manager.resolve_projectile_impact(self, hit_pos, hit_norm, collider)
			global_position = next
			return
		if combat_manager:
			combat_manager.resolve_projectile_impact(self, hit_pos, hit_norm, collider)
		queue_free()
		return

	global_position = next
