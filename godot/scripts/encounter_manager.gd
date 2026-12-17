class_name EncounterManager
extends Node3D

signal banner_requested(msg: String, duration: float)
signal boss_hp_updated(cur_hp: float, max_hp: float, boss_name: String)
signal victory_achieved()
signal kill_count_changed(kills: int, total: int)

var dungeon: DungeonBuilder
var player: PlayerExplorer
var combat_manager: CombatManager
var combat_audio: CombatAudio

var enemies: Array[EnemyBase] = []
var pickups: Array[PickupItem] = []
var weapon_pickups: Array[PickupItem] = []
var boss_enemy: EnemyBase = null
var iron_key_pickup: PickupItem = null

var total_enemies: int = 0
var kills: int = 0
var crucible_active: bool = false
var crucible_wave: int = 0
var _crucible_next_t: float = 0.0
var _crucible_spawns: Array[Vector3] = []
var _triggered_sectors: Dictionary = {}
var _boss_banner_shown: bool = false
var _los_wake_timer: float = 0.0
var _sleeper_ambushes: Array[Dictionary] = []
var _sleeper_check_t: float = 0.0


class SleeperHitProxy extends StaticBody3D:
	var manager: EncounterManager = null
	var ambush_idx: int = -1

	func take_damage(amount: float, knockback: Vector3 = Vector3.ZERO, hit_pos: Vector3 = Vector3.ZERO, _force_death_style: int = -1) -> bool:
		if manager != null and ambush_idx >= 0:
			return manager.trigger_sleeper_ambush(ambush_idx, amount, knockback, hit_pos)
		return false


func populate_dungeon() -> void:
	if dungeon == null:
		return

	# Spawn regular enemies from the active level blueprint
	for sp in dungeon.enemy_spawns:
		_spawn_enemy(int(sp[0]), sp[1], int(sp[2]))

	# Spawn level boss (or Level 5 Final Boss Malakor)
	if not dungeon.boss_info.is_empty():
		var bi: Dictionary = dungeon.boss_info
		var boss_sid := dungeon.get_sector_id_at(bi.pos)
		if boss_sid <= 0:
			boss_sid = 6
		boss_enemy = _spawn_enemy(
			int(bi.arch), bi.pos, boss_sid, true, String(bi.name), float(bi.get("hp_mult", 1.0)), String(bi.get("role", ""))
		)
		boss_enemy.boss_hp_changed.connect(_on_boss_hp_changed)
		if int(bi.arch) == EnemyBase.Archetype.STONE_BRUTE:
			boss_enemy.scale = Vector3.ONE * 1.32

	# Spawn Iron Key (if present), standard pickups & discoverable weapon pedestals
	if dungeon.key_pos != Vector3.ZERO:
		iron_key_pickup = _spawn_pickup(PickupItem.Kind.IRON_KEY, dungeon.key_pos)
	for pk in dungeon.pickup_spawns:
		_spawn_pickup(int(pk[0]), pk[1])
	for wp in dungeon.weapon_spawns:
		var wpick := _spawn_pickup(PickupItem.Kind.WEAPON, wp[1], int(wp[0]))
		weapon_pickups.append(wpick)

	total_enemies = enemies.size()
	emit_signal("kill_count_changed", kills, total_enemies)
	trigger_sector(0)
	_setup_sleeper_ambushes()


func _spawn_enemy(arch: int, pos: Vector3, sid: int, force_boss: bool = false,
		boss_name: String = "", hp_mult: float = 1.0, boss_role: String = "") -> EnemyBase:
	var e := EnemyBase.new()
	e.player = player
	e.dungeon = dungeon
	e.combat_manager = combat_manager
	e.combat_audio = combat_audio
	e.encounter_manager = self
	add_child(e)
	e.setup(arch, pos, sid, force_boss, boss_name, hp_mult, boss_role)
	var dscale := MenuUI.get_difficulty_scale()
	e.max_hp *= dscale
	e.hp = e.max_hp
	e.enemy_died.connect(_on_enemy_died)
	enemies.append(e)
	return e


func spawn_minion(arch: int, pos: Vector3, sid: int) -> EnemyBase:
	var m := _spawn_enemy(arch, pos, sid, false, "", 0.85)
	m.wake_up()
	total_enemies = enemies.size()
	emit_signal("kill_count_changed", kills, total_enemies)
	return m


func _spawn_pickup(kind: int, pos: Vector3, weapon_id: int = -1) -> PickupItem:
	var p := PickupItem.new()
	p.player = player
	p.combat_audio = combat_audio
	add_child(p)
	p.setup(kind, pos, weapon_id)
	p.picked_up.connect(_on_pickup_collected)
	pickups.append(p)
	return p


func trigger_sector(sid: int) -> void:
	var wake_list: Array[EnemyBase] = []
	for e in enemies:
		if is_instance_valid(e) and e.state == EnemyBase.State.DORMANT and e.sector_id == sid:
			# Never wake enemies sealed behind closed doors/gates/secret walls!
			if player and dungeon and e != boss_enemy and not dungeon.is_pos_reachable_open(player.global_position, e.global_position):
				continue
			wake_list.append(e)
	_wake_group_staggered(wake_list)
	if boss_enemy and is_instance_valid(boss_enemy) and boss_enemy.state != EnemyBase.State.DEAD and (sid == 6 or sid == boss_enemy.sector_id):
		if player == null or dungeon == null or sid == 6 or dungeon.is_pos_reachable_open(player.global_position, boss_enemy.global_position):
			_wake_boss_with_banner()


func _wake_group_staggered(group: Array[EnemyBase]) -> void:
	if group.is_empty():
		return
	if player:
		var ppos := player.global_position
		group.sort_custom(func(a: EnemyBase, b: EnemyBase) -> bool:
			return a.global_position.distance_squared_to(ppos) < b.global_position.distance_squared_to(ppos)
		)
	for i in group.size():
		var e: EnemyBase = group[i]
		# Stagger multi-enemy room wakes so front guards engage first and deeper hostiles mobilize in waves
		var delay := 0.0 if i == 0 else minf(1.35, float(i) * 0.24)
		e.wake_up(delay)


func _wake_boss_with_banner() -> void:
	if boss_enemy == null or not is_instance_valid(boss_enemy) or boss_enemy.state == EnemyBase.State.DEAD:
		return
	if boss_enemy.state == EnemyBase.State.DORMANT:
		boss_enemy.wake_up()
	if not _boss_banner_shown:
		_boss_banner_shown = true
		emit_signal("banner_requested", boss_enemy.display_name.to_upper() + " AWAKENS!", 3.4)


func get_living_enemies() -> Array[EnemyBase]:
	var out: Array[EnemyBase] = []
	for e in enemies:
		if is_instance_valid(e) and e.state != EnemyBase.State.DEAD:
			out.append(e)
	return out


func alert_near(origin: Vector3, radius: float = 16.0) -> void:
	var wake_list: Array[EnemyBase] = []
	for e in enemies:
		if not is_instance_valid(e) or e.state == EnemyBase.State.DEAD:
			continue
		var d := e.global_position.distance_to(origin)
		if d > radius:
			continue
		# Closed stone/iron doors muffle gunshots so enemies never stack behind unopened doors
		if dungeon and not dungeon.is_pos_reachable_open(origin, e.global_position):
			continue
		if e.state == EnemyBase.State.CHASE:
			e.refresh_alert_pos(origin)
			continue
		if e.state != EnemyBase.State.DORMANT:
			continue
		if d <= minf(radius * 0.35, 6.0) or e._has_line_of_sight():
			if e == boss_enemy:
				_wake_boss_with_banner()
			else:
				wake_list.append(e)
	_wake_group_staggered(wake_list)


func start_crucible_waves() -> void:
	crucible_active = true
	crucible_wave = 0
	kills = 0
	total_enemies = 0
	_crucible_spawns = [
		# Ground Floor Central Arena & Flanking Halls
		dungeon.cell_center(17, 23),
		dungeon.cell_center(29, 23),
		dungeon.cell_center(23, 17),
		dungeon.cell_center(13, 20),
		dungeon.cell_center(13, 26),
		dungeon.cell_center(33, 20),
		dungeon.cell_center(33, 26),
		dungeon.cell_center(21, 13),
		dungeon.cell_center(25, 13),
		# 2nd Floor Catwalk Galleries & Command Deck
		dungeon.cell_center(9, 20),
		dungeon.cell_center(9, 27),
		dungeon.cell_center(40, 20),
		dungeon.cell_center(40, 27),
		dungeon.cell_center(16, 6),
		dungeon.cell_center(30, 6),
		# Sub-Floor Tunnels & Deep Basement Smelter Reactor
		dungeon.cell_center(18, 32),
		dungeon.cell_center(28, 32),
		dungeon.cell_center(15, 42),
		dungeon.cell_center(31, 42),
		dungeon.cell_center(23, 44),
	]
	_crucible_next_t = 1.2
	_setup_sleeper_ambushes()
	emit_signal("banner_requested", "THE MEGA FOUNDRY CRUCIBLE — 3 FLOORS, 5 SECRETS, SURVIVE!", 3.6)


func _spawn_crucible_wave() -> void:
	crucible_wave += 1
	if crucible_wave > MenuUI.crucible_best_wave:
		MenuUI.crucible_best_wave = crucible_wave
		MenuUI.save_settings()
	var is_boss_wave := (crucible_wave % 5 == 0)
	var count := 4 + crucible_wave * 2
	if is_boss_wave:
		count = maxi(3, count - 3)
	var pool := [EnemyBase.Archetype.SKELETON_WARRIOR, EnemyBase.Archetype.BONE_ARCHER, EnemyBase.Archetype.CRYPT_HOUND]
	if crucible_wave >= 2:
		pool.append(EnemyBase.Archetype.FLOATING_IMP)
	if crucible_wave >= 3:
		pool.append(EnemyBase.Archetype.STONE_BRUTE)
	if crucible_wave >= 4:
		pool.append(EnemyBase.Archetype.ASHEN_ACOLYTE)

	for i in count:
		var arch: int = pool[randi() % pool.size()]
		var sp: Vector3 = _crucible_spawns[i % _crucible_spawns.size()] + Vector3(randf_range(-1.1, 1.1), 0.0, randf_range(-1.1, 1.1))
		var e := _spawn_enemy(arch, sp, 0, false, "", 1.0 + float(crucible_wave - 1) * 0.08)
		e.wake_up()
	if is_boss_wave:
		var boss_defs := [
			[EnemyBase.Archetype.PIT_FIEND, "Pit Fiend, Crucible Lord", "pit_fiend"],
			[EnemyBase.Archetype.STONE_BRUTE, "Catacomb Warden", "warden"],
			[EnemyBase.Archetype.PIT_FIEND, "Ignis, Forge Fiend", "ignis"],
			[EnemyBase.Archetype.ASHEN_ACOLYTE, "Ophanim, the All-Seeing", "archon"],
			[EnemyBase.Archetype.ASHEN_OVERLORD, "Malakor, the Ashen Overlord", "malakor"],
		]
		var bd: Array = boss_defs[((crucible_wave / 5) - 1) % boss_defs.size()]
		boss_enemy = _spawn_enemy(int(bd[0]), dungeon.cell_center(23, 18), 0, true, String(bd[1]), 0.85 + float(crucible_wave) * 0.06, String(bd[2]))
		boss_enemy.boss_hp_changed.connect(_on_boss_hp_changed)
		boss_enemy.wake_up()
	total_enemies = enemies.size()
	emit_signal("kill_count_changed", kills, total_enemies)
	var wave_title := "WAVE %d — BOSS CHALLENGE!" % crucible_wave if is_boss_wave else "WAVE %d — %d HOSTILES" % [crucible_wave, count]
	emit_signal("banner_requested", wave_title, 2.8)


func _on_enemy_died(e: EnemyBase) -> void:
	kills += 1
	emit_signal("kill_count_changed", kills, total_enemies)
	if crucible_active:
		if e == boss_enemy:
			emit_signal("boss_hp_updated", 0.0, e.max_hp, "")
			boss_enemy = null
		if get_living_enemies().is_empty():
			_crucible_next_t = 3.6
			var recharged := false
			var purge_ready := false
			if crucible_wave % 2 == 0 and dungeon and dungeon.has_method("rearm_smelter_purge"):
				purge_ready = dungeon.rearm_smelter_purge()
			if crucible_wave % 3 == 0 and dungeon and not dungeon.crucible_powerup_spawns.is_empty():
				for ps in dungeon.crucible_powerup_spawns:
					var ppos: Vector3 = ps.pos
					var already_present := false
					for pk in pickups:
						if is_instance_valid(pk) and not pk.collected and pk.global_position.distance_to(ppos) < 1.8:
							already_present = true
							break
					if not already_present:
						_spawn_pickup(int(ps.kind), ppos)
						recharged = true
			if recharged:
				emit_signal("banner_requested", "WAVE %d CLEARED! — RESUPPLY & SECRET POWERUPS RECHARGED!" % crucible_wave, 3.2)
			elif purge_ready:
				emit_signal("banner_requested", "WAVE %d CLEARED! — 2F SMELTER PURGE RE-ARMED!" % crucible_wave, 3.0)
			else:
				emit_signal("banner_requested", "WAVE %d CLEARED! — RESUPPLY DROPPED" % crucible_wave, 2.6)
			# Drop fresh Health, Armor & Ammo resupply pickups around the arena
			_spawn_pickup(PickupItem.Kind.HEALTH, dungeon.cell_center(20, 23))
			_spawn_pickup(PickupItem.Kind.ARMOR, dungeon.cell_center(26, 23))
			_spawn_pickup(PickupItem.Kind.AMMO, dungeon.cell_center(23, 26))
			if combat_audio:
				combat_audio.play_2d("key_chime", 0.04, -1.0)
		return
	if e == boss_enemy:
		emit_signal("boss_hp_updated", 0.0, e.max_hp, "")
		if player:
			player.victory = true
		if DisplayServer.get_name() == "headless":
			emit_signal("victory_achieved")
			return
		# Dramatic slow-motion boss death beat so the player watches the dissolve/melt/shatter VFX!
		emit_signal("banner_requested", e.display_name.to_upper() + " VANQUISHED!", 2.4)
		Engine.time_scale = 0.28
		var t1 := get_tree().create_timer(0.65, true, false, true)
		t1.timeout.connect(func() -> void:
			if not is_inside_tree():
				Engine.time_scale = 1.0
				return
			Engine.time_scale = 0.65
			var t2 := get_tree().create_timer(1.15, true, false, true)
			t2.timeout.connect(func() -> void:
				Engine.time_scale = 1.0
				if DisplayServer.get_name() != "headless":
					Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
				emit_signal("victory_achieved")
			)
		)


func _on_boss_hp_changed(cur_hp: float, max_hp: float, boss_name: String) -> void:
	emit_signal("boss_hp_updated", cur_hp, max_hp, boss_name)


func _on_pickup_collected(_item: PickupItem, msg: String) -> void:
	emit_signal("banner_requested", msg, 2.2)


func _setup_sleeper_ambushes() -> void:
	_sleeper_ambushes.clear()
	if dungeon == null or dungeon.sleeper_corpse_candidates.is_empty():
		return
	var candidates: Array = dungeon.sleeper_corpse_candidates.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.randomize() # True per-run randomness so players never know which corpses are live!
	for i in range(candidates.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp

	var max_pick := maxi(2, int(round(float(candidates.size()) * 0.40)))
	var target_pick := clampi(int(round(float(candidates.size()) * 0.30)), 1, mini(max_pick, candidates.size()))
	for i in target_pick:
		var cand: Dictionary = candidates[i]
		var cnode: Node3D = cand.get("node", null)
		if cnode == null or not is_instance_valid(cnode):
			continue
		var idx := _sleeper_ambushes.size()
		# Attach a low-profile spy-check hitbox so shooting or slashing a sleeper wakes it immediately
		var proxy := SleeperHitProxy.new()
		proxy.name = "SleeperHitProxy"
		proxy.collision_layer = 4
		proxy.collision_mask = 0
		proxy.manager = self
		proxy.ambush_idx = idx
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.05, 0.38, 1.45)
		cs.shape = box
		cs.position = Vector3(0.0, 0.20, 0.0)
		proxy.add_child(cs)
		cnode.add_child(proxy)

		_sleeper_ambushes.append({
			"corpse_node": cnode,
			"pos": Vector3(cand.pos),
			"rot_y": float(cand.rot_y),
			"sector_id": int(cand.sector_id),
			"trigger_dist": rng.randf_range(3.0, 4.3),
			"triggered": false,
		})


func trigger_sleeper_ambush(idx: int, initial_dmg: float = 0.0, knockback: Vector3 = Vector3.ZERO, hit_pos: Vector3 = Vector3.ZERO) -> bool:
	if idx < 0 or idx >= _sleeper_ambushes.size():
		return false
	var s: Dictionary = _sleeper_ambushes[idx]
	if bool(s.triggered):
		return false
	s.triggered = true
	var cnode: Node3D = s.corpse_node
	if cnode != null and is_instance_valid(cnode):
		cnode.queue_free()
	var pos: Vector3 = s.pos
	var e := _spawn_enemy(EnemyBase.Archetype.SKELETON_WARRIOR, pos, int(s.sector_id))
	total_enemies = enemies.size()
	emit_signal("kill_count_changed", kills, total_enemies)
	var target_p := player.global_position if player != null else pos + Vector3(0, 0, 1)
	e.trigger_ambush_rise(float(s.rot_y), target_p)
	if initial_dmg > 0.0:
		return e.take_damage(initial_dmg, knockback, hit_pos if hit_pos != Vector3.ZERO else pos + Vector3(0, 0.6, 0))
	return false


func _tick_sleeper_ambushes(delta: float) -> void:
	if _sleeper_ambushes.is_empty() or player == null or dungeon == null:
		return
	_sleeper_check_t -= delta
	if _sleeper_check_t > 0.0:
		return
	_sleeper_check_t = 0.12
	var ppos := player.global_position
	for i in _sleeper_ambushes.size():
		var s: Dictionary = _sleeper_ambushes[i]
		if bool(s.triggered):
			continue
		var spos: Vector3 = s.pos
		if absf(ppos.y - spos.y) > 1.85:
			continue
		var d := ppos.distance_to(spos)
		if d <= float(s.trigger_dist):
			if dungeon.is_pos_reachable_open(ppos, spos, 6):
				trigger_sleeper_ambush(i)


func _process(delta: float) -> void:
	if player == null or dungeon == null or player.is_dead:
		return
	_tick_sleeper_ambushes(delta)
	if crucible_active:
		if _crucible_next_t > 0.0:
			_crucible_next_t -= delta
			if _crucible_next_t <= 0.0:
				_spawn_crucible_wave()
		return
	var sid := dungeon.get_sector_id_at(player.global_position)

	# Door-aware sector & line-of-sight wake-up (re-evaluates smoothly when doors open; never wakes behind closed doors)
	_los_wake_timer -= delta
	if _los_wake_timer <= 0.0:
		_los_wake_timer = 0.16
		var ppos := player.global_position
		if boss_enemy and is_instance_valid(boss_enemy) and boss_enemy.state == EnemyBase.State.DORMANT:
			if (boss_enemy.sector_id == sid or boss_enemy.global_position.distance_to(ppos) < 14.5) and boss_enemy._has_line_of_sight():
				_wake_boss_with_banner()
		var wake_batch: Array[EnemyBase] = []
		for e in enemies:
			if not is_instance_valid(e) or e.state != EnemyBase.State.DORMANT or e == boss_enemy:
				continue
			var d := e.global_position.distance_to(ppos)
			if d < 16.5 and e._has_line_of_sight():
				wake_batch.append(e)
			elif not e.has_deaggroed and e.sector_id == sid and d < 18.0 and dungeon.is_pos_reachable_open(ppos, e.global_position, 14):
				wake_batch.append(e)
			elif e.has_deaggroed and d < 4.0 and dungeon.is_pos_reachable_open(ppos, e.global_position, 4):
				wake_batch.append(e)
		_wake_group_staggered(wake_batch)
