extends SceneTree

var _cur_level: int = 1
var _scene: PackedScene
var _t0_ms: int = 0


func _initialize() -> void:
	_scene = load("res://scenes/main.tscn") as PackedScene
	if _scene == null:
		push_error("Failed to load res://scenes/main.tscn")
		quit(1)
		return
	var overlord_glb := load("res://assets/models/enemies/ashen_overlord.glb") as PackedScene
	if overlord_glb == null:
		push_error("Failed to load res://assets/models/enemies/ashen_overlord.glb")
		quit(1)
		return
	_test_level(MenuUI.MIN_LEVEL)


func _test_level(lvl: int) -> void:
	_cur_level = lvl
	_t0_ms = Time.get_ticks_msec()
	MenuUI.floor_depth = lvl
	MenuUI.sync_weapons_for_level(lvl)
	var inst := _scene.instantiate()
	root.add_child(inst)
	call_deferred("_verify_level_node", inst, lvl)


func _assert(cond: bool, msg: String) -> bool:
	if not cond:
		push_error("CAMPAIGN ASSERT FAILED (Level %d): %s" % [_cur_level, msg])
		quit(1)
		return false
	return true


func _verify_level_node(main_node: Node, lvl: int) -> void:
	var dungeon: DungeonBuilder = main_node.dungeon
	var player: PlayerExplorer = main_node.player
	var encounter: EncounterManager = main_node.encounter
	var hazards: DungeonHazards = main_node.hazards

	if not _assert(dungeon.current_level == lvl, "Wrong current_level"):
		return
	if not _assert(dungeon.is_walkable_world(dungeon.player_start, false), "player_start not walkable"):
		return

	# Regression checks: never more than 1 Iron Key/Keycard, never IRON_KEY inside breakables, and multi-sector enemy staging
	var key_pickups := 0
	for pk in encounter.pickups:
		if is_instance_valid(pk) and pk.kind == PickupItem.Kind.IRON_KEY:
			key_pickups += 1
	if not _assert(key_pickups <= 1, "Too many IRON_KEY/Keycard pickups (%d) on level %d" % [key_pickups, lvl]):
		return
	for u in hazards.urns:
		if not _assert(u.loot_kind != PickupItem.Kind.IRON_KEY, "Breakable urn/crate must never drop IRON_KEY"):
			return
		if dungeon.is_facility_theme():
			if not _assert(u.is_facility_crate, "Facility level breakables must use industrial crates, not medieval crypt urns"):
				return
	var dormant_cnt := 0
	for e in encounter.enemies:
		if is_instance_valid(e) and e.state == EnemyBase.State.DORMANT:
			dormant_cnt += 1
	if not _assert(dormant_cnt >= encounter.enemies.size() / 2, "Too few dormant enemies on level %d (%d/%d) — check sector_id assignment" % [lvl, dormant_cnt, encounter.enemies.size()]):
		return
	if dungeon.gate_pos != Vector3.ZERO:
		var gp_prompt := dungeon.get_interact_prompt(dungeon.gate_pos, Vector3.FORWARD, false)
		if not _assert(not gp_prompt.is_empty(), "Missing contextual HUD interact prompt at locked gate on level %d" % lvl):
			return

	# Surface Facility Levels S0 (-4) through S4 (0): Non-Boss, Power/Keycard + Airlock + Exit Switch
	if dungeon.is_facility_theme():
		var meta := DungeonBuilder.get_level_meta(lvl)
		if lvl == -4:
			if not _assert(player.is_weapon_unlocked(PlayerExplorer.WeaponId.MACE) and not player.is_weapon_unlocked(PlayerExplorer.WeaponId.REVOLVER),
				"Surface S0 prologue should start Mace-only"):
				return
			if not _assert(encounter.enemies.size() >= 6 and encounter.enemies.size() <= 10,
				"Expected tense sparse S0 enemies (6..10), got " + str(encounter.enemies.size())):
				return
			if not _assert(not dungeon.power_restored and dungeon.power_switch_pos != Vector3.ZERO,
				"S0 should start with auxiliary power offline"):
				return
			var unpow_gate := dungeon.try_interact(dungeon.gate_pos, false)
			if not _assert(unpow_gate.contains("UNPOWERED"), "S0 Main Gate should report UNPOWERED before breaker switch"):
				return
			var pow_res := dungeon.try_interact(dungeon.power_switch_pos, false)
			if not _assert(pow_res.contains("POWER RESTORED") and dungeon.power_restored, "S0 Auxiliary Breaker Switch failed to restore power"):
				return
		elif lvl == -3:
			if not _assert(player.is_weapon_unlocked(PlayerExplorer.WeaponId.MACE) and not player.is_weapon_unlocked(PlayerExplorer.WeaponId.REVOLVER),
				"Surface S1 intro should start Mace-only with Revolver locked"):
				return
			if not _assert(player.active_weapon == PlayerExplorer.WeaponId.MACE, "Surface S1 intro should start holding Mace"):
				return
			if not _assert(encounter.enemies.size() >= 8 and encounter.enemies.size() <= 15,
				"Expected sparse S1 surface enemies (8..15), got " + str(encounter.enemies.size())):
				return
			if not _assert(encounter.weapon_pickups.size() == 1 and encounter.weapon_pickups[0].weapon_id == PlayerExplorer.WeaponId.REVOLVER,
				"Expected Revolver pickup in IN CASE OF EMERGENCY cabinet"):
				return
			if not _assert(encounter.weapon_pickups[0].try_collect(player) and player.is_weapon_unlocked(PlayerExplorer.WeaponId.REVOLVER),
				"Collecting Revolver from emergency box failed"):
				return
		else:
			if not _assert(encounter.enemies.size() >= 12, "Expected >= 12 enemies on %s, got %d" % [String(meta.code), encounter.enemies.size()]):
				return
			if not _assert(dungeon.custom_props.size() >= 12, "Expected >= 12 facility tech props on %s, got %d" % [String(meta.code), dungeon.custom_props.size()]):
				return
		if not _assert(encounter.boss_enemy == null, "Surface facility level must not have a boss"):
			return
		# Security Keycard + Airlock Gate
		var f_lock := dungeon.try_interact(dungeon.gate_pos, false)
		if not _assert(f_lock.contains("SEALED"), "Excavation Airlock should start sealed"):
			return
		if not _assert(encounter.iron_key_pickup.try_collect(player) and player.has_iron_key, "Security Keycard pickup failed"):
			return
		var f_open := dungeon.try_interact(dungeon.gate_pos, player.has_iron_key)
		if not _assert(f_open.contains("OPENED") and dungeon.gate_open, "Excavation Airlock failed to open"):
			return
		# Non-boss Descent Lift Exit Switch
		main_node._on_interact(dungeon.exit_pos)
		if not _assert(dungeon.exit_activated and player.victory, "Activating Descent Lift switch must complete surface level"):
			return
		var dt_ms := Time.get_ticks_msec() - _t0_ms
		print("  [PASS] Surface %s (%s) | %dms | Theme: facility | Props: %d | Enemies: %d | Pickups: %d | Crates/Urns: %d | Descent Lift: OK" % [
			String(meta.code), dungeon.get_level_title(), dt_ms, dungeon.custom_props.size(), encounter.total_enemies, encounter.pickups.size(), hazards.urns.size()
		])
		main_node.queue_free()
		call_deferred("_test_level", lvl + 1)
		return

	if not _assert(encounter.enemies.size() >= 18, "Too few enemies: " + str(encounter.enemies.size())):
		return
	if not _assert(encounter.boss_enemy != null, "Missing level boss"):
		return
	if not _assert(hazards.urns.size() == 10 and hazards.spike_traps.size() == 4, "Missing urns/traps"):
		return
	if not _assert(dungeon.lava_ramps.size() >= 2, "Missing lava escape ramps: " + str(dungeon.lava_ramps.size())):
		return
	var dst := dungeon.get_stats()
	if not _assert(dst.models >= 12 and dst.env_decals >= 10 and dst.dread_props >= 2,
		"Missing hellscape signposting/dread props on Level %d: %s" % [lvl, str(dst)]):
		return
	if lvl >= 3 and not _assert(dst.dread_props >= 4, "Expected escalated dread props on Level %d, got %d" % [lvl, dst.dread_props]):
		return
	var expected_wp_cnt := 1 if lvl == 5 else 2
	if not _assert(encounter.weapon_pickups.size() == expected_wp_cnt, "Expected %d curated weapon pickups on Level %d, got %d" % [expected_wp_cnt, lvl, encounter.weapon_pickups.size()]):
		return
	for wp in encounter.weapon_pickups:
		if not _assert(dungeon.is_walkable_world(wp.global_position, false), "Weapon pickup not walkable on Level %d: %s" % [lvl, str(wp.global_position)]):
			return

	# Level-specific spatial twist checks
	if lvl == 2 and not _assert(dungeon.water_zones.size() >= 2, "Level 2 missing shallow water zones"):
		return
	if lvl == 3 and not _assert(hazards.furnace_vents.size() >= 4, "Level 3 missing timed furnace vents"):
		return
	if lvl == 4 and not _assert(hazards.jump_pads.size() >= 4, "Level 4 missing arcane jump pads"):
		return
	if lvl == 5 and not _assert(hazards.furnace_vents.size() >= 2 and hazards.jump_pads.size() >= 2, "Level 5 missing furnace vents / jump pads"):
		return

	# Iron Key + Portcullis gating check
	var lock_msg := dungeon.try_interact(dungeon.gate_pos, false)
	if not _assert(lock_msg.contains("LOCKED"), "Portcullis should start locked"):
		return
	if not _assert(encounter.iron_key_pickup.try_collect(player) and player.has_iron_key, "Iron key pickup failed"):
		return
	var open_msg := dungeon.try_interact(dungeon.gate_pos, player.has_iron_key)
	if not _assert(open_msg.contains("RAISED") and dungeon.gate_open, "Portcullis failed to raise with key"):
		return

	# Boss fight, distinct boss_role & attack kit execution check
	encounter.trigger_sector(6)
	var boss := encounter.boss_enemy
	var expected_roles := ["pit_fiend", "warden", "ignis", "archon", "malakor"]
	if not _assert(boss.boss_role == expected_roles[lvl - 1], "Expected boss_role '%s', got '%s'" % [expected_roles[lvl - 1], boss.boss_role]):
		return
	# Exercise 3 boss attack cycles (covers guard/shockwave, magma pools/flame cone, summons/skulls, overdrive)
	boss._summon_cd = 0.0
	for _a in range(3):
		boss._execute_attack(8.0, Vector3.FORWARD)
	if lvl == 2:
		if not _assert(boss.guard_active, "Catacomb Warden should activate Front-Guard Stance"):
			return
		boss.break_guard()
		if not _assert(not boss.guard_active and boss.state == EnemyBase.State.STAGGER, "Mace/Mortar guard_break should stagger Catacomb Warden"):
			return
	if lvl == 4:
		if not _assert(boss.is_ophanim and boss.display_name.contains("Ophanim"), "Level 4 boss must be Ophanim, the All-Seeing"):
			return
		var hp_before := boss.hp
		var iris_p := boss._get_head_world_pos()
		# Outer ring shot (1.3m off-center from iris) must deflect for 0 damage
		boss.take_damage(40.0, Vector3.FORWARD * 5.0, iris_p + Vector3(1.3, 0.4, 0.0))
		if not _assert(is_equal_approx(boss.hp, hp_before), "Ophanim outer rings must deflect non-iris hits!"):
			return
		# Direct iris strike must deal damage
		boss.take_damage(40.0, Vector3.FORWARD * 5.0, iris_p)
		if not _assert(boss.hp < hp_before, "Ophanim direct iris strike must deal damage!"):
			return
	if lvl == 5:
		if not _assert(boss.archetype == EnemyBase.Archetype.ASHEN_OVERLORD, "Level 5 boss must be ASHEN_OVERLORD"):
			return
		if not _assert(boss.display_name.contains("Malakor"), "Level 5 boss name mismatch"):
			return
		if not _assert(boss.get_limb_names().size() >= 6 and boss._pbr_mats.size() >= 1, "Final Boss missing limbs or PBR shaders"):
			return

	if lvl == 5:
		# Phase 1 lethal blow triggers Malakor's Wrath Resurrection + Full Player Health & Armor Restore!
		player.health = 25.0
		player.armor = 0.0
		var p1_killed := boss.take_damage(99999.0, Vector3.FORWARD * 5.0, boss.global_position)
		if not _assert((not p1_killed) and boss.resurrected and boss.hp > 0.0 and player.health >= player.max_health and player.armor >= player.max_armor,
			"Malakor Phase 1 defeat must resurrect him enraged and restore full player health & armor"):
			return
	var killed := boss.take_damage(99999.0, Vector3.FORWARD * 5.0, boss.global_position)
	if not _assert(killed and player.victory, "Killing boss must trigger victory"):
		return

	var dt_ms := Time.get_ticks_msec() - _t0_ms
	print("  [PASS] Level %d (%s) | %dms | Boss: %s [%s] | Enemies: %d | Pickups: %d | Urns: %d | Traps: %d | LavaRamps: %d" % [
		lvl, dungeon.get_level_title(), dt_ms, boss.display_name, boss.boss_role, encounter.total_enemies,
		encounter.pickups.size(), hazards.urns.size(), hazards.spike_traps.size(), dungeon.lava_ramps.size()
	])

	main_node.queue_free()
	if lvl < 5:
		call_deferred("_test_level", lvl + 1)
	else:
		print("ALL 10 CAMPAIGN LEVELS (SURFACE OUTPOST S0-S4 + CRYPTS L1-L5 & MALAKOR) VERIFIED SUCCESSFULLY!")
		quit(0)
