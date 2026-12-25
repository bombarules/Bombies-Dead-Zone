class_name Sfx
extends Node

# Procedural sound: every effect is synthesized at boot into AudioStreamWAV
# (no audio files). A small pool of players lets effects overlap.

const MIX_RATE := 22050

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []

func _ready() -> void:
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)
	_streams["shot"] = _noise_burst(0.14, 0.9, 1800.0)
	_streams["shotgun"] = _noise_burst(0.22, 1.0, 900.0)
	_streams["boom"] = _tone(90.0, 38.0, 0.8, 0.9, true)
	_streams["groan"] = _tone(110.0, 62.0, 0.7, 0.5, false)
	_streams["hit"] = _tone(1400.0, 900.0, 0.06, 0.35, false)
	_streams["hurt"] = _tone(220.0, 140.0, 0.25, 0.6, false)
	_streams["reload"] = _tone(700.0, 500.0, 0.08, 0.3, false)
	_streams["beep"] = _tone(1200.0, 1200.0, 0.09, 0.3, false)
	_streams["splash"] = _noise_burst(0.25, 0.4, 500.0)
	_streams["sting"] = _tone(55.0, 55.0, 1.2, 0.7, true)
	_streams["drip"] = _tone(900.0, 300.0, 0.12, 0.25, false)
	_streams["trap"] = _tone(300.0, 900.0, 0.18, 0.4, false)
	_streams["spit"] = _wet(0.32, 0.6)
	_streams["scream"] = _shriek(1.3, 0.7)
	_streams["roar"] = _roar(1.1, 0.9)
	_streams["door"] = _tone(70.0, 40.0, 1.0, 0.9, true)
	_streams["swap"] = _tone(500.0, 800.0, 0.12, 0.3, false)
	_streams["shotgun_pump"] = _tone(380.0, 260.0, 0.12, 0.35, true)
	_streams["rifle"] = _crack(0.2, 0.95, 0.35)
	_streams["pistol"] = _crack(0.12, 0.8, 0.65)
	_streams["spray"] = _hiss(0.18, 0.35)
	_streams["slash"] = _whoosh(0.22, 0.55)
	_streams["alarm"] = _siren(1.6, 0.45)
	_streams["crack"] = _crack(0.5, 0.8, 0.15)

func play(name: String, volume_db: float = 0.0) -> void:
	var s: AudioStreamWAV = _streams.get(name, null)
	if s == null:
		return
	for p in _players:
		if not p.playing:
			p.stream = s
			p.volume_db = volume_db
			p.play()
			return
	# All busy: steal the first player.
	_players[0].stream = s
	_players[0].volume_db = volume_db
	_players[0].play()

func _make_stream(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		var v := int(clampf(samples[i], -1.0, 1.0) * 32767.0)
		bytes.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = MIX_RATE
	w.stereo = false
	w.data = bytes
	return w

# Decaying white noise, roughly low-passed by averaging neighbours.
func _noise_burst(dur: float, vol: float, _cutoff: float) -> AudioStreamWAV:
	var n := int(MIX_RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var prev := 0.0
	for i in n:
		var t := float(i) / float(n)
		var env := (1.0 - t) * (1.0 - t)
		var white := randf() * 2.0 - 1.0
		prev = prev * 0.55 + white * 0.45
		samples[i] = prev * env * vol
	return _make_stream(samples)

# Sine / square-ish tone sweeping from f0 to f1 with exponential decay.
func _tone(f0: float, f1: float, dur: float, vol: float, low: bool) -> AudioStreamWAV:
	var n := int(MIX_RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / float(n)
		var f := lerpf(f0, f1, t)
		phase += TAU * f / float(MIX_RATE)
		var env := exp(-3.5 * t)
		var s := sin(phase)
		if low:
			# Add a little square edge for industrial weight.
			s = s * 0.7 + (1.0 if sin(phase) > 0.0 else -1.0) * 0.3
		samples[i] = s * env * vol
	return _make_stream(samples)

# Gunshot crack: sharp transient + body thump; tone 0..1 = deep .. snappy.
func _crack(dur: float, vol: float, tone: float) -> AudioStreamWAV:
	var n := int(MIX_RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var lp := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / float(n)
		lp += ((randf() * 2.0 - 1.0) - lp) * (0.25 + 0.6 * tone)
		ph += TAU * lerpf(160.0 + 120.0 * tone, 50.0, t) / float(MIX_RATE)
		var env := exp(-9.0 * t) if t > 0.004 else t / 0.004
		samples[i] = clampf((lp * 1.1 + sin(ph) * 0.6 * (1.0 - t)) * env * vol * 1.3, -1.0, 1.0)
	return _make_stream(samples)

# Acid sprayer: pressurised hiss.
func _hiss(dur: float, vol: float) -> AudioStreamWAV:
	var n := int(MIX_RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var prev := 0.0
	for i in n:
		var t := float(i) / float(n)
		var white := randf() * 2.0 - 1.0
		var hp := white - prev
		prev = white
		samples[i] = hp * 0.5 * sin(t * PI) * vol
	return _make_stream(samples)

# Machete: rising-then-falling filtered noise sweep.
func _whoosh(dur: float, vol: float) -> AudioStreamWAV:
	var n := int(MIX_RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / float(n)
		var k := 0.05 + 0.5 * sin(t * PI)
		lp += ((randf() * 2.0 - 1.0) - lp) * k
		samples[i] = lp * sin(t * PI) * vol * 1.5
	return _make_stream(samples)

# Car alarm: two-tone wail.
func _siren(dur: float, vol: float) -> AudioStreamWAV:
	var n := int(MIX_RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / float(n)
		var f := 750.0 if int(t * 8.0) % 2 == 0 else 1050.0
		ph += TAU * f / float(MIX_RATE)
		var s := 1.0 if sin(ph) > 0.0 else -1.0
		samples[i] = s * 0.5 * vol * minf(1.0, (1.0 - t) * 10.0)
	return _make_stream(samples)

# Wet gob: filtered noise with a falling pitch bend.
func _wet(dur: float, vol: float) -> AudioStreamWAV:
	var n := int(MIX_RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var lp := 0.0
	var ph := 0.0
	for i in n:
		var t := float(i) / float(n)
		lp += ((randf() * 2.0 - 1.0) - lp) * (0.35 - 0.3 * t)
		ph += TAU * lerpf(220.0, 90.0, t) / float(MIX_RATE)
		samples[i] = (lp * 0.8 + sin(ph) * 0.4) * (1.0 - t) * vol
	return _make_stream(samples)

# Screamer: detuned, wavering shriek.
func _shriek(dur: float, vol: float) -> AudioStreamWAV:
	var n := int(MIX_RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var p1 := 0.0
	var p2 := 0.0
	for i in n:
		var t := float(i) / float(n)
		var f := 900.0 + 260.0 * sin(t * 40.0) - 300.0 * t
		p1 += TAU * f / float(MIX_RATE)
		p2 += TAU * f * 1.51 / float(MIX_RATE)
		var env := minf(t * 12.0, 1.0) * (1.0 - t)
		var s := sin(p1) * 0.5 + sin(p2) * 0.3 + (randf() * 2.0 - 1.0) * 0.25
		samples[i] = clampf(s * 1.6, -1.0, 1.0) * env * vol
	return _make_stream(samples)

# Boss: distorted low growl.
func _roar(dur: float, vol: float) -> AudioStreamWAV:
	var n := int(MIX_RATE * dur)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var ph := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / float(n)
		ph += TAU * (70.0 + 25.0 * sin(t * 18.0)) / float(MIX_RATE)
		lp += ((randf() * 2.0 - 1.0) - lp) * 0.08
		var s := sin(ph) + 0.6 * sin(ph * 2.03) + lp * 2.0
		samples[i] = clampf(s * 1.8, -1.0, 1.0) * minf(t * 8.0, 1.0) * (1.0 - t * 0.7) * vol
	return _make_stream(samples)
