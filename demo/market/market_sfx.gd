class_name MarketSfx
extends Node
## Small sound effects synthesized at startup, so the demo ships no audio files.

const RATE := 22050

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var muted := false


func _ready() -> void:
	_streams["coin"] = _make(0.32, _coin)
	_streams["pop"] = _make(0.12, _pop)
	_streams["stamp"] = _make(0.35, _stamp)
	_streams["anvil"] = _make(0.7, _anvil)
	_streams["chime"] = _make(0.9, _chime)
	_streams["whoosh"] = _make(0.3, _whoosh)
	_streams["tick"] = _make(0.04, _tick)
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.volume_db = -8.0
		add_child(p)
		_players.append(p)


func play(sound: String, pitch: float = 1.0, volume_db: float = -8.0) -> void:
	if muted or not _streams.has(sound):
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[sound]
	p.pitch_scale = pitch
	p.volume_db = volume_db
	p.play()


func _make(seconds: float, voice: Callable) -> AudioStreamWAV:
	var n := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in n:
		var t := float(i) / RATE
		var v: float = clampf(voice.call(t, rng), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 30000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	return s


static func _env(t: float, attack: float, decay: float) -> float:
	return minf(t / attack, 1.0) * exp(-t / decay)


func _coin(t: float, _rng: RandomNumberGenerator) -> float:
	var f := 1760.0 if t < 0.07 else 2637.0
	var local := t if t < 0.07 else t - 0.07
	return 0.5 * sin(TAU * f * t) * _env(local, 0.002, 0.08) + 0.2 * sin(TAU * f * 2.01 * t) * _env(local, 0.002, 0.04)


func _pop(t: float, _rng: RandomNumberGenerator) -> float:
	var f := 520.0 + 900.0 * t / 0.12
	return 0.45 * sin(TAU * f * t) * _env(t, 0.003, 0.04)


func _stamp(t: float, rng: RandomNumberGenerator) -> float:
	return 0.8 * sin(TAU * (95.0 - 40.0 * t) * t) * _env(t, 0.002, 0.09) + 0.35 * rng.randf_range(-1, 1) * _env(t, 0.001, 0.02)


func _anvil(t: float, rng: RandomNumberGenerator) -> float:
	var ring := 0.35 * sin(TAU * 1240.0 * t) + 0.25 * sin(TAU * 1872.0 * t) + 0.15 * sin(TAU * 2950.0 * t)
	return ring * _env(t, 0.001, 0.22) + 0.4 * rng.randf_range(-1, 1) * _env(t, 0.001, 0.012)


func _chime(t: float, _rng: RandomNumberGenerator) -> float:
	var v := 0.0
	var notes := [523.25, 659.25, 783.99, 1046.5]
	for k in notes.size():
		var start := k * 0.09
		if t >= start:
			v += 0.22 * sin(TAU * notes[k] * (t - start)) * _env(t - start, 0.003, 0.35)
	return v


func _whoosh(t: float, rng: RandomNumberGenerator) -> float:
	var shape := sin(PI * t / 0.3)
	return 0.25 * rng.randf_range(-1, 1) * shape * shape


func _tick(t: float, _rng: RandomNumberGenerator) -> float:
	return 0.25 * sin(TAU * 1400.0 * t) * _env(t, 0.001, 0.01)
