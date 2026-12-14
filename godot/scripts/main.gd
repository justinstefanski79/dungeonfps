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

var _last_sector: String = ""
var _shown_facility_log: bool = false
var _editor_active: bool = false


func _ready() -> void:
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
	if not MenuUI.custom_level_data.is_empty():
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
		MenuUI.custom_level_data = {}
		MenuUI.custom_level_name = ""
		MenuUI.return_to_editor = false
		MenuUI.has_started_once = true
		MenuUI.sync_weapons_for_level(lvl)
		get_tree().paused = false
		get_tree().reload_current_scene()
	)
	menu.custom_level_selected.connect(func(fname: String):
		var loaded := LevelStorage.load_level(fname)
		if not loaded.is_empty():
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
	add_child(menu)

	# Wire signals
	player.interact_requested.connect(_on_interact)
	player.weapon_fired.connect(combat.handle_player_weapon_fire)
	player.stats_changed.connect(hud.refresh_stats)
	player.player_damaged.connect(hud.trigger_damage_flash)
	player.player_died.connect(_on_player_died)

	combat.enemy_hit_confirmed.connect(hud.trigger_hitmarker)

	encounter.banner_requested.connect(hud.show_banner)
	encounter.boss_hp_updated.connect(hud.update_boss_bar)
	encounter.kill_count_changed.connect(hud.set_kill_count)
	encounter.victory_achieved.connect(_on_victory)

	encounter.populate_dungeon()
	hazards.populate()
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
	var env := Environment.new()
	var is_fac := (String(MenuUI.custom_level_data.get("theme", "dungeon")) == "facility") if not MenuUI.custom_level_data.is_empty() else DungeonBuilder.is_level_facility(MenuUI.floor_depth)
	var meta_env := DungeonBuilder.get_level_meta(MenuUI.floor_depth)
	var is_dusk_storm := MenuUI.custom_level_data.is_empty() and bool(meta_env.get("dusk_storm", false))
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
		env.ambient_light_energy = 0.30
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

		var dusk_sun := DirectionalLight3D.new()
		dusk_sun.light_color = Color(0.58, 0.64, 0.82)
		dusk_sun.light_energy = 0.34
		dusk_sun.shadow_enabled = true
		dusk_sun.shadow_opacity = 0.88
		dusk_sun.rotation_degrees = Vector3(-22.0, -38.0, 0.0)
		add_child(dusk_sun)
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
		env.ambient_light_energy = 0.44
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
	hud.show_end_screen(true, encounter.kills, encounter.total_enemies, hazards.urns_broken, hazards.total_urns, dungeon.secret_open)


func _unhandled_input(event: InputEvent) -> void:
	if _editor_active or player == null:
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
		elif event.keycode == KEY_G and event.ctrl_pressed:
			var on := player.toggle_god_mode()
			hud.show_banner("GOD MODE ENABLED — INVULNERABLE / INF AMMO / ALL DOORS" if on else "GOD MODE DISABLED", 2.6)
		elif (event.keycode == KEY_N or event.keycode == KEY_ENTER) and player.victory and MenuUI.floor_depth < MenuUI.MAX_LEVELS:
			MenuUI.floor_depth += 1
			get_tree().reload_current_scene()
		elif event.keycode == KEY_R and (player.is_dead or player.victory):
			if player.victory:
				MenuUI.floor_depth = MenuUI.MIN_LEVEL
				MenuUI.reset_campaign_weapons()
			get_tree().reload_current_scene()


func _process(_delta: float) -> void:
	if _editor_active or player == null or get_tree().paused:
		return
	var sec := dungeon.get_sector_name_at(player.global_position)
	if sec != _last_sector:
		_last_sector = sec
		hud.set_sector_name(sec)
		if dungeon.is_facility_theme() and sec == "Security Checkpoint" and not _shown_facility_log:
			_shown_facility_log = true
			hud.show_banner("SECURITY LOG: CONTAINMENT FAILURE IN SUB-LEVEL B — ARM YOURSELF & REACH THE LIFT", 4.2)
		elif hud._banner_timer <= 0.0:
			hud.show_banner(sec.to_upper(), 2.0)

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
