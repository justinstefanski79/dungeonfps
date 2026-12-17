class_name PickupItem
extends Node3D

signal picked_up(item: PickupItem, message: String)

enum Kind { IRON_KEY, HEALTH, ARMOR, AMMO, WEAPON }

const MODELS := {
	Kind.IRON_KEY: "res://assets/models/pickups/pickup_iron_key.glb",
	Kind.HEALTH:   "res://assets/models/pickups/pickup_health.glb",
	Kind.ARMOR:    "res://assets/models/pickups/pickup_armor.glb",
	Kind.AMMO:     "res://assets/models/pickups/pickup_ammo.glb",
}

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
	Kind.IRON_KEY: Color(1.0, 0.82, 0.25),
	Kind.HEALTH:   Color(1.0, 0.16, 0.20),
	Kind.ARMOR:    Color(0.30, 0.75, 1.0),
	Kind.AMMO:     Color(0.95, 0.68, 0.24),
	Kind.WEAPON:   Color(1.0, 0.86, 0.34),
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
	if kind == Kind.WEAPON and weapon_id >= 0 and weapon_id < WeaponViewmodel.WEAPON_PATHS.size():
		model_path = WeaponViewmodel.WEAPON_PATHS[weapon_id]
	elif MODELS.has(kind):
		model_path = String(MODELS[kind])

	if not model_path.is_empty():
		var scene := load(model_path) as PackedScene
		if scene:
			_visual = scene.instantiate() as Node3D
			if kind == Kind.IRON_KEY:
				_visual.scale = Vector3.ONE * 1.45
			elif kind == Kind.WEAPON:
				var w_scale: float = 1.0
				if weapon_id >= 0 and weapon_id < WEAPON_PICKUP_SCALES.size():
					w_scale = WEAPON_PICKUP_SCALES[weapon_id]
				_visual.scale = Vector3.ONE * w_scale
				_visual.rotation.z = 0.22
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
		l.light_color = COLORS[kind]
		l.light_energy = 2.6 if kind == Kind.IRON_KEY else 1.5
		l.omni_range = 6.0 if kind == Kind.IRON_KEY else 3.8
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
			if bool(res.newly_unlocked):
				msg = "FOUND: %s [%d]!" % [wname, weapon_id + 1]
			else:
				msg = "+%d AMMO — %s" % [int(res.bonus_ammo), wname]
			if combat_audio:
				combat_audio.play_2d("weapon_unlock", 0.03, -0.5)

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
