class_name AmbientAudio
extends Node

const AMBIENT_RATE := 22050
const SFX_RATE := 44100
const SFX_BASE := "res://assets/audio/sfx/"

const EXTERNAL_FOOTSTEPS := [
	"kenney_footstep_concrete_000.ogg",
	"kenney_footstep_concrete_001.ogg",
	"kenney_footstep_concrete_002.ogg",
	"kenney_footstep_concrete_003.ogg",
	"kenney_footstep_concrete_004.ogg",
]
const EXTERNAL_STONE_GRIND := "fd_dsstnmov.wav"

static var _buses_configured: bool = false
static var _cached_streams: Dictionary = {}
static var _external_footsteps: Array[AudioStream] = []
static var _external_stone_grind: AudioStream = null
static var _external_loaded: bool = false

var _amb_player: AudioStreamPlayer
var _drip_player: AudioStreamPlayer
var _step_player: AudioStreamPlayer
var _gate_player: AudioStreamPlayer
var _last_step_idx: int = -1

var _drip_timer: float = 3.2
var _rng: int = 0x51A7C0DE
var _headless: bool = false


func _ready() -> void:
	# Skip audio thread setup cleanly in headless verification mode
	_headless = (DisplayServer.get_name() == "headless")
	if _headless:
		return

	_ensure_audio_buses()
	_ensure_streams_baked()
	_ensure_external_loaded()

	_amb_player = AudioStreamPlayer.new()
	_amb_player.bus = "Ambient"
	var is_fac := DungeonBuilder.is_level_facility(MenuUI.floor_depth)
	_amb_player.stream = _cached_streams["facility_hum" if is_fac else "cavern_loop"]
	_amb_player.volume_db = -10.5 if is_fac else -8.0
	add_child(_amb_player)
	_amb_player.play()

	_drip_player = AudioStreamPlayer.new()
	_drip_player.bus = "Ambient"
	_drip_player.stream = _cached_streams["drip"]
	_drip_player.volume_db = -11.0
	add_child(_drip_player)

	_step_player = AudioStreamPlayer.new()
	_step_player.bus = "SFX"
	_step_player.stream = _cached_streams["footstep"]
	_step_player.volume_db = -4.0
	add_child(_step_player)

	_gate_player = AudioStreamPlayer.new()
	_gate_player.bus = "SFX"
	_gate_player.stream = _cached_streams["stone_grind"]
	_gate_player.volume_db = -3.0
	add_child(_gate_player)


static func _ensure_audio_buses() -> void:
	if _buses_configured:
		return
	_buses_configured = true

	# Master bus (0): Dynamics protection (Compressor + Limiter) so heavy combat
	# never clips, distorts, or trips PipeWire/PulseAudio output protection.
	while AudioServer.get_bus_effect_count(0) > 0:
		AudioServer.remove_bus_effect(0, 0)

	var comp := AudioEffectCompressor.new()
	comp.threshold = -8.0
	comp.ratio = 4.0
	comp.attack_us = 1000.0
	comp.release_ms = 120.0
	comp.gain = 0.0
	AudioServer.add_bus_effect(0, comp)

	if ClassDB.class_exists("AudioEffectHardLimiter"):
		var hlim: AudioEffect = ClassDB.instantiate("AudioEffectHardLimiter")
		hlim.set("ceiling_db", -0.8)
		AudioServer.add_bus_effect(0, hlim)
	elif ClassDB.class_exists("AudioEffectLimiter"):
		var lim: AudioEffect = ClassDB.instantiate("AudioEffectLimiter")
		lim.set("ceiling_db", -0.8)
		AudioServer.add_bus_effect(0, lim)

	# Dedicated SFX bus with vaulted stone-hall reverb (added once, never stacked on reload)
	if AudioServer.get_bus_index("SFX") == -1:
		var sfx_idx := AudioServer.bus_count
		AudioServer.add_bus(sfx_idx)
		AudioServer.set_bus_name(sfx_idx, "SFX")
		AudioServer.set_bus_send(sfx_idx, "Master")
		var reverb := AudioEffectReverb.new()
		reverb.room_size = 0.78
		reverb.damping = 0.48
		reverb.spread = 0.80
		reverb.wet = 0.22
		reverb.dry = 0.90
		AudioServer.add_bus_effect(sfx_idx, reverb)

	# Dedicated Ambient bus (dry stereo drone + subtle hall tail)
	if AudioServer.get_bus_index("Ambient") == -1:
		var amb_idx := AudioServer.bus_count
		AudioServer.add_bus(amb_idx)
		AudioServer.set_bus_name(amb_idx, "Ambient")
		AudioServer.set_bus_send(amb_idx, "Master")

	# Dedicated Music bus (clean, no cavern reverb muddying drums)
	if AudioServer.get_bus_index("Music") == -1:
		var mus_idx := AudioServer.bus_count
		AudioServer.add_bus(mus_idx)
		AudioServer.set_bus_name(mus_idx, "Music")
		AudioServer.set_bus_send(mus_idx, "Master")


static func _ensure_external_loaded() -> void:
	if _external_loaded:
		return
	_external_loaded = true
	for fname in EXTERNAL_FOOTSTEPS:
		var path: String = SFX_BASE + String(fname)
		if ResourceLoader.exists(path):
			var s := load(path) as AudioStream
			if s != null:
				_external_footsteps.append(s)
	var gate_path: String = SFX_BASE + EXTERNAL_STONE_GRIND
	if ResourceLoader.exists(gate_path):
		_external_stone_grind = load(gate_path) as AudioStream


func play_footstep() -> void:
	if _headless or _step_player == null:
		return
	if not _external_footsteps.is_empty():
		var idx: int = randi() % _external_footsteps.size()
		if _external_footsteps.size() > 1 and idx == _last_step_idx:
			idx = (idx + 1) % _external_footsteps.size()
		_last_step_idx = idx
		_step_player.stream = _external_footsteps[idx]
		_step_player.volume_db = -3.0
		_step_player.pitch_scale = randf_range(0.92, 1.08)
	else:
		_step_player.stream = _cached_streams["footstep"]
		_step_player.volume_db = -4.0
		_step_player.pitch_scale = randf_range(0.86, 1.15)
	_step_player.play()


func play_stone_grind() -> void:
	if _headless or _gate_player == null:
		return
	if _external_stone_grind != null:
		_gate_player.stream = _external_stone_grind
		_gate_player.volume_db = -2.5
	else:
		_gate_player.stream = _cached_streams["stone_grind"]
		_gate_player.volume_db = -3.0
	_gate_player.pitch_scale = randf_range(0.95, 1.05)
	_gate_player.play()


func _next_noise() -> float:
	_rng = ((_rng ^ ((_rng << 13) & 0x7FFFFFFF)) & 0x7FFFFFFF)
	_rng = (_rng ^ (_rng >> 17)) & 0x7FFFFFFF
	_rng = ((_rng ^ ((_rng << 5) & 0x7FFFFFFF)) & 0x7FFFFFFF)
	return (float(_rng & 0xFFFF) / 32767.5) - 1.0


func _process(delta: float) -> void:
	if _headless or _drip_player == null:
		return
	if DungeonBuilder.is_level_facility(MenuUI.floor_depth):
		return
	_drip_timer -= delta
	if _drip_timer <= 0.0:
		_drip_timer = randf_range(3.2, 8.5)
		_drip_player.pitch_scale = randf_range(0.78, 1.38)
		_drip_player.volume_db = randf_range(-14.0, -9.5)
		_drip_player.play()


func _ensure_streams_baked() -> void:
	if not _cached_streams.is_empty():
		return
	_cached_streams["cavern_loop"] = _bake_cavern_loop(6.0)
	_cached_streams["facility_hum"] = _bake_facility_hum(6.0)
	_cached_streams["drip"] = _bake_drip()
	_cached_streams["footstep"] = _bake_footstep()
	_cached_streams["stone_grind"] = _bake_stone_grind()


func _bake_facility_hum(duration: float) -> AudioStreamWAV:
	# Seamless stereo HVAC airflow + subtle 60/120 Hz fluorescent ballast hum
	var count := int(duration * AMBIENT_RATE)
	var fade := int(0.35 * AMBIENT_RATE)
	var total := count + fade
	var dt := 1.0 / float(AMBIENT_RATE)
	var f60 := roundf(60.0 * duration) / duration
	var f120 := roundf(120.0 * duration) / duration

	var buf_l := PackedFloat32Array()
	var buf_r := PackedFloat32Array()
	buf_l.resize(total)
	buf_r.resize(total)

	var bl := 0.0
	var br := 0.0
	for i in total:
		var t := float(i) * dt
		bl = clampf(bl * 0.96 + _next_noise() * 0.045, -0.7, 0.7)
		br = clampf(br * 0.96 + _next_noise() * 0.045, -0.7, 0.7)
		var hum := (sin(t * TAU * f60) * 0.018 + sin(t * TAU * f120) * 0.008)
		buf_l[i] = clampf(bl * 0.095 + hum, -1.0, 1.0)
		buf_r[i] = clampf(br * 0.095 + hum, -1.0, 1.0)

	for i in fade:
		var w := float(i) / float(fade)
		buf_l[i] = buf_l[i] * w + buf_l[count + i] * (1.0 - w)
		buf_r[i] = buf_r[i] * w + buf_r[count + i] * (1.0 - w)

	var data := PackedByteArray()
	data.resize(count * 4)
	for i in count:
		data.encode_s16(i * 4, int(clampf(buf_l[i], -1.0, 1.0) * 32767.0))
		data.encode_s16(i * 4 + 2, int(clampf(buf_r[i], -1.0, 1.0) * 32767.0))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = AMBIENT_RATE
	wav.stereo = true
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	wav.data = data
	return wav


func _bake_cavern_loop(duration: float) -> AudioStreamWAV:
	# Seamless stereo brown-noise cavern air + 49/73.4 Hz sub-drone with crossfade wrap
	var count := int(duration * AMBIENT_RATE)
	var fade := int(0.40 * AMBIENT_RATE)
	var total := count + fade
	var dt := 1.0 / float(AMBIENT_RATE)

	# Snap drone frequencies to exact integer cycles over `duration` so loop seam is phase-continuous
	var f1 := roundf(49.0 * duration) / duration
	var f2 := roundf(73.4 * duration) / duration

	var buf_l := PackedFloat32Array()
	var buf_r := PackedFloat32Array()
	buf_l.resize(total)
	buf_r.resize(total)

	var bl := 0.0
	var br := 0.0
	for i in total:
		var t := float(i) * dt
		bl = clampf(bl * 0.986 + _next_noise() * 0.055, -0.8, 0.8)
		br = clampf(br * 0.986 + _next_noise() * 0.055, -0.8, 0.8)
		var drone := (sin(t * TAU * f1) + 0.5 * sin(t * TAU * f2)) * 0.028
		buf_l[i] = clampf(bl * 0.14 + drone, -1.0, 1.0)
		buf_r[i] = clampf(br * 0.14 + drone, -1.0, 1.0)

	# Overlap-add tail onto head for click-free seamless looping
	for i in fade:
		var w := float(i) / float(fade)
		buf_l[i] = buf_l[i] * w + buf_l[count + i] * (1.0 - w)
		buf_r[i] = buf_r[i] * w + buf_r[count + i] * (1.0 - w)

	var data := PackedByteArray()
	data.resize(count * 4)
	for i in count:
		data.encode_s16(i * 4, int(clampf(buf_l[i], -1.0, 1.0) * 32767.0))
		data.encode_s16(i * 4 + 2, int(clampf(buf_r[i], -1.0, 1.0) * 32767.0))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = AMBIENT_RATE
	wav.stereo = true
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	wav.data = data
	return wav


func _bake_mono_wav(samples: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav


func _bake_drip() -> AudioStreamWAV:
	var count := int(0.085 * SFX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var dt := 1.0 / float(SFX_RATE)
	var ph := 0.0
	for i in count:
		var t := float(i) * dt
		ph += TAU * 1220.0 * (1.0 + t * 7.5) * dt
		buf[i] = sin(ph) * exp(-t * 52.0) * 0.45
	return _bake_mono_wav(buf, SFX_RATE)


func _bake_footstep() -> AudioStreamWAV:
	var count := int(0.095 * SFX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var dt := 1.0 / float(SFX_RATE)
	var lp := 0.0
	for i in count:
		var t := float(i) * dt
		var n := _next_noise()
		lp += 0.14 * (n - lp)
		buf[i] = clampf(lp * exp(-t * 46.0) * 0.72 + n * exp(-t * 95.0) * 0.12, -1.0, 1.0)
	return _bake_mono_wav(buf, SFX_RATE)


func _bake_stone_grind() -> AudioStreamWAV:
	var count := int(1.10 * SFX_RATE)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var dt := 1.0 / float(SFX_RATE)
	var lp := 0.0
	for i in count:
		var t := float(i) * dt
		var n := _next_noise()
		lp += 0.05 * (n - lp)
		var env := sin((t / 1.10) * PI)
		buf[i] = clampf((lp * 0.85 + sin(t * TAU * 56.0) * 0.25) * env * 0.55, -1.0, 1.0)
	return _bake_mono_wav(buf, SFX_RATE)
