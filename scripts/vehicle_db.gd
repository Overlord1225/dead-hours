extends RefCounted
## Vehicle types as plain data (no autoload references, so map tools and tests can read it).
## Units: metres, seconds, litres, kg. A vehicle faces +Z. The driver sits on the left (+X).
## `size` is the collision box (width, height, length). `seat_pos` are local positions, seat 0 is the driver.
## `open`: the seats are open, so riders can be seen (jeepney, tricycle).
## `class`: the row of VehicleSim.GROUND that says how fast it goes off the road ("car" if absent).
## `crash`: scales the damage of a crash (1.0 if absent).
## `roll_limit`: how hard a turn or side hit must be to flip it (1.0 = the sedan, lower flips more easily).

const TYPES := {
	"sedan": {
		"name": "Sedan", "seats": 4, "max_fuel": 50.0, "burn_100m": 0.45, "idle_burn": 0.004,
		"max_speed": 15.0, "reverse_speed": 4.5, "accel": 7.5, "turn": 1.9, "drag": 2.5,
		"open": false, "hp": 100.0, "trunk_kg": 40.0, "mass": 1.0, "roll_limit": 1.0,
		"noise_idle": 14.0, "noise_full": 55.0, "size": Vector3(1.8, 1.3, 4.4),
		"seat_pos": [Vector3(0.45, 0.9, 0.5), Vector3(-0.45, 0.9, 0.5), Vector3(0.45, 0.9, -0.7), Vector3(-0.45, 0.9, -0.7)],
	},
	"pickup": {
		"class": "pickup", "name": "Pickup", "seats": 3, "max_fuel": 70.0, "burn_100m": 0.6, "idle_burn": 0.005,
		"max_speed": 13.5, "reverse_speed": 4.0, "accel": 6.5, "turn": 1.6, "drag": 2.5,
		"open": false, "hp": 140.0, "trunk_kg": 120.0, "mass": 1.4, "roll_limit": 0.7,
		"noise_idle": 16.0, "noise_full": 58.0, "size": Vector3(1.9, 1.5, 5.0),
		"seat_pos": [Vector3(0.55, 1.0, 0.9), Vector3(0.0, 1.0, 0.9), Vector3(-0.55, 1.0, 0.9)],
	},
	"jeepney": {
		"name": "Jeepney", "seats": 8, "max_fuel": 80.0, "burn_100m": 0.8, "idle_burn": 0.006,
		"max_speed": 11.0, "reverse_speed": 3.5, "accel": 4.5, "turn": 1.25, "drag": 2.2,
		"open": true, "hp": 200.0, "trunk_kg": 60.0, "mass": 2.2, "roll_limit": 0.8,
		"noise_idle": 20.0, "noise_full": 70.0, "size": Vector3(2.0, 2.1, 6.2),
		"seat_pos": [Vector3(0.5, 1.05, 1.9), Vector3(-0.5, 1.05, 1.9),
			Vector3(0.75, 0.9, 0.6), Vector3(0.75, 0.9, -0.4), Vector3(0.75, 0.9, -1.4),
			Vector3(-0.75, 0.9, 0.6), Vector3(-0.75, 0.9, -0.4), Vector3(-0.75, 0.9, -1.4)],
	},
	"tricycle": {
		"name": "Tricycle", "seats": 2, "max_fuel": 20.0, "burn_100m": 0.25, "idle_burn": 0.002,
		"max_speed": 8.5, "reverse_speed": 2.5, "accel": 4.5, "turn": 2.4, "drag": 2.8,
		"open": true, "hp": 60.0, "trunk_kg": 0.0, "mass": 0.5, "roll_limit": 0.5,
		"noise_idle": 12.0, "noise_full": 45.0, "size": Vector3(1.6, 1.4, 3.0),
		"seat_pos": [Vector3(0.0, 1.0, 0.4), Vector3(-0.85, 0.75, -0.2)],
	},
	"van": {
		"name": "Van", "seats": 5, "max_fuel": 65.0, "burn_100m": 0.65, "idle_burn": 0.005,
		"max_speed": 12.5, "reverse_speed": 4.0, "accel": 5.5, "turn": 1.5, "drag": 2.4,
		"open": false, "hp": 160.0, "trunk_kg": 150.0, "mass": 1.8, "roll_limit": 0.9,
		"noise_idle": 16.0, "noise_full": 58.0, "size": Vector3(2.0, 2.1, 5.2),
		"seat_pos": [Vector3(0.5, 1.1, 1.3), Vector3(-0.5, 1.1, 1.3), Vector3(0.5, 1.1, 0.0), Vector3(-0.5, 1.1, 0.0),
			Vector3(0.0, 1.1, -1.3)],
	},
	"motorcycle": {
		"class": "motorcycle", "name": "Motorcycle", "seats": 2, "max_fuel": 15.0, "burn_100m": 0.2, "idle_burn": 0.0015,
		"max_speed": 15.0, "reverse_speed": 1.5, "accel": 7.0, "turn": 2.5, "drag": 2.5,
		"open": true, "hp": 70.0, "trunk_kg": 5.0, "mass": 0.4, "crash": 0.5, "roll_limit": 0.8,
		"noise_idle": 12.0, "noise_full": 50.0, "size": Vector3(0.8, 1.2, 2.0),
		"seat_pos": [Vector3(0.0, 0.95, -0.15), Vector3(0.0, 1.0, -0.6)],
	},
	"quad": {
		"class": "quad", "name": "Quad", "seats": 2, "max_fuel": 18.0, "burn_100m": 0.35, "idle_burn": 0.003,
		"max_speed": 11.0, "reverse_speed": 3.5, "accel": 6.0, "turn": 2.2, "drag": 3.0,
		"open": true, "hp": 100.0, "trunk_kg": 20.0, "mass": 0.6, "roll_limit": 0.85,
		"noise_idle": 18.0, "noise_full": 66.0, "size": Vector3(1.2, 1.2, 2.0),
		"seat_pos": [Vector3(0.0, 1.0, -0.15), Vector3(0.0, 1.05, -0.65)],
	},
	"jeep": {
		"class": "jeep", "name": "4x4 jeep", "seats": 4, "max_fuel": 60.0, "burn_100m": 0.85, "idle_burn": 0.007,
		"max_speed": 13.0, "reverse_speed": 4.0, "accel": 6.0, "turn": 1.75, "drag": 2.6,
		"open": true, "hp": 190.0, "trunk_kg": 80.0, "mass": 1.6, "roll_limit": 0.75,
		"noise_idle": 18.0, "noise_full": 64.0, "size": Vector3(1.7, 1.7, 3.8),
		"seat_pos": [Vector3(0.4, 1.05, 0.0), Vector3(-0.4, 1.05, 0.0), Vector3(0.4, 1.05, -1.0), Vector3(-0.4, 1.05, -1.0)],
	},
}

const DEFAULT_TYPE := "sedan"

## Spawn weights per district (the districts of tools/author_city.py). Wrecks use the highway row.
const SPAWN_WEIGHTS := {
	"housing": {"sedan": 5.0, "tricycle": 3.0, "pickup": 1.5, "van": 0.5},
	"cbd": {"sedan": 3.0, "jeepney": 3.0, "van": 2.0, "tricycle": 1.0},
	"market": {"jeepney": 4.0, "tricycle": 3.0, "van": 2.0, "sedan": 1.0},
	"civic": {"sedan": 4.0, "van": 2.0, "pickup": 2.0, "jeepney": 1.0},
	"informal": {"tricycle": 5.0, "sedan": 1.0},
	"port": {"pickup": 4.0, "van": 3.0, "sedan": 1.0},
	"outskirts": {"pickup": 3.0, "sedan": 3.0, "tricycle": 2.0},
	"highway": {"sedan": 3.0, "pickup": 2.0, "van": 2.0, "jeepney": 1.0},
	# Hagdang Ulap
	"mountain_home": {"motorcycle": 8.0, "pickup": 1.0, "tricycle": 1.0},
	"mountain_town": {"motorcycle": 3.0, "tricycle": 3.0, "jeepney": 2.0, "sedan": 1.0, "van": 1.0},
	"mountain_station": {"jeep": 4.0, "quad": 3.0, "pickup": 2.0, "motorcycle": 1.0},
	"mountain_road": {"motorcycle": 4.0, "pickup": 2.0, "jeepney": 1.0, "van": 1.0, "sedan": 1.0},
}

## Fuel in the whole City, in litres, and how it is split. Nothing replenishes. Tuned after playtests.
const CITY_FUEL_TOTAL := 1600.0
const FUEL_SHARE_PUMPS := 0.60
const FUEL_SHARE_CARS := 0.25
const FUEL_SHARE_CANS := 0.15


static func has_type(type: String) -> bool:
	return TYPES.has(type)


## Stats of a type; an unknown type gives the default one.
static func stats(type: String) -> Dictionary:
	return TYPES.get(type, TYPES[DEFAULT_TYPE])


## Picks a type from a weight table (district name) with a random value `r` in [0, 1).
static func pick_type(district: String, r: float) -> String:
	var w: Dictionary = SPAWN_WEIGHTS.get(district, SPAWN_WEIGHTS["housing"])
	var total := 0.0
	for k in w:
		total += float(w[k])
	var acc := 0.0
	for k in w:
		acc += float(w[k])
		if r * total < acc:
			return str(k)
	return DEFAULT_TYPE


## Fuel cans hold this many litres. A pump or a tank gives or takes one can at a time.
const CAN_LITRES := 10.0
## A parked vehicle this close to a pump (metres) is the one the pump fills.
const PUMP_VEHICLE_RANGE := 8.0


## Litres a pump starts the world with (nothing refills it). `r_dry` and `r` are random values in [0, 1): 15% of the
## pumps are nearly dry (0 to 15 L), the rest hold 50 to 180 L. About 100 L per pump on average.
static func pump_litres(r_dry: float, r: float) -> float:
	return snappedf(r * 15.0 if r_dry < 0.15 else 50.0 + r * 130.0, 0.1)


# ---------------------------------------------------------------- keys and hotwiring (Phase 7.6b)

## Share of vehicles that need a key. The rest are left unlocked. The City author tool can set `locked` per vehicle.
const KEYED_SHARE := 0.8
## A key is placed in a container of a building within this many metres of its vehicle (then the wider radius).
const KEY_RADIUS := 60.0
const KEY_RADIUS_WIDE := 120.0
## Hotwiring needs one of these tools in the bag and this Crafting level.
const HOTWIRE_TOOLS := ["pipe", "hammer", "knife", "screwdriver"]
const HOTWIRE_CRAFTING := 2


## Item id of the key of one vehicle: "key:<type>:<vehicle id>".
static func key_id(type: String, vid: String) -> String:
	return "key:%s:%s" % [type, vid]


static func is_key_id(id: String) -> bool:
	return id.begins_with("key:") and id.split(":").size() == 3


## Item data for a key id (the item database asks for this), {} for anything that is not a key.
static func key_info(id: String) -> Dictionary:
	if not is_key_id(id):
		return {}
	var parts := id.split(":")
	return {"name": "%s key" % str(stats(parts[1])["name"]), "type": "key", "weight": 0.05, "stack": 1, "color": "#d4af37",
		"key_for": parts[2]}
