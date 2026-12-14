class_name DynamicMusic
extends Node

const MIX_RATE := 22050
const BASE_BPM := 104.0
const LOOP_BEATS := 16.0  # 8 bars (2 beats per Phrygian riff step)

# Dark Phrygian bass riff frequencies (D1, Eb1, D1, C1, D1, F1, Eb1, C1)
const RIFF_HZ := [36.71, 38.89, 36.71, 32.70, 36.71, 43.65, 38.89, 32.70]

static var _cached_stems: Dictionary = {}

var target_intensity: float = 0.0
var _intensity: float = 0.0
var _headless: bool = false
var _rng: int = 0x3A91C2B7

var _p_low: AudioStreamPlayer
var _p_combat: AudioStreamPlayer
var _p_boss: AudioStreamPlayer


func _ready() -> void:
	_headless = (DisplayServer.get_name() == "headless")
	if _headless:
		return

	_ensure_stems_baked()
	var bus_name := "Music" if AudioServer.get_bus_index("Music") != -1 else "Master"

	_p_low = AudioStreamPlayer.new()
	_p_low.bus = bus_name
	_p_low.stream = _cached_stems["low"]
	_p_low.volume_db = -80.0
	add_child(_p_low)

	_p_combat = AudioStreamPlayer.new()
	_p_combat.bus = bus_name
	_p_combat.stream = _cached_stems["combat"]
	_p_combat.volume_db = -80.0
	add_child(_p_combat)

	_p_boss = AudioStreamPlayer.new()
	_p_boss.bus = bus_name
	_p_boss.stream = _cached_stems["boss"]
	_p_boss.volume_db = -80.0
	add_child(_p_boss)

	# Start all 3 stems in lockstep on Godot's native C++ audio thread
	_p_low.play()
	_p_combat.play()
	_p_boss.play()


func _nrand() -> float:
	_rng = ((_rng ^ ((_rng << 13) & 0x7FFFFFFF)) & 0x7FFFFFFF)
	_rng = (_rng ^ (_rng >> 17)) & 0x7FFFFFFF
	_rng = ((_rng ^ ((_rng << 5) & 0x7FFFFFFF)) & 0x7FFFFFFF)
	return (float(_rng & 0xFFFF) / 32767.5) - 1.0


func _process(delta: float) -> void:
	if _headless or _p_low == null:
		return

	_intensity = lerpf(_intensity, target_intensity, clampf(delta * 1.6, 0.0, 1.0))

	# Smoothly crossfade stems based on combat intensity; zero per-sample GDScript loops
	var low_gain := clampf(_intensity * 1.15, 0.0, 1.0)
	var combat_gain := clampf((_intensity - 0.18) / 0.65, 0.0, 1.0)
	var boss_gain := clampf((_intensity - 0.62) / 0.35, 0.0, 1.0)

	_p_low.volume_db = -80.0 if low_gain < 0.01 else linear_to_db(low_gain * 0.28)
	_p_combat.volume_db = -80.0 if combat_gain < 0.01 else linear_to_db(combat_gain * 0.30)
	_p_boss.volume_db = -80.0 if boss_gain < 0.01 else linear_to_db(boss_gain * 0.28)

	# Subtle synchronized tempo lift as combat escalates (all 3 players stay phase-locked)
	var pitch := lerpf(0.88, 1.16, _intensity)
	_p_low.pitch_scale = pitch
	_p_combat.pitch_scale = pitch
	_p_boss.pitch_scale = pitch


func _ensure_stems_baked() -> void:
	if not _cached_stems.is_empty():
		return

	var beat_len := 60.0 / BASE_BPM
	var loop_dur := LOOP_BEATS * beat_len
	var count := int(roundf(loop_dur * float(MIX_RATE)))
	var dt := 1.0 / float(MIX_RATE)

	var buf_low := PackedFloat32Array()
	var buf_combat := PackedFloat32Array()
	var buf_boss := PackedFloat32Array()
	buf_low.resize(count)
	buf_combat.resize(count)
	buf_boss.resize(count)

	var ph_bass := 0.0
	var ph_fifth := 0.0
	var ph_lead := 0.0

	for i in count:
		var t := float(i) * dt
		var beat_f := t / beat_len
		var step_idx := int(floor(beat_f * 0.5)) % RIFF_HZ.size()
		var beat_phase := fmod(beat_f, 1.0)
		var sub_phase := fmod(beat_f * 2.0, 1.0)

		var root_hz: float = RIFF_HZ[step_idx]
		ph_bass = fmod(ph_bass + TAU * root_hz * dt, TAU)
		ph_fifth = fmod(ph_fifth + TAU * (root_hz * 1.498) * dt, TAU)
		ph_lead = fmod(ph_lead + TAU * (root_hz * 4.0) * dt, TAU)

		# Smooth 8ms loop-boundary crossfade envelope at very start/end to prevent any click
		var edge := 1.0
		if i < 180:
			edge = float(i) / 180.0
		elif i > count - 180:
			edge = float(count - i) / 180.0

		# Stem 1: Dark Phrygian low-brass / cello harmonic riff
		var brass := (sin(ph_bass) * 0.60 + sin(ph_bass * 2.0) * 0.28 + sin(ph_fifth) * 0.25) * 0.42
		buf_low[i] = tanh(brass * 1.2) * 0.72 * edge

		# Stem 2: War-drum kick on every beat
		var drum := sin(beat_phase * TAU * (75.0 * exp(-beat_phase * 10.0))) * exp(-beat_phase * 14.0) * 0.78
		buf_combat[i] = tanh(drum * 1.25) * 0.78 * edge

		# Stem 3: Double-time boss tom + ominous lead pulse
		var tom := (sin(sub_phase * TAU * 110.0) * 0.35 + _nrand() * 0.14) * exp(-sub_phase * 22.0) * 0.85
		var lead := sin(ph_lead) * (0.5 + 0.5 * sin(t * TAU * 0.75)) * 0.22
		buf_boss[i] = tanh((tom + lead) * 1.25) * 0.72 * edge

	_cached_stems["low"] = _make_loop_wav(buf_low)
	_cached_stems["combat"] = _make_loop_wav(buf_combat)
	_cached_stems["boss"] = _make_loop_wav(buf_boss)


func _make_loop_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = samples.size()
	wav.data = data
	return wav
