extends Node
## Autoload "GameState": world seed, day counter, time of day, weather, utilities. Host is the source of truth.

const HOUR_SECONDS := 150.0  # real seconds per in-game hour
const START_TIME := 8.0
const NIGHT_START := 22.0
const NIGHT_END := 4.0
const TWILIGHT := 1.0  # game hours of dusk before the night and of dawn after it
const WET_HOURS := [3.0, 6.0]  # game hours a rain or storm spell lasts, shortest and longest
const ZOMBIE_BASE := 10  # zombie cap on day 1 (daytime), before Zones.MORE: 15
const ZOMBIE_PER_DAY := 1
const ZOMBIE_NIGHT_STEP := 0.05  # night N has this much more than its day, N - 1 times
const ZOMBIE_LIMIT := 40  # most zombies near players, on every difficulty and in high-value zones
const Zones := preload("res://scripts/zone_spawner.gd")
const POWER_DAYS := 7  # the grid fails after this many days
const WATER_DAYS := 6  # the water supply fails after this many days
## Summer weather: always warm to hot. Heat raises thirst, rain and storms fill barrels, a storm adds lightning.
const WEATHERS := ["clear", "overcast", "rain", "storm"]
## Chance of the next weather after each one (same order as WEATHERS).
const WEATHER_NEXT := {
	"clear": [0.55, 0.30, 0.13, 0.02],
	"overcast": [0.32, 0.32, 0.28, 0.08],
	"rain": [0.15, 0.35, 0.35, 0.15],
	"storm": [0.05, 0.35, 0.50, 0.10],
}
const WEATHER_TEMP := {"clear": 1.0, "overcast": -1.0, "rain": -4.0, "storm": -5.0}
const HEAT_FROM := 28.0  # degrees C above which the heat makes you thirstier

var world_seed := 0
var map_name := "town"  # folder under res://maps
var map_base := "res://maps"  # a test points this at maps of its own
var new_character: Dictionary = {}  # made in the menu before the world loaded; the host's player takes it
var day := 1
var time := START_TIME
var weather := "clear"  # one of WEATHERS
var running := false
var _sync_timer := 0.0
var weather_until := 10.0  # absolute game hour the next weather roll happens


func start_new(new_seed: int) -> void:
	world_seed = new_seed
	day = 1
	time = START_TIME
	weather = "clear"
	weather_until = 10.0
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


## 0 at night, 1 by day, smooth through dusk and dawn.
func daylight() -> float:
	return smoothstep(NIGHT_END, NIGHT_END + TWILIGHT, time) - smoothstep(NIGHT_START - TWILIGHT, NIGHT_START, time)


## Outdoor temperature in degrees C: warm nights, hot days, cooler in rain.
func temperature() -> float:
	var sun := smoothstep(-0.2, 0.4, sin((time - 6.0) / 24.0 * TAU))  # heat follows the sun's height
	return 25.0 + 8.0 * sun + float(WEATHER_TEMP.get(weather, 0.0))


## Thirst multiplier from the heat for someone out in the open (1.0 when it is not hot).
func heat_mult() -> float:
	return 1.0 + clampf((temperature() - HEAT_FROM) * 0.05, 0.0, 0.4)


## True when rain is falling.
func is_wet_weather() -> bool:
	return weather == "rain" or weather == "storm"


## The weather that follows `current` for a random value r in [0, 1).
static func next_weather(current: String, r: float) -> String:
	var row: Array = WEATHER_NEXT.get(current, WEATHER_NEXT["clear"])
	for i in WEATHERS.size():
		r -= float(row[i])
		if r < 0.0:
			return WEATHERS[i]
	return WEATHERS[0]


## The most zombies at once. `mult` is the difficulty's; ZOMBIE_LIMIT holds on every difficulty.
func zombie_cap(mult: float = 1.0) -> int:
	var night := is_night()
	var from := maxi(day - 1, 1) if night and time < NIGHT_END else day  # after midnight it is still that day's night
	var cap := float(ZOMBIE_BASE + (from - 1) * ZOMBIE_PER_DAY)
	if night:
		cap *= 1.0 + (from - 1) * ZOMBIE_NIGHT_STEP
	var more: float = Zones.MORE
	return mini(roundi(minf(cap, ZOMBIE_LIMIT / more) * mult * more), ZOMBIE_LIMIT)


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
		if abs_hours() >= weather_until:
			_roll_weather()
		_sync_timer -= delta
		if _sync_timer <= 0.0:
			_sync_timer = 2.0
			_sync.rpc(day, time, weather)


func _roll_weather() -> void:
	weather = next_weather(weather, randf())
	weather_until = abs_hours() + spell_hours(weather)


## Game hours a spell of `w` lasts.
static func spell_hours(w: String) -> float:
	return randf_range(WET_HOURS[0], WET_HOURS[1]) if w == "rain" or w == "storm" else randf_range(3.0, 8.0)


@rpc("authority", "unreliable")
func _sync(d: int, t: float, w: String) -> void:
	day = d
	time = t
	weather = w
