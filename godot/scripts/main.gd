extends Node3D

var dungeon: DungeonBuilder
var player: PlayerExplorer
var audio: AmbientAudio
var combat_audio: CombatAudio
var music: DynamicMusic
var combat: CombatManager
var encounter: EncounterManager
var hazards: DungeonHazards
var hud: CombatHUD
var menu: MenuUI
var transition_ui: LevelTransitionUI

var _world_env: WorldEnvironment
var _dusk_sun: DirectionalLight3D = null
var _weather_particles: GPUParticles3D = null
var _title_cam: Camera3D = null
var _title_orbit_t: float = 0.0
var _lightning_timer: float = 8.5
var _env_is_facility: bool = false
var _env_is_dusk: bool = false
var _last_sector: String = ""
var _last_reverb_state: int = -1
var _shown_facility_log: bool = false
var _editor_active: bool = false


func _ready() -> void:
	Engine.time_scale = 1.0
	MenuUI.load_settings()
	process_mode = Node.PROCESS_MODE_ALWAYS
	if MenuUI.launch_editor_on_load:
		_editor_active = true
		get_tree().paused = false
		var ed := LevelEditor.new()
		ed.setup_initial_map(MenuUI.custom_level_data, MenuUI.custom_level_name)
		ed.test_play_requested.connect(func(mdata: Dictionary, mname: String):
			MenuUI.custom_level_data = mdata
			MenuUI.custom_level_name = mname
			MenuUI.return_to_editor = true
			MenuUI.launch_editor_on_load = false
			MenuUI.has_started_once = true
			get_tree().paused = false
			get_tree().reload_current_scene()
		)
		ed.exit_to_menu_requested.connect(func():
			MenuUI.launch_editor_on_load = false
			MenuUI.return_to_editor = false
			MenuUI.custom_level_data = {}
			MenuUI.custom_level_name = ""
			MenuUI.has_started_once = false
			get_tree().paused = false
			get_tree().reload_current_scene()
		)
		add_child(ed)
		return

	_setup_world_environment()

	audio = AmbientAudio.new()
	add_child(audio)

	combat_audio = CombatAudio.new()
	add_child(combat_audio)

	music = DynamicMusic.new()
	add_child(music)

	dungeon = DungeonBuilder.new()
	dungeon.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(dungeon)
	if MenuUI.crucible_mode:
		dungeon.build_crucible_arena()
	elif not MenuUI.custom_level_data.is_empty():
		dungeon.build_from_dict(MenuUI.custom_level_data, false)
	else:
		dungeon.build_dungeon(MenuUI.floor_depth)

	player = PlayerExplorer.new()
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	player.position = dungeon.player_start
	player.audio = audio
	player.combat_audio = combat_audio
	player.dungeon = dungeon
	add_child(player)

	combat = CombatManager.new()
	combat.process_mode = Node.PROCESS_MODE_PAUSABLE
	combat.player = player
	combat.combat_audio = combat_audio
	add_child(combat)

	encounter = EncounterManager.new()
	encounter.process_mode = Node.PROCESS_MODE_PAUSABLE
	encounter.dungeon = dungeon
	encounter.player = player
	encounter.combat_manager = combat
	encounter.combat_audio = combat_audio
	add_child(encounter)
	combat.encounter_manager = encounter

	hazards = DungeonHazards.new()
	hazards.process_mode = Node.PROCESS_MODE_PAUSABLE
	hazards.dungeon = dungeon
	hazards.player = player
	hazards.combat_manager = combat
	hazards.combat_audio = combat_audio
	hazards.encounter_manager = encounter
	add_child(hazards)

	hud = CombatHUD.new()
	hud.player = player
	hud.dungeon = dungeon
	hud.encounter = encounter
	add_child(hud)

	menu = MenuUI.new()
	menu.restart_requested.connect(func(): get_tree().reload_current_scene())
	menu.level_selected.connect(func(lvl: int):
		MenuUI.crucible_mode = false
		MenuUI.custom_level_data = {}
		MenuUI.custom_level_name = ""
		MenuUI.return_to_editor = false
		MenuUI.has_started_once = true
		MenuUI.sync_weapons_for_level(lvl)
		get_tree().paused = false
		get_tree().reload_current_scene()
	)
	menu.crucible_requested.connect(func():
		MenuUI.crucible_mode = true
		MenuUI.custom_level_data = {}
		MenuUI.custom_level_name = ""
		MenuUI.return_to_editor = false
		MenuUI.has_started_once = true
		MenuUI.clear_carry_state()
		if MenuUI.crucible_mutator == 1:
			MenuUI.unlocked_weapons = {0: true}
		else:
			MenuUI.unlocked_weapons = {0: true, 1: true, 2: true, 3: true, 4: true, 5: true, 6: true}
		get_tree().paused = false
		get_tree().reload_current_scene()
	)
	menu.custom_level_selected.connect(func(fname: String):
		var loaded := LevelStorage.load_level(fname)
		if not loaded.is_empty():
			MenuUI.clear_carry_state()
			MenuUI.custom_level_data = loaded
			MenuUI.custom_level_name = fname
			MenuUI.return_to_editor = false
			MenuUI.has_started_once = true
			get_tree().paused = false
			get_tree().reload_current_scene()
	)
	menu.editor_requested.connect(func():
		MenuUI.launch_editor_on_load = true
		get_tree().paused = false
		get_tree().reload_current_scene()
	)
	menu.settings_changed.connect(_apply_graphics_settings)
	add_child(menu)

	transition_ui = LevelTransitionUI.new()
	transition_ui.combat_audio = combat_audio
	transition_ui.ambient_audio = audio
	transition_ui.proceed_to_next_level.connect(func():
		MenuUI.save_carry_state(player)
		MenuUI.floor_depth += 1
		get_tree().paused = false
		get_tree().reload_current_scene()
	)
	transition_ui.return_to_menu_requested.connect(func():
		MenuUI.crucible_mode = false
		MenuUI.custom_level_data = {}
		MenuUI.custom_level_name = ""
		MenuUI.return_to_editor = false
		MenuUI.floor_depth = MenuUI.MIN_LEVEL
		MenuUI.reset_campaign_weapons()
		MenuUI.has_started_once = false
		get_tree().paused = false
		get_tree().reload_current_scene()
	)
	add_child(transition_ui)

	# Wire signals
	player.interact_requested.connect(_on_interact)
	player.weapon_fired.connect(combat.handle_player_weapon_fire)
	player.weapon_alt_fired.connect(combat.handle_player_alt_fire)
	player.parry_landed.connect(func():
		hud.show_banner("IRON PARRY! (+12 ARMOR)", 1.35)
		hud.trigger_parry_flash()
	)
	player.stats_changed.connect(hud.refresh_stats)
	player.player_damaged.connect(hud.trigger_damage_flash)
	player.player_died.connect(_on_player_died)

	combat.enemy_hit_confirmed.connect(func(is_kill: bool, is_crit: bool):
		hud.trigger_hitmarker(is_kill, is_crit, combat.last_hit_was_glance)
		if is_kill and player:
			player.add_momentum(22.0 if is_crit else 15.0, player.active_weapon)
			if combat_audio and not is_crit:
				combat_audio.play_2d("headshot_crunch", 0.08, -6.5)
		elif is_crit and player:
			player.add_momentum(6.0)
	)

	encounter.banner_requested.connect(hud.show_banner)
	encounter.boss_hp_updated.connect(hud.update_boss_bar)
	encounter.kill_count_changed.connect(hud.set_kill_count)
	encounter.victory_achieved.connect(_on_victory)

	encounter.populate_dungeon()
	if MenuUI.crucible_mode:
		encounter.start_crucible_waves()
	hazards.populate()
	_setup_atmospheric_particles()
	if _weather_particles:
		_weather_particles.process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_title_diorama_camera()
	hud.refresh_stats()
	var meta := DungeonBuilder.get_level_meta(MenuUI.floor_depth)
	if not MenuUI.custom_level_data.is_empty():
		var hint_s := "  (F5: Return to Editor)" if MenuUI.return_to_editor else ""
		hud.show_banner("CUSTOM LEVEL — %s%s" % [dungeon.get_level_title().to_upper(), hint_s], 3.4)
	elif dungeon.is_facility_theme():
		hud.show_banner("%s — %s" % [String(meta.episode), dungeon.get_level_title().to_upper()], 3.6)
	else:
		hud.show_banner("LEVEL %d / 5 — %s" % [MenuUI.floor_depth, dungeon.get_level_title().to_upper()], 3.4)


func _setup_world_environment() -> void:
	var we := WorldEnvironment.new()
	_world_env = we
	var env := Environment.new()
	var is_fac := (String(MenuUI.custom_level_data.get("theme", "dungeon")) == "facility") if not MenuUI.custom_level_data.is_empty() else DungeonBuilder.is_level_facility(MenuUI.floor_depth)
	var meta_env := DungeonBuilder.get_level_meta(MenuUI.floor_depth)
	var is_dusk_storm := MenuUI.custom_level_data.is_empty() and bool(meta_env.get("dusk_storm", false))
	_env_is_facility = is_fac
	_env_is_dusk = is_dusk_storm
	if is_fac and is_dusk_storm:
		# S0: Stormy Dusk exterior atmosphere — bruised twilight sky, heavy drifting fog, bright floodlight beams
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.045, 0.055, 0.105)
		sky_mat.sky_horizon_color = Color(0.24, 0.19, 0.24)
		sky_mat.ground_bottom_color = Color(0.04, 0.045, 0.06)
		sky_mat.ground_horizon_color = Color(0.14, 0.14, 0.18)
		sky_mat.sun_angle_max = 18.0
		var sky := Sky.new()
		sky.sky_material = sky_mat
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.24, 0.27, 0.36)
		env.ambient_light_energy = 0.20
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.tonemap_exposure = 0.96
		env.tonemap_white = 5.5
		env.adjustment_enabled = true
		env.adjustment_brightness = 0.96
		env.adjustment_contrast = 1.04
		env.adjustment_saturation = 0.88
		env.ssao_enabled = true
		env.ssao_radius = 1.4
		env.ssao_intensity = 1.75
		env.glow_enabled = true
		env.glow_intensity = 0.42
		env.glow_strength = 0.72
		env.glow_bloom = 0.10
		env.glow_hdr_threshold = 1.15
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.022
		env.volumetric_fog_albedo = Color(0.28, 0.31, 0.38)
		env.volumetric_fog_emission = Color(0.012, 0.014, 0.022)
		env.volumetric_fog_anisotropy = 0.62
		env.volumetric_fog_length = 48.0
		we.environment = env
		add_child(we)
		_apply_graphics_settings()

		var dusk_sun := DirectionalLight3D.new()
		dusk_sun.light_color = Color(0.58, 0.64, 0.82)
		dusk_sun.light_energy = 0.34
		dusk_sun.shadow_enabled = true
		dusk_sun.shadow_opacity = 0.88
		dusk_sun.rotation_degrees = Vector3(-22.0, -38.0, 0.0)
		add_child(dusk_sun)
		_dusk_sun = dusk_sun
		return
	if is_fac:
		# Grounded overcast industrial daylight sky + balanced directional sun for surface facility levels
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.24, 0.30, 0.38)
		sky_mat.sky_horizon_color = Color(0.48, 0.52, 0.56)
		sky_mat.ground_bottom_color = Color(0.14, 0.15, 0.16)
		sky_mat.ground_horizon_color = Color(0.38, 0.41, 0.44)
		sky_mat.sun_angle_max = 22.0
		var sky := Sky.new()
		sky.sky_material = sky_mat
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.56, 0.59, 0.63)
		env.ambient_light_energy = 0.28
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.tonemap_exposure = 0.90
		env.tonemap_white = 6.0
		env.adjustment_enabled = true
		env.adjustment_brightness = 0.98
		env.adjustment_contrast = 0.95
		env.adjustment_saturation = 0.90
		env.ssao_enabled = true
		env.ssao_radius = 1.35
		env.ssao_intensity = 1.65
		env.glow_enabled = true
		env.glow_intensity = 0.28
		env.glow_strength = 0.55
		env.glow_bloom = 0.04
		env.glow_hdr_threshold = 1.35
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0022
		env.volumetric_fog_albedo = Color(0.58, 0.61, 0.64)
		env.volumetric_fog_emission = Color(0.006, 0.008, 0.010)
		env.volumetric_fog_length = 72.0
		we.environment = env
		add_child(we)
		_apply_graphics_settings()

		var sun := DirectionalLight3D.new()
		sun.light_color = Color(0.95, 0.92, 0.87)
		sun.light_energy = 1.05
		sun.shadow_enabled = true
		sun.shadow_opacity = 0.85
		sun.rotation_degrees = Vector3(-52.0, -32.0, 0.0)
		add_child(sun)
		return

	env.background_mode = Environment.BG_COLOR
	# Distinct per-level atmospheric color grading (Levels 1-5)
	var bg_pal := [
		Color(0.018, 0.015, 0.026), # L1 Ashen Crypts
		Color(0.012, 0.026, 0.020), # L2 Sunken Catacombs
		Color(0.032, 0.014, 0.010), # L3 Obsidian Foundry
		Color(0.022, 0.014, 0.034), # L4 Ossuary Spire
		Color(0.038, 0.010, 0.014), # L5 Throne of Ash & Iron
	]
	var amb_pal := [
		Color(0.26, 0.28, 0.36),
		Color(0.22, 0.34, 0.28),
		Color(0.36, 0.22, 0.18),
		Color(0.30, 0.22, 0.40),
		Color(0.38, 0.18, 0.20),
	]
	var li := clampi(MenuUI.floor_depth - 1, 0, 4)
	env.background_color = bg_pal[li]

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = amb_pal[li]
	env.ambient_light_energy = 0.58

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.15

	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.35
	env.ssil_enabled = true
	env.ssil_intensity = 1.10

	env.glow_enabled = true
	env.glow_intensity = 0.68
	env.glow_strength = 0.88
	env.glow_bloom = 0.18
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_hdr_threshold = 1.05

	var fog_density := [0.011, 0.012, 0.014, 0.014, 0.017]
	var fog_albedo := [
		Color(0.36, 0.34, 0.42), # L1 Ashen Crypts (restrained slate)
		Color(0.28, 0.40, 0.36), # L2 Sunken Catacombs (damp mist)
		Color(0.50, 0.28, 0.20), # L3 Obsidian Foundry (ember haze)
		Color(0.40, 0.26, 0.48), # L4 Ossuary Spire (occult violet)
		Color(0.58, 0.18, 0.14), # L5 Throne of Ash & Iron (deep crimson-amber hellscape)
	]
	var fog_em_mult := [1.10, 1.15, 1.35, 1.30, 1.85]

	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = fog_density[li]
	env.volumetric_fog_albedo = fog_albedo[li]
	env.volumetric_fog_emission = bg_pal[li] * fog_em_mult[li]
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_length = 56.0

	we.environment = env
	add_child(we)
	_apply_graphics_settings()


func _apply_graphics_settings() -> void:
	if _world_env == null or _world_env.environment == null:
		return
	var env := _world_env.environment
	var is_headless := (DisplayServer.get_name() == "headless")
	var use_sdfgi := MenuUI.sdfgi_enabled and not is_headless
	env.sdfgi_enabled = use_sdfgi
	if use_sdfgi:
		env.sdfgi_use_occlusion = true
		env.sdfgi_read_sky_light = _env_is_facility
		env.sdfgi_bounce_feedback = 0.55
		env.sdfgi_cascades = 4
		env.sdfgi_min_cell_size = 0.25
		env.sdfgi_energy = 1.05
		env.sdfgi_normal_bias = 1.1
		env.sdfgi_probe_bias = 1.1
	env.ssr_enabled = MenuUI.ssr_enabled and not is_headless
	if env.ssr_enabled:
		env.ssr_max_steps = 48
		env.ssr_fade_in = 0.15
		env.ssr_fade_out = 2.0
		env.ssr_depth_tolerance = 0.2
	# Lower flat ambient fill when real-time SDFGI bounce lighting is active so shadows & pools of light stay rich
	if _env_is_facility and _env_is_dusk:
		env.ambient_light_energy = 0.18 if use_sdfgi else 0.30
	elif _env_is_facility:
		env.ambient_light_energy = 0.26 if use_sdfgi else 0.44
	else:
		env.ambient_light_energy = 0.30 if use_sdfgi else 0.58


func _on_interact(p_pos: Vector3) -> void:
	var res := dungeon.try_interact(p_pos, player.has_iron_key or player.god_mode)
	if res == "EXIT_SWITCH_ACTIVATED":
		if combat_audio:
			combat_audio.play_2d("key_chime", 0.02, 0.0)
		player.victory = true
		if DisplayServer.get_name() != "headless":
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		_on_victory()
		return
	if not res.is_empty():
		hud.show_banner(res, 3.0)
		if res.contains("LOCKED") or res.contains("SEALED") or res.contains("UNPOWERED"):
			if combat_audio:
				combat_audio.play_2d("gate_locked", 0.06, -2.0)
		elif res.contains("POWER RESTORED"):
			if combat_audio:
				combat_audio.play_2d("key_chime", 0.04, -1.0)
			if audio:
				audio.play_stone_grind()
		elif audio:
			audio.play_stone_grind()


func _on_player_died() -> void:
	hud.show_end_screen(false, encounter.kills, encounter.total_enemies, hazards.urns_broken, hazards.total_urns, dungeon.secret_open)


func _on_victory() -> void:
	if DisplayServer.get_name() == "headless" or (dungeon and dungeon.custom_map_mode) or MenuUI.crucible_mode or transition_ui == null:
		hud.show_end_screen(true, encounter.kills, encounter.total_enemies, hazards.urns_broken, hazards.total_urns, dungeon.secret_open)
		return
	MenuUI.record_level_completion(encounter.kills, encounter.total_enemies, dungeon.secret_open, hazards.urns_broken, hazards.total_urns)
	var par_s := 180.0 if (dungeon and dungeon.is_facility_theme()) else 240.0
	var stats := {
		"level": MenuUI.floor_depth,
		"level_title": dungeon.get_level_title() if dungeon else "",
		"kills": encounter.kills,
		"total_enemies": encounter.total_enemies,
		"secret_found": dungeon.secret_open,
		"urns_broken": hazards.urns_broken,
		"total_urns": hazards.total_urns,
		"elapsed": hud._elapsed if hud else 0.0,
		"par_sec": par_s,
		"rank": hud.compute_level_rank(encounter.kills, encounter.total_enemies, dungeon.secret_open) if hud else "A",
	}
	if hud:
		hud.visible = false
	if MenuUI.floor_depth >= MenuUI.MAX_LEVELS:
		transition_ui.start_campaign_ending(stats)
	else:
		transition_ui.start_level_transition(stats, MenuUI.floor_depth + 1)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F12:
		_capture_screenshot()
		get_viewport().set_input_as_handled()


func _capture_screenshot() -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var vp := get_viewport()
	if vp == null:
		return
	var tex := vp.get_texture()
	if tex == null:
		return
	var img := tex.get_image()
	if img == null or img.is_empty():
		return
	var base_dir := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES)
	if base_dir.is_empty():
		base_dir = ProjectSettings.globalize_path("user://")
	var out_dir := base_dir.path_join("CryptsOfAshAndIron")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var dt := Time.get_datetime_dict_from_system()
	var tag := "Editor" if _editor_active else ("Crucible" if MenuUI.crucible_mode else (("S%d" % (MenuUI.floor_depth + 4)) if MenuUI.floor_depth <= 0 else ("L%d" % MenuUI.floor_depth)))
	var fname := "%04d-%02d-%02d_%02d-%02d-%02d_%s.png" % [dt.year, dt.month, dt.day, dt.hour, dt.minute, dt.second, tag]
	var full_path := out_dir.path_join(fname)
	var suffix := 1
	while FileAccess.file_exists(full_path):
		fname = "%04d-%02d-%02d_%02d-%02d-%02d_%s_%d.png" % [dt.year, dt.month, dt.day, dt.hour, dt.minute, dt.second, tag, suffix]
		full_path = out_dir.path_join(fname)
		suffix += 1
	var err := img.save_png(full_path)
	if err != OK:
		push_warning("Screenshot save failed (%d): %s" % [err, full_path])
		return
	print("Screenshot saved: ", full_path)
	_show_screenshot_toast("SCREENSHOT SAVED  →  Pictures/CryptsOfAshAndIron/%s" % fname)


func _show_screenshot_toast(msg: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 40
	add_child(layer)
	# Brief crisp shutter flash
	var flash := ColorRect.new()
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.color = Color(1.0, 1.0, 1.0, 0.22)
	layer.add_child(flash)
	# Compact toast pill at bottom-center
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.offset_left = -360.0
	panel.offset_right = 360.0
	panel.offset_top = -62.0
	panel.offset_bottom = -24.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.10, 0.86)
	sb.border_color = Color(0.86, 0.70, 0.34, 0.85)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	var lbl := Label.new()
	lbl.text = msg
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.92, 0.84))
	panel.add_child(lbl)
	layer.add_child(panel)
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(flash, "color:a", 0.0, 0.16)
	tw.tween_interval(1.6)
	tw.tween_property(panel, "modulate:a", 0.0, 0.35)
	tw.tween_callback(layer.queue_free)


func _unhandled_input(event: InputEvent) -> void:
	if _editor_active or player == null:
		return
	if transition_ui and transition_ui.is_active():
		return
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_F5 and MenuUI.return_to_editor:
			MenuUI.launch_editor_on_load = true
			get_tree().paused = false
			get_tree().reload_current_scene()
			return
		if event.keycode == KEY_ESCAPE and not player.is_dead and not player.victory:
			if menu.is_menu_open:
				menu.close_menu()
			else:
				menu.open_pause()
		elif event.keycode == KEY_TAB:
			hud.toggle_debug()
		elif event.keycode == KEY_ENTER and event.alt_pressed and DisplayServer.get_name() != "headless":
			var cur_m := DisplayServer.window_get_mode()
			var going_fs := (cur_m != DisplayServer.WINDOW_MODE_FULLSCREEN and cur_m != DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
			MenuUI.window_mode = 1 if going_fs else 0
			if menu:
				menu.apply_video_settings(true)
			MenuUI.save_settings()
		elif event.keycode == KEY_F4:
			MenuUI.speedrun_timer_enabled = not MenuUI.speedrun_timer_enabled
			MenuUI.save_settings()
		elif event.keycode == KEY_G and event.ctrl_pressed:
			var on := player.toggle_god_mode()
			hud.show_banner("GOD MODE ENABLED — INVULNERABLE / INF AMMO / ALL DOORS" if on else "GOD MODE DISABLED", 2.6)
		elif (event.keycode == KEY_N or event.keycode == KEY_ENTER) and player.victory and MenuUI.floor_depth < MenuUI.MAX_LEVELS:
			MenuUI.save_carry_state(player)
			if MenuUI.floor_depth == 0 and DisplayServer.get_name() != "headless":
				_play_excavation_lift_transition()
			else:
				MenuUI.floor_depth += 1
				get_tree().reload_current_scene()
		elif event.keycode == KEY_R and (player.is_dead or player.victory):
			if player.victory:
				MenuUI.floor_depth = MenuUI.MIN_LEVEL
				MenuUI.reset_campaign_weapons()
			get_tree().reload_current_scene()


func _play_excavation_lift_transition() -> void:
	# Dramatic 2.2s physical descent transition from S4 Excavation Power Core into L1 Ashen Crypts
	if audio:
		audio.play_stone_grind()
	if player:
		player.add_screen_shake(0.55)
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.06, 0.14, 0.22, 0.0)
	layer.add_child(bg)
	var title := Label.new()
	title.set_anchors_preset(Control.PRESET_CENTER)
	title.offset_left = -460.0
	title.offset_right = 460.0
	title.offset_top = -50.0
	title.offset_bottom = 50.0
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color(0.72, 0.92, 1.0))
	title.text = "EXCAVATION LIFT DESCENDING  //  -120M\nOUTPOST BLACKSPIRE SEAL BREACHED"
	layer.add_child(title)

	var tw := create_tween()
	tw.tween_property(bg, "color", Color(0.06, 0.12, 0.18, 0.96), 0.55)
	tw.tween_callback(func() -> void:
		title.text = "EXCAVATION LIFT DESCENDING  //  -280M\nTHERMAL SURGE DETECTED BELOW"
		title.add_theme_color_override("font_color", Color(1.0, 0.72, 0.28))
		if player:
			player.add_screen_shake(0.45)
	)
	tw.tween_property(bg, "color", Color(0.18, 0.05, 0.02, 1.0), 0.85)
	tw.tween_callback(func() -> void:
		title.text = "DEPTH -400M  //  ENTERING THE ASHEN CRYPTS"
		title.add_theme_color_override("font_color", Color(1.0, 0.42, 0.14))
	)
	tw.tween_interval(0.75)
	tw.tween_callback(func() -> void:
		MenuUI.floor_depth = 1
		get_tree().reload_current_scene()
	)


func _setup_atmospheric_particles() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var p := GPUParticles3D.new()
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	var qm := QuadMesh.new()
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	sm.albedo_texture = TorchFX.create_soft_particle_tex()

	if _env_is_facility and _env_is_dusk:
		# S0 Stormy Dusk rain streaks
		p.amount = 220
		p.lifetime = 0.72
		pm.emission_box_extents = Vector3(13.0, 1.0, 13.0)
		pm.direction = Vector3(0.22, -1.0, 0.14)
		pm.spread = 4.0
		pm.gravity = Vector3(1.5, -18.0, 1.0)
		pm.initial_velocity_min = 14.0
		pm.initial_velocity_max = 18.0
		pm.color = Color(0.68, 0.78, 0.92, 0.38)
		qm.size = Vector2(0.025, 0.42)
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	elif not _env_is_facility:
		# Crypts: drifting ash embers (L3/L5) or atmospheric backlit dust motes (L1/L2/L4)
		var is_ember := (MenuUI.floor_depth == 3 or MenuUI.floor_depth == 5)
		p.amount = 110
		p.lifetime = 4.2
		pm.emission_box_extents = Vector3(11.0, 3.2, 11.0)
		pm.direction = Vector3(0.0, 1.0 if is_ember else -0.2, 0.0)
		pm.spread = 85.0
		pm.gravity = Vector3(0.0, 0.25 if is_ember else -0.08, 0.0)
		pm.initial_velocity_min = 0.15
		pm.initial_velocity_max = 0.65
		pm.scale_min = 0.04
		pm.scale_max = 0.11
		pm.color = Color(1.0, 0.48, 0.14, 0.85) if is_ember else Color(0.76, 0.74, 0.68, 0.34)
		qm.size = Vector2(0.14, 0.14)
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		if is_ember:
			sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	else:
		p.queue_free()
		return

	qm.material = sm
	p.process_material = pm
	p.draw_pass_1 = qm
	add_child(p)
	_weather_particles = p


func _setup_title_diorama_camera() -> void:
	if dungeon == null:
		return
	_title_cam = Camera3D.new()
	_title_cam.fov = 66.0
	_title_cam.near = 0.05
	_title_cam.far = 120.0
	_title_cam.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_title_cam)
	_update_title_diorama(0.0)


func _update_title_diorama(delta: float) -> void:
	if _title_cam == null or dungeon == null or player == null:
		return
	var in_title := (menu != null and menu.is_menu_open and menu._is_title_mode)
	if in_title:
		_title_orbit_t += delta
		var anchor := dungeon.player_start + Vector3(0.0, 2.35, 0.0)
		var sway := Vector3(sin(_title_orbit_t * 0.35) * 1.45, sin(_title_orbit_t * 0.65) * 0.22, cos(_title_orbit_t * 0.25) * 0.75)
		var look_tgt := anchor + Vector3(sin(_title_orbit_t * 0.22) * 3.5, -0.35, -10.5)
		_title_cam.global_position = anchor + sway
		_title_cam.look_at(look_tgt, Vector3.UP)
		if not _title_cam.current:
			_title_cam.current = true
		if hud:
			hud.visible = false
	else:
		if _title_cam.current:
			_title_cam.current = false
			if player.camera:
				player.camera.current = true
		if hud and not hud.visible and (transition_ui == null or not transition_ui.is_active()):
			hud.visible = true


func _process(delta: float) -> void:
	if _editor_active or player == null:
		return
	_update_title_diorama(delta)
	if _weather_particles != null and is_instance_valid(_weather_particles):
		var ref_p := _title_cam.global_position if (_title_cam and _title_cam.current) else player.global_position
		if _env_is_dusk:
			_weather_particles.global_position = ref_p + Vector3(0.0, 7.5, 0.0)
			_weather_particles.emitting = dungeon.is_open_sky_at(player.global_position)
			_lightning_timer -= delta
			if _lightning_timer <= 0.0 and _dusk_sun != null:
				_lightning_timer = randf_range(9.5, 17.0)
				var tw := create_tween()
				tw.tween_property(_dusk_sun, "light_energy", 2.6, 0.05)
				tw.tween_property(_dusk_sun, "light_energy", 0.42, 0.10)
				tw.tween_property(_dusk_sun, "light_energy", 1.85, 0.05)
				tw.tween_property(_dusk_sun, "light_energy", 0.34, 0.35)
				if combat_audio:
					tw.tween_callback(func(): combat_audio.play_2d("storm_thunder", 0.08, -4.5))
		else:
			_weather_particles.global_position = ref_p + Vector3(0.0, 2.2, 0.0)
	if get_tree().paused:
		return
	var sec := dungeon.get_sector_name_at(player.global_position)
	dungeon.update_veil_lantern(player.global_position, player.is_lantern_on(), delta)
	if sec != _last_sector:
		_last_sector = sec
		hud.set_sector_name(sec)
		if dungeon.is_facility_theme() and sec == "Security Checkpoint" and not _shown_facility_log:
			_shown_facility_log = true
			hud.show_banner("SECURITY LOG: CONTAINMENT FAILURE IN SUB-LEVEL B — ARM YOURSELF & REACH THE LIFT", 4.2)
		elif hud._banner_timer <= 0.0:
			hud.show_banner(sec.to_upper(), 2.0)

	# Update dynamic environment reverb when crossing between open-sky courtyards, facility halls, and crypts
	var open_sky_now := dungeon.is_open_sky_at(player.global_position)
	var rev_key := (2 if open_sky_now else 1) if dungeon.is_facility_theme() else 0
	if rev_key != _last_reverb_state:
		_last_reverb_state = rev_key
		AmbientAudio.update_reverb_for_environment(dungeon.is_facility_theme(), open_sky_now)

	# Adaptive combat & Pit Fiend boss music intensity
	if music and encounter:
		var target_i := 0.0
		if encounter.boss_enemy and is_instance_valid(encounter.boss_enemy) and encounter.boss_enemy.state != EnemyBase.State.DORMANT and encounter.boss_enemy.state != EnemyBase.State.DEAD:
			target_i = 1.0
		else:
			for e in encounter.get_living_enemies():
				if e.state != EnemyBase.State.DORMANT and e.global_position.distance_to(player.global_position) < 22.0:
					target_i = 0.58
					break
		music.target_intensity = target_i
