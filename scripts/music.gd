class_name Music
extends Node

# Score that builds with the round timer, not with scripted cues (GameSoul: Mood and sound).
# Five loops are synthesized at boot and always running; only their volumes move:
#   drone     - low industrial hum, always there
#   static    - radio static + distant drips, loudest when it is quiet
#   pulse     - slow industrial percussion, comes in as the round gets old
#   bass      - distorted bass ostinato, the middle of a fight
#   tension   - fast metal ticking, the last stretch / boss
# set_intensity(0..1) each frame; volumes ease toward their targets.

const RATE := 22050
const BPM := 96.0

var intensity: float = 0.0
var _players := {}
var _vol := {}

func _ready() -> void:
	var beat := 60.0 / BPM
	_add("drone", _drone(8.0))
	_add("static", _static(6.0))
	_add("pulse", _pulse(beat * 4.0, beat))
	_add("bass", _bass(beat * 4.0, beat))
	_add("tension", _tension(beat * 4.0, beat))

func _add(n: String, w: AudioStreamWAV) -> void:
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = int(w.data.size() / 2)
	var p := AudioStreamPlayer.new()
	p.stream = w
	p.volume_db = -80.0
	add_child(p)
	p.play()
	_players[n] = p
	_vol[n] = 0.0

func set_intensity(v: float) -> void:
	intensity = clampf(v, 0.0, 1.0)

func _process(delta: float) -> void:
	var i := intensity
	var target := {
		"drone": 0.55 + 0.2 * i,
		"static": clampf(0.5 - i * 1.4, 0.0, 0.5),
		"pulse": clampf((i - 0.2) / 0.3, 0.0, 1.0) * 0.8,
		"bass": clampf((i - 0.45) / 0.3, 0.0, 1.0) * 0.75,
		"tension": clampf((i - 0.75) / 0.2, 0.0, 1.0) * 0.6,
	}
	for k in _players.keys():
		_vol[k] = move_toward(_vol[k], target[k], delta * 0.35)
		(_players[k] as AudioStreamPlayer).volume_db = linear_to_db(maxf(_vol[k], 0.0001)) - 6.0

# ---------------------------------------------------------------- synthesis
func _wav(d: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(d.size() * 2)
	for i in d.size():
		bytes.encode_s16(i * 2, int(clampf(d[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = bytes
	return w

func _drone(dur: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var d := PackedFloat32Array()
	d.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / RATE
		# 41.25 Hz and its fifth, whole cycles per loop so it never clicks
		var s := sin(TAU * 41.25 * t) * 0.5 + sin(TAU * 61.875 * t) * 0.22 + sin(TAU * 82.5 * t) * 0.12
		s *= 0.75 + 0.25 * sin(TAU * t / dur)
		lp += ((randf() * 2.0 - 1.0) - lp) * 0.01
		d[i] = s * 0.45 + lp * 0.8
	return _wav(d)

func _static(dur: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var d := PackedFloat32Array()
	d.resize(n)
	var hp := 0.0
	var prev := 0.0
	var burst := 0.0
	for i in n:
		var t := float(i) / RATE
		var white := randf() * 2.0 - 1.0
		hp = white - prev
		prev = white
		# radio static comes in crackling bursts
		if randf() < 0.00012:
			burst = 1.0
		burst *= 0.99985
		var crack := (1.0 if randf() < 0.002 else 0.0) * (randf() * 2.0 - 1.0)
		d[i] = hp * 0.06 * (0.3 + burst) + crack * 0.25
		# two far-off drips per loop
		for dt in [1.3, 4.1]:
			var x: float = t - dt
			if x > 0.0 and x < 0.12:
				d[i] += sin(TAU * lerpf(1100.0, 500.0, x / 0.12) * x) * exp(-x * 40.0) * 0.18
	return _wav(d)

func _pulse(dur: float, beat: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var d := PackedFloat32Array()
	d.resize(n)
	for i in n:
		var t := float(i) / RATE
		var b := fmod(t, beat)
		var step := int(t / beat)
		# kick on every beat: pitched-down thump
		var kick := sin(TAU * (55.0 * b + 300.0 * (1.0 - exp(-b * 30.0)) / 30.0)) * exp(-b * 9.0)
		# metal clank on beats 2 and 4
		var clank := 0.0
		if step % 2 == 1:
			clank = (sin(TAU * 410.0 * b) * 0.5 + sin(TAU * 637.0 * b) * 0.4 + (randf() * 2.0 - 1.0) * 0.3) * exp(-b * 14.0)
		d[i] = kick * 0.85 + clank * 0.35
	return _wav(d)

func _bass(dur: float, beat: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var d := PackedFloat32Array()
	d.resize(n)
	var notes := [41.2, 41.2, 49.0, 43.65]     # E1 E1 G1 F1
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		var step := int(t / (beat * 0.5)) % 8
		var f: float = notes[step / 2]
		ph += TAU * f / RATE
		var e := fmod(t, beat * 0.5)
		var saw := fmod(ph / TAU, 1.0) * 2.0 - 1.0
		var s := clampf((saw + sin(ph) * 0.6) * 2.4, -1.0, 1.0)   # distortion
		d[i] = s * (0.35 + 0.65 * exp(-e * 6.0)) * 0.42
	return _wav(d)

func _tension(dur: float, beat: float) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var d := PackedFloat32Array()
	d.resize(n)
	var sixteenth := beat * 0.25
	for i in n:
		var t := float(i) / RATE
		var e := fmod(t, sixteenth)
		var accent := 1.0 if int(t / sixteenth) % 4 == 0 else 0.55
		var tick := ((randf() * 2.0 - 1.0) * 0.6 + sin(TAU * 2600.0 * e) * 0.4) * exp(-e * 90.0) * accent
		var stringpad := sin(TAU * 164.8 * t + sin(TAU * 5.0 * t) * 0.4) * 0.12
		d[i] = tick * 0.5 + stringpad
	return _wav(d)
