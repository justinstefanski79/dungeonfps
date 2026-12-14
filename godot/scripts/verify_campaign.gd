extends SceneTree

var _cur_level: int = 1
var _scene: PackedScene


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
	_test_level(1)


func _test_level(lvl: int) -> void:
	_cur_level = lvl
	MenuUI.floor_depth = lvl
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
	if lvl == 5:
		if not _assert(boss.archetype == EnemyBase.Archetype.ASHEN_OVERLORD, "Level 5 boss must be ASHEN_OVERLORD"):
			return
		if not _assert(boss.display_name.contains("Malakor"), "Level 5 boss name mismatch"):
			return
		if not _assert(boss.get_limb_names().size() >= 6 and boss._pbr_mats.size() >= 4, "Final Boss missing limbs or PBR shaders"):
			return

	var killed := boss.take_damage(99999.0, Vector3.FORWARD * 5.0, boss.global_position)
	if not _assert(killed and player.victory, "Killing boss must trigger victory"):
		return

	print("  [PASS] Level %d (%s) | Boss: %s [%s] | Enemies: %d | Pickups: %d | Urns: %d | Traps: %d | LavaRamps: %d" % [
		lvl, dungeon.get_level_title(), boss.display_name, boss.boss_role, encounter.total_enemies,
		encounter.pickups.size(), hazards.urns.size(), hazards.spike_traps.size(), dungeon.lava_ramps.size()
	])

	main_node.queue_free()
	if lvl < 5:
		call_deferred("_test_level", lvl + 1)
	else:
		print("ALL 5 CAMPAIGN LEVELS + FINAL BOSS (MALAKOR) VERIFIED SUCCESSFULLY!")
		quit(0)
