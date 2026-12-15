class_name DynamicMusic
extends Node

const MIX_RATE := 22050
const BASE_BPM := 104.0
const LOOP_BEATS := 32.0  # 8 full 4/4 bars (~18.46s seamless harmonic loop, fixed pitch!)

# 8-bar D-Phrygian chord progression (4 beats per chord):
# Dm -> Eb -> Cm -> Dm | Gm -> Eb -> A7(b9) -> Dm
const CHORD_ROOTS := [73.42, 77.78, 65.41, 73.42, 98.00, 77.78, 55.00, 73.42] # D2, Eb2, C2, D2, G2, Eb2, A1, D2
const CHORD_THIRDS := [87.31, 98.00, 77.78, 87.31, 116.54, 98.00, 69.30, 87.31] # F2, G2, Eb2, F2, Bb2, G2, C#2, F2
const CHORD_FIFTHS := [110.00, 116.54, 98.00, 110.00, 146.83, 116.54, 82.41, 110.00] # A2, Bb2, G2, A2, D3, Bb2, E2, A2

# Haunting 16th-note Phrygian boss arpeggio scale (D4, Eb4, F4, G4, A4, Bb4, A4, F4)
const ARP_HZ := [293.66, 311.13, 349.23, 392.00, 440.00, 466.16, 440.00, 349.23]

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

	# Start all 3 stems in sample-accurate lockstep at fixed musical pitch (zero detuning!)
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

	_intensity = lerpf(_intensity, target_intensity, clampf(delta * 1.4, 0.0, 1.0))

	# Smooth vertical stem layering: subtle dark pad even at low tension, combat groove kicks in cleanly
	var low_gain := clampf(0.18 + _intensity * 0.90, 0.0, 1.0)
	var combat_gain := clampf((_intensity - 0.16) / 0.58, 0.0, 1.0)
	var boss_gain := clampf((_intensity - 0.58) / 0.36, 0.0, 1.0)

	_p_low.volume_db = -80.0 if low_gain < 0.01 else linear_to_db(low_gain * 0.25)
	_p_combat.volume_db = -80.0 if combat_gain < 0.01 else linear_to_db(combat_gain * 0.30)
	_p_boss.volume_db = -80.0 if boss_gain < 0.01 else linear_to_db(boss_gain * 0.27)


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

	var ph_sub := 0.0
	var ph_root := 0.0
	var ph_third := 0.0
	var ph_fifth := 0.0
	var ph_chug := 0.0
	var ph_arp := 0.0
	var ph_brass := 0.0
	var lp_pad := 0.0
	var lp_chug := 0.0
	var hp_snare := 0.0
	var prev_n := 0.0

	for i in count:
		var t := float(i) * dt
		var beat_f := t / beat_len
		var bar_idx := int(floor(beat_f * 0.25)) % CHORD_ROOTS.size()
		var beat_in_bar := int(floor(beat_f)) % 4
		var beat_phase := fmod(beat_f, 1.0)
		var eighth_phase := fmod(beat_f * 2.0, 1.0)
		var sixteenth_idx := int(floor(beat_f * 4.0))
		var sixteenth_phase := fmod(beat_f * 4.0, 1.0)

		var root_hz: float = CHORD_ROOTS[bar_idx]
		var third_hz: float = CHORD_THIRDS[bar_idx]
		var fifth_hz: float = CHORD_FIFTHS[bar_idx]
		var arp_hz: float = ARP_HZ[sixteenth_idx % ARP_HZ.size()]
		if bar_idx == 6:
			# Tension lift on A7(b9) turnaround bar
			arp_hz *= 1.0595

		ph_sub = fmod(ph_sub + TAU * (root_hz * 0.5) * dt, TAU)
		ph_root = fmod(ph_root + TAU * root_hz * dt, TAU)
		ph_third = fmod(ph_third + TAU * (third_hz * 2.0) * dt, TAU)
		ph_fifth = fmod(ph_fifth + TAU * (fifth_hz * 2.0) * dt, TAU)
		ph_chug = fmod(ph_chug + TAU * root_hz * dt, TAU)
		ph_arp = fmod(ph_arp + TAU * arp_hz * dt, TAU)
		ph_brass = fmod(ph_brass + TAU * (root_hz * 2.0) * dt, TAU)

		# Smooth 20ms loop-boundary crossfade envelope
		var edge := 1.0
		if i < 440:
			edge = float(i) / 440.0
		elif i > count - 440:
			edge = float(count - i) / 440.0

		var noise := _nrand()
		hp_snare = noise - prev_n * 0.88
		prev_n = noise

		# --- Stem 1 (Low / Exploration): Warm filtered dark gothic choir-pad + deep sub pulse ---
		var chord_raw := (
			sin(ph_sub) * 0.48
			+ sin(ph_root) * 0.30
			+ (sin(ph_third) * 0.22 + sin(ph_third * 1.003) * 0.16)
			+ (sin(ph_fifth) * 0.22 + sin(ph_fifth * 0.997) * 0.16)
		)
		var swell := 0.72 + 0.28 * sin(t * TAU / (beat_len * 8.0))
		lp_pad += 0.065 * (chord_raw * swell - lp_pad)
		buf_low[i] = tanh(lp_pad * 1.15) * 0.74 * edge

		# --- Stem 2 (Combat): Driving kick + industrial metallic snare + palm-muted 8th bass chug ---
		var kick_hit := (beat_in_bar == 0 or beat_in_bar == 2)
		var kick_sync := (beat_in_bar == 3 and beat_phase >= 0.5)
		var k_t := beat_phase if kick_hit else (beat_phase - 0.5 if kick_sync else 1.0)
		var kick := 0.0
		if k_t < 0.45:
			kick = sin(k_t * TAU * (48.0 + 95.0 * exp(-k_t * 18.0))) * exp(-k_t * 14.0) * 0.82

		var snare := 0.0
		if beat_in_bar == 1 or beat_in_bar == 3:
			var s_body := sin(beat_phase * TAU * 185.0) * exp(-beat_phase * 24.0) * 0.35
			var s_snap := hp_snare * exp(-beat_phase * 16.0) * 0.52
			var s_metal := sin(beat_phase * TAU * 540.0) * exp(-beat_phase * 28.0) * 0.18
			snare = s_body + s_snap + s_metal

		# Saw-like muted bass chug on 8th notes
		var saw_c := (ph_chug / PI) - 1.0
		var chug_env := exp(-eighth_phase * 8.5)
		lp_chug += 0.14 * (saw_c * chug_env - lp_chug)
		buf_combat[i] = tanh((kick + snare * 0.78 + lp_chug * 0.46) * 1.18) * 0.78 * edge

		# --- Stem 3 (Boss): Double-time rolling taiko/hat + Phrygian 16th arpeggio + brass swell ---
		var hat := hp_snare * exp(-sixteenth_phase * 36.0) * (0.28 if (sixteenth_idx % 2 == 0) else 0.16)
		var taiko := sin(eighth_phase * TAU * (78.0 * exp(-eighth_phase * 9.0))) * exp(-eighth_phase * 15.0) * 0.42
		var arp_env := exp(-sixteenth_phase * 11.0)
		var arp := (sin(ph_arp) * 0.65 + sin(ph_arp * 2.0) * 0.25) * arp_env * 0.34
		var brass := (sin(ph_brass) + sin(ph_brass * 1.5) * 0.5 + sin(ph_brass * 2.0) * 0.3) * 0.16 * (0.55 + 0.45 * sin(beat_f * PI * 0.5))
		buf_boss[i] = tanh((hat + taiko + arp + brass) * 1.15) * 0.74 * edge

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
