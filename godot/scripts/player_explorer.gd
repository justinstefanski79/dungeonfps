class_name PlayerExplorer
extends CharacterBody3D

signal interact_requested(player_pos: Vector3)
signal weapon_fired(weapon_idx: int, origin: Vector3, forward: Vector3)
signal stats_changed()
signal player_damaged(amount: float, source_dir: Vector3)
signal player_died()

enum WeaponId {
	MACE = 0,
	REVOLVER = 1,
	SHOTGUN = 2,
	CROSSBOW = 3,
	MORTAR = 4,
	MACHINEGUN = 5,
	ASTRAL_STAFF = 6,
}

const WEAPON_COUNT := 7

const WEAPON_NAMES := [
	"Runed Flanged Mace",
	"Brimstone Revolver",
	"Twin-Barrel Shotgun",
	"Hellfire Crossbow",
	"Arcane Mortar",
	"Clockwork Machine Gun",
	"Staff of the Astral Rift",
]
const WEAPON_SHORT_NAMES := [
	"Mace",
	"Revolver",
	"Shotgun",
	"Crossbow",
	"Mortar",
	"MG",
	"Astral",
]
const WEAPON_COOLDOWNS := [0.44, 0.34, 0.78, 0.42, 1.15, 0.095, 1.55]
const WEAPON_RECOIL := [0.024, 0.036, 0.075, 0.022, 0.088, 0.015, 0.095]
const WEAPON_MAG_SIZE := [0, 6, 2, 8, 3, 40, 2]
const WEAPON_RELOAD_TIME := [0.0, 1.05, 1.45, 1.65, 2.35, 2.60, 3.10]
const WEAPON_MAX_RESERVE := [0, 60, 48, 80, 24, 200, 12]
const WEAPON_UNLOCK_RESERVE := [0, 30, 14, 24, 9, 80, 4]

const WALK_SPEED := 6.0
const SPRINT_SPEED := 9.2
const DASH_SPEED := 18.5
const JUMP_VEL := 6.6
const JUMP_VEL_LAVA := 9.2
const GRAVITY := 18.0
const MOUSE_SENS := 0.0022

var camera: Camera3D
var lantern: OmniLight3D
var viewmodel: WeaponViewmodel
var audio: AmbientAudio
var combat_audio: CombatAudio
var dungeon: DungeonBuilder

var health: float = 100.0
var max_health: float = 100.0
var armor: float = 50.0
var max_armor: float = 100.0
var ammo: Dictionary = {
	WeaponId.REVOLVER: 30,
	WeaponId.SHOTGUN: 0,
	WeaponId.CROSSBOW: 0,
	WeaponId.MORTAR: 0,
	WeaponId.MACHINEGUN: 0,
	WeaponId.ASTRAL_STAFF: 0,
}
var mag_ammo: Dictionary = {
	WeaponId.REVOLVER: 6,
	WeaponId.SHOTGUN: 2,
	WeaponId.CROSSBOW: 8,
	WeaponId.MORTAR: 3,
	WeaponId.MACHINEGUN: 40,
	WeaponId.ASTRAL_STAFF: 2,
}
var unlocked_weapons: Dictionary = {}
var active_weapon: int = WeaponId.REVOLVER
var has_iron_key: bool = false
var god_mode: bool = false
var is_dead: bool = false
var victory: bool = false

var _pitch: float = 0.0
var _bob_phase: float = 0.0
var _step_accum: float = 0.0
var _lantern_on: bool = false

var _fire_cd: float = 0.0
var _is_reloading: bool = false
var _reload_timer: float = 0.0
var _reload_duration: float = 0.0
var _bg_reload_timers: Dictionary = {}
var _dash_timer: float = 0.0
var _dash_cd: float = 0.0
var _dash_iframes: float = 0.0
var _dash_dir: Vector3 = Vector3.ZERO
var _shake: float = 0.0
var _lava_tick: float = 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.35

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.82
	col.shape = cap
	col.position = Vector3(0.0, 0.91, 0.0)
	add_child(col)

	camera = Camera3D.new()
	camera.position = Vector3(0.0, 1.62, 0.0)
	camera.fov = 74.0
	camera.near = 0.03
	camera.far = 120.0
	add_child(camera)

	unlocked_weapons = MenuUI.unlocked_weapons.duplicate()
	unlocked_weapons[WeaponId.MACE] = true
	if MenuUI.floor_depth >= -2:
		unlocked_weapons[WeaponId.REVOLVER] = true
	if not bool(unlocked_weapons.get(active_weapon, false)):
		active_weapon = WeaponId.MACE
	for wid in range(1, WEAPON_COUNT):
		if bool(unlocked_weapons.get(wid, false)) and int(ammo.get(wid, 0)) <= 0:
			ammo[wid] = WEAPON_UNLOCK_RESERVE[wid]
		mag_ammo[wid] = WEAPON_MAG_SIZE[wid]

	viewmodel = WeaponViewmodel.new()
	camera.add_child(viewmodel)
	viewmodel.set_active_weapon(active_weapon)

	lantern = OmniLight3D.new()
	lantern.light_color = Color(1.0, 0.72, 0.38)
	lantern.light_energy = 2.6
	lantern.omni_range = 13.0
	lantern.omni_attenuation = 1.4
	lantern.light_volumetric_fog_energy = 1.2
	lantern.shadow_enabled = true
	lantern.position = Vector3(0.24, -0.18, -0.35)
	lantern.visible = _lantern_on
	camera.add_child(lantern)

	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func is_weapon_unlocked(idx: int) -> bool:
	return bool(unlocked_weapons.get(idx, false))


func unlock_weapon(idx: int) -> Dictionary:
	idx = clampi(idx, 0, WEAPON_COUNT - 1)
	var newly := not is_weapon_unlocked(idx)
	unlocked_weapons[idx] = true
	MenuUI.unlocked_weapons[idx] = true
	var grant: int = WEAPON_UNLOCK_RESERVE[idx]
	if idx != WeaponId.MACE:
		if newly:
			mag_ammo[idx] = WEAPON_MAG_SIZE[idx]
			ammo[idx] = mini(WEAPON_MAX_RESERVE[idx], int(ammo.get(idx, 0)) + grant)
		else:
			ammo[idx] = mini(WEAPON_MAX_RESERVE[idx], int(ammo.get(idx, 0)) + grant)
	if newly:
		select_weapon(idx)
	emit_signal("stats_changed")
	return {"newly_unlocked": newly, "bonus_ammo": grant}


func select_weapon(idx: int) -> void:
	idx = clampi(idx, 0, WEAPON_COUNT - 1)
	if idx == active_weapon or not is_weapon_unlocked(idx):
		return
	var prev_wid := active_weapon
	if _is_reloading:
		# Hand off active reload to background holstered reload timer
		_bg_reload_timers[prev_wid] = maxf(0.15, _reload_timer)
		_cancel_reload()
	elif prev_wid != WeaponId.MACE:
		# Start background auto-reload if holstering a partially spent weapon with reserve
		var cap: int = WEAPON_MAG_SIZE[prev_wid]
		var cur_m: int = int(mag_ammo.get(prev_wid, 0))
		if cur_m < cap and (int(ammo.get(prev_wid, 0)) > 0 or god_mode):
			if not _bg_reload_timers.has(prev_wid):
				_bg_reload_timers[prev_wid] = WEAPON_RELOAD_TIME[prev_wid] * 0.92
	active_weapon = idx
	# Resume any in-progress background reload on the newly equipped weapon if mag is completely empty
	if _bg_reload_timers.has(active_weapon):
		var rem: float = float(_bg_reload_timers[active_weapon])
		_bg_reload_timers.erase(active_weapon)
		if int(mag_ammo.get(active_weapon, 0)) <= 0 and (int(ammo.get(active_weapon, 0)) > 0 or god_mode):
			_is_reloading = true
			_reload_duration = WEAPON_RELOAD_TIME[active_weapon]
			_reload_timer = minf(rem, _reload_duration)
			if viewmodel:
				viewmodel.trigger_reload_anim(_reload_timer)
	if viewmodel:
		viewmodel.set_active_weapon(active_weapon)
	emit_signal("stats_changed")


func _cycle_weapon(step: int) -> void:
	var cur := active_weapon
	for _i in WEAPON_COUNT:
		cur = (cur + step + WEAPON_COUNT) % WEAPON_COUNT
		if is_weapon_unlocked(cur):
			select_weapon(cur)
			return


func get_active_ammo() -> int:
	if active_weapon == WeaponId.MACE:
		return -1
	return int(ammo.get(active_weapon, 0))


func get_active_mag() -> int:
	if active_weapon == WeaponId.MACE:
		return -1
	return int(mag_ammo.get(active_weapon, 0))


func get_active_mag_size() -> int:
	return WEAPON_MAG_SIZE[active_weapon]


func is_reloading() -> bool:
	return _is_reloading


func get_reload_progress() -> float:
	if not _is_reloading or _reload_duration <= 0.0:
		return 0.0
	return clampf(1.0 - (_reload_timer / _reload_duration), 0.0, 1.0)


func start_reload() -> bool:
	if is_dead or victory or _is_reloading or active_weapon == WeaponId.MACE:
		return false
	var cap: int = WEAPON_MAG_SIZE[active_weapon]
	var cur_mag: int = int(mag_ammo.get(active_weapon, 0))
	var res: int = int(ammo.get(active_weapon, 0))
	if cur_mag >= cap:
		return false
	if res <= 0 and not god_mode:
		return false
	_is_reloading = true
	_reload_duration = WEAPON_RELOAD_TIME[active_weapon]
	_reload_timer = _reload_duration
	if viewmodel:
		viewmodel.trigger_reload_anim(_reload_duration)
	if combat_audio:
		combat_audio.play_2d("reload_start", 0.06, -2.5)
	emit_signal("stats_changed")
	return true


func _cancel_reload() -> void:
	_is_reloading = false
	_reload_timer = 0.0
	_reload_duration = 0.0
	if viewmodel:
		viewmodel.cancel_reload_anim()


func _finish_reload_for(wid: int, play_sound: bool = true) -> void:
	var cap: int = WEAPON_MAG_SIZE[wid]
	if cap <= 0:
		return
	var cur_mag: int = int(mag_ammo.get(wid, 0))
	var need: int = cap - cur_mag
	if god_mode:
		mag_ammo[wid] = cap
	else:
		var res: int = int(ammo.get(wid, 0))
		var take: int = mini(need, res)
		mag_ammo[wid] = cur_mag + take
		ammo[wid] = res - take
	if play_sound and combat_audio:
		combat_audio.play_2d("reload_done", 0.05, -2.0)
	emit_signal("stats_changed")


func _finish_reload() -> void:
	_is_reloading = false
	_reload_timer = 0.0
	_reload_duration = 0.0
	_finish_reload_for(active_weapon, true)


func tick_bg_reloads(delta: float) -> void:
	if _bg_reload_timers.is_empty():
		return
	var done_wids: Array = []
	for wid in _bg_reload_timers.keys():
		var t: float = float(_bg_reload_timers[wid]) - delta
		if t <= 0.0:
			done_wids.append(wid)
		else:
			_bg_reload_timers[wid] = t
	for wid in done_wids:
		_bg_reload_timers.erase(wid)
		_finish_reload_for(int(wid), false)
		if combat_audio:
			combat_audio.play_2d("reload_done", 0.04, -7.0)


func add_health(amount: float) -> bool:
	if health >= max_health:
		return false
	health = minf(max_health, health + amount)
	emit_signal("stats_changed")
	return true


func add_armor(amount: float) -> bool:
	if armor >= max_armor:
		return false
	armor = minf(max_armor, armor + amount)
	emit_signal("stats_changed")
	return true


func add_ammo(shells: int, bolts: int, mortar: int, rev: int = 12, mg: int = 40, astral: int = 2) -> void:
	ammo[WeaponId.REVOLVER] = mini(WEAPON_MAX_RESERVE[WeaponId.REVOLVER], int(ammo[WeaponId.REVOLVER]) + rev)
	ammo[WeaponId.SHOTGUN] = mini(WEAPON_MAX_RESERVE[WeaponId.SHOTGUN], int(ammo[WeaponId.SHOTGUN]) + shells)
	ammo[WeaponId.CROSSBOW] = mini(WEAPON_MAX_RESERVE[WeaponId.CROSSBOW], int(ammo[WeaponId.CROSSBOW]) + bolts)
	ammo[WeaponId.MORTAR] = mini(WEAPON_MAX_RESERVE[WeaponId.MORTAR], int(ammo[WeaponId.MORTAR]) + mortar)
	ammo[WeaponId.MACHINEGUN] = mini(WEAPON_MAX_RESERVE[WeaponId.MACHINEGUN], int(ammo[WeaponId.MACHINEGUN]) + mg)
	ammo[WeaponId.ASTRAL_STAFF] = mini(WEAPON_MAX_RESERVE[WeaponId.ASTRAL_STAFF], int(ammo[WeaponId.ASTRAL_STAFF]) + astral)
	emit_signal("stats_changed")


func grant_iron_key() -> void:
	has_iron_key = true
	emit_signal("stats_changed")


func add_screen_shake(amount: float) -> void:
	_shake = minf(1.0, _shake + amount)


func toggle_god_mode() -> bool:
	god_mode = not god_mode
	if god_mode:
		health = max_health
		armor = max_armor
		for wid in WEAPON_COUNT:
			unlocked_weapons[wid] = true
			if wid != WeaponId.MACE:
				mag_ammo[wid] = WEAPON_MAG_SIZE[wid]
				ammo[wid] = WEAPON_MAX_RESERVE[wid]
	emit_signal("stats_changed")
	return god_mode


func trigger_dash(dir: Vector3) -> bool:
	if is_dead or victory or _dash_cd > 0.0:
		return false
	_dash_dir = dir.normalized() if dir.length_squared() > 0.01 else (-transform.basis.z).normalized()
	_dash_timer = 0.20
	_dash_iframes = 0.18
	_dash_cd = 1.20
	if combat_audio:
		combat_audio.play_2d("player_dash", 0.12, -4.0)
	return true


func is_dash_invulnerable() -> bool:
	return _dash_iframes > 0.0


func launch_jump_pad(vel_y: float = 13.5) -> void:
	velocity.y = vel_y
	if combat_audio:
		combat_audio.play_2d("player_dash", 0.18, -1.5)


func take_damage(amount: float, knock_dir: Vector3 = Vector3.ZERO) -> void:
	if god_mode or is_dead or victory or amount <= 0.0 or _dash_iframes > 0.0:
		return
	var absorbed := minf(armor, amount * 0.58)
	armor = maxf(0.0, armor - absorbed)
	var hp_dmg := amount - absorbed
	health = maxf(0.0, health - hp_dmg)
	add_screen_shake(clampf(amount * 0.015, 0.12, 0.45))
	if knock_dir.length_squared() > 0.001:
		velocity += knock_dir.normalized() * 4.5
	if combat_audio:
		combat_audio.play_2d("player_hurt", 0.12, -2.0)
	emit_signal("player_damaged", amount, knock_dir)
	emit_signal("stats_changed")
	if health <= 0.0:
		is_dead = true
		if viewmodel:
			viewmodel.visible = false
		if DisplayServer.get_name() != "headless":
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		emit_signal("player_died")


func try_fire() -> bool:
	if is_dead or victory or _fire_cd > 0.0 or _is_reloading:
		return false
	if active_weapon != WeaponId.MACE and not god_mode:
		var cur_mag := int(mag_ammo.get(active_weapon, 0))
		if cur_mag <= 0:
			if int(ammo.get(active_weapon, 0)) > 0:
				start_reload()
				return false
			# Auto-fallback to Mace if completely dry
			select_weapon(WeaponId.MACE)
			return false
		mag_ammo[active_weapon] = cur_mag - 1

	_fire_cd = WEAPON_COOLDOWNS[active_weapon]
	var rec: float = WEAPON_RECOIL[active_weapon]
	_pitch = clampf(_pitch + rec, -1.46, 1.46)
	camera.rotation.x = _pitch
	add_screen_shake(rec * 2.8)
	if viewmodel:
		viewmodel.trigger_fire_anim(active_weapon)

	var origin := camera.global_position
	var forward := -camera.global_transform.basis.z.normalized()
	emit_signal("weapon_fired", active_weapon, origin, forward)
	emit_signal("stats_changed")

	# Auto-reload immediately if magazine just emptied and reserve remains
	if active_weapon != WeaponId.MACE and not god_mode:
		if int(mag_ammo.get(active_weapon, 0)) <= 0 and int(ammo.get(active_weapon, 0)) > 0:
			start_reload()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if is_dead or victory:
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MenuUI.mouse_sens)
		_pitch = clampf(_pitch - event.relative.y * MenuUI.mouse_sens, -1.46, 1.46)
		camera.rotation.x = _pitch
		if viewmodel:
			viewmodel.add_sway(event.relative)
	elif event is InputEventKey and event.pressed:
		if event.keycode == KEY_F:
			_lantern_on = not _lantern_on
			lantern.visible = _lantern_on
		elif event.keycode == KEY_E:
			emit_signal("interact_requested", global_position)
		elif event.keycode == KEY_R:
			start_reload()
		elif event.keycode == KEY_1:
			select_weapon(WeaponId.MACE)
		elif event.keycode == KEY_2:
			select_weapon(WeaponId.REVOLVER)
		elif event.keycode == KEY_3:
			select_weapon(WeaponId.SHOTGUN)
		elif event.keycode == KEY_4:
			select_weapon(WeaponId.CROSSBOW)
		elif event.keycode == KEY_5:
			select_weapon(WeaponId.MORTAR)
		elif event.keycode == KEY_6:
			select_weapon(WeaponId.MACHINEGUN)
		elif event.keycode == KEY_7:
			select_weapon(WeaponId.ASTRAL_STAFF)
	elif event is InputEventMouseButton and event.pressed:
		if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cycle_weapon(-1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cycle_weapon(1)


func _physics_process(delta: float) -> void:
	if is_dead or victory:
		return

	_fire_cd = maxf(0.0, _fire_cd - delta)
	_dash_cd = maxf(0.0, _dash_cd - delta)
	_dash_iframes = maxf(0.0, _dash_iframes - delta)
	tick_bg_reloads(delta)

	if _is_reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()

	if Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED and Input.is_action_pressed("fire"):
		try_fire()

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif Input.is_action_just_pressed("jump"):
		if dungeon and dungeon.is_lava_at(global_position):
			velocity.y = JUMP_VEL_LAVA
			if combat_audio:
				combat_audio.play_2d("lava_sizzle", 0.12, -5.0)
		else:
			velocity.y = JUMP_VEL

	var input_dir := Vector2.ZERO
	if Input.is_action_pressed("move_forward"):
		input_dir.y -= 1.0
	if Input.is_action_pressed("move_back"):
		input_dir.y += 1.0
	if Input.is_action_pressed("move_left"):
		input_dir.x -= 1.0
	if Input.is_action_pressed("move_right"):
		input_dir.x += 1.0

	var wish := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()

	# Dash impulse (Q or Right-Click) with 0.18s invincibility frames
	if Input.is_action_just_pressed("dash") and _dash_cd <= 0.0:
		trigger_dash(wish)

	if _dash_timer > 0.0:
		_dash_timer = maxf(0.0, _dash_timer - delta)
		velocity.x = _dash_dir.x * DASH_SPEED
		velocity.z = _dash_dir.z * DASH_SPEED
		camera.fov = lerpf(camera.fov, MenuUI.fov_deg + 8.0, delta * 14.0)
	else:
		var spd := SPRINT_SPEED if Input.is_action_pressed("sprint") else WALK_SPEED
		if dungeon and dungeon.has_method("is_water_at") and dungeon.is_water_at(global_position):
			spd *= 0.82
		var accel := 14.0 if is_on_floor() else 4.5
		velocity.x = lerpf(velocity.x, wish.x * spd, clampf(accel * delta, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, wish.z * spd, clampf(accel * delta, 0.0, 1.0))
		camera.fov = lerpf(camera.fov, MenuUI.fov_deg, delta * 8.0)

	move_and_slide()

	# Lava hazard check
	if dungeon and dungeon.is_lava_at(global_position):
		_lava_tick -= delta
		if _lava_tick <= 0.0:
			_lava_tick = 0.45
			if combat_audio:
				combat_audio.play_2d("lava_sizzle", 0.15, -3.0)
			take_damage(12.0)
	else:
		_lava_tick = 0.0

	# Organic headbob, footsteps & camera trauma shake
	var h_spd := Vector2(velocity.x, velocity.z).length()
	var target_cam_y := 1.62
	if is_on_floor() and h_spd > 0.45:
		_bob_phase += delta * (4.6 + h_spd * 0.55)
		target_cam_y = 1.62 + sin(_bob_phase * 2.0) * 0.042
		_step_accum += h_spd * delta
		if _step_accum >= 2.25:
			_step_accum = 0.0
			if audio:
				audio.play_footstep()

	_shake = maxf(0.0, _shake - delta * 2.4)
	var sh := _shake * _shake * 0.06
	camera.position.x = randf_range(-sh, sh)
	camera.position.y = lerpf(camera.position.y, target_cam_y, delta * 12.0) + randf_range(-sh, sh)

	if viewmodel:
		viewmodel.update_viewmodel(delta, h_spd, is_on_floor())
