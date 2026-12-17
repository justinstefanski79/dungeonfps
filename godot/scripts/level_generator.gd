class_name LevelGenerator
extends RefCounted

# Multi-archetype procedural starter-map generator for the 3D Level Editor.
# Supports 4 distinct layout algorithms:
#   - "bsp"      : Recursive Binary Space Partitioning + MST + flanking loop corridors
#   - "hub"      : Central Atrium / Reactor Hub with radial spoke wings
#   - "ring"     : Perimeter Loop wrapping a central Open-Sky Courtyard or Lava Chasm
#   - "gauntlet" : Multi-Tier Ascending/Descending Spine (randomly rotated N/S/E/W)
#   - "random"   : Picks one of the 4 archetypes at random
#
# Universal Graph-Grammar Solver guarantees on every layout:
#   Start Room -> connected multi-elevation rooms -> Locked Gate (single choke into End Room)
#   -> guaranteed reachable Key before the gate -> End Room (Boss for Dungeon, Exit Switch for Facility).

const LAYOUT_STYLES := ["bsp", "hub", "ring", "gauntlet"]
const SIZE_TIERS := ["small", "medium", "large"]


static func generate(theme: String = "dungeon", seed_val: int = 0, layout_style: String = "random", size_tier: String = "random") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	if seed_val != 0:
		rng.seed = seed_val
	else:
		rng.randomize()

	var style := layout_style.to_lower()
	if style == "random" or not (style in LAYOUT_STYLES):
		style = LAYOUT_STYLES[rng.randi() % LAYOUT_STYLES.size()]

	var sz := size_tier.to_lower()
	if sz == "random" or not (sz in SIZE_TIERS):
		var roll := rng.randf()
		if roll < 0.25:
			sz = "small"
		elif roll < 0.65:
			sz = "medium"
		else:
			sz = "large"

	var is_fac := (theme == "facility")
	var wm := DungeonBuilder.MatId.CONCRETE_WALL if is_fac else DungeonBuilder.MatId.STONE_BRICK
	var fm := DungeonBuilder.MatId.FACILITY_FLOOR if is_fac else DungeonBuilder.MatId.FLAGSTONE
	var cm := DungeonBuilder.MatId.STEEL_PANEL if is_fac else DungeonBuilder.MatId.DARK_SLATE
	var alt_fm := DungeonBuilder.MatId.HAZARD_FLOOR if is_fac else DungeonBuilder.MatId.MOSS_STONE
	var alt_wm := DungeonBuilder.MatId.STEEL_PANEL if is_fac else DungeonBuilder.MatId.OBSIDIAN_RUNE
	var cs := DungeonBuilder.CELL_SIZE

	var grid: Dictionary = {}
	var door_cells: Dictionary = {} # Vector2i -> true (keep clear of props/pillars)

	var set_cell := func(gx: int, gz: int, ctype: int, fh: float, ch: float,
			c_wm: int = wm, c_fm: int = fm, sky: bool = false, rot: int = -1, c_sid: int = 0) -> void:
		if gx < 2 or gx >= DungeonBuilder.GRID_W - 2 or gz < 2 or gz >= DungeonBuilder.GRID_H - 2:
			return
		var d := {
			"x": gx, "z": gz, "t": ctype,
			"fh": snappedf(fh, 0.1),
			"ch": snappedf(maxf(ch, fh + 3.2), 0.1),
			"sid": c_sid,
			"wm": c_wm, "fm": c_fm, "cm": cm,
		}
		if sky:
			d["sky"] = true
		if rot >= 0:
			d["rot"] = rot
		grid[Vector2i(gx, gz)] = d

	# 1. Generate rooms & graph edges using the chosen archetype & size tier
	var layout: Dictionary
	match style:
		"bsp":
			layout = _layout_bsp(rng, sz)
		"hub":
			layout = _layout_hub(rng, sz)
		"ring":
			layout = _layout_ring(rng, sz)
		"gauntlet":
			layout = _layout_gauntlet(rng, sz)
		_:
			layout = _layout_bsp(rng, sz)

	var rooms: Array = layout["rooms"]
	var raw_edges: Array = layout["edges"]
	var start_idx: int = int(layout.get("start_idx", 0))

	# 2. Graph-Grammar Progression Solver (BFS from Start)
	var n_rooms := rooms.size()
	var adj: Array = []
	for _i in n_rooms:
		adj.append([])
	for e in raw_edges:
		var a: int = int(e[0])
		var b: int = int(e[1])
		if a != b and a >= 0 and a < n_rooms and b >= 0 and b < n_rooms:
			if not (b in adj[a]):
				adj[a].append(b)
			if not (a in adj[b]):
				adj[b].append(a)

	# BFS distances from start_idx
	var dist: Array[int] = []
	var parent: Array[int] = []
	for _i in n_rooms:
		dist.append(-1)
		parent.append(-1)
	var q: Array[int] = [start_idx]
	dist[start_idx] = 0
	while not q.is_empty():
		var u: int = q.pop_front()
		for v in adj[u]:
			if dist[v] == -1:
				dist[v] = dist[u] + 1
				parent[v] = u
				q.append(v)

	# Pick End room = farthest reachable room from Start
	var end_idx := start_idx
	var max_d := -1
	for i in n_rooms:
		if dist[i] > max_d:
			max_d = dist[i]
			end_idx = i
	if end_idx == start_idx and n_rooms > 1:
		end_idx = n_rooms - 1

	# Enforce single choke-point edge into End room so the Locked Gate cannot be bypassed!
	var end_gate_parent: int = parent[end_idx]
	if end_gate_parent < 0:
		end_gate_parent = 0 if end_idx != 0 else 1

	var final_edges: Array = []
	var edge_seen := {}
	for e in raw_edges:
		var a: int = int(e[0])
		var b: int = int(e[1])
		if a == b:
			continue
		# Drop any alternate entrance to end_idx except its BFS tree parent
		if (a == end_idx and b != end_gate_parent) or (b == end_idx and a != end_gate_parent):
			continue
		var lo := mini(a, b)
		var hi := maxi(a, b)
		var ek := Vector2i(lo, hi)
		if edge_seen.has(ek):
			continue
		edge_seen[ek] = true
		var is_gate := (lo == mini(end_idx, end_gate_parent) and hi == maxi(end_idx, end_gate_parent))
		# Order gate edge from parent -> end_idx so locked gate faces properly
		if is_gate:
			final_edges.append([end_gate_parent, end_idx, "locked_gate"])
		else:
			final_edges.append([a, b, "door"])

	# Ensure the gate edge exists even if raw_edges lacked it
	var has_gate_edge := false
	for fe in final_edges:
		if String(fe[2]) == "locked_gate":
			has_gate_edge = true
			break
	if not has_gate_edge:
		final_edges.append([end_gate_parent, end_idx, "locked_gate"])

	# Pick Key room = farthest room from Start that is NOT start_idx and NOT end_idx
	var key_idx := -1
	var best_kd := -1
	for i in n_rooms:
		if i == start_idx or i == end_idx:
			continue
		# Prefer a room that isn't the gate parent itself if another deep room exists
		var score := dist[i] * 2 + (0 if i == end_gate_parent else 1)
		if score > best_kd:
			best_kd = score
			key_idx = i
	if key_idx < 0:
		key_idx = end_gate_parent

	# Assign roles, distinct per-room sector IDs (0=start, 1..5=mid progression, 6=end), and progressive elevations
	var elev_dir := 1.0 if rng.randf() < 0.72 else -1.0 # mostly ascending, occasionally descending!
	var other_roles := ["catwalk", "armory", "lab", "substation", "combat"]
	var other_ri := 0
	var mid_sid_cursor := 0
	for i in n_rooms:
		var r: Dictionary = rooms[i]
		if i == start_idx:
			r["role"] = "start"
			r["sid"] = 0
		elif i == end_idx:
			r["role"] = "end"
			r["sid"] = 6
		elif i == key_idx:
			r["role"] = "key_room"
			r["sid"] = 4
		elif i == end_gate_parent:
			r["role"] = other_roles[other_ri % other_roles.size()]
			other_ri += 1
			r["sid"] = 5
		elif style == "hub" and i == int(layout.get("hub_idx", -1)):
			r["role"] = "catwalk"
			r["sid"] = 1
		elif style == "ring" and bool(r.get("is_center", false)):
			r["role"] = "catwalk"
			r["sid"] = 3
		else:
			r["role"] = other_roles[other_ri % other_roles.size()]
			other_ri += 1
			mid_sid_cursor += 1
			r["sid"] = 1 + ((mid_sid_cursor - 1) % 3) # distributes across sectors 1, 2, 3

		# Assign smooth height per BFS depth (capped to 0..2.4m or -1.6..0.8m)
		var d_step := maxi(0, dist[i])
		var fh: float = clampf(float(d_step) * 0.8 * elev_dir, -1.6, 2.4)
		if r["role"] == "start":
			fh = 0.0
		elif r["role"] == "catwalk":
			fh = snappedf(clampf(fh, 0.0, 1.6), 0.8)
		var ceil_bonus := 6.2 if (r["role"] == "catwalk" or r["role"] == "end") else (4.2 + rng.randi_range(0, 2) * 0.8)
		r["fh"] = snappedf(fh, 0.1)
		r["ch"] = snappedf(fh + ceil_bonus, 0.1)

	# 3. Carve rooms with varied shapes (Rect, L-shape, Chamfered, Catwalk Chasm, Courtyard)
	for ri in n_rooms:
		var r: Dictionary = rooms[ri]
		var role: String = String(r["role"])
		var x0: int = int(r["x0"])
		var z0: int = int(r["z0"])
		var x1: int = int(r["x1"])
		var z1: int = int(r["z1"])
		var cx: int = int(r["cx"])
		var cz: int = int(r["cz"])
		var rw: int = int(r["rw"])
		var rh: int = int(r["rh"])
		var fh: float = float(r["fh"])
		var ch: float = float(r["ch"])
		var r_sid: int = int(r.get("sid", 1))

		var open_sky := is_fac and (role == "start" or bool(r.get("open_sky", false)))
		var r_wm := alt_wm if (role == "end" or role == "armory" or role == "substation") else wm
		var r_fm := alt_fm if (role == "key_room" or role == "armory" or role == "substation") else fm

		# Optional room shape variation (chamfered corners on large rooms)
		var chamfer := (rw >= 7 and rh >= 7 and role in ["combat", "end", "lab"] and rng.randf() < 0.45)

		for gz in range(z0, z1 + 1):
			for gx in range(x0, x1 + 1):
				if chamfer:
					var corner_x := (gx == x0 or gx == x1)
					var corner_z := (gz == z0 or gz == z1)
					if corner_x and corner_z:
						continue
				set_cell.call(gx, gz, DungeonBuilder.CellType.FLOOR, fh, ch, r_wm, r_fm, open_sky, -1, r_sid)

		# Special interior geometry for Catwalk / Chasm rooms
		if role == "catwalk" and rw >= 6 and rh >= 6:
			var pit_h: float = fh - 1.6
			var pit_type := DungeonBuilder.CellType.LAVA if not is_fac else DungeonBuilder.CellType.FLOOR
			var pit_fm := DungeonBuilder.MatId.LAVA if not is_fac else DungeonBuilder.MatId.HAZARD_FLOOR
			for gz in range(z0 + 1, z1):
				for gx in range(x0 + 1, x1):
					var on_catwalk := (absi(gx - cx) <= 1) or (absi(gz - cz) <= 1)
					if not on_catwalk:
						set_cell.call(gx, gz, pit_type, pit_h, ch, r_wm, pit_fm, false, -1, r_sid)
		# Symmetrical pillars in large combat/end/hub rooms
		elif (role in ["combat", "end", "lab"]) and rw >= 6 and rh >= 6:
			for px in [x0 + 1, x1 - 1]:
				for pz in [z0 + 1, z1 - 1]:
					if grid.has(Vector2i(px, pz)):
						set_cell.call(px, pz, DungeonBuilder.CellType.PILLAR, fh, ch, r_wm, r_fm, false, -1, r_sid)

	# Special Ring centerpiece: carve an open-sky courtyard (Facility) or glowing lava chasm (Dungeon) in the middle!
	if style == "ring":
		var rc: Vector2i = layout.get("center", Vector2i(22, 22))
		var chalf: int = int(layout.get("center_half", 5))
		var c_fh := -0.8 if not is_fac else 0.0
		var c_ch := 9.6
		var c_type := DungeonBuilder.CellType.LAVA if not is_fac else DungeonBuilder.CellType.FLOOR
		var c_fm := DungeonBuilder.MatId.LAVA if not is_fac else DungeonBuilder.MatId.HAZARD_FLOOR
		for gz in range(rc.y - chalf, rc.y + chalf + 1):
			for gx in range(rc.x - chalf, rc.x + chalf + 1):
				var on_bridge := (absi(gx - rc.x) <= 1) or (absi(gz - rc.y) <= 1)
				if on_bridge:
					set_cell.call(gx, gz, DungeonBuilder.CellType.FLOOR, 0.8, c_ch, alt_wm, fm, is_fac, -1, 3)
				else:
					set_cell.call(gx, gz, c_type, c_fh, c_ch, alt_wm, c_fm, is_fac, -1, 3)

	# 4. Carve corridors, auto-connect stairs, doors, and locked gate
	var gate_pos_arr := [0.0, 0.0, 0.0]

	for e in final_edges:
		var ra: Dictionary = rooms[int(e[0])]
		var rb: Dictionary = rooms[int(e[1])]
		var door_kind: String = String(e[2])
		var x: int = int(ra["cx"])
		var z: int = int(ra["cz"])
		var tx: int = int(rb["cx"])
		var tz: int = int(rb["cz"])
		var fh_a: float = float(ra["fh"])
		var fh_b: float = float(rb["fh"])
		var sid_a: int = int(ra.get("sid", 1))
		var sid_b: int = int(rb.get("sid", 1))
		var corr_sid: int = 5 if door_kind == "locked_gate" else (sid_b if sid_b > 0 else sid_a)
		var ch_c: float = maxf(maxf(fh_a, fh_b) + 3.8, 4.2)

		var path: Array[Vector2i] = []
		var cur := Vector2i(x, z)
		var z_first := rng.randf() < 0.5
		if z_first:
			while cur.y != tz:
				cur.y += 1 if tz > cur.y else -1
				path.append(cur)
			while cur.x != tx:
				cur.x += 1 if tx > cur.x else -1
				path.append(cur)
		else:
			while cur.x != tx:
				cur.x += 1 if tx > cur.x else -1
				path.append(cur)
			while cur.y != tz:
				cur.y += 1 if tz > cur.y else -1
				path.append(cur)

		# Collect exterior corridor tiles
		var corr: Array[Vector2i] = []
		for pt in path:
			if not grid.has(pt):
				corr.append(pt)
			else:
				# Clear pillars that sit directly on a corridor entry line
				if int(grid[pt].t) == DungeonBuilder.CellType.PILLAR:
					grid[pt].t = DungeonBuilder.CellType.FLOOR
				door_cells[pt] = true

		# If two rooms touch directly (0 exterior tiles), punch a door/gate on the shared boundary
		if corr.is_empty() and not path.is_empty():
			var mid_pt: Vector2i = path[path.size() / 2]
			var dt := DungeonBuilder.CellType.LOCKED_GATE if door_kind == "locked_gate" else DungeonBuilder.CellType.DOOR
			var axis_ns := absi(tx - x) > absi(tz - z)
			set_cell.call(mid_pt.x, mid_pt.y, dt, minf(fh_a, fh_b), ch_c, wm, fm, false, 1 if axis_ns else 0, corr_sid)
			door_cells[mid_pt] = true
			if door_kind == "locked_gate":
				gate_pos_arr = [snappedf((mid_pt.x + 0.5) * cs, 0.01), snappedf(minf(fh_a, fh_b), 0.01), snappedf((mid_pt.y + 0.5) * cs, 0.01)]
			continue

		var total_c := corr.size()
		var door_placed := false
		var stair_placed := false
		var h_diff := absf(fh_b - fh_a)

		for ci in total_c:
			var pt: Vector2i = corr[ci]
			door_cells[pt] = true
			var frac := float(ci + 1) / float(maxi(1, total_c + 1))
			var cur_fh := fh_a if frac < 0.5 else fh_b

			var nxt: Vector2i = corr[ci + 1] if ci + 1 < total_c else Vector2i(tx, tz)
			var prv: Vector2i = corr[ci - 1] if ci > 0 else Vector2i(x, z)
			var step_v := nxt - pt
			if step_v == Vector2i.ZERO:
				step_v = pt - prv
			var axis_ns := absi(step_v.x) > absi(step_v.y)

			# Place smart auto-connect stairs at elevation change (handles up to 2.4m smoothly)
			if not stair_placed and h_diff > 0.15 and ci == int(total_c / 2):
				var climbing_to_b := fh_b > fh_a
				var sdir := step_v if climbing_to_b else -step_v
				var st_type := DungeonBuilder.CellType.STAIRS_N
				if sdir.x > 0: st_type = DungeonBuilder.CellType.STAIRS_E
				elif sdir.x < 0: st_type = DungeonBuilder.CellType.STAIRS_W
				elif sdir.y > 0: st_type = DungeonBuilder.CellType.STAIRS_S
				else: st_type = DungeonBuilder.CellType.STAIRS_N
				set_cell.call(pt.x, pt.y, st_type, minf(fh_a, fh_b), ch_c, wm, fm, false, -1, corr_sid)
				stair_placed = true
				continue

			# Place Door or Locked Gate
			var place_gate_here := (door_kind == "locked_gate" and not door_placed and (ci == 0 or ci == total_c - 1))
			var place_door_here := (door_kind == "door" and not door_placed and ci == 0 and total_c >= 2)
			if place_gate_here or place_door_here:
				var dt := DungeonBuilder.CellType.LOCKED_GATE if door_kind == "locked_gate" else DungeonBuilder.CellType.DOOR
				var dfh := fh_a if ci == 0 else fh_b
				set_cell.call(pt.x, pt.y, dt, dfh, ch_c, wm, fm, false, 1 if axis_ns else 0, corr_sid)
				if door_kind == "locked_gate":
					gate_pos_arr = [snappedf((pt.x + 0.5) * cs, 0.01), snappedf(dfh, 0.01), snappedf((pt.y + 0.5) * cs, 0.01)]
				door_placed = true
				continue

			set_cell.call(pt.x, pt.y, DungeonBuilder.CellType.FLOOR, cur_fh, ch_c, wm, fm, false, -1, corr_sid)

	# 5. Punch decorative Windows alongside doors & observation walls
	var windows_added := 0
	for k in grid.keys():
		if windows_added >= 6:
			break
		var c: Dictionary = grid[k]
		if int(c.t) != DungeonBuilder.CellType.DOOR:
			continue
		var rot_d: int = int(c.get("rot", 0))
		var side_off := Vector2i(0, 1) if (rot_d % 2 == 1) else Vector2i(1, 0)
		var fwd_off := Vector2i(1, 0) if (rot_d % 2 == 1) else Vector2i(0, 1)
		for cand in [k + side_off, k - side_off]:
			if grid.has(cand):
				continue
			if grid.has(cand + fwd_off) and grid.has(cand - fwd_off):
				set_cell.call(cand.x, cand.y, DungeonBuilder.CellType.WINDOW, float(c.fh), float(c.ch), wm, fm, false, rot_d)
				windows_added += 1
				break

	# 6. Helper to safely pick an open floor position inside a room (avoids pillars, lava, doors)
	var room_pt := func(r: Dictionary, ox: int = 0, oz: int = 0) -> Array:
		var px := clampi(int(r["cx"]) + ox, int(r["x0"]) + 1, int(r["x1"]) - 1)
		var pz := clampi(int(r["cz"]) + oz, int(r["z0"]) + 1, int(r["z1"]) - 1)
		var key_v := Vector2i(px, pz)
		if not grid.has(key_v) or int(grid[key_v].t) != DungeonBuilder.CellType.FLOOR:
			key_v = Vector2i(int(r["cx"]), int(r["cz"]))
		var fy: float = float(r["fh"])
		if grid.has(key_v):
			fy = float(grid[key_v].fh)
		return [snappedf((key_v.x + 0.5) * cs, 0.01), snappedf(fy, 0.01), snappedf((key_v.y + 0.5) * cs, 0.01)]

	var r_start: Dictionary = rooms[start_idx]
	var r_key: Dictionary = rooms[key_idx]
	var r_end: Dictionary = rooms[end_idx]

	var player_start: Array = room_pt.call(r_start, 0, 1)
	var key_pos: Array = room_pt.call(r_key, 0, 0)
	var exit_pos: Array = room_pt.call(r_end, 0, -1)

	# 7. Populate Lights, Weapons, Pickups, Urns, Traps, Jump Pads, Enemies, Boss & Facility Props
	var lights: Array = []
	var weapon_spawns: Array = []
	var pickup_spawns: Array = []
	var urn_spawns: Array = []
	var trap_spawns: Array = []
	var jump_pads: Array = []
	var enemy_spawns: Array = []
	var props: Array = []

	var lkind := "facility" if is_fac else "torch"
	var light_pool := [EnemyBase.Archetype.SKELETON_WARRIOR, EnemyBase.Archetype.CRYPT_HOUND, EnemyBase.Archetype.BONE_ARCHER]
	var heavy_pool := [EnemyBase.Archetype.STONE_BRUTE, EnemyBase.Archetype.FLOATING_IMP, EnemyBase.Archetype.ASHEN_ACOLYTE, EnemyBase.Archetype.BONE_ARCHER]
	var heavy_wpns := [PlayerExplorer.WeaponId.CROSSBOW, PlayerExplorer.WeaponId.MORTAR, PlayerExplorer.WeaponId.MACHINEGUN, PlayerExplorer.WeaponId.ASTRAL_STAFF]
	var placed_heavy_wpn := false

	# Start room weapons & ammo
	weapon_spawns.append({"wid": PlayerExplorer.WeaponId.REVOLVER, "pos": room_pt.call(r_start, -1, -1)})
	pickup_spawns.append({"kind": PickupItem.Kind.AMMO, "pos": room_pt.call(r_start, 1, -1)})
	# Key room shotgun
	weapon_spawns.append({"wid": PlayerExplorer.WeaponId.SHOTGUN, "pos": room_pt.call(r_key, 1, 1)})

	for i in n_rooms:
		var r: Dictionary = rooms[i]
		var role: String = String(r["role"])
		if int(r["rw"]) >= 9 or int(r["rh"]) >= 9:
			lights.append({"kind": lkind, "pos": room_pt.call(r, -2, -1)})
			lights.append({"kind": lkind, "pos": room_pt.call(r, 2, 1)})
		else:
			lights.append({"kind": lkind, "pos": room_pt.call(r, 0, 0)})

		if role == "start":
			if is_fac:
				props.append({"kind": "comm_terminal", "pos": room_pt.call(r, -2, 1), "rot": PI * 0.5})
				props.append({"kind": "supply_crate", "pos": room_pt.call(r, 2, 1), "rot": 0.25})
			else:
				props.append({"kind": "stone_sarcophagus", "pos": room_pt.call(r, -2, 0), "rot": PI * 0.5})
				props.append({"kind": "bone_cluster", "pos": room_pt.call(r, 2, -1), "rot": 0.4})
			continue

		if role == "end":
			urn_spawns.append({"pos": room_pt.call(r, -2, 2), "loot": PickupItem.Kind.AMMO})
			if is_fac:
				props.append({"kind": "wall_monitor_bank", "pos": room_pt.call(r, -2, -2), "rot": 0.0})
				props.append({"kind": "facility_console", "pos": room_pt.call(r, 2, -2), "rot": 0.0})
				props.append({"kind": "comm_terminal", "pos": room_pt.call(r, -2, 2), "rot": PI * 0.5})
			else:
				props.append({"kind": "skull_pile_brazier", "pos": room_pt.call(r, -2, -2), "rot": 0.0})
				props.append({"kind": "skull_pile_brazier", "pos": room_pt.call(r, 2, -2), "rot": 0.0})
				props.append({"kind": "ritual_altar", "pos": room_pt.call(r, 0, -2), "rot": 0.0})
			continue

		# Mid-level rooms: enemies, pickups, traps, urns, and thematic set-dressing props
		var r_sid: int = int(r.get("sid", 1))
		var is_deep := dist[i] >= 2
		var epool := heavy_pool if is_deep else light_pool
		var e_count := 3 if (role == "catwalk" or role == "combat") else 2
		var e_offs := [[-1, -1], [1, 0], [0, 1], [-1, 1]]
		for ei in e_count:
			var off: Array = e_offs[ei % e_offs.size()]
			enemy_spawns.append({"arch": epool[rng.randi() % epool.size()], "pos": room_pt.call(r, int(off[0]), int(off[1])), "sid": r_sid})

		if role == "catwalk":
			if not is_fac:
				jump_pads.append({"pos": room_pt.call(r, 0, 1), "vel_y": 14.0})
			trap_spawns.append(room_pt.call(r, 0, -1))
			pickup_spawns.append({"kind": PickupItem.Kind.HEALTH, "pos": room_pt.call(r, 0, 0)})
			if is_fac:
				props.append({"kind": "power_generator", "pos": room_pt.call(r, -3, -2), "rot": PI * 0.5})
				props.append({"kind": "power_generator", "pos": room_pt.call(r, 3, -2), "rot": -PI * 0.5})
			else:
				props.append({"kind": "bone_cluster", "pos": room_pt.call(r, -2, 1), "rot": 1.1})
		elif role == "armory":
			if not placed_heavy_wpn:
				weapon_spawns.append({"wid": heavy_wpns[rng.randi() % heavy_wpns.size()], "pos": room_pt.call(r, 0, 0)})
				placed_heavy_wpn = true
			pickup_spawns.append({"kind": PickupItem.Kind.ARMOR, "pos": room_pt.call(r, -1, 1)})
			pickup_spawns.append({"kind": PickupItem.Kind.AMMO, "pos": room_pt.call(r, 1, -1)})
			urn_spawns.append({"pos": room_pt.call(r, 2, 1), "loot": PickupItem.Kind.ARMOR})
			if is_fac:
				props.append({"kind": "holo_table", "pos": room_pt.call(r, 0, 0), "rot": 0.0})
				props.append({"kind": "cryo_containment_pod", "pos": room_pt.call(r, -2, -1), "rot": PI * 0.5})
				props.append({"kind": "cryo_containment_pod", "pos": room_pt.call(r, 2, -1), "rot": -PI * 0.5})
			else:
				props.append({"kind": "stone_sarcophagus", "pos": room_pt.call(r, -2, -1), "rot": PI * 0.5})
				props.append({"kind": "stone_sarcophagus", "pos": room_pt.call(r, 2, -1), "rot": -PI * 0.5})
		elif role == "key_room":
			urn_spawns.append({"pos": room_pt.call(r, -2, 1), "loot": PickupItem.Kind.HEALTH})
			if is_fac:
				props.append({"kind": "lab_workstation", "pos": room_pt.call(r, -2, -1), "rot": PI * 0.5})
				props.append({"kind": "server_rack", "pos": room_pt.call(r, 2, -1), "rot": -PI * 0.5})
				props.append({"kind": "facility_console", "pos": room_pt.call(r, 0, -2), "rot": 0.0})
			else:
				props.append({"kind": "ritual_altar", "pos": room_pt.call(r, 0, -2), "rot": 0.0})
				props.append({"kind": "bone_cluster", "pos": room_pt.call(r, 2, 1), "rot": -0.6})
		elif role == "lab":
			pickup_spawns.append({"kind": PickupItem.Kind.HEALTH, "pos": room_pt.call(r, 1, 1)})
			if is_fac:
				props.append({"kind": "lab_workstation", "pos": room_pt.call(r, -2, 0), "rot": PI * 0.5})
				props.append({"kind": "cryo_containment_pod", "pos": room_pt.call(r, 2, -1), "rot": -PI * 0.5})
				props.append({"kind": "wall_monitor_bank", "pos": room_pt.call(r, 0, -2), "rot": 0.0})
			else:
				props.append({"kind": "stone_sarcophagus", "pos": room_pt.call(r, -2, 0), "rot": 0.0})
				props.append({"kind": "bone_cluster", "pos": room_pt.call(r, 2, 1), "rot": 0.9})
		elif role == "substation":
			pickup_spawns.append({"kind": PickupItem.Kind.AMMO, "pos": room_pt.call(r, 0, 1)})
			if is_fac:
				props.append({"kind": "power_generator", "pos": room_pt.call(r, -2, -1), "rot": PI * 0.5})
				props.append({"kind": "server_rack", "pos": room_pt.call(r, 2, -1), "rot": -PI * 0.5})
				props.append({"kind": "supply_crate", "pos": room_pt.call(r, 1, 1), "rot": 0.3})
			else:
				props.append({"kind": "skull_pile_brazier", "pos": room_pt.call(r, -2, -1), "rot": 0.0})
				props.append({"kind": "bone_cluster", "pos": room_pt.call(r, 2, 0), "rot": 1.7})
		else: # combat
			trap_spawns.append(room_pt.call(r, 0, 0))
			pickup_spawns.append({"kind": PickupItem.Kind.HEALTH, "pos": room_pt.call(r, -1, 1)})
			urn_spawns.append({"pos": room_pt.call(r, 2, -2), "loot": PickupItem.Kind.AMMO})
			if is_fac:
				props.append({"kind": "wall_monitor_bank", "pos": room_pt.call(r, -2, -2), "rot": 0.0})
				props.append({"kind": "supply_crate", "pos": room_pt.call(r, 2, -1), "rot": -0.2})
			else:
				props.append({"kind": "bone_cluster", "pos": room_pt.call(r, -2, -1), "rot": 0.5})
				props.append({"kind": "stone_sarcophagus", "pos": room_pt.call(r, 2, -1), "rot": PI * 0.5})

	if not placed_heavy_wpn and n_rooms > 2:
		weapon_spawns.append({"wid": heavy_wpns[rng.randi() % heavy_wpns.size()], "pos": room_pt.call(rooms[end_gate_parent], 1, 0)})

	# Boss (Dungeon) vs Guard Squad (Facility) in End Room
	var boss_info: Dictionary = {}
	var exit_mode := "exit_switch"
	if not is_fac:
		var b_choices := [
			{"arch": EnemyBase.Archetype.PIT_FIEND, "name": "Pit Fiend, Lord of Ash", "hp_mult": 0.9, "role": "pit_fiend"},
			{"arch": EnemyBase.Archetype.STONE_BRUTE, "name": "Catacomb Warden", "hp_mult": 1.3, "role": "warden"},
			{"arch": EnemyBase.Archetype.ASHEN_ACOLYTE, "name": "Ophanim, the All-Seeing", "hp_mult": 1.8, "role": "archon"},
		]
		var bp: Dictionary = b_choices[rng.randi() % b_choices.size()]
		boss_info = {
			"arch": int(bp.arch),
			"pos": room_pt.call(r_end, 0, 0),
			"name": String(bp.name),
			"hp_mult": float(bp.hp_mult),
			"role": String(bp.role),
		}
		exit_mode = "boss"
	else:
		for off in [[-2, 0], [2, 0], [0, 1]]:
			enemy_spawns.append({"arch": heavy_pool[rng.randi() % heavy_pool.size()], "pos": room_pt.call(r_end, int(off[0]), int(off[1])), "sid": 6})

	var titles_d := ["Crypt of Shifting Ash", "Vault of the Fallen", "Obsidian Gauntlet", "Chasm of Iron", "Sanctum of Embers", "Shattered Ossuary"]
	var titles_f := ["Outpost Sector B", "Blackspire Research Wing", "Sub-Level Containment", "Relay Station Delta", "Excavation Annex", "Reactor Core Gamma"]
	var title: String = titles_f[rng.randi() % titles_f.size()] if is_fac else titles_d[rng.randi() % titles_d.size()]

	return {
		"version": 1,
		"title": title,
		"theme": theme,
		"layout_style": style,
		"size_tier": sz,
		"room_count": n_rooms,
		"exit_mode": exit_mode,
		"player_start": player_start,
		"key_pos": key_pos,
		"exit_pos": exit_pos,
		"gate_pos": gate_pos_arr,
		"secret_pos": [0.0, 0.0, 0.0],
		"boss_info": boss_info,
		"cells": grid.values(),
		"enemy_spawns": enemy_spawns,
		"pickup_spawns": pickup_spawns,
		"weapon_spawns": weapon_spawns,
		"urn_spawns": urn_spawns,
		"trap_spawns": trap_spawns,
		"jump_pads": jump_pads,
		"lights": lights,
		"props": props,
	}


# =============================================================================
# ARCHETYPE 1: BSP COMPLEX (Recursive Binary Space Partitioning + MST + Loops)
# =============================================================================
static func _layout_bsp(rng: RandomNumberGenerator, sz: String) -> Dictionary:
	var origin := 6
	var span := 32
	var target_splits := 5
	var extra_loops := 1
	var max_room := 9
	match sz:
		"small":
			origin = 6; span = 30; target_splits = rng.randi_range(4, 5); extra_loops = 1; max_room = 8
		"medium":
			origin = 4; span = 40; target_splits = rng.randi_range(6, 8); extra_loops = 2; max_room = 10
		"large":
			origin = 4; span = 62; target_splits = rng.randi_range(11, 14); extra_loops = 4; max_room = 12

	var leaves: Array = [{"x": origin, "z": origin, "w": span, "h": span}]

	for _step in target_splits:
		var best_i := -1
		var best_area := 0
		for i in leaves.size():
			var lf: Dictionary = leaves[i]
			var can_h: bool = int(lf.w) >= 16
			var can_v: bool = int(lf.h) >= 16
			if (can_h or can_v) and int(lf.w) * int(lf.h) > best_area:
				best_area = int(lf.w) * int(lf.h)
				best_i = i
		if best_i < 0:
			break
		var lf: Dictionary = leaves[best_i]
		leaves.remove_at(best_i)

		var split_x := false
		if int(lf.w) >= 16 and int(lf.h) >= 16:
			split_x = (int(lf.w) > int(lf.h) * 1.15) or (int(lf.h) <= int(lf.w) * 1.15 and rng.randf() < 0.5)
		elif int(lf.w) >= 16:
			split_x = true
		else:
			split_x = false

		if split_x:
			var cut := rng.randi_range(8, int(lf.w) - 8)
			leaves.append({"x": int(lf.x), "z": int(lf.z), "w": cut, "h": int(lf.h)})
			leaves.append({"x": int(lf.x) + cut, "z": int(lf.z), "w": int(lf.w) - cut, "h": int(lf.h)})
		else:
			var cut := rng.randi_range(8, int(lf.h) - 8)
			leaves.append({"x": int(lf.x), "z": int(lf.z), "w": int(lf.w), "h": cut})
			leaves.append({"x": int(lf.x), "z": int(lf.z) + cut, "w": int(lf.w), "h": int(lf.h) - cut})

	var rooms: Array = []
	for lf in leaves:
		var max_rw := mini(max_room, int(lf.w) - 3)
		var max_rh := mini(max_room, int(lf.h) - 3)
		if max_rw < 5 or max_rh < 5:
			continue
		var rw := rng.randi_range(5, max_rw)
		var rh := rng.randi_range(5, max_rh)
		var x0 := int(lf.x) + rng.randi_range(1, maxi(1, int(lf.w) - rw - 1))
		var z0 := int(lf.z) + rng.randi_range(1, maxi(1, int(lf.h) - rh - 1))
		rooms.append({
			"x0": x0, "z0": z0, "x1": x0 + rw - 1, "z1": z0 + rh - 1,
			"cx": x0 + rw / 2, "cz": z0 + rh / 2, "rw": rw, "rh": rh,
		})

	var edges := _build_mst_plus_loops(rooms, rng, extra_loops)
	var start_idx := rng.randi() % maxi(1, rooms.size())
	return {"rooms": rooms, "edges": edges, "start_idx": start_idx}


# =============================================================================
# ARCHETYPE 2: CENTRAL HUB & SPOKES (Atrium / Reactor + Radial Wings)
# =============================================================================
static func _layout_hub(rng: RandomNumberGenerator, sz: String) -> Dictionary:
	var cxy := 36 if sz == "large" else (24 if sz == "medium" else 22)
	var rad := 20 if sz == "large" else (14 if sz == "medium" else 11)
	var hw := rng.randi_range(11, 13) if sz == "large" else rng.randi_range(8, 10)
	var hh := rng.randi_range(11, 13) if sz == "large" else rng.randi_range(8, 10)
	var rooms: Array = []
	var hx0 := cxy - hw / 2
	var hz0 := cxy - hh / 2
	rooms.append({
		"x0": hx0, "z0": hz0, "x1": hx0 + hw - 1, "z1": hz0 + hh - 1,
		"cx": cxy, "cz": cxy, "rw": hw, "rh": hh,
	})

	var spoke_centers := [
		[cxy, cxy - rad], [cxy, cxy + rad], [cxy - rad, cxy], [cxy + rad, cxy],
		[cxy - rad + 2, cxy - rad + 2], [cxy + rad - 2, cxy - rad + 2],
		[cxy - rad + 2, cxy + rad - 2], [cxy + rad - 2, cxy + rad - 2],
	]
	var chosen := [0, 1, 2, 3]
	var diags := [4, 5, 6, 7]
	diags.shuffle()
	var diag_count := 1 if sz == "small" else (2 if sz == "medium" else 4)
	for di in diag_count:
		chosen.append(diags[di])

	var edges: Array = []
	var max_b := DungeonBuilder.GRID_W - 7
	for idx_c in chosen:
		var sc: Array = spoke_centers[idx_c]
		var rw := rng.randi_range(6, 8) if sz == "large" else rng.randi_range(5, 7)
		var rh := rng.randi_range(6, 8) if sz == "large" else rng.randi_range(5, 7)
		var cx := clampi(int(sc[0]) + rng.randi_range(-1, 1), 6, max_b)
		var cz := clampi(int(sc[1]) + rng.randi_range(-1, 1), 6, max_b)
		var x0 := cx - rw / 2
		var z0 := cz - rh / 2
		var ri := rooms.size()
		rooms.append({
			"x0": x0, "z0": z0, "x1": x0 + rw - 1, "z1": z0 + rh - 1,
			"cx": cx, "cz": cz, "rw": rw, "rh": rh,
		})
		if idx_c < 4:
			edges.append([0, ri])
		else:
			var best_sp := 1
			var best_d := 9999.0
			for si in range(1, 5):
				var sr: Dictionary = rooms[si]
				var d := Vector2(cx - int(sr.cx), cz - int(sr.cz)).length()
				if d < best_d:
					best_d = d
					best_sp = si
			edges.append([best_sp, ri])

	# On Large maps, add 3 outer perimeter annexes extending from cardinal spokes (12 rooms total!)
	if sz == "large":
		var outer_offs := [[0, -10], [0, 10], [-10, 0], [10, 0]]
		var outer_idxs := [0, 1, 2, 3]
		outer_idxs.shuffle()
		for oi in 3:
			var sp_i: int = outer_idxs[oi] + 1
			var sr: Dictionary = rooms[sp_i]
			var off: Array = outer_offs[outer_idxs[oi]]
			var rw := rng.randi_range(6, 8)
			var rh := rng.randi_range(6, 8)
			var cx := clampi(int(sr.cx) + int(off[0]), 6, max_b)
			var cz := clampi(int(sr.cz) + int(off[1]), 6, max_b)
			var x0 := cx - rw / 2
			var z0 := cz - rh / 2
			var ri := rooms.size()
			rooms.append({
				"x0": x0, "z0": z0, "x1": x0 + rw - 1, "z1": z0 + rh - 1,
				"cx": cx, "cz": cz, "rw": rw, "rh": rh,
			})
			edges.append([sp_i, ri])

	var start_idx := rng.randi_range(1, 4)
	return {"rooms": rooms, "edges": edges, "start_idx": start_idx, "hub_idx": 0}


# =============================================================================
# ARCHETYPE 3: COURTYARD / CHASM RING (Loop around central open court/lava)
# =============================================================================
static func _layout_ring(rng: RandomNumberGenerator, sz: String) -> Dictionary:
	var cxy := 36 if sz == "large" else (24 if sz == "medium" else 22)
	var rx := 20 if sz == "large" else (13 if sz == "medium" else 11)
	var chalf := 8 if sz == "large" else (5 if sz == "medium" else 4)
	var max_b := DungeonBuilder.GRID_W - 7

	var ring_pts: Array = []
	if sz == "large":
		# 8-room grand ring around the central courtyard/chasm
		ring_pts = [
			[cxy, cxy + rx], [cxy - rx + 4, cxy + rx - 4], [cxy - rx, cxy],
			[cxy - rx + 4, cxy - rx + 4], [cxy, cxy - rx], [cxy + rx - 4, cxy - rx + 4],
			[cxy + rx, cxy], [cxy + rx - 4, cxy + rx - 4],
		]
	else:
		ring_pts = [
			[cxy, cxy + rx], [cxy - rx, cxy + int(rx * 0.65)], [cxy - rx, cxy - int(rx * 0.65)],
			[cxy, cxy - rx], [cxy + rx, cxy - int(rx * 0.65)], [cxy + rx, cxy + int(rx * 0.65)],
		]

	var rooms: Array = []
	for p in ring_pts:
		var rw := rng.randi_range(6, 8) if sz == "large" else rng.randi_range(5, 7)
		var rh := rng.randi_range(6, 8) if sz == "large" else rng.randi_range(5, 7)
		var cx := clampi(int(p[0]) + rng.randi_range(-1, 1), 6, max_b)
		var cz := clampi(int(p[1]) + rng.randi_range(-1, 1), 6, max_b)
		var x0 := cx - rw / 2
		var z0 := cz - rh / 2
		rooms.append({
			"x0": x0, "z0": z0, "x1": x0 + rw - 1, "z1": z0 + rh - 1,
			"cx": cx, "cz": cz, "rw": rw, "rh": rh,
		})

	var edges: Array = []
	var n_ring := rooms.size()
	for i in n_ring:
		edges.append([i, (i + 1) % n_ring])
	var start_idx := rng.randi() % n_ring
	# Cross-courtyard bridge connecting opposite sides of the ring
	edges.append([(start_idx + 1) % n_ring, (start_idx + n_ring / 2 + 1) % n_ring])

	# On Large maps, attach 3 outer bastion rooms around the ring (11 rooms total!)
	if sz == "large":
		for bi in [2, 4, 6]:
			var rr: Dictionary = rooms[bi]
			var dx := signi(int(rr.cx) - cxy) * 10
			var dz := signi(int(rr.cz) - cxy) * 10
			var rw := rng.randi_range(6, 8)
			var rh := rng.randi_range(6, 8)
			var cx := clampi(int(rr.cx) + dx, 6, max_b)
			var cz := clampi(int(rr.cz) + dz, 6, max_b)
			var x0 := cx - rw / 2
			var z0 := cz - rh / 2
			var ri := rooms.size()
			rooms.append({
				"x0": x0, "z0": z0, "x1": x0 + rw - 1, "z1": z0 + rh - 1,
				"cx": cx, "cz": cz, "rw": rw, "rh": rh,
			})
			edges.append([bi, ri])

	return {"rooms": rooms, "edges": edges, "start_idx": start_idx, "center": Vector2i(cxy, cxy), "center_half": chalf}


# =============================================================================
# ARCHETYPE 4: MULTI-TIER GAUNTLET (Rotated S->N, N->S, W->E, or E->W Spine)
# =============================================================================
static func _layout_gauntlet(rng: RandomNumberGenerator, sz: String) -> Dictionary:
	var rot_k := rng.randi() % 4
	var cxy := 36 if sz == "large" else 22
	var max_b := DungeonBuilder.GRID_W - 7
	var base_slots: Array = []
	var edges: Array = []

	if sz == "small":
		base_slots = [
			[0, 12, 6, 6], [0, 2, 7, 6], [10, 2, 6, 6], [-10, -4, 6, 6], [0, -11, 7, 6],
		]
		edges = [[0, 1], [1, 2], [1, 3], [1, 4]]
	elif sz == "medium":
		base_slots = [
			[-12, 13, 6, 6], [0, 12, 7, 6], [12, 10, 6, 6], [0, 0, 8, 8],
			[-12, -2, 6, 6], [12, -6, 6, 6], [0, -13, 8, 7],
		]
		edges = [[0, 1], [1, 2], [1, 3], [3, 4], [3, 5], [3, 6]]
	else: # large: 11-room sweeping multi-stage complex
		base_slots = [
			[-16, 26, 7, 7], [0, 26, 8, 7], [16, 24, 7, 7],
			[0, 13, 9, 8], [-18, 12, 7, 7], [18, 10, 7, 7],
			[0, -1, 10, 9], [-18, -4, 7, 7], [18, -6, 7, 7],
			[-10, -18, 7, 7], [4, -24, 9, 8],
		]
		edges = [
			[0, 1], [1, 2], [1, 3], [3, 4], [3, 5],
			[3, 6], [6, 7], [6, 8], [6, 9], [6, 10],
		]

	var rooms: Array = []
	for s in base_slots:
		var bx: int = int(s[0])
		var bz: int = int(s[1])
		var rx := bx
		var rz := bz
		match rot_k:
			1: rx = -bz; rz = bx
			2: rx = -bx; rz = -bz
			3: rx = bz;  rz = -bx
		var cx := clampi(cxy + rx + rng.randi_range(-1, 1), 6, max_b)
		var cz := clampi(cxy + rz + rng.randi_range(-1, 1), 6, max_b)
		var rw := clampi(int(s[2]) + rng.randi_range(-1, 1), 5, 11)
		var rh := clampi(int(s[3]) + rng.randi_range(-1, 1), 5, 11)
		var x0 := cx - rw / 2
		var z0 := cz - rh / 2
		rooms.append({
			"x0": x0, "z0": z0, "x1": x0 + rw - 1, "z1": z0 + rh - 1,
			"cx": cx, "cz": cz, "rw": rw, "rh": rh,
		})

	return {"rooms": rooms, "edges": edges, "start_idx": 0}


# Prim's Minimum Spanning Tree + optional short flanking loop edges
static func _build_mst_plus_loops(rooms: Array, rng: RandomNumberGenerator, extra_loops: int = 1) -> Array:
	var n := rooms.size()
	if n <= 1:
		return []
	var in_tree := {0: true}
	var edges: Array = []
	var used := {}

	while in_tree.size() < n:
		var best_a := -1
		var best_b := -1
		var best_d := 999999.0
		for a in in_tree.keys():
			var ra: Dictionary = rooms[a]
			for b in n:
				if in_tree.has(b):
					continue
				var rb: Dictionary = rooms[b]
				var d := Vector2(int(ra.cx) - int(rb.cx), int(ra.cz) - int(rb.cz)).length()
				if d < best_d:
					best_d = d
					best_a = a
					best_b = b
		if best_b < 0:
			break
		in_tree[best_b] = true
		edges.append([best_a, best_b])
		used[Vector2i(mini(best_a, best_b), maxi(best_a, best_b))] = true

	# Add 1-2 short flanking loops so BSP maps have true FPS interconnectivity
	var candidates: Array = []
	for a in n:
		for b in range(a + 1, n):
			if used.has(Vector2i(a, b)):
				continue
			var ra: Dictionary = rooms[a]
			var rb: Dictionary = rooms[b]
			var d := Vector2(int(ra.cx) - int(rb.cx), int(ra.cz) - int(rb.cz)).length()
			if d < 18.0:
				candidates.append([d, a, b])
	candidates.sort_custom(func(x, y): return float(x[0]) < float(y[0]))
	for ci in mini(extra_loops, candidates.size()):
		var c: Array = candidates[ci]
		if rng.randf() < 0.75:
			edges.append([int(c[1]), int(c[2])])

	return edges
