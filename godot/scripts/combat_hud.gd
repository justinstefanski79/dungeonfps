class_name CombatHUD
extends CanvasLayer

var player: PlayerExplorer
var dungeon: DungeonBuilder
var encounter: EncounterManager

var _sector_label: Label
var _kills_label: Label
var _objective_label: Label
var _speedrun_label: Label
var _banner_label: Label
var _font_serif: Font
var _font_narrow: Font
var _font_mono: Font
var _slot_pills: Array[PanelContainer] = []
var _slot_pill_lbls: Array[Label] = []
var _interact_label: Label
var _subtitle_panel: PanelContainer
var _subtitle_label: Label
var _subtitle_timer: float = 0.0
var _debug_label: Label
var _hp_trail_bar: ProgressBar
var _hp_bar: ProgressBar
var _hp_val: Label
var _ar_bar: ProgressBar
var _ar_val: Label
var _weapon_label: Label
var _alt_fire_label: Label
var _momentum_label: Label
var _momentum_bar: ProgressBar
var _ammo_label: Label
var _reload_bar: ProgressBar
var _slots_label: Label
var _key_label: Label

var _boss_box: Control
var _boss_name_label: Label
var _boss_trail_bar: ProgressBar
var _boss_bar: ProgressBar

var _vignette: ColorRect
var _vignette_mat: ShaderMaterial
var _overlay: ColorRect
var _overlay_title: Label
var _overlay_sub: Label

var _crosshair: Control
var _minimap: MinimapDraw

var _banner_timer: float = 0.0
var _hitmarker_t: float = 0.0
var _hitmarker_kill: bool = false
var _hitmarker_crit: bool = false
var _hitmarker_glance: bool = false
var _dmg_flash: float = 0.0
var _parry_flash: float = 0.0
var _dmg_dir_timer: float = 0.0
var _dmg_dir_angle: float = 0.0
var _hp_trail_val: float = 100.0
var _hp_trail_hold: float = 0.0
var _boss_trail_val: float = 0.0
var _boss_trail_hold: float = 0.0
var _last_boss_hp: float = 0.0
var _last_hp: float = 100.0
var _show_debug: bool = false
var _elapsed: float = 0.0


class CrosshairDraw extends Control:
	var hud: CombatHUD

	func _draw() -> void:
		var c := size * 0.5
		var p: PlayerExplorer = hud.player if hud else null
		var wid: int = p.active_weapon if p else PlayerExplorer.WeaponId.REVOLVER
		var bloom: float = p.get_bloom_amount() if p else 0.0
		var ads: float = p.get_ads_blend() if p else 0.0
		var parrying: bool = p.is_parrying() if p else false
		var col := MenuUI.get_crosshair_color().lerp(MenuUI.get_crosshair_color().lightened(0.18), ads)
		var sc := clampf(MenuUI.crosshair_scale, 0.7, 1.8)
		var shadow := Color(0.04, 0.04, 0.06, 0.68)

		match wid:
			PlayerExplorer.WeaponId.MACE:
				var mcol := Color(0.45, 0.94, 1.0, 0.96) if parrying else col
				var rad := (16.0 if parrying else 13.0) * sc
				var thick := (2.8 if parrying else 2.0) * maxf(0.85, sc * 0.92)
				draw_arc(c, rad, -0.72, 0.72, 12, mcol, thick)
				draw_arc(c, rad, PI - 0.72, PI + 0.72, 12, mcol, thick)
				draw_circle(c, (2.2 if parrying else 1.8) * sc, mcol)
			PlayerExplorer.WeaponId.REVOLVER:
				var gap := (5.0 + bloom * 13.0) * lerpf(1.0, 0.34, ads) * sc
				var ln := lerpf(8.5, 6.2, ads) * sc
				draw_line(c + Vector2(-gap - ln, 0), c + Vector2(-gap, 0), shadow, 3.4 * sc)
				draw_line(c + Vector2(gap, 0), c + Vector2(gap + ln, 0), shadow, 3.4 * sc)
				draw_line(c + Vector2(0, -gap - ln), c + Vector2(0, -gap), shadow, 3.4 * sc)
				draw_line(c + Vector2(0, gap), c + Vector2(0, gap + ln), shadow, 3.4 * sc)
				draw_line(c + Vector2(-gap - ln, 0), c + Vector2(-gap, 0), col, 1.8 * sc)
				draw_line(c + Vector2(gap, 0), c + Vector2(gap + ln, 0), col, 1.8 * sc)
				draw_line(c + Vector2(0, -gap - ln), c + Vector2(0, -gap), col, 1.8 * sc)
				draw_line(c + Vector2(0, gap), c + Vector2(0, gap + ln), col, 1.8 * sc)
				draw_circle(c, (1.7 if ads < 0.5 else 2.1) * sc, col)
			PlayerExplorer.WeaponId.SHOTGUN:
				var srad := (14.5 + bloom * 11.0) * sc
				draw_arc(c, srad, 0.0, TAU, 28, shadow, 3.2 * sc)
				draw_arc(c, srad, 0.0, TAU, 28, col, 1.7 * sc)
				draw_line(c + Vector2(-srad - 4 * sc, 0), c + Vector2(-srad + 2 * sc, 0), col, 1.8 * sc)
				draw_line(c + Vector2(srad - 2 * sc, 0), c + Vector2(srad + 4 * sc, 0), col, 1.8 * sc)
				draw_circle(c, 1.6 * sc, col)
			PlayerExplorer.WeaponId.CROSSBOW:
				var gap := (4.0 + bloom * 8.0) * lerpf(1.0, 0.28, ads) * sc
				var span := lerpf(14.0, 26.0, ads) * sc
				draw_line(c + Vector2(-span, 0), c + Vector2(-gap, 0), col, 1.6 * sc)
				draw_line(c + Vector2(gap, 0), c + Vector2(span, 0), col, 1.6 * sc)
				draw_line(c + Vector2(0, -lerpf(10.0, 22.0, ads) * sc), c + Vector2(0, -gap), col, 1.6 * sc)
				draw_line(c + Vector2(0, gap), c + Vector2(0, span), col, 1.5 * sc)
				# Ballistic drop ticks + marksman optic framing ring when zoomed
				draw_line(c + Vector2(-5 * sc, 7 * sc), c + Vector2(5 * sc, 7 * sc), col, 1.4 * sc)
				draw_line(c + Vector2(-3.5 * sc, 13 * sc), c + Vector2(3.5 * sc, 13 * sc), col, 1.3 * sc)
				if ads > 0.12:
					draw_arc(c, lerpf(62.0, 44.0, ads) * sc, 0.0, TAU, 40, Color(0.06, 0.05, 0.04, ads * 0.65), 4.0)
					draw_arc(c, lerpf(62.0, 44.0, ads) * sc, 0.0, TAU, 40, Color(col.r, col.g, col.b, ads * 0.82), 1.5)
				draw_circle(c, 1.8 * sc, col)
			PlayerExplorer.WeaponId.MORTAR:
				var gap := lerpf(7.0, 4.0, ads) * sc
				var span := lerpf(16.0, 24.0, ads) * sc
				draw_line(c + Vector2(-span, 0), c + Vector2(-gap, 0), col, 1.8 * sc)
				draw_line(c + Vector2(gap, 0), c + Vector2(span, 0), col, 1.8 * sc)
				draw_line(c + Vector2(0, -span * 0.7), c + Vector2(0, -gap), col, 1.6 * sc)
				draw_line(c + Vector2(-7 * sc, 6 * sc), c + Vector2(7 * sc, 6 * sc), col, 1.5 * sc)
				draw_line(c + Vector2(-4.5 * sc, 11 * sc), c + Vector2(4.5 * sc, 11 * sc), col, 1.4 * sc)
				if ads > 0.12:
					draw_arc(c, lerpf(58.0, 40.0, ads) * sc, 0.0, TAU, 36, Color(0.06, 0.05, 0.04, ads * 0.62), 3.6)
					draw_arc(c, lerpf(58.0, 40.0, ads) * sc, 0.0, TAU, 36, Color(col.r, col.g, col.b, ads * 0.82), 1.5)
				draw_circle(c, 2.0 * sc, col)
			PlayerExplorer.WeaponId.MACHINEGUN:
				var d := (6.5 + bloom * 14.0) * lerpf(1.0, 0.46, ads) * sc
				var tk := lerpf(5.5, 4.5, ads) * sc
				var mcol := col
				draw_line(c + Vector2(-d, -d), c + Vector2(-d + tk, -d), mcol, 1.9 * sc)
				draw_line(c + Vector2(-d, -d), c + Vector2(-d, -d + tk), mcol, 1.9 * sc)
				draw_line(c + Vector2(d, -d), c + Vector2(d - tk, -d), mcol, 1.9 * sc)
				draw_line(c + Vector2(d, -d), c + Vector2(d, -d + tk), mcol, 1.9 * sc)
				draw_line(c + Vector2(-d, d), c + Vector2(-d + tk, d), mcol, 1.9 * sc)
				draw_line(c + Vector2(-d, d), c + Vector2(-d, d - tk), mcol, 1.9 * sc)
				draw_line(c + Vector2(d, d), c + Vector2(d - tk, d), mcol, 1.9 * sc)
				draw_line(c + Vector2(d, d), c + Vector2(d, d - tk), mcol, 1.9 * sc)
				draw_circle(c, (1.5 if ads < 0.5 else 2.0) * sc, mcol)
			PlayerExplorer.WeaponId.ASTRAL_STAFF:
				var acol := Color(1.0, 0.56, 0.14, 0.92) if MenuUI.crosshair_color_idx == 0 else col
				var arad := (10.5 + bloom * 7.0) * sc
				draw_arc(c, arad, 0.0, TAU, 24, acol, 1.6 * sc)
				var spin: float = (hud._elapsed * 1.4) if hud else 0.0
				for k in 4:
					var ang := spin + float(k) * PI * 0.5
					var dir := Vector2(cos(ang), sin(ang))
					draw_line(c + dir * (arad + 2.0 * sc), c + dir * (arad + 6.5 * sc), acol, 1.8 * sc)
				draw_circle(c, 2.0 * sc, col)

		# Circular reload progress arc around crosshair
		if p and p.is_reloading():
			var rprog := clampf(p.get_reload_progress(), 0.0, 1.0)
			draw_arc(c, 23.0, 0.0, TAU, 32, Color(0.08, 0.08, 0.12, 0.62), 3.2)
			draw_arc(c, 23.0, -PI * 0.5, -PI * 0.5 + TAU * rprog, 32, Color(1.0, 0.78, 0.28, 0.95), 2.8)

		# 2 Glowing Dash Charge Pips right below the crosshair
		if p:
			var charges := p.get_dash_charges()
			var rfrac := p.get_dash_recharge_frac()
			var pip_w := 14.0
			var pip_h := 3.5
			var pip_gap := 4.0
			var py := c.y + 30.0
			for i in PlayerExplorer.MAX_DASH_CHARGES:
				var px := c.x - pip_w - pip_gap * 0.5 if i == 0 else c.x + pip_gap * 0.5
				var bg_rc := Rect2(px, py, pip_w, pip_h)
				draw_rect(bg_rc, Color(0.06, 0.08, 0.12, 0.68))
				if i < charges:
					draw_rect(bg_rc, Color(0.45, 0.94, 0.88, 0.92))
				elif i == charges and rfrac > 0.01:
					draw_rect(Rect2(px, py, pip_w * rfrac, pip_h), Color(0.95, 0.72, 0.26, 0.82))

		# Hitmarker X (grey = glancing blow, white = center hit, gold = headshot crit, red = kill)
		if hud and hud._hitmarker_t > 0.0:
			var a := clampf(hud._hitmarker_t * 5.0, 0.0, 1.0)
			var hc := Color(1.0, 0.20, 0.14, a) if hud._hitmarker_kill else (Color(1.0, 0.86, 0.18, a) if hud._hitmarker_crit else (Color(0.64, 0.68, 0.76, a * 0.82) if hud._hitmarker_glance else Color(0.96, 0.96, 0.98, a)))
			var s := 14.5 if (hud._hitmarker_crit or hud._hitmarker_kill) else (8.0 if hud._hitmarker_glance else 10.5)
			var w := 3.2 if hud._hitmarker_crit else (1.8 if hud._hitmarker_glance else 2.5)
			draw_line(c + Vector2(-s, -s), c + Vector2(-4.5, -4.5), hc, w)
			draw_line(c + Vector2(s, -s), c + Vector2(4.5, -4.5), hc, w)
			draw_line(c + Vector2(-s, s), c + Vector2(-4.5, 4.5), hc, w)
			draw_line(c + Vector2(s, s), c + Vector2(4.5, 4.5), hc, w)

		# Directional incoming damage arc
		if hud and hud._dmg_dir_timer > 0.0:
			var da := clampf(hud._dmg_dir_timer * 1.6, 0.0, 0.88)
			draw_arc(c, 45.0, hud._dmg_dir_angle - 0.44, hud._dmg_dir_angle + 0.44, 16, Color(1.0, 0.16, 0.12, da), 5.0)


class MinimapDraw extends Control:
	var hud: CombatHUD
	var _cache_key: String = ""
	var _level_key: String = ""
	var _min_gx: int = 0
	var _min_gz: int = 0
	var _cell_px: float = 2.0
	var _off_x: float = 0.0
	var _off_z: float = 0.0
	var _cached_cells: Array = []   # [gx, gz, Rect2, Color, cell_type]
	var _explored_cells: Dictionary = {} # int(gz * GRID_W + gx) -> true

	func _rebuild_cache() -> void:
		_cached_cells.clear()
		var min_gx := DungeonBuilder.GRID_W
		var min_gz := DungeonBuilder.GRID_H
		var max_gx := 0
		var max_gz := 0
		for gz in DungeonBuilder.GRID_H:
			for gx in DungeonBuilder.GRID_W:
				var c0: Dictionary = hud.dungeon.cells[gz * DungeonBuilder.GRID_W + gx]
				if int(c0.type) != DungeonBuilder.CellType.SOLID:
					if gx < min_gx: min_gx = gx
					if gx > max_gx: max_gx = gx
					if gz < min_gz: min_gz = gz
					if gz > max_gz: max_gz = gz
		if min_gx > max_gx:
			min_gx = 0; max_gx = DungeonBuilder.GRID_W - 1
			min_gz = 0; max_gz = DungeonBuilder.GRID_H - 1
		var pad := 2
		min_gx = maxi(0, min_gx - pad)
		min_gz = maxi(0, min_gz - pad)
		max_gx = mini(DungeonBuilder.GRID_W - 1, max_gx + pad)
		max_gz = mini(DungeonBuilder.GRID_H - 1, max_gz + pad)
		var span := float(maxi(max_gx - min_gx + 1, max_gz - min_gz + 1))
		_min_gx = min_gx
		_min_gz = min_gz
		_cell_px = size.x / span
		_off_x = (size.x - float(max_gx - min_gx + 1) * _cell_px) * 0.5
		_off_z = (size.y - float(max_gz - min_gz + 1) * _cell_px) * 0.5

		for gz in range(min_gz, max_gz + 1):
			for gx in range(min_gx, max_gx + 1):
				var c: Dictionary = hud.dungeon.cells[gz * DungeonBuilder.GRID_W + gx]
				var t: int = c.type
				if t == DungeonBuilder.CellType.SOLID:
					continue
				var col := Color(0.28, 0.27, 0.32, 0.85)
				if t == DungeonBuilder.CellType.LAVA:
					col = Color(0.88, 0.30, 0.06, 0.90)
				elif t == DungeonBuilder.CellType.PILLAR:
					col = Color(0.14, 0.14, 0.17, 0.95)
				elif t == DungeonBuilder.CellType.LOCKED_GATE and not hud.dungeon.gate_open:
					col = Color(0.95, 0.72, 0.20, 0.95)
				elif t == DungeonBuilder.CellType.SECRET_WALL and not hud.dungeon.secret_open:
					col = Color(0.10, 0.10, 0.14, 0.95)
				var rc := Rect2(_off_x + (gx - min_gx) * _cell_px, _off_z + (gz - min_gz) * _cell_px, _cell_px + 0.5, _cell_px + 0.5)
				_cached_cells.append([gx, gz, rc, col, t])

	func reveal_around(wp: Vector3) -> void:
		if hud == null or hud.dungeon == null:
			return
		var pgx := int(floor(wp.x / DungeonBuilder.CELL_SIZE))
		var pgz := int(floor(wp.z / DungeonBuilder.CELL_SIZE))
		var rad := 5 if hud.dungeon.is_open_sky_at(wp) else 4
		var rad2 := rad * rad + 2
		for dz in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				if dx * dx + dz * dz > rad2:
					continue
				var gx := pgx + dx
				var gz := pgz + dz
				if gx < 0 or gx >= DungeonBuilder.GRID_W or gz < 0 or gz >= DungeonBuilder.GRID_H:
					continue
				_explored_cells[gz * DungeonBuilder.GRID_W + gx] = true

	func is_world_pos_explored(wp: Vector3) -> bool:
		var gx := clampi(int(floor(wp.x / DungeonBuilder.CELL_SIZE)), 0, DungeonBuilder.GRID_W - 1)
		var gz := clampi(int(floor(wp.z / DungeonBuilder.CELL_SIZE)), 0, DungeonBuilder.GRID_H - 1)
		return _explored_cells.has(gz * DungeonBuilder.GRID_W + gx)

	func _draw() -> void:
		if hud == null or hud.dungeon == null or hud.player == null:
			return
		var bg := Rect2(Vector2.ZERO, size)
		draw_rect(bg, Color(0.03, 0.03, 0.05, 0.84))
		draw_rect(bg, Color(0.58, 0.48, 0.32, 0.78), false, 2.0)

		var lkey := "%d:%s:%d" % [hud.dungeon.current_level, hud.dungeon.custom_title, hud.dungeon.cells.size()]
		if lkey != _level_key:
			_level_key = lkey
			_explored_cells.clear()

		var ck := "%s:%s:%s:%d" % [
			lkey, str(hud.dungeon.gate_open), str(hud.dungeon.secret_open), int(size.x)
		]
		if ck != _cache_key:
			_cache_key = ck
			_rebuild_cache()

		reveal_around(hud.player.global_position)

		for entry in _cached_cells:
			var gx: int = entry[0]
			var gz: int = entry[1]
			if not _explored_cells.has(gz * DungeonBuilder.GRID_W + gx):
				continue
			draw_rect(entry[2], entry[3])

		var map_pt := func(wp: Vector3) -> Vector2:
			return Vector2(
				_off_x + (wp.x / DungeonBuilder.CELL_SIZE - float(_min_gx)) * _cell_px,
				_off_z + (wp.z / DungeonBuilder.CELL_SIZE - float(_min_gz)) * _cell_px
			)

		# Iron Key marker (shown once its area is explored)
		if hud.encounter and hud.encounter.iron_key_pickup and is_instance_valid(hud.encounter.iron_key_pickup) and not hud.encounter.iron_key_pickup.collected:
			if is_world_pos_explored(hud.encounter.iron_key_pickup.global_position):
				draw_circle(map_pt.call(hud.encounter.iron_key_pickup.global_position), 3.4, Color(1.0, 0.85, 0.22))

		# Uncollected Weapon Pedestal markers (shown once explored)
		if hud.encounter:
			for wp in hud.encounter.weapon_pickups:
				if not is_instance_valid(wp) or wp.collected:
					continue
				if not is_world_pos_explored(wp.global_position):
					continue
				var wp2: Vector2 = map_pt.call(wp.global_position)
				var wcol := Color(1.0, 0.52, 0.14) if wp.weapon_id == PlayerExplorer.WeaponId.ASTRAL_STAFF else Color(1.0, 0.72, 0.25)
				draw_rect(Rect2(wp2.x - 2.6, wp2.y - 2.6, 5.2, 5.2), wcol)

		# Exit Lift Switch marker on non-boss facility levels (always pulsed once explored or nearby)
		if hud.dungeon.is_exit_switch_level() and hud.dungeon.exit_pos != Vector3.ZERO:
			if is_world_pos_explored(hud.dungeon.exit_pos):
				draw_circle(map_pt.call(hud.dungeon.exit_pos), 4.0, Color(0.25, 1.0, 0.55))

		# Active enemies (visible if explored, boss, or within 24m)
		if hud.encounter:
			for e in hud.encounter.get_living_enemies():
				if e.state == EnemyBase.State.DORMANT:
					continue
				if not e.is_boss and not is_world_pos_explored(e.global_position) and e.global_position.distance_to(hud.player.global_position) > 24.0:
					continue
				draw_circle(map_pt.call(e.global_position), 3.6 if e.is_boss else 2.4, Color(1.0, 0.22, 0.18))

		# Player position & heading
		var p2: Vector2 = map_pt.call(hud.player.global_position)
		var fwd := -hud.player.global_transform.basis.z
		var f2 := Vector2(fwd.x, fwd.z).normalized()
		draw_circle(p2, 3.2, Color(0.35, 0.95, 0.55))
		draw_line(p2, p2 + f2 * 7.5, Color(0.85, 1.0, 0.85), 2.0)


func _ready() -> void:
	_build_ui()


func _make_bar_style(bg_col: Color, fill_col: Color) -> Array:
	var bg := StyleBoxFlat.new()
	bg.bg_color = bg_col
	bg.border_color = Color(0.55, 0.48, 0.36, 0.7)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(2)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_col
	fill.set_corner_radius_all(2)
	return [bg, fill]


func _make_hud_bezel() -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.05, 0.055, 0.075, 0.84)
	st.border_color = Color(0.68, 0.54, 0.30, 0.82)
	st.border_width_left = 2
	st.border_width_top = 2
	st.border_width_right = 1
	st.border_width_bottom = 2
	st.set_corner_radius_all(4)
	st.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	st.shadow_size = 4
	return st


func _build_ui() -> void:
	_font_serif = load("res://assets/fonts/LiberationSerif-Bold.ttf") as Font
	_font_narrow = load("res://assets/fonts/LiberationSansNarrow-Bold.ttf") as Font
	_font_mono = load("res://assets/fonts/LiberationMono-Bold.ttf") as Font
	# Radial Edge Damage / Low-HP / Parry Vignette Overlay
	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.color = Color(1.0, 1.0, 1.0, 1.0)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vshader := load("res://assets/shaders/hud_vignette.gdshader") as Shader
	if vshader:
		_vignette_mat = ShaderMaterial.new()
		_vignette_mat.shader = vshader
		_vignette.material = _vignette_mat
	else:
		_vignette.color = Color(0.75, 0.04, 0.04, 0.0)
	add_child(_vignette)

	# Crosshair (dead-center at any resolution/aspect, wide enough for spread & directional arcs)
	var ch := CrosshairDraw.new()
	ch.hud = self
	ch.set_anchors_preset(Control.PRESET_CENTER)
	ch.offset_left = -64.0
	ch.offset_top = -64.0
	ch.offset_right = 64.0
	ch.offset_bottom = 64.0
	ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ch)
	_crosshair = ch

	# Contextual [E] interaction prompt centered below crosshair
	_interact_label = Label.new()
	_interact_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_interact_label.anchor_left = 0.5
	_interact_label.anchor_right = 0.5
	_interact_label.anchor_top = 0.5
	_interact_label.anchor_bottom = 0.5
	_interact_label.offset_left = -320.0
	_interact_label.offset_right = 320.0
	_interact_label.offset_top = 52.0
	_interact_label.offset_bottom = 86.0
	_interact_label.add_theme_font_size_override("font_size", 17)
	_interact_label.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.04, 0.92))
	_interact_label.add_theme_constant_override("outline_size", 5)
	_interact_label.visible = false
	_interact_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_interact_label)

	# Top-left Sector & Kills
	_sector_label = Label.new()
	_sector_label.position = Vector2(20, 14)
	if _font_narrow:
		_sector_label.add_theme_font_override("font", _font_narrow)
	_sector_label.add_theme_font_size_override("font_size", 21)
	_sector_label.add_theme_color_override("font_color", Color(0.96, 0.86, 0.68))
	add_child(_sector_label)

	_kills_label = Label.new()
	_kills_label.position = Vector2(20, 42)
	if _font_narrow:
		_kills_label.add_theme_font_override("font", _font_narrow)
	_kills_label.add_theme_font_size_override("font_size", 15)
	_kills_label.add_theme_color_override("font_color", Color(0.84, 0.74, 0.68, 0.92))
	add_child(_kills_label)

	_objective_label = Label.new()
	_objective_label.position = Vector2(20, 62)
	if _font_narrow:
		_objective_label.add_theme_font_override("font", _font_narrow)
	_objective_label.add_theme_font_size_override("font_size", 14)
	_objective_label.add_theme_color_override("font_color", Color(0.95, 0.84, 0.44, 0.94))
	add_child(_objective_label)

	_debug_label = Label.new()
	_debug_label.position = Vector2(20, 84)
	if _font_mono:
		_debug_label.add_theme_font_override("font", _font_mono)
	_debug_label.add_theme_font_size_override("font_size", 12)
	_debug_label.add_theme_color_override("font_color", Color(0.62, 0.92, 0.70))
	_debug_label.visible = false
	add_child(_debug_label)

	# Top-center Banner
	_banner_label = Label.new()
	_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_label.anchor_left = 0.5
	_banner_label.anchor_right = 0.5
	_banner_label.anchor_top = 0.0
	_banner_label.anchor_bottom = 0.0
	_banner_label.offset_left = -400.0
	_banner_label.offset_right = 400.0
	_banner_label.offset_top = 22.0
	_banner_label.offset_bottom = 60.0
	if _font_serif:
		_banner_label.add_theme_font_override("font", _font_serif)
	_banner_label.add_theme_font_size_override("font_size", 24)
	_banner_label.add_theme_color_override("font_color", Color(1.0, 0.80, 0.36))
	add_child(_banner_label)

	# Accessibility Subtitle / Audio-Cue Caption Box (bottom-center)
	_subtitle_panel = PanelContainer.new()
	_subtitle_panel.anchor_left = 0.5
	_subtitle_panel.anchor_right = 0.5
	_subtitle_panel.anchor_top = 1.0
	_subtitle_panel.anchor_bottom = 1.0
	_subtitle_panel.offset_left = -340.0
	_subtitle_panel.offset_right = 340.0
	_subtitle_panel.offset_top = -146.0
	_subtitle_panel.offset_bottom = -112.0
	_subtitle_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_panel.visible = false
	var sub_sb := StyleBoxFlat.new()
	sub_sb.bg_color = Color(0.03, 0.03, 0.05, 0.84)
	sub_sb.border_color = Color(0.74, 0.58, 0.28, 0.78)
	sub_sb.set_border_width_all(1)
	sub_sb.set_corner_radius_all(4)
	sub_sb.content_margin_left = 14
	sub_sb.content_margin_right = 14
	sub_sb.content_margin_top = 5
	sub_sb.content_margin_bottom = 5
	_subtitle_panel.add_theme_stylebox_override("panel", sub_sb)
	_subtitle_label = Label.new()
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if _font_narrow:
		_subtitle_label.add_theme_font_override("font", _font_narrow)
	_subtitle_label.add_theme_font_size_override("font_size", 16)
	_subtitle_label.add_theme_color_override("font_color", Color(0.96, 0.94, 0.86))
	_subtitle_panel.add_child(_subtitle_label)
	add_child(_subtitle_panel)

	# Boss Health Bar (top-center) with delayed damage trail
	_boss_box = Control.new()
	_boss_box.anchor_left = 0.5
	_boss_box.anchor_right = 0.5
	_boss_box.anchor_top = 0.0
	_boss_box.anchor_bottom = 0.0
	_boss_box.offset_left = -280.0
	_boss_box.offset_right = 280.0
	_boss_box.offset_top = 62.0
	_boss_box.offset_bottom = 108.0
	_boss_box.visible = false
	add_child(_boss_box)

	_boss_name_label = Label.new()
	_boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_name_label.size = Vector2(560, 22)
	if _font_serif:
		_boss_name_label.add_theme_font_override("font", _font_serif)
	_boss_name_label.add_theme_font_size_override("font_size", 18)
	_boss_name_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.25))
	_boss_box.add_child(_boss_name_label)

	_boss_trail_bar = ProgressBar.new()
	_boss_trail_bar.position = Vector2(0, 24)
	_boss_trail_bar.size = Vector2(560, 16)
	_boss_trail_bar.show_percentage = false
	var bts := _make_bar_style(Color(0.12, 0.04, 0.04, 0.88), Color(1.0, 0.82, 0.42, 0.92))
	_boss_trail_bar.add_theme_stylebox_override("background", bts[0])
	_boss_trail_bar.add_theme_stylebox_override("fill", bts[1])
	_boss_box.add_child(_boss_trail_bar)

	_boss_bar = ProgressBar.new()
	_boss_bar.position = Vector2(0, 24)
	_boss_bar.size = Vector2(560, 16)
	_boss_bar.show_percentage = false
	var bs := _make_bar_style(Color(0.0, 0.0, 0.0, 0.0), Color(0.86, 0.16, 0.08))
	_boss_bar.add_theme_stylebox_override("background", bs[0])
	_boss_bar.add_theme_stylebox_override("fill", bs[1])
	_boss_box.add_child(_boss_bar)

	# Top-right Fog-of-War Minimap
	var mm := MinimapDraw.new()
	mm.hud = self
	mm.anchor_left = 1.0
	mm.anchor_right = 1.0
	mm.anchor_top = 0.0
	mm.anchor_bottom = 0.0
	mm.offset_left = -196.0
	mm.offset_right = -16.0
	mm.offset_top = 16.0
	mm.offset_bottom = 196.0
	add_child(mm)
	_minimap = mm

	# Speedrun Split Timer directly beneath the Minimap (toggleable with F4 / Video settings)
	_speedrun_label = Label.new()
	_speedrun_label.anchor_left = 1.0
	_speedrun_label.anchor_right = 1.0
	_speedrun_label.anchor_top = 0.0
	_speedrun_label.anchor_bottom = 0.0
	_speedrun_label.offset_left = -210.0
	_speedrun_label.offset_right = -16.0
	_speedrun_label.offset_top = 202.0
	_speedrun_label.offset_bottom = 242.0
	_speedrun_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if _font_mono:
		_speedrun_label.add_theme_font_override("font", _font_mono)
	_speedrun_label.add_theme_font_size_override("font_size", 13)
	_speedrun_label.add_theme_color_override("font_color", Color(0.76, 0.96, 0.86))
	_speedrun_label.visible = MenuUI.speedrun_timer_enabled
	add_child(_speedrun_label)

	# Bottom-left Health (with delayed ghost damage trail) / Armor / Key
	var bl_box := Control.new()
	bl_box.anchor_left = 0.0
	bl_box.anchor_right = 0.0
	bl_box.anchor_top = 1.0
	bl_box.anchor_bottom = 1.0
	bl_box.offset_left = 18.0
	bl_box.offset_right = 306.0
	bl_box.offset_top = -126.0
	bl_box.offset_bottom = -20.0
	bl_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bl_box)

	var hp_panel := Panel.new()
	hp_panel.position = Vector2(0, 28)
	hp_panel.size = Vector2(288, 78)
	hp_panel.add_theme_stylebox_override("panel", _make_hud_bezel())
	bl_box.add_child(hp_panel)

	var htst := _make_bar_style(Color(0.14, 0.05, 0.05, 0.9), Color(1.0, 0.88, 0.62, 0.92))
	_hp_trail_bar = ProgressBar.new()
	_hp_trail_bar.position = Vector2(10, 40)
	_hp_trail_bar.size = Vector2(196, 20)
	_hp_trail_bar.max_value = 100.0
	_hp_trail_bar.value = 100.0
	_hp_trail_bar.show_percentage = false
	_hp_trail_bar.add_theme_stylebox_override("background", htst[0])
	_hp_trail_bar.add_theme_stylebox_override("fill", htst[1])
	bl_box.add_child(_hp_trail_bar)

	var hst := _make_bar_style(Color(0.0, 0.0, 0.0, 0.0), Color(0.78, 0.14, 0.14))
	_hp_bar = ProgressBar.new()
	_hp_bar.position = Vector2(10, 40)
	_hp_bar.size = Vector2(196, 20)
	_hp_bar.max_value = 100.0
	_hp_bar.show_percentage = false
	_hp_bar.add_theme_stylebox_override("background", hst[0])
	_hp_bar.add_theme_stylebox_override("fill", hst[1])
	bl_box.add_child(_hp_bar)

	_hp_val = Label.new()
	_hp_val.position = Vector2(214, 38)
	_hp_val.add_theme_font_size_override("font_size", 16)
	_hp_val.add_theme_color_override("font_color", Color(1.0, 0.75, 0.75))
	bl_box.add_child(_hp_val)

	var ast := _make_bar_style(Color(0.05, 0.09, 0.14, 0.9), Color(0.24, 0.62, 0.88))
	_ar_bar = ProgressBar.new()
	_ar_bar.position = Vector2(10, 68)
	_ar_bar.size = Vector2(196, 18)
	_ar_bar.max_value = 100.0
	_ar_bar.show_percentage = false
	_ar_bar.add_theme_stylebox_override("background", ast[0])
	_ar_bar.add_theme_stylebox_override("fill", ast[1])
	bl_box.add_child(_ar_bar)

	_ar_val = Label.new()
	_ar_val.position = Vector2(214, 66)
	_ar_val.add_theme_font_size_override("font_size", 15)
	_ar_val.add_theme_color_override("font_color", Color(0.72, 0.88, 1.0))
	bl_box.add_child(_ar_val)

	_key_label = Label.new()
	_key_label.position = Vector2(10, 0)
	_key_label.add_theme_font_size_override("font_size", 16)
	_key_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.26))
	_key_label.text = ""
	bl_box.add_child(_key_label)

	# Bottom-right Weapon, Alt-Fire & Ammo
	var br_box := Control.new()
	br_box.anchor_left = 1.0
	br_box.anchor_right = 1.0
	br_box.anchor_top = 1.0
	br_box.anchor_bottom = 1.0
	br_box.offset_left = -394.0
	br_box.offset_right = -18.0
	br_box.offset_top = -142.0
	br_box.offset_bottom = -18.0
	br_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(br_box)

	# Blood & Ash Momentum Meter (sits cleanly above weapon card when active)
	_momentum_label = Label.new()
	_momentum_label.position = Vector2(0, 0)
	_momentum_label.size = Vector2(376, 18)
	_momentum_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_momentum_label.add_theme_font_size_override("font_size", 13)
	_momentum_label.add_theme_color_override("font_color", Color(1.0, 0.78, 0.30))
	_momentum_label.visible = false
	br_box.add_child(_momentum_label)

	_momentum_bar = ProgressBar.new()
	_momentum_bar.position = Vector2(120, 19)
	_momentum_bar.size = Vector2(256, 6)
	_momentum_bar.max_value = 100.0
	_momentum_bar.show_percentage = false
	var mst := _make_bar_style(Color(0.10, 0.06, 0.06, 0.85), Color(1.0, 0.48, 0.14))
	_momentum_bar.add_theme_stylebox_override("background", mst[0])
	_momentum_bar.add_theme_stylebox_override("fill", mst[1])
	_momentum_bar.visible = false
	br_box.add_child(_momentum_bar)

	var wp_panel := Panel.new()
	wp_panel.position = Vector2(0, 28)
	wp_panel.size = Vector2(376, 98)
	wp_panel.add_theme_stylebox_override("panel", _make_hud_bezel())
	br_box.add_child(wp_panel)

	_weapon_label = Label.new()
	_weapon_label.position = Vector2(12, 33)
	if _font_narrow:
		_weapon_label.add_theme_font_override("font", _font_narrow)
	_weapon_label.add_theme_font_size_override("font_size", 17)
	_weapon_label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.65))
	br_box.add_child(_weapon_label)

	_alt_fire_label = Label.new()
	_alt_fire_label.position = Vector2(168, 61)
	_alt_fire_label.size = Vector2(196, 20)
	_alt_fire_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if _font_narrow:
		_alt_fire_label.add_theme_font_override("font", _font_narrow)
	_alt_fire_label.add_theme_font_size_override("font_size", 13)
	_alt_fire_label.add_theme_color_override("font_color", Color(0.55, 0.88, 0.96, 0.94))
	br_box.add_child(_alt_fire_label)

	_ammo_label = Label.new()
	_ammo_label.position = Vector2(12, 55)
	if _font_mono:
		_ammo_label.add_theme_font_override("font", _font_mono)
	_ammo_label.add_theme_font_size_override("font_size", 21)
	_ammo_label.add_theme_color_override("font_color", Color(1.0, 0.78, 0.34))
	br_box.add_child(_ammo_label)

	_reload_bar = ProgressBar.new()
	_reload_bar.position = Vector2(12, 85)
	_reload_bar.size = Vector2(352, 7)
	_reload_bar.max_value = 1.0
	_reload_bar.show_percentage = false
	var rst := _make_bar_style(Color(0.10, 0.10, 0.14, 0.9), Color(0.95, 0.72, 0.25))
	_reload_bar.add_theme_stylebox_override("background", rst[0])
	_reload_bar.add_theme_stylebox_override("fill", rst[1])
	_reload_bar.visible = false
	br_box.add_child(_reload_bar)

	# Sleek Weapon Slot Pill Bar (replaces raw ASCII text)
	var pill_row := HBoxContainer.new()
	pill_row.position = Vector2(10, 96)
	pill_row.size = Vector2(356, 24)
	pill_row.add_theme_constant_override("separation", 4)
	br_box.add_child(pill_row)
	_slot_pills.clear()
	_slot_pill_lbls.clear()
	for wid in PlayerExplorer.WEAPON_COUNT:
		var pc := PanelContainer.new()
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lbl := Label.new()
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if _font_narrow:
			lbl.add_theme_font_override("font", _font_narrow)
		lbl.add_theme_font_size_override("font_size", 11)
		pc.add_child(lbl)
		pill_row.add_child(pc)
		_slot_pills.append(pc)
		_slot_pill_lbls.append(lbl)

	_slots_label = Label.new()
	_slots_label.visible = false
	br_box.add_child(_slots_label)

	# Controls hint bottom-center
	var hint := Label.new()
	hint.anchor_left = 0.5
	hint.anchor_right = 0.5
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = -360.0
	hint.offset_right = 360.0
	hint.offset_top = -34.0
	hint.offset_bottom = -12.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.72, 0.70, 0.76, 0.75))
	hint.text = "LMB Fire  |  RMB Alt-Fire  |  R Reload  |  Q Dash  |  Ctrl/C Slide  |  1-7 Weapons  |  E Interact  |  F Lantern"
	add_child(hint)

	# Death / Victory Overlay
	_overlay = ColorRect.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.color = Color(0.04, 0.02, 0.03, 0.78)
	_overlay.visible = false
	add_child(_overlay)

	_overlay_title = Label.new()
	_overlay_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_title.anchor_left = 0.5
	_overlay_title.anchor_right = 0.5
	_overlay_title.anchor_top = 0.5
	_overlay_title.anchor_bottom = 0.5
	_overlay_title.offset_left = -460.0
	_overlay_title.offset_right = 460.0
	_overlay_title.offset_top = -100.0
	_overlay_title.offset_bottom = -36.0
	if _font_serif:
		_overlay_title.add_theme_font_override("font", _font_serif)
	_overlay_title.add_theme_font_size_override("font_size", 46)
	_overlay.add_child(_overlay_title)

	_overlay_sub = Label.new()
	_overlay_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_sub.anchor_left = 0.5
	_overlay_sub.anchor_right = 0.5
	_overlay_sub.anchor_top = 0.5
	_overlay_sub.anchor_bottom = 0.5
	_overlay_sub.offset_left = -460.0
	_overlay_sub.offset_right = 460.0
	_overlay_sub.offset_top = -24.0
	_overlay_sub.offset_bottom = 130.0
	_overlay_sub.add_theme_font_size_override("font_size", 20)
	_overlay_sub.add_theme_color_override("font_color", Color(0.88, 0.84, 0.78))
	_overlay.add_child(_overlay_sub)


func refresh_stats() -> void:
	if player == null:
		return
	if player.health < _last_hp:
		_hp_trail_hold = 0.28
	elif player.health > _hp_trail_val:
		_hp_trail_val = player.health
	_last_hp = player.health

	_hp_bar.value = player.health
	_hp_trail_bar.value = maxf(_hp_trail_val, player.health)
	_hp_val.text = "HP %d" % int(ceil(player.health))
	_ar_bar.value = player.armor
	_ar_val.text = "AR %d" % int(ceil(player.armor))
	var w_title: String = PlayerExplorer.WEAPON_NAMES[player.active_weapon]
	if player.active_weapon == PlayerExplorer.WeaponId.MACE and player.katana_mode:
		w_title = "CRIMSON KATANA"
	elif player.is_dual_wielding(player.active_weapon):
		w_title = "DUAL " + ("REVOLVERS" if player.active_weapon == PlayerExplorer.WeaponId.REVOLVER else "SMGs")
	_weapon_label.text = "[%d] %s" % [player.active_weapon + 1, w_title]
	if _alt_fire_label:
		_alt_fire_label.text = "RMB: %s" % player.get_alt_fire_name()
	var am := player.get_active_ammo()
	var mg := player.get_active_mag()
	if am < 0 or player.god_mode:
		_ammo_label.text = "INF"
	elif player.is_reloading():
		_ammo_label.text = "RELOADING...  (%d)" % am
	else:
		_ammo_label.text = "%d / %d" % [mg, am]

	var slot_parts: PackedStringArray = []
	for wid in PlayerExplorer.WEAPON_COUNT:
		var unlocked := player.is_weapon_unlocked(wid)
		var is_cur := (wid == player.active_weapon)
		if not unlocked:
			slot_parts.append("[%d]?" % (wid + 1))
		elif is_cur:
			slot_parts.append("*%d:%s*" % [wid + 1, PlayerExplorer.WEAPON_SHORT_NAMES[wid]])
		else:
			slot_parts.append("%d:%s" % [wid + 1, PlayerExplorer.WEAPON_SHORT_NAMES[wid]])
		if wid < _slot_pills.size():
			var pst := StyleBoxFlat.new()
			pst.set_corner_radius_all(3)
			pst.set_border_width_all(1)
			var lbl := _slot_pill_lbls[wid]
			if is_cur:
				pst.bg_color = Color(0.88, 0.62, 0.18, 0.92)
				pst.border_color = Color(1.0, 0.90, 0.52)
				lbl.add_theme_color_override("font_color", Color(0.06, 0.05, 0.04))
				lbl.text = "%d %s" % [wid + 1, PlayerExplorer.WEAPON_SHORT_NAMES[wid].left(4).to_upper()]
			elif unlocked:
				pst.bg_color = Color(0.12, 0.13, 0.18, 0.85)
				pst.border_color = Color(0.42, 0.38, 0.32, 0.72)
				lbl.add_theme_color_override("font_color", Color(0.86, 0.84, 0.80))
				lbl.text = "%d %s" % [wid + 1, PlayerExplorer.WEAPON_SHORT_NAMES[wid].left(4).to_upper()]
			else:
				pst.bg_color = Color(0.06, 0.06, 0.08, 0.55)
				pst.border_color = Color(0.20, 0.20, 0.24, 0.50)
				lbl.add_theme_color_override("font_color", Color(0.38, 0.38, 0.44))
				lbl.text = "%d —" % (wid + 1)
			_slot_pills[wid].add_theme_stylebox_override("panel", pst)
	_slots_label.text = " ".join(slot_parts)

	var badges: PackedStringArray = []
	if player.god_mode:
		badges.append("[GOD MODE]")
	if player.has_iron_key:
		if dungeon and dungeon.is_facility_theme():
			badges.append("[SECURITY KEYCARD]")
		else:
			badges.append("[IRON KEY HELD]")
	_key_label.text = "  ".join(badges)


func get_explored_cell_count() -> int:
	return _minimap._explored_cells.size() if _minimap else 0


func set_sector_name(sec: String) -> void:
	if dungeon and dungeon.custom_map_mode:
		_sector_label.text = "CUSTOM LEVEL  ·  %s" % dungeon.get_level_title().to_upper()
		return
	var meta := DungeonBuilder.get_level_meta(MenuUI.floor_depth)
	var ltitle := dungeon.get_level_title().to_upper() if dungeon else "CRYPTS"
	if dungeon and dungeon.is_facility_theme():
		_sector_label.text = "%s %s  ·  %s  —  %s" % [String(meta.episode), String(meta.code), ltitle, sec.to_upper()]
	else:
		_sector_label.text = "LEVEL %d / 5  ·  %s  —  %s" % [MenuUI.floor_depth, ltitle, sec.to_upper()]


func set_kill_count(kills: int, total: int) -> void:
	_kills_label.text = "SLAIN: %d / %d" % [kills, total]


func show_banner(msg: String, duration: float = 2.5) -> void:
	_banner_label.text = msg
	_banner_timer = duration


func trigger_hitmarker(is_kill: bool, is_crit: bool = false, is_glance: bool = false) -> void:
	_hitmarker_t = 0.24 if (is_kill or is_crit) else (0.11 if is_glance else 0.14)
	_hitmarker_kill = is_kill
	_hitmarker_crit = is_crit
	_hitmarker_glance = is_glance and not is_crit and not is_kill


func trigger_parry_flash() -> void:
	_parry_flash = 1.0


func show_subtitle(tag: String, text: String, duration: float = 3.0) -> void:
	if not MenuUI.subtitles_enabled or _subtitle_panel == null or _subtitle_label == null:
		return
	_subtitle_label.text = "[%s] %s" % [tag.to_upper(), text] if not tag.is_empty() else text
	_subtitle_timer = maxf(0.5, duration)
	_subtitle_panel.visible = true
	_subtitle_panel.modulate.a = 1.0


func trigger_damage_flash(amount: float, source_dir: Vector3 = Vector3.ZERO) -> void:
	_dmg_flash = clampf(_dmg_flash + amount * 0.025, 0.35, 1.0)
	if player and source_dir.length_squared() > 0.01:
		# source_dir is knockback direction (attacker -> player), so attacker lies along -source_dir
		var to_attacker := Vector3(-source_dir.x, 0.0, -source_dir.z).normalized()
		var fwd := -player.global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var right := player.global_transform.basis.x
		right.y = 0.0
		right = right.normalized()
		var lx := to_attacker.dot(right)
		var ly := -to_attacker.dot(fwd)
		_dmg_dir_angle = atan2(ly, lx)
		_dmg_dir_timer = 0.65


func update_boss_bar(cur_hp: float, max_hp: float, boss_name: String) -> void:
	if cur_hp <= 0.0 or boss_name.is_empty():
		_boss_box.visible = false
		_boss_trail_val = 0.0
		_last_boss_hp = 0.0
		return
	if not _boss_box.visible or max_hp != _boss_bar.max_value:
		_boss_trail_val = cur_hp
		_last_boss_hp = cur_hp
	elif cur_hp < _last_boss_hp:
		_boss_trail_hold = 0.26
	_last_boss_hp = cur_hp
	_boss_box.visible = true
	_boss_name_label.text = boss_name.to_upper()
	_boss_bar.max_value = max_hp
	_boss_bar.value = cur_hp
	_boss_trail_bar.max_value = max_hp
	_boss_trail_bar.value = maxf(_boss_trail_val, cur_hp)


func compute_level_rank(kills: int, total: int, secret_found: bool) -> String:
	var kill_ratio := float(kills) / maxf(1.0, float(total))
	var par_sec := 180.0 if (dungeon and dungeon.is_facility_theme()) else 240.0
	var score := 0
	if kill_ratio >= 0.90:
		score += 3
	elif kill_ratio >= 0.70:
		score += 2
	elif kill_ratio >= 0.45:
		score += 1
	if secret_found:
		score += 2
	if _elapsed <= par_sec:
		score += 2
	elif _elapsed <= par_sec * 1.45:
		score += 1
	if score >= 6:
		return "S"
	if score >= 4:
		return "A"
	if score >= 2:
		return "B"
	return "C"


func show_end_screen(is_victory: bool, kills: int, total: int, urns_broken: int = 0, total_urns: int = 10, secret_found: bool = false) -> void:
	_overlay.visible = true
	var sec_str := "1 / 1" if secret_found else "0 / 1"
	var rank_str := compute_level_rank(kills, total, secret_found)
	var stats_line := "RANK: [ %s ]   |   SLAIN: %d / %d   |   SECRETS: %s   |   URNS: %d / %d   |   TIME: %02d:%02d" % [
		rank_str, kills, total, sec_str, urns_broken, total_urns, int(_elapsed) / 60, int(_elapsed) % 60
	]
	if is_victory:
		if dungeon and dungeon.custom_map_mode:
			_overlay_title.text = "%s — CLEARED!" % dungeon.get_level_title().to_upper()
			_overlay_title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.28))
			var back_hint := "Press [F5] to Return to Level Editor   |   " if MenuUI.return_to_editor else ""
			_overlay_sub.text = "%s\n\n%sPress [R] to Replay Level" % [stats_line, back_hint]
		elif MenuUI.floor_depth >= MenuUI.MAX_LEVELS:
			_overlay_title.text = "CAMPAIGN VICTORY — MALAKOR VANQUISHED!"
			_overlay_title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.28))
			_overlay_sub.text = "You conquered all 10 levels — from Outpost Blackspire to the Throne of Ash & Iron!\n%s\nPress [R] to Play Again from S0" % stats_line
		else:
			var next_lvl := MenuUI.floor_depth + 1
			var next_meta := DungeonBuilder.get_level_meta(next_lvl)
			var next_code := String(next_meta.code)
			var next_title := String(next_meta.title)
			if dungeon and dungeon.is_facility_theme():
				_overlay_title.text = "%s CLEARED — LIFT ACTIVATED!" % dungeon.get_level_title().to_upper()
			else:
				_overlay_title.text = "LEVEL %d INTERMISSION — CLEARED!" % MenuUI.floor_depth
			_overlay_title.add_theme_color_override("font_color", Color(1.0, 0.80, 0.30))
			var verb := "Proceed" if DungeonBuilder.is_level_facility(next_lvl) else "Descend"
			_overlay_sub.text = "%s\n\nPress [ENTER] or [N] to %s to %s: %s   |   [R] Replay Campaign" % [
				stats_line, verb, next_code, next_title
			]
	else:
		_overlay_title.text = "YOU HAVE FALLEN"
		_overlay_title.add_theme_color_override("font_color", Color(0.95, 0.18, 0.14))
		var cur_code := String(DungeonBuilder.get_level_meta(MenuUI.floor_depth).code)
		_overlay_sub.text = "%s (%s)   |   %s\nPress [R] to Retry" % [
			cur_code, dungeon.get_level_title() if dungeon else "", stats_line
		]


func toggle_debug() -> void:
	_show_debug = not _show_debug
	_debug_label.visible = _show_debug


func _process(delta: float) -> void:
	if player and not player.is_dead and not player.victory:
		_elapsed += delta
		MenuUI.campaign_elapsed += delta
		if _speedrun_label:
			_speedrun_label.visible = MenuUI.speedrun_timer_enabled
			if MenuUI.speedrun_timer_enabled:
				var lm := int(_elapsed) / 60
				var ls := fmod(_elapsed, 60.0)
				var cm := int(MenuUI.campaign_elapsed) / 60
				var cs := fmod(MenuUI.campaign_elapsed, 60.0)
				_speedrun_label.text = "LVL %02d:%05.2f\nRUN %02d:%05.2f" % [lm, ls, cm, cs]
		if _reload_bar:
			if player.is_reloading():
				_reload_bar.visible = true
				_reload_bar.value = player.get_reload_progress()
			else:
				_reload_bar.visible = false
		if _interact_label and dungeon and player.camera:
			var prompt := dungeon.get_interact_prompt(player.global_position, -player.camera.global_transform.basis.z, player.has_iron_key or player.god_mode)
			if prompt.is_empty():
				_interact_label.visible = false
			else:
				_interact_label.visible = true
				_interact_label.text = prompt
				if prompt.begins_with("[LOCKED]") or prompt.begins_with("[UNPOWERED]"):
					_interact_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.28))
				else:
					_interact_label.add_theme_color_override("font_color", Color(0.98, 0.88, 0.42))
	elif _interact_label:
		_interact_label.visible = false

	# Smooth delayed damage trail for Player HP, Boss HP, Momentum Meter & Objective Tracker
	if player:
		if _momentum_label and _momentum_bar:
			if player.momentum >= 1.0:
				_momentum_label.visible = true
				_momentum_bar.visible = true
				_momentum_bar.value = player.momentum
				var tier := player.get_momentum_tier()
				var mname := player.get_momentum_name()
				var pct := int(roundf((player.get_reload_speed_mult() - 1.0) * 100.0))
				_momentum_label.text = ("FERVOR: %s  (+%d%% RELOAD)" % [mname, pct]) if tier > 0 else "FERVOR BUILDING..."
				var mcols := [Color(0.85, 0.78, 0.65), Color(1.0, 0.76, 0.35), Color(1.0, 0.50, 0.16), Color(1.0, 0.24, 0.18), Color(1.0, 0.92, 0.62)]
				_momentum_label.add_theme_color_override("font_color", mcols[tier])
			else:
				_momentum_label.visible = false
				_momentum_bar.visible = false
		if _objective_label and dungeon:
			var obj_txt := ""
			if encounter and encounter.crucible_active:
				var m_lbl: String = MenuUI.MUTATOR_NAMES[clampi(MenuUI.crucible_mutator, 0, MenuUI.MUTATOR_NAMES.size() - 1)]
				obj_txt = "CRUCIBLE WAVE %d  (BEST: W%d  ·  %s)" % [encounter.crucible_wave, MenuUI.crucible_best_wave, m_lbl.to_upper()]
				if player.overcharge_timer > 0.0:
					obj_txt += "  ·  2× OVERCHARGE %ds" % ceili(player.overcharge_timer)
				if player.haste_timer > 0.0:
					obj_txt += "  ·  HASTE %ds" % ceili(player.haste_timer)
			elif not dungeon.power_restored and dungeon.power_switch_pos != Vector3.ZERO:
				obj_txt = "OBJECTIVE: Restore West Yard Auxiliary Generator"
			elif dungeon.is_facility_theme():
				if not player.has_iron_key and not dungeon.gate_open and dungeon.gate_pos != Vector3.ZERO:
					obj_txt = "OBJECTIVE: Find Security Keycard & Unlock Airlock"
				else:
					obj_txt = "OBJECTIVE: Reach & Activate the Descent Lift"
			else:
				if not player.has_iron_key and not dungeon.gate_open:
					obj_txt = "OBJECTIVE: Claim the Iron Key & Unseal the Boss Gate"
				else:
					obj_txt = "OBJECTIVE: Vanquish the Floor Guardian"
			_objective_label.text = obj_txt
		if _hp_trail_hold > 0.0:
			_hp_trail_hold = maxf(0.0, _hp_trail_hold - delta)
		elif _hp_trail_val > player.health:
			_hp_trail_val = move_toward(_hp_trail_val, player.health, delta * 36.0)
		else:
			_hp_trail_val = player.health
		_hp_trail_bar.value = maxf(_hp_trail_val, player.health)

	if _boss_box.visible:
		if _boss_trail_hold > 0.0:
			_boss_trail_hold = maxf(0.0, _boss_trail_hold - delta)
		elif _boss_trail_val > _boss_bar.value:
			var rate := maxf(_boss_bar.max_value * 0.22, 45.0)
			_boss_trail_val = move_toward(_boss_trail_val, _boss_bar.value, delta * rate)
		else:
			_boss_trail_val = _boss_bar.value
		_boss_trail_bar.value = maxf(_boss_trail_val, _boss_bar.value)

	if _banner_timer > 0.0:
		_banner_timer = maxf(0.0, _banner_timer - delta)
		_banner_label.modulate.a = clampf(_banner_timer, 0.0, 1.0)
	else:
		_banner_label.modulate.a = 0.0

	if _subtitle_panel:
		if not MenuUI.subtitles_enabled or _subtitle_timer <= 0.0:
			_subtitle_panel.visible = false
		else:
			_subtitle_timer = maxf(0.0, _subtitle_timer - delta)
			_subtitle_panel.visible = true
			_subtitle_panel.modulate.a = clampf(_subtitle_timer * 1.5, 0.0, 1.0)

	if _hitmarker_t > 0.0:
		_hitmarker_t = maxf(0.0, _hitmarker_t - delta)
	if _dmg_dir_timer > 0.0:
		_dmg_dir_timer = maxf(0.0, _dmg_dir_timer - delta)
	_crosshair.queue_redraw()
	_minimap.queue_redraw()

	_dmg_flash = maxf(0.0, _dmg_flash - delta * 1.9)
	_parry_flash = maxf(0.0, _parry_flash - delta * 2.8)
	var low_hp := 0.0
	if player and not player.is_dead and player.health < 28.0:
		low_hp = clampf((28.0 - player.health) / 22.0, 0.0, 1.0)

	if _vignette_mat:
		_vignette_mat.set_shader_parameter("damage_intensity", _dmg_flash)
		_vignette_mat.set_shader_parameter("low_hp_intensity", low_hp)
		_vignette_mat.set_shader_parameter("parry_intensity", _parry_flash)
		_vignette_mat.set_shader_parameter("time_sec", _elapsed)
	else:
		_vignette.color = Color(0.75, 0.04, 0.04, _dmg_flash * 0.65)

	if _show_debug and player and dungeon:
		var st := dungeon.get_stats()
		var alive := encounter.get_living_enemies().size() if encounter else 0
		_debug_label.text = "FPS: %d | Pos: (%.1f, %.1f, %.1f) | Alive: %d | Props: %d" % [
			Engine.get_frames_per_second(),
			player.global_position.x, player.global_position.y, player.global_position.z,
			alive, st.props
		]
