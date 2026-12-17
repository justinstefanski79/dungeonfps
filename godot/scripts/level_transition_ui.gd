class_name LevelTransitionUI
extends CanvasLayer

signal proceed_to_next_level()
signal return_to_menu_requested()

enum Phase {
	IDLE,
	STATS,
	LOADING,
	ENDING_STATS,
	ENDING_EPILOGUE,
	ENDING_CREDITS,
}

const STATS_DURATION := 10.0
const LOADING_DURATION := 5.0
const EPILOGUE_HOLD_AFTER_TYPE := 4.5
const CREDITS_HOLD_AFTER_SCROLL := 5.0

const ART_OUTPOST := "res://assets/art/art_outpost.png"
const ART_DESCENT := "res://assets/art/art_descent.png"
const ART_CRYPTS := "res://assets/art/art_crypts.png"
const ART_VICTORY := "res://assets/art/art_throne_victory.png"

const LEVEL_BRIEFINGS := {
	-4: {
		"dispatch": "STORM FRONT CLOSING OVER OUTPOST BLACKSPIRE. PERIMETER COMMS WENT DARK 04:00 HOURS AGO. BREACH THE OUTER GATE AND FIND OUT WHAT BROKE CONTAINMENT.",
		"tip": "TIP: USE [Q] TO DASH THROUGH INCOMING FIRE AND [RMB] WITH THE IRON MACE TO PARRY FOR BONUS ARMOR."
	},
	-3: {
		"dispatch": "THE OUTER PERIMETER IS BEHIND YOU. INSIDE OUTPOST BLACKSPIRE, EMERGENCY BULKHEADS ARE SEALED AND SECURITY PERSONNEL HAVE TURNED HOSTILE. RESTORE POWER AND SECURE THE REVOLVER.",
		"tip": "TIP: SEARCH CRACKED WALLS WITH YOUR VEIL LANTERN [F] TO UNCOVER HIDDEN SECRET STASHES."
	},
	-2: {
		"dispatch": "SIGNAL RELAY DELTA STILL BROADCASTS A DISTORTED HYMN FROM SUB-LEVEL B. FIGHT THROUGH THE SERVER HALLS AND LOADING YARDS TO REACH THE CRYO-RESEARCH LIFT.",
		"tip": "TIP: HEADSHOTS AND CHAIN KILLS BUILD MOMENTUM — HIGHER TIERS ACCELERATE RELOAD SPEED."
	},
	-1: {
		"dispatch": "COOLANT LINES HAVE RUPTURED ACROSS THE CRYO-RESEARCH WING. ANCIENT SPECIMENS EXHUMED FROM THE SHAFT HAVE BREACHED CONTAINMENT LOCKS.",
		"tip": "TIP: SWAP WEAPONS MID-FIGHT — HOLSTERED FIREARMS AUTO-RELOAD IN THE BACKGROUND."
	},
	0: {
		"dispatch": "THE EXCAVATION POWER CORE HUMS WITH UNNATURAL HEAT. OVERRIDE THE PRIMARY LOCKOUTS AND ENGAGE THE HEAVY CARGO LIFT DOWN INTO THE SEALED CAVERNS.",
		"tip": "TIP: KEEP MOVING IN LARGE ARENAS — CROUCH WHILE SPRINTING TO SLIDE UNDER PROJECTILES."
	},
	1: {
		"dispatch": "DEPTH -400M. THE STEEL CAGE HALTS IN SILENCE. BEYOND THE IRON PORTCULLIS LIE THE ASHEN CRYPTS — AN ANCIENT NECROPOLIS BURIED BENEATH OUTPOST BLACKSPIRE FOR CENTURIES.",
		"tip": "TIP: SHATTER CLAY RELIC URNS FOR SPARE HEALTH, ARMOR SHARDS, AND AMMUNITION."
	},
	2: {
		"dispatch": "WATER SEEPS THROUGH CRACKED VAULTS INTO THE SUNKEN CATACOMBS. MOSS-SLICK FLAGSTONES AND FLOODED CORRIDORS HIDE BOTH BONE ARCHERS AND DROWNING TRAPS.",
		"tip": "TIP: THE HEAVY CROSSBOW PIERCES ARMORED FOES AT LONG RANGE WITH DEVASTATING PRECISION."
	},
	3: {
		"dispatch": "THE AIR TURNS SCORCHING HOT. INSIDE THE OBSIDIAN FOUNDRY, RIVERS OF MOLTEN SLAG FEED ANCIENT FORGES GUARDED BY IRON BRUTES AND FLAME IMPS.",
		"tip": "TIP: AVOID LAVA CHANNELS AND USE THE SIEGE MORTAR TO CLEAR CLUSTERED ENEMY PACKS."
	},
	4: {
		"dispatch": "HIGH ABOVE THE FOUNDRY RISES THE OSSUARY SPIRE — A LABYRINTH OF CARVED SKULLS, OCCULT RUNES, AND NARROW STONE BRIDGES LEADING TO THE INNER SANCTUM.",
		"tip": "TIP: LISTEN FOR AUDIO CUES BEHIND LOCKED DOORS AND TIME YOUR IRON PARRY AGAINST CHARGING FOES."
	},
	5: {
		"dispatch": "THE FINAL THRESHOLD. BEYOND THESE IRON GATES WAITS THE THRONE OF ASH & IRON, WHERE MALAKOR THE ASH-CROWNED PRESIDES OVER THE BREACH. END THIS NIGHTMARE.",
		"tip": "TIP: WATCH MALAKOR'S TELEGRAPHED ATTACKS, USE PILLARS FOR COVER, AND UNLEASH YOUR FULL ARSENAL."
	},
}

const EPILOGUE_TEXT := (
	"WITH A FINAL, EARTH-SPLITTING ROAR, MALAKOR THE ASH-CROWNED COLLAPSES INTO CINDERS.\n"
	+ "THE OBSIDIAN THRONE FRACTURES BENEATH ITS OWN DYING FIRE, AND THE ANCIENT SEAL\n"
	+ "BINDING OUTPOST BLACKSPIRE TO THE ABYSS CRACKS OPEN TO THE COLD MOUNTAIN SKY.\n\n"
	+ "TEN SECTORS OF STEEL, BLOOD, AND CURSED STONE LIE SILENT BEHIND YOU.\n"
	+ "THE CONTAINMENT BREACH IS CLOSED — YET FAR BELOW THE COOLING SLAG OF THE FOUNDRY,\n"
	+ "THE IRON BELLS STILL ECHO IN THE DARK.\n\n"
	+ "REST YOUR MACE, SLAYER.\n"
	+ "THE CRYPTS OF ASH & IRON ARE CONQUERED."
)

var combat_audio: CombatAudio = null
var ambient_audio: AmbientAudio = null

var phase: Phase = Phase.IDLE
var _phase_t: float = 0.0
var _stats: Dictionary = {}
var _next_lvl: int = 1
var _tally_done: bool = false
var _last_tick_step: int = -1
var _rank_stamped: bool = false
var _depth_stage: int = 0
var _epilogue_chars_shown: int = 0
var _epilogue_done_t: float = -1.0
var _credits_scroll_y: float = 0.0
var _credits_end_t: float = -1.0
var _finished_emitted: bool = false

var _serif_font: Font
var _narrow_font: Font
var _mono_font: Font

# Root UI nodes
var _root: Control
var _art_tex: TextureRect
var _scrim: ColorRect
var _scanlines: ColorRect
var _content_holder: Control
var _countdown_bar: ProgressBar
var _countdown_lbl: Label
var _skip_btn: Button
var _menu_btn: Button

# Stats tally references
var _lbl_kills: Label
var _lbl_secrets: Label
var _lbl_urns: Label
var _lbl_time: Label
var _lbl_camp_time: Label
var _lbl_rank: Label
var _rank_panel: PanelContainer

# Loading references
var _lbl_depth: Label
var _loading_bar: ProgressBar

# Epilogue & Credits references
var _epilogue_lbl: Label
var _credits_vbox: VBoxContainer
var _credits_clip: Control
var _credits_final_lbl: Label


func _ready() -> void:
	layer = 35
	process_mode = Node.PROCESS_MODE_ALWAYS
	_serif_font = load("res://assets/fonts/LiberationSerif-Bold.ttf") as Font
	_narrow_font = load("res://assets/fonts/LiberationSansNarrow-Bold.ttf") as Font
	_mono_font = load("res://assets/fonts/LiberationMono-Bold.ttf") as Font
	visible = false


func is_active() -> bool:
	return phase != Phase.IDLE


func start_level_transition(stats: Dictionary, next_lvl: int) -> void:
	_stats = stats.duplicate(true)
	_next_lvl = next_lvl
	_finished_emitted = false
	visible = true
	get_tree().paused = true
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_build_base_shell()
	_enter_phase(Phase.STATS)


func start_campaign_ending(stats: Dictionary) -> void:
	_stats = stats.duplicate(true)
	_next_lvl = MenuUI.MIN_LEVEL
	_finished_emitted = false
	visible = true
	get_tree().paused = true
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_build_base_shell()
	_enter_phase(Phase.ENDING_STATS)


func _build_base_shell() -> void:
	for c in get_children():
		c.queue_free()

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	# Fullscreen painted artwork backdrop (hidden during stats, shown during loading & ending)
	_art_tex = TextureRect.new()
	_art_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_art_tex.visible = false
	_root.add_child(_art_tex)

	# Dark atmospheric scrim
	_scrim = ColorRect.new()
	_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scrim.color = Color(0.03, 0.025, 0.04, 0.88)
	_root.add_child(_scrim)

	# Subtle old-school CRT scanlines overlay
	_scanlines = ColorRect.new()
	_scanlines.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scanlines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
void fragment() {
	float line = sin(FRAGCOORD.y * 3.14159 * 0.65);
	float a = (line > 0.0) ? 0.07 : 0.0;
	vec2 uv = UV - vec2(0.5);
	float vig = clamp(dot(uv, uv) * 1.45, 0.0, 0.55);
	COLOR = vec4(0.0, 0.0, 0.0, a + vig * 0.45);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	_scanlines.material = sm
	_root.add_child(_scanlines)

	# Content container swapped per phase
	_content_holder = Control.new()
	_content_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_content_holder)


func _clear_content() -> void:
	for c in _content_holder.get_children():
		c.queue_free()
	_lbl_kills = null
	_lbl_secrets = null
	_lbl_urns = null
	_lbl_time = null
	_lbl_camp_time = null
	_lbl_rank = null
	_rank_panel = null
	_lbl_depth = null
	_loading_bar = null
	_countdown_bar = null
	_countdown_lbl = null
	_skip_btn = null
	_menu_btn = null
	_epilogue_lbl = null
	_credits_vbox = null
	_credits_clip = null
	_credits_final_lbl = null


func _pick_art_path_for_level(lvl: int) -> String:
	if lvl <= 0:
		return ART_OUTPOST
	if lvl == 1:
		return ART_DESCENT
	if lvl >= 5:
		return ART_VICTORY
	return ART_CRYPTS


func _load_art_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var res := load(path)
		if res is Texture2D:
			return res
	var abs_p := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_p):
		var img := Image.load_from_file(abs_p)
		if img and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


func _apply_artwork(path: String, zoom_dur: float, scrim_alpha: float) -> void:
	var tex := _load_art_texture(path)
	if tex:
		_art_tex.texture = tex
		_art_tex.visible = true
		_art_tex.pivot_offset = get_viewport().get_visible_rect().size * 0.5
		_art_tex.scale = Vector2(1.0, 1.0)
		var tw := create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(_art_tex, "scale", Vector2(1.07, 1.07), zoom_dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		_art_tex.visible = false
	_scrim.color = Color(0.02, 0.018, 0.03, scrim_alpha)


func _style_label(lbl: Label, fnt: Font, sz: int, col: Color) -> void:
	if fnt:
		lbl.add_theme_font_override("font", fnt)
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.88))
	lbl.add_theme_constant_override("shadow_offset_x", 2)
	lbl.add_theme_constant_override("shadow_offset_y", 2)


func _make_frame_style(bg_col: Color, border_col: Color, border_w: int = 2, pad: int = 20) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(pad)
	return sb


func _make_retro_bar(fill_col: Color, height: float = 12.0) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, height)
	pb.min_value = 0.0
	pb.max_value = 100.0
	pb.value = 0.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.07, 0.10, 0.92)
	bg.border_color = Color(0.55, 0.44, 0.24, 0.85)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(2)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_col
	fg.set_corner_radius_all(1)
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	return pb


func _make_retro_button(text_s: String, col: Color = Color(1.0, 0.84, 0.40)) -> Button:
	var btn := Button.new()
	btn.text = text_s
	btn.custom_minimum_size = Vector2(220, 36)
	if _narrow_font:
		btn.add_theme_font_override("font", _narrow_font)
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", col)
	var n_sb := _make_frame_style(Color(0.10, 0.08, 0.11, 0.92), Color(0.74, 0.56, 0.28, 0.90), 2, 8)
	var h_sb := _make_frame_style(Color(0.18, 0.14, 0.16, 0.96), Color(1.0, 0.82, 0.36, 1.0), 2, 8)
	btn.add_theme_stylebox_override("normal", n_sb)
	btn.add_theme_stylebox_override("hover", h_sb)
	btn.add_theme_stylebox_override("pressed", h_sb)
	return btn


func _enter_phase(p: Phase) -> void:
	phase = p
	_phase_t = 0.0
	_tally_done = false
	_last_tick_step = -1
	_rank_stamped = false
	_depth_stage = 0
	_epilogue_chars_shown = 0
	_epilogue_done_t = -1.0
	_credits_end_t = -1.0
	_clear_content()

	match phase:
		Phase.STATS:
			_build_stats_view(false)
		Phase.LOADING:
			_build_loading_view()
		Phase.ENDING_STATS:
			_build_stats_view(true)
		Phase.ENDING_EPILOGUE:
			_build_epilogue_view()
		Phase.ENDING_CREDITS:
			_build_credits_view()


func _build_progress_strip(cleared_lvl: int, is_ending: bool) -> HBoxContainer:
	var strip := HBoxContainer.new()
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.add_theme_constant_override("separation", 6)

	for lvl in range(MenuUI.MIN_LEVEL, MenuUI.MAX_LEVELS + 1):
		if lvl == 1:
			var sep := Label.new()
			sep.text = "══▶"
			_style_label(sep, _mono_font, 14, Color(0.95, 0.52, 0.20))
			strip.add_child(sep)

		var meta := DungeonBuilder.get_level_meta(lvl)
		var code := String(meta.code)
		var box := PanelContainer.new()
		box.custom_minimum_size = Vector2(46, 28)

		var bg_c := Color(0.08, 0.08, 0.11, 0.9)
		var bd_c := Color(0.32, 0.30, 0.36, 0.8)
		var tx_c := Color(0.55, 0.54, 0.60)
		var suffix := ""

		if lvl < cleared_lvl:
			bg_c = Color(0.14, 0.11, 0.06, 0.95)
			bd_c = Color(0.76, 0.58, 0.26, 0.95)
			tx_c = Color(0.95, 0.82, 0.44)
			suffix = "✓"
		elif lvl == cleared_lvl:
			bg_c = Color(0.12, 0.24, 0.12, 0.98)
			bd_c = Color(0.45, 0.95, 0.45, 1.0)
			tx_c = Color(0.85, 1.0, 0.82)
			suffix = "★"
		elif not is_ending and lvl == cleared_lvl + 1:
			bg_c = Color(0.28, 0.10, 0.08, 0.98)
			bd_c = Color(1.0, 0.45, 0.22, 1.0)
			tx_c = Color(1.0, 0.85, 0.55)
			suffix = "►"

		box.add_theme_stylebox_override("panel", _make_frame_style(bg_c, bd_c, 2, 3))
		var lbl := Label.new()
		lbl.text = "%s%s" % [code, suffix]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_style_label(lbl, _mono_font, 12, tx_c)
		box.add_child(lbl)
		strip.add_child(box)

	return strip


func _build_stats_view(is_ending: bool) -> void:
	var cur_lvl := int(_stats.get("level", MenuUI.floor_depth))
	if is_ending:
		_apply_artwork(ART_VICTORY, STATS_DURATION + 2.0, 0.72)
	else:
		_art_tex.visible = false
		_scrim.color = Color(0.025, 0.02, 0.035, 0.84)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content_holder.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(780, 0)
	var border_col := Color(1.0, 0.78, 0.28, 0.95) if is_ending else Color(0.82, 0.62, 0.28, 0.92)
	card.add_theme_stylebox_override("panel", _make_frame_style(Color(0.055, 0.05, 0.075, 0.94), border_col, 3, 28))
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var cur_meta := DungeonBuilder.get_level_meta(cur_lvl)
	var ep_lbl := Label.new()
	ep_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ep_lbl.text = "CAMPAIGN VICTORY  //  ALL 10 SECTORS CONQUERED" if is_ending else ("%s  //  INTERMISSION REPORT" % String(cur_meta.episode))
	_style_label(ep_lbl, _narrow_font, 16, Color(0.95, 0.56, 0.24) if not is_ending else Color(1.0, 0.84, 0.34))
	vb.add_child(ep_lbl)

	var title_lbl := Label.new()
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if is_ending:
		title_lbl.text = "MALAKOR THE ASH-CROWNED — VANQUISHED!"
	else:
		title_lbl.text = "%s: %s — FINISHED" % [String(cur_meta.code), String(_stats.get("level_title", cur_meta.title)).to_upper()]
	_style_label(title_lbl, _serif_font, 32, Color(1.0, 0.84, 0.34))
	vb.add_child(title_lbl)

	vb.add_child(_build_progress_strip(cur_lvl, is_ending))
	vb.add_child(HSeparator.new())

	# Main tally row: left = stats table, right = Rank Stamp
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 24)
	vb.add_child(body)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 10)
	body.add_child(grid)

	_lbl_kills = _add_stat_row(grid, "HOSTILES SLAIN", "0%  (0 / 0)", Color(1.0, 0.42, 0.34))
	_lbl_secrets = _add_stat_row(grid, "SECRETS FOUND", "0%  (0 / 1)", Color(0.56, 0.88, 1.0))
	_lbl_urns = _add_stat_row(grid, "RELIC URNS", "0%  (0 / 0)", Color(0.96, 0.78, 0.42))
	_lbl_time = _add_stat_row(grid, "SECTOR TIME", "00:00  (PAR 03:00)", Color(0.92, 0.90, 0.84))
	_lbl_camp_time = _add_stat_row(grid, "CAMPAIGN TIME", "00:00", Color(0.76, 0.74, 0.82))

	# Rank Stamp Box
	_rank_panel = PanelContainer.new()
	_rank_panel.custom_minimum_size = Vector2(154, 154)
	_rank_panel.add_theme_stylebox_override("panel", _make_frame_style(Color(0.08, 0.06, 0.09, 0.96), Color(0.84, 0.64, 0.28, 0.9), 3, 12))
	var rvb := VBoxContainer.new()
	rvb.alignment = BoxContainer.ALIGNMENT_CENTER
	_rank_panel.add_child(rvb)
	var r_hdr := Label.new()
	r_hdr.text = "SECTOR RANK"
	r_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(r_hdr, _narrow_font, 14, Color(0.82, 0.76, 0.66))
	rvb.add_child(r_hdr)
	_lbl_rank = Label.new()
	_lbl_rank.text = "—"
	_lbl_rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(_lbl_rank, _serif_font, 72, Color(1.0, 0.84, 0.30))
	rvb.add_child(_lbl_rank)
	body.add_child(_rank_panel)

	# Full Campaign Cumulative Summary on L5 Victory
	if is_ending:
		vb.add_child(HSeparator.new())
		var c_hdr := Label.new()
		c_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c_hdr.text = "FULL CAMPAIGN RECORD  ·  DIFFICULTY: %s" % MenuUI.DIFF_NAMES[clampi(MenuUI.difficulty, 0, MenuUI.DIFF_NAMES.size() - 1)].to_upper()
		_style_label(c_hdr, _narrow_font, 15, Color(1.0, 0.78, 0.34))
		vb.add_child(c_hdr)

		var c_row := Label.new()
		c_row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var tot_s := int(MenuUI.campaign_elapsed)
		c_row.text = "TOTAL SLAIN: %d / %d   |   SECRETS: %d / %d   |   URNS: %d / %d   |   TOTAL TIME: %02d:%02d" % [
			MenuUI.campaign_kills, maxi(MenuUI.campaign_kills, MenuUI.campaign_total_enemies),
			MenuUI.campaign_secrets, maxi(1, MenuUI.campaign_total_secrets),
			MenuUI.campaign_urns, maxi(MenuUI.campaign_urns, MenuUI.campaign_total_urns),
			tot_s / 60, tot_s % 60
		]
		_style_label(c_row, _mono_font, 14, Color(0.92, 0.90, 0.84))
		vb.add_child(c_row)
	else:
		var next_meta := DungeonBuilder.get_level_meta(_next_lvl)
		var next_lbl := Label.new()
		next_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		next_lbl.text = "NEXT DESTINATION  ►  %s: %s" % [String(next_meta.code), String(next_meta.title).to_upper()]
		_style_label(next_lbl, _narrow_font, 17, Color(1.0, 0.64, 0.30))
		vb.add_child(next_lbl)

	vb.add_child(HSeparator.new())

	# Countdown bar + skip controls
	_countdown_bar = _make_retro_bar(Color(0.92, 0.68, 0.24), 10.0)
	_countdown_bar.value = 100.0
	vb.add_child(_countdown_bar)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	vb.add_child(foot)

	_countdown_lbl = Label.new()
	_countdown_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_countdown_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown_lbl.text = "EPILOGUE IN 10s..." if is_ending else "LOADING BRIEFING IN 10s..."
	_style_label(_countdown_lbl, _mono_font, 14, Color(0.84, 0.80, 0.74))
	foot.add_child(_countdown_lbl)

	_skip_btn = _make_retro_button("CONTINUE TO EPILOGUE  [SPACE]" if is_ending else "NEXT: BRIEFING  [SPACE]")
	_skip_btn.pressed.connect(_on_advance_pressed)
	foot.add_child(_skip_btn)


func _add_stat_row(grid: GridContainer, key_txt: String, init_val: String, val_col: Color) -> Label:
	var k := Label.new()
	k.text = key_txt
	_style_label(k, _narrow_font, 18, Color(0.82, 0.78, 0.72))
	grid.add_child(k)

	var v := Label.new()
	v.text = init_val
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_label(v, _mono_font, 18, val_col)
	grid.add_child(v)
	return v


func _build_loading_view() -> void:
	var next_meta := DungeonBuilder.get_level_meta(_next_lvl)
	var is_lift_descent := (_next_lvl == 1)
	_apply_artwork(_pick_art_path_for_level(_next_lvl), LOADING_DURATION + 1.0, 0.34)
	if is_lift_descent and ambient_audio:
		ambient_audio.play_stone_grind()

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 36)
	_content_holder.add_child(margin)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 12)
	margin.add_child(root_vb)

	# Top Title Banner
	var top_panel := PanelContainer.new()
	top_panel.add_theme_stylebox_override("panel", _make_frame_style(Color(0.04, 0.035, 0.055, 0.84), Color(0.84, 0.64, 0.28, 0.90), 2, 16))
	root_vb.add_child(top_panel)

	var tvb := VBoxContainer.new()
	tvb.add_theme_constant_override("separation", 4)
	top_panel.add_child(tvb)

	var ep := Label.new()
	ep.text = "NOW ENTERING  //  %s   ·   DIFFICULTY: %s" % [
		String(next_meta.episode),
		MenuUI.DIFF_NAMES[clampi(MenuUI.difficulty, 0, MenuUI.DIFF_NAMES.size() - 1)].to_upper()
	]
	_style_label(ep, _narrow_font, 15, Color(0.95, 0.62, 0.28))
	tvb.add_child(ep)

	var ltitle := Label.new()
	ltitle.text = "%s: %s" % [String(next_meta.code), String(next_meta.title).to_upper()]
	_style_label(ltitle, _serif_font, 36, Color(1.0, 0.88, 0.44))
	tvb.add_child(ltitle)

	# Middle spacer (leaves painted artwork clearly visible!)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vb.add_child(spacer)

	# Special S4 -> L1 Excavation Lift depth telemetry badge
	if is_lift_descent:
		var dp := PanelContainer.new()
		dp.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		dp.add_theme_stylebox_override("panel", _make_frame_style(Color(0.06, 0.04, 0.04, 0.86), Color(1.0, 0.46, 0.16, 0.95), 2, 12))
		_lbl_depth = Label.new()
		_lbl_depth.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_lbl_depth.text = "EXCAVATION LIFT DESCENDING  //  -120M  —  OUTPOST SEAL BREACHED"
		_style_label(_lbl_depth, _mono_font, 18, Color(0.72, 0.92, 1.0))
		dp.add_child(_lbl_depth)
		root_vb.add_child(dp)

	# Bottom Briefing + Retro Loading Bar
	var bot_panel := PanelContainer.new()
	bot_panel.add_theme_stylebox_override("panel", _make_frame_style(Color(0.04, 0.035, 0.055, 0.88), Color(0.84, 0.64, 0.28, 0.90), 2, 18))
	root_vb.add_child(bot_panel)

	var bvb := VBoxContainer.new()
	bvb.add_theme_constant_override("separation", 10)
	bot_panel.add_child(bvb)

	var brief: Dictionary = LEVEL_BRIEFINGS.get(_next_lvl, LEVEL_BRIEFINGS[1])
	var disp := Label.new()
	disp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	disp.text = String(brief.dispatch)
	_style_label(disp, _narrow_font, 17, Color(0.95, 0.92, 0.85))
	bvb.add_child(disp)

	var tip := Label.new()
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.text = String(brief.tip)
	_style_label(tip, _mono_font, 13, Color(0.95, 0.78, 0.36))
	bvb.add_child(tip)

	_loading_bar = _make_retro_bar(Color(0.98, 0.56, 0.18), 14.0)
	bvb.add_child(_loading_bar)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 14)
	bvb.add_child(foot)

	_countdown_lbl = Label.new()
	_countdown_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_countdown_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown_lbl.text = "LOADING SECTOR...  DEPLOYING IN 5s"
	_style_label(_countdown_lbl, _mono_font, 14, Color(0.86, 0.82, 0.76))
	foot.add_child(_countdown_lbl)

	_skip_btn = _make_retro_button("DEPLOY NOW  [SPACE]", Color(1.0, 0.84, 0.34))
	_skip_btn.pressed.connect(_on_advance_pressed)
	foot.add_child(_skip_btn)


func _build_epilogue_view() -> void:
	_apply_artwork(ART_VICTORY, 18.0, 0.52)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 64)
	margin.add_theme_constant_override("margin_right", 64)
	margin.add_theme_constant_override("margin_top", 44)
	margin.add_theme_constant_override("margin_bottom", 38)
	_content_holder.add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	margin.add_child(vb)

	var hdr := Label.new()
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.text = "EPILOGUE  —  THE THRONE OF ASH & IRON SHATTERED"
	_style_label(hdr, _serif_font, 32, Color(1.0, 0.84, 0.34))
	vb.add_child(hdr)

	var panel := PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _make_frame_style(Color(0.04, 0.035, 0.055, 0.80), Color(0.84, 0.64, 0.28, 0.86), 2, 28))
	vb.add_child(panel)

	var center := CenterContainer.new()
	panel.add_child(center)

	_epilogue_lbl = Label.new()
	_epilogue_lbl.custom_minimum_size = Vector2(780, 0)
	_epilogue_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_epilogue_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_epilogue_lbl.text = ""
	_style_label(_epilogue_lbl, _mono_font, 18, Color(0.96, 0.92, 0.82))
	center.add_child(_epilogue_lbl)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	vb.add_child(foot)

	_countdown_lbl = Label.new()
	_countdown_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_countdown_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown_lbl.text = "TRANSMITTING FINAL REPORT..."
	_style_label(_countdown_lbl, _mono_font, 14, Color(0.84, 0.80, 0.72))
	foot.add_child(_countdown_lbl)

	_skip_btn = _make_retro_button("CREDITS  [SPACE]")
	_skip_btn.pressed.connect(_on_advance_pressed)
	foot.add_child(_skip_btn)

	_menu_btn = _make_retro_button("MAIN MENU  [ESC]", Color(0.86, 0.82, 0.78))
	_menu_btn.pressed.connect(_emit_return_to_menu)
	foot.add_child(_menu_btn)


func _build_credits_view() -> void:
	_apply_artwork(ART_VICTORY, 28.0, 0.72)

	_credits_clip = Control.new()
	_credits_clip.set_anchors_preset(Control.PRESET_FULL_RECT)
	_credits_clip.clip_contents = true
	_credits_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content_holder.add_child(_credits_clip)

	_credits_vbox = VBoxContainer.new()
	_credits_vbox.anchor_left = 0.5
	_credits_vbox.anchor_right = 0.5
	_credits_vbox.offset_left = -400.0
	_credits_vbox.offset_right = 400.0
	_credits_vbox.add_theme_constant_override("separation", 10)
	_credits_clip.add_child(_credits_vbox)

	var vp_h := get_viewport().get_visible_rect().size.y
	if vp_h < 100.0:
		vp_h = 720.0
	_credits_scroll_y = vp_h + 40.0
	_credits_vbox.position.y = _credits_scroll_y

	_add_credit_line("CRYPTS OF ASH & IRON", _serif_font, 40, Color(1.0, 0.84, 0.32))
	_add_credit_line("— CAMPAIGN COMPLETED —", _narrow_font, 18, Color(0.95, 0.52, 0.24))
	_add_credit_spacer(28)

	_add_credit_line("EPISODE I: SURFACE OUTPOST", _serif_font, 22, Color(1.0, 0.78, 0.34))
	_add_credit_line("S0  ·  PERIMETER APPROACH", _mono_font, 15, Color(0.90, 0.88, 0.82))
	_add_credit_line("S1  ·  OUTPOST BLACKSPIRE", _mono_font, 15, Color(0.90, 0.88, 0.82))
	_add_credit_line("S2  ·  RELAY STATION DELTA", _mono_font, 15, Color(0.90, 0.88, 0.82))
	_add_credit_line("S3  ·  CRYO-RESEARCH WING", _mono_font, 15, Color(0.90, 0.88, 0.82))
	_add_credit_line("S4  ·  EXCAVATION POWER CORE", _mono_font, 15, Color(0.90, 0.88, 0.82))
	_add_credit_spacer(24)

	_add_credit_line("EPISODE II: THE CRYPTS", _serif_font, 22, Color(1.0, 0.52, 0.24))
	_add_credit_line("L1  ·  THE ASHEN CRYPTS", _mono_font, 15, Color(0.90, 0.88, 0.82))
	_add_credit_line("L2  ·  THE SUNKEN CATACOMBS", _mono_font, 15, Color(0.90, 0.88, 0.82))
	_add_credit_line("L3  ·  THE OBSIDIAN FOUNDRY", _mono_font, 15, Color(0.90, 0.88, 0.82))
	_add_credit_line("L4  ·  THE OSSUARY SPIRE", _mono_font, 15, Color(0.90, 0.88, 0.82))
	_add_credit_line("L5  ·  THE THRONE OF ASH & IRON", _mono_font, 15, Color(1.0, 0.80, 0.36))
	_add_credit_spacer(28)

	_add_credit_line("CAST OF FOES", _serif_font, 22, Color(1.0, 0.38, 0.30))
	for foe in [
		"SECURITY TROOPER  ·  CORRUPTED GARRISON",
		"CULTIST ACOLYTE  ·  HERALD OF THE BREACH",
		"SKELETON WARRIOR  ·  ASHEN LEGION",
		"HELLHOUND  ·  CINDER PACK",
		"FLAME IMP  ·  FOUNDRY SPAWN",
		"BONE ARCHER  ·  CATACOMB WATCH",
		"IRON BRUTE  ·  FORGE JUGGERNAUT",
		"CRYPT WARDEN  ·  KEEPER OF THE GATE",
		"PIT FIEND  ·  LORD OF THE DEEP",
		"MALAKOR THE ASH-CROWNED  ·  SOVEREIGN OF IRON",
	]:
		_add_credit_line(foe, _mono_font, 14, Color(0.88, 0.84, 0.78))
	_add_credit_spacer(28)

	_add_credit_line("THE ARSENAL", _serif_font, 22, Color(0.68, 0.86, 1.0))
	for w in [
		"IRON FLANGED MACE",
		"SIX-SHOT REVOLVER",
		"TRENCH SHOTGUN",
		"HEAVY CROSSBOW",
		"SIEGE MORTAR",
		"ROTARY MACHINE GUN",
		"ASTRAL STAFF",
	]:
		_add_credit_line(w, _mono_font, 14, Color(0.86, 0.88, 0.92))
	_add_credit_spacer(28)

	_add_credit_line("CRAFTED FOR THE OLD-SCHOOL FPS SPIRIT", _serif_font, 20, Color(1.0, 0.82, 0.36))
	_add_credit_line("POWERED BY GODOT ENGINE 4  ·  SDFGI & PBR LIGHTING", _mono_font, 14, Color(0.80, 0.78, 0.76))
	_add_credit_line("ADAPTIVE COMBAT SCORE  ·  3D LEVEL EDITOR  ·  CRUCIBLE ARENA", _mono_font, 14, Color(0.80, 0.78, 0.76))
	_add_credit_spacer(36)

	var tot_s := int(MenuUI.campaign_elapsed)
	_add_credit_line("YOUR FINAL RECORD", _serif_font, 22, Color(1.0, 0.84, 0.34))
	_add_credit_line("SLAIN: %d / %d   ·   SECRETS: %d / %d   ·   TIME: %02d:%02d" % [
		MenuUI.campaign_kills, maxi(MenuUI.campaign_kills, MenuUI.campaign_total_enemies),
		MenuUI.campaign_secrets, maxi(1, MenuUI.campaign_total_secrets),
		tot_s / 60, tot_s % 60
	], _mono_font, 15, Color(0.95, 0.92, 0.84))
	_add_credit_spacer(44)

	_credits_final_lbl = _add_credit_line("THANK YOU FOR PLAYING, SLAYER.", _serif_font, 30, Color(1.0, 0.84, 0.34))
	_add_credit_line("TRY CRUCIBLE ARENA OR NIGHTMARE DIFFICULTY NEXT!", _narrow_font, 16, Color(0.95, 0.62, 0.28))

	# Bottom bar with return button
	var bar_bg := PanelContainer.new()
	bar_bg.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar_bg.offset_top = -64.0
	bar_bg.add_theme_stylebox_override("panel", _make_frame_style(Color(0.04, 0.035, 0.055, 0.86), Color(0.68, 0.52, 0.24, 0.75), 1, 12))
	_content_holder.add_child(bar_bg)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	bar_bg.add_child(foot)

	_countdown_lbl = Label.new()
	_countdown_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_countdown_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown_lbl.text = "ROLLING CREDITS...   [SPACE: FAST-FORWARD  |  ESC: MAIN MENU]"
	_style_label(_countdown_lbl, _mono_font, 14, Color(0.84, 0.80, 0.72))
	foot.add_child(_countdown_lbl)

	_menu_btn = _make_retro_button("RETURN TO MAIN MENU", Color(1.0, 0.84, 0.34))
	_menu_btn.pressed.connect(_emit_return_to_menu)
	foot.add_child(_menu_btn)


func _add_credit_line(txt: String, fnt: Font, sz: int, col: Color) -> Label:
	var lbl := Label.new()
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.text = txt
	_style_label(lbl, fnt, sz, col)
	_credits_vbox.add_child(lbl)
	return lbl


func _add_credit_spacer(h: float) -> void:
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, h)
	_credits_vbox.add_child(sp)


func _process(delta: float) -> void:
	if phase == Phase.IDLE:
		return
	_phase_t += delta

	match phase:
		Phase.STATS, Phase.ENDING_STATS:
			_tick_stats_phase()
		Phase.LOADING:
			_tick_loading_phase()
		Phase.ENDING_EPILOGUE:
			_tick_epilogue_phase()
		Phase.ENDING_CREDITS:
			_tick_credits_phase(delta)


func _tick_stats_phase() -> void:
	var kills := int(_stats.get("kills", 0))
	var total := maxi(1, int(_stats.get("total_enemies", 1)))
	var secret_found := bool(_stats.get("secret_found", false))
	var urns := int(_stats.get("urns_broken", 0))
	var total_urns := maxi(1, int(_stats.get("total_urns", 10)))
	var elapsed := float(_stats.get("elapsed", 0.0))
	var par_sec := float(_stats.get("par_sec", 180.0))
	var rank_str := String(_stats.get("rank", "A"))

	# Classic DOOM sequential rolling tally over 3.0s
	var roll_t := _phase_t if not _tally_done else 4.0
	var k_p := clampf(roll_t / 1.1, 0.0, 1.0)
	var s_p := clampf((roll_t - 1.1) / 0.55, 0.0, 1.0)
	var u_p := clampf((roll_t - 1.65) / 0.75, 0.0, 1.0)
	var t_p := clampf((roll_t - 2.40) / 0.55, 0.0, 1.0)

	var cur_k := int(roundf(float(kills) * k_p))
	var cur_kpct := int(roundf(100.0 * float(cur_k) / float(total)))
	if _lbl_kills:
		_lbl_kills.text = "%3d%%   (%d / %d)" % [cur_kpct, cur_k, total]

	var cur_s := (1 if (secret_found and s_p >= 0.95) else 0)
	if _lbl_secrets:
		_lbl_secrets.text = "%3d%%   (%d / 1)" % [100 if cur_s == 1 else 0, cur_s]

	var cur_u := int(roundf(float(urns) * u_p))
	var cur_upct := int(roundf(100.0 * float(cur_u) / float(total_urns)))
	if _lbl_urns:
		_lbl_urns.text = "%3d%%   (%d / %d)" % [cur_upct, cur_u, total_urns]

	var cur_el := int(roundf(elapsed * t_p))
	var par_i := int(par_sec)
	if _lbl_time:
		_lbl_time.text = "%02d:%02d   (PAR %02d:%02d)" % [cur_el / 60, cur_el % 60, par_i / 60, par_i % 60]

	var camp_i := int(roundf(MenuUI.campaign_elapsed * t_p))
	if _lbl_camp_time:
		_lbl_camp_time.text = "%02d:%02d" % [camp_i / 60, camp_i % 60]

	# Soft retro odometer tick while rolling
	if roll_t < 2.95:
		var step := int(roll_t * 14.0)
		if step != _last_tick_step:
			_last_tick_step = step
			if combat_audio:
				combat_audio.play_2d("casing_clink", 0.04, -14.0)
	else:
		_tally_done = true
		if not _rank_stamped:
			_stamp_rank(rank_str)

	# 10-second auto-advance countdown
	var rem := maxf(0.0, STATS_DURATION - _phase_t)
	if _countdown_bar:
		_countdown_bar.value = (rem / STATS_DURATION) * 100.0
	if _countdown_lbl:
		var secs := int(ceilf(rem))
		if phase == Phase.ENDING_STATS:
			_countdown_lbl.text = "CONTINUING TO EPILOGUE IN %ds...   [SPACE / ENTER: SKIP]" % secs
		else:
			_countdown_lbl.text = "SWITCHING TO LOADING BRIEFING IN %ds...   [SPACE / ENTER: SKIP]" % secs

	if rem <= 0.0:
		if phase == Phase.ENDING_STATS:
			_enter_phase(Phase.ENDING_EPILOGUE)
		else:
			_enter_phase(Phase.LOADING)


func _stamp_rank(rank_str: String) -> void:
	_rank_stamped = true
	if _lbl_rank == null:
		return
	_lbl_rank.text = rank_str
	var col := Color(1.0, 0.86, 0.28)
	if rank_str == "A":
		col = Color(0.42, 0.95, 0.52)
	elif rank_str == "B":
		col = Color(0.48, 0.78, 1.0)
	elif rank_str == "C":
		col = Color(0.86, 0.54, 0.36)
	_lbl_rank.add_theme_color_override("font_color", col)
	if _rank_panel:
		_rank_panel.pivot_offset = _rank_panel.size * 0.5
		_rank_panel.scale = Vector2(1.32, 1.32)
		var tw := create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(_rank_panel, "scale", Vector2(1.0, 1.0), 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if combat_audio:
		combat_audio.play_2d("key_chime", 0.02, -3.0)


func _tick_loading_phase() -> void:
	var prog := clampf(_phase_t / LOADING_DURATION, 0.0, 1.0)
	var rem := maxf(0.0, LOADING_DURATION - _phase_t)
	if _loading_bar:
		_loading_bar.value = prog * 100.0
	if _countdown_lbl:
		_countdown_lbl.text = "LOADING SECTOR  %d%%   ·   AUTO-DEPLOYING IN %ds...   [SPACE: DEPLOY NOW]" % [
			int(roundf(prog * 100.0)), int(ceilf(rem))
		]

	# S4 -> L1 Excavation Lift depth updates
	if _lbl_depth:
		if _phase_t >= 3.2 and _depth_stage < 2:
			_depth_stage = 2
			_lbl_depth.text = "DEPTH -400M  //  ENTERING THE ASHEN CRYPTS"
			_lbl_depth.add_theme_color_override("font_color", Color(1.0, 0.42, 0.16))
			if combat_audio:
				combat_audio.play_2d("key_chime", 0.03, -4.0)
		elif _phase_t >= 1.6 and _depth_stage < 1:
			_depth_stage = 1
			_lbl_depth.text = "EXCAVATION LIFT DESCENDING  //  -280M  —  THERMAL SURGE DETECTED"
			_lbl_depth.add_theme_color_override("font_color", Color(1.0, 0.74, 0.28))

	if _phase_t >= LOADING_DURATION:
		_emit_proceed()


func _tick_epilogue_phase() -> void:
	var target_chars := mini(EPILOGUE_TEXT.length(), int(_phase_t * 36.0))
	if target_chars > _epilogue_chars_shown:
		_epilogue_chars_shown = target_chars
		if _epilogue_lbl:
			_epilogue_lbl.text = EPILOGUE_TEXT.substr(0, _epilogue_chars_shown)
		if _epilogue_chars_shown % 4 == 0 and combat_audio:
			combat_audio.play_2d("casing_clink", 0.05, -17.0)

	if _epilogue_chars_shown >= EPILOGUE_TEXT.length():
		if _epilogue_done_t < 0.0:
			_epilogue_done_t = _phase_t
		var rem := maxf(0.0, EPILOGUE_HOLD_AFTER_TYPE - (_phase_t - _epilogue_done_t))
		if _countdown_lbl:
			_countdown_lbl.text = "ROLLING CREDITS IN %ds...   [SPACE: CONTINUE  |  ESC: MAIN MENU]" % int(ceilf(rem))
		if rem <= 0.0:
			_enter_phase(Phase.ENDING_CREDITS)


func _tick_credits_phase(delta: float) -> void:
	if _credits_vbox == null:
		return
	var speed := 190.0 if Input.is_key_pressed(KEY_SPACE) else 56.0
	var vp_h := get_viewport().get_visible_rect().size.y
	if vp_h < 100.0:
		vp_h = 720.0
	var content_h := _credits_vbox.get_combined_minimum_size().y
	var stop_y := maxf(vp_h * 0.42 - content_h, -content_h + vp_h * 0.55)
	if _credits_scroll_y > stop_y:
		_credits_scroll_y = maxf(stop_y, _credits_scroll_y - speed * delta)
		_credits_vbox.position.y = _credits_scroll_y
	else:
		if _credits_end_t < 0.0:
			_credits_end_t = _phase_t
		var rem := maxf(0.0, CREDITS_HOLD_AFTER_SCROLL - (_phase_t - _credits_end_t))
		if _countdown_lbl:
			_countdown_lbl.text = "RETURNING TO MAIN MENU IN %ds...   [CLICK OR PRESS ENTER]" % int(ceilf(rem))
		if rem <= 0.0:
			_emit_return_to_menu()


func _on_advance_pressed() -> void:
	match phase:
		Phase.STATS:
			if not _tally_done:
				_tally_done = true
				_tick_stats_phase()
			else:
				_enter_phase(Phase.LOADING)
		Phase.LOADING:
			_emit_proceed()
		Phase.ENDING_STATS:
			if not _tally_done:
				_tally_done = true
				_tick_stats_phase()
			else:
				_enter_phase(Phase.ENDING_EPILOGUE)
		Phase.ENDING_EPILOGUE:
			if _epilogue_chars_shown < EPILOGUE_TEXT.length():
				_epilogue_chars_shown = EPILOGUE_TEXT.length()
				if _epilogue_lbl:
					_epilogue_lbl.text = EPILOGUE_TEXT
				_epilogue_done_t = _phase_t
			else:
				_enter_phase(Phase.ENDING_CREDITS)
		Phase.ENDING_CREDITS:
			_emit_return_to_menu()


func _emit_proceed() -> void:
	if _finished_emitted:
		return
	_finished_emitted = true
	phase = Phase.IDLE
	emit_signal("proceed_to_next_level")


func _emit_return_to_menu() -> void:
	if _finished_emitted:
		return
	_finished_emitted = true
	phase = Phase.IDLE
	emit_signal("return_to_menu_requested")


func _input(event: InputEvent) -> void:
	if phase == Phase.IDLE:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_SPACE or kc == KEY_ENTER or kc == KEY_KP_ENTER or kc == KEY_N:
			if phase != Phase.ENDING_CREDITS or _credits_end_t >= 0.0:
				_on_advance_pressed()
				get_viewport().set_input_as_handled()
		elif kc == KEY_ESCAPE and (phase == Phase.ENDING_EPILOGUE or phase == Phase.ENDING_CREDITS or phase == Phase.ENDING_STATS):
			_emit_return_to_menu()
			get_viewport().set_input_as_handled()
