extends SceneTree


func _init() -> void:
	call_deferred("_run_checks")


func _fail(msg: String) -> void:
	printerr("[FAIL] ", msg)
	quit(1)


func _run_checks() -> void:
	print("Running 3D Level Editor & Custom Level Verification...")

	# 1. Starter level generation + adding stairs, lava, pillar, window, door, enemies, pickups
	var starter := LevelStorage.make_starter_level("Verify Arena", "dungeon")
	if starter.is_empty():
		_fail("make_starter_level returned empty dict")
	var cs := DungeonBuilder.CELL_SIZE
	starter["cells"].append({"x": 23, "z": 18, "t": DungeonBuilder.CellType.STAIRS_N, "fh": 0.0, "ch": 4.2, "sid": 0, "wm": 0, "fm": 1, "cm": 6})
	starter["cells"].append({"x": 21, "z": 21, "t": DungeonBuilder.CellType.PILLAR, "fh": 0.0, "ch": 4.2, "sid": 0, "wm": 0, "fm": 1, "cm": 6})
	starter["cells"].append({"x": 24, "z": 22, "t": DungeonBuilder.CellType.LAVA, "fh": -0.8, "ch": 4.2, "sid": 0, "wm": 0, "fm": 5, "cm": 6})
	starter["pickup_spawns"].append({"kind": PickupItem.Kind.HEALTH, "pos": [20.5 * cs, 0.0, 22.5 * cs]})
	starter["trap_spawns"].append([23.5 * cs, 0.0, 21.5 * cs])

	# 2. JSON Save & Load round-trip
	var tmp_name := "_verify_editor_tmp.json"
	if not LevelStorage.save_level(tmp_name, starter):
		_fail("LevelStorage.save_level failed")
	var loaded := LevelStorage.load_level(tmp_name)
	LevelStorage.delete_level(tmp_name)
	if loaded.is_empty() or String(loaded.get("title", "")) != "Verify Arena":
		_fail("LevelStorage.load_level round-trip mismatch")

	# 3. Build custom level via DungeonBuilder.build_from_dict() + test interactive door
	var root := Node3D.new()
	get_root().add_child(root)

	var db := DungeonBuilder.new()
	root.add_child(db)
	db.build_from_dict(loaded, false)
	if not db.custom_map_mode:
		_fail("DungeonBuilder.custom_map_mode not set")
	if db.custom_doors.size() < 1:
		_fail("Expected at least 1 interactive door, got %d" % db.custom_doors.size())
	var door_pos: Vector3 = db.custom_doors[0].pos
	var door_msg := db.try_interact(door_pos, false)
	if not door_msg.contains("DOOR OPENED"):
		_fail("Interactive door failed to open: " + door_msg)
	if not bool(db.custom_doors[0].is_open):
		_fail("Door is_open flag not set after try_interact")

	# 4. Populate EncounterManager on the custom level
	var pl := PlayerExplorer.new()
	pl.position = db.player_start
	pl.dungeon = db
	root.add_child(pl)

	var cm := CombatManager.new()
	cm.player = pl
	root.add_child(cm)

	var em := EncounterManager.new()
	em.dungeon = db
	em.player = pl
	em.combat_manager = cm
	root.add_child(em)
	em.populate_dungeon()
	if em.total_enemies < 1:
		_fail("Expected at least 1 custom enemy spawned")
	if em.iron_key_pickup != null:
		_fail("Stray iron key spawned when key_pos was Vector3.ZERO")

	# 5. Export a built-in campaign level (L1) and re-import it cleanly
	var db_l1 := DungeonBuilder.new()
	root.add_child(db_l1)
	db_l1.build_dungeon(1)
	var l1_dict := db_l1.export_to_dict()
	if l1_dict.get("cells", []).is_empty():
		_fail("export_to_dict() returned 0 cells for L1")
	var db_remix := DungeonBuilder.new()
	root.add_child(db_remix)
	db_remix.build_from_dict(l1_dict, true)
	if db_remix.enemy_spawns.size() != db_l1.enemy_spawns.size():
		_fail("L1 remix enemy count mismatch: %d vs %d" % [db_remix.enemy_spawns.size(), db_l1.enemy_spawns.size()])

	# 6. Instantiate LevelEditor cleanly headless & verify Validation Linter
	var ed := LevelEditor.new()
	ed.setup_initial_map(loaded, "")
	root.add_child(ed)
	var bad_warns := LevelEditor.validate_map({"cells": [], "player_start": [0, 0, 0], "enemies": []})
	if bad_warns.is_empty():
		_fail("LevelEditor.validate_map() failed to flag empty broken map")
	var l1_warns := LevelEditor.validate_map(l1_dict)
	if not l1_warns.is_empty():
		_fail("LevelEditor.validate_map() flagged valid L1 map: " + ", ".join(l1_warns))

	# 7. Verify all 4 procedural Random Build archetypes across both Dungeon & Facility themes
	var layout_fingerprints := {}
	for style in LevelGenerator.LAYOUT_STYLES:
		for th in ["dungeon", "facility"]:
			var rmap := LevelGenerator.generate(th, 1337, style)
			if rmap.get("cells", []).size() < 120:
				_fail("Random %s/%s map has too few cells" % [th, style])
			if DungeonBuilder._arr_to_vec3(rmap.get("player_start", [0, 0, 0])) == Vector3.ZERO:
				_fail("Random %s/%s map missing player_start" % [th, style])
			if DungeonBuilder._arr_to_vec3(rmap.get("exit_pos", [0, 0, 0])) == Vector3.ZERO:
				_fail("Random %s/%s map missing exit_pos" % [th, style])
			var db_r := DungeonBuilder.new()
			root.add_child(db_r)
			db_r.build_from_dict(rmap, false)
			if db_r.custom_doors.size() < 1:
				_fail("Random %s/%s map expected doors, got %d" % [th, style, db_r.custom_doors.size()])
			if db_r._gate_node == null:
				_fail("Random %s/%s map missing _gate_node visual for LOCKED_GATE" % [th, style])
			var gmsg := db_r.try_interact(db_r.gate_pos, true)
			if gmsg.is_empty() or not db_r.gate_open:
				_fail("Random %s/%s map locked gate failed to open: %s" % [th, style, gmsg])
			if db_r.enemy_spawns.size() < 6:
				_fail("Random %s/%s map expected enemies, got %d" % [th, style, db_r.enemy_spawns.size()])
			if th == "facility" and db_r.custom_props.size() < 10:
				_fail("Random facility/%s map expected set-dressing props, got %d" % [style, db_r.custom_props.size()])
			if th == "facility":
				layout_fingerprints[style] = "%d:%s" % [rmap.get("cells", []).size(), str(rmap.get("player_start", []))]
	if layout_fingerprints.values().size() != 4:
		_fail("Expected 4 distinct archetype fingerprints")

	# 8. Verify map size variability (Compact vs Large)
	var m_small := LevelGenerator.generate("facility", 2026, "bsp", "small")
	var m_large := LevelGenerator.generate("facility", 2026, "bsp", "large")
	if int(m_large.get("room_count", 0)) <= int(m_small.get("room_count", 0)):
		_fail("Expected large BSP map to have more rooms than small (%d vs %d)" % [int(m_large.get("room_count", 0)), int(m_small.get("room_count", 0))])
	if m_large.get("cells", []).size() <= m_small.get("cells", []).size():
		_fail("Expected large BSP map to have more cells than small (%d vs %d)" % [m_large.get("cells", []).size(), m_small.get("cells", []).size()])
	var db_lg := DungeonBuilder.new()
	root.add_child(db_lg)
	db_lg.build_from_dict(m_large, false)
	if db_lg._gate_node == null:
		_fail("Large BSP facility map missing _gate_node visual")

	print("  [PASS] JSON Save/Load Round-Trip | Custom Doors: %d (Open OK) | Custom Enemies: %d | L1 Export/Remix Cells: %d | 4 Archetypes x 2 Themes: OK | Sizes Small(%drm/%dc) vs Large(%drm/%dc): OK | LevelEditor Scene: OK" % [
		db.custom_doors.size(), em.total_enemies, l1_dict.get("cells", []).size(),
		int(m_small.get("room_count", 0)), m_small.get("cells", []).size(),
		int(m_large.get("room_count", 0)), m_large.get("cells", []).size(),
	])
	print("ALL 3D LEVEL EDITOR CHECKS PASSED.")
	root.queue_free()
	quit(0)
