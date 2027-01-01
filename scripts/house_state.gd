extends RefCounted
## How a home was left and what colours it is, from its door and building id and the world seed. Looks only, and pure,
## so every player sees the same house and nothing is saved.

const BreakIn := preload("res://scripts/break_in.gd")
const Windows := preload("res://scripts/windows.gd")
const GEOM := preload("res://scripts/building_geometry.gd")
const OpenDecor := preload("res://scripts/open_decor.gd")

enum {LIVED_IN, BARRICADED, LOOTED, MID_MEAL}

const HOME_KINDS := ["house", "shack", "rowhouse", "apartment", "farm"]
const LOOTED_SHARE := 0.20  # of all homes
const MEAL_SHARE := 0.05

## The inside paint and the living room floor finish (chunk_builder.gd) a house type comes in.
static var forced := -1  # tests and screenshots set one state for every home; -1 is normal play

const SCHEMES := [
	{"wall": Color("#c9b98f"), "floor": "terracotta"},
	{"wall": Color("#9dbab4"), "floor": "checker"},
	{"wall": Color("#c99c86"), "floor": "planks"},
]
const OWN := {  # house types with their own materials
	"nipa_hut": {"wall": Color("#a8884e"), "floor": "bamboo"},
	"bahay_kubo": {"wall": Color("#a8884e"), "floor": "bamboo"},
	"ancestral_house": {"wall": Color("#8a6446"), "floor": "narra"},
	"bale": {"wall": Color("#7d5a38"), "floor": "narra"},
	"cabin": {"wall": Color("#6e4a2c"), "floor": "planks"},
	"camp_hut": {"wall": Color("#8c7040"), "floor": "bamboo"},
	"tarp_tent": {"wall": Color("#6f6a48"), "floor": "groundsheet"},  # canvas
}


static func is_home(b: Dictionary) -> bool:
	return b["kind"] in HOME_KINDS


## The barricaded homes are the ones break_in.gd boards the doors of: 1 in 10.
static func of(world_seed: int, b: Dictionary) -> int:
	b = b.get("whole", b)  # a piece of a large building may hold none of its doors
	if not is_home(b):
		return LIVED_IN
	if forced >= 0:
		return forced
	var door: String = b.get("door_id", "")
	if door != "" and not b.get("doors", []).is_empty() and BreakIn.initial(world_seed, door) == BreakIn.BOARDED:
		return BARRICADED
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(world_seed ^ ("house:" + str(b["id"])).hash()) + 7
	# Of the homes that are not barricaded, so that the shares are of all of them.
	var r := rng.randf() * (1.0 - BreakIn.BOARDED_SHARE)
	if r < LOOTED_SHARE:
		return LOOTED
	return MID_MEAL if r < LOOTED_SHARE + MEAL_SHARE else LIVED_IN


## Whether an outer wall of `b`, with a box of `size`, has windows painted on it.
static func has_windows(b: Dictionary, size: Vector3) -> bool:
	if b.get("look", "") in OpenDecor.LOOKS:
		return false  # plank walls: the native house and the workshops have none
	return not b["kind"] in ["warehouse", "shack", "gas", "shed"] or (b["kind"] == "shack" and size.length() > 5.0)


## The id of the one door or front window of a locked or barricaded home that is neither, "" for any other building.
## The front, because that wall faces the way in: a side window may give onto the neighbour's wall. Pure, so the
## host and every client pick the same one and nothing is saved.
static func way_in(world_seed: int, b: Dictionary, chunk: int, wall_t: float, wall_h: float) -> String:
	var whole: Dictionary = b.get("whole", b)
	if not is_home(whole) or BreakIn.forced >= 0 or whole.get("doors", []).is_empty() \
			or BreakIn.initial(world_seed, str(whole["door_id"])) == BreakIn.OPEN:
		return ""
	var ways: Array = whole["doors"].map(func(d): return d["id"])
	ways.append_array(_front_windows(whole, b.has("whole"), chunk, wall_t, wall_h))
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(world_seed ^ ("way_in:" + str(whole["id"])).hash()) + 13
	return ways[rng.randi() % ways.size()]


## The ids of the ground floor windows on the front wall. A large building is built a chunk at a time, and its
## windows are spaced along each chunk's share of the wall.
static func _front_windows(b: Dictionary, large: bool, chunk: int, wall_t: float, wall_h: float) -> Array:
	var full: Rect2i = b["full"]
	var front: String = b.get("front", "")
	var segments: Array = GEOM.wall_segments(b)
	if large:
		var clipped: Array = []
		for cx in range(floori(float(full.position.x) / chunk), floori(float(full.end.x) / chunk) + 1):
			for cz in range(floori(float(full.position.y) / chunk), floori(float(full.end.y) / chunk) + 1):
				clipped.append_array(GEOM.clip_segments(segments, Vector2i(cx, cz), chunk))
		segments = clipped
	var out: Array = []
	for seg in segments:
		var a: Vector2i = seg[0]
		var end: Vector2i = seg[1]
		var on_front: bool = a.y == end.y and (front == "n" and a.y == full.position.y or front == "s" and a.y == full.end.y) \
			or a.x == end.x and (front == "w" and a.x == full.position.x or front == "e" and a.x == full.end.x)
		var length := maxi(absi(end.x - a.x), absi(end.y - a.y))
		if not on_front or length <= 0:
			continue
		var size := Vector3(length + wall_t, wall_h, wall_t) if a.y == end.y else Vector3(wall_t, wall_h, length + wall_t)
		if not has_windows(b, size):
			continue
		var mid := Vector2(a + end) * 0.5
		for spot in Windows.spots(Vector3(mid.x, 0.0, mid.y), size):
			out.append(Windows.id_of(spot, 0))
	return out


## The colours of a home, {} for any other building.
static func scheme(b: Dictionary) -> Dictionary:
	var look: String = b.get("look", "")
	if OWN.has(look):
		return OWN[look]
	if not is_home(b):
		return {}
	return SCHEMES[absi((str(b["id"]) + look).hash()) % SCHEMES.size()]
