class_name PlayerExplorer
extends CharacterBody3D

signal interact_requested(player_pos: Vector3)
signal weapon_fired(weapon_idx: int, origin: Vector3, forward: Vector3)
signal weapon_alt_fired(weapon_idx: int, origin: Vector3, forward: Vector3)
signal stats_changed()
signal player_damaged(amount: float, source_dir: Vector3)
signal player_died()
signal parry_landed()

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
	"BFG",
	"MAT-49 SMG",
	"Magma Staff",
]
const WEAPON_SHORT_NAMES := [
	"Mace",
	"Revolver",
	"Shotgun",
	"Crossbow",
	"BFG",
	"SMG",
	"Magma",
]
const WEAPON_ALT_NAMES := [
	"Iron Parry",
	"Precision Aim (Hold)",
	"Both Barrels",
	"Marksman Zoom (Hold)",
	"Optical Zoom (Hold)",
	"Braced Aim (Hold)",
	"Singularity",
]
const WEAPON_HAS_ADS := [false, true, false, true, true, true, false]
const WEAPON_ADS_FOV_MULT := [1.0, 0.70, 1.0, 0.56, 0.62, 0.76, 1.0]
const WEAPON_ADS_SENS_MULT := [1.0, 0.68, 1.0, 0.52, 0.60, 0.74, 1.0]
const WEAPON_FULL_AUTO := [true, false, false, false, false, true, false]
const WEAPON_COOLDOWNS := [0.50, 0.32, 0.76, 0.42, 1.15, 0.095, 1.55]
const WEAPON_RECOIL := [0.022, 0.038, 0.082, 0.024, 0.092, 0.016, 0.098]
const WEAPON_MAG_SIZE := [0, 6, 2, 8, 1, 40, 2]
const WEAPON_RELOAD_TIME := [0.0, 1.05, 1.45, 1.65, 1.95, 2.60, 3.10]
const WEAPON_MAX_RESERVE := [0, 60, 48, 80, 24, 200, 12]
const WEAPON_UNLOCK_RESERVE := [0, 30, 14, 24, 9, 80, 4]

const WALK_SPEED := 6.2
const SPRINT_SPEED := 9.4
const CROUCH_SPEED := 3.8
const SLIDE_SPEED := 14.2
const DASH_SPEED := 19.0
const JUMP_VEL := 6.8
const JUMP_VEL_LAVA := 9.4
const GRAVITY := 18.5
const MOUSE_SENS := 0.0022

const STAND_HEIGHT := 1.82
const CROUCH_HEIGHT := 1.08
const STAND_EYE_Y := 1.62
const CROUCH_EYE_Y := 0.96

const MAX_DASH_CHARGES := 2
const DASH_RECHARGE_TIME := 1.65

var camera: Camera3D
var lantern: OmniLight3D
var viewmodel: WeaponViewmodel
var audio: AmbientAudio
var combat_audio: CombatAudio
var dungeon: DungeonBuilder

var _col_shape: CollisionShape3D
var _capsule: CapsuleShape3D

var health: float = 100.0
var max_health: float = 100.0
var armor: float = 25.0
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
	WeaponId.MORTAR: 1,
	WeaponId.MACHINEGUN: 40,
	WeaponId.ASTRAL_STAFF: 2,
}
var unlocked_weapons: Dictionary = {}
var dual_wield: Dictionary = {}
var katana_mode: bool = false
var active_weapon: int = WeaponId.REVOLVER
var has_iron_key: bool = false
var god_mode: bool = false
var is_dead: bool = false
var victory: bool = false
var overcharge_timer: float = 0.0
var haste_timer: float = 0.0

var _pitch: float = 0.0
var _recoil_pitch: float = 0.0
var _recoil_yaw: float = 0.0
var _cam_roll: float = 0.0
var _land_dip: float = 0.0
var _bob_phase: float = 0.0
var _step_accum: float = 0.0
var _lantern_on: bool = false
var _shake_t: float = 0.0
var _bloom: float = 0.0

var _was_on_floor: bool = true
var _last_air_vy: float = 0.0
var _coyote_timer: float = 0.0
var _jump_buffer: float = 0.0
var _is_crouching: bool = false
var _sprint_toggled: bool = false
var _crouch_toggled: bool = false
var _gp_rt_was_down: bool = false
var _gp_lt_was_down: bool = false
var _slide_timer: float = 0.0
var _slide_cd: float = 0.0
var _slide_dir: Vector3 = Vector3.ZERO
var _cur_eye_y: float = STAND_EYE_Y

var _fire_cd: float = 0.0
var _fire_buffer: float = 0.0
var _dry_fire_cd: float = 0.0
var _alt_cd: float = 0.0
var _parry_timer: float = 0.0
var _parry_cd: float = 0.0
var _ads_active: bool = false
var _ads_blend: float = 0.0
var _mace_combo: int = 0
var _mace_combo_reset: float = 0.0
var _dual_rev_next_left: bool = true
var _mantle_cd: float = 0.0
var momentum: float = 0.0
var _momentum_decay_hold: float = 0.0
var _last_kill_weapon: int = -1

var _is_reloading: bool = false
var _reload_timer: float = 0.0
var _reload_duration: float = 0.0
var _bg_reload_timers: Dictionary = {}

var _dash_charges: int = MAX_DASH_CHARGES
var _dash_recharge: float = 0.0
var _dash_timer: float = 0.0
var _dash_cd: float = 0.0
var _dash_iframes: float = 0.0
var _dash_dir: Vector3 = Vector3.ZERO
var _shake: float = 0.0
var _lava_tick: float = 0.0
var _last_safe_pos: Vector3 = Vector3.ZERO
var _has_safe_pos: bool = false


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.35
	safe_margin = 0.04

	_col_shape = CollisionShape3D.new()
	_capsule = CapsuleShape3D.new()
	_capsule.radius = 0.42
	_capsule.height = STAND_HEIGHT
	_col_shape.shape = _capsule
	_col_shape.position = Vector3(0.0, STAND_HEIGHT * 0.5, 0.0)
	add_child(_col_shape)

	camera = Camera3D.new()
	camera.position = Vector3(0.0, STAND_EYE_Y, 0.0)
	camera.fov = clampf(MenuUI.fov_deg, 60.0, 120.0)
	camera.near = 0.015
	camera.far = 120.0
	add_child(camera)

	unlocked_weapons = MenuUI.unlocked_weapons.duplicate()
	unlocked_weapons[WeaponId.MACE] = true
	if MenuUI.floor_depth >= -2 and not (MenuUI.crucible_mode and MenuUI.crucible_mutator == 1):
		unlocked_weapons[WeaponId.REVOLVER] = true
	if not bool(unlocked_weapons.get(active_weapon, false)):
		active_weapon = WeaponId.MACE
	for wid in range(1, WEAPON_COUNT):
		if bool(unlocked_weapons.get(wid, false)) and int(ammo.get(wid, 0)) <= 0:
			ammo[wid] = WEAPON_UNLOCK_RESERVE[wid]
		mag_ammo[wid] = WEAPON_MAG_SIZE[wid]

	# Carry over HP, armor, and ammo seamlessly between campaign levels
	if MenuUI.carry_valid:
		health = clampf(MenuUI.carry_health, 50.0, max_health)
		armor = clampf(MenuUI.carry_armor, 0.0, max_armor)
		for wid in range(1, WEAPON_COUNT):
			if MenuUI.carry_ammo.has(wid):
				ammo[wid] = maxi(int(MenuUI.carry_ammo[wid]), int(ammo.get(wid, 0)) if bool(unlocked_weapons.get(wid, false)) and int(MenuUI.carry_ammo[wid]) <= 0 else 0)
			if MenuUI.carry_mag_ammo.has(wid):
				mag_ammo[wid] = clampi(int(MenuUI.carry_mag_ammo[wid]), 0, WEAPON_MAG_SIZE[wid])
		if is_weapon_unlocked(MenuUI.carry_active_weapon):
			active_weapon = MenuUI.carry_active_weapon
		MenuUI.clear_carry_state()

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


func is_dual_wielding(idx: int = -1) -> bool:
	var target := active_weapon if idx < 0 else idx
	return bool(dual_wield.get(target, false))


func get_mag_capacity(wid: int) -> int:
	var base_cap: int = WEAPON_MAG_SIZE[clampi(wid, 0, WEAPON_MAG_SIZE.size() - 1)]
	return base_cap * 2 if is_dual_wielding(wid) else base_cap


func unlock_weapon(idx: int) -> Dictionary:
	idx = clampi(idx, 0, WEAPON_COUNT - 1)
	var newly := not is_weapon_unlocked(idx)
	var dual_unlocked := false
	unlocked_weapons[idx] = true
	MenuUI.unlocked_weapons[idx] = true
	var grant: int = WEAPON_UNLOCK_RESERVE[idx]
	if not newly and (idx == WeaponId.REVOLVER or idx == WeaponId.MACHINEGUN) and not is_dual_wielding(idx):
		dual_wield[idx] = true
		dual_unlocked = true
		mag_ammo[idx] = get_mag_capacity(idx)
		ammo[idx] = mini(WEAPON_MAX_RESERVE[idx], int(ammo.get(idx, 0)) + grant)
		if active_weapon == idx and viewmodel:
			viewmodel.set_dual_wield(true)
			_ads_active = false
	elif idx != WeaponId.MACE:
		if newly:
			mag_ammo[idx] = get_mag_capacity(idx)
			ammo[idx] = mini(WEAPON_MAX_RESERVE[idx], int(ammo.get(idx, 0)) + grant)
		else:
			ammo[idx] = mini(WEAPON_MAX_RESERVE[idx], int(ammo.get(idx, 0)) + grant)
	if newly:
		select_weapon(idx)
	emit_signal("stats_changed")
	return {"newly_unlocked": newly, "dual_unlocked": dual_unlocked, "bonus_ammo": grant}


func select_weapon(idx: int) -> void:
	idx = clampi(idx, 0, WEAPON_COUNT - 1)
	if idx == active_weapon or not is_weapon_unlocked(idx):
		return
	var prev_wid := active_weapon
	_ads_active = false
	_ads_blend = 0.0
	_parry_timer = 0.0
	if _is_reloading:
		_bg_reload_timers[prev_wid] = maxf(0.15, _reload_timer)
		_cancel_reload()
	elif prev_wid != WeaponId.MACE:
		var cap: int = get_mag_capacity(prev_wid)
		var cur_m: int = int(mag_ammo.get(prev_wid, 0))
		if cur_m < cap and (int(ammo.get(prev_wid, 0)) > 0 or god_mode):
			if not _bg_reload_timers.has(prev_wid):
				_bg_reload_timers[prev_wid] = WEAPON_RELOAD_TIME[prev_wid] * 0.92
	active_weapon = idx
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
		viewmodel.set_dual_wield(is_dual_wielding(active_weapon))
		viewmodel.set_katana_mode(katana_mode)
		if active_weapon == WeaponId.MORTAR:
			viewmodel.set_bfg_loaded(god_mode or int(mag_ammo.get(WeaponId.MORTAR, 0)) > 0)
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
	return get_mag_capacity(active_weapon)


func get_alt_fire_name() -> String:
	if active_weapon == WeaponId.MACE:
		return "Switch to Mace" if katana_mode else "Switch to Katana"
	return WEAPON_ALT_NAMES[clampi(active_weapon, 0, WEAPON_ALT_NAMES.size() - 1)]


func is_reloading() -> bool:
	return _is_reloading


func get_reload_progress() -> float:
	if not _is_reloading or _reload_duration <= 0.0:
		return 0.0
	return clampf(1.0 - (_reload_timer / _reload_duration), 0.0, 1.0)


func is_parrying() -> bool:
	return _parry_timer > 0.0


func is_ads_active() -> bool:
	return _ads_active and WEAPON_HAS_ADS[active_weapon]


func get_ads_blend() -> float:
	return _ads_blend


func weapon_supports_ads() -> bool:
	return WEAPON_HAS_ADS[active_weapon]


func is_crouching() -> bool:
	return _is_crouching


func is_sliding() -> bool:
	return _slide_timer > 0.0


func get_dash_charges() -> int:
	return _dash_charges


func get_dash_recharge_frac() -> float:
	if _dash_charges >= MAX_DASH_CHARGES:
		return 1.0
	return clampf(1.0 - (_dash_recharge / DASH_RECHARGE_TIME), 0.0, 1.0)


func is_lantern_on() -> bool:
	return _lantern_on


func get_bloom_amount() -> float:
	return clampf(_bloom, 0.0, 1.0)


func get_momentum_tier() -> int:
	if momentum >= 90.0:
		return 4 # HELLFIRE
	if momentum >= 68.0:
		return 3 # CRUCIBLE
	if momentum >= 42.0:
		return 2 # EMBER
	if momentum >= 18.0:
		return 1 # ASH
	return 0


func get_momentum_name() -> String:
	const NAMES := ["", "ASH", "EMBER", "CRUCIBLE", "HELLFIRE"]
	return NAMES[get_momentum_tier()]


func get_reload_speed_mult() -> float:
	# High Momentum rewards aggressive play with up to +30% faster reloads!
	return 1.0 + float(get_momentum_tier()) * 0.075


func add_momentum(amount: float, weapon_id: int = -1) -> void:
	var bonus := 0.0
	if weapon_id >= 0 and _last_kill_weapon >= 0 and weapon_id != _last_kill_weapon:
		bonus = 8.0 # Style swap bonus!
	if weapon_id >= 0:
		_last_kill_weapon = weapon_id
	momentum = clampf(momentum + amount + bonus, 0.0, 100.0)
	_momentum_decay_hold = 5.2
	emit_signal("stats_changed")


func get_ammo_pitch_bonus() -> float:
	if active_weapon == WeaponId.MACE or god_mode:
		return 0.0
	var cap: int = get_mag_capacity(active_weapon)
	if cap <= 2:
		return 0.0
	var cur: int = int(mag_ammo.get(active_weapon, cap))
	var frac := float(cur) / float(cap)
	if frac <= 0.30:
		return lerpf(0.16, 0.03, frac / 0.30)
	return 0.0


func notify_parry_success() -> void:
	_parry_timer = 0.0
	_parry_cd = 0.25 # Quick chain-parry reward!
	add_armor(12.0)
	add_momentum(24.0)
	add_screen_shake(0.32)
	if combat_audio:
		combat_audio.play_2d("mace_hit", 0.05, 1.0)
		combat_audio.play_2d("key_chime", 0.04, -5.0)
	emit_signal("parry_landed")
	emit_signal("stats_changed")


func start_reload() -> bool:
	if is_dead or victory or _is_reloading or active_weapon == WeaponId.MACE:
		return false
	var cap: int = get_mag_capacity(active_weapon)
	var cur_mag: int = int(mag_ammo.get(active_weapon, 0))
	var res: int = int(ammo.get(active_weapon, 0))
	if cur_mag >= cap:
		return false
	if res <= 0 and not god_mode:
		return false
	_ads_active = false
	_is_reloading = true
	_reload_duration = WEAPON_RELOAD_TIME[active_weapon] / get_reload_speed_mult()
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
	var cap: int = get_mag_capacity(wid)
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
	if wid == WeaponId.MORTAR and viewmodel:
		viewmodel.set_bfg_loaded(god_mode or int(mag_ammo.get(WeaponId.MORTAR, 0)) > 0)
	if play_sound and combat_audio:
		var done_cue := "reload_done_pump" if wid in [WeaponId.SHOTGUN, WeaponId.MORTAR, WeaponId.MACHINEGUN] else "reload_done"
		combat_audio.play_2d(done_cue, 0.05, -2.0)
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
			var done_cue := "reload_done_pump" if int(wid) in [WeaponId.SHOTGUN, WeaponId.MORTAR, WeaponId.MACHINEGUN] else "reload_done"
			combat_audio.play_2d(done_cue, 0.04, -7.0)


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


func apply_overcharge(duration: float = 22.0) -> void:
	overcharge_timer = maxf(overcharge_timer, duration)
	add_screen_shake(0.24)
	emit_signal("stats_changed")


func apply_haste(duration: float = 20.0) -> void:
	haste_timer = maxf(haste_timer, duration)
	add_screen_shake(0.18)
	emit_signal("stats_changed")


func apply_mega_soul() -> void:
	health = maxf(health, 150.0)
	armor = maxf(armor, max_armor)
	add_screen_shake(0.22)
	emit_signal("stats_changed")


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
	_shake = minf(1.0, _shake + amount * MenuUI.shake_scale)


func toggle_god_mode() -> bool:
	god_mode = not god_mode
	if god_mode:
		health = max_health
		armor = max_armor
		_dash_charges = MAX_DASH_CHARGES
		for wid in WEAPON_COUNT:
			unlocked_weapons[wid] = true
			if wid != WeaponId.MACE:
				mag_ammo[wid] = WEAPON_MAG_SIZE[wid]
				ammo[wid] = WEAPON_MAX_RESERVE[wid]
	emit_signal("stats_changed")
	return god_mode


func trigger_dash(dir: Vector3) -> bool:
	if is_dead or victory or _dash_cd > 0.0 or _dash_charges <= 0:
		return false
	_dash_dir = dir.normalized() if dir.length_squared() > 0.01 else (-transform.basis.z).normalized()
	_dash_timer = 0.19
	_dash_iframes = 0.20
	_dash_cd = 0.28 # Brief lockout between consecutive charges
	if not god_mode:
		if _dash_charges == MAX_DASH_CHARGES:
			_dash_recharge = DASH_RECHARGE_TIME
		_dash_charges = maxi(0, _dash_charges - 1)
	_slide_timer = 0.0
	if combat_audio:
		combat_audio.play_2d("player_dash", 0.12, -3.5)
	return true


func is_dash_invulnerable() -> bool:
	return _dash_iframes > 0.0


func launch_jump_pad(vel_y: float = 13.5) -> void:
	velocity.y = vel_y
	_coyote_timer = 0.0
	if combat_audio:
		combat_audio.play_2d("player_dash", 0.18, -1.5)


func take_damage(amount: float, knock_dir: Vector3 = Vector3.ZERO) -> void:
	if god_mode or is_dead or victory or amount <= 0.0 or _dash_iframes > 0.0:
		return
	if MenuUI.crucible_mode and MenuUI.crucible_mutator == 2:
		amount *= 4.0 # Instagib Glass Cannon mutator!
	var absorbed := minf(armor, amount * 0.48)
	armor = maxf(0.0, armor - absorbed)
	var hp_dmg := amount - absorbed
	health = maxf(0.0, health - hp_dmg)
	add_screen_shake(clampf(amount * 0.016, 0.14, 0.48))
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


func _apply_recoil_kick(rec: float, yaw_spread: float = 0.35) -> void:
	# Spring-damper recoil: sharp visual kick that smoothly recovers partway back toward aim
	_recoil_pitch = minf(0.32, _recoil_pitch + rec)
	_recoil_yaw = clampf(_recoil_yaw + randf_range(-rec, rec) * yaw_spread, -0.14, 0.14)
	_bloom = minf(1.0, _bloom + clampf(rec * 4.2, 0.12, 0.55))
	add_screen_shake(rec * 2.5)


func try_fire() -> bool:
	if is_dead or victory or _fire_cd > 0.0 or _is_reloading:
		return false
	var is_dual := is_dual_wielding(active_weapon)
	var is_dual_rev := is_dual and active_weapon == WeaponId.REVOLVER
	var is_dual_both := is_dual and not is_dual_rev
	var shots_to_fire := 1
	if active_weapon != WeaponId.MACE and not god_mode:
		var cur_mag := int(mag_ammo.get(active_weapon, 0))
		if cur_mag <= 0:
			if int(ammo.get(active_weapon, 0)) > 0:
				start_reload()
				return false
			if _dry_fire_cd <= 0.0:
				_dry_fire_cd = 0.25
				if combat_audio:
					combat_audio.play_2d("reload_start", 0.12, -6.0)
			select_weapon(WeaponId.MACE)
			return false
		shots_to_fire = 2 if (is_dual_both and cur_mag >= 2) else 1
		mag_ammo[active_weapon] = cur_mag - shots_to_fire
	elif is_dual_both:
		shots_to_fire = 2

	var dual_rev_fire_left := false
	if is_dual_rev:
		dual_rev_fire_left = _dual_rev_next_left
		_dual_rev_next_left = not _dual_rev_next_left

	_fire_cd = WEAPON_COOLDOWNS[active_weapon]
	if is_dual_rev:
		_fire_cd *= 0.52
	if active_weapon == WeaponId.MACE and katana_mode:
		_fire_cd *= 0.88
	if haste_timer > 0.0:
		_fire_cd *= 0.72
	var rec: float = WEAPON_RECOIL[active_weapon] * (1.28 if shots_to_fire == 2 else (0.86 if is_dual_rev else 1.0))
	if _is_crouching:
		rec *= 0.72
	if _ads_blend > 0.35:
		rec *= (0.55 if active_weapon == WeaponId.MACHINEGUN else 0.65)
	_apply_recoil_kick(rec)

	if active_weapon == WeaponId.MACE:
		_mace_combo = (_mace_combo + 1) % 3
		_mace_combo_reset = 0.95
		if viewmodel:
			viewmodel.trigger_fire_anim(active_weapon, _mace_combo)
	else:
		if viewmodel:
			var fire_side := 2 if shots_to_fire == 2 else (1 if (is_dual_rev and dual_rev_fire_left) else 0)
			viewmodel.trigger_fire_anim(active_weapon, 0, shots_to_fire == 2, fire_side)

	var origin := camera.global_position
	var forward := -camera.global_transform.basis.z.normalized()
	if active_weapon == WeaponId.MORTAR and viewmodel:
		viewmodel.set_bfg_loaded(god_mode or int(mag_ammo.get(WeaponId.MORTAR, 0)) > 0)
	if shots_to_fire == 2:
		var right := camera.global_transform.basis.x.normalized()
		emit_signal("weapon_fired", active_weapon, origin + right * 0.13, (forward + right * 0.008).normalized())
		emit_signal("weapon_fired", active_weapon, origin - right * 0.13, (forward - right * 0.008).normalized())
	elif is_dual_rev:
		var right := camera.global_transform.basis.x.normalized()
		var side_sign := -1.0 if dual_rev_fire_left else 1.0
		emit_signal("weapon_fired", active_weapon, origin + right * (0.13 * side_sign), forward)
	else:
		emit_signal("weapon_fired", active_weapon, origin, forward)
	emit_signal("stats_changed")

	if active_weapon != WeaponId.MACE and not god_mode:
		if int(mag_ammo.get(active_weapon, 0)) <= 0 and int(ammo.get(active_weapon, 0)) > 0:
			start_reload()
	return true


func try_alt_fire() -> bool:
	if is_dead or victory or _alt_cd > 0.0:
		return false
	var origin := camera.global_position
	var forward := -camera.global_transform.basis.z.normalized()

	match active_weapon:
		WeaponId.MACE:
			# Right-click toggles between Heavy Iron Mace & Crimson Katana (with brief swap-parry window!)
			katana_mode = not katana_mode
			_parry_timer = 0.28
			_alt_cd = 0.28
			if viewmodel:
				viewmodel.set_katana_mode(katana_mode)
			if combat_audio:
				combat_audio.play_2d("katana_swing" if katana_mode else "mace_swing", 0.06, -1.5)
			emit_signal("weapon_alt_fired", active_weapon, origin, forward)
			emit_signal("stats_changed")
			return true

		WeaponId.REVOLVER, WeaponId.CROSSBOW, WeaponId.MORTAR, WeaponId.MACHINEGUN:
			# Aim Down Sights / Precision Zoom (hold RMB to zoom, tighten spread & dampen recoil)
			if _is_reloading:
				return false
			_ads_active = true
			_ads_blend = maxf(_ads_blend, 0.5)
			_alt_cd = 0.10
			return true

		WeaponId.SHOTGUN:
			# Both Barrels: fire both loaded shells at once + heavy self-knockback!
			if _is_reloading or _fire_cd > 0.0:
				return false
			var cur_s := int(mag_ammo.get(WeaponId.SHOTGUN, 0))
			if not god_mode and cur_s < 2:
				return try_fire() # Fallback to single barrel if only 1 shell loaded
			if not god_mode:
				mag_ammo[WeaponId.SHOTGUN] = 0
			_fire_cd = 0.92
			_alt_cd = 0.92
			_apply_recoil_kick(0.145, 0.45)
			# Self-knockback impulse (enables shotgun jump boost!)
			velocity -= forward * (7.2 if not is_on_floor() else 4.2)
			if viewmodel:
				viewmodel.trigger_fire_anim(WeaponId.SHOTGUN)
			emit_signal("weapon_alt_fired", active_weapon, origin, forward)
			emit_signal("stats_changed")
			if not god_mode and int(ammo.get(WeaponId.SHOTGUN, 0)) > 0:
				start_reload()
			return true

		WeaponId.ASTRAL_STAFF:
			# Gravity Singularity Vortex (pulls enemies together for Mortar/Shotgun combos!)
			if _is_reloading or _fire_cd > 0.0:
				return false
			if not god_mode:
				var cur_a := int(mag_ammo.get(WeaponId.ASTRAL_STAFF, 0))
				if cur_a <= 0:
					if int(ammo.get(WeaponId.ASTRAL_STAFF, 0)) > 0:
						start_reload()
					return false
				mag_ammo[WeaponId.ASTRAL_STAFF] = cur_a - 1
			_fire_cd = 1.45
			_alt_cd = 1.45
			_apply_recoil_kick(0.085, 0.25)
			if viewmodel:
				viewmodel.trigger_fire_anim(WeaponId.ASTRAL_STAFF)
			emit_signal("weapon_alt_fired", active_weapon, origin, forward)
			emit_signal("stats_changed")
			if not god_mode and int(mag_ammo.get(WeaponId.ASTRAL_STAFF, 0)) <= 0 and int(ammo.get(WeaponId.ASTRAL_STAFF, 0)) > 0:
				start_reload()
			return true

	return false


func _can_stand_up() -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var q := PhysicsRayQueryParameters3D.create(
		global_position + Vector3(0.0, CROUCH_HEIGHT * 0.6, 0.0),
		global_position + Vector3(0.0, STAND_HEIGHT + 0.08, 0.0),
		1
	)
	return space.intersect_ray(q).is_empty()


func _try_ledge_mantle() -> bool:
	# Waist-high ledge vault: checks solid wall ahead + clear air above + top walkable surface
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.01:
		return false
	fwd = fwd.normalized()
	var low_from := global_position + Vector3(0.0, 0.72, 0.0)
	var low_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(low_from, low_from + fwd * 0.92, 1 | 4))
	if low_hit.is_empty():
		return false
	var high_from := global_position + Vector3(0.0, 1.72, 0.0)
	var high_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(high_from, high_from + fwd * 1.05, 1))
	if not high_hit.is_empty():
		return false
	var top_probe := global_position + fwd * 0.90 + Vector3(0.0, 1.65, 0.0)
	var top_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(top_probe, top_probe + Vector3(0.0, -1.25, 0.0), 1 | 4))
	if top_hit.is_empty():
		return false
	var ledge_y: float = float(top_hit.position.y)
	var rise := ledge_y - global_position.y
	if rise < 0.35 or rise > 1.48:
		return false
	velocity.y = maxf(velocity.y, 7.6 + rise * 1.4)
	velocity.x = fwd.x * 5.2
	velocity.z = fwd.z * 5.2
	_land_dip = 0.09
	if audio:
		audio.play_footstep(dungeon.get_surface_type_at(global_position) if dungeon else "stone")
	return true


func _read_gamepad_stick(ax_x: JoyAxis, ax_y: JoyAxis) -> Vector2:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return Vector2.ZERO
	var dev: int = pads[0]
	var raw := Vector2(Input.get_joy_axis(dev, ax_x), Input.get_joy_axis(dev, ax_y))
	var mag := raw.length()
	var dz := clampf(MenuUI.gamepad_deadzone, 0.05, 0.45)
	if mag < dz:
		return Vector2.ZERO
	return raw.normalized() * clampf((mag - dz) / (1.0 - dz), 0.0, 1.0)


func _read_gamepad_triggers() -> Vector2:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return Vector2.ZERO
	var dev: int = pads[0]
	return Vector2(Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT), Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT))


func _unhandled_input(event: InputEvent) -> void:
	if is_dead or victory:
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var sens := MenuUI.mouse_sens * lerpf(1.0, WEAPON_ADS_SENS_MULT[active_weapon], _ads_blend)
		rotate_y(-event.relative.x * sens)
		var y_sign := 1.0 if MenuUI.invert_y else -1.0
		_pitch = clampf(_pitch + event.relative.y * sens * y_sign, -1.46, 1.46)
		if viewmodel:
			viewmodel.add_sway(event.relative * lerpf(1.0, 0.30, _ads_blend))
	elif event is InputEventJoypadButton and event.pressed:
		var jb := (event as InputEventJoypadButton).button_index
		if jb == JOY_BUTTON_DPAD_UP:
			_lantern_on = not _lantern_on
			lantern.visible = _lantern_on
			if combat_audio:
				combat_audio.play_2d("reload_start", 0.08, -9.0)
		elif jb == JOY_BUTTON_Y:
			emit_signal("interact_requested", global_position)
		elif jb == JOY_BUTTON_X:
			start_reload()
		elif jb == JOY_BUTTON_RIGHT_SHOULDER or jb == JOY_BUTTON_DPAD_RIGHT:
			_cycle_weapon(1)
		elif jb == JOY_BUTTON_DPAD_LEFT:
			_cycle_weapon(-1)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.is_action("lantern") or (not InputMap.has_action("lantern") and event.keycode == KEY_F):
			_lantern_on = not _lantern_on
			lantern.visible = _lantern_on
			if combat_audio:
				combat_audio.play_2d("reload_start", 0.08, -9.0)
		elif event.is_action("interact") or (not InputMap.has_action("interact") and event.keycode == KEY_E):
			emit_signal("interact_requested", global_position)
		elif event.is_action("reload") or event.keycode == KEY_R:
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
	elif event is InputEventMouseButton:
		if event.pressed:
			if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			elif event.button_index == MOUSE_BUTTON_LEFT:
				_fire_buffer = 0.11
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				if WEAPON_HAS_ADS[active_weapon]:
					if not _is_reloading:
						_ads_active = true
				else:
					try_alt_fire()
			elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
				_cycle_weapon(-1)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				_cycle_weapon(1)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_ads_active = false


func _physics_process(delta: float) -> void:
	if is_dead or victory:
		return

	_shake_t += delta
	_fire_cd = maxf(0.0, _fire_cd - delta)
	_fire_buffer = maxf(0.0, _fire_buffer - delta)
	_dry_fire_cd = maxf(0.0, _dry_fire_cd - delta)
	_alt_cd = maxf(0.0, _alt_cd - delta)
	_parry_timer = maxf(0.0, _parry_timer - delta)
	_parry_cd = maxf(0.0, _parry_cd - delta)
	_dash_cd = maxf(0.0, _dash_cd - delta)
	_dash_iframes = maxf(0.0, _dash_iframes - delta)
	_slide_cd = maxf(0.0, _slide_cd - delta)
	_mantle_cd = maxf(0.0, _mantle_cd - delta)
	_bloom = maxf(0.0, _bloom - delta * 2.2)
	if momentum > 0.0:
		if _momentum_decay_hold > 0.0:
			_momentum_decay_hold = maxf(0.0, _momentum_decay_hold - delta)
		else:
			momentum = maxf(0.0, momentum - delta * 11.5)
	if _mace_combo_reset > 0.0:
		_mace_combo_reset -= delta
		if _mace_combo_reset <= 0.0:
			_mace_combo = 0

	# 2-Charge Dash recharge tick
	if _dash_charges < MAX_DASH_CHARGES:
		_dash_recharge -= delta
		if _dash_recharge <= 0.0:
			_dash_charges += 1
			_dash_recharge = DASH_RECHARGE_TIME if _dash_charges < MAX_DASH_CHARGES else 0.0

	tick_bg_reloads(delta)

	if _is_reloading:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_finish_reload()

	# Gamepad Right-Stick Look & Analog Triggers (RT = Fire, LT = ADS / Alt-Fire)
	var rstick := _read_gamepad_stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	if rstick.length_squared() > 0.0001:
		var rmag := rstick.length()
		var curved := rstick.normalized() * pow(rmag, 1.55)
		var g_sens := MenuUI.gamepad_sens * lerpf(1.0, WEAPON_ADS_SENS_MULT[active_weapon], _ads_blend)
		rotate_y(-curved.x * g_sens * delta)
		var y_sign := 1.0 if MenuUI.invert_y else -1.0
		_pitch = clampf(_pitch + curved.y * g_sens * y_sign * delta, -1.46, 1.46)
		if viewmodel:
			viewmodel.add_sway(curved * 16.0 * lerpf(1.0, 0.30, _ads_blend))

	var gp_trigs := _read_gamepad_triggers()
	var gp_lt_down := gp_trigs.x > 0.35
	var gp_rt_down := gp_trigs.y > 0.35
	if gp_rt_down and not _gp_rt_was_down:
		_fire_buffer = 0.11
	if gp_lt_down and not _gp_lt_was_down and not WEAPON_HAS_ADS[active_weapon]:
		try_alt_fire()
	_gp_rt_was_down = gp_rt_down
	_gp_lt_was_down = gp_lt_down

	# Firing: Semi-auto uses crisp input buffer, full-auto fires continuously while held
	var can_combat_input := Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED or not Input.get_connected_joypads().is_empty()
	if can_combat_input:
		if WEAPON_HAS_ADS[active_weapon] and not is_dual_wielding(active_weapon):
			var rmb_down := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_action_pressed("alt_fire") or gp_lt_down
			_ads_active = rmb_down and not _is_reloading
		else:
			_ads_active = false
		if WEAPON_FULL_AUTO[active_weapon]:
			if Input.is_action_pressed("fire") or gp_rt_down:
				try_fire()
		elif _fire_buffer > 0.0:
			if try_fire():
				_fire_buffer = 0.0

	if _coyote_timer > 0.0:
		pass
	if overcharge_timer > 0.0:
		overcharge_timer = maxf(0.0, overcharge_timer - delta)
	if haste_timer > 0.0:
		haste_timer = maxf(0.0, haste_timer - delta)

	# Coyote time & jump input buffering
	if is_on_floor():
		_coyote_timer = 0.12
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
		var g_mult := 0.48 if (MenuUI.crucible_mode and MenuUI.crucible_mutator == 3) else 1.0
		velocity.y -= GRAVITY * g_mult * delta
		_last_air_vy = velocity.y

	if Input.is_action_just_pressed("jump"):
		_jump_buffer = 0.12
	else:
		_jump_buffer = maxf(0.0, _jump_buffer - delta)

	if _jump_buffer > 0.0 and _coyote_timer > 0.0:
		_jump_buffer = 0.0
		_coyote_timer = 0.0
		_slide_timer = 0.0
		_crouch_toggled = false
		if dungeon and dungeon.is_lava_at(global_position):
			velocity.y = JUMP_VEL_LAVA
			if combat_audio:
				combat_audio.play_2d("lava_sizzle", 0.12, -5.0)
		else:
			velocity.y = JUMP_VEL
	elif _jump_buffer > 0.0 and _mantle_cd <= 0.0 and _try_ledge_mantle():
		_jump_buffer = 0.0
		_mantle_cd = 0.45

	var input_dir := Vector2.ZERO
	if Input.is_action_pressed("move_forward"):
		input_dir.y -= 1.0
	if Input.is_action_pressed("move_back"):
		input_dir.y += 1.0
	if Input.is_action_pressed("move_left"):
		input_dir.x -= 1.0
	if Input.is_action_pressed("move_right"):
		input_dir.x += 1.0
	var lstick := _read_gamepad_stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	if lstick.length_squared() > 0.0001:
		input_dir += lstick
		if input_dir.length() > 1.0:
			input_dir = input_dir.normalized()

	var wish := (transform.basis * Vector3(input_dir.x, 0.0, input_dir.y)).normalized()
	var sprinting := false
	if MenuUI.toggle_sprint:
		if Input.is_action_just_pressed("sprint"):
			_sprint_toggled = not _sprint_toggled
		if input_dir.y > 0.1 or input_dir.length_squared() < 0.01 or _is_crouching or _ads_active:
			_sprint_toggled = false
		sprinting = _sprint_toggled
	else:
		_sprint_toggled = false
		sprinting = Input.is_action_pressed("sprint") and input_dir.y <= 0.1 and not _is_crouching and not _ads_active

	var want_crouch := false
	if MenuUI.toggle_crouch:
		if Input.is_action_just_pressed("crouch"):
			_crouch_toggled = not _crouch_toggled
		want_crouch = _crouch_toggled
	else:
		_crouch_toggled = false
		want_crouch = Input.is_action_pressed("crouch")

	var can_ads: bool = bool(WEAPON_HAS_ADS[active_weapon]) and not _is_reloading and _slide_timer <= 0.0 and _dash_timer <= 0.0
	_ads_blend = lerpf(_ads_blend, 1.0 if (_ads_active and can_ads) else 0.0, clampf(delta * 14.0, 0.0, 1.0))

	# Momentum Combat Slide (crouching while moving fast on ground)
	var cur_h_vel := Vector2(velocity.x, velocity.z)
	if want_crouch and not _is_crouching and is_on_floor() and cur_h_vel.length() > 6.8 and _slide_cd <= 0.0:
		_slide_timer = 0.44
		_slide_cd = 0.72
		_slide_dir = Vector3(velocity.x, 0.0, velocity.z).normalized()
		if combat_audio:
			combat_audio.play_2d("player_dash", 0.18, -6.5)

	if want_crouch or _slide_timer > 0.0:
		_is_crouching = true
	elif _is_crouching and _can_stand_up():
		_is_crouching = false

	# Smoothly adjust collision capsule height for crouch / slide
	var target_h := CROUCH_HEIGHT if _is_crouching else STAND_HEIGHT
	if absf(_capsule.height - target_h) > 0.005:
		_capsule.height = lerpf(_capsule.height, target_h, clampf(delta * 16.0, 0.0, 1.0))
		_col_shape.position.y = _capsule.height * 0.5

	# Dash impulse (Q) with 0.20s invincibility frames
	if Input.is_action_just_pressed("dash") and _dash_cd <= 0.0 and _dash_charges > 0:
		trigger_dash(wish)

	var target_fov := MenuUI.fov_deg
	if _dash_timer > 0.0:
		_dash_timer = maxf(0.0, _dash_timer - delta)
		velocity.x = _dash_dir.x * DASH_SPEED
		velocity.z = _dash_dir.z * DASH_SPEED
		target_fov = MenuUI.fov_deg + 9.0
	elif _slide_timer > 0.0:
		_slide_timer = maxf(0.0, _slide_timer - delta)
		var slide_spd := lerpf(CROUCH_SPEED, SLIDE_SPEED, clampf(_slide_timer / 0.44, 0.0, 1.0))
		velocity.x = _slide_dir.x * slide_spd
		velocity.z = _slide_dir.z * slide_spd
		target_fov = MenuUI.fov_deg + 6.0
		if not is_on_floor():
			_slide_timer = 0.0
	else:
		var max_spd := CROUCH_SPEED if _is_crouching else (SPRINT_SPEED if sprinting else WALK_SPEED)
		if haste_timer > 0.0:
			max_spd *= 1.35
			target_fov = MenuUI.fov_deg + 6.0
		if _ads_blend > 0.05:
			max_spd *= lerpf(1.0, 0.78, _ads_blend)
		if dungeon and dungeon.has_method("is_water_at") and dungeon.is_water_at(global_position):
			max_spd *= 0.80
		if sprinting and wish.length_squared() > 0.01:
			target_fov = MenuUI.fov_deg + 4.0

		# Quake/Doom-style crisp ground friction + acceleration + air-strafe control
		var hvel := Vector3(velocity.x, 0.0, velocity.z)
		if is_on_floor():
			var spd := hvel.length()
			if spd > 0.001:
				var drop := maxf(spd, 2.5) * 9.5 * delta
				hvel *= maxf(0.0, spd - drop) / spd
			var cur_in_wish := hvel.dot(wish)
			var add_spd := max_spd - cur_in_wish
			if add_spd > 0.0:
				var accel_spd := minf(12.5 * max_spd * delta, add_spd)
				hvel += wish * accel_spd
		else:
			# Air strafing: adds lateral control without stripping existing momentum
			var air_cap := minf(max_spd, 4.8)
			var cur_in_wish := hvel.dot(wish)
			var add_spd := air_cap - cur_in_wish
			if add_spd > 0.0:
				var accel_spd := minf(6.5 * air_cap * delta, add_spd)
				hvel += wish * accel_spd
		velocity.x = hvel.x
		velocity.z = hvel.z

	if _ads_blend > 0.01:
		target_fov = lerpf(target_fov, MenuUI.fov_deg * WEAPON_ADS_FOV_MULT[active_weapon], _ads_blend)
	camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 12.0, 0.0, 1.0))
	if is_on_floor() and dungeon and dungeon.is_walkable_world(global_position, false):
		_last_safe_pos = global_position
		_has_safe_pos = true
	move_and_slide()

	# Out-of-bounds / void-fall safety net: recover immediately if clipped past a wall or below the map
	if dungeon and (global_position.y < -6.0 or dungeon.is_solid_void_at(global_position)):
		var recover_pos := _last_safe_pos if _has_safe_pos else dungeon.player_start
		global_position = recover_pos + Vector3(0.0, 0.12, 0.0)
		velocity = Vector3.ZERO
		_dash_timer = 0.0
		_slide_timer = 0.0

	# Landing impact camera dip, viewmodel drop & heavy footstep thud
	if is_on_floor() and not _was_on_floor and _last_air_vy < -3.5:
		var impact := clampf((-_last_air_vy - 3.5) / 11.0, 0.12, 1.0)
		_land_dip = minf(0.18, impact * 0.15)
		add_screen_shake(impact * 0.22)
		if audio:
			audio.play_footstep(dungeon.get_surface_type_at(global_position) if dungeon else "stone")
		if viewmodel:
			viewmodel.add_landing_dip(impact)
	_was_on_floor = is_on_floor()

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

	# Spring-damper recoil recovery & tactile strafe-tilt roll
	_recoil_pitch = lerpf(_recoil_pitch, 0.0, clampf(delta * 11.5, 0.0, 1.0))
	_recoil_yaw = lerpf(_recoil_yaw, 0.0, clampf(delta * 12.0, 0.0, 1.0))
	_land_dip = lerpf(_land_dip, 0.0, clampf(delta * 11.0, 0.0, 1.0))

	var h_spd := Vector2(velocity.x, velocity.z).length()
	var target_roll := -input_dir.x * 0.032
	if _slide_timer > 0.0:
		target_roll = -0.075 if input_dir.x >= 0.0 else 0.075
	_cam_roll = lerpf(_cam_roll, target_roll, clampf(delta * 10.0, 0.0, 1.0))

	# Smooth eye height, organic headbob & footsteps
	var base_eye := CROUCH_EYE_Y if _is_crouching else STAND_EYE_Y
	_cur_eye_y = lerpf(_cur_eye_y, base_eye, clampf(delta * 14.0, 0.0, 1.0))
	var bob_off := 0.0
	if is_on_floor() and h_spd > 0.45 and _slide_timer <= 0.0:
		_bob_phase += delta * (4.8 + h_spd * 0.52)
		if MenuUI.headbob_enabled:
			bob_off = sin(_bob_phase * 2.0) * (0.024 if _is_crouching else 0.040)
		_step_accum += h_spd * delta
		if _step_accum >= 2.25:
			_step_accum = 0.0
			if audio:
				audio.play_footstep(dungeon.get_surface_type_at(global_position) if dungeon else "stone")

	# Smooth trauma-squared harmonic shake (replaces harsh randf_range jitter)
	_shake = maxf(0.0, _shake - delta * 2.3)
	var tr := _shake * _shake
	var sh_x := sin(_shake_t * 37.0) * cos(_shake_t * 23.0) * tr * 0.048
	var sh_y := sin(_shake_t * 43.0 + 1.4) * tr * 0.048
	var sh_roll := sin(_shake_t * 29.0 + 0.7) * tr * 0.045
	var sh_pitch := cos(_shake_t * 33.0) * tr * 0.032

	camera.position.x = sh_x
	camera.position.y = _cur_eye_y + bob_off - _land_dip + sh_y
	camera.rotation.x = clampf(_pitch + _recoil_pitch + sh_pitch, -1.48, 1.48)
	camera.rotation.y = _recoil_yaw
	camera.rotation.z = _cam_roll + sh_roll

	if viewmodel:
		viewmodel.update_viewmodel(delta, h_spd, is_on_floor(), sprinting and h_spd > 6.5, _is_crouching, _slide_timer > 0.0, _ads_blend)
