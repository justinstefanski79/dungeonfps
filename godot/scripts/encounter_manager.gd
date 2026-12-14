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
var _triggered_sectors: Dictionary = {}
var _boss_banner_shown: bool = false
var _los_wake_timer: float = 0.0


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
	if _triggered_sectors.has(sid):
		return
	_triggered_sectors[sid] = true
	for e in enemies:
		if is_instance_valid(e) and e.state != EnemyBase.State.DEAD and e.sector_id == sid:
			e.wake_up()
	if boss_enemy and is_instance_valid(boss_enemy) and boss_enemy.state != EnemyBase.State.DEAD and (sid == 6 or sid == boss_enemy.sector_id):
		_wake_boss_with_banner()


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


func _on_enemy_died(e: EnemyBase) -> void:
	kills += 1
	emit_signal("kill_count_changed", kills, total_enemies)
	if e == boss_enemy:
		emit_signal("boss_hp_updated", 0.0, e.max_hp, "")
		if player:
			player.victory = true
			if DisplayServer.get_name() != "headless":
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		emit_signal("victory_achieved")


func _on_boss_hp_changed(cur_hp: float, max_hp: float, boss_name: String) -> void:
	emit_signal("boss_hp_updated", cur_hp, max_hp, boss_name)


func _on_pickup_collected(_item: PickupItem, msg: String) -> void:
	emit_signal("banner_requested", msg, 2.2)


func _process(delta: float) -> void:
	if player == null or dungeon == null or player.is_dead:
		return
	var sid := dungeon.get_sector_id_at(player.global_position)
	if not _triggered_sectors.has(sid):
		trigger_sector(sid)

	# Line-of-sight / proximity wake-up so bosses and guards never stand frozen when spotted
	_los_wake_timer -= delta
	if _los_wake_timer <= 0.0:
		_los_wake_timer = 0.16
		var ppos := player.global_position
		if boss_enemy and is_instance_valid(boss_enemy) and boss_enemy.state == EnemyBase.State.DORMANT:
			if boss_enemy.global_position.distance_to(ppos) < 14.5 and boss_enemy._has_line_of_sight():
				_wake_boss_with_banner()
		for e in enemies:
			if is_instance_valid(e) and e.state == EnemyBase.State.DORMANT:
				if e.global_position.distance_to(ppos) < 16.5 and e._has_line_of_sight():
					e.wake_up()
