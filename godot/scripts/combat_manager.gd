class_name CombatManager
extends Node3D

signal enemy_hit_confirmed(is_kill: bool, is_crit: bool)

const MAX_DECALS := 100
const MAX_GIBS := 64
const MAX_CASINGS := 32

var player: PlayerExplorer
var combat_audio: CombatAudio
var encounter_manager: Node

var _decals: Array[Decal] = []
var _gibs: Array[Dictionary] = []
var _casings: Array[Dictionary] = []
var _tracers: Array[Dictionary] = []
var _shockwaves: Array[Dictionary] = []
var _magma_pools: Array[Dictionary] = []
var _oil_slicks: Array[Dictionary] = []
var _singularities: Array[Dictionary] = []
var _active_mortars: Array[Projectile] = []
var _hitstop_active: bool = false
var last_hit_was_glance: bool = false

# Shared cached VFX meshes & materials to avoid per-shot GPU resource allocation churn
var _shared_particle_tex: ImageTexture = null
var _shared_casing_mesh: CylinderMesh = null
var _shared_brass_mat: StandardMaterial3D = null
var _shared_hull_mat: StandardMaterial3D = null
var _shared_tracer_mesh: BoxMesh = null
var _sparks_explosion_scene: PackedScene = null
var _singularity_core_scene: PackedScene = null


func _ready() -> void:
	_shared_particle_tex = TorchFX.create_soft_particle_tex()
	_shared_casing_mesh = CylinderMesh.new()
	_shared_casing_mesh.top_radius = 0.011
	_shared_casing_mesh.bottom_radius = 0.011
	_shared_casing_mesh.height = 0.045
	_shared_casing_mesh.radial_segments = 6
	_shared_brass_mat = StandardMaterial3D.new()
	_shared_brass_mat.albedo_color = Color(0.88, 0.68, 0.24)
	_shared_brass_mat.metallic = 0.90
	_shared_brass_mat.roughness = 0.26
	_shared_hull_mat = StandardMaterial3D.new()
	_shared_hull_mat.albedo_color = Color(0.76, 0.14, 0.12)
	_shared_hull_mat.metallic = 0.22
	_shared_hull_mat.roughness = 0.42
	_shared_tracer_mesh = BoxMesh.new()
	_shared_tracer_mesh.size = Vector3(0.018, 0.018, 1.0)
	if ResourceLoader.exists("res://assets/models/vfx/sparksexplosion.glb"):
		_sparks_explosion_scene = load("res://assets/models/vfx/sparksexplosion.glb") as PackedScene
	if ResourceLoader.exists("res://assets/models/vfx/uttm_core__final.glb"):
		_singularity_core_scene = load("res://assets/models/vfx/uttm_core__final.glb") as PackedScene

	# Pre-warm procedural PBR combat decal sets (albedo + ORM roughness + emission)
	for k in [
		DecalLibrary.Kind.FRESH_BLOOD,
		DecalLibrary.Kind.SCORCH,
		DecalLibrary.Kind.MELT_SLAG,
		DecalLibrary.Kind.ARCANE_BURN,
		DecalLibrary.Kind.OIL_SPILL,
	]:
		DecalLibrary.get_set(k)


func _alert_nearby_enemies(origin: Vector3, radius: float = 16.0) -> void:
	if encounter_manager == null or not encounter_manager.has_method("alert_near"):
		return
	encounter_manager.alert_near(origin, radius)


func spawn_shell_casing(is_shotgun_hull: bool = false) -> void:
	if DisplayServer.get_name() == "headless" or player == null or player.camera == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _shared_casing_mesh
	mi.material_override = _shared_hull_mat if is_shotgun_hull else _shared_brass_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if is_shotgun_hull:
		mi.scale = Vector3(1.55, 1.35, 1.55)
	add_child(mi)
	var cam_xf := player.camera.global_transform
	var right := cam_xf.basis.x.normalized()
	var up := cam_xf.basis.y.normalized()
	var fwd := -cam_xf.basis.z.normalized()
	var spawn_p := cam_xf.origin + right * 0.22 + up * -0.14 + fwd * 0.42
	mi.global_position = spawn_p
	var floor_y := player.global_position.y + 0.02
	var vel := right * randf_range(2.2, 3.8) + up * randf_range(1.2, 2.4) - fwd * randf_range(0.3, 1.1) + player.velocity * 0.35
	var spin := Vector3(randf_range(-18, 18), randf_range(-18, 18), randf_range(-18, 18))
	_casings.append({"node": mi, "vel": vel, "spin": spin, "floor_y": floor_y, "ttl": 5.5, "clinked": false})
	while _casings.size() > MAX_CASINGS:
		var old: Dictionary = _casings.pop_front()
		if is_instance_valid(old.node):
			old.node.queue_free()


func handle_player_alt_fire(weapon_idx: int, origin: Vector3, forward: Vector3) -> void:
	match weapon_idx:
		PlayerExplorer.WeaponId.MACE:
			# Immediate parry sweep check on nearby incoming enemy projectiles
			for ch in get_children():
				if ch is Projectile and not ch.from_player and not ch.is_parried:
					var to_p: Vector3 = ch.global_position - origin
					if to_p.length() <= 3.3 and forward.dot(to_p.normalized()) > 0.15:
						ch.deflect_by_player(forward)
						if player:
							player.notify_parry_success()
						break
		PlayerExplorer.WeaponId.REVOLVER, PlayerExplorer.WeaponId.CROSSBOW, PlayerExplorer.WeaponId.MORTAR, PlayerExplorer.WeaponId.MACHINEGUN:
			# ADS zoom weapons handle RMB as hold-to-aim in PlayerExplorer (no rapid alt-fire dump)
			pass
		PlayerExplorer.WeaponId.SHOTGUN:
			_fire_shotgun(origin, forward, true)
		PlayerExplorer.WeaponId.ASTRAL_STAFF:
			_fire_astral_singularity(origin, forward)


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
		guard_break: bool = false, burn_dps: float = 0.0, burn_dur: float = 0.0, force_death: int = -1, ads_precision: bool = false) -> Dictionary:
	last_hit_was_glance = false
	if col == null:
		return {"hit": false, "killed": false, "crit": false, "glance": false}
	if col.has_meta("projectile_owner"):
		var pr_owner = col.get_meta("projectile_owner")
		if is_instance_valid(pr_owner) and pr_owner.has_method("take_damage"):
			var k: bool = pr_owner.take_damage(dmg, knock, hit_pos)
			return {"hit": true, "killed": k, "crit": false, "glance": false}
	if col.has_method("take_damage"):
		var zone := "torso"
		if col.has_method("resolve_hit_zone"):
			zone = String(col.resolve_hit_zone(hit_pos, knock))
		elif col.has_method("is_headshot_pos") and col.is_headshot_pos(hit_pos):
			zone = "head"
		var is_crit := (zone == "head")
		var is_glance := (zone == "glance")
		last_hit_was_glance = is_glance
		if is_crit and ads_precision:
			dmg *= 1.125 # Precision ADS skull-shot bonus (+12.5% on top of 2.0x headshot = 2.25x)
		if guard_break and col.has_method("break_guard"):
			col.break_guard()
		var killed: bool = col.take_damage(dmg, knock, hit_pos, force_death)
		if not killed and burn_dps > 0.0 and burn_dur > 0.0 and col.has_method("apply_burn"):
			col.apply_burn(burn_dps, burn_dur)
		return {"hit": true, "killed": killed, "crit": is_crit, "glance": is_glance}
	return {"hit": false, "killed": false, "crit": false, "glance": false}


func _has_world_los(a: Vector3, b: Vector3) -> bool:
	if not is_inside_tree():
		return true
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return space.intersect_ray(q).is_empty()


func _fire_mace(origin: Vector3, forward: Vector3) -> void:
	var is_katana := (player != null and player.katana_mode)
	if combat_audio:
		if is_katana:
			combat_audio.play_2d("katana_swing", 0.08, -1.5)
		else:
			combat_audio.play_2d("mace_swing", 0.10, -2.0)

	# 3-hit combo pacing: Mace (26/36 dmg, 2.65m) vs Katana (24/35 dmg, 2.90m wider sleek arc, snappier swing)
	var is_finisher := (player != null and player._mace_combo == 2)
	var base_dmg := (35.0 if is_finisher else 24.0) if is_katana else (36.0 if is_finisher else 26.0)
	var reach := 2.90 if is_katana else 2.65
	var arc_dot := 0.36 if is_katana else 0.45
	var hit_any := false
	if encounter_manager and encounter_manager.has_method("get_living_enemies"):
		for e in encounter_manager.get_living_enemies():
			var hit_p: Vector3 = e.global_position + Vector3(0, 1.0, 0)
			var to_e: Vector3 = hit_p - origin
			var dist := to_e.length()
			if dist <= reach and forward.dot(to_e.normalized()) > arc_dot and _has_world_los(origin, hit_p):
				if is_finisher and e.has_method("break_guard"):
					e.break_guard()
				# Skilled Parry/Swap riposte bonus on already-staggered enemies
				var dmg := base_dmg * (1.35 if e.state == EnemyBase.State.STAGGER else 1.0)
				var killed: bool = e.take_damage(dmg, forward * (7.5 if is_finisher else 5.2), hit_p)
				spawn_blood_burst(hit_p, -forward)
				if is_katana:
					spawn_spark_burst(hit_p, -forward, Color(1.0, 0.24, 0.18), 8, 0.24)
				spawn_decal(e.global_position + Vector3(0, 0.05, 0), Vector3.UP, false)
				spawn_wall_splatter(hit_p, forward, 1, 2.0)
				last_hit_was_glance = false
				emit_signal("enemy_hit_confirmed", killed, false)
				hit_any = true
				# Modest melee finisher sustain (+8 Armor or +6 HP) instead of a full +30 pickup drop
				if killed and player:
					if player.armor < player.max_armor:
						player.add_armor(8.0)
					else:
						player.add_health(6.0)

	if hit_any:
		_trigger_hitstop(0.032 if is_finisher else 0.020)
		if combat_audio:
			combat_audio.play_2d("mace_hit", 0.12, -1.0 if is_finisher else -2.2)
		return

	# Check wall or breakable urn strike
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + forward * (2.80 if is_katana else 2.55), 1 | 4)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var col = hit.collider
		var res := _hit_collider(col, base_dmg, forward * 5.2, hit.position, is_finisher)
		if res.hit:
			emit_signal("enemy_hit_confirmed", bool(res.killed), bool(res.crit))
		else:
			spawn_spark_burst(hit.position, hit.normal, Color(1.0, 0.36, 0.22) if is_katana else Color(1.0, 0.78, 0.35))
			if combat_audio:
				combat_audio.play_3d("mace_hit", hit.position, 0.15, -4.0)


func _fire_revolver(origin: Vector3, forward: Vector3) -> void:
	var is_ads := (player != null and player.get_ads_blend() > 0.45)
	if combat_audio:
		var low_p := player.get_ammo_pitch_bonus() if player else 0.0
		combat_audio.play_2d("revolver_shot", (0.04 if is_ads else 0.06) + low_p, -1.5)
		combat_audio.play_2d("sub_punch", 0.06, -5.5)
	_alert_nearby_enemies(origin, 17.0)
	spawn_shell_casing(false)

	var space := get_world_3d().direct_space_state
	var muzzle := player.viewmodel.get_muzzle_world_pos() if (player and player.viewmodel) else origin
	var right := forward.cross(Vector3.UP).normalized()
	if right.length_squared() < 0.01:
		right = Vector3.RIGHT
	var up := right.cross(forward).normalized()
	var sp := 0.0012 if is_ads else (0.006 if (player and player.is_crouching()) else 0.011)
	var dir := (forward + right * randf_range(-sp, sp) + up * randf_range(-sp, sp)).normalized()
	var end_pt := origin + dir * 68.0
	var q := PhysicsRayQueryParameters3D.create(origin, end_pt, 1 | 4)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		end_pt = hit.position
		var col = hit.collider
		var res := _hit_collider(col, 35.0, dir * 5.2, hit.position, false, 0.0, 0.0, -1, is_ads)
		if res.hit:
			if bool(res.glance):
				spawn_spark_burst(hit.position, -dir, Color(0.82, 0.84, 0.90), 6, 0.16)
			else:
				spawn_blood_burst(hit.position, -dir)
			if bool(res.crit):
				spawn_spark_burst(hit.position, -dir, Color(1.0, 0.90, 0.32), 14, 0.24)
			if col is Node3D and not bool(res.glance):
				spawn_decal(col.global_position + Vector3(0, 0.04, 0), Vector3.UP, false)
				spawn_wall_splatter(hit.position, dir, 1, 2.3)
			emit_signal("enemy_hit_confirmed", bool(res.killed), bool(res.crit))
		else:
			spawn_spark_burst(hit.position, hit.normal, Color(1.0, 0.84, 0.42))
			spawn_decal(hit.position, hit.normal, true, 0.36)
	_spawn_tracer(muzzle, end_pt, Color(1.0, 0.92, 0.60) if is_ads else Color(1.0, 0.88, 0.48))


func _fire_shotgun(origin: Vector3, forward: Vector3, both_barrels: bool = false) -> void:
	if combat_audio:
		combat_audio.play_2d("shotgun_blast", 0.09 if both_barrels else 0.07, 0.4 if both_barrels else -1.0)
		combat_audio.play_2d("sub_punch", 0.04, -2.5 if both_barrels else -4.0)
	_alert_nearby_enemies(origin, 22.0 if both_barrels else 18.0)
	spawn_shell_casing(true)
	if both_barrels:
		spawn_shell_casing(true)

	var space := get_world_3d().direct_space_state
	var muzzle := player.viewmodel.get_muzzle_world_pos() if (player and player.viewmodel) else origin
	var right := forward.cross(Vector3.UP).normalized()
	if right.length_squared() < 0.01:
		right = Vector3.RIGHT
	var up := right.cross(forward).normalized()

	var pellets := 16 if both_barrels else 8
	var sx_lim := 0.105 if both_barrels else 0.075
	var sy_lim := 0.075 if both_barrels else 0.055
	var hit_enemies: Dictionary = {}
	for p in pellets:
		var sx := randf_range(-sx_lim, sx_lim)
		var sy := randf_range(-sy_lim, sy_lim)
		var dir := (forward + right * sx + up * sy).normalized()
		var end_pt := origin + dir * 42.0
		var q := PhysicsRayQueryParameters3D.create(origin, end_pt, 1 | 4)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			end_pt = hit.position
			var col = hit.collider
			if col and (col.has_method("take_damage") or col.has_meta("projectile_owner")):
				hit_enemies[col] = hit_enemies.get(col, {"dmg": 0.0, "pos": hit.position, "dir": dir, "best_rank": 0})
				hit_enemies[col].dmg += 14.0
				# Track the most central pellet hit position (avoid letting a single fringe pellet downgrade a center blast or upgrade a body shot)
				var zrank := 2
				if col.has_method("resolve_hit_zone"):
					var hz := String(col.resolve_hit_zone(hit.position, dir))
					zrank = 3 if hz == "head" else (2 if hz == "torso" else (1 if hz == "legs" else 0))
				if zrank > int(hit_enemies[col].best_rank):
					hit_enemies[col].best_rank = zrank
					hit_enemies[col].pos = hit.position
			else:
				if p % 2 == 0:
					spawn_spark_burst(hit.position, hit.normal, Color(1.0, 0.76, 0.32), 8, 0.22)
				if p % 3 == 0:
					spawn_decal(hit.position, hit.normal, true, 0.45)
		_spawn_tracer(muzzle, end_pt, Color(1.0, 0.80, 0.38))

	var killed_any := false
	for e in hit_enemies.keys():
		if not is_instance_valid(e):
			continue
		var info: Dictionary = hit_enemies[e]
		var res := _hit_collider(e, float(info.dmg), info.dir * (9.5 if both_barrels else 5.5), info.pos, both_barrels)
		if res.hit:
			spawn_blood_burst(info.pos, -info.dir)
			if e is Node3D:
				spawn_decal(e.global_position + Vector3(0, 0.04, 0), Vector3.UP, false)
				spawn_wall_splatter(info.pos, info.dir, 1, 2.4)
			if bool(res.killed):
				killed_any = true
			emit_signal("enemy_hit_confirmed", bool(res.killed), bool(res.crit))
	if killed_any:
		_trigger_hitstop(0.026 if both_barrels else 0.018)


func _fire_crossbow(origin: Vector3, forward: Vector3) -> void:
	var is_ads := (player != null and player.get_ads_blend() > 0.45)
	if combat_audio:
		combat_audio.play_2d("crossbow_twang", 0.06 if is_ads else 0.09, -1.2 if is_ads else -2.5)
	var spawn_p := origin + forward * 0.65 + Vector3(0, -0.06 if is_ads else -0.08, 0)
	if is_ads:
		# Marksman Zoomed Bolt: high-velocity piercing ember bolt that rewards scoped long-range aim
		var pr := spawn_projectile(spawn_p, forward * 54.0, 62.0, true, Color(1.0, 0.74, 0.16), 0.0, 0.0, true, 0.10, true, false)
		pr.burn_dps = 11.0
		pr.burn_duration = 3.5
		pr.guard_break = true
	else:
		var pr := spawn_projectile(spawn_p, forward * 36.0, 48.0, true, Color(1.0, 0.48, 0.10), 0.0, 0.0, true, 0.08)
		pr.burn_dps = 8.0
		pr.burn_duration = 3.0


func _fire_mortar(origin: Vector3, forward: Vector3) -> void:
	if combat_audio:
		combat_audio.play_2d("mortar_launch", 0.08, -1.5)
	_alert_nearby_enemies(origin, 22.0)
	var spawn_p := origin + forward * 0.80 + Vector3(0, -0.05, 0)
	# BFG (RPG-7): high-velocity flat-trajectory warhead with minimal drop and heavy splash
	var vel := (forward + Vector3(0, 0.025, 0)).normalized() * 29.5
	var pr := spawn_projectile(spawn_p, vel, 95.0, true, Color(1.0, 0.52, 0.14), 0.10, 4.2, false, 0.18)
	pr.guard_break = true
	pr.is_mortar_shell = true
	_active_mortars.append(pr)


func _detonate_active_mortars() -> void:
	var detonated := false
	for pr in _active_mortars:
		if is_instance_valid(pr) and pr.is_inside_tree():
			pr.detonate_now(1.25)
			detonated = true
	_active_mortars.clear()
	if not detonated and combat_audio:
		combat_audio.play_2d("reload_start", 0.10, -7.0)


func _fire_machinegun(origin: Vector3, forward: Vector3) -> void:
	var is_ads := (player != null and player.get_ads_blend() > 0.45)
	if combat_audio:
		var low_ammo_p := player.get_ammo_pitch_bonus() if player else 0.0
		combat_audio.play_2d("machinegun_shot", (0.07 if is_ads else 0.09) + low_ammo_p, -2.2)
		if low_ammo_p > 0.08:
			combat_audio.play_2d("reload_start", 0.05, -10.5)
	_alert_nearby_enemies(origin, 19.0)
	spawn_shell_casing(false)

	var space := get_world_3d().direct_space_state
	var muzzle := player.viewmodel.get_muzzle_world_pos() if (player and player.viewmodel) else origin
	var right := forward.cross(Vector3.UP).normalized()
	if right.length_squared() < 0.01:
		right = Vector3.RIGHT
	var up := right.cross(forward).normalized()
	var sp := (0.008 if (player and player.is_crouching()) else 0.011) if is_ads else (0.018 if (player and player.is_crouching()) else 0.030)
	var dir := (forward + right * randf_range(-sp, sp) + up * randf_range(-sp, sp)).normalized()
	var end_pt := origin + dir * 58.0
	var q := PhysicsRayQueryParameters3D.create(origin, end_pt, 1 | 4)
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		end_pt = hit.position
		var col = hit.collider
		var res := _hit_collider(col, 16.0, dir * 3.0, hit.position, false, 0.0, 0.0, -1, is_ads)
		if res.hit:
			if bool(res.glance):
				spawn_spark_burst(hit.position, -dir, Color(0.80, 0.82, 0.88), 4, 0.14)
			else:
				spawn_blood_burst(hit.position, -dir)
			emit_signal("enemy_hit_confirmed", bool(res.killed), bool(res.crit))
		else:
			spawn_spark_burst(hit.position, hit.normal, Color(1.0, 0.78, 0.30), 6, 0.18)
			if randf() < 0.35:
				spawn_decal(hit.position, hit.normal, true, 0.30)
	_spawn_tracer(muzzle, end_pt, Color(1.0, 0.86, 0.44) if is_ads else Color(1.0, 0.82, 0.34))


func _fire_astral_staff(origin: Vector3, forward: Vector3) -> void:
	if combat_audio:
		combat_audio.play_2d("astral_cast", 0.06, -0.5)
	_alert_nearby_enemies(origin, 20.0)
	var spawn_p := origin + forward * 0.80 + Vector3(0, -0.05, 0)
	spawn_projectile(
		spawn_p, forward * 26.0, 155.0, true, Color(1.0, 0.46, 0.10),
		0.0, 0.0, false, 0.24, true, true
	)


func _fire_astral_singularity(origin: Vector3, forward: Vector3) -> void:
	if combat_audio:
		combat_audio.play_2d("astral_cast", 0.04, 0.5)
	_alert_nearby_enemies(origin, 22.0)
	# Place vortex ahead along aim ray (stops before hitting solid wall)
	var target_p := origin + forward * 11.5
	var space := get_world_3d().direct_space_state
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(origin, target_p, 1)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			target_p = hit.position + hit.normal * 1.1
	var root := Node3D.new()
	add_child(root)
	root.global_position = target_p

	var spin_node: Node3D = null
	if _singularity_core_scene != null:
		var core_inst := _singularity_core_scene.instantiate() as Node3D
		if core_inst != null:
			_disable_shadows_recursive(core_inst)
			core_inst.scale = Vector3.ONE * 0.06
			root.add_child(core_inst)
			var ctw := create_tween()
			ctw.tween_property(core_inst, "scale", Vector3.ONE * 0.82, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			spin_node = core_inst

	if spin_node == null:
		var core := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.42
		sph.height = 0.84
		core.mesh = sph
		var cmat := StandardMaterial3D.new()
		cmat.albedo_color = Color(0.22, 0.06, 0.02)
		cmat.emission_enabled = true
		cmat.emission = Color(1.0, 0.34, 0.04)
		cmat.emission_energy_multiplier = 4.5
		core.material_override = cmat
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(core)

		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.65
		tm.outer_radius = 0.82
		ring.mesh = tm
		var rmat := StandardMaterial3D.new()
		rmat.albedo_color = Color(1.0, 0.64, 0.16, 0.88)
		rmat.emission_enabled = true
		rmat.emission = Color(1.0, 0.50, 0.10)
		rmat.emission_energy_multiplier = 4.6
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring.material_override = rmat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ring)
		spin_node = ring

	var vl := OmniLight3D.new()
	vl.light_color = Color(0.55, 0.68, 1.0)
	vl.light_energy = 7.5
	vl.omni_range = 12.0
	vl.shadow_enabled = false
	root.add_child(vl)

	_singularities.append({
		"node": root,
		"ring": spin_node,
		"pos": target_p,
		"ttl": 2.6,
		"tick": 0.0,
	})


func trigger_astral_chain(origin_pos: Vector3, primary_target: Object = null) -> void:
	electrify_water_at(origin_pos)
	if encounter_manager == null or not encounter_manager.has_method("get_living_enemies"):
		return
	var candidates: Array = []
	for e in encounter_manager.get_living_enemies():
		if not is_instance_valid(e) or e == primary_target:
			continue
		var d: float = e.global_position.distance_to(origin_pos)
		if d <= 6.5 and _has_world_los(origin_pos, e.global_position + Vector3(0.0, 1.05, 0.0)):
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


func electrify_water_at(origin_pos: Vector3) -> int:
	if player == null or player.dungeon == null:
		return 0
	var wz: Array = player.dungeon.get_water_zone_at(origin_pos)
	if wz.is_empty():
		return 0
	var wy: float = float(wz[4]) + 0.08
	var surf_pt := Vector3(origin_pos.x, wy, origin_pos.z)
	spawn_spark_burst(surf_pt, Vector3.UP, Color(0.35, 0.94, 1.0), 30, 0.55)
	_spawn_flash_light(surf_pt + Vector3(0, 0.35, 0), Color(0.35, 0.92, 1.0), 10.0, 14.0, 0.38)
	if combat_audio:
		combat_audio.play_3d("astral_chain", surf_pt, 0.10, 1.5)
	var shocked := 0
	if encounter_manager and encounter_manager.has_method("get_living_enemies"):
		var x0: float = float(int(wz[0])) * DungeonBuilder.CELL_SIZE - 0.5
		var z0: float = float(int(wz[1])) * DungeonBuilder.CELL_SIZE - 0.5
		var x1: float = float(int(wz[2]) + 1) * DungeonBuilder.CELL_SIZE + 0.5
		var z1: float = float(int(wz[3]) + 1) * DungeonBuilder.CELL_SIZE + 0.5
		for e in encounter_manager.get_living_enemies():
			if not is_instance_valid(e) or e.state == EnemyBase.State.DEAD:
				continue
			var ep: Vector3 = e.global_position
			if ep.x >= x0 and ep.x <= x1 and ep.z >= z0 and ep.z <= z1 and ep.y <= float(wz[4]) + 1.2:
				var e_hit := Vector3(ep.x, wy + 0.65, ep.z)
				_spawn_lightning_arc(surf_pt, e_hit, Color(0.40, 0.95, 1.0))
				spawn_spark_burst(e_hit, Vector3.UP, Color(0.45, 0.95, 1.0), 14, 0.32)
				var k: bool = e.take_damage(48.0, Vector3.UP * 3.0, e_hit, EnemyBase.DeathStyle.ARCANE_SHATTER)
				emit_signal("enemy_hit_confirmed", k, true)
				shocked += 1
	return shocked


func trigger_cryo_burst(pos: Vector3, radius: float = 5.8) -> int:
	spawn_spark_burst(pos + Vector3(0, 0.8, 0), Vector3.UP, Color(0.55, 0.96, 1.0), 34, 0.65)
	_spawn_flash_light(pos + Vector3(0, 0.9, 0), Color(0.45, 0.92, 1.0), 10.5, radius * 2.2, 0.45)
	spawn_decal(pos + Vector3(0, 0.04, 0), Vector3.UP, true, 2.1)
	if combat_audio:
		combat_audio.play_3d("death_shatter", pos, 0.08, 1.5)
	var frozen := 0
	var blast_origin := pos + Vector3(0, 0.6, 0)
	if encounter_manager and encounter_manager.has_method("get_living_enemies"):
		for e in encounter_manager.get_living_enemies():
			if not is_instance_valid(e) or e.state == EnemyBase.State.DEAD:
				continue
			var ep: Vector3 = e.global_position
			if ep.distance_to(pos) <= radius and _has_world_los(blast_origin, ep + Vector3(0, 0.9, 0)):
				if e.has_method("apply_freeze"):
					e.apply_freeze(4.2)
					frozen += 1
					emit_signal("enemy_hit_confirmed", false, true)
	return frozen


func _make_floor_decal(kind: int, diam: float, yaw: float, em_energy: float = 0.0, mod_col: Color = Color.WHITE) -> Decal:
	var tset := DecalLibrary.get_set(kind)
	var d := Decal.new()
	d.texture_albedo = tset.albedo
	d.texture_orm = tset.orm
	if tset.emission != null:
		d.texture_emission = tset.emission
		d.emission_energy = em_energy
	d.modulate = mod_col
	d.size = Vector3(diam, 0.85, diam)
	d.cull_mask = 1
	d.distance_fade_enabled = true
	d.distance_fade_begin = 34.0
	d.distance_fade_length = 12.0
	d.rotation.y = yaw
	return d


func _make_pool_fire_particles(radius: float, flame_col: Color, amount: int = 28) -> GPUParticles3D:
	var fp := GPUParticles3D.new()
	fp.amount = amount
	fp.lifetime = 0.78
	fp.randomness = 0.45
	fp.position = Vector3(0.0, 0.08, 0.0)
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pmat.emission_ring_axis = Vector3(0.0, 1.0, 0.0)
	pmat.emission_ring_height = 0.06
	pmat.emission_ring_radius = radius * 0.78
	pmat.emission_ring_inner_radius = 0.08
	pmat.direction = Vector3(0.0, 1.0, 0.0)
	pmat.spread = 22.0
	pmat.gravity = Vector3(0.0, 1.85, 0.0)
	pmat.initial_velocity_min = 0.45
	pmat.initial_velocity_max = 1.25
	pmat.scale_min = 0.42
	pmat.scale_max = 0.92
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.94, 0.68, 0.90))
	grad.add_point(0.35, Color(flame_col.r, flame_col.g, flame_col.b, 0.82))
	grad.set_color(1, Color(flame_col.r * 0.45, flame_col.g * 0.14, 0.02, 0.0))
	var gtex := GradientTexture1D.new()
	gtex.gradient = grad
	pmat.color_ramp = gtex
	fp.process_material = pmat
	var qm := QuadMesh.new()
	qm.size = Vector2(0.72, 1.05)
	var qmat := StandardMaterial3D.new()
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qmat.vertex_color_use_as_albedo = true
	if _shared_particle_tex != null:
		qmat.albedo_texture = _shared_particle_tex
	qmat.emission_enabled = true
	qmat.emission = flame_col
	qmat.emission_energy_multiplier = 2.4
	qm.material = qmat
	fp.draw_pass_1 = qm
	fp.visibility_range_end = 40.0
	return fp


func spawn_oil_slick(pos: Vector3, radius: float = 2.6) -> void:
	# Organic floor-projected oil spill decals (no flat geometric CylinderMesh circle)
	var root := Node3D.new()
	add_child(root)
	root.global_position = Vector3(pos.x, pos.y + 0.03, pos.z)
	var oil_decals: Array[Decal] = []
	var main_yaw := randf() * TAU
	var main_d := _make_floor_decal(DecalLibrary.Kind.OIL_SPILL, radius * 2.1, main_yaw, 0.0, Color(0.82, 0.86, 0.94, 0.92))
	root.add_child(main_d)
	oil_decals.append(main_d)
	var sat_offsets: Array[Dictionary] = []
	for s_i in 2:
		var ang := main_yaw + float(s_i) * PI * 0.85 + randf_range(-0.4, 0.4)
		var dist := radius * randf_range(0.32, 0.56)
		var off := Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		var s_diam := radius * randf_range(0.95, 1.35)
		var s_yaw := randf() * TAU
		var sd := _make_floor_decal(DecalLibrary.Kind.OIL_SPILL, s_diam, s_yaw, 0.0, Color(0.82, 0.86, 0.94, 0.84))
		sd.position = off
		root.add_child(sd)
		oil_decals.append(sd)
		sat_offsets.append({"off": off, "diam": s_diam, "yaw": s_yaw})
	_oil_slicks.append({
		"node": root,
		"oil_decals": oil_decals,
		"fire_decals": [],
		"sat_offsets": sat_offsets,
		"main_yaw": main_yaw,
		"fire_fx": null,
		"origin": pos,
		"radius": radius,
		"ignited": false,
		"ttl": 7.5,
		"tick": 0.0,
		"light": null,
	})


func ignite_oil_near(pos: Vector3, radius: float = 3.2) -> int:
	var ignited_count := 0
	var queue: Array[Vector3] = [pos]
	var radii: Array[float] = [radius]
	while not queue.is_empty():
		var cur_p: Vector3 = queue.pop_front()
		var cur_r: float = radii.pop_front()
		for slick in _oil_slicks:
			if bool(slick.ignited) or not is_instance_valid(slick.node):
				continue
			var so: Vector3 = slick.origin
			var flat_d := Vector2(so.x - cur_p.x, so.z - cur_p.z).length()
			if flat_d <= float(slick.radius) + cur_r and absf(so.y - cur_p.y) <= 2.6:
				slick.ignited = true
				slick.ttl = 7.5
				slick.tick = 0.08
				var srad: float = float(slick.radius)
				var fire_decals: Array[Decal] = []
				var fire_mod := Color(1.0, 0.44, 0.08, 0.92)
				var fmain := _make_floor_decal(DecalLibrary.Kind.MELT_SLAG, srad * 2.05, float(slick.main_yaw), 2.2, fire_mod)
				slick.node.add_child(fmain)
				fire_decals.append(fmain)
				for so_d in slick.sat_offsets:
					var fsat := _make_floor_decal(DecalLibrary.Kind.MELT_SLAG, float(so_d.diam), float(so_d.yaw), 1.8, fire_mod)
					fsat.position = so_d.off
					slick.node.add_child(fsat)
					fire_decals.append(fsat)
				slick.fire_decals = fire_decals
				if DisplayServer.get_name() != "headless":
					var fp := _make_pool_fire_particles(srad, Color(1.0, 0.44, 0.08), 32)
					slick.node.add_child(fp)
					slick.fire_fx = fp
				var fl := OmniLight3D.new()
				fl.light_color = Color(1.0, 0.48, 0.14)
				fl.light_energy = 4.6
				fl.omni_range = srad * 3.2
				fl.shadow_enabled = false
				fl.position = Vector3(0, 0.65, 0)
				slick.node.add_child(fl)
				slick.light = fl
				spawn_spark_burst(so + Vector3(0, 0.2, 0), Vector3.UP, Color(1.0, 0.55, 0.14), 24, 0.55)
				if combat_audio:
					combat_audio.play_3d("lava_sizzle", so, 0.12, 1.0)
				ignited_count += 1
				# Chain-ignite overlapping adjacent oil slicks
				queue.append(so)
				radii.append(srad + 1.4)
	return ignited_count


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
		var pool_pos := hit_pos
		if absf(hit_norm.y) < 0.45:
			pool_pos += hit_norm * 0.45
		spawn_magma_pool(pool_pos, 2.35, 5.5, 16.0)
	if pr.burn_dps > 0.0:
		ignite_oil_near(hit_pos, 2.6)
	if pr.splash_radius > 0.0:
		# Shatter directly-struck breakables (glass windows, crates, urns, cryo pods) before splash
		if pr.from_player and collider != null and not (collider is EnemyBase) and collider.has_method("take_damage"):
			collider.take_damage(pr.damage, pr.velocity.normalized() * 6.0, hit_pos)
		_trigger_explosion(hit_pos, pr.damage, pr.splash_radius, pr.from_player, pr.color, pr.guard_break)
		return

	if pr.from_player:
		var res := _hit_collider(collider, pr.damage, pr.velocity.normalized() * 4.5, hit_pos, pr.guard_break, pr.burn_dps, pr.burn_duration)
		if res.hit:
			if pr.astral_chain:
				spawn_spark_burst(hit_pos, hit_norm, Color(1.0, 0.50, 0.12), 22, 0.38)
				_spawn_flash_light(hit_pos, Color(1.0, 0.48, 0.10), 7.5, 9.0, 0.26)
				trigger_astral_chain(hit_pos, collider)
			else:
				spawn_blood_burst(hit_pos, hit_norm)
				if collider is Node3D:
					spawn_decal(collider.global_position + Vector3(0, 0.04, 0), Vector3.UP, false)
			emit_signal("enemy_hit_confirmed", bool(res.killed), bool(res.crit))
		else:
			if pr.astral_chain:
				spawn_spark_burst(hit_pos, hit_norm, Color(1.0, 0.50, 0.12), 28, 0.45)
				_spawn_flash_light(hit_pos, Color(1.0, 0.48, 0.10), 8.5, 11.0, 0.32)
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
	ignite_oil_near(pos, radius)
	if combat_audio:
		combat_audio.play_3d("mortar_explode", pos, 0.10, 1.0)
	spawn_spark_burst(pos, Vector3.UP, col, 28, 0.55)
	_spawn_explosion_burst_vfx(pos + Vector3(0.0, 0.55, 0.0), col, clampf(radius * 0.28, 0.95, 2.1), 0.50)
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

	var blast_origin := pos + Vector3(0.0, 0.4, 0.0)
	if player:
		var pd := player.global_position.distance_to(pos)
		if pd < radius * 1.6:
			player.add_screen_shake(clampf(1.0 - pd / (radius * 1.6), 0.15, 0.75))
		if not from_player and pd < radius and _has_world_los(blast_origin, player.global_position + Vector3(0.0, 1.1, 0.0)):
			var falloff := 1.0 - (pd / radius) * 0.65
			player.take_damage(max_dmg * falloff, (player.global_position - pos).normalized())

	if from_player and encounter_manager and encounter_manager.has_method("get_living_enemies"):
		for e in encounter_manager.get_living_enemies():
			var d: float = e.global_position.distance_to(pos)
			var e_mid: Vector3 = e.global_position + Vector3(0.0, 1.0, 0.0)
			if d <= radius and _has_world_los(blast_origin, e_mid):
				var falloff: float = 1.0 - (d / radius) * 0.60
				var dir: Vector3 = (e.global_position - pos).normalized() + Vector3(0, 0.35, 0)
				if guard_break and e.has_method("break_guard"):
					e.break_guard()
				var killed: bool = e.take_damage(max_dmg * falloff, dir * 9.0, e_mid)
				spawn_blood_burst(e_mid, dir)
				spawn_decal(e.global_position + Vector3(0, 0.04, 0), Vector3.UP, false, 1.35)
				emit_signal("enemy_hit_confirmed", killed, false)

	# Shatter breakable glass panes, crates, urns, and cryo pods inside the blast radius (layer 4)
	if from_player and is_inside_tree():
		var space := get_world_3d().direct_space_state
		if space != null:
			var sq := PhysicsShapeQueryParameters3D.new()
			var sph := SphereShape3D.new()
			sph.radius = radius * 1.15
			sq.shape = sph
			sq.transform = Transform3D(Basis.IDENTITY, blast_origin)
			sq.collision_mask = 4
			for hit_d in space.intersect_shape(sq, 24):
				var bcol = hit_d.get("collider")
				if bcol != null and is_instance_valid(bcol) and not (bcol is EnemyBase) and bcol.has_method("take_damage"):
					var cpos: Vector3 = bcol.global_position if bcol is Node3D else pos
					bcol.take_damage(max_dmg, (cpos - pos).normalized() * 6.0, cpos)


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
	# Always snap magma pools onto the actual dungeon floor so wall/chest projectile hits never float in mid-air
	var floor_y := origin.y
	if player != null and player.dungeon != null:
		floor_y = player.dungeon.get_floor_height_at(origin) + 0.05
	else:
		var space := get_world_3d().direct_space_state
		if space:
			var rq := PhysicsRayQueryParameters3D.create(origin + Vector3(0, 0.5, 0), origin + Vector3(0, -12.0, 0))
			rq.collision_mask = 1
			var rhit := space.intersect_ray(rq)
			if not rhit.is_empty():
				floor_y = float(rhit.position.y) + 0.05
	origin = Vector3(origin.x, floor_y, origin.z)
	# Organic floor-projected molten magma decals + rising flame wisps (no flat CylinderMesh circle)
	var root := Node3D.new()
	add_child(root)
	root.global_position = origin
	var magma_decals: Array[Decal] = []
	var m_yaw := randf() * TAU
	var m_mod := Color(1.0, 0.34, 0.05, 0.92)
	var md := _make_floor_decal(DecalLibrary.Kind.MELT_SLAG, radius * 2.1, m_yaw, 2.4, m_mod)
	root.add_child(md)
	magma_decals.append(md)
	for s_i in 2:
		var ang := m_yaw + float(s_i) * PI * 0.9 + randf_range(-0.4, 0.4)
		var dist := radius * randf_range(0.30, 0.54)
		var sd := _make_floor_decal(DecalLibrary.Kind.MELT_SLAG, radius * randf_range(0.85, 1.25), randf() * TAU, 1.9, m_mod)
		sd.position = Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		root.add_child(sd)
		magma_decals.append(sd)
	var m_fx: GPUParticles3D = null
	if DisplayServer.get_name() != "headless":
		m_fx = _make_pool_fire_particles(radius * 0.85, Color(1.0, 0.36, 0.05), 20)
		root.add_child(m_fx)
	var ml := OmniLight3D.new()
	ml.light_color = Color(1.0, 0.40, 0.08)
	ml.light_energy = 3.2
	ml.omni_range = radius * 2.6
	ml.shadow_enabled = false
	ml.position = Vector3(0.0, 0.50, 0.0)
	root.add_child(ml)
	_magma_pools.append({
		"node": root,
		"decals": magma_decals,
		"fire_fx": m_fx,
		"light": ml,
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
		if d <= length and d > 0.1 and absf(to_p.y) < 2.6 and fdir.dot(flat / d) > 0.68 and _has_world_los(origin + Vector3(0, 1.0, 0), player.global_position + Vector3(0, 1.0, 0)):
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
	sm.albedo_texture = _shared_particle_tex if _shared_particle_tex != null else TorchFX.create_soft_particle_tex()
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
	if is_inside_tree():
		var space := get_world_3d().direct_space_state
		if space != null:
			var fq := PhysicsRayQueryParameters3D.create(pos + Vector3(0.0, 0.35, 0.0), pos + Vector3(0.0, -14.0, 0.0), 1)
			var fhit := space.intersect_ray(fq)
			if not fhit.is_empty():
				floor_y = float(fhit.position.y)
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
	sm.albedo_texture = _shared_particle_tex if _shared_particle_tex != null else TorchFX.create_soft_particle_tex()
	qm.material = sm
	p.draw_pass_1 = qm
	add_child(p)
	p.global_position = pos
	p.emitting = true
	return p


func _disable_shadows_recursive(n: Node) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_disable_shadows_recursive(c)


func _collect_explosion_mats(n: Node, tint_col: Color, out_mats: Array[StandardMaterial3D]) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			var base_mat: Material = mi.mesh.surface_get_material(0)
			var sm: StandardMaterial3D = null
			if base_mat is StandardMaterial3D:
				sm = (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			else:
				sm = StandardMaterial3D.new()
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			sm.cull_mode = BaseMaterial3D.CULL_DISABLED
			sm.albedo_color = tint_col.lightened(0.28)
			sm.albedo_color.a = 0.95
			sm.emission_enabled = true
			sm.emission = tint_col
			sm.emission_energy_multiplier = 4.4
			mi.material_override = sm
			out_mats.append(sm)
	for c in n.get_children():
		_collect_explosion_mats(c, tint_col, out_mats)


func _spawn_explosion_burst_vfx(pos: Vector3, tint_col: Color, peak_scale: float = 1.35, duration: float = 0.50) -> void:
	if _sparks_explosion_scene == null:
		return
	var pivot := Node3D.new()
	add_child(pivot)
	pivot.global_position = pos
	pivot.rotation = Vector3(randf_range(-0.22, 0.22), randf_range(0.0, TAU), randf_range(-0.22, 0.22))
	pivot.scale = Vector3.ONE * (peak_scale * 0.14)

	var mats: Array[StandardMaterial3D] = []
	for layer_i in 2:
		var layer_holder := Node3D.new()
		if layer_i == 1:
			layer_holder.rotation = Vector3(0.58, PI * 0.52, -0.34)
			layer_holder.scale = Vector3.ONE * 0.86
		pivot.add_child(layer_holder)
		var inst := _sparks_explosion_scene.instantiate() as Node3D
		if inst != null:
			# Recenter sparksexplosion.glb around its mesh AABB center (-0.288, 2.719, 0.272)
			inst.position = Vector3(0.2881, -2.7188, -0.2716)
			layer_holder.add_child(inst)
			_collect_explosion_mats(inst, tint_col, mats)

	var expand_t := duration * 0.28
	var fade_t := duration * 0.72
	var spin_target := pivot.rotation.y + randf_range(0.7, 1.45)
	var tw := create_tween()
	tw.tween_property(pivot, "scale", Vector3.ONE * peak_scale, expand_t).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(pivot, "rotation:y", spin_target, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(pivot, "scale", Vector3.ONE * (peak_scale * 1.42), fade_t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	for sm in mats:
		tw.parallel().tween_property(sm, "albedo_color:a", 0.0, fade_t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(sm, "emission_energy_multiplier", 0.0, fade_t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(pivot.queue_free)


func spawn_death_explosion(pos: Vector3, _gib_col: Color, is_boss: bool = false) -> void:
	var center := pos + Vector3(0.0, 0.95, 0.0)
	_spawn_explosion_burst_vfx(center, Color(1.0, 0.56, 0.18), 2.15 if is_boss else 1.35, 0.62 if is_boss else 0.48)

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

	# Brief crisp additive shockwave ring
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.50
	tm.rings = 18
	tm.ring_segments = 8
	ring.mesh = tm
	var rmat := StandardMaterial3D.new()
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(1.0, 0.46, 0.12, 0.55)
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ring.material_override = rmat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	ring.global_position = center
	var end_scale := 4.2 if is_boss else 2.6
	var rtw := create_tween()
	rtw.tween_property(ring, "scale", Vector3(end_scale, 0.25, end_scale), 0.30 if is_boss else 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	rtw.parallel().tween_property(rmat, "albedo_color:a", 0.0, 0.30 if is_boss else 0.22)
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

	# Organic splatter slag/ichor decals that cool from molten glow into dark oxidized residue
	# (replaces the old geometric CylinderMesh disc that looked like a flat orange circle)
	var main_dec := spawn_decal_kind(pos + Vector3(0.0, 0.04, 0.0), Vector3.UP, DecalLibrary.Kind.MELT_SLAG, 2.0 if is_boss else 1.35, 1.45)
	if main_dec != null:
		main_dec.modulate = Color(1.0, 0.58, 0.30, 1.0) if melt_col.r > melt_col.g else Color(0.65, 1.0, 0.65, 1.0)
		var dtw := create_tween()
		dtw.tween_interval(dur * 0.45)
		dtw.tween_property(main_dec, "emission_energy", 0.22, dur + 1.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	spawn_decal_kind(pos + Vector3(0.0, 0.04, 0.0), Vector3.UP, DecalLibrary.Kind.SCORCH, 1.45 if is_boss else 0.95)
	var sat_count := 3 if is_boss else 2
	for _s in sat_count:
		var ang := randf_range(0.0, TAU)
		var rad := randf_range(0.55, 1.25 if is_boss else 0.85)
		var sat_dec := spawn_decal_kind(pos + Vector3(cos(ang) * rad, 0.04, sin(ang) * rad), Vector3.UP, DecalLibrary.Kind.MELT_SLAG, randf_range(0.45, 0.78), 0.95)
		if sat_dec != null:
			sat_dec.modulate = Color(1.0, 0.58, 0.30, 1.0) if melt_col.r > melt_col.g else Color(0.65, 1.0, 0.65, 1.0)
			var stw_d := create_tween()
			stw_d.tween_interval(dur * 0.35)
			stw_d.tween_property(sat_dec, "emission_energy", 0.14, dur + 1.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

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

	# Arcane explosion burst + persistent violet-frost arcane burn decal
	_spawn_explosion_burst_vfx(center, arc_col, 2.0 if is_boss else 1.25, 0.58 if is_boss else 0.45)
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
	mi.mesh = _shared_tracer_mesh if _shared_tracer_mesh != null else BoxMesh.new()
	mi.scale = Vector3(1.0, 1.0, minf(length, 32.0))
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

	# Tick bouncing brass shell casings & shotgun hulls
	var ci := _casings.size() - 1
	while ci >= 0:
		var cs: Dictionary = _casings[ci]
		cs.ttl = float(cs.ttl) - delta
		if cs.ttl <= 0.0 or not is_instance_valid(cs.node):
			if is_instance_valid(cs.node):
				cs.node.queue_free()
			_casings.remove_at(ci)
		else:
			var n: Node3D = cs.node
			if n.global_position.y > float(cs.floor_y) or (cs.vel as Vector3).y > 0.0:
				cs.vel.y -= 16.0 * delta
				n.global_position += (cs.vel as Vector3) * delta
				n.rotation += (cs.spin as Vector3) * delta
				if n.global_position.y <= float(cs.floor_y):
					n.global_position.y = float(cs.floor_y)
					if not bool(cs.get("clinked", false)):
						cs["clinked"] = true
						if combat_audio:
							combat_audio.play_3d("casing_clink", n.global_position, 0.06, -8.0)
					cs.vel.y = -(cs.vel as Vector3).y * 0.42
					cs.vel.x *= 0.58
					cs.vel.z *= 0.58
					if absf((cs.vel as Vector3).y) < 0.5:
						cs.vel = Vector3.ZERO
						cs.spin = Vector3.ZERO
		ci -= 1

	# Tick Astral Staff Gravity Singularity vortices
	var si := _singularities.size() - 1
	while si >= 0:
		var sg: Dictionary = _singularities[si]
		sg.ttl = float(sg.ttl) - delta
		if sg.ttl <= 0.0 or not is_instance_valid(sg.node):
			var spos: Vector3 = sg.pos
			if is_instance_valid(sg.node):
				sg.node.queue_free()
			_singularities.remove_at(si)
			_trigger_explosion(spos, 65.0, 5.2, true, Color(0.45, 0.85, 1.0), true)
		else:
			var rnode: Node3D = sg.ring
			if is_instance_valid(rnode):
				rnode.rotation.y += delta * 3.8
				rnode.rotation.x += delta * 1.4
				rnode.rotation.z += delta * 0.9
			sg.tick = float(sg.tick) - delta
			var do_tick := float(sg.tick) <= 0.0
			if do_tick:
				sg.tick = 0.35
			if encounter_manager and encounter_manager.has_method("get_living_enemies"):
				var spos: Vector3 = sg.pos
				for e in encounter_manager.get_living_enemies():
					if not is_instance_valid(e) or e.state == EnemyBase.State.DEAD:
						continue
					var e_pos: Vector3 = e.global_position
					var to_v: Vector3 = spos - (e_pos + Vector3(0, 0.9, 0))
					var d: float = to_v.length()
					if d <= 8.5 and d > 0.45 and _has_world_los(spos, e_pos + Vector3(0, 0.9, 0)):
						var pull: Vector3 = (to_v / d) * (5.5 if e.is_boss else 14.0) * delta
						e.velocity.x += pull.x
						e.velocity.z += pull.z
						if do_tick and d <= 5.0:
							var sk: bool = e.take_damage(14.0, Vector3.ZERO, e_pos + Vector3(0, 0.9, 0), EnemyBase.DeathStyle.ARCANE_SHATTER)
							emit_signal("enemy_hit_confirmed", sk, false)
		si -= 1

	# Tick ignited oil slick fire hazards
	var oi := _oil_slicks.size() - 1
	while oi >= 0:
		var slick: Dictionary = _oil_slicks[oi]
		if not is_instance_valid(slick.node):
			_oil_slicks.remove_at(oi)
			oi -= 1
			continue
		if bool(slick.ignited):
			slick.ttl = float(slick.ttl) - delta
			if slick.ttl <= 0.0:
				var so_end: Vector3 = slick.origin
				var srad_end: float = float(slick.radius)
				slick.node.queue_free()
				_oil_slicks.remove_at(oi)
				spawn_decal_kind(so_end + Vector3(0.0, 0.04, 0.0), Vector3.UP, DecalLibrary.Kind.SCORCH, srad_end * 1.55)
			else:
				var fade := clampf(float(slick.ttl) / 1.8, 0.0, 1.0)
				var flick := 1.0 + sin(float(Time.get_ticks_msec()) * 0.016) * 0.22
				for fd in slick.fire_decals:
					if is_instance_valid(fd):
						(fd as Decal).albedo_mix = fade
						(fd as Decal).emission_energy = 2.1 * flick * fade
				for od in slick.oil_decals:
					if is_instance_valid(od):
						(od as Decal).albedo_mix = fade
				if slick.fire_fx != null and is_instance_valid(slick.fire_fx):
					(slick.fire_fx as GPUParticles3D).emitting = float(slick.ttl) > 1.0
				if slick.light and is_instance_valid(slick.light):
					(slick.light as OmniLight3D).light_energy = 4.6 * flick * fade
				slick.tick = float(slick.tick) - delta
				if slick.tick <= 0.0:
					slick.tick = 0.42
					var so: Vector3 = slick.origin
					var srad: float = float(slick.radius)
					if randf() < 0.65:
						spawn_spark_burst(so + Vector3(randf_range(-srad * 0.6, srad * 0.6), 0.15, randf_range(-srad * 0.6, srad * 0.6)), Vector3.UP, Color(1.0, 0.50, 0.12), 5, 0.35)
					if encounter_manager and encounter_manager.has_method("get_living_enemies"):
						for e in encounter_manager.get_living_enemies():
							if not is_instance_valid(e) or e.state == EnemyBase.State.DEAD:
								continue
							var ep: Vector3 = e.global_position
							if Vector2(ep.x - so.x, ep.z - so.z).length() <= srad + 0.55 and absf(ep.y - so.y) < 1.6:
								var bk: bool = e.take_damage(24.0, Vector3.ZERO, ep + Vector3(0, 0.7, 0), EnemyBase.DeathStyle.BURN_ASH)
								emit_signal("enemy_hit_confirmed", bk, false)
		oi -= 1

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
			var mfade := clampf(float(mp.ttl) / minf(1.4, float(mp.max_ttl)), 0.0, 1.0)
			var mflick := 1.0 + sin(float(Time.get_ticks_msec()) * 0.013) * 0.18
			for md in mp.decals:
				if is_instance_valid(md):
					(md as Decal).albedo_mix = mfade
					(md as Decal).emission_energy = 2.2 * mflick * mfade
			if mp.fire_fx != null and is_instance_valid(mp.fire_fx):
				(mp.fire_fx as GPUParticles3D).emitting = float(mp.ttl) > 0.9
			if mp.light != null and is_instance_valid(mp.light):
				(mp.light as OmniLight3D).light_energy = 3.2 * mflick * mfade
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
