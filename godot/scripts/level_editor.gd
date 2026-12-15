class_name LevelEditor
extends Node3D

signal test_play_requested(map_data: Dictionary, map_name: String)
signal exit_to_menu_requested()

const FLOOR_MIN_H := -16.0
const FLOOR_MAX_H := 24.0
const CEIL_MIN_H := 2.6
const CEIL_MAX_H := 32.0
const HEIGHT_STEP := 0.8

const MAT_CHOICES := [
	{"id": DungeonBuilder.MatId.STONE_BRICK, "name": "Stone Brick"},
	{"id": DungeonBuilder.MatId.FLAGSTONE, "name": "Flagstone"},
	{"id": DungeonBuilder.MatId.MOSS_STONE, "name": "Moss Stone"},
	{"id": DungeonBuilder.MatId.OBSIDIAN_RUNE, "name": "Obsidian Rune"},
	{"id": DungeonBuilder.MatId.DARK_SLATE, "name": "Dark Slate"},
	{"id": DungeonBuilder.MatId.CONCRETE_WALL, "name": "Concrete Wall"},
	{"id": DungeonBuilder.MatId.FACILITY_FLOOR, "name": "Facility Floor"},
	{"id": DungeonBuilder.MatId.STEEL_PANEL, "name": "Steel Panel"},
	{"id": DungeonBuilder.MatId.HAZARD_FLOOR, "name": "Hazard Floor"},
]

const BOSS_PRESETS := [
	{"id": "pit_fiend", "arch": EnemyBase.Archetype.PIT_FIEND, "name": "Pit Fiend, Lord of Ash", "hp_mult": 1.0},
	{"id": "warden", "arch": EnemyBase.Archetype.STONE_BRUTE, "name": "Catacomb Warden", "hp_mult": 1.45},
	{"id": "ignis", "arch": EnemyBase.Archetype.PIT_FIEND, "name": "Ignis, Forge Fiend", "hp_mult": 1.15},
	{"id": "archon", "arch": EnemyBase.Archetype.ASHEN_ACOLYTE, "name": "The Bone Archon", "hp_mult": 2.1},
	{"id": "malakor", "arch": EnemyBase.Archetype.ASHEN_OVERLORD, "name": "Malakor, the Ashen Overlord", "hp_mult": 1.25},
]

var map_data: Dictionary = {}
var current_filename: String = ""
var _undo_stack: Array = []

var _world_env: WorldEnvironment
var _sun_light: DirectionalLight3D
var _dungeon: DungeonBuilder
var _markers_root: Node3D
var _cursor_node: Node3D
var _cursor_box: MeshInstance3D
var _cursor_arrow: MeshInstance3D
var _cam: Camera3D

var _yaw: float = 0.0
var _pitch: float = -0.62
var _rmb_held: bool = false
var _lmb_painting: bool = false
var _rect_dragging: bool = false
var _rect_start := Vector2i(-1, -1)
var _last_paint_cell := Vector2i(-1, -1)
var _hover_cell := Vector2i(-1, -1)

# Active brush / tool state
var _tool_kind: String = "cell" # "cell", "entity", "erase"
var _tool_id: String = "floor"
var _brush_mode: String = "1x1" # "1x1", "3x3", "rect", "room"
var _sector_id: int = 0
var _door_requires_power: bool = false
var _tool_rot: int = 0 # 0=N, 1=E, 2=S, 3=W
var _floor_h: float = 0.0
var _ceil_h: float = 4.2
var _wall_mat: int = DungeonBuilder.MatId.STONE_BRICK
var _floor_mat: int = DungeonBuilder.MatId.FLAGSTONE

# UI references
var _ui_layer: CanvasLayer
var _title_edit: LineEdit
var _theme_btn: OptionButton
var _layout_btn: OptionButton
var _size_btn: OptionButton
var _wall_mat_btn: OptionButton
var _floor_mat_btn: OptionButton
var _fh_lbl: Label
var _ch_lbl: Label
var _status_lbl: Label
var _toast_lbl: Label
var _toast_timer: float = 0.0
var _load_popup: PanelContainer
var _load_list_box: VBoxContainer
var _tool_buttons: Dictionary = {}
var _brush_buttons: Dictionary = {}


func setup_initial_map(initial_data: Dictionary = {}, fname: String = "") -> void:
	if not initial_data.is_empty():
		map_data = initial_data.duplicate(true)
		current_filename = fname
	else:
		map_data = LevelStorage.make_starter_level("My Custom Crypt", "dungeon")
		current_filename = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if map_data.is_empty():
		map_data = LevelStorage.make_starter_level("My Custom Crypt", "dungeon")

	_setup_camera_and_env()

	_dungeon = DungeonBuilder.new()
	add_child(_dungeon)

	_markers_root = Node3D.new()
	_markers_root.name = "EditorMarkers"
	add_child(_markers_root)

	_build_cursor()
	_build_editor_ui()
	_sync_ui_from_map()
	_rebuild_world()
	_focus_camera_on_start()

	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _setup_camera_and_env() -> void:
	_world_env = WorldEnvironment.new()
	add_child(_world_env)

	_sun_light = DirectionalLight3D.new()
	_sun_light.rotation_degrees = Vector3(-52.0, -32.0, 0.0)
	_sun_light.shadow_enabled = false
	add_child(_sun_light)

	_cam = Camera3D.new()
	_cam.fov = 74.0
	_cam.near = 0.1
	_cam.far = 220.0
	_cam.current = true
	add_child(_cam)


func _update_editor_environment() -> void:
	var env := Environment.new()
	var is_fac := String(map_data.get("theme", "dungeon")) == "facility"
	if is_fac:
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.24, 0.30, 0.38)
		sky_mat.sky_horizon_color = Color(0.48, 0.52, 0.56)
		var sky := Sky.new()
		sky.sky_material = sky_mat
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.58, 0.61, 0.65)
		env.ambient_light_energy = 0.58
		_sun_light.light_color = Color(0.95, 0.92, 0.87)
		_sun_light.light_energy = 0.95
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.tonemap_exposure = 0.94
		env.adjustment_enabled = true
		env.adjustment_contrast = 0.95
		env.adjustment_saturation = 0.90
	else:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.04, 0.035, 0.055)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.55, 0.56, 0.68)
		env.ambient_light_energy = 0.85
		_sun_light.light_color = Color(0.85, 0.80, 0.74)
		_sun_light.light_energy = 0.55
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 1.12
	_world_env.environment = env


func _focus_camera_on_start() -> void:
	var ps := DungeonBuilder._arr_to_vec3(map_data.get("player_start", [58.5, 0.0, 58.5]))
	_cam.position = ps + Vector3(0.0, 12.0, 11.5)
	_yaw = 0.0
	_pitch = -0.78
	_apply_cam_rot()


func _apply_cam_rot() -> void:
	_cam.rotation = Vector3(_pitch, _yaw, 0.0)


func _build_cursor() -> void:
	_cursor_node = Node3D.new()
	add_child(_cursor_node)

	_cursor_box = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(DungeonBuilder.CELL_SIZE * 0.98, 0.20, DungeonBuilder.CELL_SIZE * 0.98)
	_cursor_box.mesh = bm
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.24, 0.88, 1.0, 0.34)
	cmat.emission_enabled = true
	cmat.emission = Color(0.24, 0.88, 1.0)
	cmat.emission_energy_multiplier = 1.6
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cursor_box.material_override = cmat
	_cursor_box.position = Vector3(0.0, 0.12, 0.0)
	_cursor_node.add_child(_cursor_box)

	# Direction indicator arrow for stairs, doors, windows
	_cursor_arrow = MeshInstance3D.new()
	var am := PrismMesh.new()
	am.size = Vector3(0.75, 1.15, 0.18)
	_cursor_arrow.mesh = am
	var amat := StandardMaterial3D.new()
	amat.albedo_color = Color(1.0, 0.82, 0.22, 0.88)
	amat.emission_enabled = true
	amat.emission = Color(1.0, 0.78, 0.18)
	amat.emission_energy_multiplier = 2.2
	_cursor_arrow.material_override = amat
	_cursor_arrow.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_cursor_arrow.position = Vector3(0.0, 0.35, 0.0)
	_cursor_node.add_child(_cursor_arrow)


func _build_editor_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.layer = 15
	add_child(_ui_layer)

	var panel_bg := func(col: Color) -> StyleBoxFlat:
		var st := StyleBoxFlat.new()
		st.bg_color = col
		st.border_color = Color(0.55, 0.48, 0.36, 0.75)
		st.set_border_width_all(1)
		st.set_content_margin_all(6)
		return st

	# Top Toolbar
	var top_bar := PanelContainer.new()
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_bottom = 48.0
	top_bar.add_theme_stylebox_override("panel", panel_bg.call(Color(0.06, 0.06, 0.09, 0.94)))
	_ui_layer.add_child(top_bar)

	var thb := HBoxContainer.new()
	thb.add_theme_constant_override("separation", 8)
	top_bar.add_child(thb)

	var lbl_ed := Label.new()
	lbl_ed.text = "3D LEVEL EDITOR"
	lbl_ed.add_theme_font_size_override("font_size", 15)
	lbl_ed.add_theme_color_override("font_color", Color(1.0, 0.80, 0.34))
	thb.add_child(lbl_ed)

	_title_edit = LineEdit.new()
	_title_edit.custom_minimum_size = Vector2(200, 0)
	_title_edit.placeholder_text = "Level Title"
	_title_edit.text_changed.connect(func(txt: String):
		map_data["title"] = txt.strip_edges() if not txt.strip_edges().is_empty() else "Custom Level"
	)
	thb.add_child(_title_edit)

	_theme_btn = OptionButton.new()
	_theme_btn.add_item("Dungeon")
	_theme_btn.add_item("Surface Facility")
	_theme_btn.item_selected.connect(_on_theme_changed)
	thb.add_child(_theme_btn)

	var add_top_btn := func(txt: String, cb: Callable, col: Color = Color.WHITE) -> Button:
		var b := Button.new()
		b.text = txt
		if col != Color.WHITE:
			b.add_theme_color_override("font_color", col)
		b.pressed.connect(cb)
		thb.add_child(b)
		return b

	add_top_btn.call("New", _on_new_pressed)
	_layout_btn = OptionButton.new()
	_layout_btn.add_item("Any Layout")
	_layout_btn.add_item("BSP Complex")
	_layout_btn.add_item("Central Hub")
	_layout_btn.add_item("Courtyard Ring")
	_layout_btn.add_item("Gauntlet")
	_layout_btn.tooltip_text = "Procedural layout archetype for Random Build"
	thb.add_child(_layout_btn)
	_size_btn = OptionButton.new()
	_size_btn.add_item("Any Size")
	_size_btn.add_item("Compact")
	_size_btn.add_item("Standard")
	_size_btn.add_item("Large")
	_size_btn.tooltip_text = "Map scale for Random Build (Compact 5-6 rooms, Standard 7-9, Large 11-15)"
	thb.add_child(_size_btn)
	add_top_btn.call("Random Build", _on_random_build_pressed, Color(0.56, 0.86, 1.0))
	add_top_btn.call("Load / Template", _on_open_load_popup)
	add_top_btn.call("Save", _on_save_pressed, Color(0.55, 0.95, 0.62))
	add_top_btn.call("Validate", _on_validate_pressed, Color(0.62, 0.88, 1.0))
	add_top_btn.call("Undo", _undo)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	thb.add_child(spacer)

	add_top_btn.call("TEST PLAY (F5)", _on_test_play_pressed, Color(1.0, 0.84, 0.32))
	add_top_btn.call("Main Menu", func(): emit_signal("exit_to_menu_requested"))

	# Left Palette Dock
	var left_dock := PanelContainer.new()
	left_dock.anchor_left = 0.0
	left_dock.anchor_right = 0.0
	left_dock.anchor_top = 0.0
	left_dock.anchor_bottom = 1.0
	left_dock.offset_top = 50.0
	left_dock.offset_right = 278.0
	left_dock.offset_bottom = -34.0
	left_dock.add_theme_stylebox_override("panel", panel_bg.call(Color(0.06, 0.06, 0.09, 0.90)))
	_ui_layer.add_child(left_dock)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 6)
	left_dock.add_child(lv)

	# Elevation controls
	var elev_row := HBoxContainer.new()
	elev_row.add_theme_constant_override("separation", 4)
	lv.add_child(elev_row)

	var b_fd := Button.new(); b_fd.text = "-"; b_fd.pressed.connect(func(): _step_floor_h(-1))
	_fh_lbl = Label.new(); _fh_lbl.text = "Flr: 0.0m"; _fh_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _fh_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var b_fu := Button.new(); b_fu.text = "+"; b_fu.pressed.connect(func(): _step_floor_h(1))
	var b_cd := Button.new(); b_cd.text = "-"; b_cd.pressed.connect(func(): _step_ceil_h(-1))
	_ch_lbl = Label.new(); _ch_lbl.text = "Ceil: 4.2m"; _ch_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _ch_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var b_cu := Button.new(); b_cu.text = "+"; b_cu.pressed.connect(func(): _step_ceil_h(1))
	for c in [b_fd, _fh_lbl, b_fu, b_cd, _ch_lbl, b_cu]:
		elev_row.add_child(c)

	# Universal Floor / Ceiling apply row
	var global_row := HBoxContainer.new()
	global_row.add_theme_constant_override("separation", 4)
	lv.add_child(global_row)
	var b_all_flr := Button.new()
	b_all_flr.text = "All Flr"
	b_all_flr.tooltip_text = "Set floor height for the entire level"
	b_all_flr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_all_flr.pressed.connect(_apply_all_floor_height)
	var b_all_ceil := Button.new()
	b_all_ceil.text = "All Ceil"
	b_all_ceil.tooltip_text = "Set universal ceiling height for the entire level"
	b_all_ceil.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_all_ceil.pressed.connect(_apply_all_ceil_height)
	global_row.add_child(b_all_flr)
	global_row.add_child(b_all_ceil)

	# Brush Mode row (1x1 | 3x3 | Rect Drag | Room Flood-Fill)
	var brush_row := HBoxContainer.new()
	brush_row.add_theme_constant_override("separation", 4)
	lv.add_child(brush_row)
	for bspec in [["1x1", "1x1"], ["3x3", "3x3"], ["rect", "Rect"], ["room", "Room"]]:
		var bb := Button.new()
		bb.text = String(bspec[1])
		bb.toggle_mode = true
		bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bkey := String(bspec[0])
		bb.pressed.connect(func(): _select_brush(bkey))
		brush_row.add_child(bb)
		_brush_buttons[bkey] = bb
	_select_brush("1x1")

	# Sector ID Painter (SID 0-6) & Trigger Wiring (Power-Linked Door)
	var trig_row := HBoxContainer.new()
	trig_row.add_theme_constant_override("separation", 6)
	lv.add_child(trig_row)
	var sid_lbl := Label.new()
	sid_lbl.text = "Sector:"
	trig_row.add_child(sid_lbl)
	var sid_spin := SpinBox.new()
	sid_spin.min_value = 0
	sid_spin.max_value = 6
	sid_spin.step = 1
	sid_spin.value = _sector_id
	sid_spin.tooltip_text = "Encounter sector ID painted onto cells & placed enemies (0=Start, 1-5=Progression, 6=Boss)"
	sid_spin.value_changed.connect(func(v: float): _sector_id = int(v))
	trig_row.add_child(sid_spin)
	var pwr_chk := CheckButton.new()
	pwr_chk.text = "Pwr Door"
	pwr_chk.tooltip_text = "Link newly placed doors to Generator Power Switch"
	pwr_chk.button_pressed = _door_requires_power
	pwr_chk.toggled.connect(func(on: bool): _door_requires_power = on)
	trig_row.add_child(pwr_chk)

	# Wall & Floor material dropdowns
	var mat_grid := GridContainer.new()
	mat_grid.columns = 2
	lv.add_child(mat_grid)
	var wm_l := Label.new(); wm_l.text = "Wall Mat:"
	_wall_mat_btn = OptionButton.new()
	var fm_l := Label.new(); fm_l.text = "Floor Mat:"
	_floor_mat_btn = OptionButton.new()
	for mc in MAT_CHOICES:
		_wall_mat_btn.add_item(String(mc.name), int(mc.id))
		_floor_mat_btn.add_item(String(mc.name), int(mc.id))
	_wall_mat_btn.item_selected.connect(func(idx: int): _wall_mat = _wall_mat_btn.get_item_id(idx))
	_floor_mat_btn.item_selected.connect(func(idx: int): _floor_mat = _floor_mat_btn.get_item_id(idx))
	mat_grid.add_child(wm_l); mat_grid.add_child(_wall_mat_btn)
	mat_grid.add_child(fm_l); mat_grid.add_child(_floor_mat_btn)

	# 4-Tab Categorized Palette
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(tabs)

	var make_tab := func(tname: String) -> VBoxContainer:
		var sc := ScrollContainer.new()
		sc.name = tname
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		tabs.add_child(sc)
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 4)
		sc.add_child(vb)
		return vb

	var add_tool := func(parent_vb: VBoxContainer, label_txt: String, kind: String, tid: String) -> void:
		var b := Button.new()
		b.text = label_txt
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.pressed.connect(func(): _select_tool(kind, tid))
		parent_vb.add_child(b)
		_tool_buttons[kind + ":" + tid] = b

	# Tab 1: Architecture
	var t_arch: VBoxContainer = make_tab.call("Arch")
	add_tool.call(t_arch, "Floor Tile", "cell", "floor")
	add_tool.call(t_arch, "Solid Wall (Fill)", "cell", "solid")
	add_tool.call(t_arch, "Interactive Door [R]", "cell", "door")
	add_tool.call(t_arch, "Locked Gate [R]", "cell", "locked_gate")
	add_tool.call(t_arch, "Secret Wall", "cell", "secret_wall")
	add_tool.call(t_arch, "Window (Bars/Glass) [R]", "cell", "window")
	add_tool.call(t_arch, "Stairs (0.8m rise) [R]", "cell", "stairs")
	add_tool.call(t_arch, "Stone/Concrete Pillar", "cell", "pillar")
	add_tool.call(t_arch, "Lava Pit", "cell", "lava")
	add_tool.call(t_arch, "Open-Sky Courtyard", "cell", "open_sky")
	add_tool.call(t_arch, "Erase Cell / Entity (X)", "erase", "erase")

	# Tab 2: Props & Lights
	var t_props: VBoxContainer = make_tab.call("Props")
	add_tool.call(t_props, "Player Start", "entity", "player_start")
	add_tool.call(t_props, "Exit Switch Pedestal", "entity", "exit_switch")
	add_tool.call(t_props, "Torch / Fire Brazier", "entity", "light_torch")
	add_tool.call(t_props, "Facility Overhead Light", "entity", "light_facility")
	add_tool.call(t_props, "Breakable Urn / Crate", "entity", "urn")
	add_tool.call(t_props, "Spike Trap", "entity", "trap")
	add_tool.call(t_props, "Jump Pad", "entity", "jump_pad")
	t_props.add_child(HSeparator.new())
	var fac_hdr := Label.new()
	fac_hdr.text = "Facility Tech & Equipment [R]"
	fac_hdr.add_theme_font_size_override("font_size", 12)
	fac_hdr.add_theme_color_override("font_color", Color(0.42, 0.88, 1.0))
	t_props.add_child(fac_hdr)
	add_tool.call(t_props, "Console Desk [R]", "entity", "prop_facility_console")
	add_tool.call(t_props, "Wall Monitor Bank [R]", "entity", "prop_wall_monitor_bank")
	add_tool.call(t_props, "Holo-Table [R]", "entity", "prop_holo_table")
	add_tool.call(t_props, "Cryo Containment Pod [R]", "entity", "prop_cryo_containment_pod")
	add_tool.call(t_props, "Lab Workstation [R]", "entity", "prop_lab_workstation")
	add_tool.call(t_props, "Server Rack [R]", "entity", "prop_server_rack")
	add_tool.call(t_props, "Power Generator [R]", "entity", "prop_power_generator")
	add_tool.call(t_props, "Comm Terminal Kiosk [R]", "entity", "prop_comm_terminal")
	add_tool.call(t_props, "Military Supply Crate [R]", "entity", "prop_supply_crate")

	# Tab 3: Items & Weapons
	var t_items: VBoxContainer = make_tab.call("Items")
	add_tool.call(t_items, "Iron Key / Keycard", "entity", "iron_key")
	add_tool.call(t_items, "Health Vial", "entity", "pk_health")
	add_tool.call(t_items, "Armor Shard", "entity", "pk_armor")
	add_tool.call(t_items, "Ammo Crate", "entity", "pk_ammo")
	add_tool.call(t_items, "Weapon: Revolver", "entity", "wpn_1")
	add_tool.call(t_items, "Weapon: Twin Shotgun", "entity", "wpn_2")
	add_tool.call(t_items, "Weapon: Hellfire Crossbow", "entity", "wpn_3")
	add_tool.call(t_items, "Weapon: Arcane Mortar", "entity", "wpn_4")
	add_tool.call(t_items, "Weapon: Rotary Machine Gun", "entity", "wpn_5")
	add_tool.call(t_items, "Weapon: Astral Staff", "entity", "wpn_6")

	# Tab 4: Enemies & Bosses
	var t_enemies: VBoxContainer = make_tab.call("Enemies")
	add_tool.call(t_enemies, "Skeleton Warrior", "entity", "en_0")
	add_tool.call(t_enemies, "Bone Archer", "entity", "en_1")
	add_tool.call(t_enemies, "Stone Brute", "entity", "en_2")
	add_tool.call(t_enemies, "Crypt Hound", "entity", "en_3")
	add_tool.call(t_enemies, "Floating Imp", "entity", "en_4")
	add_tool.call(t_enemies, "Ashen Acolyte", "entity", "en_7")
	t_enemies.add_child(HSeparator.new())
	for bp in BOSS_PRESETS:
		add_tool.call(t_enemies, "Boss: " + String(bp.name), "entity", "boss_" + String(bp.id))

	# Bottom Status Bar
	var bot_bar := PanelContainer.new()
	bot_bar.anchor_left = 0.0
	bot_bar.anchor_right = 1.0
	bot_bar.anchor_top = 1.0
	bot_bar.anchor_bottom = 1.0
	bot_bar.offset_top = -32.0
	bot_bar.add_theme_stylebox_override("panel", panel_bg.call(Color(0.05, 0.05, 0.08, 0.92)))
	_ui_layer.add_child(bot_bar)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.add_theme_color_override("font_color", Color(0.84, 0.86, 0.92))
	bot_bar.add_child(_status_lbl)

	# Toast Notification (top-center)
	_toast_lbl = Label.new()
	_toast_lbl.anchor_left = 0.5
	_toast_lbl.anchor_right = 0.5
	_toast_lbl.anchor_top = 0.0
	_toast_lbl.anchor_bottom = 0.0
	_toast_lbl.offset_left = -260.0
	_toast_lbl.offset_right = 260.0
	_toast_lbl.offset_top = 56.0
	_toast_lbl.offset_bottom = 86.0
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 18)
	_toast_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.34))
	_ui_layer.add_child(_toast_lbl)

	# Load / Template Popup (centered)
	var popup_center := CenterContainer.new()
	popup_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(popup_center)

	_load_popup = PanelContainer.new()
	_load_popup.custom_minimum_size = Vector2(460, 440)
	_load_popup.visible = false
	_load_popup.add_theme_stylebox_override("panel", panel_bg.call(Color(0.07, 0.06, 0.10, 0.97)))
	popup_center.add_child(_load_popup)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	_load_popup.add_child(pv)

	var ptitle := Label.new()
	ptitle.text = "LOAD CUSTOM LEVEL OR CAMPAIGN TEMPLATE"
	ptitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ptitle.add_theme_color_override("font_color", Color(1.0, 0.82, 0.36))
	pv.add_child(ptitle)

	var psc := ScrollContainer.new()
	psc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pv.add_child(psc)

	_load_list_box = VBoxContainer.new()
	_load_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_load_list_box.add_theme_constant_override("separation", 4)
	psc.add_child(_load_list_box)

	var pclose := Button.new()
	pclose.text = "Close"
	pclose.pressed.connect(func(): _load_popup.visible = false)
	pv.add_child(pclose)

	_select_tool("cell", "floor")


func _select_brush(mode: String) -> void:
	_brush_mode = mode
	for k in _brush_buttons.keys():
		var btn: Button = _brush_buttons[k]
		btn.set_pressed_no_signal(k == mode)
	_update_status_bar()


func _apply_all_floor_height() -> void:
	_push_undo()
	var fh: float = _floor_h
	for c in map_data.get("cells", []):
		if int(c.get("t", 0)) != DungeonBuilder.CellType.LAVA:
			c["fh"] = fh
			c["ch"] = maxf(float(c.get("ch", 4.2)), fh + 2.6)
	_sync_entities_to_cell_heights()
	_rebuild_world()
	_show_toast("Set ALL floors to %.1fm" % fh)


func _apply_all_ceil_height() -> void:
	_push_undo()
	var ch: float = _ceil_h
	for c in map_data.get("cells", []):
		var cfh: float = float(c.get("fh", 0.0))
		c["ch"] = maxf(ch, cfh + 2.6)
	_rebuild_world()
	_show_toast("Set ALL ceilings to %.1fm" % ch)


func _sync_entities_to_cell_heights() -> void:
	var cs := DungeonBuilder.CELL_SIZE
	var fh_map := {}
	for c in map_data.get("cells", []):
		fh_map[Vector2i(int(c.get("x", -1)), int(c.get("z", -1)))] = float(c.get("fh", 0.0))
	var snap_arr := func(arr_v: Variant) -> Array:
		var v := DungeonBuilder._arr_to_vec3(arr_v)
		if v == Vector3.ZERO:
			return [0.0, 0.0, 0.0]
		var key := Vector2i(int(floor(v.x / cs)), int(floor(v.z / cs)))
		var ny: float = float(fh_map.get(key, v.y))
		return [snappedf(v.x, 0.01), snappedf(ny, 0.01), snappedf(v.z, 0.01)]
	for k in ["player_start", "key_pos", "exit_pos"]:
		map_data[k] = snap_arr.call(map_data.get(k, [0, 0, 0]))
	for k in ["enemy_spawns", "pickup_spawns", "weapon_spawns", "lights", "props"]:
		for item in map_data.get(k, []):
			item["pos"] = snap_arr.call(item.get("pos", [0, 0, 0]))
	var bi: Variant = map_data.get("boss_info", {})
	if bi is Dictionary and not bi.is_empty():
		bi["pos"] = snap_arr.call(bi.get("pos", [0, 0, 0]))


func _select_tool(kind: String, tid: String) -> void:
	_tool_kind = kind
	_tool_id = tid
	var active_key := kind + ":" + tid
	for k in _tool_buttons.keys():
		var btn: Button = _tool_buttons[k]
		btn.set_pressed_no_signal(k == active_key)
	_update_status_bar()


func _show_toast(msg: String, dur: float = 2.4) -> void:
	_toast_lbl.text = msg
	_toast_timer = dur


func _sync_ui_from_map() -> void:
	_title_edit.text = String(map_data.get("title", "Custom Level"))
	var is_fac := String(map_data.get("theme", "dungeon")) == "facility"
	_theme_btn.selected = 1 if is_fac else 0
	if is_fac:
		_wall_mat = DungeonBuilder.MatId.CONCRETE_WALL
		_floor_mat = DungeonBuilder.MatId.FACILITY_FLOOR
	else:
		_wall_mat = DungeonBuilder.MatId.STONE_BRICK
		_floor_mat = DungeonBuilder.MatId.FLAGSTONE
	for i in _wall_mat_btn.item_count:
		if _wall_mat_btn.get_item_id(i) == _wall_mat:
			_wall_mat_btn.selected = i
		if _floor_mat_btn.get_item_id(i) == _floor_mat:
			_floor_mat_btn.selected = i
	_fh_lbl.text = "Flr: %.1fm" % _floor_h
	_ch_lbl.text = "Ceil: %.1fm" % _ceil_h
	_update_editor_environment()


func _on_theme_changed(idx: int) -> void:
	_push_undo()
	map_data["theme"] = "facility" if idx == 1 else "dungeon"
	_sync_ui_from_map()
	_rebuild_world()
	_show_toast("Theme switched to " + ("Surface Facility" if idx == 1 else "Dungeon"))


func _step_floor_h(delta_idx: int) -> void:
	_floor_h = snappedf(clampf(_floor_h + float(delta_idx) * HEIGHT_STEP, FLOOR_MIN_H, FLOOR_MAX_H), 0.1)
	_fh_lbl.text = "Flr: %.1fm" % _floor_h
	_update_status_bar()


func _step_ceil_h(delta_idx: int) -> void:
	_ceil_h = snappedf(clampf(_ceil_h + float(delta_idx) * HEIGHT_STEP, CEIL_MIN_H, CEIL_MAX_H), 0.1)
	_ch_lbl.text = "Ceil: %.1fm" % _ceil_h
	_update_status_bar()


func _push_undo() -> void:
	_undo_stack.append(map_data.duplicate(true))
	if _undo_stack.size() > 40:
		_undo_stack.pop_front()


func _undo() -> void:
	if _undo_stack.is_empty():
		_show_toast("Nothing to undo", 1.2)
		return
	map_data = _undo_stack.pop_back()
	_sync_ui_from_map()
	_rebuild_world()
	_show_toast("Undid last edit", 1.2)


func _on_new_pressed() -> void:
	_push_undo()
	var th := "facility" if _theme_btn.selected == 1 else "dungeon"
	map_data = LevelStorage.make_starter_level("New Custom Level", th)
	current_filename = ""
	_sync_ui_from_map()
	_rebuild_world()
	_focus_camera_on_start()
	_show_toast("Created fresh 7x7 starter room")


func _on_random_build_pressed() -> void:
	_push_undo()
	var th := "facility" if _theme_btn.selected == 1 else "dungeon"
	var styles := ["random", "bsp", "hub", "ring", "gauntlet"]
	var style: String = styles[clampi(_layout_btn.selected, 0, styles.size() - 1)]
	var sizes := ["random", "small", "medium", "large"]
	var sz: String = sizes[clampi(_size_btn.selected, 0, sizes.size() - 1)]
	map_data = LevelGenerator.generate(th, 0, style, sz)
	current_filename = ""
	_sync_ui_from_map()
	_rebuild_world()
	_focus_camera_on_start()
	var used_style := String(map_data.get("layout_style", style)).to_upper()
	var used_sz := String(map_data.get("size_tier", sz)).to_upper()
	var n_rm := int(map_data.get("room_count", 0))
	_show_toast("Generated %s %s (%d rooms): %s" % [used_sz, used_style, n_rm, String(map_data.get("title", ""))], 3.2)


func _on_save_pressed() -> void:
	var title := String(map_data.get("title", "custom_level"))
	var fname := LevelStorage.sanitize_filename(title)
	if LevelStorage.save_level(fname, map_data):
		current_filename = fname
		_show_toast("Saved user://levels/" + fname, 2.8)
	else:
		_show_toast("Save failed!", 2.5)


func _on_open_load_popup() -> void:
	for ch in _load_list_box.get_children():
		ch.queue_free()

	var saved := LevelStorage.list_levels()
	var h1 := Label.new()
	h1.text = "Saved Custom Levels (user://levels/ & built-in):"
	h1.add_theme_color_override("font_color", Color(0.65, 0.92, 0.72))
	_load_list_box.add_child(h1)

	if saved.is_empty():
		var empty_l := Label.new()
		empty_l.text = "  (No saved levels yet — click Save first)"
		empty_l.add_theme_color_override("font_color", Color(0.65, 0.65, 0.72))
		_load_list_box.add_child(empty_l)
	else:
		for fn in saved:
			var b := Button.new()
			b.text = "Load: " + fn
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.pressed.connect(func():
				var loaded := LevelStorage.load_level(fn)
				if not loaded.is_empty():
					_push_undo()
					map_data = loaded
					current_filename = fn
					_sync_ui_from_map()
					_rebuild_world()
					_focus_camera_on_start()
					_load_popup.visible = false
					_show_toast("Loaded " + fn)
			)
			_load_list_box.add_child(b)

	_load_list_box.add_child(HSeparator.new())
	var h2 := Label.new()
	h2.text = "Remix Built-in Campaign Level:"
	h2.add_theme_color_override("font_color", Color(1.0, 0.80, 0.36))
	_load_list_box.add_child(h2)

	for lvl in range(MenuUI.MIN_LEVEL, MenuUI.MAX_LEVELS + 1):
		var meta := DungeonBuilder.get_level_meta(lvl)
		var tb := Button.new()
		tb.text = "Template — %s: %s" % [String(meta.code), String(meta.title)]
		tb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tb.pressed.connect(func():
			_load_campaign_template(lvl)
			_load_popup.visible = false
		)
		_load_list_box.add_child(tb)

	_load_popup.visible = true


func _load_campaign_template(lvl: int) -> void:
	_push_undo()
	var tmp := DungeonBuilder.new()
	add_child(tmp)
	tmp.build_dungeon(lvl)
	map_data = tmp.export_to_dict()
	map_data["title"] = String(map_data.get("title", "Level")) + " Remix"
	tmp.queue_free()
	current_filename = ""
	_sync_ui_from_map()
	_rebuild_world()
	_focus_camera_on_start()
	_show_toast("Loaded campaign template for editing!")


static func validate_map(data: Dictionary) -> Array[String]:
	var warnings: Array[String] = []
	var cells_arr: Array = data.get("cells", [])
	if cells_arr.is_empty():
		warnings.append("Map has zero painted floor cells.")
		return warnings

	var cell_map: Dictionary = {}
	var has_locked_gate := false
	for ce in cells_arr:
		var gx := int(ce.get("x", ce.get("gx", -1)))
		var gz := int(ce.get("z", ce.get("gz", -1)))
		var ct := int(ce.get("t", DungeonBuilder.CellType.FLOOR))
		cell_map["%d,%d" % [gx, gz]] = ct
		if ct == DungeonBuilder.CellType.LOCKED_GATE:
			has_locked_gate = true

	var ps := DungeonBuilder._arr_to_vec3(data.get("player_start", [0, 0, 0]))
	if ps == Vector3.ZERO:
		warnings.append("Missing Player Start position.")
	else:
		var pgx := int(floor(ps.x / DungeonBuilder.CELL_SIZE))
		var pgz := int(floor(ps.z / DungeonBuilder.CELL_SIZE))
		if not cell_map.has("%d,%d" % [pgx, pgz]):
			warnings.append("Player Start lies inside a solid wall cell (%d, %d)." % [pgx, pgz])

	var key_p := DungeonBuilder._arr_to_vec3(data.get("key_pos", [0, 0, 0]))
	if has_locked_gate and key_p == Vector3.ZERO:
		warnings.append("Map has a Locked Gate but no Iron Key / Security Keycard.")

	var enemies_arr: Array = data.get("enemy_spawns", data.get("enemies", []))
	if enemies_arr.is_empty():
		warnings.append("No enemies placed on map.")
	else:
		var stuck_e := 0
		for e in enemies_arr:
			var ep := DungeonBuilder._arr_to_vec3(e.get("pos", [0, 0, 0]))
			var egx := int(floor(ep.x / DungeonBuilder.CELL_SIZE))
			var egz := int(floor(ep.z / DungeonBuilder.CELL_SIZE))
			if not cell_map.has("%d,%d" % [egx, egz]):
				stuck_e += 1
		if stuck_e > 0:
			warnings.append("%d enemy spawn(s) sit inside solid walls." % stuck_e)

	var extra_keys := 0
	for pk in data.get("pickup_spawns", data.get("pickups", [])):
		if int(pk.get("kind", -1)) == PickupItem.Kind.IRON_KEY:
			extra_keys += 1
	if extra_keys > 1:
		warnings.append("Found %d extra Iron Key pickups (should be <= 1)." % extra_keys)

	var exit_p := DungeonBuilder._arr_to_vec3(data.get("exit_pos", [0, 0, 0]))
	if String(data.get("theme", "dungeon")) == "facility" and exit_p == Vector3.ZERO:
		warnings.append("Facility map missing Exit Lift switch.")

	return warnings


func _on_validate_pressed() -> void:
	var warns := validate_map(map_data)
	if warns.is_empty():
		_show_toast("MAP VALIDATION PASS — Ready to Play!", 3.2)
	else:
		_show_toast("LINTER (%d): %s" % [warns.size(), " | ".join(warns)], 5.0)


func _on_test_play_pressed() -> void:
	emit_signal("test_play_requested", map_data.duplicate(true), current_filename)


func _rebuild_world() -> void:
	_dungeon.build_from_dict(map_data, true)
	_rebuild_entity_markers()
	_update_status_bar()


func _add_marker(pos: Vector3, col: Color, label_txt: String, h: float = 1.6, rad: float = 0.38) -> void:
	var n := Node3D.new()
	n.position = pos
	_markers_root.add_child(n)

	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = rad
	cyl.bottom_radius = rad
	cyl.height = h
	mi.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 1.2
	mat.roughness = 0.4
	mi.material_override = mat
	mi.position = Vector3(0.0, h * 0.5, 0.0)
	n.add_child(mi)

	var l3 := Label3D.new()
	l3.text = label_txt
	l3.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l3.no_depth_test = true
	l3.font_size = 36
	l3.pixel_size = 0.006
	l3.modulate = col.lightened(0.35)
	l3.position = Vector3(0.0, h + 0.45, 0.0)
	n.add_child(l3)


func _rebuild_entity_markers() -> void:
	for ch in _markers_root.get_children():
		ch.queue_free()

	var ps := DungeonBuilder._arr_to_vec3(map_data.get("player_start", [0, 0, 0]))
	if ps != Vector3.ZERO:
		_add_marker(ps, Color(0.22, 0.95, 0.45), "PLAYER START", 1.8, 0.42)

	var kp := DungeonBuilder._arr_to_vec3(map_data.get("key_pos", [0, 0, 0]))
	if kp != Vector3.ZERO:
		_add_marker(kp, Color(1.0, 0.85, 0.20), "IRON KEY", 1.1, 0.28)

	var ep := DungeonBuilder._arr_to_vec3(map_data.get("exit_pos", [0, 0, 0]))
	if ep != Vector3.ZERO:
		_add_marker(ep, Color(0.20, 1.0, 0.58), "EXIT SWITCH", 1.5, 0.36)

	var en_names := ["Skeleton", "Bone Archer", "Stone Brute", "Crypt Hound", "Imp", "Pit Fiend", "Overlord", "Acolyte"]
	for sp in map_data.get("enemy_spawns", []):
		var arch: int = int(sp.get("arch", 0))
		var nm: String = en_names[clampi(arch, 0, en_names.size() - 1)]
		_add_marker(DungeonBuilder._arr_to_vec3(sp.get("pos", [0, 0, 0])), Color(0.95, 0.22, 0.18), nm, 1.8, 0.38)

	var bi: Variant = map_data.get("boss_info", {})
	if bi is Dictionary and not bi.is_empty():
		_add_marker(DungeonBuilder._arr_to_vec3(bi.get("pos", [0, 0, 0])), Color(1.0, 0.12, 0.35), "BOSS: " + String(bi.get("name", "Boss")), 2.6, 0.65)

	var pk_names := ["Health", "Armor", "Ammo", "Key", "Weapon"]
	for pk in map_data.get("pickup_spawns", []):
		var k: int = int(pk.get("kind", 0))
		var nm: String = pk_names[clampi(k, 0, pk_names.size() - 1)]
		_add_marker(DungeonBuilder._arr_to_vec3(pk.get("pos", [0, 0, 0])), Color(0.32, 0.78, 1.0), nm, 0.9, 0.25)

	for wp in map_data.get("weapon_spawns", []):
		var wid: int = clampi(int(wp.get("wid", 1)), 0, PlayerExplorer.WEAPON_SHORT_NAMES.size() - 1)
		_add_marker(DungeonBuilder._arr_to_vec3(wp.get("pos", [0, 0, 0])), Color(1.0, 0.68, 0.18), "WPN: " + PlayerExplorer.WEAPON_SHORT_NAMES[wid], 1.2, 0.32)

	for u in map_data.get("urn_spawns", []):
		var upos := DungeonBuilder._arr_to_vec3(u.get("pos", [0, 0, 0]) if u is Dictionary else u)
		_add_marker(upos, Color(0.76, 0.56, 0.36), "Urn", 0.8, 0.24)

	for tr in map_data.get("trap_spawns", []):
		_add_marker(DungeonBuilder._arr_to_vec3(tr), Color(0.95, 0.42, 0.14), "Spike Trap", 0.5, 0.45)

	for jp in map_data.get("jump_pads", []):
		var jpos := DungeonBuilder._arr_to_vec3(jp.get("pos", [0, 0, 0]) if jp is Dictionary else jp)
		_add_marker(jpos, Color(0.28, 0.92, 0.98), "Jump Pad", 0.35, 0.55)


func _is_mouse_over_ui(mpos: Vector2) -> bool:
	if _load_popup.visible:
		return true
	var vp_sz := get_viewport().get_visible_rect().size
	if mpos.y <= 50.0 or mpos.y >= vp_sz.y - 34.0 or mpos.x <= 280.0:
		return true
	return false


func _update_hover_cell() -> void:
	var mpos := get_viewport().get_mouse_position()
	if _is_mouse_over_ui(mpos) or _rmb_held:
		_cursor_node.visible = false
		_hover_cell = Vector2i(-1, -1)
		return
	var origin := _cam.project_ray_origin(mpos)
	var dir := _cam.project_ray_normal(mpos)
	var fh: float = _floor_h
	var plane := Plane(Vector3.UP, fh)
	var hit: Variant = plane.intersects_ray(origin, dir)
	if hit == null:
		_cursor_node.visible = false
		_hover_cell = Vector2i(-1, -1)
		return
	var hp: Vector3 = hit
	var gx := int(floor(hp.x / DungeonBuilder.CELL_SIZE))
	var gz := int(floor(hp.z / DungeonBuilder.CELL_SIZE))
	if gx < 1 or gx >= DungeonBuilder.GRID_W - 1 or gz < 1 or gz >= DungeonBuilder.GRID_H - 1:
		_cursor_node.visible = false
		_hover_cell = Vector2i(-1, -1)
		return
	_hover_cell = Vector2i(gx, gz)
	_cursor_node.visible = true
	var cs := DungeonBuilder.CELL_SIZE
	if _rect_dragging and _rect_start.x >= 0:
		var min_x := mini(_rect_start.x, gx)
		var max_x := maxi(_rect_start.x, gx)
		var min_z := mini(_rect_start.y, gz)
		var max_z := maxi(_rect_start.y, gz)
		var sx := float(max_x - min_x + 1)
		var sz := float(max_z - min_z + 1)
		_cursor_node.position = Vector3((float(min_x + max_x + 1) * 0.5) * cs, fh, (float(min_z + max_z + 1) * 0.5) * cs)
		_cursor_box.scale = Vector3(sx, 1.0, sz)
	elif _tool_kind == "cell" and _brush_mode == "3x3":
		_cursor_node.position = Vector3((gx + 0.5) * cs, fh, (gz + 0.5) * cs)
		_cursor_box.scale = Vector3(3.0, 1.0, 3.0)
	else:
		_cursor_node.position = Vector3((gx + 0.5) * cs, fh, (gz + 0.5) * cs)
		_cursor_box.scale = Vector3.ONE
	var show_arrow := ((_tool_kind == "cell" and _tool_id in ["stairs", "door", "locked_gate", "window"]) or (_tool_kind == "entity" and _tool_id.begins_with("prop_"))) and not _rect_dragging
	_cursor_arrow.visible = show_arrow
	if show_arrow:
		var angs := [0.0, -PI * 0.5, PI, PI * 0.5]
		_cursor_arrow.rotation = Vector3(-PI * 0.5, angs[_tool_rot % 4], 0.0)


func _set_cell_in_data(gx: int, gz: int, entry: Dictionary) -> void:
	var clist: Array = map_data.get("cells", [])
	for i in range(clist.size() - 1, -1, -1):
		if int(clist[i].get("x", -1)) == gx and int(clist[i].get("z", -1)) == gz:
			clist.remove_at(i)
	if not entry.is_empty():
		clist.append(entry)
	map_data["cells"] = clist


func _remove_entities_at_cell(gx: int, gz: int) -> bool:
	var cs := DungeonBuilder.CELL_SIZE
	var cc := Vector2((gx + 0.5) * cs, (gz + 0.5) * cs)
	var removed := false
	var near := func(arr_v: Variant) -> bool:
		var v := DungeonBuilder._arr_to_vec3(arr_v)
		return Vector2(v.x, v.z).distance_to(cc) < cs * 0.55

	for key in ["enemy_spawns", "pickup_spawns", "weapon_spawns", "lights", "props"]:
		var arr: Array = map_data.get(key, [])
		for i in range(arr.size() - 1, -1, -1):
			if near.call(arr[i].get("pos", [0, 0, 0])):
				arr.remove_at(i)
				removed = true
	for key in ["urn_spawns", "trap_spawns", "jump_pads"]:
		var arr: Array = map_data.get(key, [])
		for i in range(arr.size() - 1, -1, -1):
			var item: Variant = arr[i]
			var pv: Variant = item.get("pos", [0, 0, 0]) if item is Dictionary else item
			if near.call(pv):
				arr.remove_at(i)
				removed = true
	if near.call(map_data.get("key_pos", [0, 0, 0])):
		map_data["key_pos"] = [0.0, 0.0, 0.0]
		removed = true
	if near.call(map_data.get("exit_pos", [0, 0, 0])):
		map_data["exit_pos"] = [0.0, 0.0, 0.0]
		removed = true
	var bi: Variant = map_data.get("boss_info", {})
	if bi is Dictionary and not bi.is_empty() and near.call(bi.get("pos", [0, 0, 0])):
		map_data["boss_info"] = {}
		removed = true
	return removed


func _make_cell_entry(gx: int, gz: int) -> Dictionary:
	if _tool_id == "solid":
		return {}
	var fh: float = _floor_h
	var ch: float = maxf(fh + 2.6, _ceil_h)
	var is_fac := String(map_data.get("theme", "dungeon")) == "facility"
	var cm := DungeonBuilder.MatId.STEEL_PANEL if is_fac else DungeonBuilder.MatId.DARK_SLATE
	var ctype := DungeonBuilder.CellType.FLOOR
	var sky := false
	match _tool_id:
		"floor": ctype = DungeonBuilder.CellType.FLOOR
		"door": ctype = DungeonBuilder.CellType.DOOR
		"locked_gate": ctype = DungeonBuilder.CellType.LOCKED_GATE
		"secret_wall": ctype = DungeonBuilder.CellType.SECRET_WALL
		"window": ctype = DungeonBuilder.CellType.WINDOW
		"pillar": ctype = DungeonBuilder.CellType.PILLAR
		"lava": ctype = DungeonBuilder.CellType.LAVA
		"open_sky":
			ctype = DungeonBuilder.CellType.FLOOR
			sky = true
		"stairs":
			var st_types := [
				DungeonBuilder.CellType.STAIRS_N,
				DungeonBuilder.CellType.STAIRS_E,
				DungeonBuilder.CellType.STAIRS_S,
				DungeonBuilder.CellType.STAIRS_W,
			]
			ctype = st_types[_tool_rot % 4]
	var entry := {
		"x": gx, "z": gz, "t": ctype,
		"fh": fh, "ch": ch, "sid": _sector_id,
		"wm": _wall_mat, "fm": _floor_mat, "cm": cm,
	}
	if sky:
		entry["sky"] = true
	if _tool_id in ["door", "locked_gate", "window"]:
		entry["rot"] = _tool_rot % 4
	if _tool_id == "door" and _door_requires_power:
		entry["req_power"] = true
	return entry


func _apply_rect_cells(c0: Vector2i, c1: Vector2i) -> void:
	_push_undo()
	var min_x := clampi(mini(c0.x, c1.x), 1, DungeonBuilder.GRID_W - 2)
	var max_x := clampi(maxi(c0.x, c1.x), 1, DungeonBuilder.GRID_W - 2)
	var min_z := clampi(mini(c0.y, c1.y), 1, DungeonBuilder.GRID_H - 2)
	var max_z := clampi(maxi(c0.y, c1.y), 1, DungeonBuilder.GRID_H - 2)
	for gz in range(min_z, max_z + 1):
		for gx in range(min_x, max_x + 1):
			_set_cell_in_data(gx, gz, _make_cell_entry(gx, gz))
	_sync_entities_to_cell_heights()
	_rebuild_world()
	_show_toast("Painted %dx%d area (Flr %.1fm, Ceil %.1fm)" % [max_x - min_x + 1, max_z - min_z + 1, _floor_h, _ceil_h], 1.8)


func _apply_room_flood(start_x: int, start_z: int) -> void:
	# Flood-fill all contiguous floor/lava cells sharing the clicked tile's original type & floor height
	var cell_map := {}
	for c in map_data.get("cells", []):
		cell_map[Vector2i(int(c.get("x", -1)), int(c.get("z", -1)))] = c
	var start_key := Vector2i(start_x, start_z)
	if not cell_map.has(start_key):
		_set_cell_in_data(start_x, start_z, _make_cell_entry(start_x, start_z))
		_rebuild_world()
		return
	var orig: Dictionary = cell_map[start_key]
	var orig_t: int = int(orig.get("t", 0))
	var orig_fh: float = float(orig.get("fh", 0.0))
	var queue: Array[Vector2i] = [start_key]
	var visited := {start_key: true}
	var filled := 0
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		_set_cell_in_data(cur.x, cur.y, _make_cell_entry(cur.x, cur.y))
		filled += 1
		for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nxt: Vector2i = cur + off
			if visited.has(nxt) or not cell_map.has(nxt):
				continue
			var nc: Dictionary = cell_map[nxt]
			if int(nc.get("t", -1)) == orig_t and absf(float(nc.get("fh", 0.0)) - orig_fh) < 0.05:
				visited[nxt] = true
				queue.append(nxt)
	_sync_entities_to_cell_heights()
	_rebuild_world()
	_show_toast("Room Fill updated %d tiles (Flr %.1fm, Ceil %.1fm)" % [filled, _floor_h, _ceil_h], 2.0)


func _apply_tool_at(gx: int, gz: int, force_erase: bool = false) -> void:
	if gx < 1 or gx >= DungeonBuilder.GRID_W - 1 or gz < 1 or gz >= DungeonBuilder.GRID_H - 1:
		return
	_push_undo()

	var fh: float = _floor_h
	var cs := DungeonBuilder.CELL_SIZE

	if force_erase or _tool_kind == "erase":
		if not _remove_entities_at_cell(gx, gz):
			_set_cell_in_data(gx, gz, {})
		_rebuild_world()
		return

	if _tool_kind == "cell":
		if _brush_mode == "room":
			_apply_room_flood(gx, gz)
			return
		var rad := 1 if _brush_mode == "3x3" else 0
		for dz in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				var tx := gx + dx
				var tz := gz + dz
				if tx >= 1 and tx < DungeonBuilder.GRID_W - 1 and tz >= 1 and tz < DungeonBuilder.GRID_H - 1:
					_set_cell_in_data(tx, tz, _make_cell_entry(tx, tz))
		_sync_entities_to_cell_heights()
		_rebuild_world()
		return

	# Entity placement (uses existing cell floor height if cell exists, else active floor_h)
	var efh := fh
	for c in map_data.get("cells", []):
		if int(c.get("x", -1)) == gx and int(c.get("z", -1)) == gz:
			efh = float(c.get("fh", fh))
			break
	var pos_arr := [snappedf((gx + 0.5) * cs, 0.01), snappedf(efh, 0.01), snappedf((gz + 0.5) * cs, 0.01)]

	if _tool_id == "player_start":
		map_data["player_start"] = pos_arr
	elif _tool_id == "exit_switch":
		map_data["exit_pos"] = pos_arr
		map_data["exit_mode"] = "exit_switch"
	elif _tool_id == "iron_key":
		map_data["key_pos"] = pos_arr
	elif _tool_id == "light_torch":
		map_data["lights"].append({"kind": "torch", "pos": pos_arr})
	elif _tool_id == "light_facility":
		map_data["lights"].append({"kind": "facility", "pos": pos_arr})
	elif _tool_id == "urn":
		map_data["urn_spawns"].append(pos_arr)
	elif _tool_id == "trap":
		map_data["trap_spawns"].append(pos_arr)
	elif _tool_id == "jump_pad":
		map_data["jump_pads"].append(pos_arr)
	elif _tool_id.begins_with("prop_"):
		if not map_data.has("props"):
			map_data["props"] = []
		var pkind := _tool_id.substr(5)
		var rot_y_choices := [0.0, -PI * 0.5, PI, PI * 0.5]
		map_data["props"].append({"kind": pkind, "pos": pos_arr, "rot": rot_y_choices[_tool_rot % 4]})
	elif _tool_id == "pk_health":
		map_data["pickup_spawns"].append({"kind": PickupItem.Kind.HEALTH, "pos": pos_arr})
	elif _tool_id == "pk_armor":
		map_data["pickup_spawns"].append({"kind": PickupItem.Kind.ARMOR, "pos": pos_arr})
	elif _tool_id == "pk_ammo":
		map_data["pickup_spawns"].append({"kind": PickupItem.Kind.AMMO, "pos": pos_arr})
	elif _tool_id.begins_with("wpn_"):
		var wid := int(_tool_id.substr(4))
		map_data["weapon_spawns"].append({"wid": wid, "pos": pos_arr})
	elif _tool_id.begins_with("en_"):
		var arch := int(_tool_id.substr(3))
		map_data["enemy_spawns"].append({"arch": arch, "pos": pos_arr, "sid": _sector_id})
	elif _tool_id.begins_with("boss_"):
		var bid := _tool_id.substr(5)
		for bp in BOSS_PRESETS:
			if String(bp.id) == bid:
				map_data["boss_info"] = {
					"arch": int(bp.arch),
					"pos": pos_arr,
					"name": String(bp.name),
					"hp_mult": float(bp.hp_mult),
					"role": bid,
				}
				map_data["exit_mode"] = "boss"
				break

	_rebuild_world()


func _update_status_bar() -> void:
	if _status_lbl == null:
		return
	var rot_names := ["N", "E", "S", "W"]
	var cell_str := "(%d, %d)" % [_hover_cell.x, _hover_cell.y] if _hover_cell.x >= 0 else "(--, --)"
	var en_cnt: int = map_data.get("enemy_spawns", []).size() + (0 if map_data.get("boss_info", {}).is_empty() else 1)
	_status_lbl.text = "Cell %s | Floor %.1fm | Ceil %.1fm | Brush: %s | Rot %s | Tool: %s | Enemies: %d  ||  RMB Look | WASD/EQ Fly | LMB Place | X Erase | R Rotate | [/] Height | Ctrl+Z Undo | F5 Play" % [
		cell_str, _floor_h, _ceil_h, _brush_mode.to_upper(), rot_names[_tool_rot % 4], _tool_id, en_cnt
	]


func _unhandled_input(event: InputEvent) -> void:
	if _title_edit and _title_edit.has_focus():
		if event is InputEventKey and event.pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_ESCAPE):
			_title_edit.release_focus()
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_rmb_held = mb.pressed
			if DisplayServer.get_name() != "headless":
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED if _rmb_held else Input.MOUSE_MODE_VISIBLE)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and not _is_mouse_over_ui(mb.position):
				_update_hover_cell()
				if _hover_cell.x >= 0:
					if _tool_kind == "cell" and _brush_mode == "rect":
						_rect_dragging = true
						_rect_start = _hover_cell
					else:
						_apply_tool_at(_hover_cell.x, _hover_cell.y)
						_last_paint_cell = _hover_cell
						_lmb_painting = ((_tool_kind == "cell" and _brush_mode != "room") or _tool_kind == "erase")
			else:
				if _rect_dragging and _rect_start.x >= 0 and _hover_cell.x >= 0:
					_apply_rect_cells(_rect_start, _hover_cell)
				_rect_dragging = false
				_rect_start = Vector2i(-1, -1)
				_lmb_painting = false
				_last_paint_cell = Vector2i(-1, -1)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE and mb.pressed and not _is_mouse_over_ui(mb.position):
			_update_hover_cell()
			if _hover_cell.x >= 0:
				_apply_tool_at(_hover_cell.x, _hover_cell.y, true)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed and not _is_mouse_over_ui(mb.position):
			_step_floor_h(1)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed and not _is_mouse_over_ui(mb.position):
			_step_floor_h(-1)

	elif event is InputEventMouseMotion and _rmb_held:
		var mm: InputEventMouseMotion = event
		_yaw -= mm.relative.x * 0.0032
		_pitch = clampf(_pitch - mm.relative.y * 0.0032, -1.48, 1.48)
		_apply_cam_rot()

	elif event is InputEventKey and event.pressed and not event.echo:
		var ke: InputEventKey = event
		if ke.keycode == KEY_F5:
			_on_test_play_pressed()
		elif ke.keycode == KEY_R:
			_tool_rot = (_tool_rot + 1) % 4
			_update_status_bar()
		elif ke.keycode == KEY_X:
			if _hover_cell.x >= 0:
				_apply_tool_at(_hover_cell.x, _hover_cell.y, true)
		elif ke.keycode == KEY_BRACKETLEFT:
			if ke.shift_pressed:
				_step_ceil_h(-1)
			else:
				_step_floor_h(-1)
		elif ke.keycode == KEY_BRACKETRIGHT:
			if ke.shift_pressed:
				_step_ceil_h(1)
			else:
				_step_floor_h(1)
		elif ke.keycode == KEY_Z and ke.ctrl_pressed:
			_undo()
		elif ke.keycode == KEY_S and ke.ctrl_pressed:
			_on_save_pressed()


func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer = maxf(0.0, _toast_timer - delta)
		_toast_lbl.modulate.a = clampf(_toast_timer, 0.0, 1.0)
	else:
		_toast_lbl.modulate.a = 0.0

	# Free-fly 3D camera movement
	if not (_title_edit and _title_edit.has_focus()) and not _load_popup.visible:
		var move := Vector3.ZERO
		var fwd := -_cam.global_transform.basis.z
		var right := _cam.global_transform.basis.x
		if Input.is_key_pressed(KEY_W): move += fwd
		if Input.is_key_pressed(KEY_S): move -= fwd
		if Input.is_key_pressed(KEY_D): move += right
		if Input.is_key_pressed(KEY_A): move -= right
		if Input.is_key_pressed(KEY_E) or Input.is_key_pressed(KEY_SPACE): move += Vector3.UP
		if Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_CTRL): move -= Vector3.UP
		if move.length_squared() > 0.001:
			var spd := 24.0 if Input.is_key_pressed(KEY_SHIFT) else 10.5
			_cam.position += move.normalized() * spd * delta

	_update_hover_cell()
	if _lmb_painting and _hover_cell.x >= 0 and _hover_cell != _last_paint_cell:
		if _tool_kind == "cell" and _tool_id == "stairs" and _last_paint_cell.x >= 0:
			# Auto-chain staircase: orient stairs along drag direction and climb +0.8m per tile
			var diff := _hover_cell - _last_paint_cell
			if abs(diff.x) >= abs(diff.y):
				_tool_rot = 1 if diff.x > 0 else 3
			else:
				_tool_rot = 2 if diff.y > 0 else 0
			_step_floor_h(1)
		_apply_tool_at(_hover_cell.x, _hover_cell.y)
		_last_paint_cell = _hover_cell
	_update_status_bar()
