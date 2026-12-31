extends Node
## Autoload "Sfx": procedurally generated sound effects and ambience (no audio files needed).
## play(name, world_pos) plays a one-shot, quieter the farther it is from the local player.

const RATE := 22050
const POOL := 10
const HEAR_DISTANCE := 28.0

var _streams := {}
var _rng := RandomNumberGenerator.new()
var _pool: Array[AudioStreamPlayer] = []
var _pool_i := 0
var _wind: AudioStreamPlayer
var _rain: AudioStreamPlayer


func _ready() -> void:
	_rng.seed = 12345  # generated sounds identical on every run; the global RNG is left alone
	_streams["step"] = _noise(0.07, 18.0, 0.25, 0.5)
	_streams["hit"] = _noise(0.16, 14.0, 0.5, 0.9)
	_streams["swing"] = _noise(0.12, 8.0, 0.1, 0.35)
	_streams["shot"] = _noise(0.35, 7.0, 0.9, 1.0)
	_streams["door"] = _thud(0.25, 70.0, 12.0)
	_streams["pickup"] = _tone(0.12, 660.0, 880.0, 10.0)
	_streams["craft"] = _tone(0.16, 440.0, 660.0, 8.0)
	_streams["groan"] = _groan(0.9)
	_streams["hurt"] = _tone(0.25, 300.0, 120.0, 6.0)
	_streams["engine"] = _engine(0.5)
	_streams["horn"] = _horn(0.6)
	_streams["wind"] = _loop_noise(2.0, 0.08)
	_streams["rain"] = _loop_noise(2.0, 0.5)
	_streams["thunder"] = _noise(1.8, 2.2, 0.85, 0.9)
	_streams["reload"] = _noise(0.12, 16.0, 0.7, 0.5)  # new sounds go last: each is generated from the same random run
	_streams["locked"] = _thud(0.18, 180.0, 9.0)
	_streams["glass"] = _noise(0.45, 9.0, 1.0, 0.8)

	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	_wind = AudioStreamPlayer.new()
	_wind.bus = "SFX"
	_wind.stream = _streams["wind"]
	_wind.volume_db = -30.0
	add_child(_wind)
	_rain = AudioStreamPlayer.new()
	_rain.bus = "SFX"
	_rain.stream = _streams["rain"]
	_rain.volume_db = -80.0
	add_child(_rain)
	_wind.play()
	_rain.play()


func stream(sound: String) -> AudioStream:
	return _streams.get(sound)


## Volume (dB) for a sound at world_pos, relative to the local player. -80 = inaudible.
func volume_db_for(pos: Vector3, hear: float = HEAR_DISTANCE) -> float:
	var lp := get_tree().get_first_node_in_group("local_player")
	if lp == null:
		return -6.0
	var d: float = lp.global_position.distance_to(pos)
	if d >= hear:
		return -80.0
	return linear_to_db(1.0 - d / hear)


func play(sound: String, pos: Vector3 = Vector3.INF, base_db: float = 0.0, hear: float = HEAR_DISTANCE) -> void:
	if not _streams.has(sound):
		return
	var db := base_db
	if pos != Vector3.INF:
		db += volume_db_for(pos, hear)
	if db < -50.0:
		return
	var p := _pool[_pool_i]
	_pool_i = (_pool_i + 1) % POOL
	p.stream = _streams[sound]
	p.volume_db = db
	p.pitch_scale = randf_range(0.92, 1.08)
	p.play()


## Called by the world each second: rain loop follows the weather.
func set_ambience(raining: bool, daylight: float, indoors: bool = false) -> void:
	_rain.volume_db = lerpf(_rain.volume_db, (-24.0 if indoors else -14.0) if raining else -80.0, 0.3)
	_wind.volume_db = lerpf(_wind.volume_db, -34.0 + (1.0 - daylight) * 6.0, 0.3)


## Out of a world: rain and wind must not go on in the menu.
func stop_ambience() -> void:
	_rain.volume_db = -80.0
	_wind.volume_db = -30.0


# ---------------------------------------------------------------- synthesis

func _make(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


## Noise burst with exponential decay. `smooth` 0..1 (higher = less smoothing = brighter), `gain` volume.
func _noise(length: float, decay: float, smooth: float, gain: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var prev := 0.0
	for i in n:
		var t := float(i) / n
		prev = lerpf(prev, _rng.randf_range(-1.0, 1.0), smooth)
		s[i] = prev * exp(-decay * t) * gain
	return _make(s)


func _thud(length: float, freq: float, decay: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		s[i] = (sin(TAU * freq * t) * 0.8 + _rng.randf_range(-0.2, 0.2)) * exp(-decay * t * 4.0)
	return _make(s)


func _tone(length: float, f0: float, f1: float, decay: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / n
		phase += TAU * lerpf(f0, f1, t) / RATE
		s[i] = sin(phase) * exp(-decay * t) * 0.6
	return _make(s)


func _groan(length: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / n
		var f := 90.0 + 25.0 * sin(t * 9.0) - 30.0 * t
		phase += TAU * f / RATE
		var saw := fmod(phase / TAU, 1.0) * 2.0 - 1.0
		s[i] = (saw * 0.45 + _rng.randf_range(-0.12, 0.12)) * sin(t * PI)
	return _make(s)


func _engine(length: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	# Period fits the buffer exactly so the loop is seamless.
	var cycles := 24.0
	for i in n:
		var t := float(i) / n
		var ph := TAU * cycles * t
		s[i] = (sin(ph) * 0.4 + sin(ph * 2.0) * 0.25 + sin(ph * 3.0) * 0.1) * 0.7
	return _make(s, true)


## Two-tone car horn (a major third), a little rough, with a short attack and release.
func _horn(length: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var env := minf(1.0, t / 0.02) * minf(1.0, (length - t) / 0.06)
		var a := signf(sin(TAU * 392.0 * t)) * 0.5 + sin(TAU * 392.0 * t) * 0.3
		var b := signf(sin(TAU * 494.0 * t)) * 0.5 + sin(TAU * 494.0 * t) * 0.3
		s[i] = (a + b) * 0.35 * env
	return _make(s)


func _loop_noise(length: float, bright: float) -> AudioStreamWAV:
	var n := int(length * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var prev := 0.0
	for i in n:
		prev = lerpf(prev, _rng.randf_range(-1.0, 1.0), bright)
		s[i] = prev * 0.5
	# Cross-fade the end into the start so the loop does not click.
	var fade := int(RATE * 0.1)
	for i in fade:
		var k := float(i) / fade
		s[n - fade + i] = lerpf(s[n - fade + i], s[i], k)
	return _make(s, true)
