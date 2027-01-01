extends RefCounted
## How a home was left and what colours it is, from its door and building id and the world seed. Looks only, and pure,
## so every player sees the same house and nothing is saved.

const BreakIn := preload("res://scripts/break_in.gd")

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


## The colours of a home, {} for any other building.
static func scheme(b: Dictionary) -> Dictionary:
	if not is_home(b):
		return {}
	var look: String = b.get("look", "")
	if OWN.has(look):
		return OWN[look]
	return SCHEMES[absi((str(b["id"]) + look).hash()) % SCHEMES.size()]
