class_name FacilityMaterials
extends RefCounted

# Static cache of procedural aged/weathered PBR ShaderMaterials for above-ground military/research facility levels.
# Generates tileable 256x256 albedo/normal/roughness/AO textures with patina, rust runoff, and wear once per session.

static var _cache: Dictionary = {}
static var _macro_noise_tex: ImageTexture = null
static var _lava_noise_tex: ImageTexture = null


static func get_macro_noise_tex() -> ImageTexture:
	if _macro_noise_tex != null:
		return _macro_noise_tex
	var sz := 256
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in sz:
		for x in sz:
			var u := float(x) / float(sz)
			var v := float(y) / float(sz)
			var r := _fbm_tile(u, v, 4, 17) # macro mottle
			var g := _fbm_tile(u, v, 12, 83) # fine detail grit
			var b := _fbm_tile(u, v, 8, 149) # streak / patina variation
			var a := _fbm_tile(u, v, 6, 227) # damp / soot cloud
			img.set_pixel(x, y, Color(r, g, b, a))
	img.generate_mipmaps()
	_macro_noise_tex = ImageTexture.create_from_image(img)
	return _macro_noise_tex


static func get_lava_noise_tex() -> ImageTexture:
	if _lava_noise_tex != null:
		return _lava_noise_tex
	var sz := 256
	var heights := PackedFloat32Array()
	heights.resize(sz * sz)
	var detail := PackedFloat32Array()
	detail.resize(sz * sz)
	for y in sz:
		for x in sz:
			var u := float(x) / float(sz)
			var v := float(y) / float(sz)
			var qx := _fbm_tile(u, v, 4, 19)
			var qy := _fbm_tile(u + 0.37, v + 0.19, 4, 67)
			var f := _fbm_tile(u + qx * 0.24, v + qy * 0.24, 6, 131)
			var ridge := 1.0 - absf(f * 2.0 - 1.0)
			heights[y * sz + x] = clampf(pow(ridge, 1.55) * 0.82 + f * 0.26, 0.0, 1.0)
			detail[y * sz + x] = _fbm_tile(u, v, 10, 211)
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in sz:
		for x in sz:
			var h := heights[y * sz + x]
			var hl := heights[y * sz + ((x - 1 + sz) % sz)]
			var hr := heights[y * sz + ((x + 1) % sz)]
			var hu := heights[((y - 1 + sz) % sz) * sz + x]
			var hd := heights[((y + 1) % sz) * sz + x]
			var gx := clampf((hl - hr) * 2.4 * 0.5 + 0.5, 0.0, 1.0)
			var gz := clampf((hu - hd) * 2.4 * 0.5 + 0.5, 0.0, 1.0)
			img.set_pixel(x, y, Color(h, gx, gz, detail[y * sz + x]))
	img.generate_mipmaps()
	_lava_noise_tex = ImageTexture.create_from_image(img)
	return _lava_noise_tex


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


static func _vnoise_tile(fx: float, fy: float, period: int, seed_off: int = 0) -> float:
	var ix0 := int(floor(fx))
	var iy0 := int(floor(fy))
	var tx := fx - float(ix0)
	var ty := fy - float(iy0)
	tx = tx * tx * (3.0 - 2.0 * tx)
	ty = ty * ty * (3.0 - 2.0 * ty)
	var x0 := ((ix0 % period) + period) % period + seed_off
	var y0 := ((iy0 % period) + period) % period + seed_off
	var x1 := (((ix0 + 1) % period) + period) % period + seed_off
	var y1 := (((iy0 + 1) % period) + period) % period + seed_off
	var n00 := _hash2(x0, y0)
	var n10 := _hash2(x1, y0)
	var n01 := _hash2(x0, y1)
	var n11 := _hash2(x1, y1)
	return lerpf(lerpf(n00, n10, tx), lerpf(n01, n11, tx), ty)


static func _fbm_tile(u: float, v: float, base_period: int, seed_off: int = 0) -> float:
	var n := _vnoise_tile(u * float(base_period), v * float(base_period), base_period, seed_off) * 0.55
	n += _vnoise_tile(u * float(base_period * 2), v * float(base_period * 2), base_period * 2, seed_off + 31) * 0.30
	n += _vnoise_tile(u * float(base_period * 4), v * float(base_period * 4), base_period * 4, seed_off + 73) * 0.15
	return n


static func _build_material(key: String) -> ShaderMaterial:
	var sz := 256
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
			var grain := (_hash2(x, y) - 0.5) * 0.08
			var fine := (_hash2(x >> 1, y >> 1) - 0.5) * 0.06
			var mottle := _fbm_tile(u, v, 4, 11)
			var grime_n := _fbm_tile(u, v, 8, 57)
			var col := Color(0.46, 0.45, 0.43)
			var rough_v := 0.84
			var ao_v := 0.94
			var h := 0.5 + grain * 0.55 + (grime_n - 0.5) * 0.14

			match key:
				"concrete_wall":
					# Aged poured concrete architectural panels: aggregate pitting, spalled seams, water staining & rusty form-tie drips
					var panel_x := x % 128
					var panel_y := y % 128
					var seam_h := (panel_y < 3)
					var seam_v := (panel_x < 3)
					# Slightly warmer weathered concrete base (realistic PBR luminance ~0.44-0.52)
					var base := 0.46 + (mottle - 0.5) * 0.14 + (grime_n - 0.5) * 0.08 + grain + fine * 0.6
					col = Color(base * 1.00, base * 0.98, base * 0.94)
					rough_v = 0.84 + (0.5 - mottle) * 0.16 + grain * 0.5

					# Subtle horizontal pour-lift banding and damp mineral staining
					var lift_band := sin(v * TAU * 4.0 + mottle * 1.4) * 0.018
					col = Color(col.r + lift_band, col.g + lift_band * 0.95, col.b + lift_band * 0.85)

					# Aggregate micro-pitting (air pockets in aged poured concrete)
					var pit := _hash2(x >> 1, y >> 1)
					if pit > 0.965:
						col *= 0.72
						ao_v *= 0.78
						h -= 0.18
						rough_v = minf(0.97, rough_v + 0.08)

					# Dark grime/efflorescence bleed along seams
					var near_seam: float = minf(float(min(panel_x, 128 - panel_x)), float(min(panel_y, 128 - panel_y)))
					if near_seam < 11.0:
						var edge_f := (1.0 - near_seam / 11.0) * (0.55 + 0.45 * grime_n)
						col = col.lerp(Color(0.24, 0.22, 0.19), edge_f * 0.42)
						ao_v *= lerpf(1.0, 0.76, edge_f)
						rough_v = minf(0.98, rough_v + edge_f * 0.08)

					if seam_h or seam_v:
						col *= 0.52
						ao_v = 0.48
						h = 0.12
						rough_v = 0.94

					# Fine hairline crack running diagonally across one panel
					var crack_d := absf((u * 1.15 + v * 0.72 - 0.88) + (grime_n - 0.5) * 0.06)
					if crack_d < 0.0045 and mottle > 0.42:
						var cf := 1.0 - crack_d / 0.0045
						col *= lerpf(1.0, 0.46, cf)
						ao_v *= lerpf(1.0, 0.55, cf)
						h -= 0.24 * cf

					# Form-tie recessed bolts with rust runoff streaks dripping downward
					for bx in [20, 108]:
						for by in [20, 108]:
							var dx: int = panel_x - int(bx)
							var dy: int = panel_y - int(by)
							var d2: int = dx * dx + dy * dy
							if d2 <= 16:
								col = Color(0.22, 0.17, 0.14)
								ao_v = 0.44
								h = 0.08
								rough_v = 0.90
							elif dy > 2 and dy < 44 and abs(dx) <= 6:
								var sway := int((grime_n - 0.5) * 4.0)
								var sx: float = absf(float(dx + sway))
								var drip_w: float = lerpf(4.5, 1.5, float(dy) / 44.0)
								if sx < drip_w:
									var df: float = (1.0 - float(dy) / 44.0) * (1.0 - sx / drip_w) * (0.65 + 0.35 * grime_n)
									col = col.lerp(Color(0.36, 0.20, 0.11), df * 0.58)
									rough_v = minf(0.96, rough_v + df * 0.07)

				"facility_floor":
					# Worn industrial concrete/epoxy tiles: scuffed traffic lanes, grime-filled joints & patchy oil sheen
					var tx := x % 64
					var ty := y % 64
					var tile_seam := (tx < 2 or ty < 2)
					var checker := 0.022 if (((x >> 6) + (y >> 6)) & 1) == 0 else -0.016
					var base := 0.36 + checker + (mottle - 0.5) * 0.12 + (grime_n - 0.5) * 0.06 + grain * 0.7
					col = Color(base * 0.96, base * 0.97, base * 0.98)
					# Epoxy worn away in patches: mostly matte concrete (0.62-0.86), damp/oily patches shinier (0.48)
					rough_v = 0.68 + (mottle - 0.5) * 0.26 + grain * 0.4

					# Scuff streaks & boot/cart wear
					var scuff := _vnoise_tile(u * 16.0, v * 3.0, 16, 101)
					if scuff > 0.72:
						var sf := (scuff - 0.72) / 0.28
						col *= lerpf(1.0, 0.76, sf * 0.65)
						rough_v = minf(0.94, rough_v + sf * 0.14)

					# Subtle oil/grease darkening
					if mottle < 0.34:
						var oil_f := (0.34 - mottle) / 0.34
						col = col.lerp(Color(0.16, 0.15, 0.13), oil_f * 0.42)
						rough_v = maxf(0.36, rough_v - oil_f * 0.22)

					# Grime halo around expansion joints
					var near_j: float = minf(float(min(tx, 64 - tx)), float(min(ty, 64 - ty)))
					if near_j < 6.0:
						var jf := (1.0 - near_j / 6.0) * (0.5 + 0.5 * grime_n)
						col *= lerpf(1.0, 0.72, jf)
						ao_v *= lerpf(1.0, 0.75, jf)
						rough_v = minf(0.96, rough_v + jf * 0.14)

					if tile_seam:
						col *= 0.55
						ao_v = 0.52
						rough_v = 0.94
						h = 0.18

				"steel_panel":
					# Weathered military bulkhead steel: brushed gunmetal, oxidized patina, rust bloom around seams & rivets
					var px := x % 128
					var py := y % 128
					var brush := (_hash2(x >> 2, y) - 0.5) * 0.06
					var base := 0.31 + brush + (mottle - 0.5) * 0.10 + grain * 0.4
					col = Color(base * 0.94, base * 0.97, base * 1.01)
					rough_v = 0.52 + (0.5 - mottle) * 0.22 + brush * 0.5

					# Rust/oxidation patches creeping across panel surface
					var rust_n := _fbm_tile(u, v, 6, 137)
					var near_edge: float = minf(float(min(px, 128 - px)), float(min(py, 128 - py)))
					var edge_rust: float = clampf(1.0 - near_edge / 16.0, 0.0, 1.0)
					var rust_mask: float = clampf((rust_n - 0.56) * 2.6 + edge_rust * (0.35 + 0.65 * grime_n) * 0.75, 0.0, 1.0)
					if rust_mask > 0.05:
						var rust_col := Color(0.34, 0.18, 0.10).lerp(Color(0.24, 0.14, 0.09), grime_n)
						col = col.lerp(rust_col, rust_mask * 0.68)
						rough_v = lerpf(rough_v, 0.90, rust_mask * 0.85)
						h += (grime_n - 0.5) * 0.12 * rust_mask

					# Subtle metallic scratch highlights
					var scratch := _vnoise_tile(u * 24.0, v * 4.0, 24, 211)
					if scratch > 0.88 and rust_mask < 0.25:
						col *= 1.20
						rough_v = maxf(0.28, rough_v - 0.18)

					# Panel seams & riveted border
					if py < 3 or px < 3:
						col *= 0.48
						ao_v = 0.46
						h = 0.14
						rough_v = 0.90
					elif (py >= 10 and py <= 14 or py >= 114 and py <= 118) and (px % 24 >= 10 and px % 24 <= 14):
						var rx := (px % 24) - 12
						var ry := (py - 12) if py < 64 else (py - 116)
						if rx * rx + ry * ry <= 5:
							col = col.lerp(Color(0.46, 0.44, 0.42), 0.35)
							h = 0.86
							rough_v = 0.46

				"hazard_floor":
					# Scuffed, chipped, oil-stained yellow-and-black industrial safety striping
					var diag := (x + y) % 64
					var is_yellow := diag < 28
					var chip_n := _fbm_tile(u, v, 10, 193)
					var chipped := (chip_n > 0.69)
					if chipped:
						# Worn paint revealing dark concrete underneath
						var cbase := 0.24 + grain * 0.7 + (mottle - 0.5) * 0.08
						col = Color(cbase, cbase * 0.99, cbase * 0.96)
						rough_v = 0.86
						h = 0.40
					elif is_yellow:
						# Muted aged industrial safety ochre (never neon/blown-out)
						var ybase := 0.58 + (mottle - 0.5) * 0.12 + grain * 0.6
						col = Color(ybase, ybase * 0.72, ybase * 0.16)
						rough_v = 0.70 + (0.5 - grime_n) * 0.14
					else:
						var dbase := 0.17 + (mottle - 0.5) * 0.06 + grain * 0.5
						col = Color(dbase, dbase * 1.01, dbase * 1.03)
						rough_v = 0.76

					# Oil/tire grime darkening across the hazard strip
					var dirt := clampf((0.46 - mottle) * 1.8, 0.0, 0.55)
					col = col.lerp(Color(0.14, 0.13, 0.11), dirt)
					rough_v = lerpf(rough_v, 0.56, dirt * 0.5)

					if y < 10 or y > sz - 11:
						var bbase := 0.24 + grain + (mottle - 0.5) * 0.08
						col = Color(bbase, bbase * 1.01, bbase * 1.02)
						h = 0.60
						rough_v = 0.80

			heights[y * sz + x] = h
			alb.set_pixel(x, y, Color(clampf(col.r, 0.0, 1.0), clampf(col.g, 0.0, 1.0), clampf(col.b, 0.0, 1.0), 1.0))
			var rv := clampf(rough_v, 0.22, 0.98)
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
			var nv := Vector3((hl - hr) * 2.6, (hu - hd) * 2.6, 1.0).normalized()
			nrm.set_pixel(x, y, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5, 1.0))

	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/triplanar_pbr.gdshader")
	mat.set_shader_parameter("albedo_tex", ImageTexture.create_from_image(alb))
	mat.set_shader_parameter("normal_tex", ImageTexture.create_from_image(nrm))
	mat.set_shader_parameter("roughness_tex", ImageTexture.create_from_image(rgh))
	mat.set_shader_parameter("ao_tex", ImageTexture.create_from_image(ao))
	mat.set_shader_parameter("macro_noise_tex", get_macro_noise_tex())
	mat.set_shader_parameter("pom_depth", 0.022 if key == "concrete_wall" else (0.018 if key == "steel_panel" else 0.012))
	mat.set_shader_parameter("uv_scale", 0.30 if key == "hazard_floor" else 0.25)
	mat.set_shader_parameter("albedo_tint", Color.WHITE)
	mat.set_shader_parameter("albedo_boost", 1.0)
	mat.set_shader_parameter("normal_strength", 1.25)
	mat.set_shader_parameter("metallic_val", 0.52 if key == "steel_panel" else 0.04)
	mat.set_shader_parameter("roughness_scale", 1.0)
	mat.set_shader_parameter("ao_strength", 0.92)
	mat.set_shader_parameter("floor_grime_height", 1.55)
	mat.set_shader_parameter("floor_grime_strength", 0.42 if key == "concrete_wall" else 0.36)
	mat.set_shader_parameter("weathering_strength", 0.58 if key == "concrete_wall" else (0.55 if key == "steel_panel" else 0.46))
	mat.set_shader_parameter("streak_strength", 0.62 if key == "concrete_wall" else (0.48 if key == "steel_panel" else 0.0))
	mat.set_shader_parameter("patina_color", Color(0.36, 0.22, 0.13) if key == "steel_panel" else (Color(0.30, 0.26, 0.20) if key == "concrete_wall" else Color(0.22, 0.21, 0.18)))
	mat.set_shader_parameter("use_emissive", false)
	return mat
