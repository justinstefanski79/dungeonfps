class_name LevelStorage
extends RefCounted

const USER_LEVELS_DIR := "user://levels"
const BUNDLED_LEVELS_DIR := "res://levels"


static func _ensure_user_dir() -> void:
	var abs_dir := ProjectSettings.globalize_path(USER_LEVELS_DIR)
	if not DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.make_dir_recursive_absolute(abs_dir)


static func sanitize_filename(raw: String) -> String:
	var s := raw.strip_edges().to_lower()
	if s.ends_with(".json"):
		s = s.substr(0, s.length() - 5)
	var out := ""
	for i in s.length():
		var ch := s[i]
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-":
			out += ch
		elif ch == " ":
			out += "_"
	if out.is_empty():
		out = "custom_level"
	return out + ".json"


static func list_levels() -> PackedStringArray:
	_ensure_user_dir()
	var seen: Dictionary = {}
	for dir_path in [USER_LEVELS_DIR, BUNDLED_LEVELS_DIR]:
		var abs_dir := ProjectSettings.globalize_path(dir_path)
		var da := DirAccess.open(abs_dir)
		if da == null:
			continue
		da.list_dir_begin()
		var fname := da.get_next()
		while not fname.is_empty():
			if not da.current_is_dir() and fname.ends_with(".json"):
				seen[fname] = true
			fname = da.get_next()
		da.list_dir_end()
	var result := PackedStringArray()
	for k in seen.keys():
		result.append(String(k))
	result.sort()
	return result


static func save_level(filename: String, data: Dictionary) -> bool:
	_ensure_user_dir()
	var clean := sanitize_filename(filename)
	var abs_path := ProjectSettings.globalize_path(USER_LEVELS_DIR).path_join(clean)
	var f := FileAccess.open(abs_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	return true


static func load_level(filename: String) -> Dictionary:
	var clean := filename if filename.ends_with(".json") else (filename + ".json")
	for dir_path in [USER_LEVELS_DIR, BUNDLED_LEVELS_DIR]:
		var abs_path := ProjectSettings.globalize_path(dir_path).path_join(clean)
		if not FileAccess.file_exists(abs_path):
			continue
		var f := FileAccess.open(abs_path, FileAccess.READ)
		if f == null:
			continue
		var txt := f.get_as_text()
		f.close()
		var parsed: Variant = JSON.parse_string(txt)
		if parsed is Dictionary:
			return parsed
	return {}


static func delete_level(filename: String) -> bool:
	var clean := filename if filename.ends_with(".json") else (filename + ".json")
	var user_path := ProjectSettings.globalize_path(USER_LEVELS_DIR).path_join(clean)
	if FileAccess.file_exists(user_path):
		return DirAccess.remove_absolute(user_path) == OK
	return false


static func make_starter_level(title: String = "My Custom Crypt", theme: String = "dungeon") -> Dictionary:
	var is_fac := (theme == "facility")
	var wm := DungeonBuilder.MatId.CONCRETE_WALL if is_fac else DungeonBuilder.MatId.STONE_BRICK
	var fm := DungeonBuilder.MatId.FACILITY_FLOOR if is_fac else DungeonBuilder.MatId.FLAGSTONE
	var cm := DungeonBuilder.MatId.STEEL_PANEL if is_fac else DungeonBuilder.MatId.DARK_SLATE
	var cs := DungeonBuilder.CELL_SIZE

	var cell_list: Array = []
	# Clean 7x7 starter room centered around (22, 22)
	for gz in range(19, 26):
		for gx in range(19, 26):
			cell_list.append({
				"x": gx, "z": gz,
				"t": DungeonBuilder.CellType.FLOOR,
				"fh": 0.0, "ch": 4.2, "sid": 0,
				"wm": wm, "fm": fm, "cm": cm,
			})
	# Short northern doorway stub with an interactive door + window beside it
	cell_list.append({"x": 22, "z": 18, "t": DungeonBuilder.CellType.DOOR, "fh": 0.0, "ch": 4.2, "sid": 0, "wm": wm, "fm": fm, "cm": cm, "rot": 0})
	cell_list.append({"x": 20, "z": 18, "t": DungeonBuilder.CellType.WINDOW, "fh": 0.0, "ch": 4.2, "sid": 0, "wm": wm, "fm": fm, "cm": cm, "rot": 0})
	for gz in range(15, 18):
		for gx in range(20, 25):
			cell_list.append({
				"x": gx, "z": gz,
				"t": DungeonBuilder.CellType.FLOOR,
				"fh": 0.0, "ch": 4.2, "sid": 0,
				"wm": wm, "fm": fm, "cm": cm,
			})

	var start_pos := Vector3(22.5 * cs, 0.0, 23.5 * cs)
	var light_kind := "facility" if is_fac else "torch"
	return {
		"version": 1,
		"title": title,
		"theme": theme,
		"exit_mode": "exit_switch",
		"player_start": [snappedf(start_pos.x, 0.01), 0.0, snappedf(start_pos.z, 0.01)],
		"key_pos": [0.0, 0.0, 0.0],
		"exit_pos": [snappedf(22.5 * cs, 0.01), 0.0, snappedf(16.5 * cs, 0.01)],
		"gate_pos": [0.0, 0.0, 0.0],
		"secret_pos": [0.0, 0.0, 0.0],
		"boss_info": {},
		"cells": cell_list,
		"enemy_spawns": [
			{"arch": EnemyBase.Archetype.SKELETON_WARRIOR, "pos": [snappedf(21.5 * cs, 0.01), 0.0, snappedf(16.5 * cs, 0.01)], "sid": 0},
		],
		"pickup_spawns": [],
		"weapon_spawns": [
			{"wid": PlayerExplorer.WeaponId.REVOLVER, "pos": [snappedf(21.5 * cs, 0.01), 0.0, snappedf(22.5 * cs, 0.01)]},
		],
		"urn_spawns": [],
		"trap_spawns": [],
		"jump_pads": [],
		"lights": [
			{"kind": light_kind, "pos": [snappedf(20.5 * cs, 0.01), 0.0, snappedf(20.5 * cs, 0.01)]},
			{"kind": light_kind, "pos": [snappedf(24.5 * cs, 0.01), 0.0, snappedf(20.5 * cs, 0.01)]},
			{"kind": light_kind, "pos": [snappedf(22.5 * cs, 0.01), 0.0, snappedf(16.5 * cs, 0.01)]},
		],
		"props": [
			{"kind": "facility_console", "pos": [snappedf(20.5 * cs, 0.01), 0.0, snappedf(24.5 * cs, 0.01)], "rot": PI},
		] if is_fac else [],
	}
