class_name MenuUI
extends CanvasLayer

signal game_started()
signal resume_requested()
signal restart_requested()
signal level_selected(level_num: int)
signal settings_changed()

const MAX_LEVELS := 5
# Persistent run & settings state across scene reloads (5-Level Campaign)
static var floor_depth: int = 1
static var has_started_once: bool = false
static var difficulty: int = 1 # 0=Acolyte, 1=Slayer, 2=Nightmare
static var mouse_sens: float = 0.0022
static var fov_deg: float = 74.0
static var master_vol: float = 0.85
static var unlocked_weapons: Dictionary = {0: true, 1: true}


static func reset_campaign_weapons() -> void:
	unlocked_weapons = {0: true, 1: true}

const DIFF_NAMES := ["Acolyte", "Slayer", "Nightmare"]
const DIFF_MULT := [0.85, 1.0, 1.20]
const DIFF_SPEED_MULT := [0.88, 1.0, 1.16]
const DIFF_CD_MULT := [1.22, 1.0, 0.78]
const DIFF_PROJ_MULT := [0.85, 1.0, 1.22]


static func get_speed_scale() -> float:
	return DIFF_SPEED_MULT[clampi(difficulty, 0, DIFF_SPEED_MULT.size() - 1)]


static func get_aggression_scale() -> float:
	return DIFF_CD_MULT[clampi(difficulty, 0, DIFF_CD_MULT.size() - 1)]


static func get_proj_speed_scale() -> float:
	return DIFF_PROJ_MULT[clampi(difficulty, 0, DIFF_PROJ_MULT.size() - 1)]


static func sync_weapons_for_level(lvl: int) -> void:
	# Ensure Level Select grants baseline weapons expected up through (lvl - 1)
	unlocked_weapons[0] = true
	unlocked_weapons[1] = true
	if lvl >= 2:
		unlocked_weapons[2] = true # Shotgun (from L1)
	if lvl >= 3:
		unlocked_weapons[3] = true # Crossbow (from L2)
	if lvl >= 4:
		unlocked_weapons[4] = true # Mortar (from L3)
	if lvl >= 5:
		unlocked_weapons[5] = true # Machine Gun (from L4)

var is_menu_open: bool = false
var _bg: ColorRect
var _panel: PanelContainer
var _title_lbl: Label
var _sub_lbl: Label
var _btn_play: Button
var _btn_restart: Button
var _btn_quit: Button
var _sens_slider: HSlider
var _fov_slider: HSlider
var _vol_slider: HSlider
var _diff_btn: OptionButton
var _lvl_btn: OptionButton
var _is_title_mode: bool = true


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	if not has_started_once and DisplayServer.get_name() != "headless":
		open_title()
	else:
		close_menu()


func _build_ui() -> void:
	_bg = ColorRect.new()
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.color = Color(0.03, 0.02, 0.04, 0.80)
	add_child(_bg)

	_panel = PanelContainer.new()
	_panel.position = Vector2(390, 76)
	_panel.size = Vector2(500, 560)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.07, 0.06, 0.09, 0.94)
	st.border_color = Color(0.72, 0.56, 0.30, 0.85)
	st.set_border_width_all(2)
	st.set_corner_radius_all(6)
	st.set_content_margin_all(24)
	_panel.add_theme_stylebox_override("panel", st)
	_bg.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	_panel.add_child(vbox)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 32)
	_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.80, 0.34))
	_title_lbl.text = "CRYPTS OF ASH & IRON"
	vbox.add_child(_title_lbl)

	_sub_lbl = Label.new()
	_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub_lbl.add_theme_font_size_override("font_size", 14)
	_sub_lbl.add_theme_color_override("font_color", Color(0.78, 0.74, 0.82))
	_sub_lbl.text = "Floor %d  ·  Dark-Fantasy FPS" % floor_depth
	vbox.add_child(_sub_lbl)

	_btn_play = Button.new()
	_btn_play.text = "DESCEND INTO THE CRYPTS"
	_btn_play.custom_minimum_size = Vector2(0, 42)
	_btn_play.pressed.connect(_on_play_pressed)
	vbox.add_child(_btn_play)

	_btn_restart = Button.new()
	_btn_restart.text = "RESTART FLOOR"
	_btn_restart.custom_minimum_size = Vector2(0, 36)
	_btn_restart.pressed.connect(func():
		close_menu()
		emit_signal("restart_requested")
	)
	vbox.add_child(_btn_restart)

	vbox.add_child(HSeparator.new())

	# Level Selector (1-5)
	var l_row := HBoxContainer.new()
	var l_lbl := Label.new()
	l_lbl.text = "Campaign Level:"
	l_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l_row.add_child(l_lbl)
	_lvl_btn = OptionButton.new()
	for i in DungeonBuilder.LEVEL_TITLES.size():
		_lvl_btn.add_item("L%d: %s" % [i + 1, DungeonBuilder.LEVEL_TITLES[i]])
	_lvl_btn.selected = clampi(floor_depth - 1, 0, MAX_LEVELS - 1)
	_lvl_btn.item_selected.connect(func(idx: int):
		var chosen := idx + 1
		if chosen != floor_depth:
			floor_depth = chosen
			emit_signal("level_selected", chosen)
	)
	l_row.add_child(_lvl_btn)
	vbox.add_child(l_row)

	# Difficulty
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
		emit_signal("settings_changed")
	)
	d_row.add_child(_diff_btn)
	vbox.add_child(d_row)

	# Mouse Sensitivity
	var s_lbl := Label.new()
	s_lbl.text = "Mouse Sensitivity"
	vbox.add_child(s_lbl)
	_sens_slider = HSlider.new()
	_sens_slider.min_value = 0.0008
	_sens_slider.max_value = 0.0050
	_sens_slider.step = 0.0002
	_sens_slider.value = mouse_sens
	_sens_slider.value_changed.connect(func(v: float):
		mouse_sens = v
		emit_signal("settings_changed")
	)
	vbox.add_child(_sens_slider)

	# Field of View
	var f_lbl := Label.new()
	f_lbl.text = "Field of View (FOV)"
	vbox.add_child(f_lbl)
	_fov_slider = HSlider.new()
	_fov_slider.min_value = 60.0
	_fov_slider.max_value = 100.0
	_fov_slider.step = 1.0
	_fov_slider.value = fov_deg
	_fov_slider.value_changed.connect(func(v: float):
		fov_deg = v
		emit_signal("settings_changed")
	)
	vbox.add_child(_fov_slider)

	# Master Volume
	var v_lbl := Label.new()
	v_lbl.text = "Master Volume"
	vbox.add_child(v_lbl)
	_vol_slider = HSlider.new()
	_vol_slider.min_value = 0.0
	_vol_slider.max_value = 1.0
	_vol_slider.step = 0.05
	_vol_slider.value = master_vol
	_vol_slider.value_changed.connect(func(v: float):
		master_vol = v
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, master_vol)))
		emit_signal("settings_changed")
	)
	vbox.add_child(_vol_slider)

	vbox.add_child(HSeparator.new())

	_btn_quit = Button.new()
	_btn_quit.text = "QUIT GAME"
	_btn_quit.custom_minimum_size = Vector2(0, 36)
	_btn_quit.pressed.connect(func(): get_tree().quit())
	vbox.add_child(_btn_quit)


func open_title() -> void:
	_is_title_mode = true
	is_menu_open = true
	_bg.visible = true
	_title_lbl.text = "CRYPTS OF ASH & IRON"
	_sub_lbl.text = "Level %d / %d  ·  5-Level Dark-Fantasy Campaign" % [floor_depth, MAX_LEVELS]
	_btn_play.text = "DESCEND INTO LEVEL %d" % floor_depth
	_btn_restart.visible = false
	if _lvl_btn:
		_lvl_btn.selected = clampi(floor_depth - 1, 0, MAX_LEVELS - 1)
	get_tree().paused = true
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func open_pause() -> void:
	_is_title_mode = false
	is_menu_open = true
	_bg.visible = true
	_title_lbl.text = "PAUSED"
	_sub_lbl.text = "Level %d / %d  ·  Ctrl+G toggles God Mode" % [floor_depth, MAX_LEVELS]
	_btn_play.text = "RESUME"
	_btn_restart.visible = true
	if _lvl_btn:
		_lvl_btn.selected = clampi(floor_depth - 1, 0, MAX_LEVELS - 1)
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
	return base * (1.0 + float(floor_depth - 1) * 0.25)
