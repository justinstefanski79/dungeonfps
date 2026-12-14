class_name DungeonHazards
extends Node3D

var dungeon: DungeonBuilder
var player: PlayerExplorer
var combat_manager: CombatManager
var combat_audio: CombatAudio
var encounter_manager: EncounterManager

var urns: Array[Node3D] = []
var total_urns: int = 0
var urns_broken: int = 0
var spike_traps: Array[Dictionary] = []
var furnace_vents: Array[Dictionary] = []
var jump_pads: Array[Dictionary] = []


class BreakableUrn extends StaticBody3D:
	var hazards: DungeonHazards
	var broken: bool = false
	var loot_kind: int = PickupItem.Kind.AMMO

	func setup(p_hazards: DungeonHazards, pos: Vector3, p_loot: int) -> void:
		hazards = p_hazards
		loot_kind = p_loot
		collision_layer = 4
		collision_mask = 0
		var col := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.34
		cyl.height = 0.82
		col.shape = cyl
		col.position = Vector3(0, 0.41, 0)
		add_child(col)

		var ps := load("res://assets/models/pickups/pickup_crypt_urn.glb") as PackedScene
		if ps:
			var vis := ps.instantiate() as Node3D
			add_child(vis)
		global_position = pos

	func take_damage(_amount: float, _knock: Vector3 = Vector3.ZERO, _hit_pos: Vector3 = Vector3.ZERO, _force_death: int = -1) -> bool:
		if broken:
			return false
		broken = true
		if hazards:
			hazards._on_urn_broken(self, global_position, loot_kind)
		queue_free()
		return true


func populate() -> void:
	if dungeon == null:
		return

	# Place breakable crypt urns from active level blueprint
	for sp in dungeon.urn_spawns:
		var u := BreakableUrn.new()
		add_child(u)
		u.setup(self, sp[0], int(sp[1]))
		urns.append(u)
	total_urns = urns.size()

	# Place timed floor spike traps from active level blueprint
	for i in dungeon.trap_spawns.size():
		_spawn_spike_trap(dungeon.trap_spawns[i], float(i) * 0.9)

	# Place timed furnace flame vents (Level 3 & 5)
	for i in dungeon.furnace_vents.size():
		var fv: Array = dungeon.furnace_vents[i]
		_spawn_furnace_vent(fv[0], float(i) * 1.1)

	# Place arcane jump pads (Level 4 & 5)
	for jp in dungeon.jump_pads:
		_spawn_jump_pad(jp[0], float(jp[1]))


func _spawn_spike_trap(pos: Vector3, phase_offset: float) -> void:
	var root := Node3D.new()
	add_child(root)
	root.global_position = pos

	# Dark iron grate base plate
	var plate := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(1.8, 0.06, 1.8)
	plate.mesh = pm
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.16, 0.16, 0.20)
	pmat.metallic = 0.85
	pmat.roughness = 0.45
	plate.material_override = pmat
	plate.position.y = 0.03
	root.add_child(plate)

	# 9 iron spikes rising from the plate
	var spikes := Node3D.new()
	spikes.position.y = -0.52
	root.add_child(spikes)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.62, 0.64, 0.70)
	smat.metallic = 0.92
	smat.roughness = 0.28
	var cone := CylinderMesh.new()
	cone.top_radius = 0.008
	cone.bottom_radius = 0.065
	cone.height = 0.62
	for gx in [-0.55, 0.0, 0.55]:
		for gz in [-0.55, 0.0, 0.55]:
			var s := MeshInstance3D.new()
			s.mesh = cone
			s.material_override = smat
			s.position = Vector3(gx, 0.31, gz)
			spikes.add_child(s)

	spike_traps.append({
		"root": root,
		"spikes": spikes,
		"pos": pos,
		"timer": phase_offset,
		"extended": false,
		"dmg_cd": 0.0,
	})


func _spawn_furnace_vent(pos: Vector3, phase_offset: float) -> void:
	var root := Node3D.new()
	add_child(root)
	root.global_position = pos

	var grate := MeshInstance3D.new()
	var gm := CylinderMesh.new()
	gm.top_radius = 0.85
	gm.bottom_radius = 0.95
	gm.height = 0.08
	grate.mesh = gm
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.24, 0.14, 0.12)
	gmat.emission_enabled = true
	gmat.emission = Color(1.0, 0.34, 0.04)
	gmat.emission_energy_multiplier = 0.6
	gmat.metallic = 0.78
	grate.material_override = gmat
	grate.position.y = 0.04
	root.add_child(grate)

	var jet := MeshInstance3D.new()
	var jm := CylinderMesh.new()
	jm.top_radius = 0.65
	jm.bottom_radius = 0.35
	jm.height = 3.6
	jet.mesh = jm
	var jmat := StandardMaterial3D.new()
	jmat.albedo_color = Color(1.0, 0.45, 0.08, 0.78)
	jmat.emission_enabled = true
	jmat.emission = Color(1.0, 0.42, 0.06)
	jmat.emission_energy_multiplier = 4.2
	jmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	jmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	jet.material_override = jmat
	jet.position.y = 1.8
	jet.visible = false
	root.add_child(jet)

	furnace_vents.append({
		"root": root,
		"gmat": gmat,
		"jet": jet,
		"pos": pos,
		"timer": phase_offset,
		"erupting": false,
		"dmg_cd": 0.0,
	})


func _spawn_jump_pad(pos: Vector3, vel_y: float) -> void:
	var root := Node3D.new()
	add_child(root)
	root.global_position = pos

	var pad := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.92
	pm.bottom_radius = 1.05
	pm.height = 0.10
	pad.mesh = pm
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.18, 0.75, 0.95)
	pmat.emission_enabled = true
	pmat.emission = Color(0.28, 0.88, 1.0)
	pmat.emission_energy_multiplier = 3.0
	pmat.metallic = 0.5
	pad.material_override = pmat
	pad.position.y = 0.05
	root.add_child(pad)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.68
	tm.outer_radius = 0.80
	ring.mesh = tm
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.45, 0.95, 1.0, 0.75)
	rmat.emission_enabled = true
	rmat.emission = Color(0.45, 0.95, 1.0)
	rmat.emission_energy_multiplier = 4.0
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override = rmat
	ring.position.y = 0.35
	root.add_child(ring)

	jump_pads.append({
		"root": root,
		"ring": ring,
		"pos": pos,
		"vel_y": vel_y,
		"cd": 0.0,
	})


func _on_urn_broken(_urn: BreakableUrn, pos: Vector3, loot_kind: int) -> void:
	urns_broken += 1
	if combat_audio:
		combat_audio.play_3d("urn_shatter", pos, 0.14, -1.0)
	if combat_manager:
		combat_manager.spawn_gibs(pos + Vector3(0, 0.45, 0), Color(0.42, 0.28, 0.20), 6)
	# Deterministic sustain loop: 90% drop chance on urns
	if randf() < 0.90 and encounter_manager:
		encounter_manager._spawn_pickup(loot_kind, pos)


func _physics_process(delta: float) -> void:
	for tr in spike_traps:
		tr.timer = fmod(float(tr.timer) + delta, 3.6)
		tr.dmg_cd = maxf(0.0, float(tr.dmg_cd) - delta)
		var t: float = float(tr.timer)
		var sp: Node3D = tr.spikes
		# 0.0..2.2 retracted, 2.2..2.55 warning rattle, 2.55..3.25 extended, 3.25..3.6 retract
		var was_ext: bool = bool(tr.extended)
		var is_ext := (t >= 2.55 and t <= 3.25)
		tr.extended = is_ext
		if is_ext and not was_ext and combat_audio:
			combat_audio.play_3d("spike_trap", tr.pos, 0.10, -4.0)

		var target_y := -0.54
		if t >= 2.20 and t < 2.55:
			target_y = -0.44 + sin(t * 60.0) * 0.03
		elif is_ext:
			target_y = 0.04
		sp.position.y = lerpf(sp.position.y, target_y, clampf(delta * 22.0, 0.0, 1.0))

		if is_ext and float(tr.dmg_cd) <= 0.0:
			var hit_any := false
			if player and not player.is_dead:
				var pd: float = Vector2(player.global_position.x - tr.pos.x, player.global_position.z - tr.pos.z).length()
				if pd < 1.05 and absf(player.global_position.y - tr.pos.y) < 1.0:
					player.take_damage(16.0, Vector3.UP)
					hit_any = true
			if encounter_manager:
				for e in encounter_manager.get_living_enemies():
					var ed: float = Vector2(e.global_position.x - tr.pos.x, e.global_position.z - tr.pos.z).length()
					if ed < 1.15 and absf(e.global_position.y - tr.pos.y) < 1.0:
						e.take_damage(28.0, Vector3.UP * 3.0, e.global_position + Vector3(0, 0.4, 0))
						hit_any = true
			if hit_any:
				tr.dmg_cd = 0.55

	# Timed Furnace Flame Vents (L3 & L5)
	for fv in furnace_vents:
		fv.timer = fmod(float(fv.timer) + delta, 4.4)
		fv.dmg_cd = maxf(0.0, float(fv.dmg_cd) - delta)
		var t: float = float(fv.timer)
		var gmat: StandardMaterial3D = fv.gmat
		var jet: MeshInstance3D = fv.jet
		var was_erupt := bool(fv.erupting)
		var is_erupt := (t >= 3.30 and t <= 4.10)
		fv.erupting = is_erupt
		jet.visible = is_erupt
		if is_erupt:
			gmat.emission_energy_multiplier = 4.5
			if not was_erupt and combat_audio:
				combat_audio.play_3d("death_burn", fv.pos, 0.12, -3.5)
		elif t >= 2.40:
			gmat.emission_energy_multiplier = 1.6 + sin(t * 26.0) * 1.0
		else:
			gmat.emission_energy_multiplier = 0.55

		if is_erupt and float(fv.dmg_cd) <= 0.0:
			var hit_any := false
			if player and not player.is_dead:
				var pd: float = Vector2(player.global_position.x - fv.pos.x, player.global_position.z - fv.pos.z).length()
				if pd < 1.15 and player.global_position.y >= fv.pos.y - 0.5 and player.global_position.y <= fv.pos.y + 3.8:
					player.take_damage(20.0, Vector3.UP)
					hit_any = true
			if encounter_manager:
				for e in encounter_manager.get_living_enemies():
					var ed: float = Vector2(e.global_position.x - fv.pos.x, e.global_position.z - fv.pos.z).length()
					if ed < 1.30 and e.global_position.y >= fv.pos.y - 0.5 and e.global_position.y <= fv.pos.y + 3.8:
						e.take_damage(38.0, Vector3.UP * 5.0, e.global_position + Vector3(0, 0.6, 0))
						hit_any = true
			if hit_any:
				fv.dmg_cd = 0.48

	# Arcane Jump Pads (L4 & L5)
	for jp in jump_pads:
		jp.cd = maxf(0.0, float(jp.cd) - delta)
		var ring: MeshInstance3D = jp.ring
		ring.position.y = 0.35 + sin(Time.get_ticks_msec() * 0.005) * 0.16
		if float(jp.cd) <= 0.0 and player and not player.is_dead:
			var pd: float = Vector2(player.global_position.x - jp.pos.x, player.global_position.z - jp.pos.z).length()
			if pd < 1.15 and absf(player.global_position.y - jp.pos.y) < 1.1:
				jp.cd = 0.65
				player.launch_jump_pad(float(jp.vel_y))
				if combat_manager:
					combat_manager.spawn_spark_burst(jp.pos + Vector3(0, 0.4, 0), Vector3.UP, Color(0.35, 0.92, 1.0), 18, 0.35)
