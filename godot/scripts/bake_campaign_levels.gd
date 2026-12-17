extends SceneTree

# Headless baker that drives LevelGenerator to produce 5 distinct, curated, editable
# campaign levels (godot/levels/campaign/level_1.json .. level_5.json).
# Preserves each level's signature Boss, curated weapon progression, Secret Wall alcove,
# 10 breakable urns, 4 spike traps, and escalating material palette.

const CAMPAIGN_DIR := "res://levels/campaign"

const SURFACE_SPECS := [
	{
		"file": "surface_2.json",
		"code": "S2",
		"title": "Relay Station Delta",
		"style": "ring",
		"size": "small",
		"seed": 8022,
		"unlock_wpn": PlayerExplorer.WeaponId.SHOTGUN,
		"target_enemies": 14,
	},
	{
		"file": "surface_3.json",
		"code": "S3",
		"title": "Cryo-Research Wing",
		"style": "hub",
		"size": "medium",
		"seed": 8033,
		"unlock_wpn": PlayerExplorer.WeaponId.SHOTGUN,
		"target_enemies": 18,
	},
	{
		"file": "surface_4.json",
		"code": "S4",
		"title": "Excavation Power Core",
		"style": "bsp",
		"size": "large",
		"seed": 8044,
		"unlock_wpn": PlayerExplorer.WeaponId.CROSSBOW,
		"target_enemies": 22,
	},
]

const SPECS := [
	{
		"level": 1,
		"title": "The Ashen Crypts",
		"style": "bsp",
		"size": "small",
		"seed": 1015,
		"boss": {"arch": EnemyBase.Archetype.PIT_FIEND, "name": "Pit Fiend, Lord of Ash", "hp_mult": 1.0, "role": "pit_fiend"},
		"unlock_wpn": PlayerExplorer.WeaponId.SHOTGUN,
		"secret_wpn": PlayerExplorer.WeaponId.CROSSBOW,
		"wall_mat": DungeonBuilder.MatId.STONE_BRICK,
		"floor_mat": DungeonBuilder.MatId.FLAGSTONE,
		"target_enemies": 20,
	},
	{
		"level": 2,
		"title": "The Sunken Catacombs",
		"style": "ring",
		"size": "medium",
		"seed": 2022,
		"boss": {"arch": EnemyBase.Archetype.STONE_BRUTE, "name": "Catacomb Warden", "hp_mult": 1.45, "role": "warden"},
		"unlock_wpn": PlayerExplorer.WeaponId.CROSSBOW,
		"secret_wpn": PlayerExplorer.WeaponId.MORTAR,
		"wall_mat": DungeonBuilder.MatId.STONE_BRICK,
		"floor_mat": DungeonBuilder.MatId.MOSS_STONE,
		"target_enemies": 22,
	},
	{
		"level": 3,
		"title": "The Obsidian Foundry",
		"style": "hub",
		"size": "medium",
		"seed": 3033,
		"boss": {"arch": EnemyBase.Archetype.PIT_FIEND, "name": "Ignis, Forge Fiend", "hp_mult": 1.15, "role": "ignis"},
		"unlock_wpn": PlayerExplorer.WeaponId.MORTAR,
		"secret_wpn": PlayerExplorer.WeaponId.MACHINEGUN,
		"wall_mat": DungeonBuilder.MatId.OBSIDIAN_RUNE,
		"floor_mat": DungeonBuilder.MatId.DARK_SLATE,
		"target_enemies": 24,
	},
	{
		"level": 4,
		"title": "The Ossuary Spire",
		"style": "bsp",
		"size": "large",
		"seed": 4044,
		"boss": {"arch": EnemyBase.Archetype.ASHEN_ACOLYTE, "name": "Ophanim, the All-Seeing", "hp_mult": 2.1, "role": "archon"},
		"unlock_wpn": PlayerExplorer.WeaponId.MACHINEGUN,
		"secret_wpn": PlayerExplorer.WeaponId.ASTRAL_STAFF,
		"wall_mat": DungeonBuilder.MatId.STONE_BRICK,
		"floor_mat": DungeonBuilder.MatId.DARK_SLATE,
		"target_enemies": 26,
	},
	{
		"level": 5,
		"title": "The Throne of Ash & Iron",
		"style": "gauntlet",
		"size": "large",
		"seed": 5055,
		"boss": {"arch": EnemyBase.Archetype.ASHEN_OVERLORD, "name": "Malakor, the Ashen Overlord", "hp_mult": 1.25, "role": "malakor"},
		"unlock_wpn": PlayerExplorer.WeaponId.ASTRAL_STAFF,
		"secret_wpn": PlayerExplorer.WeaponId.ASTRAL_STAFF,
		"wall_mat": DungeonBuilder.MatId.OBSIDIAN_RUNE,
		"floor_mat": DungeonBuilder.MatId.OBSIDIAN_RUNE,
		"target_enemies": 28,
	},
]


func _init() -> void:
	var abs_dir := ProjectSettings.globalize_path(CAMPAIGN_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var cs := DungeonBuilder.CELL_SIZE

	for spec in SPECS:
		var lv: int = int(spec["level"])
		var data: Dictionary = LevelGenerator.generate("dungeon", int(spec["seed"]), String(spec["style"]), String(spec["size"]))
		data["title"] = String(spec["title"])
		data["exit_mode"] = "boss"

		# Apply level-specific stone/moss/obsidian palette
		var wm: int = int(spec["wall_mat"])
		var fm: int = int(spec["floor_mat"])
		var cell_map := {}
		var floor_cells: Array = []
		for c in data["cells"]:
			var gx: int = int(c["x"])
			var gz: int = int(c["z"])
			cell_map[Vector2i(gx, gz)] = c
			if int(c["t"]) != DungeonBuilder.CellType.LAVA:
				c["wm"] = wm
				if int(c["fm"]) != DungeonBuilder.MatId.LAVA:
					c["fm"] = fm
			if int(c["t"]) == DungeonBuilder.CellType.FLOOR:
				floor_cells.append(c)

		# Punch a genuine Secret Wall + hidden alcove off an exterior floor cell
		var secret_pos_arr := [0.0, 0.0, 0.0]
		var secret_loot_arr := [0.0, 0.0, 0.0]
		var pstart := DungeonBuilder._arr_to_vec3(data["player_start"])
		var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		for fc in floor_cells:
			var gx: int = int(fc["x"])
			var gz: int = int(fc["z"])
			var fworld := Vector3((gx + 0.5) * cs, float(fc["fh"]), (gz + 0.5) * cs)
			if fworld.distance_to(pstart) < 12.0:
				continue
			var found := false
			for d in dirs:
				var sw: Vector2i = Vector2i(gx, gz) + d
				var alc: Vector2i = sw + d
				var alc2: Vector2i = alc + d
				if sw.x < 3 or sw.x >= DungeonBuilder.GRID_W - 3 or sw.y < 3 or sw.y >= DungeonBuilder.GRID_H - 3:
					continue
				if alc.x < 3 or alc.x >= DungeonBuilder.GRID_W - 3 or alc.y < 3 or alc.y >= DungeonBuilder.GRID_H - 3:
					continue
				if cell_map.has(sw) or cell_map.has(alc) or cell_map.has(alc2):
					continue
				# Check side neighbors of alcove are solid so it doesn't break into another room
				var perp := Vector2i(-d.y, d.x)
				if cell_map.has(alc + perp) or cell_map.has(alc - perp):
					continue
				var fh: float = float(fc["fh"])
				var ch: float = maxf(fh + 3.8, float(fc["ch"]))
				var sec_sid: int = maxi(1, int(fc.get("sid", 2)))
				var sw_cell := {"x": sw.x, "z": sw.y, "t": DungeonBuilder.CellType.SECRET_WALL, "fh": fh, "ch": ch, "sid": sec_sid, "wm": wm, "fm": fm, "cm": DungeonBuilder.MatId.DARK_SLATE}
				var alc_cell := {"x": alc.x, "z": alc.y, "t": DungeonBuilder.CellType.FLOOR, "fh": fh, "ch": ch, "sid": sec_sid, "wm": wm, "fm": fm, "cm": DungeonBuilder.MatId.DARK_SLATE}
				data["cells"].append(sw_cell)
				data["cells"].append(alc_cell)
				cell_map[sw] = sw_cell
				cell_map[alc] = alc_cell
				secret_pos_arr = [snappedf((sw.x + 0.5) * cs, 0.01), snappedf(fh, 0.01), snappedf((sw.y + 0.5) * cs, 0.01)]
				secret_loot_arr = [snappedf((alc.x + 0.5) * cs, 0.01), snappedf(fh, 0.01), snappedf((alc.y + 0.5) * cs, 0.01)]
				found = true
				break
			if found:
				break
		data["secret_pos"] = secret_pos_arr

		# Apply curated named Boss at existing boss_info pos
		var bpos: Array = data["boss_info"].get("pos", data["exit_pos"])
		var bspec: Dictionary = spec["boss"]
		data["boss_info"] = {
			"arch": int(bspec["arch"]),
			"pos": bpos,
			"name": String(bspec["name"]),
			"hp_mult": float(bspec["hp_mult"]),
			"role": String(bspec["role"]),
		}

		# Curated Weapon Pacing: 1 signature weapon unlock on the main path + early preview in Secret Alcove
		var unlock_wid: int = int(spec["unlock_wpn"])
		var secret_wid: int = int(spec["secret_wpn"])
		var wpn_out: Array = []
		var orig_wpns: Array = data.get("weapon_spawns", [])
		if orig_wpns.size() >= 1:
			var unlock_pos: Array = orig_wpns[mini(1, orig_wpns.size() - 1)]["pos"]
			wpn_out.append({"wid": unlock_wid, "pos": unlock_pos})
		if secret_loot_arr != [0.0, 0.0, 0.0]:
			if lv < 5:
				wpn_out.append({"wid": secret_wid, "pos": secret_loot_arr})
			data["pickup_spawns"].append({"kind": PickupItem.Kind.ARMOR, "pos": secret_loot_arr})
		data["weapon_spawns"] = wpn_out

		# Ensure rich sustain loop: 10 breakable urns, 4 spike traps, generous pickups, and target enemy count
		var rng := RandomNumberGenerator.new()
		rng.seed = int(spec["seed"]) + 777
		var pick_floor_info := func() -> Dictionary:
			for _tries in 40:
				var fc: Dictionary = floor_cells[rng.randi() % floor_cells.size()]
				var wp := Vector3((int(fc["x"]) + 0.5) * cs, float(fc["fh"]), (int(fc["z"]) + 0.5) * cs)
				var fsid: int = int(fc.get("sid", 1))
				if wp.distance_to(pstart) > 10.0 and fsid > 0:
					return {"pos": [snappedf(wp.x, 0.01), snappedf(wp.y, 0.01), snappedf(wp.z, 0.01)], "sid": fsid}
			return {"pos": [snappedf(pstart.x, 0.01), snappedf(pstart.y, 0.01), snappedf(pstart.z, 0.01)], "sid": 1}
		var pick_floor := func() -> Array:
			return pick_floor_info.call()["pos"]

		# Sanitize any legacy loot/kind == 0 (IRON_KEY) so only the single curated key_pos grants keys
		for u_it in data["urn_spawns"]:
			if u_it is Dictionary and int(u_it.get("loot", 0)) == PickupItem.Kind.IRON_KEY:
				u_it["loot"] = PickupItem.Kind.AMMO
		while data["urn_spawns"].size() < 10:
			data["urn_spawns"].append({"pos": pick_floor.call(), "loot": 1 + (data["urn_spawns"].size() % 3)})
		while data["trap_spawns"].size() < 4:
			data["trap_spawns"].append(pick_floor.call())
		while data["pickup_spawns"].size() < 14:
			data["pickup_spawns"].append({"kind": 1 + (data["pickup_spawns"].size() % 3), "pos": pick_floor.call()})

		var enemy_pool := [
			EnemyBase.Archetype.SKELETON_WARRIOR,
			EnemyBase.Archetype.BONE_ARCHER,
			EnemyBase.Archetype.CRYPT_HOUND,
			EnemyBase.Archetype.STONE_BRUTE,
			EnemyBase.Archetype.FLOATING_IMP,
			EnemyBase.Archetype.ASHEN_ACOLYTE,
		]
		# Guarantee all 6 regular archetypes are represented on Level 1 (plus boss = 7)
		if lv == 1:
			var seen_a := {}
			for es in data["enemy_spawns"]:
				seen_a[int(es["arch"])] = true
			for req_a in enemy_pool:
				if not seen_a.has(req_a):
					var fi: Dictionary = pick_floor_info.call()
					data["enemy_spawns"].append({"arch": req_a, "pos": fi["pos"], "sid": int(fi["sid"])})
		var target_en: int = int(spec["target_enemies"])
		while data["enemy_spawns"].size() < target_en:
			var fi2: Dictionary = pick_floor_info.call()
			data["enemy_spawns"].append({"arch": enemy_pool[rng.randi() % enemy_pool.size()], "pos": fi2["pos"], "sid": int(fi2["sid"])})
		if data["enemy_spawns"].size() > target_en + 4:
			data["enemy_spawns"].resize(target_en + 4)

		# Level-specific spatial twists: L2 shallow water, L3 furnace vents, L4 jump pads, L5 combined vents + jump pads
		var wz_out: Array = []
		var fv_out: Array = []
		if lv < 4:
			data["jump_pads"] = []
		if lv == 2:
			for _w in 2:
				var fc: Dictionary = floor_cells[rng.randi() % floor_cells.size()]
				var gx: int = int(fc["x"])
				var gz: int = int(fc["z"])
				wz_out.append([gx - 1, gz - 1, gx + 1, gz + 1, float(fc["fh"])])
		elif lv == 3:
			for _f in 4:
				fv_out.append(pick_floor.call())
		elif lv == 4:
			while data["jump_pads"].size() < 4:
				data["jump_pads"].append({"pos": pick_floor.call(), "vel_y": 14.5})
		elif lv == 5:
			for _f in 2:
				fv_out.append(pick_floor.call())
			while data["jump_pads"].size() < 2:
				data["jump_pads"].append({"pos": pick_floor.call(), "vel_y": 14.5})
		data["water_zones"] = wz_out
		data["furnace_vents"] = fv_out

		# Ensure every Crypt level has at least a small glowing lava hazard pit (with automatic escape ramps)
		var lava_cnt := 0
		for c in data["cells"]:
			if int(c["t"]) == DungeonBuilder.CellType.LAVA:
				lava_cnt += 1
		if lava_cnt == 0:
			for fc in floor_cells:
				var gx: int = int(fc["x"])
				var gz: int = int(fc["z"])
				var fworld := Vector3((gx + 0.5) * cs, float(fc["fh"]), (gz + 0.5) * cs)
				if fworld.distance_to(pstart) < 12.0:
					continue
				if cell_map.has(Vector2i(gx + 1, gz)) and cell_map.has(Vector2i(gx - 1, gz)) and cell_map.has(Vector2i(gx, gz + 1)) and cell_map.has(Vector2i(gx, gz - 1)):
					fc["t"] = DungeonBuilder.CellType.LAVA
					fc["fm"] = DungeonBuilder.MatId.LAVA
					fc["fh"] = snappedf(float(fc["fh"]) - 1.2, 0.1)
					lava_cnt += 1
					if lava_cnt >= 2:
						break

		var out_path := abs_dir.path_join("level_%d.json" % lv)
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		f.store_string(JSON.stringify(data, "\t"))
		f.close()
		print("  [BAKED] L%d %s | %s/%s | Rooms: %d | Cells: %d | Enemies: %d | Urns: %d | Traps: %d | Secret: %s" % [
			lv, String(spec["title"]), String(spec["size"]).to_upper(), String(spec["style"]).to_upper(),
			int(data["room_count"]), data["cells"].size(), data["enemy_spawns"].size(),
			data["urn_spawns"].size(), data["trap_spawns"].size(), str(secret_pos_arr != [0.0, 0.0, 0.0])
		])

	# Bake Episode 1 Surface Outpost levels S2, S3, S4 (S1 remains handcrafted)
	for sspec in SURFACE_SPECS:
		var sdata: Dictionary = LevelGenerator.generate("facility", int(sspec["seed"]), String(sspec["style"]), String(sspec["size"]))
		sdata["title"] = String(sspec["title"])
		sdata["theme"] = "facility"
		sdata["exit_mode"] = "exit_switch"
		sdata["boss_info"] = {}

		var scell_map := {}
		var sfloor_cells: Array = []
		for c in sdata["cells"]:
			scell_map[Vector2i(int(c["x"]), int(c["z"]))] = c
			if int(c["t"]) == DungeonBuilder.CellType.FLOOR:
				sfloor_cells.append(c)

		# Punch a hidden Secret Maintenance Panel alcove
		var s_sec_pos := [0.0, 0.0, 0.0]
		var s_sec_loot := [0.0, 0.0, 0.0]
		var spstart := DungeonBuilder._arr_to_vec3(sdata["player_start"])
		for fc in sfloor_cells:
			var gx: int = int(fc["x"])
			var gz: int = int(fc["z"])
			var fworld := Vector3((gx + 0.5) * cs, float(fc["fh"]), (gz + 0.5) * cs)
			if fworld.distance_to(spstart) < 12.0:
				continue
			var sfound := false
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var sw: Vector2i = Vector2i(gx, gz) + d
				var alc: Vector2i = sw + d
				var alc2: Vector2i = alc + d
				if sw.x < 3 or sw.x >= DungeonBuilder.GRID_W - 3 or sw.y < 3 or sw.y >= DungeonBuilder.GRID_H - 3:
					continue
				if alc.x < 3 or alc.x >= DungeonBuilder.GRID_W - 3 or alc.y < 3 or alc.y >= DungeonBuilder.GRID_H - 3:
					continue
				if scell_map.has(sw) or scell_map.has(alc) or scell_map.has(alc2):
					continue
				var perp := Vector2i(-d.y, d.x)
				if scell_map.has(alc + perp) or scell_map.has(alc - perp):
					continue
				var fh: float = float(fc["fh"])
				var ch: float = maxf(fh + 3.8, float(fc["ch"]))
				var s_sec_sid: int = maxi(1, int(fc.get("sid", 2)))
				var sw_c := {"x": sw.x, "z": sw.y, "t": DungeonBuilder.CellType.SECRET_WALL, "fh": fh, "ch": ch, "sid": s_sec_sid, "wm": DungeonBuilder.MatId.STEEL_PANEL, "fm": DungeonBuilder.MatId.HAZARD_FLOOR, "cm": DungeonBuilder.MatId.STEEL_PANEL}
				var alc_c := {"x": alc.x, "z": alc.y, "t": DungeonBuilder.CellType.FLOOR, "fh": fh, "ch": ch, "sid": s_sec_sid, "wm": DungeonBuilder.MatId.STEEL_PANEL, "fm": DungeonBuilder.MatId.HAZARD_FLOOR, "cm": DungeonBuilder.MatId.STEEL_PANEL}
				sdata["cells"].append(sw_c)
				sdata["cells"].append(alc_c)
				scell_map[sw] = sw_c
				scell_map[alc] = alc_c
				s_sec_pos = [snappedf((sw.x + 0.5) * cs, 0.01), snappedf(fh, 0.01), snappedf((sw.y + 0.5) * cs, 0.01)]
				s_sec_loot = [snappedf((alc.x + 0.5) * cs, 0.01), snappedf(fh, 0.01), snappedf((alc.y + 0.5) * cs, 0.01)]
				sfound = true
				break
			if sfound:
				break
		sdata["secret_pos"] = s_sec_pos

		# Curated Surface weapon pacing (1 main weapon pickup; bonus armor/ammo in secret panel)
		var orig_sw: Array = sdata.get("weapon_spawns", [])
		var sw_out: Array = []
		if orig_sw.size() >= 1:
			sw_out.append({"wid": int(sspec["unlock_wpn"]), "pos": orig_sw[mini(1, orig_sw.size() - 1)]["pos"]})
		sdata["weapon_spawns"] = sw_out
		if s_sec_loot != [0.0, 0.0, 0.0]:
			sdata["pickup_spawns"].append({"kind": PickupItem.Kind.ARMOR, "pos": s_sec_loot})
			sdata["pickup_spawns"].append({"kind": PickupItem.Kind.AMMO, "pos": s_sec_loot})

		var srng := RandomNumberGenerator.new()
		srng.seed = int(sspec["seed"]) + 333
		var pick_sfloor_info := func() -> Dictionary:
			for _tries in 40:
				var fc: Dictionary = sfloor_cells[srng.randi() % sfloor_cells.size()]
				var wp := Vector3((int(fc["x"]) + 0.5) * cs, float(fc["fh"]), (int(fc["z"]) + 0.5) * cs)
				var fsid: int = int(fc.get("sid", 1))
				if wp.distance_to(spstart) > 10.0 and fsid > 0:
					return {"pos": [snappedf(wp.x, 0.01), snappedf(wp.y, 0.01), snappedf(wp.z, 0.01)], "sid": fsid}
			return {"pos": [snappedf(spstart.x, 0.01), snappedf(spstart.y, 0.01), snappedf(spstart.z, 0.01)], "sid": 1}
		var pick_sfloor := func() -> Array:
			return pick_sfloor_info.call()["pos"]

		# Surface facilities should not have arcane jump pads or accidental IRON_KEY urn loot
		sdata["jump_pads"] = []
		for su in sdata["urn_spawns"]:
			if su is Dictionary and int(su.get("loot", 0)) == PickupItem.Kind.IRON_KEY:
				su["loot"] = PickupItem.Kind.AMMO
		while sdata["urn_spawns"].size() < 8:
			sdata["urn_spawns"].append({"pos": pick_sfloor.call(), "loot": 1 + (sdata["urn_spawns"].size() % 3)})
		while sdata["pickup_spawns"].size() < 12:
			sdata["pickup_spawns"].append({"kind": 1 + (sdata["pickup_spawns"].size() % 3), "pos": pick_sfloor.call()})

		var s_epool := [
			EnemyBase.Archetype.SKELETON_WARRIOR,
			EnemyBase.Archetype.CRYPT_HOUND,
			EnemyBase.Archetype.BONE_ARCHER,
			EnemyBase.Archetype.FLOATING_IMP,
			EnemyBase.Archetype.STONE_BRUTE,
		]
		var target_sen: int = int(sspec["target_enemies"])
		while sdata["enemy_spawns"].size() < target_sen:
			var sfi: Dictionary = pick_sfloor_info.call()
			sdata["enemy_spawns"].append({"arch": s_epool[srng.randi() % s_epool.size()], "pos": sfi["pos"], "sid": int(sfi["sid"])})
		if sdata["enemy_spawns"].size() > target_sen + 3:
			sdata["enemy_spawns"].resize(target_sen + 3)

		var sout_path := abs_dir.path_join(String(sspec["file"]))
		var sf := FileAccess.open(sout_path, FileAccess.WRITE)
		sf.store_string(JSON.stringify(sdata, "\t"))
		sf.close()
		print("  [BAKED] %s %s | %s/%s | Rooms: %d | Cells: %d | Props: %d | Enemies: %d | Secret: %s" % [
			String(sspec["code"]), String(sspec["title"]), String(sspec["size"]).to_upper(), String(sspec["style"]).to_upper(),
			int(sdata["room_count"]), sdata["cells"].size(), sdata["props"].size(), sdata["enemy_spawns"].size(), str(s_sec_pos != [0.0, 0.0, 0.0])
		])

	print("ALL CAMPAIGN LEVELS (S2-S4 + L1-L5) BAKED TO godot/levels/campaign/")
	quit(0)
