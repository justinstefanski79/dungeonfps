class_name CombatHUD
extends CanvasLayer

var player: PlayerExplorer
var dungeon: DungeonBuilder
var encounter: EncounterManager

var _sector_label: Label
var _kills_label: Label
var _banner_label: Label
var _debug_label: Label
var _hp_bar: ProgressBar
var _hp_val: Label
var _ar_bar: ProgressBar
var _ar_val: Label
var _weapon_label: Label
var _ammo_label: Label
var _reload_bar: ProgressBar
var _slots_label: Label
var _key_label: Label

var _boss_box: Control
var _boss_name_label: Label
var _boss_bar: ProgressBar

var _vignette: ColorRect
var _overlay: ColorRect
var _overlay_title: Label
var _overlay_sub: Label

var _crosshair: Control
var _minimap: Control

var _banner_timer: float = 0.0
var _hitmarker_t: float = 0.0
var _hitmarker_kill: bool = false
var _hitmarker_crit: bool = false
var _dmg_flash: float = 0.0
var _dmg_dir_timer: float = 0.0
var _dmg_dir_angle: float = 0.0
var _show_debug: bool = false
var _elapsed: float = 0.0


class CrosshairDraw extends Control:
	var hud: CombatHUD
	func _draw() -> void:
		var c := size * 0.5
		var gap := 6.0
		var ln := 9.0
		var col := Color(0.95, 0.90, 0.78, 0.85)
		draw_line(c + Vector2(-gap - ln, 0), c + Vector2(-gap, 0), col, 2.0)
		draw_line(c + Vector2(gap, 0), c + Vector2(gap + ln, 0), col, 2.0)
		draw_line(c + Vector2(0, -gap - ln), c + Vector2(0, -gap), col, 2.0)
		draw_line(c + Vector2(0, gap), c + Vector2(0, gap + ln), col, 2.0)
		draw_circle(c, 1.8, col)

		if hud and hud._hitmarker_t > 0.0:
			var a := clampf(hud._hitmarker_t * 5.0, 0.0, 1.0)
			var hc := Color(1.0, 0.20, 0.14, a) if hud._hitmarker_kill else (Color(1.0, 0.86, 0.18, a) if hud._hitmarker_crit else Color(0.96, 0.96, 0.98, a))
			var s := 14.0 if (hud._hitmarker_crit or hud._hitmarker_kill) else 10.0
			var w := 3.2 if hud._hitmarker_crit else 2.5
			draw_line(c + Vector2(-s, -s), c + Vector2(-4, -4), hc, w)
			draw_line(c + Vector2(s, -s), c + Vector2(4, -4), hc, w)
			draw_line(c + Vector2(-s, s), c + Vector2(-4, 4), hc, w)
			draw_line(c + Vector2(s, s), c + Vector2(4, 4), hc, w)

		if hud and hud._dmg_dir_timer > 0.0:
			var da := clampf(hud._dmg_dir_timer * 1.6, 0.0, 0.88)
			draw_arc(c, 42.0, hud._dmg_dir_angle - 0.44, hud._dmg_dir_angle + 0.44, 14, Color(1.0, 0.16, 0.12, da), 5.0)


class MinimapDraw extends Control:
	var hud: CombatHUD
	var _cache_key: String = ""
	var _min_gx: int = 0
	var _min_gz: int = 0
	var _cell_px: float = 2.0
	var _off_x: float = 0.0
	var _off_z: float = 0.0
	var _cached_rects: Array = []

	func _rebuild_cache() -> void:
		_cached_rects.clear()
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
				_cached_rects.append([Rect2(_off_x + (gx - min_gx) * _cell_px, _off_z + (gz - min_gz) * _cell_px, _cell_px + 0.5, _cell_px + 0.5), col])

	func _draw() -> void:
		if hud == null or hud.dungeon == null or hud.player == null:
			return
		var bg := Rect2(Vector2.ZERO, size)
		draw_rect(bg, Color(0.04, 0.04, 0.06, 0.78))
		draw_rect(bg, Color(0.55, 0.45, 0.30, 0.75), false, 2.0)

		var ck := "%d:%s:%s:%s:%d:%d" % [
			hud.dungeon.current_level, hud.dungeon.custom_title,
			str(hud.dungeon.gate_open), str(hud.dungeon.secret_open),
			int(size.x), hud.dungeon.cells.size()
		]
		if ck != _cache_key:
			_cache_key = ck
			_rebuild_cache()

		for rc in _cached_rects:
			draw_rect(rc[0], rc[1])

		var map_pt := func(wp: Vector3) -> Vector2:
			return Vector2(
				_off_x + (wp.x / DungeonBuilder.CELL_SIZE - float(_min_gx)) * _cell_px,
				_off_z + (wp.z / DungeonBuilder.CELL_SIZE - float(_min_gz)) * _cell_px
			)

		# Iron Key marker
		if hud.encounter and hud.encounter.iron_key_pickup and is_instance_valid(hud.encounter.iron_key_pickup) and not hud.encounter.iron_key_pickup.collected:
			draw_circle(map_pt.call(hud.encounter.iron_key_pickup.global_position), 3.4, Color(1.0, 0.85, 0.22))

		# Uncollected Weapon Pedestal markers
		if hud.encounter:
			for wp in hud.encounter.weapon_pickups:
				if not is_instance_valid(wp) or wp.collected:
					continue
				var wp2: Vector2 = map_pt.call(wp.global_position)
				var wcol := Color(0.38, 0.88, 1.0) if wp.weapon_id == PlayerExplorer.WeaponId.ASTRAL_STAFF else Color(1.0, 0.72, 0.25)
				draw_rect(Rect2(wp2.x - 2.6, wp2.y - 2.6, 5.2, 5.2), wcol)

		# Exit Lift Switch marker on non-boss facility levels
		if hud.dungeon.is_exit_switch_level() and hud.dungeon.exit_pos != Vector3.ZERO:
			draw_circle(map_pt.call(hud.dungeon.exit_pos), 4.0, Color(0.25, 1.0, 0.55))

		# Active enemies
		if hud.encounter:
			for e in hud.encounter.get_living_enemies():
				if e.state == EnemyBase.State.DORMANT:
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


func _build_ui() -> void:
	# Damage vignette overlay
	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.color = Color(0.75, 0.04, 0.04, 0.0)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vignette)

	# Crosshair (dead-center at any resolution/aspect)
	var ch := CrosshairDraw.new()
	ch.hud = self
	ch.set_anchors_preset(Control.PRESET_CENTER)
	ch.offset_left = -32.0
	ch.offset_top = -32.0
	ch.offset_right = 32.0
	ch.offset_bottom = 32.0
	ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ch)
	_crosshair = ch

	# Top-left Sector & Kills
	_sector_label = Label.new()
	_sector_label.position = Vector2(20, 14)
	_sector_label.add_theme_font_size_override("font_size", 20)
	_sector_label.add_theme_color_override("font_color", Color(0.94, 0.85, 0.68))
	add_child(_sector_label)

	_kills_label = Label.new()
	_kills_label.position = Vector2(20, 42)
	_kills_label.add_theme_font_size_override("font_size", 14)
	_kills_label.add_theme_color_override("font_color", Color(0.82, 0.72, 0.66, 0.9))
	add_child(_kills_label)

	_debug_label = Label.new()
	_debug_label.position = Vector2(20, 64)
	_debug_label.add_theme_font_size_override("font_size", 13)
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
	_banner_label.add_theme_font_size_override("font_size", 24)
	_banner_label.add_theme_color_override("font_color", Color(1.0, 0.80, 0.36))
	add_child(_banner_label)

	# Boss Health Bar (top-center)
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
	_boss_name_label.add_theme_font_size_override("font_size", 16)
	_boss_name_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.25))
	_boss_box.add_child(_boss_name_label)

	_boss_bar = ProgressBar.new()
	_boss_bar.position = Vector2(0, 24)
	_boss_bar.size = Vector2(560, 16)
	_boss_bar.show_percentage = false
	var bs := _make_bar_style(Color(0.12, 0.04, 0.04, 0.88), Color(0.86, 0.16, 0.08))
	_boss_bar.add_theme_stylebox_override("background", bs[0])
	_boss_bar.add_theme_stylebox_override("fill", bs[1])
	_boss_box.add_child(_boss_bar)

	# Top-right Minimap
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

	# Bottom-left Health / Armor / Key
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

	var hp_panel := ColorRect.new()
	hp_panel.position = Vector2(0, 28)
	hp_panel.size = Vector2(288, 78)
	hp_panel.color = Color(0.05, 0.05, 0.07, 0.72)
	bl_box.add_child(hp_panel)

	var hst := _make_bar_style(Color(0.14, 0.05, 0.05, 0.9), Color(0.78, 0.14, 0.14))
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

	# Bottom-right Weapon & Ammo
	var br_box := Control.new()
	br_box.anchor_left = 1.0
	br_box.anchor_right = 1.0
	br_box.anchor_top = 1.0
	br_box.anchor_bottom = 1.0
	br_box.offset_left = -384.0
	br_box.offset_right = -18.0
	br_box.offset_top = -110.0
	br_box.offset_bottom = -18.0
	br_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(br_box)

	var wp_panel := ColorRect.new()
	wp_panel.position = Vector2(0, 0)
	wp_panel.size = Vector2(366, 92)
	wp_panel.color = Color(0.05, 0.05, 0.07, 0.76)
	br_box.add_child(wp_panel)

	_weapon_label = Label.new()
	_weapon_label.position = Vector2(12, 5)
	_weapon_label.add_theme_font_size_override("font_size", 16)
	_weapon_label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.65))
	br_box.add_child(_weapon_label)

	_ammo_label = Label.new()
	_ammo_label.position = Vector2(12, 27)
	_ammo_label.add_theme_font_size_override("font_size", 21)
	_ammo_label.add_theme_color_override("font_color", Color(1.0, 0.78, 0.34))
	br_box.add_child(_ammo_label)

	_reload_bar = ProgressBar.new()
	_reload_bar.position = Vector2(12, 56)
	_reload_bar.size = Vector2(342, 8)
	_reload_bar.max_value = 1.0
	_reload_bar.show_percentage = false
	var rst := _make_bar_style(Color(0.10, 0.10, 0.14, 0.9), Color(0.95, 0.72, 0.25))
	_reload_bar.add_theme_stylebox_override("background", rst[0])
	_reload_bar.add_theme_stylebox_override("fill", rst[1])
	_reload_bar.visible = false
	br_box.add_child(_reload_bar)

	_slots_label = Label.new()
	_slots_label.position = Vector2(12, 69)
	_slots_label.add_theme_font_size_override("font_size", 11)
	_slots_label.add_theme_color_override("font_color", Color(0.76, 0.74, 0.80))
	br_box.add_child(_slots_label)

	# Controls hint bottom-center
	var hint := Label.new()
	hint.anchor_left = 0.5
	hint.anchor_right = 0.5
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_left = -290.0
	hint.offset_right = 290.0
	hint.offset_top = -34.0
	hint.offset_bottom = -12.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color(0.72, 0.70, 0.76, 0.75))
	hint.text = "LMB Fire  |  R Reload  |  RMB/Q Dash  |  1-7 Weapons  |  E Interact  |  F Lantern"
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
	_hp_bar.value = player.health
	_hp_val.text = "HP %d" % int(ceil(player.health))
	_ar_bar.value = player.armor
	_ar_val.text = "AR %d" % int(ceil(player.armor))
	_weapon_label.text = "[%d] %s" % [player.active_weapon + 1, PlayerExplorer.WEAPON_NAMES[player.active_weapon]]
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
		if not player.is_weapon_unlocked(wid):
			slot_parts.append("[%d]?" % (wid + 1))
		elif wid == player.active_weapon:
			slot_parts.append("*%d:%s*" % [wid + 1, PlayerExplorer.WEAPON_SHORT_NAMES[wid]])
		else:
			slot_parts.append("%d:%s" % [wid + 1, PlayerExplorer.WEAPON_SHORT_NAMES[wid]])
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


func trigger_hitmarker(is_kill: bool, is_crit: bool = false) -> void:
	_hitmarker_t = 0.24 if (is_kill or is_crit) else 0.14
	_hitmarker_kill = is_kill
	_hitmarker_crit = is_crit


func trigger_damage_flash(amount: float, source_dir: Vector3 = Vector3.ZERO) -> void:
	_dmg_flash = clampf(_dmg_flash + amount * 0.018, 0.25, 0.68)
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
		return
	_boss_box.visible = true
	_boss_name_label.text = boss_name.to_upper()
	_boss_bar.max_value = max_hp
	_boss_bar.value = cur_hp


func show_end_screen(is_victory: bool, kills: int, total: int, urns_broken: int = 0, total_urns: int = 10, secret_found: bool = false) -> void:
	_overlay.visible = true
	var sec_str := "1 / 1" if secret_found else "0 / 1"
	var stats_line := "SLAIN: %d / %d   |   SECRETS: %s   |   URNS: %d / %d   |   TIME: %02d:%02d" % [
		kills, total, sec_str, urns_broken, total_urns, int(_elapsed) / 60, int(_elapsed) % 60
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
			_overlay_sub.text = "You conquered all 5 levels of the Crypts of Ash & Iron!\n%s\nPress [R] to Play Again from Level 1" % stats_line
		else:
			var next_lvl := MenuUI.floor_depth + 1
			var next_title := DungeonBuilder.get_level_title_for(next_lvl)
			if dungeon and dungeon.is_facility_theme():
				_overlay_title.text = "%s CLEARED — LIFT ACTIVATED!" % dungeon.get_level_title().to_upper()
			else:
				_overlay_title.text = "LEVEL %d INTERMISSION — CLEARED!" % MenuUI.floor_depth
			_overlay_title.add_theme_color_override("font_color", Color(1.0, 0.80, 0.30))
			_overlay_sub.text = "%s\n\nPress [ENTER] or [N] to Descend to Level %d: %s   |   [R] Replay Campaign" % [
				stats_line, next_lvl, next_title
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
		if _reload_bar:
			if player.is_reloading():
				_reload_bar.visible = true
				_reload_bar.value = player.get_reload_progress()
			else:
				_reload_bar.visible = false

	if _banner_timer > 0.0:
		_banner_timer = maxf(0.0, _banner_timer - delta)
		_banner_label.modulate.a = clampf(_banner_timer, 0.0, 1.0)
	else:
		_banner_label.modulate.a = 0.0

	if _hitmarker_t > 0.0:
		_hitmarker_t = maxf(0.0, _hitmarker_t - delta)
	if _dmg_dir_timer > 0.0:
		_dmg_dir_timer = maxf(0.0, _dmg_dir_timer - delta)
	_crosshair.queue_redraw()
	_minimap.queue_redraw()

	if _dmg_flash > 0.0:
		_dmg_flash = maxf(0.0, _dmg_flash - delta * 1.4)
		_vignette.color = Color(0.75, 0.04, 0.04, _dmg_flash)
	else:
		_vignette.color = Color(0.75, 0.04, 0.04, 0.0)

	if _show_debug and player and dungeon:
		var st := dungeon.get_stats()
		var alive := encounter.get_living_enemies().size() if encounter else 0
		_debug_label.text = "FPS: %d | Pos: (%.1f, %.1f, %.1f) | Alive: %d | Props: %d" % [
			Engine.get_frames_per_second(),
			player.global_position.x, player.global_position.y, player.global_position.z,
			alive, st.props
		]
