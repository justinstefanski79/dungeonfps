class_name MenuUI
extends CanvasLayer

signal game_started()
signal resume_requested()
signal restart_requested()
signal level_selected(level_num: int)
signal custom_level_selected(filename: String)
signal editor_requested()
signal crucible_requested()
signal settings_changed()

const MIN_LEVEL := -4
const MAX_LEVELS := 5
const SETTINGS_PATH := "user://settings.cfg"

# Persistent run & settings state across scene reloads (5-Level Surface Outpost S0-S4 + 5-Level Crypts L1-L5)
static var floor_depth: int = -4
static var has_started_once: bool = false
static var difficulty: int = 1 # 0=Acolyte, 1=Slayer, 2=Nightmare
static var mouse_sens: float = 0.0022
static var fov_deg: float = 74.0
static var master_vol: float = 0.85
static var sfx_vol: float = 0.90
static var music_vol: float = 0.80
static var ambient_vol: float = 0.85
static var sdfgi_enabled: bool = true
static var ssr_enabled: bool = true
static var headbob_enabled: bool = true
static var shake_scale: float = 1.0
static var window_mode: int = 0 # 0=Windowed, 1=Borderless, 2=Fullscreen
static var vsync_enabled: bool = true
static var msaa_mode: int = 1 # 0=Off, 1=2x, 2=4x
static var invert_y: bool = false
static var speedrun_timer_enabled: bool = false
static var campaign_elapsed: float = 0.0
static var crucible_mode: bool = false
static var crucible_mutator: int = 0 # 0=Standard, 1=Mace & Parry Only, 2=Instagib, 3=Low Gravity
static var crucible_best_wave: int = 0
static var custom_keybinds: Dictionary = {} # action_name -> int(keycode)
const MUTATOR_NAMES := ["Standard", "Mace & Parry Only", "Instagib Glass Cannon", "Low Gravity"]
static var _settings_loaded: bool = false
static var _video_mode_applied_once: bool = false

const REBIND_ACTIONS := [
	["jump", "Jump / Mantle", KEY_SPACE],
	["sprint", "Sprint", KEY_SHIFT],
	["crouch", "Crouch / Slide", KEY_CTRL],
	["dash", "Combat Dash", KEY_Q],
	["reload", "Reload", KEY_R],
	["interact", "Interact", KEY_E],
	["lantern", "Occult Veil Lantern", KEY_F],
]
static var unlocked_weapons: Dictionary = {0: true}
static var carry_valid: bool = false
static var carry_health: float = 100.0
static var carry_armor: float = 25.0
static var carry_ammo: Dictionary = {}
static var carry_mag_ammo: Dictionary = {}
static var carry_active_weapon: int = 1
static var custom_level_data: Dictionary = {}
static var custom_level_name: String = ""
static var return_to_editor: bool = false
static var launch_editor_on_load: bool = false


static func apply_audio_volumes() -> void:
	if DisplayServer.get_name() == "headless":
		return
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, master_vol)))
	for pair in [["SFX", sfx_vol], ["SFX_Occluded", sfx_vol], ["Music", music_vol], ["Ambient", ambient_vol]]:
		var bidx := AudioServer.get_bus_index(String(pair[0]))
		if bidx != -1:
			AudioServer.set_bus_volume_db(bidx, linear_to_db(maxf(0.0001, float(pair[1]))))


static func ensure_rebindable_actions() -> void:
	for entry in REBIND_ACTIONS:
		var act: String = String(entry[0])
		var def_key: int = int(entry[2])
		if not InputMap.has_action(act):
			InputMap.add_action(act)
			var ev := InputEventKey.new()
			ev.keycode = def_key as Key
			ev.physical_keycode = def_key as Key
			InputMap.action_add_event(act, ev)


static func apply_keybinds() -> void:
	ensure_rebindable_actions()
	for act in custom_keybinds.keys():
		var kc: int = int(custom_keybinds[act])
		if kc <= 0 or not InputMap.has_action(String(act)):
			continue
		InputMap.action_erase_events(String(act))
		var ev := InputEventKey.new()
		ev.keycode = kc as Key
		ev.physical_keycode = kc as Key
		InputMap.action_add_event(String(act), ev)


static func get_action_key_label(act: String) -> String:
	ensure_rebindable_actions()
	for ev in InputMap.action_get_events(act):
		if ev is InputEventKey:
			var k := (ev as InputEventKey).keycode
			if k == KEY_NONE:
				k = (ev as InputEventKey).physical_keycode
			return OS.get_keycode_string(k)
	return "UNBOUND"


func apply_video_settings(force_window_mode: bool = false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var cur_mode := DisplayServer.window_get_mode()
	if not force_window_mode and _video_mode_applied_once:
		# Preserve any live fullscreen / borderless / maximized state across scene reloads (level transitions)
		if cur_mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
			window_mode = 2
		elif cur_mode == DisplayServer.WINDOW_MODE_FULLSCREEN:
			window_mode = 1
		elif cur_mode == DisplayServer.WINDOW_MODE_WINDOWED:
			window_mode = 0
		if _wm_btn and is_instance_valid(_wm_btn):
			_wm_btn.selected = window_mode
	else:
		_video_mode_applied_once = true
		var target_mode := DisplayServer.WINDOW_MODE_WINDOWED
		match window_mode:
			1:
				target_mode = DisplayServer.WINDOW_MODE_FULLSCREEN
			2:
				target_mode = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		# On initial startup, never yank an externally maximized/fullscreen window back to windowed
		if force_window_mode or (window_mode != 0 and cur_mode != target_mode):
			if cur_mode != target_mode:
				DisplayServer.window_set_mode(target_mode)
		if _wm_btn and is_instance_valid(_wm_btn):
			_wm_btn.selected = window_mode
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED)
	var vp := get_viewport()
	if vp:
		var msaa_vals := [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]
		vp.msaa_3d = msaa_vals[clampi(msaa_mode, 0, msaa_vals.size() - 1)]


static func load_settings() -> void:
	if _settings_loaded:
		return
	_settings_loaded = true
	ensure_rebindable_actions()
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	difficulty = clampi(int(cfg.get_value("gameplay", "difficulty", difficulty)), 0, DIFF_NAMES.size() - 1)
	mouse_sens = clampf(float(cfg.get_value("controls", "mouse_sens", mouse_sens)), 0.0008, 0.0050)
	invert_y = bool(cfg.get_value("controls", "invert_y", invert_y))
	fov_deg = clampf(float(cfg.get_value("video", "fov_deg", fov_deg)), 60.0, 100.0)
	sdfgi_enabled = bool(cfg.get_value("video", "sdfgi_enabled", sdfgi_enabled))
	ssr_enabled = bool(cfg.get_value("video", "ssr_enabled", ssr_enabled))
	headbob_enabled = bool(cfg.get_value("video", "headbob_enabled", headbob_enabled))
	shake_scale = clampf(float(cfg.get_value("video", "shake_scale", shake_scale)), 0.0, 1.5)
	window_mode = clampi(int(cfg.get_value("video", "window_mode", window_mode)), 0, 2)
	vsync_enabled = bool(cfg.get_value("video", "vsync_enabled", vsync_enabled))
	msaa_mode = clampi(int(cfg.get_value("video", "msaa_mode", msaa_mode)), 0, 2)
	speedrun_timer_enabled = bool(cfg.get_value("gameplay", "speedrun_timer", speedrun_timer_enabled))
	crucible_best_wave = maxi(0, int(cfg.get_value("gameplay", "crucible_best_wave", crucible_best_wave)))
	master_vol = clampf(float(cfg.get_value("audio", "master_vol", master_vol)), 0.0, 1.0)
	sfx_vol = clampf(float(cfg.get_value("audio", "sfx_vol", sfx_vol)), 0.0, 1.0)
	music_vol = clampf(float(cfg.get_value("audio", "music_vol", music_vol)), 0.0, 1.0)
	ambient_vol = clampf(float(cfg.get_value("audio", "ambient_vol", ambient_vol)), 0.0, 1.0)
	for entry in REBIND_ACTIONS:
		var act := String(entry[0])
		if cfg.has_section_key("keybinds", act):
			custom_keybinds[act] = int(cfg.get_value("keybinds", act, int(entry[2])))
	apply_keybinds()
	apply_audio_volumes()


static func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("gameplay", "difficulty", difficulty)
	cfg.set_value("controls", "mouse_sens", mouse_sens)
	cfg.set_value("controls", "invert_y", invert_y)
	cfg.set_value("video", "fov_deg", fov_deg)
	cfg.set_value("video", "sdfgi_enabled", sdfgi_enabled)
	cfg.set_value("video", "ssr_enabled", ssr_enabled)
	cfg.set_value("video", "headbob_enabled", headbob_enabled)
	cfg.set_value("video", "shake_scale", shake_scale)
	cfg.set_value("video", "window_mode", window_mode)
	cfg.set_value("video", "vsync_enabled", vsync_enabled)
	cfg.set_value("video", "msaa_mode", msaa_mode)
	cfg.set_value("gameplay", "speedrun_timer", speedrun_timer_enabled)
	cfg.set_value("gameplay", "crucible_best_wave", crucible_best_wave)
	cfg.set_value("audio", "master_vol", master_vol)
	cfg.set_value("audio", "sfx_vol", sfx_vol)
	cfg.set_value("audio", "music_vol", music_vol)
	cfg.set_value("audio", "ambient_vol", ambient_vol)
	for act in custom_keybinds.keys():
		cfg.set_value("keybinds", String(act), int(custom_keybinds[act]))
	cfg.save(SETTINGS_PATH)


static func clear_carry_state() -> void:
	carry_valid = false
	carry_health = 100.0
	carry_armor = 25.0
	carry_ammo = {}
	carry_mag_ammo = {}
	carry_active_weapon = 1


static func save_carry_state(p: PlayerExplorer) -> void:
	if p == null:
		return
	carry_valid = true
	carry_health = clampf(p.health, 50.0, p.max_health)
	carry_armor = clampf(p.armor, 0.0, p.max_armor)
	carry_ammo = p.ammo.duplicate()
	carry_mag_ammo = p.mag_ammo.duplicate()
	carry_active_weapon = p.active_weapon


static func reset_campaign_weapons() -> void:
	unlocked_weapons = {0: true}
	campaign_elapsed = 0.0
	clear_carry_state()

const DIFF_NAMES := ["Acolyte", "Slayer", "Nightmare"]
const DIFF_MULT := [0.85, 1.12, 1.32]
const DIFF_DMG_MULT := [0.80, 1.22, 1.50]
const DIFF_SPEED_MULT := [0.88, 1.08, 1.22]
const DIFF_CD_MULT := [1.22, 0.86, 0.70]
const DIFF_PROJ_MULT := [0.85, 1.12, 1.30]
const DIFF_LEAD_MULT := [0.0, 0.38, 0.65]


static func get_damage_scale() -> float:
	return DIFF_DMG_MULT[clampi(difficulty, 0, DIFF_DMG_MULT.size() - 1)]


static func get_lead_factor() -> float:
	return DIFF_LEAD_MULT[clampi(difficulty, 0, DIFF_LEAD_MULT.size() - 1)]


static func get_speed_scale() -> float:
	return DIFF_SPEED_MULT[clampi(difficulty, 0, DIFF_SPEED_MULT.size() - 1)]


static func get_aggression_scale() -> float:
	return DIFF_CD_MULT[clampi(difficulty, 0, DIFF_CD_MULT.size() - 1)]


static func get_proj_speed_scale() -> float:
	return DIFF_PROJ_MULT[clampi(difficulty, 0, DIFF_PROJ_MULT.size() - 1)]


static func sync_weapons_for_level(lvl: int) -> void:
	# Ensure Level Select grants baseline weapons expected for jumping directly into lvl
	clear_carry_state()
	unlocked_weapons = {0: true}
	if lvl >= -2:
		unlocked_weapons[1] = true # Revolver (from Surface Outpost S1)
	if lvl == -1 or lvl == 0 or lvl >= 2:
		unlocked_weapons[2] = true # Shotgun (from S2 / L1)
	if lvl >= 3:
		unlocked_weapons[3] = true # Crossbow (from L2)
	if lvl >= 4:
		unlocked_weapons[4] = true # Mortar (from L3)
	if lvl >= 5:
		unlocked_weapons[5] = true # Machine Gun (from L4)

var is_menu_open: bool = false
var _bg: ColorRect
var _panel: PanelContainer
var _tabs: TabContainer
var _title_lbl: Label
var _sub_lbl: Label
var _btn_play: Button
var _btn_restart: Button
var _btn_editor: Button
var _btn_quit: Button
var _sens_slider: HSlider
var _fov_slider: HSlider
var _vol_slider: HSlider
var _sfx_slider: HSlider
var _mus_slider: HSlider
var _amb_slider: HSlider
var _shake_slider: HSlider
var _sdfgi_chk: CheckButton
var _ssr_chk: CheckButton
var _bob_chk: CheckButton
var _diff_btn: OptionButton
var _lvl_btn: OptionButton
var _wm_btn: OptionButton
var _custom_row: HBoxContainer
var _custom_btn: OptionButton
var _is_title_mode: bool = true
var _rebinding_action: String = ""
var _rebind_buttons: Dictionary = {}


func _ready() -> void:
	load_settings()
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	apply_audio_volumes()
	apply_video_settings()
	if not has_started_once and DisplayServer.get_name() != "headless":
		open_title()
	else:
		close_menu()


func _input(event: InputEvent) -> void:
	if _rebinding_action.is_empty():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kev := event as InputEventKey
		var act := _rebinding_action
		_rebinding_action = ""
		if kev.keycode != KEY_ESCAPE:
			var kc := int(kev.keycode if kev.keycode != KEY_NONE else kev.physical_keycode)
			custom_keybinds[act] = kc
			apply_keybinds()
			save_settings()
		if _rebind_buttons.has(act):
			(_rebind_buttons[act] as Button).text = get_action_key_label(act)
		get_viewport().set_input_as_handled()


func _add_slider_row(parent: VBoxContainer, label_txt: String, min_v: float, max_v: float, step_v: float, cur_v: float, fmt: Callable, on_change: Callable) -> HSlider:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = label_txt
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)
	var val_lbl := Label.new()
	val_lbl.text = String(fmt.call(cur_v))
	val_lbl.add_theme_color_override("font_color", Color(0.95, 0.82, 0.48))
	row.add_child(val_lbl)
	parent.add_child(row)

	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = cur_v
	sl.value_changed.connect(func(v: float):
		val_lbl.text = String(fmt.call(v))
		on_change.call(v)
	)
	parent.add_child(sl)
	return sl


func _build_ui() -> void:
	_bg = ColorRect.new()
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.color = Color(0.02, 0.02, 0.04, 0.48)
	add_child(_bg)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(540, 0)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.055, 0.085, 0.88)
	st.border_color = Color(0.76, 0.58, 0.30, 0.88)
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	st.set_content_margin_all(22)
	_panel.add_theme_stylebox_override("panel", st)
	center.add_child(_panel)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 10)
	_panel.add_child(root_vb)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var serif_f := load("res://assets/fonts/LiberationSerif-Bold.ttf") as Font
	if serif_f:
		_title_lbl.add_theme_font_override("font", serif_f)
	_title_lbl.add_theme_font_size_override("font_size", 32)
	_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.80, 0.34))
	_title_lbl.text = "CRYPTS OF ASH & IRON"
	root_vb.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var narrow_f := load("res://assets/fonts/LiberationSansNarrow-Bold.ttf") as Font
	if narrow_f:
		_sub_lbl.add_theme_font_override("font", narrow_f)
	_sub_lbl.add_theme_font_size_override("font_size", 15)
	_sub_lbl.add_theme_color_override("font_color", Color(0.78, 0.74, 0.82))
	_sub_lbl.text = "Floor %d  ·  Dark-Fantasy FPS" % floor_depth
	root_vb.add_child(_sub_lbl)

	_tabs = TabContainer.new()
	_tabs.custom_minimum_size = Vector2(496, 330)
	root_vb.add_child(_tabs)

	# === TAB 1: CAMPAIGN ===
	var tab_play := MarginContainer.new()
	tab_play.name = "Campaign"
	tab_play.add_theme_constant_override("margin_top", 12)
	tab_play.add_theme_constant_override("margin_left", 8)
	tab_play.add_theme_constant_override("margin_right", 8)
	tab_play.add_theme_constant_override("margin_bottom", 8)
	_tabs.add_child(tab_play)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	tab_play.add_child(vbox)

	_btn_play = Button.new()
	_btn_play.text = "DESCEND INTO THE CRYPTS"
	_btn_play.custom_minimum_size = Vector2(0, 44)
	_btn_play.pressed.connect(_on_play_pressed)
	vbox.add_child(_btn_play)

	_btn_restart = Button.new()
	_btn_restart.text = "RESTART FLOOR"
	_btn_restart.custom_minimum_size = Vector2(0, 34)
	_btn_restart.pressed.connect(func():
		close_menu()
		emit_signal("restart_requested")
	)
	vbox.add_child(_btn_restart)

	_btn_editor = Button.new()
	_btn_editor.text = "3D LEVEL EDITOR"
	_btn_editor.custom_minimum_size = Vector2(0, 32)
	_btn_editor.add_theme_color_override("font_color", Color(1.0, 0.84, 0.36))
	_btn_editor.pressed.connect(func():
		close_menu()
		emit_signal("editor_requested")
	)
	vbox.add_child(_btn_editor)

	# Crucible Endless Arena row (Mode button + Mutator selector)
	var cr_row := HBoxContainer.new()
	cr_row.add_theme_constant_override("separation", 8)
	var btn_cruc := Button.new()
	btn_cruc.text = "CRUCIBLE ARENA (BEST: W%d)" % crucible_best_wave
	btn_cruc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_cruc.custom_minimum_size = Vector2(0, 34)
	btn_cruc.add_theme_color_override("font_color", Color(1.0, 0.48, 0.24))
	btn_cruc.pressed.connect(func():
		close_menu()
		emit_signal("crucible_requested")
	)
	cr_row.add_child(btn_cruc)
	var mut_btn := OptionButton.new()
	for mn in MUTATOR_NAMES:
		mut_btn.add_item(mn)
	mut_btn.selected = crucible_mutator
	mut_btn.item_selected.connect(func(idx: int):
		crucible_mutator = idx
	)
	cr_row.add_child(mut_btn)
	vbox.add_child(cr_row)

	vbox.add_child(HSeparator.new())

	var l_row := HBoxContainer.new()
	var l_lbl := Label.new()
	l_lbl.text = "Campaign Level:"
	l_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l_row.add_child(l_lbl)
	_lvl_btn = OptionButton.new()
	for lvl in range(MIN_LEVEL, MAX_LEVELS + 1):
		var meta := DungeonBuilder.get_level_meta(lvl)
		_lvl_btn.add_item("%s: %s" % [String(meta.code), String(meta.title)])
	_lvl_btn.selected = clampi(floor_depth - MIN_LEVEL, 0, MAX_LEVELS - MIN_LEVEL)
	_lvl_btn.item_selected.connect(func(idx: int):
		var chosen := MIN_LEVEL + idx
		if chosen != floor_depth:
			floor_depth = chosen
			emit_signal("level_selected", chosen)
	)
	l_row.add_child(_lvl_btn)
	vbox.add_child(l_row)

	_custom_row = HBoxContainer.new()
	var c_lbl := Label.new()
	c_lbl.text = "Custom Level:"
	c_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_custom_row.add_child(c_lbl)
	_custom_btn = OptionButton.new()
	_custom_btn.item_selected.connect(func(idx: int):
		if idx > 0:
			var fn := _custom_btn.get_item_text(idx)
			close_menu()
			emit_signal("custom_level_selected", fn)
	)
	_custom_row.add_child(_custom_btn)
	vbox.add_child(_custom_row)
	_refresh_custom_levels()

	var d_row := HBoxContainer.new()
	var d_lbl := Label.new()
	d_lbl.text = "Difficulty:"
	d_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d_row.add_child(d_lbl)
	_diff_btn = OptionButton.new()
	for dn in DIFF_NAMES:
		_diff_btn.add_item(dn)
	_diff_btn.selected = difficulty
	_diff_btn.item_selected.connect(func(idx: int):
		difficulty = idx
		save_settings()
		emit_signal("settings_changed")
	)
	d_row.add_child(_diff_btn)
	vbox.add_child(d_row)

	_btn_quit = Button.new()
	_btn_quit.text = "QUIT GAME"
	_btn_quit.custom_minimum_size = Vector2(0, 34)
	_btn_quit.pressed.connect(func(): get_tree().quit())
	vbox.add_child(_btn_quit)

	# === TAB 2: VIDEO & RAY TECH ===
	var tab_vid := MarginContainer.new()
	tab_vid.name = "Video"
	tab_vid.add_theme_constant_override("margin_top", 14)
	tab_vid.add_theme_constant_override("margin_left", 10)
	tab_vid.add_theme_constant_override("margin_right", 10)
	_tabs.add_child(tab_vid)

	var v_box := VBoxContainer.new()
	v_box.add_theme_constant_override("separation", 12)
	tab_vid.add_child(v_box)

	_fov_slider = _add_slider_row(v_box, "Field of View (FOV)", 60.0, 100.0, 1.0, fov_deg,
		func(v: float) -> String: return "%d°" % int(v),
		func(v: float) -> void:
			fov_deg = v
			save_settings()
			emit_signal("settings_changed")
	)

	_shake_slider = _add_slider_row(v_box, "Screen Shake Intensity", 0.0, 1.5, 0.1, shake_scale,
		func(v: float) -> String: return "%d%%" % int(roundf(v * 100.0)),
		func(v: float) -> void:
			shake_scale = v
			save_settings()
			emit_signal("settings_changed")
	)

	var gfx_row := HBoxContainer.new()
	gfx_row.add_theme_constant_override("separation", 16)
	_sdfgi_chk = CheckButton.new()
	_sdfgi_chk.text = "Ray GI (SDFGI)"
	_sdfgi_chk.button_pressed = sdfgi_enabled
	_sdfgi_chk.toggled.connect(func(on: bool):
		sdfgi_enabled = on
		save_settings()
		emit_signal("settings_changed")
	)
	gfx_row.add_child(_sdfgi_chk)

	_ssr_chk = CheckButton.new()
	_ssr_chk.text = "Reflections (SSR)"
	_ssr_chk.button_pressed = ssr_enabled
	_ssr_chk.toggled.connect(func(on: bool):
		ssr_enabled = on
		save_settings()
		emit_signal("settings_changed")
	)
	gfx_row.add_child(_ssr_chk)
	v_box.add_child(gfx_row)

	_bob_chk = CheckButton.new()
	_bob_chk.text = "Camera Viewbob / Stride Motion"
	_bob_chk.button_pressed = headbob_enabled
	_bob_chk.toggled.connect(func(on: bool):
		headbob_enabled = on
		save_settings()
		emit_signal("settings_changed")
	)
	v_box.add_child(_bob_chk)

	var sr_chk := CheckButton.new()
	sr_chk.text = "Speedrun Split Timer HUD (F4)"
	sr_chk.button_pressed = speedrun_timer_enabled
	sr_chk.toggled.connect(func(on: bool):
		speedrun_timer_enabled = on
		save_settings()
		emit_signal("settings_changed")
	)
	v_box.add_child(sr_chk)

	var disp_row := HBoxContainer.new()
	disp_row.add_theme_constant_override("separation", 10)
	var wm_lbl := Label.new()
	wm_lbl.text = "Window:"
	disp_row.add_child(wm_lbl)
	var wm_btn := OptionButton.new()
	_wm_btn = wm_btn
	for wm_name in ["Windowed", "Borderless", "Fullscreen"]:
		wm_btn.add_item(wm_name)
	wm_btn.selected = window_mode
	wm_btn.item_selected.connect(func(idx: int):
		window_mode = idx
		apply_video_settings(true)
		save_settings()
	)
	disp_row.add_child(wm_btn)

	var msaa_lbl := Label.new()
	msaa_lbl.text = "  MSAA:"
	disp_row.add_child(msaa_lbl)
	var msaa_btn := OptionButton.new()
	for mn in ["Off", "2x", "4x"]:
		msaa_btn.add_item(mn)
	msaa_btn.selected = msaa_mode
	msaa_btn.item_selected.connect(func(idx: int):
		msaa_mode = idx
		apply_video_settings()
		save_settings()
	)
	disp_row.add_child(msaa_btn)

	var vsync_chk := CheckButton.new()
	vsync_chk.text = "VSync"
	vsync_chk.button_pressed = vsync_enabled
	vsync_chk.toggled.connect(func(on: bool):
		vsync_enabled = on
		apply_video_settings()
		save_settings()
	)
	disp_row.add_child(vsync_chk)
	v_box.add_child(disp_row)

	# === TAB 3: AUDIO ===
	var tab_aud := MarginContainer.new()
	tab_aud.name = "Audio"
	tab_aud.add_theme_constant_override("margin_top", 14)
	tab_aud.add_theme_constant_override("margin_left", 10)
	tab_aud.add_theme_constant_override("margin_right", 10)
	_tabs.add_child(tab_aud)

	var a_box := VBoxContainer.new()
	a_box.add_theme_constant_override("separation", 10)
	tab_aud.add_child(a_box)

	var pct_fmt := func(v: float) -> String: return "%d%%" % int(roundf(v * 100.0))
	_vol_slider = _add_slider_row(a_box, "Master Volume", 0.0, 1.0, 0.05, master_vol, pct_fmt,
		func(v: float) -> void:
			master_vol = v
			apply_audio_volumes()
			save_settings()
			emit_signal("settings_changed")
	)
	_sfx_slider = _add_slider_row(a_box, "Combat & World SFX", 0.0, 1.0, 0.05, sfx_vol, pct_fmt,
		func(v: float) -> void:
			sfx_vol = v
			apply_audio_volumes()
			save_settings()
			emit_signal("settings_changed")
	)
	_mus_slider = _add_slider_row(a_box, "Adaptive Music Score", 0.0, 1.0, 0.05, music_vol, pct_fmt,
		func(v: float) -> void:
			music_vol = v
			apply_audio_volumes()
			save_settings()
			emit_signal("settings_changed")
	)
	_amb_slider = _add_slider_row(a_box, "Cavern / Facility Ambience", 0.0, 1.0, 0.05, ambient_vol, pct_fmt,
		func(v: float) -> void:
			ambient_vol = v
			apply_audio_volumes()
			save_settings()
			emit_signal("settings_changed")
	)

	# === TAB 4: CONTROLS ===
	var tab_ctl := MarginContainer.new()
	tab_ctl.name = "Controls"
	tab_ctl.add_theme_constant_override("margin_top", 14)
	tab_ctl.add_theme_constant_override("margin_left", 10)
	tab_ctl.add_theme_constant_override("margin_right", 10)
	_tabs.add_child(tab_ctl)

	var c_box := VBoxContainer.new()
	c_box.add_theme_constant_override("separation", 10)
	tab_ctl.add_child(c_box)

	_sens_slider = _add_slider_row(c_box, "Mouse Sensitivity", 0.0008, 0.0050, 0.0002, mouse_sens,
		func(v: float) -> String: return "%.1f" % (v * 1000.0),
		func(v: float) -> void:
			mouse_sens = v
			save_settings()
			emit_signal("settings_changed")
	)

	var inv_chk := CheckButton.new()
	inv_chk.text = "Invert Mouse Y-Axis"
	inv_chk.button_pressed = invert_y
	inv_chk.toggled.connect(func(on: bool):
		invert_y = on
		save_settings()
	)
	c_box.add_child(inv_chk)

	c_box.add_child(HSeparator.new())
	var kb_scroll := ScrollContainer.new()
	kb_scroll.custom_minimum_size = Vector2(0, 178)
	c_box.add_child(kb_scroll)
	var kb_vb := VBoxContainer.new()
	kb_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kb_vb.add_theme_constant_override("separation", 5)
	kb_scroll.add_child(kb_vb)
	_rebind_buttons.clear()
	for entry in REBIND_ACTIONS:
		var act := String(entry[0])
		var row := HBoxContainer.new()
		var albl := Label.new()
		albl.text = String(entry[1])
		albl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(albl)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(128, 26)
		btn.text = get_action_key_label(act)
		btn.pressed.connect(func():
			_rebinding_action = act
			btn.text = "Press key..."
		)
		row.add_child(btn)
		kb_vb.add_child(row)
		_rebind_buttons[act] = btn


func _refresh_custom_levels() -> void:
	if _custom_btn == null or _custom_row == null:
		return
	_custom_btn.clear()
	_custom_btn.add_item("-- Select --")
	var saved := LevelStorage.list_levels()
	for fn in saved:
		_custom_btn.add_item(fn)
	_custom_btn.selected = 0
	_custom_row.visible = not saved.is_empty()


func open_title() -> void:
	_is_title_mode = true
	is_menu_open = true
	_bg.visible = true
	_bg.color = Color(0.02, 0.02, 0.04, 0.36)
	if _tabs:
		_tabs.current_tab = 0
	_refresh_custom_levels()
	_btn_editor.text = "RETURN TO LEVEL EDITOR (F5)" if return_to_editor else "3D LEVEL EDITOR"
	var meta := DungeonBuilder.get_level_meta(floor_depth)
	_title_lbl.text = "CRYPTS OF ASH & IRON"
	if not custom_level_data.is_empty():
		_sub_lbl.text = "Custom Level  ·  %s" % String(custom_level_data.get("title", "Custom Level"))
		_btn_play.text = "PLAY CUSTOM LEVEL"
	elif DungeonBuilder.is_level_facility(floor_depth):
		_sub_lbl.text = "%s · %s  ·  Dark-Fantasy FPS" % [String(meta.episode), String(meta.title)]
		_btn_play.text = "DEPLOY TO %s" % String(meta.title).to_upper()
	else:
		_sub_lbl.text = "Level %d / %d  ·  %s" % [floor_depth, MAX_LEVELS, String(meta.title)]
		_btn_play.text = "DESCEND INTO LEVEL %d" % floor_depth
	_btn_restart.visible = false
	if _lvl_btn:
		_lvl_btn.selected = clampi(floor_depth - MIN_LEVEL, 0, MAX_LEVELS - MIN_LEVEL)
	get_tree().paused = true
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func open_pause() -> void:
	_is_title_mode = false
	is_menu_open = true
	_bg.visible = true
	_bg.color = Color(0.03, 0.02, 0.04, 0.72)
	if _tabs:
		_tabs.current_tab = 0
	_refresh_custom_levels()
	_btn_editor.text = "RETURN TO LEVEL EDITOR (F5)" if return_to_editor else "3D LEVEL EDITOR"
	var meta := DungeonBuilder.get_level_meta(floor_depth)
	_title_lbl.text = "PAUSED"
	if not custom_level_data.is_empty():
		_sub_lbl.text = "Custom: %s  ·  F5 returns to Editor" % String(custom_level_data.get("title", "Custom Level"))
	else:
		_sub_lbl.text = "%s: %s  ·  Ctrl+G toggles God Mode" % [String(meta.code), String(meta.title)]
	_btn_play.text = "RESUME"
	_btn_restart.visible = true
	if _lvl_btn:
		_lvl_btn.selected = clampi(floor_depth - MIN_LEVEL, 0, MAX_LEVELS - MIN_LEVEL)
	get_tree().paused = true
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func close_menu() -> void:
	is_menu_open = false
	_bg.visible = false
	get_tree().paused = false
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _on_play_pressed() -> void:
	has_started_once = true
	close_menu()
	if _is_title_mode:
		emit_signal("game_started")
	else:
		emit_signal("resume_requested")


static func get_difficulty_scale() -> float:
	var base: float = DIFF_MULT[clampi(difficulty, 0, DIFF_MULT.size() - 1)]
	return base * (1.0 + float(maxi(0, floor_depth - 1)) * 0.25)
