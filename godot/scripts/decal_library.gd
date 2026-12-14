class_name DecalLibrary
extends RefCounted

enum Kind {
	FRESH_BLOOD,
	DRIED_BLOOD,
	SCORCH,
	MELT_SLAG,
	ARCANE_BURN,
	SIGIL_SPAWN,
	SIGIL_SHRINE,
	SIGIL_BOSS,
	TRAP_WARNING,
	SECRET_HINT,
	RUST_STREAK,
	OIL_SPILL,
	CONCRETE_CRACK,
	GRIME_PATCH,
}

static var _cache: Dictionary = {}


static func get_set(kind: int) -> Dictionary:
	if _cache.has(kind):
		return _cache[kind]
	var data := _build_set(kind)
	_cache[kind] = data
	return data


static func _make_orm_tex(sz: int, rough_fn: Callable, metal_val: float = 0.0) -> ImageTexture:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz) * 0.5
	for y in sz:
		for x in sz:
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var ang := atan2(dy, dx)
			var rough: float = clampf(float(rough_fn.call(dx, dy, r, ang)), 0.04, 0.98)
			img.set_pixel(x, y, Color(1.0, rough, metal_val, 1.0))
	return ImageTexture.create_from_image(img)


static func _build_splat_set(col: Color, seed_val: int, inner_rough: float, outer_rough: float,
		em_col: Color = Color(0, 0, 0, 0), em_strength: float = 0.0, star_sharpness: float = 0.0) -> Dictionary:
	var sz := 128
	var alb := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var orm := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var em: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8) if em_strength > 0.0 else null
	var half := float(sz) * 0.5

	for y in sz:
		for x in sz:
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var ang := atan2(dy, dx)
			var lobe := 0.56 + 0.17 * sin(ang * 5.0 + seed_val) + 0.11 * cos(ang * 9.0 - seed_val * 0.7)
			if star_sharpness > 0.0:
				lobe += star_sharpness * pow(absf(cos(ang * 3.0 + seed_val * 0.3)), 3.0)
			var a := clampf((lobe - r) * 5.2, 0.0, 1.0)
			if r > lobe and r < 0.95:
				var d := sin(ang * 13.0 + r * 18.0 + seed_val) * cos(ang * 7.0 - r * 14.0)
				if d > 0.72:
					a = maxf(a, 0.85 * (1.0 - r))

			# Subtle tonal variation across the stain so it never looks flat
			var n := 0.86 + 0.14 * sin(dx * 9.0 + seed_val) * cos(dy * 9.0 - seed_val)
			var edge_dark := lerpf(0.78, 1.08, clampf(1.0 - r / maxf(0.1, lobe), 0.0, 1.0))
			var c := Color(
				clampf(col.r * n * edge_dark, 0.0, 1.0),
				clampf(col.g * n * edge_dark, 0.0, 1.0),
				clampf(col.b * n * edge_dark, 0.0, 1.0),
				col.a * a
			)
			alb.set_pixel(x, y, c)

			var rough := lerpf(inner_rough, outer_rough, clampf(r / maxf(0.15, lobe), 0.0, 1.0))
			orm.set_pixel(x, y, Color(1.0, clampf(rough, 0.05, 0.98), 0.0, a))

			if em != null:
				var rim := clampf(1.0 - absf(r - lobe * 0.62) * 4.5, 0.0, 1.0) * a
				var core := clampf(1.0 - r * 1.8, 0.0, 1.0) * a
				var ev := clampf((rim * 0.75 + core * 0.65) * em_strength, 0.0, 1.0)
				em.set_pixel(x, y, Color(em_col.r * ev, em_col.g * ev, em_col.b * ev, a))

	var res := {
		"albedo": ImageTexture.create_from_image(alb),
		"orm": ImageTexture.create_from_image(orm),
		"emission": ImageTexture.create_from_image(em) if em != null else null,
	}
	return res


static func _point_seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.00001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func _build_sigil_set(points_n: int, step_k: int, base_col: Color, em_col: Color,
		ring_radii: Array, line_w: float, has_char_bg: bool = true) -> Dictionary:
	var sz := 256
	var alb := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var orm := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var em := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz) * 0.5

	# Precompute star polygon vertices
	var verts: Array[Vector2] = []
	var star_r: float = float(ring_radii[0]) if ring_radii.size() > 0 else 0.76
	for i in points_n:
		var a := -PI * 0.5 + float(i) * TAU / float(points_n)
		verts.append(Vector2(cos(a) * star_r, sin(a) * star_r))

	for y in sz:
		for x in sz:
			var p := Vector2((float(x) - half) / half, (float(y) - half) / half)
			var r := p.length()
			var ang := atan2(p.y, p.x)

			var line_mask := 0.0
			for rr in ring_radii:
				var d := absf(r - float(rr))
				line_mask = maxf(line_mask, clampf(1.0 - d / line_w, 0.0, 1.0))

			# Notched occult rune band between outer rings
			if ring_radii.size() >= 2:
				var r_out := float(ring_radii[0])
				var r_in := float(ring_radii[1])
				if r > r_in and r < r_out:
					var tick := absf(sin(ang * float(points_n * 3)))
					var dash := sin(ang * float(points_n * 2) + r * 22.0)
					if tick > 0.86 or (dash > 0.76 and absf(r - (r_out + r_in) * 0.5) < 0.045):
						line_mask = maxf(line_mask, 0.82)

			# Star / geometric chord segments
			for i in points_n:
				var a_v := verts[i]
				var b_v := verts[(i + step_k) % points_n]
				var sd := _point_seg_dist(p, a_v, b_v)
				line_mask = maxf(line_mask, clampf(1.0 - sd / (line_w * 0.92), 0.0, 1.0))

			# Subtle charred ash disc under the sigil
			var char_a := 0.0
			if has_char_bg:
				var edge := 0.88 + 0.05 * sin(ang * 7.0)
				char_a = clampf((edge - r) * 3.0, 0.0, 0.42)

			var alpha := clampf(maxf(line_mask, char_a), 0.0, 1.0)
			var c := Color(
				lerpf(0.05, base_col.r, line_mask),
				lerpf(0.04, base_col.g, line_mask),
				lerpf(0.04, base_col.b, line_mask),
				alpha
			)
			alb.set_pixel(x, y, c)
			# Forged iron / rune lines slightly metallic & semi-glossy; char is matte
			var rough := lerpf(0.92, 0.34, line_mask)
			var metal := lerpf(0.0, 0.65, line_mask)
			orm.set_pixel(x, y, Color(1.0, rough, metal, alpha))
			em.set_pixel(x, y, Color(em_col.r * line_mask, em_col.g * line_mask, em_col.b * line_mask, line_mask))

	return {
		"albedo": ImageTexture.create_from_image(alb),
		"orm": ImageTexture.create_from_image(orm),
		"emission": ImageTexture.create_from_image(em),
	}


static func _build_trap_warning_set() -> Dictionary:
	var sz := 128
	var alb := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var orm := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var em := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz) * 0.5
	for y in sz:
		for x in sz:
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var ax := absf(dx)
			var ay := absf(dy)
			var box_d := maxf(ax, ay)
			var border := clampf(1.0 - absf(box_d - 0.84) / 0.055, 0.0, 1.0)
			# Corner chevron marks pointing inward to warn of floor spikes
			var corner := 1.0 if (ax > 0.62 and ay > 0.62 and box_d < 0.88 and absf(ax - ay) < 0.08) else 0.0
			var m := clampf(maxf(border, corner), 0.0, 1.0)
			alb.set_pixel(x, y, Color(0.28, 0.14, 0.10, m * 0.82))
			orm.set_pixel(x, y, Color(1.0, 0.78, 0.35, m))
			em.set_pixel(x, y, Color(0.65 * corner, 0.16 * corner, 0.05 * corner, corner))
	return {
		"albedo": ImageTexture.create_from_image(alb),
		"orm": ImageTexture.create_from_image(orm),
		"emission": ImageTexture.create_from_image(em),
	}


static func _build_secret_hint_set() -> Dictionary:
	var sz := 128
	var alb := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var orm := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var em := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz) * 0.5
	for y in sz:
		for x in sz:
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			# Dragged ash / dried blood smear elongated along -Y (points toward secret wall)
			var smear := clampf(1.0 - (absf(dx) * 2.8 + absf(dy) * 1.15), 0.0, 1.0)
			smear *= (0.75 + 0.25 * sin(dy * 16.0 + dx * 11.0))
			# Single mismatched chevron rune near the forward tip (dy < -0.25)
			var p := Vector2(dx, dy)
			var d1 := _point_seg_dist(p, Vector2(-0.24, -0.18), Vector2(0.0, -0.64))
			var d2 := _point_seg_dist(p, Vector2(0.24, -0.18), Vector2(0.0, -0.64))
			var d3 := _point_seg_dist(p, Vector2(-0.14, -0.02), Vector2(0.14, -0.02))
			var rune := clampf(1.0 - minf(minf(d1, d2), d3) / 0.055, 0.0, 1.0)
			var a := clampf(maxf(smear * 0.72, rune * 0.92), 0.0, 1.0)
			var c := Color(
				lerpf(0.16, 0.34, rune),
				lerpf(0.07, 0.24, rune),
				lerpf(0.06, 0.44, rune),
				a
			)
			alb.set_pixel(x, y, c)
			orm.set_pixel(x, y, Color(1.0, lerpf(0.90, 0.42, rune), 0.0, a))
			em.set_pixel(x, y, Color(0.55 * rune, 0.28 * rune, 0.95 * rune, rune))
	return {
		"albedo": ImageTexture.create_from_image(alb),
		"orm": ImageTexture.create_from_image(orm),
		"emission": ImageTexture.create_from_image(em),
	}


static func _build_rust_streak_set() -> Dictionary:
	var sz := 128
	var alb := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var orm := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in sz:
		for x in sz:
			var u := float(x) / float(sz)
			var v := float(y) / float(sz)
			# Multiple irregular vertical runoff streaks dripping top (v=0) -> bottom (v=1)
			var cx := (u - 0.5) * 2.0
			var rib1 := exp(-pow((u - 0.34 + 0.03 * sin(v * 11.0)) * 7.5, 2.0))
			var rib2 := exp(-pow((u - 0.52 + 0.025 * cos(v * 8.5 + 1.2)) * 6.0, 2.0))
			var rib3 := exp(-pow((u - 0.68 + 0.03 * sin(v * 13.0 + 2.4)) * 8.5, 2.0))
			var streaks := maxf(rib1 * 0.85, maxf(rib2, rib3 * 0.72))
			var v_fade := smoothstep(0.0, 0.14, v) * (1.0 - smoothstep(0.55, 0.98, v))
			var top_pool := exp(-pow(cx * 1.6, 2.0)) * (1.0 - smoothstep(0.02, 0.26, v)) * 0.65
			var n := 0.72 + 0.28 * sin(u * 37.0 + v * 19.0) * cos(u * 23.0 - v * 29.0)
			var a := clampf((streaks * v_fade + top_pool) * n * 0.82, 0.0, 0.88)
			var col := Color(0.28, 0.15, 0.08).lerp(Color(0.16, 0.11, 0.07), clampf(v * 0.8 + (1.0 - n) * 0.4, 0.0, 1.0))
			alb.set_pixel(x, y, Color(col.r, col.g, col.b, a))
			orm.set_pixel(x, y, Color(1.0, 0.92, 0.0, a))
	return {
		"albedo": ImageTexture.create_from_image(alb),
		"orm": ImageTexture.create_from_image(orm),
		"emission": null,
	}


static func _build_concrete_crack_set() -> Dictionary:
	var sz := 128
	var alb := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var orm := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz) * 0.5
	var segs: Array = [
		[Vector2(-0.76, -0.22), Vector2(-0.24, -0.05)],
		[Vector2(-0.24, -0.05), Vector2(0.18, 0.06)],
		[Vector2(0.18, 0.06), Vector2(0.74, 0.28)],
		[Vector2(-0.24, -0.05), Vector2(-0.08, -0.62)],
		[Vector2(0.18, 0.06), Vector2(0.42, -0.48)],
		[Vector2(-0.05, 0.0), Vector2(-0.36, 0.58)],
		[Vector2(0.18, 0.06), Vector2(0.08, 0.64)],
	]
	for y in sz:
		for x in sz:
			var p := Vector2((float(x) - half) / half, (float(y) - half) / half)
			var r := p.length()
			var jitter := Vector2(sin(p.y * 19.0 + p.x * 11.0), cos(p.x * 17.0 - p.y * 13.0)) * 0.032
			var pj := p + jitter
			var d_min := 10.0
			for s in segs:
				d_min = minf(d_min, _point_seg_dist(pj, s[0], s[1]))
			var crack := clampf(1.0 - d_min / 0.042, 0.0, 1.0)
			var spall := clampf(1.0 - d_min / 0.13, 0.0, 1.0) * 0.42 * (1.0 - smoothstep(0.65, 0.98, r))
			var a := clampf(maxf(crack * 0.90, spall), 0.0, 0.92)
			var c := Color(0.16, 0.15, 0.13).lerp(Color(0.06, 0.055, 0.05), crack)
			alb.set_pixel(x, y, Color(c.r, c.g, c.b, a))
			orm.set_pixel(x, y, Color(1.0, 0.95, 0.0, a))
	return {
		"albedo": ImageTexture.create_from_image(alb),
		"orm": ImageTexture.create_from_image(orm),
		"emission": null,
	}


static func _build_grime_patch_set() -> Dictionary:
	var sz := 128
	var alb := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var orm := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz) * 0.5
	for y in sz:
		for x in sz:
			var dx := (float(x) - half) / half
			var dy := (float(y) - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var ang := atan2(dy, dx)
			var edge := 0.72 + 0.16 * sin(ang * 3.0 + 0.8) + 0.10 * cos(ang * 6.0 - 1.4)
			var mask := clampf((edge - r) * 2.4, 0.0, 1.0)
			var n := 0.65 + 0.35 * sin(dx * 11.0 + dy * 7.0) * cos(dx * 8.0 - dy * 13.0)
			var a := clampf(mask * mask * n * 0.62, 0.0, 0.68)
			var c := Color(0.14, 0.13, 0.11).lerp(Color(0.20, 0.16, 0.12), n * 0.5)
			alb.set_pixel(x, y, Color(c.r, c.g, c.b, a))
			orm.set_pixel(x, y, Color(1.0, lerpf(0.88, 0.74, mask), 0.0, a))
	return {
		"albedo": ImageTexture.create_from_image(alb),
		"orm": ImageTexture.create_from_image(orm),
		"emission": null,
	}


static func _build_set(kind: int) -> Dictionary:
	match kind:
		Kind.FRESH_BLOOD:
			# Deep wet arterial blood: very low roughness (0.10) catches flickering torch highlights
			return _build_splat_set(Color(0.36, 0.015, 0.02, 0.94), 17, 0.09, 0.22)
		Kind.DRIED_BLOOD:
			# Old environmental rust-brown blood: high matte roughness (0.88-0.94) so it never competes with combat
			return _build_splat_set(Color(0.19, 0.045, 0.035, 0.84), 29, 0.86, 0.95)
		Kind.SCORCH:
			# Matte soot & charred ash blast
			return _build_splat_set(Color(0.045, 0.04, 0.04, 0.92), 43, 0.90, 0.96)
		Kind.MELT_SLAG:
			# Oxidized dark slag with wet glossy inner ring
			return _build_splat_set(Color(0.11, 0.14, 0.06, 0.90), 61, 0.16, 0.62, Color(0.45, 0.75, 0.15), 0.28)
		Kind.ARCANE_BURN:
			# Frost-violet jagged arcane burn star
			return _build_splat_set(Color(0.10, 0.07, 0.18, 0.92), 79, 0.45, 0.88, Color(0.52, 0.32, 1.0), 0.65, 0.20)
		Kind.SIGIL_SPAWN:
			return _build_sigil_set(5, 2, Color(0.24, 0.18, 0.16), Color(0.95, 0.34, 0.08), [0.80, 0.68], 0.036, true)
		Kind.SIGIL_SHRINE:
			return _build_sigil_set(8, 3, Color(0.30, 0.26, 0.34), Color(0.82, 0.48, 1.0), [0.84, 0.72, 0.42], 0.032, true)
		Kind.SIGIL_BOSS:
			return _build_sigil_set(5, 2, Color(0.32, 0.14, 0.12), Color(1.0, 0.26, 0.06), [0.88, 0.76, 0.50], 0.030, true)
		Kind.TRAP_WARNING:
			return _build_trap_warning_set()
		Kind.SECRET_HINT:
			return _build_secret_hint_set()
		Kind.RUST_STREAK:
			return _build_rust_streak_set()
		Kind.OIL_SPILL:
			# Dark motor oil / hydraulic fluid stain: glossy dark core, dusty matte rim
			return _build_splat_set(Color(0.055, 0.052, 0.048, 0.86), 97, 0.18, 0.68)
		Kind.CONCRETE_CRACK:
			return _build_concrete_crack_set()
		Kind.GRIME_PATCH:
			return _build_grime_patch_set()
	return _build_splat_set(Color(0.36, 0.015, 0.02, 0.94), 17, 0.10, 0.24)
