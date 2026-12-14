class_name CombatManager
extends Node3D

signal enemy_hit_confirmed(is_kill: bool, is_crit: bool)

const MAX_DECALS := 100
const MAX_GIBS := 64

var player: PlayerExplorer
var combat_audio: CombatAudio
var encounter_manager: Node

var _decals: Array[Decal] = []
var _gibs: Array[Dictionary] = []
var _tracers: Array[Dictionary] = []
var _shockwaves: Array[Dictionary] = []
var _magma_pools: Array[Dictionary] = []
var _hitstop_active: bool = false


func _ready() -> void:
	# Pre-warm procedural PBR combat decal sets (albedo + ORM roughness + emission)
	for k in [
		DecalLibrary.Kind.FRESH_BLOOD,
		DecalLibrary.Kind.SCORCH,
		DecalLibrary.Kind.MELT_SLAG,
		DecalLibrary.Kind.ARCANE_BURN,
	]:
		DecalLibrary.get_set(k)


func handle_player_weapon_fire(weapon_idx: int, origin: Vector3, forward: Vector3) -> void:
	match weapon_idx:
		PlayerExplorer.WeaponId.MACE:
			_fire_mace(origin, forward)
		PlayerExplorer.WeaponId.REVOLVER:
			_fire_revolver(origin, forward)
		PlayerExplorer.WeaponId.SHOTGUN:
			_fire_shotgun(origin, forward)
		PlayerExplorer.WeaponId.CROSSBOW:
			_fire_crossbow(origin, forward)
		PlayerExplorer.WeaponId.MORTAR:
			_fire_mortar(origin, forward)
		PlayerExplorer.WeaponId.MACHINEGUN:
			_fire_machinegun(origin, forward)
		PlayerExplorer.WeaponId.ASTRAL_STAFF:
			_fire_astral_staff(origin, forward)


func _trigger_hitstop(dur: float = 0.032) -> void:
	if _hitstop_active or DisplayServer.get_name() == "headless" or not is_inside_tree():
		return
	_hitstop_active = true
	Engine.time_scale = 0.08
	var t := get_tree().create_timer(dur, true, false, true)
	t.timeout.connect(func() -> void:
		Engine.time_scale = 1.0
		_hitstop_active = false
	)


func _hit_collider(col: Object, dmg: float, knock: Vector3, hit_pos: Vector3,
		guard_break: bool = false, burn_dps: float = 0.0, burn_dur: float = 0.0, force_death: int = -1) -> Dictionary:
	if col == null:
		return {"hit": false, "killed": false, "crit": false}
	if col.has_meta("projectile_owner"):
		var pr_owner = col.get_meta("projectile_owner")
		if is_instance_valid(pr_owner) and pr_owner.has_method("take_damage"):
			var k: bool = pr_owner.take_damage(dmg, knock, hit_pos)
			return {"hit": true, "killed": k, "crit": false}
	if col.has_method("take_damage"):
		var is_crit := false
		if col.has_method("is_headshot_pos"):
			is_crit = col.is_headshot_pos(hit_pos)
		if guard_break and col.has_method("break_guard"):
			col.break_guard()
		var killed: bool = col.take_damage(dmg, knock, hit_pos, force_death)
		if not killed and burn_dps > 0.0 and burn_dur > 0.0 and col.has_method("apply_burn"):
			col.apply_burn(burn_dps, burn_dur)
		return {"hit": true, "killed": killed, "crit": is_crit}
	return {"hit": false, "killed": false, "crit": false}


func _fire_mace(origin: Vector3, forward: Vector3) -> void:
	if combat_audio:
		combat_audio.play_2d("mace_swing", 0.10, -2.0)

	var hit_any := false
	if encounter_manager and encounter_manager.has_method("get_living_enemies"):
		for e in encounter_manager.get_living_enemies():
			var to_e: Vector3 = (e.global_position + Vector3(0, 1.0, 0)) - origin
			var dist := to_e.length()
			if dist <= 3.25 and forward.dot(to_e.normalized()) > 0.35:
				var hit_p: Vector3 = e.global_position + Vector3(0, 1.0, 0)
				if e.has_method("break_guard"):
					e.break_guard()
				var killed: bool = e.take_damage(56.0, forward * 8.0, hit_p)
				spawn_blood_burst(hit_p, -forward)
				spawn_decal(e.global_position + Vector3(0, 0.05, 0), Vector3.UP, false)
				spawn_wall_splatter(hit_p, forward, 1, 2.2)
				emit_signal("enemy_hit_confirmed", killed, false)
				hit_any = true
				# Melee sustain loop: Mace kills drop an Armor or Health shard
				if killed and encounter_manager and encounter_manager.has_method("_spawn_pickup"):
					var drop_kind := PickupItem.Kind.ARMOR if (player and player.armor < player.max_armor) else PickupItem.Kind.HEALTH
					encounter_manager._spawn_pickup(drop_kind, e.global_position + Vector3(0, 0.1, 0))

	if hit_any:
		_trigger_hitstop(0.032)
		if combat_audio:
			combat_audio.play_2d("mace_hit", 0.12, -1.0)
		return

	# Check wall or breakable urn strike
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + forward * 2.9, 1 | 4)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var col = hit.collider
		var res := _hit_collider(col, 56.0, forward * 6.0, hit.position, true)
		if res.hit:
			emit_signal("enemy_hit_confirmed", bool(res.killed), bool(res.crit))
		else:
			spawn_spark_burst(hit.position, hit.normal, Color(1.0, 0.78, 0.35))
			if combat_audio:
				combat_audio.play_3d("mace_hit", hit.position, 0.15, -4.0)


func _fire_revolver(origin: Vector3, forward: Vector3) -> void:
	if combat_audio:
		combat_audio.play_2d("revolver_shot", 0.06, -1.5)

	var space := get_world_3d().direct_space_state
	var muzzle := player.viewmodel.get_muzzle_world_pos() if (player and player.viewmodel) else origin
	var right := forward.cross(Vector3.UP).normalized()
	if right.length_squared() < 0.01:
		right = Vector3.RIGHT
	var up := right.cross(forward).normalized()
	var dir := (forward + right * randf_range(-0.008, 0.008) + up * randf_range(-0.008, 0.008)).normalized()
	var end_pt := origin + dir * 60.0
	var q := PhysicsRayQueryParameters3D.create(origin, end_pt, 1 | 4)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		end_pt = hit.position
		var col = hit.collider
		var res := _hit_collider(col, 38.0, dir * 5.0, hit.position)
		if res.hit:
			spawn_blood_burst(hit.position, -dir)
			if col is Node3D:
				spawn_decal(col.global_position + Vector3(0, 0.04, 0), Vector3.UP, false)
				spawn_wall_splatter(hit.position, dir, 1, 2.3)
			emit_signal("enemy_hit_confirmed", bool(res.killed), bool(res.crit))
		else:
			spawn_spark_burst(hit.position, hit.normal, Color(1.0, 0.84, 0.42))
			spawn_decal(hit.position, hit.normal, true, 0.36)
	_spawn_tracer(muzzle, end_pt, Color(1.0, 0.88, 0.48))


func _fire_shotgun(origin: Vector3, forward: Vector3) -> void:
	if combat_audio:
		combat_audio.play_2d("shotgun_blast", 0.07, -1.0)

	var space := get_world_3d().direct_space_state
	var muzzle := player.viewmodel.get_muzzle_world_pos() if (player and player.viewmodel) else origin
	var right := forward.cross(Vector3.UP).normalized()
	if right.length_squared() < 0.01:
		right = Vector3.RIGHT
	var up := right.cross(forward).normalized()

	var hit_enemies: Dictionary = {}
	for p in 8:
		var sx := randf_range(-0.075, 0.075)
		var sy := randf_range(-0.055, 0.055)
		var dir := (forward + right * sx + up * sy).normalized()
		var end_pt := origin + dir * 42.0
		var q := PhysicsRayQueryParameters3D.create(origin, end_pt, 1 | 4)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			end_pt = hit.position
			var col = hit.collider
			if col and (col.has_method("take_damage") or col.has_meta("projectile_owner")):
				hit_enemies[col] = hit_enemies.get(col, {"dmg": 0.0, "pos": hit.position, "dir": dir})
				hit_enemies[col].dmg += 16.0
			else:
				spawn_spark_burst(hit.position, hit.normal, Color(1.0, 0.76, 0.32))
				if p % 3 == 0:
					spawn_decal(hit.position, hit.normal, true, 0.45)
		_spawn_tracer(muzzle, end_pt, Color(1.0, 0.80, 0.38))

	for e in hit_enemies.keys():
		if not is_instance_valid(e):
			continue
		var info: Dictionary = hit_enemies[e]
		var res := _hit_collider(e, float(info.dmg), info.dir * 5.5, info.pos)
		if res.hit:
			spawn_blood_burst(info.pos, -info.dir)
			if e is Node3D:
				spawn_decal(e.global_position + Vector3(0, 0.04, 0), Vector3.UP, false)
				spawn_wall_splatter(info.pos, info.dir, 1, 2.4)
			emit_signal("enemy_hit_confirmed", bool(res.killed), bool(res.crit))


func _fire_crossbow(origin: Vector3, forward: Vector3) -> void:
	if combat_audio:
		combat_audio.play_2d("crossbow_twang", 0.09, -2.5)
	var spawn_p := origin + forward * 0.65 + Vector3(0, -0.08, 0)
	var pr := spawn_projectile(spawn_p, forward * 36.0, 48.0, true, Color(1.0, 0.48, 0.10), 0.0, 0.0, true, 0.08)
	pr.burn_dps = 8.0
	pr.burn_duration = 3.0


func _fire_mortar(origin: Vector3, forward: Vector3) -> void:
	if combat_audio:
		combat_audio.play_2d("mortar_launch", 0.08, -1.5)
	var spawn_p := origin + forward * 0.75 + Vector3(0, -0.06, 0)
	var vel := (forward + Vector3(0, 0.24, 0)).normalized() * 19.5
	var pr := spawn_projectile(spawn_p, vel, 95.0, true, Color(0.76, 0.28, 1.0), 0.85, 4.2, false, 0.18)
	pr.guard_break = true


func _fire_machinegun(origin: Vector3, forward: Vector3) -> void:
	if combat_audio:
		combat_audio.play_2d("machinegun_shot", 0.09, -2.2)

	var space := get_world_3d().direct_space_state
	var muzzle := player.viewmodel.get_muzzle_world_pos() if (player and player.viewmodel) else origin
	var right := forward.cross(Vector3.UP).normalized()
	if right.length_squared() < 0.01:
		right = Vector3.RIGHT
	var up := right.cross(forward).normalized()
	var dir := (forward + right * randf_range(-0.030, 0.030) + up * randf_range(-0.026, 0.026)).normalized()
	var end_pt := origin + dir * 54.0
	var q := PhysicsRayQueryParameters3D.create(origin, end_pt, 1 | 4)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		end_pt = hit.position
		var col = hit.collider
		var res := _hit_collider(col, 18.0, dir * 3.0, hit.position)
		if res.hit:
			spawn_blood_burst(hit.position, -dir)
			emit_signal("enemy_hit_confirmed", bool(res.killed), bool(res.crit))
		else:
			spawn_spark_burst(hit.position, hit.normal, Color(1.0, 0.78, 0.30), 8, 0.20)
			if randf() < 0.35:
				spawn_decal(hit.position, hit.normal, true, 0.30)
	_spawn_tracer(muzzle, end_pt, Color(1.0, 0.82, 0.34))


func _fire_astral_staff(origin: Vector3, forward: Vector3) -> void:
	if combat_audio:
		combat_audio.play_2d("astral_cast", 0.06, -0.5)
	var spawn_p := origin + forward * 0.80 + Vector3(0, -0.05, 0)
	spawn_projectile(
		spawn_p, forward * 26.0, 155.0, true, Color(0.36, 0.86, 1.0),
		0.0, 0.0, false, 0.24, true, true
	)


func trigger_astral_chain(origin_pos: Vector3, primary_target: Object = null) -> void:
	if encounter_manager == null or not encounter_manager.has_method("get_living_enemies"):
		return
	var candidates: Array = []
	for e in encounter_manager.get_living_enemies():
		if not is_instance_valid(e) or e == primary_target:
			continue
		var d: float = e.global_position.distance_to(origin_pos)
		if d <= 6.5:
			candidates.append({"enemy": e, "dist": d})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.dist) < float(b.dist))
	var max_chains := mini(3, candidates.size())
	if max_chains <= 0:
		return
	if combat_audio:
		combat_audio.play_3d("astral_chain", origin_pos, 0.12, -1.0)
	for i in max_chains:
		var target_e: EnemyBase = candidates[i].enemy
		if not is_instance_valid(target_e) or target_e.state == EnemyBase.State.DEAD:
			continue
		var t_pos := target_e.global_position + Vector3(0.0, 1.05, 0.0)
		_spawn_lightning_arc(origin_pos, t_pos, Color(0.42, 0.90, 1.0))
		spawn_spark_burst(t_pos, Vector3.UP, Color(0.55, 0.72, 1.0), 16, 0.30)
		var push := (t_pos - origin_pos).normalized() * 6.0
		var killed: bool = target_e.take_damage(65.0, push, t_pos, EnemyBase.DeathStyle.ARCANE_SHATTER)
		emit_signal("enemy_hit_confirmed", killed, false)


func _spawn_lightning_arc(a: Vector3, b: Vector3, col: Color) -> void:
	var segs := 5
	var prev := a
	for i in range(1, segs + 1):
		var frac := float(i) / float(segs)
		var pt := a.lerp(b, frac)
		if i < segs:
			pt += Vector3(randf_range(-0.28, 0.28), randf_range(-0.24, 0.24), randf_range(-0.28, 0.28))
		_spawn_tracer(prev, pt, col)
		prev = pt


func spawn_projectile(pos: Vector3, vel: Vector3, dmg: float, from_player: bool, col: Color,
		grav: float = 0.0, splash: float = 0.0, bolt: bool = false, rad: float = 0.14,
		pierce: bool = false, astral_chain: bool = false) -> Projectile:
	var pr := Projectile.new()
	pr.combat_manager = self
	add_child(pr)
	pr.setup(pos, vel, dmg, from_player, col, grav, splash, bolt, rad, pierce, astral_chain)
	return pr


func resolve_projectile_impact(pr: Projectile, hit_pos: Vector3, hit_norm: Vector3, collider: Object) -> void:
	if pr.leave_magma_pool:
		spawn_magma_pool(Vector3(hit_pos.x, hit_pos.y + 0.04, hit_pos.z), 2.35, 5.5, 16.0)
	if pr.splash_radius > 0.0:
		_trigger_explosion(hit_pos, pr.damage, pr.splash_radius, pr.from_player, pr.color, pr.guard_break)
		return

	if pr.from_player:
		var res := _hit_collider(collider, pr.damage, pr.velocity.normalized() * 4.5, hit_pos, pr.guard_break, pr.burn_dps, pr.burn_duration)
		if res.hit:
			if pr.astral_chain:
				spawn_spark_burst(hit_pos, hit_norm, Color(0.40, 0.88, 1.0), 22, 0.38)
				_spawn_flash_light(hit_pos, Color(0.45, 0.82, 1.0), 7.5, 9.0, 0.26)
				trigger_astral_chain(hit_pos, collider)
			else:
				spawn_blood_burst(hit_pos, hit_norm)
				if collider is Node3D:
					spawn_decal(collider.global_position + Vector3(0, 0.04, 0), Vector3.UP, false)
			emit_signal("enemy_hit_confirmed", bool(res.killed), bool(res.crit))
		else:
			if pr.astral_chain:
				spawn_spark_burst(hit_pos, hit_norm, Color(0.42, 0.88, 1.0), 28, 0.45)
				_spawn_flash_light(hit_pos, Color(0.42, 0.85, 1.0), 8.5, 11.0, 0.32)
				spawn_decal(hit_pos, hit_norm, true, 1.45)
				trigger_astral_chain(hit_pos, null)
			else:
				spawn_spark_burst(hit_pos, hit_norm, pr.color)
				spawn_decal(hit_pos, hit_norm, true, 0.55)
	else:
		if collider == player and player:
			player.take_damage(pr.damage, pr.velocity.normalized())
		else:
			spawn_spark_burst(hit_pos, hit_norm, pr.color)
			spawn_decal(hit_pos, hit_norm, true, 0.55)


func _trigger_explosion(pos: Vector3, max_dmg: float, radius: float, from_player: bool, col: Color, guard_break: bool = false) -> void:
	if combat_audio:
		combat_audio.play_3d("mortar_explode", pos, 0.10, 1.0)
	spawn_spark_burst(pos, Vector3.UP, col, 28, 0.55)
	spawn_decal(pos, Vector3.UP, true, 2.2)

	# Brief explosion flash light
	var fl := OmniLight3D.new()
	fl.light_color = col
	fl.light_energy = 9.0
	fl.omni_range = radius * 2.5
	fl.shadow_enabled = false
	add_child(fl)
	fl.global_position = pos + Vector3(0, 0.4, 0)
	var tw := create_tween()
	tw.tween_property(fl, "light_energy", 0.0, 0.35)
	tw.tween_callback(fl.queue_free)

	if player:
		var pd := player.global_position.distance_to(pos)
		if pd < radius * 1.6:
			player.add_screen_shake(clampf(1.0 - pd / (radius * 1.6), 0.15, 0.75))
		if not from_player and pd < radius:
			var falloff := 1.0 - (pd / radius) * 0.65
			player.take_damage(max_dmg * falloff, (player.global_position - pos).normalized())

	if from_player and encounter_manager and encounter_manager.has_method("get_living_enemies"):
		for e in encounter_manager.get_living_enemies():
			var d: float = e.global_position.distance_to(pos)
			if d <= radius:
				var falloff: float = 1.0 - (d / radius) * 0.60
				var dir: Vector3 = (e.global_position - pos).normalized() + Vector3(0, 0.35, 0)
				if guard_break and e.has_method("break_guard"):
					e.break_guard()
				var killed: bool = e.take_damage(max_dmg * falloff, dir * 9.0, e.global_position + Vector3(0, 1.0, 0))
				spawn_blood_burst(e.global_position + Vector3(0, 1.0, 0), dir)
				spawn_decal(e.global_position + Vector3(0, 0.04, 0), Vector3.UP, false, 1.35)
				emit_signal("enemy_hit_confirmed", killed, false)


func spawn_shockwave_ring(origin: Vector3, max_radius: float = 13.0, speed: float = 11.5, damage: float = 22.0, col: Color = Color(1.0, 0.42, 0.12)) -> void:
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.88
	torus.outer_radius = 1.02
	torus.rings = 16
	torus.ring_segments = 10
	mi.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 4.2
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = Vector3(origin.x, origin.y + 0.24, origin.z)
	mi.scale = Vector3(0.8, 0.35, 0.8)
	_shockwaves.append({
		"node": mi,
		"mat": mat,
		"origin": origin,
		"radius": 0.8,
		"max_radius": max_radius,
		"speed": speed,
		"damage": damage,
		"hit_player": false,
	})


func spawn_magma_pool(origin: Vector3, radius: float = 2.2, duration: float = 5.5, dps: float = 16.0) -> void:
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius * 1.06
	cyl.height = 0.08
	cyl.radial_segments = 18
	mi.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.32, 0.04, 0.88)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.36, 0.05)
	mat.emission_energy_multiplier = 3.2
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = origin
	_magma_pools.append({
		"node": mi,
		"mat": mat,
		"origin": origin,
		"radius": radius,
		"ttl": duration,
		"max_ttl": duration,
		"dps": dps,
		"tick": 0.0,
	})


func spawn_flame_cone(origin: Vector3, forward: Vector3, length: float = 7.5, damage: float = 22.0) -> void:
	var fdir := Vector3(forward.x, 0.0, forward.z).normalized()
	if fdir.length_squared() < 0.01:
		fdir = Vector3.FORWARD
	for s in range(5):
		var frac := float(s + 1) / 5.0
		var pt := origin + fdir * (length * frac) + Vector3(0.0, 0.65, 0.0)
		spawn_spark_burst(pt, fdir, Color(1.0, 0.38, 0.06), 14, 0.42)
	_spawn_flash_light(origin + fdir * 2.5 + Vector3(0, 1.0, 0), Color(1.0, 0.40, 0.06), 6.5, 9.0, 0.32)
	if player and not player.is_dead:
		var to_p := player.global_position - origin
		var flat := Vector3(to_p.x, 0.0, to_p.z)
		var d := flat.length()
		if d <= length and d > 0.1 and fdir.dot(flat / d) > 0.68:
			player.take_damage(damage, fdir)


func spawn_decal(pos: Vector3, normal: Vector3, is_scorch: bool = false, size_m: float = 1.15) -> void:
	var kind := DecalLibrary.Kind.SCORCH if is_scorch else DecalLibrary.Kind.FRESH_BLOOD
	spawn_decal_kind(pos, normal, kind, size_m)


func spawn_decal_kind(pos: Vector3, normal: Vector3, kind: int, size_m: float = 1.15, em_energy: float = -1.0) -> Decal:
	var tset := DecalLibrary.get_set(kind)
	var d := Decal.new()
	d.texture_albedo = tset.albedo
	if tset.orm != null:
		d.texture_orm = tset.orm
	if tset.emission != null:
		d.texture_emission = tset.emission
		d.emission_energy = em_energy if em_energy >= 0.0 else (0.45 if kind == DecalLibrary.Kind.ARCANE_BURN else 0.25)
	d.size = Vector3(size_m, 0.52, size_m)
	d.modulate = Color(1, 1, 1, 0.90)
	d.cull_mask = 1
	add_child(d)
	d.global_position = pos + normal * 0.04
	if absf(normal.y) < 0.92:
		d.look_at(d.global_position + normal, Vector3.UP)
		d.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	d.rotate_object_local(Vector3.UP, randf_range(0.0, TAU))

	_decals.append(d)
	while _decals.size() > MAX_DECALS:
		var old: Decal = _decals.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	return d


func spawn_wall_splatter(origin: Vector3, preferred_dir: Vector3 = Vector3.ZERO, count: int = 2, max_dist: float = 2.6) -> void:
	if not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	for i in count:
		var dir := preferred_dir
		if dir.length_squared() < 0.01 or i > 0:
			var ang := randf_range(0.0, TAU)
			dir = Vector3(cos(ang), randf_range(-0.12, 0.18), sin(ang)).normalized()
		else:
			dir = (Vector3(dir.x, randf_range(-0.08, 0.14), dir.z)).normalized()
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * max_dist, 1)
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and absf(hit.normal.y) < 0.55:
			spawn_decal_kind(hit.position, hit.normal, DecalLibrary.Kind.FRESH_BLOOD, randf_range(0.85, 1.45))


func spawn_blood_burst(pos: Vector3, normal: Vector3) -> void:
	spawn_spark_burst(pos, normal, Color(0.75, 0.04, 0.05), 14, 0.25)


func spawn_spark_burst(pos: Vector3, normal: Vector3, col: Color, count: int = 12, life: float = 0.28) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var p := GPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.92
	p.amount = count
	p.lifetime = life
	var pm := ParticleProcessMaterial.new()
	pm.direction = normal if normal.length_squared() > 0.01 else Vector3.UP
	pm.spread = 58.0
	pm.gravity = Vector3(0, -9.8, 0)
	pm.initial_velocity_min = 2.4
	pm.initial_velocity_max = 6.2
	pm.scale_min = 0.05
	pm.scale_max = 0.13
	pm.color = col
	p.process_material = pm

	var qm := QuadMesh.new()
	qm.size = Vector2(0.16, 0.16)
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.vertex_color_use_as_albedo = true
	sm.albedo_texture = TorchFX.create_soft_particle_tex()
	qm.material = sm
	p.draw_pass_1 = qm
	add_child(p)
	p.global_position = pos
	p.emitting = true
	var tw := create_tween()
	tw.tween_interval(life + 0.15)
	tw.tween_callback(p.queue_free)


func spawn_gibs(pos: Vector3, col: Color, count: int = 6, speed_mult: float = 1.0, emissive_ratio: float = 0.0, emissive_col: Color = Color(1.0, 0.45, 0.08)) -> void:
	var floor_y := pos.y - 0.85
	for i in count:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var s := randf_range(0.08, 0.20)
		bm.size = Vector3(s, s * randf_range(0.5, 1.45), s * randf_range(0.55, 1.6))
		mi.mesh = bm
		var mat := StandardMaterial3D.new()
		var is_em := emissive_ratio > 0.0 and randf() < emissive_ratio
		if is_em:
			mat.albedo_color = emissive_col
			mat.emission_enabled = true
			mat.emission = emissive_col
			mat.emission_energy_multiplier = 3.2
			mat.roughness = 0.22
		else:
			mat.albedo_color = col.darkened(randf_range(0.0, 0.28))
			mat.roughness = 0.52
		mi.material_override = mat
		add_child(mi)
		mi.global_position = pos + Vector3(randf_range(-0.28, 0.28), randf_range(0.05, 0.75), randf_range(-0.28, 0.28))
		var vel := Vector3(
			randf_range(-4.8, 4.8) * speed_mult,
			randf_range(3.0, 6.8) * speed_mult,
			randf_range(-4.8, 4.8) * speed_mult
		)
		var spin := Vector3(randf_range(-10, 10), randf_range(-10, 10), randf_range(-10, 10))
		_gibs.append({"node": mi, "vel": vel, "spin": spin, "floor_y": floor_y + s * 0.5, "ttl": 9.0})

	while _gibs.size() > MAX_GIBS:
		var old: Dictionary = _gibs.pop_front()
		if is_instance_valid(old.node):
			old.node.queue_free()


func _spawn_flash_light(pos: Vector3, col: Color, peak_energy: float, light_range: float, duration: float) -> void:
	var fl := OmniLight3D.new()
	fl.light_color = col
	fl.light_energy = peak_energy
	fl.omni_range = light_range
	fl.shadow_enabled = false
	add_child(fl)
	fl.global_position = pos
	var tw := create_tween()
	tw.tween_property(fl, "light_energy", 0.0, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(fl.queue_free)


func _spawn_particle_cloud(pos: Vector3, col: Color, count: int, life: float, grav: Vector3,
		vel_min: float, vel_max: float, scale_min: float, scale_max: float,
		spread: float = 75.0, additive: bool = false, emit_radius: float = 0.25, one_shot: bool = true, explosiveness: float = 0.90) -> GPUParticles3D:
	if DisplayServer.get_name() == "headless":
		return null
	var p := GPUParticles3D.new()
	p.one_shot = one_shot
	p.explosiveness = explosiveness
	p.amount = count
	p.lifetime = life
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = spread
	pm.gravity = grav
	pm.initial_velocity_min = vel_min
	pm.initial_velocity_max = vel_max
	pm.scale_min = scale_min
	pm.scale_max = scale_max
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = emit_radius
	pm.color = col
	p.process_material = pm

	var qm := QuadMesh.new()
	qm.size = Vector2(0.24, 0.24)
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.vertex_color_use_as_albedo = true
	sm.albedo_texture = TorchFX.create_soft_particle_tex()
	qm.material = sm
	p.draw_pass_1 = qm
	add_child(p)
	p.global_position = pos
	p.emitting = true
	return p


func spawn_death_explosion(pos: Vector3, gib_col: Color, is_boss: bool = false) -> void:
	var center := pos + Vector3(0.0, 0.95, 0.0)
	var gib_count := 32 if is_boss else 18
	spawn_gibs(center, gib_col, gib_count, 1.55 if is_boss else 1.35, 0.35, Color(1.0, 0.42, 0.06))

	# Central + satellite wet blood splatters + wall splatter projection
	spawn_decal_kind(pos + Vector3(0.0, 0.04, 0.0), Vector3.UP, DecalLibrary.Kind.FRESH_BLOOD, 2.3 if is_boss else 1.55)
	spawn_decal_kind(pos + Vector3(0.0, 0.04, 0.0), Vector3.UP, DecalLibrary.Kind.SCORCH, 1.8 if is_boss else 1.15)
	var sat_count := 4 if is_boss else 2
	for _s in sat_count:
		var ang := randf_range(0.0, TAU)
		var rad := randf_range(0.85, 2.1 if is_boss else 1.55)
		spawn_decal_kind(pos + Vector3(cos(ang) * rad, 0.04, sin(ang) * rad), Vector3.UP, DecalLibrary.Kind.FRESH_BLOOD, randf_range(0.55, 0.95))
	spawn_wall_splatter(center, Vector3.ZERO, 4 if is_boss else 2, 2.8)

	# Blast flash light
	_spawn_flash_light(center, Color(1.0, 0.40, 0.10), 14.0 if is_boss else 9.0, 11.0 if is_boss else 7.5, 0.42 if is_boss else 0.28)

	# Expanding additive shockwave ring
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.35
	tm.outer_radius = 0.55
	tm.rings = 18
	tm.ring_segments = 8
	ring.mesh = tm
	var rmat := StandardMaterial3D.new()
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(1.0, 0.46, 0.12, 0.85)
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring.material_override = rmat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	ring.global_position = center
	var end_scale := 6.8 if is_boss else 4.2
	var rtw := create_tween()
	rtw.tween_property(ring, "scale", Vector3(end_scale, 0.35, end_scale), 0.34 if is_boss else 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	rtw.parallel().tween_property(rmat, "albedo_color:a", 0.0, 0.34 if is_boss else 0.26)
	rtw.tween_callback(ring.queue_free)

	# Arterial mist + fiery sparks
	var mist := _spawn_particle_cloud(center, Color(0.68, 0.05, 0.05, 0.92), 36 if is_boss else 24, 0.55, Vector3(0, -6.5, 0), 2.5, 6.8, 0.55, 1.35, 110.0, false, 0.35)
	if mist:
		var mtw := create_tween()
		mtw.tween_interval(0.75)
		mtw.tween_callback(mist.queue_free)
	var sparks := _spawn_particle_cloud(center, Color(1.0, 0.62, 0.16, 1.0), 40 if is_boss else 26, 0.48, Vector3(0, -9.0, 0), 4.0, 9.5, 0.22, 0.55, 120.0, true, 0.28)
	if sparks:
		var stw := create_tween()
		stw.tween_interval(0.65)
		stw.tween_callback(sparks.queue_free)

	# Nearby player screen shake
	if player:
		var pd := player.global_position.distance_to(pos)
		var shake_r := 14.0 if is_boss else 7.5
		if pd < shake_r:
			var intensity := clampf(1.0 - pd / shake_r, 0.15, 0.85 if is_boss else 0.48)
			player.add_screen_shake(intensity)


func spawn_death_burn_vfx(pos: Vector3, height: float, is_boss: bool = false) -> void:
	var mid := pos + Vector3(0.0, height * 0.45, 0.0)
	var dur := 1.85 if is_boss else 1.35
	spawn_decal(pos + Vector3(0.0, 0.04, 0.0), Vector3.UP, true, 2.2 if is_boss else 1.45)

	# Flickering immolation light
	var fl := OmniLight3D.new()
	fl.light_color = Color(1.0, 0.46, 0.08)
	fl.light_energy = 0.5
	fl.omni_range = 10.0 if is_boss else 6.8
	fl.shadow_enabled = false
	add_child(fl)
	fl.global_position = mid
	var ltw := create_tween()
	ltw.tween_property(fl, "light_energy", 8.5 if is_boss else 5.5, 0.22)
	ltw.tween_property(fl, "light_energy", 4.5 if is_boss else 3.0, dur * 0.45)
	ltw.tween_property(fl, "light_energy", 0.0, dur * 0.55)
	ltw.tween_callback(fl.queue_free)

	# Rising flame + ember column
	var embers := _spawn_particle_cloud(mid, Color(1.0, 0.55, 0.10, 0.95), 42 if is_boss else 28, 1.1, Vector3(0, 3.2, 0), 0.8, 2.6, 0.30, 0.78, 35.0, true, 0.48, false, 0.18)
	if embers:
		var etw := create_tween()
		etw.tween_interval(dur * 0.78)
		etw.tween_callback(func() -> void:
			if is_instance_valid(embers):
				embers.emitting = false
		)
		etw.tween_interval(1.25)
		etw.tween_callback(embers.queue_free)

	# Drifting grey/black ash flakes
	var ash := _spawn_particle_cloud(mid, Color(0.22, 0.20, 0.19, 0.85), 32 if is_boss else 22, 1.5, Vector3(0, 1.25, 0), 0.4, 1.4, 0.25, 0.65, 55.0, false, 0.55, false, 0.12)
	if ash:
		var atw := create_tween()
		atw.tween_interval(dur * 0.85)
		atw.tween_callback(func() -> void:
			if is_instance_valid(ash):
				ash.emitting = false
		)
		atw.tween_interval(1.65)
		atw.tween_callback(ash.queue_free)


func spawn_death_melt_vfx(pos: Vector3, melt_col: Color, is_boss: bool = false) -> void:
	var dur := 1.95 if is_boss else 1.45
	var max_rad := 1.85 if is_boss else 1.15

	# Persistent oxidized slag stain left behind after the melting puddle cools
	spawn_decal_kind(pos + Vector3(0.0, 0.04, 0.0), Vector3.UP, DecalLibrary.Kind.MELT_SLAG, 2.1 if is_boss else 1.45, 0.28)

	# Glistening expanding slag/ichor puddle
	var puddle := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.08
	cm.height = 0.03
	cm.radial_segments = 20
	puddle.mesh = cm
	var pmat := StandardMaterial3D.new()
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.albedo_color = melt_col.darkened(0.55)
	pmat.albedo_color.a = 0.92
	pmat.roughness = 0.08
	pmat.metallic = 0.22
	pmat.emission_enabled = true
	pmat.emission = melt_col
	pmat.emission_energy_multiplier = 2.2
	puddle.material_override = pmat
	puddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(puddle)
	puddle.global_position = pos + Vector3(0.0, 0.025, 0.0)
	puddle.scale = Vector3(0.18, 1.0, 0.18)

	var ptw := create_tween()
	ptw.tween_property(puddle, "scale", Vector3(max_rad, 1.0, max_rad), dur * 0.78).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	ptw.tween_interval(2.4)
	ptw.tween_property(pmat, "albedo_color:a", 0.0, 1.2)
	ptw.parallel().tween_property(pmat, "emission_energy_multiplier", 0.0, 1.2)
	ptw.tween_callback(puddle.queue_free)

	# Pulsing puddle light
	_spawn_flash_light(pos + Vector3(0.0, 0.45, 0.0), melt_col, 5.2 if is_boss else 3.6, 7.5 if is_boss else 5.2, dur + 0.6)

	# Sizzling vapor & popping droplets
	var steam := _spawn_particle_cloud(pos + Vector3(0.0, 0.25, 0.0), melt_col.lightened(0.25), 34 if is_boss else 22, 1.15, Vector3(0, 2.0, 0), 0.5, 1.9, 0.35, 0.95, 42.0, true, max_rad * 0.55, false, 0.15)
	if steam:
		var stw := create_tween()
		stw.tween_interval(dur)
		stw.tween_callback(func() -> void:
			if is_instance_valid(steam):
				steam.emitting = false
		)
		stw.tween_interval(1.3)
		stw.tween_callback(steam.queue_free)


func spawn_death_shatter_vfx(pos: Vector3, height: float, is_boss: bool = false) -> void:
	var center := pos + Vector3(0.0, height * 0.5, 0.0)
	var arc_col := Color(0.45, 0.85, 1.0)
	var violet_col := Color(0.76, 0.34, 1.0)

	# Glowing crystal/soul shards + persistent violet-frost arcane burn decal
	spawn_gibs(center, Color(0.25, 0.35, 0.55), 26 if is_boss else 16, 1.45 if is_boss else 1.25, 0.75, arc_col)
	spawn_decal_kind(pos + Vector3(0.0, 0.04, 0.0), Vector3.UP, DecalLibrary.Kind.ARCANE_BURN, 2.0 if is_boss else 1.35, 0.52)

	# Arcane detonation flash
	_spawn_flash_light(center, arc_col, 13.0 if is_boss else 8.5, 10.5 if is_boss else 7.2, 0.45)

	# Ascending spirit wisps + shatter sparks
	var wisps := _spawn_particle_cloud(center, violet_col, 36 if is_boss else 24, 1.15, Vector3(0, 3.8, 0), 1.4, 3.8, 0.35, 0.90, 55.0, true, 0.45)
	if wisps:
		var wtw := create_tween()
		wtw.tween_interval(1.3)
		wtw.tween_callback(wisps.queue_free)
	var shards := _spawn_particle_cloud(center, arc_col, 32 if is_boss else 20, 0.55, Vector3(0, -6.5, 0), 3.8, 8.2, 0.22, 0.52, 115.0, true, 0.30)
	if shards:
		var stw := create_tween()
		stw.tween_interval(0.70)
		stw.tween_callback(shards.queue_free)

	if player:
		var pd := player.global_position.distance_to(pos)
		var shake_r := 12.0 if is_boss else 6.5
		if pd < shake_r:
			player.add_screen_shake(clampf(1.0 - pd / shake_r, 0.12, 0.65 if is_boss else 0.36))


func _spawn_tracer(a: Vector3, b: Vector3, col: Color) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var diff := b - a
	var length := diff.length()
	if length < 0.2:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.018, 0.018, minf(length, 32.0))
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.5
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = (a + b) * 0.5
	mi.look_at(b, Vector3.UP)
	_tracers.append({"node": mi, "ttl": 0.06})


func _process(delta: float) -> void:
	var i := _gibs.size() - 1
	while i >= 0:
		var g: Dictionary = _gibs[i]
		g.ttl -= delta
		if g.ttl <= 0.0 or not is_instance_valid(g.node):
			if is_instance_valid(g.node):
				g.node.queue_free()
			_gibs.remove_at(i)
		else:
			var n: Node3D = g.node
			if n.global_position.y > g.floor_y or g.vel.y > 0.0:
				g.vel.y -= 18.0 * delta
				n.global_position += g.vel * delta
				n.rotation += g.spin * delta
				if n.global_position.y <= g.floor_y:
					n.global_position.y = g.floor_y
					g.vel.y = -g.vel.y * 0.32
					g.vel.x *= 0.55
					g.vel.z *= 0.55
					if absf(g.vel.y) < 0.6:
						g.vel = Vector3.ZERO
						g.spin = Vector3.ZERO
		i -= 1

	var j := _tracers.size() - 1
	while j >= 0:
		var tr: Dictionary = _tracers[j]
		tr.ttl -= delta
		if tr.ttl <= 0.0:
			if is_instance_valid(tr.node):
				tr.node.queue_free()
			_tracers.remove_at(j)
		j -= 1

	# Tick expanding jumpable shockwave rings
	var k := _shockwaves.size() - 1
	while k >= 0:
		var sw: Dictionary = _shockwaves[k]
		sw.radius = float(sw.radius) + float(sw.speed) * delta
		if sw.radius >= float(sw.max_radius) or not is_instance_valid(sw.node):
			if is_instance_valid(sw.node):
				sw.node.queue_free()
			_shockwaves.remove_at(k)
		else:
			var n: Node3D = sw.node
			n.scale = Vector3(sw.radius, 0.35, sw.radius)
			var fade := clampf(1.0 - (float(sw.radius) / float(sw.max_radius)), 0.0, 1.0)
			var mat: StandardMaterial3D = sw.mat
			mat.albedo_color.a = fade * 0.85
			if not bool(sw.hit_player) and player and not player.is_dead:
				var flat_d := Vector2(player.global_position.x - sw.origin.x, player.global_position.z - sw.origin.z).length()
				var dy := player.global_position.y - float(sw.origin.y)
				if absf(flat_d - float(sw.radius)) < 0.72 and dy < 0.75:
					sw.hit_player = true
					var push := Vector3(player.global_position.x - sw.origin.x, 0.0, player.global_position.z - sw.origin.z).normalized()
					player.take_damage(float(sw.damage), push)
		k -= 1

	# Tick lingering magma pools
	var m := _magma_pools.size() - 1
	while m >= 0:
		var mp: Dictionary = _magma_pools[m]
		mp.ttl = float(mp.ttl) - delta
		if mp.ttl <= 0.0 or not is_instance_valid(mp.node):
			if is_instance_valid(mp.node):
				mp.node.queue_free()
			_magma_pools.remove_at(m)
		else:
			var mat: StandardMaterial3D = mp.mat
			mat.albedo_color.a = clampf(float(mp.ttl) / minf(1.2, float(mp.max_ttl)), 0.0, 1.0) * 0.85
			mp.tick = float(mp.tick) - delta
			if mp.tick <= 0.0 and player and not player.is_dead:
				var flat_d := Vector2(player.global_position.x - mp.origin.x, player.global_position.z - mp.origin.z).length()
				var dy := absf(player.global_position.y - float(mp.origin.y))
				if flat_d <= float(mp.radius) and dy < 1.1:
					mp.tick = 0.45
					player.take_damage(float(mp.dps) * 0.45)
					if combat_audio:
						combat_audio.play_2d("lava_sizzle", 0.14, -4.0)
		m -= 1
