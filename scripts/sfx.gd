extends Node
## Autoload "Sfx": recorded sound effects, world ambience and menu music (assets/audio, credited in credits.txt).
## play(name, world_pos) plays a one-shot, quieter the farther it is from the local player.

const DIR := "res://assets/audio/"
const POOL := 10
const HEAR_DISTANCE := 28.0
const ZOMBIE_HEAR := 20.0  # m: groans and footsteps of the dead carry no further
## One-shot sounds: sfx/<name>_1.ogg, _2 and so on; one of them is picked each time.
const EVENTS := ["step", "hit", "swing", "shot", "reload", "door", "locked", "glass", "pickup", "craft", "open",
	"eat", "drink", "fall", "hurt", "hurt_female", "groan", "engine", "horn", "thunder", "bow", "sling", "blow",
	"car_door", "engine_start", "engine_stop"]
## dB on top of the caller's: every file is recorded equally loud, and these set them apart.
const LEVEL := {"step": -9.0, "swing": -6.0, "reload": -5.0, "door": -3.0, "locked": -4.0, "pickup": -8.0,
	"craft": -6.0, "open": -6.0, "eat": -5.0, "drink": -4.0, "hurt": -4.0, "hurt_female": -4.0, "groan": -3.0,
	"car_door": -4.0, "engine_start": -6.0, "engine_stop": -5.0}
## Sounds with no recording of their own are another's at their own pitch: name -> [recordings, pitch]. The quiet
## weapons take their own the moment sfx/bow_1.ogg, sling_1.ogg or blow_1.ogg is there.
const ALIAS := {"shot_big": ["shot", 0.72], "shot_small": ["shot", 1.22], "bow": ["swing", 1.7], "sling": ["swing", 1.5],
	"blow": ["swing", 2.1], "bang": ["door", 0.6], "scratch": ["craft", 0.6]}
const MUFFLED := "Muffled"  # the bus of what comes from outside while the local player is indoors
const BEAT_RATE := 22050  # samples a second
const BEAT_SECONDS := 1.0  # from one heartbeat to the next
const QUIET := -80.0
const MENU_MUSIC_DB := -8.0

var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_i := 0
var _wind: AudioStreamPlayer
var _rain: AudioStreamPlayer
var _day: AudioStreamPlayer
var _night: AudioStreamPlayer
var _music: AudioStreamPlayer
var _heart: AudioStreamPlayer


func _ready() -> void:
	for sound: String in EVENTS:
		var variants: Array[AudioStream] = []
		while ResourceLoader.exists(DIR + "sfx/%s_%d.ogg" % [sound, variants.size() + 1]):
			variants.append(load(DIR + "sfx/%s_%d.ogg" % [sound, variants.size() + 1]))
		if variants.size() == 1:
			_streams[sound] = variants[0]
		elif not variants.is_empty():
			var pick := AudioStreamRandomizer.new()
			for v in variants:
				pick.add_stream(-1, v)
			_streams[sound] = pick
	(_streams["engine"] as AudioStreamOggVorbis).loop = true
	for sound: String in ["wind", "rain", "day", "night", "menu"]:
		var s: AudioStreamOggVorbis = load(DIR + ("music/" if sound == "menu" else "ambience/") + sound + ".ogg")
		s.loop = true
		_streams[sound] = s

	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	_wind = _looping("wind", "SFX", -30.0)
	_rain = _looping("rain", "SFX", QUIET)
	_day = _looping("day", "SFX", QUIET)
	_night = _looping("night", "SFX", QUIET)
	_music = _looping("menu", "Music", MENU_MUSIC_DB)
	for p in [_wind, _rain, _day, _night]:
		p.play()
	_heart = AudioStreamPlayer.new()
	_heart.bus = "SFX"
	_heart.stream = _beat()
	add_child(_heart)


## One heartbeat, two low thumps, looped. Made here: there is no recording of one.
func _beat() -> AudioStreamWAV:
	var data := PackedByteArray()
	var samples := int(BEAT_RATE * BEAT_SECONDS)
	data.resize(samples * 2)
	for i in samples:
		var v := 0.0
		for thump in [[0.0, 0.9], [0.28, 0.6]]:  # [start s, loudness]
			var t: float = float(i) / BEAT_RATE - thump[0]
			if t >= 0.0:
				v += thump[1] * sin(TAU * 55.0 * t) * exp(-t * 22.0) * minf(t * 200.0, 1.0)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = BEAT_RATE
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = samples
	wav.data = data
	return wav


func heartbeat(on: bool) -> void:
	if on != _heart.playing:
		if on:
			_heart.play()
		else:
			_heart.stop()


## Made at first use, when the SFX bus it feeds is there (settings.gd).
func _muffled_bus() -> String:
	if AudioServer.get_bus_index(MUFFLED) == -1:
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, MUFFLED)
		AudioServer.set_bus_send(idx, "SFX")
		AudioServer.add_bus_effect(idx, AudioEffectLowPassFilter.new())
	return MUFFLED


## The bus for a sound at `pos`: muffled if the local player is indoors and it is outside their building.
func bus_for(pos: Vector3) -> String:
	var lp := get_tree().get_first_node_in_group("local_player")
	var world := get_tree().current_scene
	if lp == null or world == null or not world.has_method("building_at"):
		return "SFX"
	var home: Rect2 = world.building_at(lp.position)
	if not home.has_area() or home.has_point(Vector2(pos.x, pos.z)):
		return "SFX"
	return _muffled_bus()


func _looping(sound: String, bus: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	p.stream = _streams[sound]
	p.volume_db = db
	add_child(p)
	return p


## The menu's music. It starts over only if it had stopped.
func menu_music(on: bool) -> void:
	if not on:
		_music.stop()
	elif not _music.playing:
		_music.play()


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
	var pitch := 1.0
	if ALIAS.has(sound) and not _streams.has(sound):
		pitch = float(ALIAS[sound][1])
		sound = ALIAS[sound][0]
	if not _streams.has(sound):
		return
	var db: float = base_db + LEVEL.get(sound, 0.0)
	if pos != Vector3.INF:
		db += volume_db_for(pos, hear)
	if db < -50.0:
		return
	var p := _pool[_pool_i]
	_pool_i = (_pool_i + 1) % POOL
	if pos != Vector3.INF:
		p.bus = bus_for(pos)
	elif sound == "thunder":
		p.bus = bus_for(Vector3.INF)  # the sky is outside
	else:
		p.bus = "SFX"
	p.stream = _streams[sound]
	p.volume_db = db
	p.pitch_scale = pitch * randf_range(0.92, 1.08)
	p.play()


## Called by the world each second: rain, birds by day and crickets by night follow the weather and the clock.
func set_ambience(raining: bool, daylight: float, indoors: bool = false) -> void:
	menu_music(false)
	var muffle := -10.0 if indoors else 0.0
	for p in [_wind, _rain, _day, _night]:
		p.bus = _muffled_bus() if indoors else "SFX"
	_fade(_rain, -14.0 + muffle if raining else QUIET)
	_fade(_day, QUIET if raining or daylight <= 0.5 else -20.0 + muffle)
	_fade(_night, QUIET if raining or daylight > 0.5 else -20.0 + muffle)
	_fade(_wind, -20.0 + (1.0 - daylight) * 6.0 + muffle * 0.5)


func _fade(p: AudioStreamPlayer, db: float) -> void:
	p.volume_db = lerpf(p.volume_db, db, 0.3)


## Out of a world, or dead: the music and the ambience go quiet at once.
func stop_ambience() -> void:
	menu_music(false)
	heartbeat(false)
	for p in [_wind, _rain, _day, _night]:
		p.volume_db = QUIET
