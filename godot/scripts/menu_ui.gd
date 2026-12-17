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
signal save_slot_requested(slot_id: String)
signal load_slot_requested(slot_id: String)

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
static var toggle_sprint: bool = false
static var toggle_crouch: bool = false
static var gamepad_sens: float = 2.6
static var gamepad_deadzone: float = 0.16
static var crosshair_color_idx: int = 0
static var crosshair_scale: float = 1.0
static var subtitles_enabled: bool = true
static var mute_on_focus_loss: bool = true
static var speedrun_timer_enabled: bool = false

const CROSSHAIR_COLOR_NAMES := ["Warm Ivory", "Neon Green", "Cyan", "Crimson", "High-Vis Yellow", "Pure White"]
const CROSSHAIR_COLORS := [
	Color(0.96, 0.91, 0.78, 0.90),
	Color(0.24, 1.0, 0.42, 0.94),
	Color(0.26, 0.94, 1.0, 0.94),
	Color(1.0, 0.24, 0.24, 0.94),
	Color(1.0, 0.92, 0.18, 0.94),
	Color(1.0, 1.0, 1.0, 0.95),
]

const GAMEPAD_BUTTON_BINDS := [
	["jump", JOY_BUTTON_A],
	["crouch", JOY_BUTTON_B],
	["reload", JOY_BUTTON_X],
	["interact", JOY_BUTTON_Y],
	["sprint", JOY_BUTTON_LEFT_STICK],
	["dash", JOY_BUTTON_LEFT_SHOULDER],
	["lantern", JOY_BUTTON_DPAD_UP],
]
static var campaign_elapsed: float = 0.0
static var campaign_kills: int = 0
static var campaign_total_enemies: int = 0
static var campaign_secrets: int = 0
static var campaign_total_secrets: int = 0
static var campaign_urns: int = 0
static var campaign_total_urns: int = 0
static var campaign_levels_cleared: int = 0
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


static func get_crosshair_color() -> Color:
	return CROSSHAIR_COLORS[clampi(crosshair_color_idx, 0, CROSSHAIR_COLORS.size() - 1)]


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
	ensure_gamepad_bindings()


static func ensure_gamepad_bindings() -> void:
	for pair in GAMEPAD_BUTTON_BINDS:
		var act: String = String(pair[0])
		var btn: JoyButton = pair[1] as JoyButton
		if not InputMap.has_action(act):
			InputMap.add_action(act)
		var has_btn := false
		for ev in InputMap.action_get_events(act):
			if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == btn:
				has_btn = true
				break
		if not has_btn:
			var jev := InputEventJoypadButton.new()
			jev.button_index = btn
			InputMap.action_add_event(act, jev)


static func apply_keybinds() -> void:
	ensure_rebindable_actions()
	for act in custom_keybinds.keys():
		var kc: int = int(custom_keybinds[act])
		if kc <= 0 or not InputMap.has_action(String(act)):
			continue
		var act_s := String(act)
		for ev in InputMap.action_get_events(act_s):
			if ev is InputEventKey:
				InputMap.action_erase_event(act_s, ev)
		var ev := InputEventKey.new()
		ev.keycode = kc as Key
		ev.physical_keycode = kc as Key
		InputMap.action_add_event(act_s, ev)
	ensure_gamepad_bindings()


static func reset_default_keybinds() -> void:
	custom_keybinds.clear()
	for entry in REBIND_ACTIONS:
		var act := String(entry[0])
		var def_key := int(entry[2])
		if not InputMap.has_action(act):
			InputMap.add_action(act)
		for ev in InputMap.action_get_events(act):
			if ev is InputEventKey:
				InputMap.action_erase_event(act, ev)
		var kev := InputEventKey.new()
		kev.keycode = def_key as Key
		kev.physical_keycode = def_key as Key
		InputMap.action_add_event(act, kev)
	ensure_gamepad_bindings()
	save_settings()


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
	toggle_sprint = bool(cfg.get_value("controls", "toggle_sprint", toggle_sprint))
	toggle_crouch = bool(cfg.get_value("controls", "toggle_crouch", toggle_crouch))
	gamepad_sens = clampf(float(cfg.get_value("controls", "gamepad_sens", gamepad_sens)), 1.0, 5.5)
	gamepad_deadzone = clampf(float(cfg.get_value("controls", "gamepad_deadzone", gamepad_deadzone)), 0.05, 0.35)
	fov_deg = clampf(float(cfg.get_value("video", "fov_deg", fov_deg)), 60.0, 100.0)
	sdfgi_enabled = bool(cfg.get_value("video", "sdfgi_enabled", sdfgi_enabled))
	ssr_enabled = bool(cfg.get_value("video", "ssr_enabled", ssr_enabled))
	headbob_enabled = bool(cfg.get_value("video", "headbob_enabled", headbob_enabled))
	shake_scale = clampf(float(cfg.get_value("video", "shake_scale", shake_scale)), 0.0, 1.5)
	window_mode = clampi(int(cfg.get_value("video", "window_mode", window_mode)), 0, 2)
	vsync_enabled = bool(cfg.get_value("video", "vsync_enabled", vsync_enabled))
	msaa_mode = clampi(int(cfg.get_value("video", "msaa_mode", msaa_mode)), 0, 2)
	crosshair_color_idx = clampi(int(cfg.get_value("accessibility", "crosshair_color_idx", crosshair_color_idx)), 0, CROSSHAIR_COLORS.size() - 1)
	crosshair_scale = clampf(float(cfg.get_value("accessibility", "crosshair_scale", crosshair_scale)), 0.7, 1.8)
	subtitles_enabled = bool(cfg.get_value("accessibility", "subtitles_enabled", subtitles_enabled))
	speedrun_timer_enabled = bool(cfg.get_value("gameplay", "speedrun_timer", speedrun_timer_enabled))
	crucible_best_wave = maxi(0, int(cfg.get_value("gameplay", "crucible_best_wave", crucible_best_wave)))
	master_vol = clampf(float(cfg.get_value("audio", "master_vol", master_vol)), 0.0, 1.0)
	sfx_vol = clampf(float(cfg.get_value("audio", "sfx_vol", sfx_vol)), 0.0, 1.0)
	music_vol = clampf(float(cfg.get_value("audio", "music_vol", music_vol)), 0.0, 1.0)
	ambient_vol = clampf(float(cfg.get_value("audio", "ambient_vol", ambient_vol)), 0.0, 1.0)
	mute_on_focus_loss = bool(cfg.get_value("audio", "mute_on_focus_loss", mute_on_focus_loss))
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
	cfg.set_value("controls", "toggle_sprint", toggle_sprint)
	cfg.set_value("controls", "toggle_crouch", toggle_crouch)
	cfg.set_value("controls", "gamepad_sens", gamepad_sens)
	cfg.set_value("controls", "gamepad_deadzone", gamepad_deadzone)
	cfg.set_value("video", "fov_deg", fov_deg)
	cfg.set_value("video", "sdfgi_enabled", sdfgi_enabled)
	cfg.set_value("video", "ssr_enabled", ssr_enabled)
	cfg.set_value("video", "headbob_enabled", headbob_enabled)
	cfg.set_value("video", "shake_scale", shake_scale)
	cfg.set_value("video", "window_mode", window_mode)
	cfg.set_value("video", "vsync_enabled", vsync_enabled)
	cfg.set_value("video", "msaa_mode", msaa_mode)
	cfg.set_value("accessibility", "crosshair_color_idx", crosshair_color_idx)
	cfg.set_value("accessibility", "crosshair_scale", crosshair_scale)
	cfg.set_value("accessibility", "subtitles_enabled", subtitles_enabled)
	cfg.set_value("gameplay", "speedrun_timer", speedrun_timer_enabled)
	cfg.set_value("gameplay", "crucible_best_wave", crucible_best_wave)
	cfg.set_value("audio", "master_vol", master_vol)
	cfg.set_value("audio", "sfx_vol", sfx_vol)
	cfg.set_value("audio", "music_vol", music_vol)
	cfg.set_value("audio", "ambient_vol", ambient_vol)
	cfg.set_value("audio", "mute_on_focus_loss", mute_on_focus_loss)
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


static func record_level_completion(kills: int, total_enemies: int, secret_found: bool, urns: int, total_urns: int) -> void:
	campaign_kills += kills
	campaign_total_enemies += total_enemies
	campaign_secrets += (1 if secret_found else 0)
	campaign_total_secrets += 1
	campaign_urns += urns
	campaign_total_urns += total_urns
	campaign_levels_cleared += 1


static func reset_campaign_stats() -> void:
	campaign_elapsed = 0.0
	campaign_kills = 0
	campaign_total_enemies = 0
	campaign_secrets = 0
	campaign_total_secrets = 0
	campaign_urns = 0
	campaign_total_urns = 0
	campaign_levels_cleared = 0


static func reset_campaign_weapons() -> void:
	unlocked_weapons = {0: true}
	reset_campaign_stats()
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
	reset_campaign_stats()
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
var _bg: Control
var _art_backdrop: TextureRect
var _scrim: ColorRect
var _art_fx: ColorRect
var _panel: PanelContainer
var _nav_btns: Array[Button] = []
var _tab_pages: Array[Control] = []
var _active_tab: int = 0
var _art_drift_t: float = 0.0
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
var _save_slot_rows: Dictionary = {}
var _records_summary_lbl: Label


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


func _process(delta: float) -> void:
	if not is_menu_open or not _is_title_mode or _art_backdrop == null or not _art_backdrop.visible:
		return
	_art_drift_t += delta
	var vp_sz := get_viewport().get_visible_rect().size
	_art_backdrop.pivot_offset = vp_sz * 0.5
	var z := 1.035 + sin(_art_drift_t * 0.22) * 0.025
	_art_backdrop.scale = Vector2(z, z)


func _make_grabber_tex(col: Color, sz: int = 16) -> ImageTexture:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var half := float(sz - 1) * 0.5
	for y in sz:
		for x in sz:
			var dx := absf(float(x) - half)
			var dy := absf(float(y) - half)
			var manh := dx + dy
			if manh <= half:
				var edge := manh >= half - 1.6
				var c := Color(0.20, 0.12, 0.05, 1.0) if edge else col
				if not edge and (float(y) < half):
					c = c.lightened(0.18)
				img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _make_chiseled_box(bg_col: Color, border_col: Color, bw: int = 2, bot_extra: int = 2, pad_h: int = 12, pad_v: int = 7) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.border_width_left = bw
	sb.border_width_right = bw
	sb.border_width_top = bw
	sb.border_width_bottom = bw + bot_extra
	sb.set_corner_radius_all(3)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 4
	sb.shadow_offset = Vector2(0, 2)
	return sb


func _build_artistic_theme() -> Theme:
	var th := Theme.new()
	var narrow_f := load("res://assets/fonts/LiberationSansNarrow-Bold.ttf") as Font
	if narrow_f:
		th.default_font = narrow_f
	th.default_font_size = 15

	# Labels
	th.set_color("font_color", "Label", Color(0.92, 0.87, 0.78))
	th.set_color("font_shadow_color", "Label", Color(0.0, 0.0, 0.0, 0.85))
	th.set_constant("shadow_offset_x", "Label", 1)
	th.set_constant("shadow_offset_y", "Label", 1)

	# Carved iron & brass Buttons
	var btn_n := _make_chiseled_box(Color(0.085, 0.072, 0.095, 0.94), Color(0.56, 0.42, 0.22, 0.90), 1, 2, 12, 7)
	var btn_h := _make_chiseled_box(Color(0.16, 0.115, 0.11, 0.98), Color(0.96, 0.74, 0.30, 1.0), 2, 2, 12, 7)
	var btn_p := _make_chiseled_box(Color(0.22, 0.12, 0.08, 0.98), Color(1.0, 0.84, 0.36, 1.0), 2, 1, 12, 7)
	for cls in ["Button", "OptionButton"]:
		th.set_stylebox("normal", cls, btn_n)
		th.set_stylebox("hover", cls, btn_h)
		th.set_stylebox("pressed", cls, btn_p)
		th.set_stylebox("focus", cls, btn_h)
		th.set_color("font_color", cls, Color(0.94, 0.88, 0.76))
		th.set_color("font_hover_color", cls, Color(1.0, 0.90, 0.50))
		th.set_color("font_pressed_color", cls, Color(1.0, 0.82, 0.36))

	# Dropdown PopupMenu
	var pop_bg := _make_chiseled_box(Color(0.055, 0.048, 0.070, 0.97), Color(0.76, 0.56, 0.26, 0.95), 2, 1, 6, 6)
	var pop_hv := _make_chiseled_box(Color(0.22, 0.14, 0.09, 0.95), Color(0.95, 0.72, 0.28, 0.95), 1, 0, 6, 4)
	th.set_stylebox("panel", "PopupMenu", pop_bg)
	th.set_stylebox("hover", "PopupMenu", pop_hv)
	th.set_color("font_color", "PopupMenu", Color(0.92, 0.86, 0.76))
	th.set_color("font_hover_color", "PopupMenu", Color(1.0, 0.88, 0.44))

	# CheckButton
	th.set_color("font_color", "CheckButton", Color(0.92, 0.87, 0.78))
	th.set_color("font_hover_color", "CheckButton", Color(1.0, 0.88, 0.46))
	th.set_color("font_pressed_color", "CheckButton", Color(1.0, 0.84, 0.36))

	# HSlider: forged iron track + molten gold fill + diamond grabber
	var sl_bg := StyleBoxFlat.new()
	sl_bg.bg_color = Color(0.06, 0.05, 0.08, 0.95)
	sl_bg.border_color = Color(0.46, 0.36, 0.20, 0.85)
	sl_bg.set_border_width_all(1)
	sl_bg.set_corner_radius_all(2)
	sl_bg.content_margin_top = 4
	sl_bg.content_margin_bottom = 4
	var sl_fill := StyleBoxFlat.new()
	sl_fill.bg_color = Color(0.88, 0.56, 0.16, 0.95)
	sl_fill.set_corner_radius_all(2)
	var sl_fill_h := StyleBoxFlat.new()
	sl_fill_h.bg_color = Color(1.0, 0.76, 0.26, 1.0)
	sl_fill_h.set_corner_radius_all(2)
	th.set_stylebox("slider", "HSlider", sl_bg)
	th.set_stylebox("grabber_area", "HSlider", sl_fill)
	th.set_stylebox("grabber_area_highlight", "HSlider", sl_fill_h)
	th.set_icon("grabber", "HSlider", _make_grabber_tex(Color(0.94, 0.74, 0.30), 16))
	th.set_icon("grabber_highlight", "HSlider", _make_grabber_tex(Color(1.0, 0.90, 0.48), 18))

	# Separator
	var sep := StyleBoxFlat.new()
	sep.bg_color = Color(0.68, 0.50, 0.24, 0.45)
	sep.content_margin_top = 1
	sep.content_margin_bottom = 1
	th.set_stylebox("separator", "HSeparator", sep)

	return th


func _select_tab(idx: int) -> void:
	_active_tab = clampi(idx, 0, maxi(0, _tab_pages.size() - 1))
	for i in _tab_pages.size():
		_tab_pages[i].visible = (i == _active_tab)
	for i in _nav_btns.size():
		var b := _nav_btns[i]
		if i == _active_tab:
			var act_sb := _make_chiseled_box(Color(0.20, 0.12, 0.08, 0.96), Color(1.0, 0.78, 0.30, 1.0), 1, 3, 10, 6)
			b.add_theme_stylebox_override("normal", act_sb)
			b.add_theme_color_override("font_color", Color(1.0, 0.88, 0.44))
		else:
			var idle_sb := _make_chiseled_box(Color(0.06, 0.055, 0.08, 0.82), Color(0.42, 0.33, 0.20, 0.75), 1, 1, 10, 6)
			b.add_theme_stylebox_override("normal", idle_sb)
			b.add_theme_color_override("font_color", Color(0.76, 0.72, 0.66))


func _update_title_artwork() -> void:
	if _art_backdrop == null:
		return
	var art_path := LevelTransitionUI.ART_OUTPOST
	if floor_depth == 1:
		art_path = LevelTransitionUI.ART_DESCENT
	elif floor_depth >= 5:
		art_path = LevelTransitionUI.ART_VICTORY
	elif floor_depth >= 2:
		art_path = LevelTransitionUI.ART_CRYPTS
	if ResourceLoader.exists(art_path):
		var tex := load(art_path) as Texture2D
		if tex:
			_art_backdrop.texture = tex


func _build_ui() -> void:
	_bg = Control.new()
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.theme = _build_artistic_theme()
	add_child(_bg)

	# Fullscreen painted artwork backdrop for Title Screen
	_art_backdrop = TextureRect.new()
	_art_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.add_child(_art_backdrop)
	_update_title_artwork()

	# Smoked atmospheric scrim
	_scrim = ColorRect.new()
	_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scrim.color = Color(0.02, 0.015, 0.03, 0.42)
	_bg.add_child(_scrim)

	# Painterly vignette + subtle old-school CRT scanlines + left editorial gradient
	_art_fx = ColorRect.new()
	_art_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fx_sh := Shader.new()
	fx_sh.code = """
shader_type canvas_item;
void fragment() {
	float left_grad = smoothstep(0.72, 0.08, UV.x) * 0.62;
	vec2 d = UV - vec2(0.5);
	float vig = clamp(dot(d, d) * 1.45, 0.0, 0.65);
	float scan = (sin(FRAGCOORD.y * 3.14159 * 0.65) > 0.0) ? 0.045 : 0.0;
	COLOR = vec4(0.015, 0.01, 0.02, clamp(left_grad + vig * 0.48 + scan, 0.0, 0.88));
}
"""
	var fx_mat := ShaderMaterial.new()
	fx_mat.shader = fx_sh
	_art_fx.material = fx_mat
	_bg.add_child(_art_fx)

	# Left-anchored editorial layout so the painted world artwork shines on the right
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 52)
	margin.add_theme_constant_override("margin_right", 52)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 36)
	_bg.add_child(margin)

	var hsplit := HBoxContainer.new()
	margin.add_child(hsplit)

	var left_align := VBoxContainer.new()
	left_align.alignment = BoxContainer.ALIGNMENT_CENTER
	hsplit.add_child(left_align)

	# Outer brass-trimmed gothic plaque
	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(548, 0)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.042, 0.036, 0.056, 0.86)
	st.border_color = Color(0.78, 0.58, 0.26, 0.92)
	st.border_width_left = 3
	st.border_width_right = 2
	st.border_width_top = 2
	st.border_width_bottom = 4
	st.set_corner_radius_all(4)
	st.content_margin_left = 26
	st.content_margin_right = 26
	st.content_margin_top = 22
	st.content_margin_bottom = 22
	st.shadow_color = Color(0.0, 0.0, 0.0, 0.72)
	st.shadow_size = 18
	st.shadow_offset = Vector2(4, 6)
	_panel.add_theme_stylebox_override("panel", st)
	left_align.add_child(_panel)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 10)
	_panel.add_child(root_vb)

	var crest_orn := Label.new()
	crest_orn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crest_orn.text = "━━━━━━━━━━  ◆  ━━━━━━━━━━"
	crest_orn.add_theme_font_size_override("font_size", 12)
	crest_orn.add_theme_color_override("font_color", Color(0.84, 0.62, 0.26, 0.85))
	root_vb.add_child(crest_orn)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var serif_f := load("res://assets/fonts/LiberationSerif-Bold.ttf") as Font
	if serif_f:
		_title_lbl.add_theme_font_override("font", serif_f)
	_title_lbl.add_theme_font_size_override("font_size", 36)
	_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.32))
	_title_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	_title_lbl.add_theme_constant_override("shadow_offset_x", 3)
	_title_lbl.add_theme_constant_override("shadow_offset_y", 3)
	_title_lbl.text = "CRYPTS OF ASH & IRON"
	root_vb.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var narrow_f := load("res://assets/fonts/LiberationSansNarrow-Bold.ttf") as Font
	if narrow_f:
		_sub_lbl.add_theme_font_override("font", narrow_f)
	_sub_lbl.add_theme_font_size_override("font_size", 15)
	_sub_lbl.add_theme_color_override("font_color", Color(0.92, 0.64, 0.34))
	_sub_lbl.text = "Floor %d  ·  Dark-Fantasy FPS" % floor_depth
	root_vb.add_child(_sub_lbl)

	# Carved-iron navigation bar (replaces desktop TabContainer)
	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 6)
	root_vb.add_child(nav_row)
	_nav_btns.clear()
	_tab_pages.clear()
	var nav_names := ["CAMPAIGN", "SAVES", "VIDEO", "AUDIO", "CONTROLS"]
	for ni in nav_names.size():
		var nb := Button.new()
		nb.text = nav_names[ni]
		nb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nb.custom_minimum_size = Vector2(0, 32)
		var captured_i := ni
		nb.pressed.connect(func(): _select_tab(captured_i))
		nav_row.add_child(nb)
		_nav_btns.append(nb)

	var page_holder := PanelContainer.new()
	page_holder.custom_minimum_size = Vector2(496, 372)
	var ph_sb := StyleBoxFlat.new()
	ph_sb.bg_color = Color(0.025, 0.022, 0.036, 0.62)
	ph_sb.border_color = Color(0.52, 0.38, 0.20, 0.55)
	ph_sb.set_border_width_all(1)
	ph_sb.set_corner_radius_all(3)
	ph_sb.set_content_margin_all(12)
	page_holder.add_theme_stylebox_override("panel", ph_sb)
	root_vb.add_child(page_holder)

	# === TAB 1: CAMPAIGN ===
	var tab_play := MarginContainer.new()
	tab_play.name = "Campaign"
	page_holder.add_child(tab_play)
	_tab_pages.append(tab_play)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 9)
	tab_play.add_child(vbox)

	_btn_play = Button.new()
	_btn_play.text = "DESCEND INTO THE CRYPTS"
	_btn_play.custom_minimum_size = Vector2(0, 48)
	if serif_f:
		_btn_play.add_theme_font_override("font", serif_f)
	_btn_play.add_theme_font_size_override("font_size", 19)
	_btn_play.add_theme_color_override("font_color", Color(1.0, 0.90, 0.52))
	_btn_play.add_theme_stylebox_override("normal", _make_chiseled_box(Color(0.26, 0.08, 0.06, 0.96), Color(0.96, 0.72, 0.28, 1.0), 2, 3, 14, 8))
	_btn_play.add_theme_stylebox_override("hover", _make_chiseled_box(Color(0.38, 0.12, 0.07, 1.0), Color(1.0, 0.88, 0.42, 1.0), 2, 3, 14, 8))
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

	# === TAB 2: SAVES & RECORDS ===
	var tab_sav := MarginContainer.new()
	tab_sav.name = "Saves"
	page_holder.add_child(tab_sav)
	_tab_pages.append(tab_sav)

	var s_box := VBoxContainer.new()
	s_box.add_theme_constant_override("separation", 8)
	tab_sav.add_child(s_box)

	var s_hint := Label.new()
	s_hint.text = "F6: Quick Save (Slot 1)  ·  F9: Quick Load Latest  ·  Auto-Save on Level Clear"
	s_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s_hint.add_theme_font_size_override("font_size", 12)
	s_hint.add_theme_color_override("font_color", Color(0.86, 0.72, 0.44))
	s_box.add_child(s_hint)

	_save_slot_rows.clear()
	var slot_labels := {
		"autosave": "AUTOSAVE",
		"slot_1": "SLOT 1",
		"slot_2": "SLOT 2",
		"slot_3": "SLOT 3",
	}
	for sid in SaveManager.SLOT_IDS:
		var card := PanelContainer.new()
		var csb := _make_chiseled_box(Color(0.06, 0.052, 0.075, 0.90), Color(0.46, 0.35, 0.20, 0.78), 1, 1, 10, 6)
		card.add_theme_stylebox_override("panel", csb)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var info_vb := VBoxContainer.new()
		info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_vb.add_theme_constant_override("separation", 2)
		var title_l := Label.new()
		title_l.text = String(slot_labels[sid])
		title_l.add_theme_font_size_override("font_size", 14)
		title_l.add_theme_color_override("font_color", Color(1.0, 0.84, 0.40) if sid == "autosave" else Color(0.94, 0.88, 0.76))
		info_vb.add_child(title_l)
		var meta_l := Label.new()
		meta_l.text = "— Empty Slot —"
		meta_l.add_theme_font_size_override("font_size", 12)
		meta_l.add_theme_color_override("font_color", Color(0.72, 0.68, 0.62))
		info_vb.add_child(meta_l)
		row.add_child(info_vb)

		var btn_save: Button = null
		if sid != "autosave":
			btn_save = Button.new()
			btn_save.text = "SAVE"
			btn_save.custom_minimum_size = Vector2(56, 28)
			var cap_save_id: String = sid
			btn_save.pressed.connect(func():
				emit_signal("save_slot_requested", cap_save_id)
			)
			row.add_child(btn_save)

		var btn_load := Button.new()
		btn_load.text = "LOAD"
		btn_load.custom_minimum_size = Vector2(58, 28)
		var cap_load_id: String = sid
		btn_load.pressed.connect(func():
			close_menu()
			emit_signal("load_slot_requested", cap_load_id)
		)
		row.add_child(btn_load)

		var btn_del := Button.new()
		btn_del.text = "DEL"
		btn_del.custom_minimum_size = Vector2(46, 28)
		btn_del.add_theme_color_override("font_color", Color(1.0, 0.56, 0.46))
		var cap_del_id: String = sid
		btn_del.pressed.connect(func():
			SaveManager.delete_slot(cap_del_id)
			refresh_save_slots()
		)
		row.add_child(btn_del)

		s_box.add_child(card)
		_save_slot_rows[sid] = {
			"meta": meta_l,
			"save": btn_save,
			"load": btn_load,
			"del": btn_del,
		}

	s_box.add_child(HSeparator.new())
	_records_summary_lbl = Label.new()
	_records_summary_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_records_summary_lbl.add_theme_font_size_override("font_size", 13)
	_records_summary_lbl.add_theme_color_override("font_color", Color(0.92, 0.78, 0.46))
	s_box.add_child(_records_summary_lbl)
	refresh_save_slots()

	# === TAB 3: VIDEO & ACCESSIBILITY ===
	var tab_vid := MarginContainer.new()
	tab_vid.name = "Video"
	page_holder.add_child(tab_vid)
	_tab_pages.append(tab_vid)

	var v_scroll := ScrollContainer.new()
	v_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_vid.add_child(v_scroll)

	var v_box := VBoxContainer.new()
	v_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v_box.add_theme_constant_override("separation", 9)
	v_scroll.add_child(v_box)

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

	v_box.add_child(HSeparator.new())
	var acc_hdr := Label.new()
	acc_hdr.text = "ACCESSIBILITY & RETICLE"
	acc_hdr.add_theme_font_size_override("font_size", 13)
	acc_hdr.add_theme_color_override("font_color", Color(0.95, 0.78, 0.38))
	v_box.add_child(acc_hdr)

	var ch_row := HBoxContainer.new()
	ch_row.add_theme_constant_override("separation", 10)
	var ch_lbl := Label.new()
	ch_lbl.text = "Crosshair Color:"
	ch_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch_row.add_child(ch_lbl)
	var ch_btn := OptionButton.new()
	for cn in CROSSHAIR_COLOR_NAMES:
		ch_btn.add_item(cn)
	ch_btn.selected = crosshair_color_idx
	ch_btn.item_selected.connect(func(idx: int):
		crosshair_color_idx = idx
		save_settings()
	)
	ch_row.add_child(ch_btn)
	v_box.add_child(ch_row)

	_add_slider_row(v_box, "Crosshair Size", 0.7, 1.8, 0.1, crosshair_scale,
		func(v: float) -> String: return "%d%%" % int(roundf(v * 100.0)),
		func(v: float) -> void:
			crosshair_scale = v
			save_settings()
	)

	var sub_chk := CheckButton.new()
	sub_chk.text = "Subtitles & Boss / Audio Cue Captions"
	sub_chk.button_pressed = subtitles_enabled
	sub_chk.toggled.connect(func(on: bool):
		subtitles_enabled = on
		save_settings()
	)
	v_box.add_child(sub_chk)

	# === TAB 4: AUDIO ===
	var tab_aud := MarginContainer.new()
	tab_aud.name = "Audio"
	page_holder.add_child(tab_aud)
	_tab_pages.append(tab_aud)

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

	a_box.add_child(HSeparator.new())
	var mof_chk := CheckButton.new()
	mof_chk.text = "Mute Audio When Window Loses Focus"
	mof_chk.button_pressed = mute_on_focus_loss
	mof_chk.toggled.connect(func(on: bool):
		mute_on_focus_loss = on
		save_settings()
	)
	a_box.add_child(mof_chk)

	# === TAB 5: CONTROLS & GAMEPAD ===
	var tab_ctl := MarginContainer.new()
	tab_ctl.name = "Controls"
	page_holder.add_child(tab_ctl)
	_tab_pages.append(tab_ctl)

	var c_scroll := ScrollContainer.new()
	c_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_ctl.add_child(c_scroll)

	var c_box := VBoxContainer.new()
	c_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c_box.add_theme_constant_override("separation", 8)
	c_scroll.add_child(c_box)

	_sens_slider = _add_slider_row(c_box, "Mouse Sensitivity", 0.0008, 0.0050, 0.0002, mouse_sens,
		func(v: float) -> String: return "%.1f" % (v * 1000.0),
		func(v: float) -> void:
			mouse_sens = v
			save_settings()
			emit_signal("settings_changed")
	)

	var tog_row := HBoxContainer.new()
	tog_row.add_theme_constant_override("separation", 10)
	var inv_chk := CheckButton.new()
	inv_chk.text = "Invert Y"
	inv_chk.button_pressed = invert_y
	inv_chk.toggled.connect(func(on: bool):
		invert_y = on
		save_settings()
	)
	tog_row.add_child(inv_chk)

	var ts_chk := CheckButton.new()
	ts_chk.text = "Toggle Sprint"
	ts_chk.button_pressed = toggle_sprint
	ts_chk.toggled.connect(func(on: bool):
		toggle_sprint = on
		save_settings()
	)
	tog_row.add_child(ts_chk)

	var tc_chk := CheckButton.new()
	tc_chk.text = "Toggle Crouch"
	tc_chk.button_pressed = toggle_crouch
	tc_chk.toggled.connect(func(on: bool):
		toggle_crouch = on
		save_settings()
	)
	tog_row.add_child(tc_chk)
	c_box.add_child(tog_row)

	_add_slider_row(c_box, "Gamepad Look Sensitivity", 1.0, 5.5, 0.1, gamepad_sens,
		func(v: float) -> String: return "%.1f" % v,
		func(v: float) -> void:
			gamepad_sens = v
			save_settings()
	)
	_add_slider_row(c_box, "Gamepad Stick Deadzone", 0.05, 0.35, 0.01, gamepad_deadzone,
		func(v: float) -> String: return "%d%%" % int(roundf(v * 100.0)),
		func(v: float) -> void:
			gamepad_deadzone = v
			save_settings()
	)

	var gp_hint := Label.new()
	gp_hint.text = "Gamepad: LS Move · RS Look · RT Fire · LT ADS/Alt · A Jump · B Crouch · X Reload · Y Interact · LB Dash · RB/D-Pad Weapon · Start Pause"
	gp_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gp_hint.add_theme_font_size_override("font_size", 11)
	gp_hint.add_theme_color_override("font_color", Color(0.76, 0.72, 0.64))
	c_box.add_child(gp_hint)

	c_box.add_child(HSeparator.new())
	var kb_hdr_row := HBoxContainer.new()
	var kb_hdr := Label.new()
	kb_hdr.text = "KEYBOARD BINDINGS"
	kb_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kb_hdr.add_theme_font_size_override("font_size", 13)
	kb_hdr.add_theme_color_override("font_color", Color(0.95, 0.78, 0.38))
	kb_hdr_row.add_child(kb_hdr)
	var btn_reset_kb := Button.new()
	btn_reset_kb.text = "Reset Defaults"
	btn_reset_kb.custom_minimum_size = Vector2(118, 24)
	btn_reset_kb.pressed.connect(func():
		reset_default_keybinds()
		for act_k in _rebind_buttons.keys():
			(_rebind_buttons[act_k] as Button).text = get_action_key_label(String(act_k))
	)
	kb_hdr_row.add_child(btn_reset_kb)
	c_box.add_child(kb_hdr_row)

	var kb_vb := VBoxContainer.new()
	kb_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kb_vb.add_theme_constant_override("separation", 5)
	c_box.add_child(kb_vb)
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

	_select_tab(0)


func refresh_save_slots() -> void:
	var can_save := (not _is_title_mode) and (not crucible_mode) and custom_level_data.is_empty()
	for sid in SaveManager.SLOT_IDS:
		if not _save_slot_rows.has(sid):
			continue
		var entry: Dictionary = _save_slot_rows[sid]
		var sum := SaveManager.get_slot_summary(sid)
		var meta_l: Label = entry.meta
		var btn_save: Button = entry.save
		var btn_load: Button = entry.load
		var btn_del: Button = entry.del
		if bool(sum.get("exists", false)):
			meta_l.text = "%s: %s  ·  %s  ·  HP %d / AR %d  ·  %s" % [
				String(sum.level_code), String(sum.level_title), String(sum.difficulty),
				int(sum.health), int(sum.armor), String(sum.timestamp)
			]
			meta_l.add_theme_color_override("font_color", Color(0.86, 0.84, 0.78))
			btn_load.disabled = false
			btn_del.disabled = false
		else:
			meta_l.text = "— Empty Slot —"
			meta_l.add_theme_color_override("font_color", Color(0.58, 0.54, 0.50))
			btn_load.disabled = true
			btn_del.disabled = true
		if btn_save:
			btn_save.disabled = not can_save

	var recs := SaveManager.load_records()
	var cleared := 0
	var s_ranks := 0
	for lvl in range(MIN_LEVEL, MAX_LEVELS + 1):
		var r: Dictionary = recs.get(str(lvl), {}) if (recs.get(str(lvl)) is Dictionary) else {}
		if not r.is_empty():
			cleared += 1
			if String(r.get("best_rank", "")) == "S":
				s_ranks += 1
	if _records_summary_lbl:
		_records_summary_lbl.text = "Campaign Records: %d / 10 Levels Cleared  ·  S-Ranks: %d" % [cleared, s_ranks]
	_refresh_level_records()


func _refresh_level_records() -> void:
	if _lvl_btn == null:
		return
	var recs := SaveManager.load_records()
	for idx in range(0, MAX_LEVELS - MIN_LEVEL + 1):
		var lvl := MIN_LEVEL + idx
		var meta := DungeonBuilder.get_level_meta(lvl)
		var base_txt := "%s: %s" % [String(meta.code), String(meta.title)]
		var r: Dictionary = recs.get(str(lvl), {}) if (recs.get(str(lvl)) is Dictionary) else {}
		if not r.is_empty():
			var rk := String(r.get("best_rank", ""))
			var bt := SaveManager.format_time(float(r.get("best_time", 0.0)))
			_lvl_btn.set_item_text(idx, "%s  [%s · %s]" % [base_txt, rk, bt])
		else:
			_lvl_btn.set_item_text(idx, base_txt)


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
	if _art_backdrop:
		_update_title_artwork()
		_art_backdrop.visible = true
	if _scrim:
		_scrim.color = Color(0.02, 0.015, 0.03, 0.24)
	_select_tab(0)
	_refresh_custom_levels()
	refresh_save_slots()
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
	if _art_backdrop:
		_art_backdrop.visible = false
	if _scrim:
		_scrim.color = Color(0.03, 0.02, 0.04, 0.74)
	_select_tab(0)
	_refresh_custom_levels()
	refresh_save_slots()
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
