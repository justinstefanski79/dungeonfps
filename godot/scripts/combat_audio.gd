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
	"player_hurt": 3,
	"player_dash": 3,
	"reload_start": 3,
	"reload_done": 3,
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

# Curated open-source SFX mappings (Freedoom BSD-3-Clause + Kenney Impact Sounds CC0).
# Multi-file arrays randomly pick a variation per trigger (avoiding back-to-back repeats).
const EXTERNAL_SFX := {
	# Weapons & reloads
	"shotgun_blast": ["fd_dsdshtgn.wav"],
	"revolver_shot": ["fd_dspistol.wav"],
	"machinegun_shot": ["fd_dsshotgn.wav"],
	"crossbow_twang": ["fd_dsclaw.wav"],
	"mortar_launch": ["fd_dsrlaunc.wav"],
	"mortar_explode": ["fd_dsrxplod.wav", "fd_dsbarexp.wav"],
	"astral_cast": ["fd_dsbfg.wav"],
	"astral_chain": ["fd_dsplasma.wav"],
	"mace_swing": ["fd_dsskeswg.wav"],
	"mace_hit": [
		"kenney_impact_metal_heavy_000.ogg",
		"kenney_impact_metal_heavy_001.ogg",
		"kenney_impact_metal_heavy_002.ogg",
	],
	"reload_start": ["fd_dsdbopn.wav"],
	"reload_done": ["fd_dsdbload.wav", "fd_dssgcock.wav"],
	# Enemies & bosses
	"skel_rattle": ["fd_dsskeact.wav"],
	"brute_roar": ["fd_dskntsit.wav", "fd_dsbrssit.wav"],
	"hound_snarl": ["fd_dssgtsit.wav", "fd_dsdmact.wav"],
	"imp_screech": ["fd_dsbgsit1.wav", "fd_dsbgsit2.wav"],
	"boss_roar": ["fd_dscybsit.wav", "fd_dsbossit.wav"],
	"enemy_hit": [
		"kenney_impact_punch_medium_000.ogg",
		"kenney_impact_punch_medium_001.ogg",
		"kenney_impact_punch_medium_002.ogg",
	],
	"headshot_crunch": [
		"kenney_impact_mining_000.ogg",
		"kenney_impact_mining_001.ogg",
		"kenney_impact_mining_002.ogg",
	],
	"enemy_death": ["fd_dsbgdth1.wav", "fd_dskntdth.wav"],
	"death_explode": ["fd_dsslop.wav"],
	"death_burn": ["fd_dsflame.wav"],
	"death_melt": ["fd_dsfirxpl.wav"],
	"death_shatter": [
		"kenney_impact_glass_medium_000.ogg",
		"kenney_impact_glass_medium_001.ogg",
		"kenney_impact_glass_medium_002.ogg",
	],
	# Player, world & UI
	"player_hurt": ["fd_dsplpain.wav"],
	"pickup_chime": ["fd_dsitemup.wav"],
	"key_chime": ["fd_dsgetpow.wav"],
	"weapon_unlock": ["fd_dswpnup.wav"],
	"gate_locked": ["fd_dsnoway.wav"],
	"urn_shatter": [
		"kenney_impact_glass_heavy_000.ogg",
		"kenney_impact_glass_heavy_001.ogg",
		"kenney_impact_glass_heavy_002.ogg",
	],
	"spike_trap": [
		"kenney_impact_metal_medium_000.ogg",
		"kenney_impact_metal_medium_001.ogg",
		"kenney_impact_metal_medium_002.ogg",
	],
}

# Per-cue mix trim (dB) applied when playing external recordings so levels stay balanced
const EXTERNAL_GAIN_DB := {
	"shotgun_blast": -1.5,
	"machinegun_shot": -3.5,
	"revolver_shot": -1.0,
	"astral_cast": -2.0,
	"mortar_explode": -1.5,
	"mace_hit": 1.5,
	"enemy_hit": 1.5,
	"headshot_crunch": 2.0,
	"urn_shatter": 1.0,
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

	if _cached_streams.is_empty():
		_bake_all_samples()
		_cached_streams = _streams
	else:
		_streams = _cached_streams

	_ensure_external_loaded()
	_external = _cached_external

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


func play_3d(sname: String, pos: Vector3, pitch_jitter: float = 0.10, vol_db: float = -1.0) -> void:
	if _headless or (not _streams.has(sname) and not _external.has(sname)):
		return
	# Cull distant off-screen 3D sounds beyond attenuation range so they don't steal voices
	var vp := get_viewport()
	if vp != null:
		var cam := vp.get_camera_3d()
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
	var p := _players_3d[slot]
	_prio_3d[slot] = prio
	_start_3d[slot] = now_ms
	p.global_position = pos
	p.stream = stream
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	p.volume_db = minf(vol_db + trim_db, 1.5)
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


func _bake_all_samples() -> void:
	# 1. Mace swing (low whoosh + iron ring)
	_streams["mace_swing"] = _bake_sample(0.24, func(t: float, _dt: float, st: Dictionary) -> float:
		var env: float = sin(minf(1.0, t / 0.24) * PI)
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.08 + 0.12 * env)
		return (float(st.lp) * 0.7 + sin(t * TAU * (210.0 - t * 280.0)) * 0.22) * env * 0.78
	)

	# 2. Mace impact (heavy bone/iron crunch)
	_streams["mace_hit"] = _bake_sample(0.26, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.28)
		var thud: float = sin(t * TAU * (135.0 * exp(-t * 14.0))) * exp(-t * 18.0)
		var clang: float = (sin(t * TAU * 740.0) + 0.5 * sin(t * TAU * 1190.0)) * exp(-t * 28.0) * 0.35
		return (thud * 0.85 + float(st.lp) * exp(-t * 22.0) * 0.65 + clang) * 0.92
	)

	# 3. Twin-barrel shotgun blast (punchy sub + crack + tail)
	_streams["shotgun_blast"] = _bake_sample(0.52, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.18)
		var crack: float = n * exp(-t * 36.0) * 0.85
		var boom: float = sin(t * TAU * (95.0 * exp(-t * 7.5))) * exp(-t * 9.5) * 0.90
		var tail: float = float(st.lp) * exp(-t * 6.2) * 0.62
		return tanh((crack + boom + tail) * 1.4) * 0.95
	)

	# 4. Hellfire crossbow twang + sizzle
	_streams["crossbow_twang"] = _bake_sample(0.22, func(t: float, _dt: float, _st: Dictionary) -> float:
		var n: float = _nrand()
		var string_s: float = sin(t * TAU * (340.0 - t * 420.0)) * exp(-t * 22.0) * 0.65
		var click: float = n * exp(-t * 65.0) * 0.55
		var ember: float = n * exp(-t * 14.0) * 0.25
		return (string_s + click + ember) * 0.88
	)

	# 5. Arcane mortar launch (deep pneumatic thump + arcane sweep)
	_streams["mortar_launch"] = _bake_sample(0.42, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.10)
		var thump: float = sin(t * TAU * (110.0 * exp(-t * 5.0))) * exp(-t * 8.0) * 0.85
		var chime: float = sin(t * TAU * (320.0 + t * 520.0)) * exp(-t * 9.0) * 0.32
		return tanh((thump + float(st.lp) * exp(-t * 10.0) * 0.5 + chime) * 1.2) * 0.90
	)

	# 6. Mortar / fireball explosion
	_streams["mortar_explode"] = _bake_sample(0.72, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.09)
		var sub: float = sin(t * TAU * (62.0 * exp(-t * 3.5))) * exp(-t * 4.2) * 0.95
		var blast: float = (float(st.lp) * 0.85 + n * 0.35 * exp(-t * 14.0)) * exp(-t * 3.8)
		return tanh((sub + blast) * 1.6) * 0.96
	)

	# 7. Enemy vocals & telegraphs (dual-formant synthesis)
	_streams["skel_rattle"] = _bake_sample(0.28, func(t: float, _dt: float, st: Dictionary) -> float:
		var pulse: float = 0.5 + 0.5 * sin(t * TAU * 32.0)
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.38)
		var clack: float = sin(t * TAU * 920.0) * exp(-fmod(t, 0.065) * 45.0) * 0.45
		return (float(st.lp) * pulse * 0.5 + clack) * exp(-t * 6.0) * 0.85
	)

	_streams["brute_roar"] = _bake_sample(0.55, func(t: float, _dt: float, _st: Dictionary) -> float:
		var f0: float = 68.0 - t * 18.0
		var saw: float = fmod(t * f0, 1.0) * 2.0 - 1.0
		var form: float = sin(t * TAU * 280.0) * 0.5 + sin(t * TAU * 560.0) * 0.35
		var env: float = sin(minf(1.0, t / 0.55) * PI)
		return tanh((saw * 0.65 + form * saw * 0.7 + _nrand() * 0.25) * 1.5) * env * 0.85
	)

	_streams["hound_snarl"] = _bake_sample(0.32, func(t: float, _dt: float, _st: Dictionary) -> float:
		var f0: float = 155.0 + sin(t * TAU * 24.0) * 25.0
		var saw: float = fmod(t * f0, 1.0) * 2.0 - 1.0
		var env: float = sin(minf(1.0, t / 0.32) * PI)
		return tanh((saw * 0.7 + _nrand() * 0.4) * 1.4) * env * 0.82
	)

	_streams["imp_screech"] = _bake_sample(0.36, func(t: float, _dt: float, _st: Dictionary) -> float:
		var f0: float = 540.0 + sin(t * TAU * 18.0) * 90.0 - t * 380.0
		var env: float = sin(minf(1.0, t / 0.36) * PI)
		return (sin(t * TAU * f0) * 0.55 + sin(t * TAU * f0 * 1.52) * 0.35 + _nrand() * 0.18) * env * 0.78
	)

	_streams["boss_roar"] = _bake_sample(0.85, func(t: float, _dt: float, _st: Dictionary) -> float:
		var f0: float = 52.0 - t * 12.0
		var saw: float = fmod(t * f0, 1.0) * 2.0 - 1.0
		var sub: float = sin(t * TAU * 42.0) * 0.6
		var form: float = sin(t * TAU * 220.0) * saw * 0.75
		var env: float = sin(minf(1.0, t / 0.85) * PI)
		return tanh((saw * 0.6 + sub + form + _nrand() * 0.32) * 1.7) * env * 0.95
	)

	# 8. Hit / Death / Player / Pickups
	_streams["enemy_hit"] = _bake_sample(0.14, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.32)
		return (float(st.lp) * 0.8 + sin(t * TAU * 240.0) * 0.35) * exp(-t * 28.0) * 0.85
	)

	_streams["enemy_death"] = _bake_sample(0.42, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.20)
		var drop: float = sin(t * TAU * (190.0 * exp(-t * 4.5))) * exp(-t * 6.5) * 0.75
		return (drop + float(st.lp) * exp(-t * 9.0) * 0.6) * 0.88
	)

	_streams["player_hurt"] = _bake_sample(0.24, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.16)
		var thud: float = sin(t * TAU * (115.0 * exp(-t * 8.0))) * exp(-t * 12.0)
		return (thud * 0.85 + float(st.lp) * exp(-t * 16.0) * 0.55) * 0.90
	)

	_streams["player_dash"] = _bake_sample(0.18, func(t: float, _dt: float, st: Dictionary) -> float:
		var env: float = sin(minf(1.0, t / 0.18) * PI)
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.14)
		return float(st.lp) * env * 0.72
	)

	_streams["lava_sizzle"] = _bake_sample(0.26, func(t: float, _dt: float, _st: Dictionary) -> float:
		var n: float = _nrand()
		return n * exp(-t * 10.0) * 0.55
	)

	_streams["pickup_chime"] = _bake_sample(0.32, func(t: float, _dt: float, _st: Dictionary) -> float:
		var f: float = 587.33 if t < 0.11 else 880.0
		return (sin(t * TAU * f) * 0.55 + sin(t * TAU * f * 2.0) * 0.2) * exp(-t * 8.5) * 0.75
	)

	_streams["key_chime"] = _bake_sample(0.58, func(t: float, _dt: float, _st: Dictionary) -> float:
		var f: float = 523.25 if t < 0.14 else (659.25 if t < 0.28 else 1046.5)
		return (sin(t * TAU * f) * 0.55 + sin(t * TAU * f * 1.5) * 0.25) * exp(-t * 4.5) * 0.82
	)

	_streams["gate_locked"] = _bake_sample(0.24, func(t: float, _dt: float, _st: Dictionary) -> float:
		return (sin(t * TAU * 150.0) + 0.5 * sin(t * TAU * 215.0)) * exp(-t * 16.0) * 0.75
	)

	_streams["headshot_crunch"] = _bake_sample(0.20, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.48)
		var ping: float = (sin(t * TAU * 1380.0) + 0.5 * sin(t * TAU * 2070.0)) * exp(-t * 24.0) * 0.42
		var crack: float = float(st.lp) * exp(-t * 32.0) * 0.85
		return (crack + ping) * 0.92
	)

	_streams["urn_shatter"] = _bake_sample(0.36, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.45)
		var clink: float = (sin(t * TAU * 1620.0) + sin(t * TAU * 2410.0) * 0.6) * exp(-t * 16.0) * 0.35
		return (float(st.lp) * exp(-t * 14.0) * 0.75 + clink) * 0.85
	)

	_streams["spike_trap"] = _bake_sample(0.28, func(t: float, _dt: float, _st: Dictionary) -> float:
		var n: float = _nrand()
		var clang: float = (sin(t * TAU * 540.0) + 0.6 * sin(t * TAU * 1120.0)) * exp(-t * 18.0) * 0.55
		return (clang + n * exp(-t * 38.0) * 0.45) * 0.88
	)

	# 9. Flashy randomized enemy death SFX
	_streams["death_explode"] = _bake_sample(0.58, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.14)
		var sub: float = sin(t * TAU * (78.0 * exp(-t * 5.2))) * exp(-t * 5.8) * 0.95
		var crunch: float = n * exp(-t * 24.0) * 0.85
		var debris: float = float(st.lp) * exp(-t * 5.2) * 0.72
		return tanh((sub + crunch + debris) * 1.5) * 0.94
	)

	_streams["death_burn"] = _bake_sample(0.95, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.22)
		var whoosh: float = float(st.lp) * sin(minf(1.0, t / 0.35) * PI) * 0.75
		var crackle: float = (n if absf(n) > 0.72 else 0.0) * exp(-t * 2.4) * 0.68
		var hiss: float = n * 0.28 * exp(-t * 2.8)
		return tanh((whoosh + crackle + hiss) * 1.25) * 0.86
	)

	_streams["death_melt"] = _bake_sample(0.90, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.18)
		var bubble_f: float = 160.0 + 110.0 * sin(t * TAU * 9.5) + 75.0 * sin(t * TAU * 15.0)
		var squelch: float = sin(t * TAU * bubble_f) * (0.45 + 0.55 * sin(t * TAU * 11.0)) * exp(-t * 2.4) * 0.55
		var sizzle: float = (n * 0.35 + float(st.lp) * 0.45) * exp(-t * 2.1)
		return tanh((squelch + sizzle) * 1.3) * 0.84
	)

	_streams["death_shatter"] = _bake_sample(0.62, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.42)
		var chime: float = (sin(t * TAU * 1480.0) + 0.7 * sin(t * TAU * 2210.0) + 0.5 * sin(t * TAU * 3140.0)) * exp(-t * 7.5) * 0.42
		var crack: float = float(st.lp) * exp(-t * 16.0) * 0.78
		var sweep: float = sin(t * TAU * (620.0 - t * 480.0)) * exp(-t * 6.0) * 0.35
		return tanh((chime + crack + sweep) * 1.3) * 0.90
	)

	# 10. New Arsenal Weapons & Reload SFX
	_streams["revolver_shot"] = _bake_sample(0.32, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.25)
		var snap: float = n * exp(-t * 42.0) * 0.92
		var punch: float = sin(t * TAU * (195.0 * exp(-t * 16.0))) * exp(-t * 14.0) * 0.80
		var ring: float = sin(t * TAU * 1320.0) * exp(-t * 28.0) * 0.22
		var tail: float = float(st.lp) * exp(-t * 10.0) * 0.48
		return tanh((snap + punch + ring + tail) * 1.35) * 0.92
	)

	_streams["machinegun_shot"] = _bake_sample(0.14, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.32)
		var bark: float = n * exp(-t * 58.0) * 0.85
		var thump: float = sin(t * TAU * (160.0 * exp(-t * 24.0))) * exp(-t * 26.0) * 0.65
		var mech: float = sin(t * TAU * 920.0) * exp(-t * 45.0) * 0.24
		return tanh((bark + thump + mech + float(st.lp) * exp(-t * 22.0) * 0.35) * 1.3) * 0.84
	)

	_streams["astral_cast"] = _bake_sample(0.68, func(t: float, _dt: float, st: Dictionary) -> float:
		var n: float = _nrand()
		st.lp = lerpf(float(st.lp), n, 0.16)
		var bass: float = sin(t * TAU * (95.0 * exp(-t * 3.5))) * exp(-t * 4.2) * 0.82
		var shimmer: float = (sin(t * TAU * (520.0 + t * 380.0)) + 0.55 * sin(t * TAU * (1040.0 - t * 240.0))) * exp(-t * 4.8) * 0.42
		var whoosh: float = float(st.lp) * exp(-t * 5.0) * 0.45
		return tanh((bass + shimmer + whoosh) * 1.25) * 0.92
	)

	_streams["astral_chain"] = _bake_sample(0.28, func(t: float, _dt: float, _st: Dictionary) -> float:
		var n: float = _nrand()
		var zap: float = sin(t * TAU * (1680.0 + 420.0 * sin(t * TAU * 48.0))) * exp(-t * 14.0) * 0.45
		var crackle: float = (n if absf(n) > 0.55 else 0.0) * exp(-t * 12.0) * 0.65
		return tanh((zap + crackle) * 1.35) * 0.86
	)

	_streams["reload_start"] = _bake_sample(0.18, func(t: float, _dt: float, _st: Dictionary) -> float:
		var click1: float = (sin(t * TAU * 860.0) + 0.6 * sin(t * TAU * 1540.0)) * exp(-t * 48.0) * 0.55
		var slide: float = _nrand() * exp(-t * 24.0) * 0.35
		return (click1 + slide) * 0.85
	)

	_streams["reload_done"] = _bake_sample(0.24, func(t: float, _dt: float, _st: Dictionary) -> float:
		var c1: float = sin(t * TAU * 620.0) * exp(-t * 42.0) * 0.45
		var t2: float = maxf(0.0, t - 0.075)
		var c2: float = (sin(t2 * TAU * 980.0) + 0.5 * sin(t2 * TAU * 1720.0)) * exp(-t2 * 36.0) * (0.65 if t >= 0.075 else 0.0)
		var thud: float = sin(t2 * TAU * 150.0) * exp(-t2 * 30.0) * (0.50 if t >= 0.075 else 0.0)
		return (c1 + c2 + thud) * 0.88
	)

	_streams["weapon_unlock"] = _bake_sample(0.72, func(t: float, _dt: float, _st: Dictionary) -> float:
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
