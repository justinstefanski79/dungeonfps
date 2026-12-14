class_name FacilityMaterials
extends RefCounted

# Static cache of procedural PBR ShaderMaterials for above-ground military/research facility levels.
# Generates clean tileable 128x128 albedo/normal/roughness/AO textures once per session.

static var _cache: Dictionary = {}


static func get_material(key: String) -> ShaderMaterial:
	if _cache.has(key):
		return _cache[key]
	var mat := _build_material(key)
	_cache[key] = mat
	return mat


static func _hash2(x: int, y: int) -> float:
	var n: int = (x * 374761393 + y * 668265263) ^ ((x * 1274126177) >> 3)
	n = (n ^ (n >> 13)) * 1274126177
	return float((n ^ (n >> 16)) & 0xFFFF) / 65535.0


static func _build_material(key: String) -> ShaderMaterial:
	var sz := 128
	var alb := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var nrm := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var rgh := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var ao := Image.create(sz, sz, false, Image.FORMAT_RGBA8)

	var heights := PackedFloat32Array()
	heights.resize(sz * sz)

	for y in sz:
		for x in sz:
			var u := float(x) / float(sz)
			var v := float(y) / float(sz)
			var grain := (_hash2(x, y) - 0.5) * 0.06
			var fine := (_hash2(x >> 1, y >> 1) - 0.5) * 0.05
			var col := Color(0.68, 0.70, 0.72)
			var rough_v := 0.78
			var ao_v := 0.96
			var h := 0.5 + grain * 0.5

			match key:
				"concrete_wall":
					# Clean poured concrete architectural panels with form-tie seams & bolt dimples
					var seam_h := (y % 64 < 2)
					var seam_v := (x % 64 < 2)
					var base := 0.67 + grain + fine * 0.8 + sin(v * TAU * 2.0) * 0.015
					col = Color(base * 0.97, base * 0.99, base * 1.02)
					rough_v = 0.80 + grain * 0.5
					if seam_h or seam_v:
						col *= 0.72
						ao_v = 0.62
						h = 0.15
					# Form-tie recessed bolts near panel corners
					var px := x % 64
					var py := y % 64
					for bx in [10, 54]:
						for by in [10, 54]:
							var dx: int = px - int(bx)
							var dy: int = py - int(by)
							var d2: int = dx * dx + dy * dy
							if d2 <= 5:
								col *= 0.65
								ao_v = 0.55
								h = 0.10
				"facility_floor":
					# Clean industrial epoxy concrete tiles with subtle sheen
					var tile_seam := (x % 32 == 0 or y % 32 == 0)
					var base := 0.52 + grain * 0.7 + fine * 0.4
					var checker := 0.025 if (((x >> 5) + (y >> 5)) & 1) == 0 else -0.015
					col = Color((base + checker) * 0.94, (base + checker) * 0.97, (base + checker) * 1.03)
					rough_v = 0.44 + grain * 0.4
					if tile_seam:
						col *= 0.76
						ao_v = 0.70
						rough_v = 0.82
						h = 0.22
				"steel_panel":
					# Brushed military bulkhead steel with horizontal rib & rivets
					var brush := (_hash2(x >> 2, y) - 0.5) * 0.05
					var base := 0.42 + brush + grain * 0.4
					col = Color(base * 0.94, base * 0.98, base * 1.06)
					rough_v = 0.40 + brush * 0.5
					if y % 64 < 2 or x % 64 < 2:
						col *= 0.65
						ao_v = 0.58
						h = 0.18
					elif (y % 64 == 6 or y % 64 == 58) and (x % 16 == 8):
						col *= 1.12
						h = 0.85
				"hazard_floor":
					# Dark industrial floor with diagonal yellow-and-black safety striping
					var diag := (x + y) % 32
					var is_yellow := diag < 14
					if is_yellow:
						var base := 0.82 + grain * 0.6
						col = Color(base, base * 0.68, base * 0.12)
						rough_v = 0.56
					else:
						var base := 0.18 + grain * 0.5
						col = Color(base, base * 1.02, base * 1.06)
						rough_v = 0.66
					if y < 6 or y > sz - 7:
						col = Color(0.28 + grain, 0.30 + grain, 0.33 + grain)
						h = 0.62

			heights[y * sz + x] = h
			alb.set_pixel(x, y, Color(clampf(col.r, 0.0, 1.0), clampf(col.g, 0.0, 1.0), clampf(col.b, 0.0, 1.0), 1.0))
			var rv := clampf(rough_v, 0.15, 0.98)
			rgh.set_pixel(x, y, Color(rv, rv, rv, 1.0))
			var av := clampf(ao_v, 0.35, 1.0)
			ao.set_pixel(x, y, Color(av, av, av, 1.0))

	# Derive tangent-space normal map from heightfield
	for y in sz:
		for x in sz:
			var hl := heights[y * sz + ((x - 1 + sz) % sz)]
			var hr := heights[y * sz + ((x + 1) % sz)]
			var hu := heights[((y - 1 + sz) % sz) * sz + x]
			var hd := heights[((y + 1) % sz) * sz + x]
			var nv := Vector3((hl - hr) * 2.2, (hu - hd) * 2.2, 1.0).normalized()
			nrm.set_pixel(x, y, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5, 1.0))

	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/triplanar_pbr.gdshader")
	mat.set_shader_parameter("albedo_tex", ImageTexture.create_from_image(alb))
	mat.set_shader_parameter("normal_tex", ImageTexture.create_from_image(nrm))
	mat.set_shader_parameter("roughness_tex", ImageTexture.create_from_image(rgh))
	mat.set_shader_parameter("ao_tex", ImageTexture.create_from_image(ao))
	mat.set_shader_parameter("uv_scale", 0.34 if key == "hazard_floor" else 0.28)
	mat.set_shader_parameter("albedo_tint", Color.WHITE)
	mat.set_shader_parameter("normal_strength", 1.10)
	mat.set_shader_parameter("metallic_val", 0.65 if key == "steel_panel" else 0.05)
	mat.set_shader_parameter("roughness_scale", 1.0)
	mat.set_shader_parameter("use_emissive", false)
	return mat
