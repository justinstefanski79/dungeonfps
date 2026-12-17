class_name SaveManager
extends RefCounted

const SAVE_DIR := "user://saves"
const RECORDS_PATH := "user://saves/records.json"
const SLOT_IDS := ["autosave", "slot_1", "slot_2", "slot_3"]
const RANK_ORDER := {"S": 4, "A": 3, "B": 2, "C": 1}


static func _ensure_dir() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		DirAccess.make_dir_recursive_absolute(SAVE_DIR)


static func _slot_path(slot_id: String) -> String:
	return "%s/%s.json" % [SAVE_DIR, slot_id]


static func format_time(sec: float) -> String:
	var s := maxi(0, int(floorf(sec)))
	var mins := s / 60
	var rem := s % 60
	return "%d:%02d" % [mins, rem]


static func save_slot(slot_id: String, player: PlayerExplorer, target_floor: int = -999) -> bool:
	_ensure_dir()
	var depth := MenuUI.floor_depth if target_floor == -999 else target_floor
	var meta := DungeonBuilder.get_level_meta(depth)

	var hp := MenuUI.carry_health
	var ar := MenuUI.carry_armor
	var ammo_dict := MenuUI.carry_ammo.duplicate()
	var mag_dict := MenuUI.carry_mag_ammo.duplicate()
	var active_w := MenuUI.carry_active_weapon

	if player != null and is_instance_valid(player):
		hp = clampf(player.health, 1.0, player.max_health)
		ar = clampf(player.armor, 0.0, player.max_armor)
		ammo_dict = player.ammo.duplicate()
		mag_dict = player.mag_ammo.duplicate()
		active_w = player.active_weapon

	var ammo_str := {}
	for k in ammo_dict.keys():
		ammo_str[str(int(k))] = int(ammo_dict[k])
	var mag_str := {}
	for k in mag_dict.keys():
		mag_str[str(int(k))] = int(mag_dict[k])
	var unlocked_arr: Array[int] = []
	for k in MenuUI.unlocked_weapons.keys():
		if bool(MenuUI.unlocked_weapons[k]):
			unlocked_arr.append(int(k))
	unlocked_arr.sort()

	var payload := {
		"version": 1,
		"slot_id": slot_id,
		"timestamp": Time.get_datetime_string_from_system(false, true),
		"unix_time": int(Time.get_unix_time_from_system()),
		"floor_depth": depth,
		"level_code": String(meta.get("code", "L%d" % depth)),
		"level_title": String(meta.get("title", "Unknown")),
		"difficulty": MenuUI.difficulty,
		"health": hp,
		"armor": ar,
		"ammo": ammo_str,
		"mag_ammo": mag_str,
		"active_weapon": active_w,
		"unlocked_weapons": unlocked_arr,
		"campaign_elapsed": MenuUI.campaign_elapsed,
		"campaign_kills": MenuUI.campaign_kills,
		"campaign_total_enemies": MenuUI.campaign_total_enemies,
		"campaign_secrets": MenuUI.campaign_secrets,
		"campaign_total_secrets": MenuUI.campaign_total_secrets,
		"campaign_urns": MenuUI.campaign_urns,
		"campaign_total_urns": MenuUI.campaign_total_urns,
		"campaign_levels_cleared": MenuUI.campaign_levels_cleared,
	}

	var f := FileAccess.open(_slot_path(slot_id), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return true


static func load_slot(slot_id: String) -> Dictionary:
	var path := _slot_path(slot_id)
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var raw := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


static func apply_save_data(data: Dictionary) -> bool:
	if data.is_empty():
		return false
	MenuUI.crucible_mode = false
	MenuUI.custom_level_data = {}
	MenuUI.custom_level_name = ""
	MenuUI.return_to_editor = false
	MenuUI.has_started_once = true

	MenuUI.floor_depth = clampi(int(data.get("floor_depth", MenuUI.MIN_LEVEL)), MenuUI.MIN_LEVEL, MenuUI.MAX_LEVELS)
	MenuUI.difficulty = clampi(int(data.get("difficulty", MenuUI.difficulty)), 0, MenuUI.DIFF_NAMES.size() - 1)

	MenuUI.unlocked_weapons = {0: true}
	var uw: Variant = data.get("unlocked_weapons", [])
	if uw is Array:
		for wid in uw:
			MenuUI.unlocked_weapons[int(wid)] = true

	MenuUI.carry_valid = true
	MenuUI.carry_health = clampf(float(data.get("health", 100.0)), 1.0, 100.0)
	MenuUI.carry_armor = clampf(float(data.get("armor", 25.0)), 0.0, 100.0)
	MenuUI.carry_active_weapon = int(data.get("active_weapon", 0))

	MenuUI.carry_ammo = {}
	var ad: Variant = data.get("ammo", {})
	if ad is Dictionary:
		for k in ad.keys():
			MenuUI.carry_ammo[int(k)] = int(ad[k])

	MenuUI.carry_mag_ammo = {}
	var md: Variant = data.get("mag_ammo", {})
	if md is Dictionary:
		for k in md.keys():
			MenuUI.carry_mag_ammo[int(k)] = int(md[k])

	MenuUI.campaign_elapsed = float(data.get("campaign_elapsed", 0.0))
	MenuUI.campaign_kills = int(data.get("campaign_kills", 0))
	MenuUI.campaign_total_enemies = int(data.get("campaign_total_enemies", 0))
	MenuUI.campaign_secrets = int(data.get("campaign_secrets", 0))
	MenuUI.campaign_total_secrets = int(data.get("campaign_total_secrets", 0))
	MenuUI.campaign_urns = int(data.get("campaign_urns", 0))
	MenuUI.campaign_total_urns = int(data.get("campaign_total_urns", 0))
	MenuUI.campaign_levels_cleared = int(data.get("campaign_levels_cleared", 0))
	return true


static func delete_slot(slot_id: String) -> bool:
	var path := _slot_path(slot_id)
	if not FileAccess.file_exists(path):
		return false
	return DirAccess.remove_absolute(path) == OK


static func get_slot_summary(slot_id: String) -> Dictionary:
	var data := load_slot(slot_id)
	if data.is_empty():
		return {"exists": false, "slot_id": slot_id}
	var diff_i := clampi(int(data.get("difficulty", 1)), 0, MenuUI.DIFF_NAMES.size() - 1)
	return {
		"exists": true,
		"slot_id": slot_id,
		"floor_depth": int(data.get("floor_depth", MenuUI.MIN_LEVEL)),
		"level_code": String(data.get("level_code", "")),
		"level_title": String(data.get("level_title", "")),
		"difficulty": MenuUI.DIFF_NAMES[diff_i],
		"health": int(roundf(float(data.get("health", 100.0)))),
		"armor": int(roundf(float(data.get("armor", 0.0)))),
		"timestamp": String(data.get("timestamp", "")),
		"unix_time": int(data.get("unix_time", 0)),
	}


static func get_latest_slot_id() -> String:
	var best_id := ""
	var best_t := -1
	for sid in SLOT_IDS:
		var s := get_slot_summary(sid)
		if bool(s.get("exists", false)):
			var t := int(s.get("unix_time", 0))
			if t >= best_t:
				best_t = t
				best_id = sid
	return best_id


static func load_records() -> Dictionary:
	if not FileAccess.file_exists(RECORDS_PATH):
		return {}
	var f := FileAccess.open(RECORDS_PATH, FileAccess.READ)
	if f == null:
		return {}
	var raw := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}


static func get_level_record(level_depth: int) -> Dictionary:
	var recs := load_records()
	var key := str(level_depth)
	if recs.has(key) and recs[key] is Dictionary:
		return recs[key] as Dictionary
	return {}


static func record_level_result(level_depth: int, rank: String, elapsed_sec: float) -> void:
	_ensure_dir()
	var recs := load_records()
	var key := str(level_depth)
	var cur: Dictionary = recs.get(key, {}) if (recs.get(key) is Dictionary) else {}
	var old_rank := String(cur.get("best_rank", ""))
	var old_score := int(RANK_ORDER.get(old_rank, 0))
	var new_score := int(RANK_ORDER.get(rank, 1))
	var best_rank := rank if new_score >= old_score else old_rank

	var old_time := float(cur.get("best_time", 999999.0))
	var best_time := minf(old_time, elapsed_sec) if elapsed_sec > 0.0 else old_time
	if best_time >= 999998.0:
		best_time = maxf(0.0, elapsed_sec)

	recs[key] = {
		"best_rank": best_rank,
		"best_time": best_time,
		"clears": int(cur.get("clears", 0)) + 1,
	}
	var f := FileAccess.open(RECORDS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(recs, "\t"))
		f.close()
