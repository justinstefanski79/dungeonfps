class_name TorchFX
extends Node3D

var light_color: Color = Color(1.0, 0.56, 0.22)
var light_energy: float = 4.2
var light_range: float = 15.0
var cast_shadows: bool = true
var flame_scale: float = 1.0

var _light: OmniLight3D
var _phase: float = 0.0
var _time: float = 0.0


static func create_soft_particle_tex() -> ImageTexture:
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in sz:
		for x in sz:
			var dx := (float(x) / float(sz - 1)) * 2.0 - 1.0
			var dy := (float(y) / float(sz - 1)) * 2.0 - 1.0
			var r := sqrt(dx * dx + dy * dy)
			var a := clampf(exp(-r * r * 4.2) * (1.0 - smoothstep(0.75, 1.0, r)), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


static var _shared_tex: ImageTexture = null


func _ready() -> void:
	_phase = randf() * TAU
	if _shared_tex == null:
		_shared_tex = create_soft_particle_tex()

	# Flickering volumetric OmniLight3D
	_light = OmniLight3D.new()
	_light.light_color = light_color
	_light.light_energy = light_energy
	_light.omni_range = light_range
	_light.omni_attenuation = 1.12
	_light.light_volumetric_fog_energy = 1.55
	_light.shadow_enabled = cast_shadows
	_light.shadow_bias = 0.06
	_light.shadow_blur = 1.8
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 28.0
	_light.distance_fade_length = 10.0
	_light.position = Vector3(0.0, 0.16 * flame_scale, 0.0)
	add_child(_light)

	# 1. Additive rising flame tongues
	var flame_p := GPUParticles3D.new()
	flame_p.amount = 18
	flame_p.lifetime = 0.62
	flame_p.randomness = 0.35
	flame_p.position = Vector3(0.0, 0.04 * flame_scale, 0.0)

	var flame_proc := ParticleProcessMaterial.new()
	flame_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	flame_proc.emission_sphere_radius = 0.08 * flame_scale
	flame_proc.direction = Vector3(0.0, 1.0, 0.0)
	flame_proc.spread = 16.0
	flame_proc.gravity = Vector3(0.0, 1.4, 0.0)
	flame_proc.initial_velocity_min = 0.35 * flame_scale
	flame_proc.initial_velocity_max = 0.85 * flame_scale
	flame_proc.scale_min = 0.24 * flame_scale
	flame_proc.scale_max = 0.44 * flame_scale

	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.96, 0.78, 0.95))
	grad.add_point(0.35, Color(light_color.r, light_color.g, light_color.b, 0.88))
	grad.set_color(1, Color(light_color.r * 0.6, light_color.g * 0.2, 0.02, 0.0))
	var grad_tex := GradientTexture1D.new()
	grad_tex.gradient = grad
	flame_proc.color_ramp = grad_tex
	flame_p.process_material = flame_proc

	var flame_mesh := QuadMesh.new()
	flame_mesh.size = Vector2(0.55, 0.78) * flame_scale
	var flame_mat := StandardMaterial3D.new()
	flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flame_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	flame_mat.vertex_color_use_as_albedo = true
	flame_mat.albedo_texture = _shared_tex
	flame_mat.emission_enabled = true
	flame_mat.emission = light_color
	flame_mat.emission_energy_multiplier = 2.6
	flame_mesh.material = flame_mat
	flame_p.draw_pass_1 = flame_mesh
	flame_p.visibility_range_end = 36.0
	add_child(flame_p)

	# 2. Rising hot ember sparks
	var ember_p := GPUParticles3D.new()
	ember_p.amount = 10
	ember_p.lifetime = 1.45
	ember_p.randomness = 0.5
	ember_p.position = Vector3(0.0, 0.14 * flame_scale, 0.0)

	var ember_proc := ParticleProcessMaterial.new()
	ember_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	ember_proc.emission_sphere_radius = 0.12 * flame_scale
	ember_proc.direction = Vector3(0.0, 1.0, 0.0)
	ember_proc.spread = 32.0
	ember_proc.gravity = Vector3(0.0, 0.45, 0.0)
	ember_proc.initial_velocity_min = 0.45
	ember_proc.initial_velocity_max = 1.25
	ember_proc.scale_min = 0.035 * flame_scale
	ember_proc.scale_max = 0.075 * flame_scale
	ember_proc.color = Color(1.0, 0.75, 0.30, 1.0)
	ember_p.process_material = ember_proc

	var ember_mesh := QuadMesh.new()
	ember_mesh.size = Vector2(0.12, 0.12) * flame_scale
	var ember_mat := StandardMaterial3D.new()
	ember_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ember_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	ember_mat.vertex_color_use_as_albedo = true
	ember_mat.albedo_texture = _shared_tex
	ember_mesh.material = ember_mat
	ember_p.draw_pass_1 = ember_mesh
	ember_p.visibility_range_end = 30.0
	add_child(ember_p)


func _process(delta: float) -> void:
	_time += delta
	if _light:
		var fl := 0.88 \
			+ 0.11 * sin(_time * 7.8 + _phase) \
			+ 0.06 * sin(_time * 18.3 + _phase * 2.1) \
			+ 0.03 * sin(_time * 31.7 + _phase * 0.7)
		_light.light_energy = light_energy * fl
