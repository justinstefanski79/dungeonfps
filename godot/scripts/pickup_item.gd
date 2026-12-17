class_name PickupItem
extends Node3D

signal picked_up(item: PickupItem, message: String)

enum Kind { IRON_KEY, HEALTH, ARMOR, AMMO, WEAPON, OVERCHARGE, MEGA_SOUL, HASTE }

const MODELS := {
	Kind.IRON_KEY: "res://assets/models/pickups/pickup_rusty_key.glb",
	Kind.HEALTH:   "res://assets/models/pickups/pickup_health.glb",
	Kind.ARMOR:    "res://assets/models/pickups/pickup_armor.glb",
	Kind.AMMO:     "res://assets/models/pickups/pickup_ammo.glb",
}

const KEYCARD_LVL1_MODEL := "res://assets/models/pickups/pickup_keycard_lvl1.glb"
const KEYCARD_LVL5_MODEL := "res://assets/models/pickups/pickup_keycard_lvl5.glb"

const WEAPON_PICKUP_SCALES := [
	0.95,  # 0: Mace
	1.55,  # 1: Revolver
	1.55,  # 2: Shotgun
	0.020, # 3: Crossbow (GLB authored in cm: ~47m raw width -> ~0.94m pickup)
	1.65,  # 4: Mortar / RPG-7
	1.15,  # 5: Machine Gun / SMG
	0.68,  # 6: Astral Staff
]

const COLORS := {
	Kind.IRON_KEY:   Color(1.0, 0.82, 0.25),
	Kind.HEALTH:     Color(1.0, 0.16, 0.20),
	Kind.ARMOR:      Color(0.30, 0.75, 1.0),
	Kind.AMMO:       Color(0.95, 0.68, 0.24),
	Kind.WEAPON:     Color(1.0, 0.86, 0.34),
	Kind.OVERCHARGE: Color(1.0, 0.26, 0.12),
	Kind.MEGA_SOUL:  Color(0.24, 1.0, 0.72),
	Kind.HASTE:      Color(0.28, 0.88, 1.0),
}

var kind: int = Kind.HEALTH
var weapon_id: int = -1
var collected: bool = false
var player: PlayerExplorer
var combat_audio: CombatAudio

var _base_y: float = 0.0
var _t: float = 0.0
var _visual: Node3D


func setup(p_kind: int, pos: Vector3, p_weapon_id: int = -1) -> void:
	kind = p_kind
	weapon_id = p_weapon_id
	global_position = pos + Vector3(0, 0.82 if kind == Kind.WEAPON else 0.65, 0)
	_base_y = global_position.y
	_t = randf() * TAU

	var model_path := ""
	var is_fac_key := (kind == Kind.IRON_KEY and DungeonBuilder.is_level_facility(MenuUI.floor_depth) and not MenuUI.crucible_mode)
	if kind == Kind.WEAPON and weapon_id >= 0 and weapon_id < WeaponViewmodel.WEAPON_PATHS.size():
		model_path = WeaponViewmodel.WEAPON_PATHS[weapon_id]
	elif is_fac_key:
		model_path = KEYCARD_LVL5_MODEL if MenuUI.floor_depth >= -1 else KEYCARD_LVL1_MODEL
	elif MODELS.has(kind):
		model_path = String(MODELS[kind])

	if not model_path.is_empty():
		var scene := load(model_path) as PackedScene
		if scene:
			_visual = scene.instantiate() as Node3D
			if is_fac_key:
				_visual.scale = Vector3.ONE * 0.25
				_visual.rotation.z = 0.14
			elif kind == Kind.IRON_KEY:
				_visual.scale = Vector3.ONE * 1.05
			elif kind == Kind.WEAPON:
				var w_scale: float = 1.0
				if weapon_id >= 0 and weapon_id < WEAPON_PICKUP_SCALES.size():
					w_scale = WEAPON_PICKUP_SCALES[weapon_id]
				_visual.scale = Vector3.ONE * w_scale
				_visual.rotation.z = 0.22
			add_child(_visual)
	elif kind in [Kind.OVERCHARGE, Kind.MEGA_SOUL, Kind.HASTE]:
		_visual = _build_powerup_visual(kind)
		add_child(_visual)

	var l := OmniLight3D.new()
	if kind == Kind.WEAPON and weapon_id == PlayerExplorer.WeaponId.ASTRAL_STAFF:
		l.light_color = Color(0.38, 0.86, 1.0)
		l.light_energy = 3.2
		l.omni_range = 7.2
	elif kind == Kind.WEAPON:
		l.light_color = Color(1.0, 0.82, 0.30)
		l.light_energy = 2.6
		l.omni_range = 6.0
	else:
		l.light_color = Color(0.24, 0.86, 1.0) if is_fac_key else COLORS[kind]
		var is_pwr := kind in [Kind.OVERCHARGE, Kind.MEGA_SOUL, Kind.HASTE]
		l.light_energy = 3.2 if is_pwr else (2.8 if kind == Kind.IRON_KEY else 1.5)
		l.omni_range = 6.8 if is_pwr else (6.2 if kind == Kind.IRON_KEY else 3.8)
	l.shadow_enabled = false
	add_child(l)


func try_collect(p: PlayerExplorer) -> bool:
	if collected or p == null or p.is_dead:
		return false
	var msg := ""
	match kind:
		Kind.IRON_KEY:
			p.grant_iron_key()
			if DungeonBuilder.is_level_facility(MenuUI.floor_depth):
				msg = "SECURITY KEYCARD ACQUIRED — UNLOCK THE EXCAVATION AIRLOCK!"
			else:
				msg = "IRON KEY ACQUIRED — UNLOCK THE IRON PORTCULLIS!"
			if combat_audio:
				combat_audio.play_2d("key_chime", 0.03, -1.0)
		Kind.HEALTH:
			if not p.add_health(22.0):
				return false
			msg = "+22 HEALTH"
			if combat_audio:
				combat_audio.play_2d("pickup_chime", 0.08, -3.0)
		Kind.ARMOR:
			if not p.add_armor(22.0):
				return false
			msg = "+22 ARMOR"
			if combat_audio:
				combat_audio.play_2d("pickup_chime", 0.08, -3.0)
		Kind.AMMO:
			p.add_ammo(8, 18, 4, 14, 45, 2)
			msg = "+AMMO CACHE (ALL WEAPONS)"
			if combat_audio:
				combat_audio.play_2d("pickup_chime", 0.08, -3.0)
		Kind.WEAPON:
			var res: Dictionary = p.unlock_weapon(weapon_id)
			var wname: String = PlayerExplorer.WEAPON_NAMES[weapon_id].to_upper()
			if bool(res.get("dual_unlocked", false)):
				var dlabel := "DUAL REVOLVERS" if weapon_id == PlayerExplorer.WeaponId.REVOLVER else "DUAL SMGs"
				msg = "%s UNLOCKED! — AKIMBO TWIN FIRE!" % dlabel
			elif bool(res.newly_unlocked):
				msg = "FOUND: %s [%d]!" % [wname, weapon_id + 1]
			else:
				msg = "+%d AMMO — %s" % [int(res.bonus_ammo), wname]
			if combat_audio:
				combat_audio.play_2d("weapon_unlock", 0.03, -0.5)
		Kind.OVERCHARGE:
			p.apply_overcharge(22.0)
			msg = "CRUCIBLE OVERCHARGE! — 2× DAMAGE FOR 22s!"
			if combat_audio:
				combat_audio.play_2d("weapon_unlock", 0.02, 1.0)
		Kind.MEGA_SOUL:
			p.apply_mega_soul()
			msg = "MEGA-SOUL ORB! — 150 HP + 100 ARMOR!"
			if combat_audio:
				combat_audio.play_2d("key_chime", 0.05, 0.5)
		Kind.HASTE:
			p.apply_haste(20.0)
			msg = "FOUNDRY HASTE! — +35% SPEED & FIRE RATE FOR 20s!"
			if combat_audio:
				combat_audio.play_2d("weapon_unlock", 0.06, 0.5)

	collected = true
	emit_signal("picked_up", self, msg)
	queue_free()
	return true


func _process(delta: float) -> void:
	if collected:
		return
	_t += delta
	if _visual:
		_visual.rotation.y += delta * 1.8
		_visual.position.y = sin(_t * 2.6) * 0.12

	if player and not player.is_dead:
		var d := player.global_position.distance_to(Vector3(global_position.x, player.global_position.y, global_position.z))
		if d < 1.65:
			try_collect(player)


func _build_powerup_visual(p_kind: int) -> Node3D:
	var root := Node3D.new()
	var col: Color = COLORS.get(p_kind, Color(1.0, 0.5, 0.2))
	var core_mat := StandardMaterial3D.new()
	core_mat.albedo_color = col
	core_mat.emission_enabled = true
	core_mat.emission = col
	core_mat.emission_energy_multiplier = 3.4
	core_mat.metallic = 0.65
	core_mat.roughness = 0.18

	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.95, 0.82, 0.45)
	ring_mat.emission_enabled = true
	ring_mat.emission = col.lerp(Color(1.0, 0.90, 0.55), 0.55)
	ring_mat.emission_energy_multiplier = 2.0
	ring_mat.metallic = 0.85
	ring_mat.roughness = 0.25

	var core := MeshInstance3D.new()
	if p_kind == Kind.MEGA_SOUL:
		var sp := SphereMesh.new()
		sp.radius = 0.28
		sp.height = 0.56
		core.mesh = sp
	elif p_kind == Kind.HASTE:
		var pr := PrismMesh.new()
		pr.size = Vector3(0.46, 0.66, 0.46)
		core.mesh = pr
	else:
		# OVERCHARGE: faceted octahedral-like diamond box rotated 45 deg
		var bx := BoxMesh.new()
		bx.size = Vector3(0.38, 0.38, 0.38)
		core.mesh = bx
		core.rotation_degrees = Vector3(45.0, 0.0, 45.0)
	core.material_override = core_mat
	root.add_child(core)

	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.38
	tor.outer_radius = 0.45
	ring.mesh = tor
	ring.material_override = ring_mat
	ring.rotation_degrees = Vector3(68.0, 0.0, 22.0)
	root.add_child(ring)

	var ring2 := MeshInstance3D.new()
	ring2.mesh = tor
	ring2.material_override = ring_mat
	ring2.rotation_degrees = Vector3(-62.0, 45.0, -18.0)
	root.add_child(ring2)
	return root
