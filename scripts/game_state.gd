extends Node
## Autoload "GameState": world seed, day counter, time of day, weather, utilities. Host is the source of truth.

const HOUR_SECONDS := 30.0  # real seconds per in-game hour
const START_TIME := 8.0
const NIGHT_START := 20.0
const NIGHT_END := 6.0
const ZOMBIE_BASE := 3  # zombie cap on day 1 (daytime). Raise for normal play.
const ZOMBIE_PER_DAY := 1
const ZOMBIE_MAX := 40
const POWER_DAYS := 7  # the grid fails after this many days
const WATER_DAYS := 12  # the water supply fails after this many days

var world_seed := 0
var map_name := "town"  # folder under res://maps
var day := 1
var time := START_TIME
var weather := "clear"  # clear, rain, fog
var running := false
var _sync_timer := 0.0
var _weather_until := 10.0  # absolute game hour the next weather roll happens


func start_new(new_seed: int) -> void:
	world_seed = new_seed
	day = 1
	time = START_TIME
	weather = "clear"
	_weather_until = 10.0
	running = true


func stop() -> void:
	running = false


func is_night() -> bool:
	return time >= NIGHT_START or time < NIGHT_END


func abs_hours() -> float:
	return (day - 1) * 24.0 + time


func grid_power() -> bool:
	return day <= POWER_DAYS


func grid_water() -> bool:
	return day <= WATER_DAYS


## 0 at night, 1 at midday, smooth in between.
func daylight() -> float:
	var s := sin((time - 6.0) / 24.0 * TAU)
	return smoothstep(-0.2, 0.4, s)


## Outdoor temperature in degrees C.
func temperature() -> float:
	var t := 8.0 + 12.0 * daylight()
	if weather == "rain":
		t -= 5.0
	elif weather == "fog":
		t -= 2.0
	return t


func zombie_cap() -> int:
	var cap := ZOMBIE_BASE + (day - 1) * ZOMBIE_PER_DAY
	if is_night():
		cap = int(cap * 1.5)
	return mini(cap, ZOMBIE_MAX)


func clock_text() -> String:
	var h := int(time)
	var m := int((time - h) * 60.0)
	return "Day %d  %02d:%02d" % [day, h, m]


func _process(delta: float) -> void:
	if not running:
		return
	time += delta / HOUR_SECONDS
	if time >= 24.0:
		time -= 24.0
		day += 1
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		if abs_hours() >= _weather_until:
			_roll_weather()
		_sync_timer -= delta
		if _sync_timer <= 0.0:
			_sync_timer = 2.0
			_sync.rpc(day, time, weather)


func _roll_weather() -> void:
	var r := randf()
	weather = "clear" if r < 0.6 else ("rain" if r < 0.85 else "fog")
	_weather_until = abs_hours() + randf_range(3.0, 8.0)


@rpc("authority", "unreliable")
func _sync(d: int, t: float, w: String) -> void:
	day = d
	time = t
	weather = w
