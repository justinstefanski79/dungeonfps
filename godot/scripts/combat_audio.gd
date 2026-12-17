class_name CombatAudio
extends Node

const SAMPLE_RATE := 44100
const POOL_2D := 16
const POOL_3D := 32
const MAX_3D_CULL_DIST := 38.0

# Per-sound minimum interval (ms) to prevent same-frame shotgun/chain spam from
# starving voice pools or summing phase-coherent clipping spikes.
const COOLDOWN_MS := {
	"enemy_hit": 45,
	"headshot_crunch": 55,
	"mace_hit": 45,
	"astral_chain": 45,
	"lava_sizzle": 120,
	"mortar_explode": 50,
	"enemy_death": 40,
	"death_explode": 40,
	"death_burn": 40,
	"death_melt": 40,
	"death_shatter": 40,
	"skel_rattle": 90,
	"hound_snarl": 90,
	"imp_screech": 90,
	"brute_roar": 90,
	"urn_shatter": 55,
	"spike_trap": 80,
	"casing_clink": 85,
}

# Voice priority (3 = critical player/boss cues, 2 = impacts/deaths/pickups, 1 = ambient/crowd)
const SOUND_PRIORITY := {
	"shotgun_blast": 3,
	"revolver_shot": 3,
	"machinegun_shot": 3,
	"crossbow_twang": 3,
	"mortar_launch": 3,
	"astral_cast": 3,
	"mace_swing": 3,
	"katana_swing": 3,
	"player_hurt": 3,
	"player_dash": 3,
	"reload_start": 3,
	"reload_done": 3,
	"reload_done_pump": 3,
	"key_chime": 3,
	"weapon_unlock": 3,
	"boss_roar": 3,
	"headshot_crunch": 2,
	"mortar_explode": 2,
	"death_explode": 2,
	"death_burn": 2,
	"death_melt": 2,
	"death_shatter": 2,
	"enemy_death": 2,
	"pickup_chime": 2,
	"gate_locked": 2,
}

const SFX_BASE := "res://assets/audio/sfx/"

# Curated studio SFX mappings (Sonniss GDC 2026 Royalty-Free + Freesound/QuickSounds Weapon Recordings + Kenney CC0).
# Multi-file arrays randomly pick a variation per trigger (avoiding back-to-back repeats).
const EXTERNAL_SFX := {
	# Weapons & reloads
	"shotgun_blast": ["studio_shotgun_01.wav"],
	"revolver_shot": ["studio_revolver_01.wav"],
	"machinegun_shot": ["studio_mg_01.wav", "studio_mg_02.wav", "studio_mg_03.wav"],
	"crossbow_twang": ["studio_crossbow_01.wav", "studio_crossbow_02.wav", "studio_crossbow_03.wav"],
	"mortar_launch": ["studio_mortar_launch_01.wav"],
	"mortar_explode": ["studio_explode_01.wav", "studio_explode_02.wav"],
	"astral_cast": ["studio_astral_cast_01.wav"],
	"astral_chain": ["studio_astral_chain_01.wav"],
	"mace_swing": ["studio_mace_swing_01.wav", "studio_mace_swing_02.wav"],
	"mace_hit": ["studio_mace_hit_01.wav", "studio_mace_hit_02.wav"],
	"katana_swing": [
		"studio_katana_swing_01.wav", "studio_katana_swing_02.wav", "studio_katana_swing_03.wav",
		"studio_katana_swing_04.wav", "studio_katana_swing_05.wav", "studio_katana_swing_06.wav",
		"studio_katana_swing_07.wav",
	],
	"casing_clink": ["studio_casing_clink_01.wav", "studio_casing_clink_02.wav", "studio_casing_clink_03.wav", "studio_casing_clink_04.wav"],
	"reload_start": ["studio_reload_start_01.wav"],
	"reload_done": ["studio_reload_done_01.wav"],
	"reload_done_pump": ["studio_reload_done_02.wav"],
	# Enemies & bosses
	"skel_rattle": ["studio_skel_rattle_01.wav"],
	"brute_roar": ["studio_brute_roar_01.wav"],
	"hound_snarl": ["studio_hound_snarl_01.wav"],
	"imp_screech": ["studio_imp_screech_01.wav", "studio_imp_screech_02.wav"],
	"boss_roar": ["studio_boss_roar_01.wav", "studio_boss_roar_02.wav"],
	"boss_braam": ["studio_boss_braam_01.wav"],
	"enemy_hit": ["studio_enemy_hit_01.wav", "studio_enemy_hit_02.wav"],
	"headshot_crunch": ["studio_headshot_01.wav"],
	"enemy_death": ["studio_enemy_death_01.wav", "studio_enemy_death_02.wav"],
	"death_explode": ["studio_death_explode_01.wav", "studio_explode_02.wav"],
	"death_burn": ["studio_death_burn_01.wav"],
	"death_melt": ["studio_death_melt_01.wav"],
	"death_shatter": ["studio_death_shatter_01.wav", "studio_death_shatter_02.wav"],
	# Player, world, weather & UI
	"player_hurt": ["studio_player_hurt_01.wav"],
	"pickup_chime": ["studio_pickup_01.wav"],
	"key_chime": ["studio_key_chime_01.wav"],
	"weapon_unlock": ["studio_weapon_unlock_01.wav"],
	"gate_locked": ["studio_gate_locked_01.wav"],
	"urn_shatter": ["studio_urn_shatter_01.wav"],
	"spike_trap": ["studio_spike_trap_01.wav"],
	"storm_thunder": ["studio_storm_thunder_01.wav"],
}

# Per-cue mix trim (dB) applied when playing external recordings so levels stay balanced
const EXTERNAL_GAIN_DB := {
	"shotgun_blast": -1.5,
	"machinegun_shot": -4.0,
	"revolver_shot": -1.5,
	"crossbow_twang": -2.5,
	"mortar_launch": -2.0,
	"astral_cast": -2.5,
	"astral_chain": -2.0,
	"mortar_explode": -1.5,
	"mace_hit": -1.0,
	"katana_swing": -1.5,
	"enemy_hit": -2.5,
	"headshot_crunch": -1.5,
	"urn_shatter": -2.0,
	"boss_braam": -3.0,
	"storm_thunder": -4.5,
}

static var _cached_streams: Dictionary = {}
static var _cached_external: Dictionary = {}
static var _external_loaded: bool = false

var _streams: Dictionary = {}
var _external: Dictionary = {}
var _last_variant: Dictionary = {}
var _players_2d: Array[AudioStreamPlayer] = []
var _players_3d: Array[AudioStreamPlayer3D] = []
var _prio_2d: PackedInt32Array = PackedInt32Array()
var _start_2d: PackedInt64Array = PackedInt64Array()
var _prio_3d: PackedInt32Array = PackedInt32Array()
var _start_3d: PackedInt64Array = PackedInt64Array()
var _last_played_ms: Dictionary = {}
var _rng: int = 0x19C0BBA7
var _headless: bool = false


func _ready() -> void:
	_headless = (DisplayServer.get_name() == "headless")
	if _headless:
		return

	_ensure_external_loaded()
	_external = _cached_external

	if _cached_streams.is_empty():
		_bake_all_samples()
		_cached_streams = _streams
	else:
		_streams = _cached_streams

	var sfx_bus := "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"

	_prio_2d.resize(POOL_2D)
	_start_2d.resize(POOL_2D)
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		p.bus = sfx_bus
		p.max_polyphony = 1
		add_child(p)
		_players_2d.append(p)
		_prio_2d[i] = 0
		_start_2d[i] = 0

	_prio_3d.resize(POOL_3D)
	_start_3d.resize(POOL_3D)
	for i in POOL_3D:
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = sfx_bus
		p3.max_polyphony = 1
		p3.max_distance = 36.0
		p3.unit_size = 5.5
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3)
		_players_3d.append(p3)
		_prio_3d[i] = 0
		_start_3d[i] = 0


func _check_cooldown(sname: String, now_ms: int) -> bool:
	var cd: int = int(COOLDOWN_MS.get(sname, 0))
	if cd <= 0:
		return true
	var prev: int = int(_last_played_ms.get(sname, -999999))
	if now_ms - prev < cd:
		return false
	_last_played_ms[sname] = now_ms
	return true


func _alloc_slot_2d(prio: int) -> int:
	# 1. Prefer an idle player
	for i in POOL_2D:
		if not _players_2d[i].playing:
			return i
	# 2. Steal lowest-priority, oldest playing voice (never steal higher priority)
	var best_idx := -1
	var best_prio := prio
	var oldest_ms := 9223372036854775807
	for i in POOL_2D:
		var p := _prio_2d[i]
		if p < best_prio or (p == best_prio and _start_2d[i] < oldest_ms):
			best_prio = p
			oldest_ms = _start_2d[i]
			best_idx = i
	return best_idx


func _alloc_slot_3d(prio: int) -> int:
	for i in POOL_3D:
		if not _players_3d[i].playing:
			return i
	var best_idx := -1
	var best_prio := prio
	var oldest_ms := 9223372036854775807
	for i in POOL_3D:
		var p := _prio_3d[i]
		if p < best_prio or (p == best_prio and _start_3d[i] < oldest_ms):
			best_prio = p
			oldest_ms = _start_3d[i]
			best_idx = i
	return best_idx


static func _ensure_external_loaded() -> void:
	if _external_loaded:
		return
	_external_loaded = true
	for key in EXTERNAL_SFX.keys():
		var files: Array = EXTERNAL_SFX[key]
		var loaded: Array[AudioStream] = []
		for fname in files:
			var full_path: String = SFX_BASE + String(fname)
			if ResourceLoader.exists(full_path):
				var res := load(full_path) as AudioStream
				if res != null:
					loaded.append(res)
		if not loaded.is_empty():
			_cached_external[String(key)] = loaded


func _pick_stream(sname: String) -> AudioStream:
	if _external.has(sname):
		var variants: Array = _external[sname]
		if variants.size() == 1:
			return variants[0] as AudioStream
		if variants.size() > 1:
			var prev: int = int(_last_variant.get(sname, -1))
			var idx: int = randi() % variants.size()
			if idx == prev:
				idx = (idx + 1) % variants.size()
			_last_variant[sname] = idx
			return variants[idx] as AudioStream
	return _streams.get(sname, null) as AudioStream


func play_2d(sname: String, pitch_jitter: float = 0.08, vol_db: float = -3.0) -> void:
	if _headless or (not _streams.has(sname) and not _external.has(sname)):
		return
	var now_ms := Time.get_ticks_msec()
	if not _check_cooldown(sname, now_ms):
		return
	var prio: int = int(SOUND_PRIORITY.get(sname, 1))
	var slot := _alloc_slot_2d(prio)
	if slot < 0:
		return
	var stream := _pick_stream(sname)
	if stream == null:
		return
	var trim_db: float = float(EXTERNAL_GAIN_DB.get(sname, 0.0)) if _external.has(sname) else 0.0
	var p := _players_2d[slot]
	_prio_2d[slot] = prio
	_start_2d[slot] = now_ms
	p.stream = stream
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	p.volume_db = minf(vol_db + trim_db, 1.0)
	p.play()


static func compute_occlusion(world: World3D, listener_pos: Vector3, src_pos: Vector3) -> float:
	if world == null:
		return 0.0
	var space := world.direct_space_state
	if space == null:
		return 0.0
	var a := src_pos + Vector3(0.0, 0.45, 0.0)
	var b := listener_pos
	if a.distance_squared_to(b) < 0.25:
		return 0.0
	# Direct center acoustic ray (World layer 1 = walls, closed doors, pillars, gates)
	var q0 := PhysicsRayQueryParameters3D.create(a, b, 1)
	if space.intersect_ray(q0).is_empty():
		return 0.0
	# Check two lateral diffraction probes around corners/doorways
	var dir := (b - a).normalized()
	var right := dir.cross(Vector3.UP)
	if right.length_squared() < 0.01:
		right = Vector3.RIGHT
	else:
		right = right.normalized()
	var blocked := 1
	for off in [right * 0.75, -right * 0.75]:
		var qd := PhysicsRayQueryParameters3D.create(a + off, b, 1)
		if not space.intersect_ray(qd).is_empty():
			blocked += 1
	# 1.0 = completely behind solid walls/closed blast doors, 0.5 = partial corner diffraction
	return 1.0 if blocked >= 3 else 0.5


func play_3d(sname: String, pos: Vector3, pitch_jitter: float = 0.10, vol_db: float = -1.0) -> void:
	if _headless or (not _streams.has(sname) and not _external.has(sname)):
		return
	# Cull distant off-screen 3D sounds beyond attenuation range so they don't steal voices
	var vp := get_viewport()
	var cam: Camera3D = null
	if vp != null:
		cam = vp.get_camera_3d()
		if cam != null and cam.global_position.distance_squared_to(pos) > MAX_3D_CULL_DIST * MAX_3D_CULL_DIST:
			return
	var now_ms := Time.get_ticks_msec()
	if not _check_cooldown(sname, now_ms):
		return
	var prio: int = int(SOUND_PRIORITY.get(sname, 1))
	var slot := _alloc_slot_3d(prio)
	if slot < 0:
		return
	var stream := _pick_stream(sname)
	if stream == null:
		return
	var trim_db: float = float(EXTERNAL_GAIN_DB.get(sname, 0.0)) if _external.has(sname) else 0.0
	var occ := 0.0
	if cam != null and vp != null:
		occ = compute_occlusion(vp.find_world_3d(), cam.global_position, pos)
	var occ_db := -6.5 if occ >= 0.9 else (-2.5 if occ >= 0.4 else 0.0)
	var p := _players_3d[slot]
	if occ >= 0.4 and AudioServer.get_bus_index("SFX_Occluded") != -1:
		p.bus = "SFX_Occluded"
	else:
		p.bus = "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
	_prio_3d[slot] = prio
	_start_3d[slot] = now_ms
	p.global_position = pos
	p.stream = stream
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	p.volume_db = minf(vol_db + trim_db + occ_db, 1.5)
	p.play()


func _nrand() -> float:
	_rng = ((_rng ^ ((_rng << 13) & 0x7FFFFFFF)) & 0x7FFFFFFF)
	_rng = (_rng ^ (_rng >> 17)) & 0x7FFFFFFF
	_rng = ((_rng ^ ((_rng << 5) & 0x7FFFFFFF)) & 0x7FFFFFFF)
	return (float(_rng & 0xFFFF) / 32767.5) - 1.0


func _make_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav


func _bake_if_missing(sname: String, duration: float, fn: Callable) -> void:
	if _cached_external.has(sname):
		return
	_streams[sname] = _bake_sample(duration, fn)


func _bake_all_samples() -> void:
	# Studio layered Foley cues (always baked fast if not overridden externally)
	_bake_if_missing("casing_clink", 0.14, func(t: float, _dt: float, _st: Dictionary) -> float:
		var tap1: float = (sin(t * TAU * 3120.0) * 0.55 + sin(t * TAU * 4890.0) * 0.35 + sin(t * TAU * 6450.0) * 0.20) * exp(-t * 48.0)
		var tap2: float = 0.0
		if t > 0.048:
			var t2: float = t - 0.048
			tap2 = (sin(t2 * TAU * 3340.0) * 0.45 + sin(t2 * TAU * 5120.0) * 0.25) * exp(-t2 * 64.0) * 0.55
		return (tap1 + tap2) * 0.48
	)
	_bake_if_missing("bullet_whiz", 0.18, func(t: float, _dt: float, st: Dictionary) -> float:
		var env: float = sin(minf(1.0, t / 0.18) * PI)
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.24)
		var snap: float = (n - float(st.lp)) * env * 0.65
		var doppler: float = sin(t * TAU * (980.0 * exp(-t * 8.5))) * env * 0.26
		return (snap + doppler) * 0.72
	)
	_bake_if_missing("sub_punch", 0.16, func(t: float, _dt: float, _st: Dictionary) -> float:
		return sin(t * TAU * (68.0 * exp(-t * 9.0) + 30.0)) * exp(-t * 22.0) * 0.85
	)

	# Skip baking procedural fallbacks for cues already provided by external recordings!
	_bake_if_missing("mace_swing", 0.24, func(t: float, _dt: float, st: Dictionary) -> float:
		var env: float = sin(minf(1.0, t / 0.24) * PI)
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.08 + 0.12 * env)
		return (float(st.lp) * 0.7 + sin(t * TAU * (210.0 - t * 280.0)) * 0.22) * env * 0.78
	)
	_bake_if_missing("mace_hit", 0.26, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.28)
		var thud: float = sin(t * TAU * (135.0 * exp(-t * 14.0))) * exp(-t * 18.0)
		var clang: float = (sin(t * TAU * 740.0) + 0.5 * sin(t * TAU * 1190.0)) * exp(-t * 28.0) * 0.35
		return (thud * 0.85 + float(st.lp) * exp(-t * 22.0) * 0.65 + clang) * 0.92
	)
	_bake_if_missing("shotgun_blast", 0.52, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.18)
		var crack: float = n * exp(-t * 36.0) * 0.85
		var boom: float = sin(t * TAU * (95.0 * exp(-t * 7.5))) * exp(-t * 9.5) * 0.90
		var tail: float = float(st.lp) * exp(-t * 6.2) * 0.62
		return tanh((crack + boom + tail) * 1.4) * 0.95
	)
	_bake_if_missing("crossbow_twang", 0.22, func(t: float, _dt: float, _st: Dictionary) -> float:
		var n: float = _nrand()
		var string_s: float = sin(t * TAU * (340.0 - t * 420.0)) * exp(-t * 22.0) * 0.65
		var click: float = n * exp(-t * 65.0) * 0.55
		var ember: float = n * exp(-t * 14.0) * 0.25
		return (string_s + click + ember) * 0.88
	)
	_bake_if_missing("mortar_launch", 0.42, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.10)
		var thump: float = sin(t * TAU * (110.0 * exp(-t * 5.0))) * exp(-t * 8.0) * 0.85
		var chime: float = sin(t * TAU * (320.0 + t * 520.0)) * exp(-t * 9.0) * 0.32
		return tanh((thump + float(st.lp) * exp(-t * 10.0) * 0.5 + chime) * 1.2) * 0.90
	)
	_bake_if_missing("mortar_explode", 0.72, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.09)
		var sub: float = sin(t * TAU * (62.0 * exp(-t * 3.5))) * exp(-t * 4.2) * 0.95
		var blast: float = (float(st.lp) * 0.85 + n * 0.35 * exp(-t * 14.0)) * exp(-t * 3.8)
		return tanh((sub + blast) * 1.6) * 0.96
	)
	_bake_if_missing("skel_rattle", 0.28, func(t: float, _dt: float, st: Dictionary) -> float:
		var pulse: float = 0.5 + 0.5 * sin(t * TAU * 32.0)
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.38)
		var clack: float = sin(t * TAU * 920.0) * exp(-fmod(t, 0.065) * 45.0) * 0.45
		return (float(st.lp) * pulse * 0.5 + clack) * exp(-t * 6.0) * 0.85
	)
	_bake_if_missing("brute_roar", 0.55, func(t: float, _dt: float, _st: Dictionary) -> float:
		var f0: float = 68.0 - t * 18.0
		var saw: float = fmod(t * f0, 1.0) * 2.0 - 1.0
		var form: float = sin(t * TAU * 280.0) * 0.5 + sin(t * TAU * 560.0) * 0.35
		var env: float = sin(minf(1.0, t / 0.55) * PI)
		return tanh((saw * 0.65 + form * saw * 0.7 + _nrand() * 0.25) * 1.5) * env * 0.85
	)
	_bake_if_missing("hound_snarl", 0.32, func(t: float, _dt: float, _st: Dictionary) -> float:
		var f0: float = 155.0 + sin(t * TAU * 24.0) * 25.0
		var saw: float = fmod(t * f0, 1.0) * 2.0 - 1.0
		var env: float = sin(minf(1.0, t / 0.32) * PI)
		return tanh((saw * 0.7 + _nrand() * 0.4) * 1.4) * env * 0.82
	)
	_bake_if_missing("imp_screech", 0.36, func(t: float, _dt: float, _st: Dictionary) -> float:
		var f0: float = 540.0 + sin(t * TAU * 18.0) * 90.0 - t * 380.0
		var env: float = sin(minf(1.0, t / 0.36) * PI)
		return (sin(t * TAU * f0) * 0.55 + sin(t * TAU * f0 * 1.52) * 0.35 + _nrand() * 0.18) * env * 0.78
	)
	_bake_if_missing("boss_roar", 0.85, func(t: float, _dt: float, _st: Dictionary) -> float:
		var f0: float = 52.0 - t * 12.0
		var saw: float = fmod(t * f0, 1.0) * 2.0 - 1.0
		var sub: float = sin(t * TAU * 42.0) * 0.6
		var form: float = sin(t * TAU * 220.0) * saw * 0.75
		var env: float = sin(minf(1.0, t / 0.85) * PI)
		return tanh((saw * 0.6 + sub + form + _nrand() * 0.32) * 1.7) * env * 0.95
	)
	_bake_if_missing("enemy_hit", 0.14, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.32)
		return (float(st.lp) * 0.8 + sin(t * TAU * 240.0) * 0.35) * exp(-t * 28.0) * 0.85
	)
	_bake_if_missing("enemy_death", 0.42, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.20)
		var drop: float = sin(t * TAU * (190.0 * exp(-t * 4.5))) * exp(-t * 6.5) * 0.75
		return (drop + float(st.lp) * exp(-t * 9.0) * 0.6) * 0.88
	)
	_bake_if_missing("player_hurt", 0.24, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.16)
		var thud: float = sin(t * TAU * (115.0 * exp(-t * 8.0))) * exp(-t * 12.0)
		return (thud * 0.85 + float(st.lp) * exp(-t * 16.0) * 0.55) * 0.90
	)
	_bake_if_missing("player_dash", 0.18, func(t: float, _dt: float, st: Dictionary) -> float:
		var env: float = sin(minf(1.0, t / 0.18) * PI)
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.14)
		return float(st.lp) * env * 0.72
	)
	_bake_if_missing("lava_sizzle", 0.26, func(t: float, _dt: float, _st: Dictionary) -> float:
		var n: float = _nrand()
		return n * exp(-t * 10.0) * 0.55
	)
	_bake_if_missing("pickup_chime", 0.32, func(t: float, _dt: float, _st: Dictionary) -> float:
		var f: float = 587.33 if t < 0.11 else 880.0
		return (sin(t * TAU * f) * 0.55 + sin(t * TAU * f * 2.0) * 0.2) * exp(-t * 8.5) * 0.75
	)
	_bake_if_missing("key_chime", 0.58, func(t: float, _dt: float, _st: Dictionary) -> float:
		var f: float = 523.25 if t < 0.14 else (659.25 if t < 0.28 else 1046.5)
		return (sin(t * TAU * f) * 0.55 + sin(t * TAU * f * 1.5) * 0.25) * exp(-t * 4.5) * 0.82
	)
	_bake_if_missing("gate_locked", 0.24, func(t: float, _dt: float, _st: Dictionary) -> float:
		return (sin(t * TAU * 150.0) + 0.5 * sin(t * TAU * 215.0)) * exp(-t * 16.0) * 0.75
	)
	_bake_if_missing("headshot_crunch", 0.20, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.48)
		var ping: float = (sin(t * TAU * 1380.0) + 0.5 * sin(t * TAU * 2070.0)) * exp(-t * 24.0) * 0.42
		var crack: float = float(st.lp) * exp(-t * 32.0) * 0.85
		return (crack + ping) * 0.92
	)
	_bake_if_missing("urn_shatter", 0.36, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.45)
		var clink: float = (sin(t * TAU * 1620.0) + sin(t * TAU * 2410.0) * 0.6) * exp(-t * 16.0) * 0.35
		return (float(st.lp) * exp(-t * 14.0) * 0.75 + clink) * 0.85
	)
	_bake_if_missing("spike_trap", 0.28, func(t: float, _dt: float, _st: Dictionary) -> float:
		var n: float = _nrand()
		var clang: float = (sin(t * TAU * 540.0) + 0.6 * sin(t * TAU * 1120.0)) * exp(-t * 18.0) * 0.55
		return (clang + n * exp(-t * 38.0) * 0.45) * 0.88
	)
	_bake_if_missing("death_explode", 0.58, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.14)
		var sub: float = sin(t * TAU * (78.0 * exp(-t * 5.2))) * exp(-t * 5.8) * 0.95
		var crunch: float = n * exp(-t * 24.0) * 0.85
		var debris: float = float(st.lp) * exp(-t * 5.2) * 0.72
		return tanh((sub + crunch + debris) * 1.5) * 0.94
	)
	_bake_if_missing("death_burn", 0.95, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.22)
		var whoosh: float = float(st.lp) * sin(minf(1.0, t / 0.35) * PI) * 0.75
		var crackle: float = (n if absf(n) > 0.72 else 0.0) * exp(-t * 2.4) * 0.68
		var hiss: float = n * 0.28 * exp(-t * 2.8)
		return tanh((whoosh + crackle + hiss) * 1.25) * 0.86
	)
	_bake_if_missing("death_melt", 0.90, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.18)
		var bubble_f: float = 160.0 + 110.0 * sin(t * TAU * 9.5) + 75.0 * sin(t * TAU * 15.0)
		var squelch: float = sin(t * TAU * bubble_f) * (0.45 + 0.55 * sin(t * TAU * 11.0)) * exp(-t * 2.4) * 0.55
		var sizzle: float = (n * 0.35 + float(st.lp) * 0.45) * exp(-t * 2.1)
		return tanh((squelch + sizzle) * 1.3) * 0.84
	)
	_bake_if_missing("death_shatter", 0.62, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.42)
		var chime: float = (sin(t * TAU * 1480.0) + 0.7 * sin(t * TAU * 2210.0) + 0.5 * sin(t * TAU * 3140.0)) * exp(-t * 7.5) * 0.42
		var crack: float = float(st.lp) * exp(-t * 16.0) * 0.78
		var sweep: float = sin(t * TAU * (620.0 - t * 480.0)) * exp(-t * 6.0) * 0.35
		return tanh((chime + crack + sweep) * 1.3) * 0.90
	)
	_bake_if_missing("revolver_shot", 0.32, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.25)
		var snap: float = n * exp(-t * 42.0) * 0.92
		var punch: float = sin(t * TAU * (195.0 * exp(-t * 16.0))) * exp(-t * 14.0) * 0.80
		var ring: float = sin(t * TAU * 1320.0) * exp(-t * 28.0) * 0.22
		var tail: float = float(st.lp) * exp(-t * 10.0) * 0.48
		return tanh((snap + punch + ring + tail) * 1.35) * 0.92
	)
	_bake_if_missing("machinegun_shot", 0.14, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.32)
		var bark: float = n * exp(-t * 58.0) * 0.85
		var thump: float = sin(t * TAU * (160.0 * exp(-t * 24.0))) * exp(-t * 26.0) * 0.65
		var mech: float = sin(t * TAU * 920.0) * exp(-t * 45.0) * 0.24
		return tanh((bark + thump + mech + float(st.lp) * exp(-t * 22.0) * 0.35) * 1.3) * 0.84
	)
	_bake_if_missing("astral_cast", 0.68, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.16)
		var bass: float = sin(t * TAU * (95.0 * exp(-t * 3.5))) * exp(-t * 4.2) * 0.82
		var shimmer: float = (sin(t * TAU * (520.0 + t * 380.0)) + 0.55 * sin(t * TAU * (1040.0 - t * 240.0))) * exp(-t * 4.8) * 0.42
		var whoosh: float = float(st.lp) * exp(-t * 5.0) * 0.45
		return tanh((bass + shimmer + whoosh) * 1.25) * 0.92
	)
	_bake_if_missing("astral_chain", 0.28, func(t: float, _dt: float, _st: Dictionary) -> float:
		var n: float = _nrand()
		var zap: float = sin(t * TAU * (1680.0 + 420.0 * sin(t * TAU * 48.0))) * exp(-t * 14.0) * 0.45
		var crackle: float = (n if absf(n) > 0.55 else 0.0) * exp(-t * 12.0) * 0.65
		return tanh((zap + crackle) * 1.35) * 0.86
	)
	_bake_if_missing("reload_start", 0.18, func(t: float, _dt: float, _st: Dictionary) -> float:
		var click1: float = (sin(t * TAU * 860.0) + 0.6 * sin(t * TAU * 1540.0)) * exp(-t * 48.0) * 0.55
		var slide: float = _nrand() * exp(-t * 24.0) * 0.35
		return (click1 + slide) * 0.85
	)
	_bake_if_missing("reload_done", 0.24, func(t: float, _dt: float, _st: Dictionary) -> float:
		var c1: float = sin(t * TAU * 620.0) * exp(-t * 42.0) * 0.45
		var t2: float = maxf(0.0, t - 0.075)
		var c2: float = (sin(t2 * TAU * 980.0) + 0.5 * sin(t2 * TAU * 1720.0)) * exp(-t2 * 36.0) * (0.65 if t >= 0.075 else 0.0)
		var thud: float = sin(t2 * TAU * 150.0) * exp(-t2 * 30.0) * (0.50 if t >= 0.075 else 0.0)
		return (c1 + c2 + thud) * 0.88
	)
	_bake_if_missing("weapon_unlock", 0.72, func(t: float, _dt: float, _st: Dictionary) -> float:
		var env: float = minf(1.0, t * 24.0) * exp(-t * 3.2)
		var chord: float = (
			sin(t * TAU * 440.0) * 0.40 +
			sin(t * TAU * 554.37) * 0.32 +
			sin(t * TAU * 659.25) * 0.32 +
			sin(t * TAU * 880.0) * 0.22 * minf(1.0, maxf(0.0, (t - 0.10) * 8.0))
		)
		return chord * env * 0.82
	)


func _bake_sample(duration: float, fn: Callable) -> AudioStreamWAV:
	var count := int(duration * SAMPLE_RATE)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var st := {"lp": 0.0}
	var dt := 1.0 / float(SAMPLE_RATE)
	for i in count:
		buf[i] = clampf(fn.call(i * dt, dt, st), -1.0, 1.0)
	return _make_wav(buf)
