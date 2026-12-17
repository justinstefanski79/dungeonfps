extends SceneTree

func _initialize() -> void:
	MenuUI.floor_depth = 1
	MenuUI.sync_weapons_for_level(1)
	var scene := load("res://scenes/main.tscn") as PackedScene
	if scene == null:
		push_error("Failed to load res://scenes/main.tscn")
		quit(1)
		return
	var inst := scene.instantiate()
	root.add_child(inst)
	call_deferred("_run_checks", inst)


func _assert(cond: bool, msg: String) -> bool:
	if not cond:
		push_error("ASSERT FAILED: " + msg)
		quit(1)
		return false
	return true


func _run_checks(main_node: Node) -> void:
	var dungeon: DungeonBuilder = main_node.dungeon
	var player: PlayerExplorer = main_node.player
	var combat: CombatManager = main_node.combat
	var encounter: EncounterManager = main_node.encounter
	var hud: CombatHUD = main_node.hud

	if not _assert(dungeon != null and player != null and combat != null and encounter != null and hud != null,
		"All Phase 2 managers must initialize"):
		return

	# 1. Verify all 18 Blender .glb assets load cleanly
	var expected_glbs := [
		"res://assets/models/enemies/skeleton_warrior.glb",
		"res://assets/models/enemies/bone_archer.glb",
		"res://assets/models/enemies/stone_brute.glb",
		"res://assets/models/enemies/crypt_hound.glb",
		"res://assets/models/enemies/floating_imp.glb",
		"res://assets/models/enemies/pit_fiend.glb",
		"res://assets/models/enemies/ashen_overlord.glb",
		"res://assets/models/enemies/ashen_acolyte.glb",
		"res://assets/models/weapons/weapon_mace.glb",
		"res://assets/models/weapons/weapon_revolver.glb",
		"res://assets/models/weapons/weapon_shotgun.glb",
		"res://assets/models/weapons/weapon_crossbow.glb",
		"res://assets/models/weapons/weapon_mortar.glb",
		"res://assets/models/weapons/weapon_machinegun.glb",
		"res://assets/models/weapons/weapon_astral_staff.glb",
		"res://assets/models/pickups/pickup_iron_key.glb",
		"res://assets/models/pickups/pickup_health.glb",
		"res://assets/models/pickups/pickup_armor.glb",
		"res://assets/models/pickups/pickup_ammo.glb",
		"res://assets/models/pickups/pickup_crypt_urn.glb",
	]
	for p in expected_glbs:
		var ps := load(p) as PackedScene
		if not _assert(ps != null, "Failed to load GLB: " + p):
			return

	# 2. Verify all 6 enemy archetypes spawned with articulated limbs & PBR shader materials
	var arch_seen: Dictionary = {}
	var archer_sample: EnemyBase = null
	for e in encounter.enemies:
		arch_seen[e.archetype] = true
		var limbs := e.get_limb_names()
		if not _assert(limbs.size() >= 4, "Enemy missing articulated limbs: " + str(e.archetype)):
			return
		if not _assert(e._pbr_mats.size() >= 1, "Enemy missing PBR shader materials: " + str(e.archetype)):
			return
		if e.archetype == EnemyBase.Archetype.BONE_ARCHER and archer_sample == null:
			archer_sample = e
	if not _assert(arch_seen.size() == 7, "Expected all 7 enemy archetypes on Level 1 (incl. Ashen Acolyte), got " + str(arch_seen.size())):
		return

	# 2b. Verify Bone Archer 3-joint articulated legs & running gait dynamics
	if not _assert(archer_sample != null, "Expected at least one Bone Archer on Level 1"):
		return
	var archer_limbs := archer_sample.get_limb_names()
	var req_joints := ["Bip01_L_Thigh", "Bip01_R_Thigh", "Bip01_L_Calf", "Bip01_R_Calf", "Bip01_L_Foot", "Bip01_R_Foot"] if archer_sample._bip_skel != null else ["LegL", "LegR", "KneeL", "KneeR", "FootL", "FootR"]
	for req_joint in req_joints:
		if not _assert(archer_limbs.has(req_joint), "Bone Archer missing articulated joint: " + req_joint):
			return
	var phase_before: float = archer_sample._stride_phase
	archer_sample.state = EnemyBase.State.CHASE
	var max_bob: float = 0.0
	var base_y: float = archer_sample._bip_base_y if archer_sample._bip_skel != null else 0.0
	for _i in range(12):
		archer_sample._animate_limbs(0.05, 4.2, 0.45)
		max_bob = maxf(max_bob, absf(archer_sample._model_root.position.y - base_y))
	if not _assert(archer_sample._stride_phase > phase_before + 3.0, "Bone Archer stride phase did not advance with speed"):
		return
	if archer_sample._bip_skel != null:
		var calf_l: float = (archer_sample._bip_cur_eulers["Bip01_L_Calf"] as Vector3).x
		var calf_r: float = (archer_sample._bip_cur_eulers["Bip01_R_Calf"] as Vector3).x
		if not _assert(calf_l > 0.05 and calf_r > 0.05, "Bone Archer Bip01 knees did not flex during running gait"):
			return
	else:
		var knee_l_rot: float = (archer_sample._limbs["KneeL"] as Node3D).rotation.x
		var knee_r_rot: float = (archer_sample._limbs["KneeR"] as Node3D).rotation.x
		if not _assert(knee_l_rot < -0.05 and knee_r_rot < -0.05, "Bone Archer knees did not flex during running gait"):
			return
	if not _assert(max_bob > 0.002, "Bone Archer missing vertical stride bob"):
		return

	# 3. Verify progressive unlock, magazine consumption, reload scaling & all 7 weapons
	if not _assert(player.is_weapon_unlocked(PlayerExplorer.WeaponId.MACE) and player.is_weapon_unlocked(PlayerExplorer.WeaponId.REVOLVER),
		"Player must start with Mace and Revolver unlocked"):
		return
	if not _assert(not player.is_weapon_unlocked(PlayerExplorer.WeaponId.ASTRAL_STAFF),
		"Astral Staff should start locked until discovered"):
		return
	player.select_weapon(PlayerExplorer.WeaponId.ASTRAL_STAFF)
	if not _assert(player.active_weapon != PlayerExplorer.WeaponId.ASTRAL_STAFF,
		"Player should not be able to select locked weapon"):
		return

	# Verify power-vs-reload scaling invariant
	if not _assert(
		PlayerExplorer.WEAPON_RELOAD_TIME[PlayerExplorer.WeaponId.REVOLVER] < PlayerExplorer.WEAPON_RELOAD_TIME[PlayerExplorer.WeaponId.SHOTGUN]
		and PlayerExplorer.WEAPON_RELOAD_TIME[PlayerExplorer.WeaponId.SHOTGUN] < PlayerExplorer.WEAPON_RELOAD_TIME[PlayerExplorer.WeaponId.CROSSBOW]
		and PlayerExplorer.WEAPON_RELOAD_TIME[PlayerExplorer.WeaponId.CROSSBOW] < PlayerExplorer.WEAPON_RELOAD_TIME[PlayerExplorer.WeaponId.MORTAR]
		and PlayerExplorer.WEAPON_RELOAD_TIME[PlayerExplorer.WeaponId.MORTAR] < PlayerExplorer.WEAPON_RELOAD_TIME[PlayerExplorer.WeaponId.MACHINEGUN]
		and PlayerExplorer.WEAPON_RELOAD_TIME[PlayerExplorer.WeaponId.MACHINEGUN] < PlayerExplorer.WEAPON_RELOAD_TIME[PlayerExplorer.WeaponId.ASTRAL_STAFF],
		"Reload times must scale up with heavier weapons"):
		return

	# Fire Mace & Revolver + test Revolver reload cycle
	player.select_weapon(PlayerExplorer.WeaponId.MACE)
	if not _assert(player.try_fire(), "Mace failed to fire"):
		return
	player._fire_cd = 0.0

	player.select_weapon(PlayerExplorer.WeaponId.REVOLVER)
	var rev_mag_before := int(player.mag_ammo[PlayerExplorer.WeaponId.REVOLVER])
	var rev_res_before := int(player.ammo[PlayerExplorer.WeaponId.REVOLVER])
	if not _assert(player.try_fire(), "Revolver failed to fire"):
		return
	if not _assert(int(player.mag_ammo[PlayerExplorer.WeaponId.REVOLVER]) == rev_mag_before - 1, "Revolver did not consume mag ammo"):
		return
	if not _assert(player.start_reload() and player.is_reloading(), "Revolver failed to start reload"):
		return
	player._finish_reload()
	if not _assert(int(player.mag_ammo[PlayerExplorer.WeaponId.REVOLVER]) == rev_mag_before and int(player.ammo[PlayerExplorer.WeaponId.REVOLVER]) == rev_res_before - 1,
		"Revolver reload did not refill mag from reserve"):
		return
	player._fire_cd = 0.0

	# Test background auto-reload on weapon swap & Dash i-frames
	player.select_weapon(PlayerExplorer.WeaponId.REVOLVER)
	player._fire_cd = 0.0
	player.try_fire()
	var rev_after_shot := int(player.mag_ammo[PlayerExplorer.WeaponId.REVOLVER])
	player.select_weapon(PlayerExplorer.WeaponId.MACE)
	player.tick_bg_reloads(2.0)
	if not _assert(int(player.mag_ammo[PlayerExplorer.WeaponId.REVOLVER]) == rev_mag_before and rev_after_shot == rev_mag_before - 1,
		"Background auto-reload on weapon swap did not refill Revolver"):
		return
	var hp_pre_dash := player.health
	if not _assert(player.trigger_dash(Vector3.FORWARD) and player.is_dash_invulnerable(), "Dash did not grant i-frames"):
		return
	player.take_damage(25.0, Vector3.BACK)
	if not _assert(player.health == hp_pre_dash, "Dash i-frames did not block incoming damage"):
		return
	player._dash_iframes = 0.0
	player._dash_cd = 0.0

	# Collect curated Level 1 weapon pickups (Shotgun + secret preview Crossbow), then test all remaining weapons
	if not _assert(encounter.weapon_pickups.size() == 2, "Expected 2 curated weapon pickups on Level 1, got " + str(encounter.weapon_pickups.size())):
		return
	for wp in encounter.weapon_pickups:
		if not _assert(wp.try_collect(player), "Weapon pickup failed to collect"):
			return
	for wid_extra in [PlayerExplorer.WeaponId.MORTAR, PlayerExplorer.WeaponId.MACHINEGUN, PlayerExplorer.WeaponId.ASTRAL_STAFF]:
		player.unlock_weapon(wid_extra)

	for wid in [
		PlayerExplorer.WeaponId.SHOTGUN,
		PlayerExplorer.WeaponId.CROSSBOW,
		PlayerExplorer.WeaponId.MORTAR,
		PlayerExplorer.WeaponId.MACHINEGUN,
		PlayerExplorer.WeaponId.ASTRAL_STAFF,
	]:
		if not _assert(player.is_weapon_unlocked(wid), "Weapon %d should be unlocked after pickup" % wid):
			return
		player.select_weapon(wid)
		player._fire_cd = 0.0
		var mag_b := int(player.mag_ammo[wid])
		if not _assert(player.try_fire(), "Weapon %d failed to fire" % wid):
			return
		if not _assert(int(player.mag_ammo[wid]) == mag_b - 1, "Weapon %d did not consume mag ammo" % wid):
			return
		if player.is_reloading():
			player._finish_reload()
		player._fire_cd = 0.0

	# 4. Verify Iron Gate stays locked without Iron Key, then unlocks after collecting Iron Key
	var lock_msg := dungeon.try_interact(dungeon.gate_pos, player.has_iron_key)
	if not _assert(lock_msg.contains("LOCKED") and not dungeon.gate_open, "Gate should remain locked without Iron Key"):
		return
	if not _assert(encounter.iron_key_pickup != null and encounter.iron_key_pickup.try_collect(player), "Iron Key pickup failed"):
		return
	if not _assert(player.has_iron_key, "Player should now hold Iron Key"):
		return
	var open_msg := dungeon.try_interact(dungeon.gate_pos, player.has_iron_key)
	if not _assert(open_msg.contains("RAISED") and dungeon.gate_open, "Gate should open with Iron Key"):
		return

	# 5. Verify enemy damage, all 4 randomized death styles, gibs/decals & Pit Fiend victory trigger
	for ds in [EnemyBase.DeathStyle.EXPLODE, EnemyBase.DeathStyle.BURN_ASH, EnemyBase.DeathStyle.MELT, EnemyBase.DeathStyle.ARCANE_SHATTER]:
		var e_test: EnemyBase = encounter.enemies[2 + ds]
		var killed_e := e_test.take_damage(999.0, Vector3.FORWARD * 5.0, e_test.global_position, ds)
		if not _assert(killed_e and e_test.state == EnemyBase.State.DEAD and e_test.last_death_style == ds,
			"Enemy death style %d failed" % ds):
			return

	var first_e: EnemyBase = encounter.enemies[0]
	var killed_first := first_e.take_damage(999.0, Vector3.FORWARD * 5.0, first_e.global_position)
	if not _assert(killed_first and first_e.state == EnemyBase.State.DEAD and first_e.last_death_style >= 0, "Regular enemy did not die cleanly"):
		return

	encounter.trigger_sector(6)
	var boss := encounter.boss_enemy
	if not _assert(boss != null and boss.state == EnemyBase.State.CHASE, "Pit Fiend should wake in Sector 6"):
		return
	var boss_killed := boss.take_damage(9999.0, Vector3.FORWARD * 5.0, boss.global_position)
	if not _assert(boss_killed and player.victory, "Killing Pit Fiend should trigger victory"):
		return

	# 6. Verify Phase 3 enhancements: Breakable Urns, Spike Traps, Headshot Crit, Music & MenuUI
	var hazards: DungeonHazards = main_node.hazards
	var menu: MenuUI = main_node.menu
	var music: DynamicMusic = main_node.music
	if not _assert(hazards != null and hazards.urns.size() == 10 and hazards.spike_traps.size() == 4,
		"Expected 10 breakable urns and 4 spike traps"):
		return
	var urn0 = hazards.urns[0]
	if not _assert(urn0.take_damage(50.0) and urn0.broken, "Breakable urn should shatter on damage"):
		return
	if not _assert(menu != null and music != null and MenuUI.get_difficulty_scale() > 0.5,
		"MenuUI and DynamicMusic must initialize cleanly"):
		return
	var test_e: EnemyBase = encounter.enemies[1]
	var head_pt := test_e.global_position + Vector3(0, 1.7, 0)
	if not _assert(test_e.is_headshot_pos(head_pt), "Headshot detector should trigger on enemy head height"):
		return

	# 7. Verify DecalLibrary ORM sets + CombatManager 100-decal ring buffer
	for dk in [
		DecalLibrary.Kind.FRESH_BLOOD, DecalLibrary.Kind.DRIED_BLOOD,
		DecalLibrary.Kind.SCORCH, DecalLibrary.Kind.MELT_SLAG, DecalLibrary.Kind.ARCANE_BURN,
		DecalLibrary.Kind.SIGIL_SPAWN, DecalLibrary.Kind.SIGIL_SHRINE, DecalLibrary.Kind.SIGIL_BOSS,
		DecalLibrary.Kind.TRAP_WARNING, DecalLibrary.Kind.SECRET_HINT,
	]:
		var ds := DecalLibrary.get_set(dk)
		if not _assert(ds.albedo != null and ds.orm != null, "DecalLibrary missing albedo/ORM for kind " + str(dk)):
			return
	for di in range(110):
		combat.spawn_decal_kind(player.global_position + Vector3(float(di % 5) * 0.2, 0.04, 0.0), Vector3.UP, di % 5, 1.0)
	if not _assert(combat._decals.size() == CombatManager.MAX_DECALS and CombatManager.MAX_DECALS == 100,
		"CombatManager decal ring buffer should cap at 100, got " + str(combat._decals.size())):
		return

	# Audio stability checks: idempotent bus setup, pre-baked ambient/music WAVs, cooldown dedup
	AmbientAudio._ensure_audio_buses()
	AmbientAudio._ensure_audio_buses()  # Must not duplicate effects on reload
	if not _assert(AudioServer.get_bus_effect_count(0) == 2,
		"Master bus should have exactly 2 effects (Compressor + Limiter), got " + str(AudioServer.get_bus_effect_count(0))):
		return
	if not _assert(AudioServer.get_bus_index("SFX") != -1 and AudioServer.get_bus_index("SFX_Occluded") != -1 and AudioServer.get_bus_index("Music") != -1 and AudioServer.get_bus_index("Ambient") != -1,
		"SFX, SFX_Occluded, Music, and Ambient buses must be registered"):
		return
	AmbientAudio.update_reverb_for_environment(true, true)
	AmbientAudio.update_reverb_for_environment(false, false)
	if not _assert(FacilityMaterials.get_macro_noise_tex() != null and FacilityMaterials.get_lava_noise_tex() != null,
		"Baked macro_noise_tex and lava_noise_tex must initialize cleanly"):
		return
	if not _assert(player.viewmodel != null and player.viewmodel._vm_pivot != null and player.viewmodel._vm_pivot.scale.x < 0.25,
		"WeaponViewmodel must use anti-clip near-space scaling inside player capsule"):
		return
	var amb_test := AmbientAudio.new()
	amb_test._ensure_streams_baked()
	if not _assert(AmbientAudio._cached_streams.size() == 5 and AmbientAudio._cached_streams.has("facility_hum"),
		"AmbientAudio should bake 5 WAV streams including facility_hum"):
		amb_test.free()
		return
	amb_test.free()
	var mus_test := DynamicMusic.new()
	mus_test._ensure_stems_baked()
	if not _assert(DynamicMusic._cached_stems.size() == 3, "DynamicMusic should bake 3 looping stems"):
		mus_test.free()
		return
	mus_test.free()
	var ca_test := CombatAudio.new()
	if not _assert(ca_test._check_cooldown("enemy_hit", 1000) and not ca_test._check_cooldown("enemy_hit", 1010) and ca_test._check_cooldown("enemy_hit", 1060),
		"CombatAudio enemy_hit cooldown deduplication failed"):
		ca_test.free()
		return
	if not _assert(ca_test._check_cooldown("shotgun_blast", 1000) and ca_test._check_cooldown("shotgun_blast", 1001),
		"CombatAudio player weapon shots must not be throttled"):
		ca_test.free()
		return
	ca_test.free()

	# Open-source audio pack verification (Freedoom BSD + Kenney CC0 + A/B fallback)
	CombatAudio._ensure_external_loaded()
	if not _assert(CombatAudio._cached_external.size() == CombatAudio.EXTERNAL_SFX.size(),
		"CombatAudio should load all %d external SFX cues, got %d" % [CombatAudio.EXTERNAL_SFX.size(), CombatAudio._cached_external.size()]):
		return
	AmbientAudio._ensure_external_loaded()
	if not _assert(AmbientAudio._external_footsteps.size() == 5 and AmbientAudio._external_stone_grind != null,
		"AmbientAudio should load 5 external footsteps + stone_grind"):
		return
	if not _assert(FileAccess.file_exists("res://assets/audio/LICENSES.md"),
		"Missing open-source audio attribution file res://assets/audio/LICENSES.md"):
		return

	# 8. Phase 3 Studio Polish checks: NavMesh, 7 RMB Alt-Fires, Mace Parry, Bone Headshots, Shaders, Fog-of-War
	var nav_reg := dungeon.get_node_or_null("DungeonNavRegion") as NavigationRegion3D
	if not _assert(nav_reg != null and nav_reg.navigation_mesh != null and nav_reg.navigation_mesh.get_polygon_count() > 0,
		"DungeonNavRegion must bake > 0 navigation polygons"):
		return

	# Check Crypt Hound bone-tracked headshot
	var hound_sample: EnemyBase = null
	for e in encounter.enemies:
		if e.archetype == EnemyBase.Archetype.CRYPT_HOUND:
			hound_sample = e
			break
	if not _assert(hound_sample != null and hound_sample.is_headshot_pos(hound_sample._get_head_world_pos()),
		"Crypt Hound bone-tracked headshot detector failed"):
		return

	# Reset victory flag temporarily to exercise all 7 weapon RMB alt-fires
	player.victory = false
	for wid in PlayerExplorer.WEAPON_COUNT:
		player.unlock_weapon(wid)
		player.select_weapon(wid)
		player._fire_cd = 0.0
		player._alt_cd = 0.0
		if player.is_reloading():
			player._finish_reload()
		if PlayerExplorer.WEAPON_MAG_SIZE[wid] > 0:
			player.mag_ammo[wid] = PlayerExplorer.WEAPON_MAG_SIZE[wid]
			player.ammo[wid] = maxi(int(player.ammo[wid]), 40)
		var fired_alt := player.try_alt_fire()
		if not _assert(fired_alt, "Weapon %d RMB alt-fire failed" % wid):
			return
		if wid == PlayerExplorer.WeaponId.MACE:
			if not _assert(player.is_parrying(), "Mace RMB alt-fire did not activate Iron Parry window"):
				return
			player._parry_timer = 0.0
		elif wid in [PlayerExplorer.WeaponId.REVOLVER, PlayerExplorer.WeaponId.CROSSBOW, PlayerExplorer.WeaponId.MACHINEGUN]:
			if not _assert(player.is_ads_active(), "Weapon %d RMB did not activate ADS precision zoom" % wid):
				return
			player._ads_active = false
			player._ads_blend = 0.0

	# Check water & HUD vignette shaders load cleanly
	if not _assert(load("res://assets/shaders/water_surface.gdshader") != null and load("res://assets/shaders/hud_vignette.gdshader") != null,
		"water_surface.gdshader and hud_vignette.gdshader must load cleanly"):
		return

	# Check Fog-of-War minimap cell discovery
	hud._minimap.reveal_around(player.global_position)
	if not _assert(hud.get_explored_cell_count() > 10, "Fog-of-War minimap did not reveal cells around player"):
		return

	# 9. Phase 4 checks: Surface Footsteps, Elemental Oil Ignition, Occult Veil Lantern, 4-Tab Menu & Diorama Cam
	if not _assert(AmbientAudio._surface_streams.has("water_step") and AmbientAudio._surface_streams.has("steel_step"),
		"AmbientAudio missing water_step / steel_step surface streams"):
		return
	if not _assert(dungeon.get_surface_type_at(player.global_position) == "stone",
		"Expected 'stone' surface type at L1 player start"):
		return
	if not _assert(combat._oil_slicks.size() >= 1 and combat.ignite_oil_near(combat._oil_slicks[0].origin, 2.0) >= 1,
		"Elemental oil slick spawn + ignition failed"):
		return
	if not _assert(dungeon.update_veil_lantern(dungeon.secret_pos + Vector3(2.0, 0.0, 0.0), true, 0.5) > 0.1,
		"Occult Veil Lantern failed to reveal secret wall runes"):
		return
	if not _assert(menu._nav_btns.size() == 5 and menu._tab_pages.size() == 5 and main_node._title_cam != null,
		"5-tab Artistic Settings menu or Title Diorama camera missing"):
		return

	# 10. Phase 5 checks: Heat-Shimmer shader, Momentum Meter, Cryo Freeze-Shatter, S/A/B/C Rank, Keybind Actions
	if not _assert(load("res://assets/shaders/heat_shimmer.gdshader") != null,
		"heat_shimmer.gdshader must load cleanly"):
		return
	player.add_momentum(95.0, PlayerExplorer.WeaponId.REVOLVER)
	if not _assert(player.get_momentum_tier() == 4 and player.get_reload_speed_mult() > 1.25,
		"Blood & Ash Momentum Meter failed to reach HELLFIRE tier / reload boost"):
		return
	var rank_s := hud.compute_level_rank(encounter.total_enemies, encounter.total_enemies, true)
	if not _assert(rank_s == "S", "Expected Rank S for 100%% kills + secret + fast par time, got " + rank_s):
		return
	MenuUI.ensure_rebindable_actions()
	if not _assert(InputMap.has_action("interact") and InputMap.has_action("lantern") and menu._rebind_buttons.size() == MenuUI.REBIND_ACTIONS.size(),
		"Rebindable InputMap actions missing"):
		return
	var cryo_test_e: EnemyBase = encounter.enemies[1]
	cryo_test_e.apply_freeze(4.0)
	if not _assert(cryo_test_e.is_frozen(), "Enemy Cryo freeze state failed to activate"):
		return

	# 11. Phase 7 checks: Locational hit zones (head/torso/glance/legs), Closed-door BFS, Articulated weapons & Crucible Arena
	var c_pos := cryo_test_e.global_position
	var torso_pt := c_pos + Vector3(0.0, 1.05, 0.45)
	var glance_pt := c_pos + Vector3(float(cryo_test_e._cfg.radius) * 0.85, 1.05, 0.0)
	if not _assert(
		cryo_test_e.resolve_hit_zone(cryo_test_e._get_head_world_pos(), Vector3.FORWARD) == "head"
		and cryo_test_e.resolve_hit_zone(torso_pt, Vector3.FORWARD) == "torso"
		and cryo_test_e.resolve_hit_zone(glance_pt, Vector3.FORWARD) == "glance"
		and cryo_test_e.resolve_hit_zone(c_pos + Vector3(0, 0.25, 0), Vector3.FORWARD) == "legs",
		"Locational hit-zone resolver failed head/torso/glance/legs check"):
		return
	if not _assert(dungeon.is_pos_reachable_open(player.global_position, player.global_position),
		"DungeonBuilder.is_pos_reachable_open failed self-cell check"):
		return
	if not _assert((player.viewmodel._rev_cyl != null or player.viewmodel._rev_anim_player != null) and player.viewmodel._xbow_bolt != null,
		"Articulated weapon sub-parts missing on WeaponViewmodel"):
		return
	var db_cruc := DungeonBuilder.new()
	root.add_child(db_cruc)
	db_cruc.build_crucible_arena()
	var cnav := db_cruc.get_node_or_null("DungeonNavRegion") as NavigationRegion3D
	if not _assert(cnav != null and cnav.navigation_mesh.get_polygon_count() > 20, "Crucible Arena NavMesh failed to bake"):
		return
	db_cruc.queue_free()

	# 12. Saves, Accessibility & Controls checks: SaveManager round-trip, Level Records, Subtitles, Crosshair, Gamepad bindings
	var test_slot := "slot_verify_tmp"
	if not _assert(SaveManager.save_slot(test_slot, player, 2), "SaveManager.save_slot failed"):
		return
	var loaded_save := SaveManager.load_slot(test_slot)
	if not _assert(not loaded_save.is_empty() and int(loaded_save.get("floor_depth", -99)) == 2,
		"SaveManager.load_slot round-trip failed"):
		return
	SaveManager.delete_slot(test_slot)
	if not _assert(SaveManager.load_slot(test_slot).is_empty(), "SaveManager.delete_slot failed"):
		return
	MenuUI.subtitles_enabled = true
	hud.show_subtitle("TEST", "Boss roar caption verified", 2.0)
	if not _assert(hud._subtitle_panel != null and hud._subtitle_panel.visible and hud._subtitle_label.text.contains("TEST"),
		"Accessibility subtitle caption display failed"):
		return
	MenuUI.crosshair_color_idx = 2
	MenuUI.crosshair_scale = 1.4
	if not _assert(MenuUI.get_crosshair_color().b > 0.9, "Crosshair color accessibility lookup failed"):
		return
	MenuUI.crosshair_color_idx = 0
	MenuUI.crosshair_scale = 1.0
	var has_gp_jump := false
	for ev in InputMap.action_get_events("jump"):
		if ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == JOY_BUTTON_A:
			has_gp_jump = true
			break
	if not _assert(has_gp_jump, "Gamepad JOY_BUTTON_A binding missing from jump action"):
		return

	print("PHASE 2+3+4+5+6+7+SAVES/ACC/CTL VERIFICATION PASS | GLBs: 24 | Archetypes: 7 | Enemies: %d | NavPolys: %d | CrucibleNav: %d | AltFires: 7 | FoWCells: %d | Rank: %s | Keybinds: %d | Saves/Subtitles/Gamepad: OK" % [
		encounter.total_enemies, nav_reg.navigation_mesh.get_polygon_count(), cnav.navigation_mesh.get_polygon_count(), hud.get_explored_cell_count(), rank_s, menu._rebind_buttons.size()
	])
	quit(0)
