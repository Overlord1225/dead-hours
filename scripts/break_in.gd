extends RefCounted
## Locked and boarded doors: which ones, from the world seed, and the numbers of breaking in.
## Pure, so the host and every client agree without sending the locks. An entry in the door state or barricade
## of a door always wins over the seed, so a door that was used stays as it was left.

enum {OPEN, LOCKED, BOARDED}

static var forced := -1  # tests set a state for every outer door; -1 is normal play
static var secured := {}  # buildings of high-value zones (BreakIn.building_of a door id): never left open
static var spared := {}  # ids of the one way into each locked or barricaded home (house_state.gd way_in)

const BOARDED_SHARE := 0.10  # of all buildings
const LOCKED_SHARE := 0.33
const LOCKED_HP := 16  # weapon hits a locked door takes
const BOARD_HP := 16
const PLANKS := 2  # got back from pulling boards off; a carpenter's kit costs no less
const REACH := 3.5
## Of a door bashed in, a window broken, or the last board bashed off one: torn out for good.
const DESTROY_CHANCE := 0.4
static var destroy_chance := DESTROY_CHANCE  # tests make it sure to happen or not
const GLASS_HP := 3  # zombie blows a whole window takes

## Prying or pulling planks without a crowbar (with a hammer): the chance of hurting yourself, what it takes, and
## the chance that the planks split and none come back.
const ROUGH_HURT := 0.1
const ROUGH_DAMAGE := 5.0
const ROUGH_LOSE := 0.25
const ROUGH := "_rough"  # added to "pry" and "planks" when asked of the host

## With no tool at all: planks come off by hand, and a shut door gives to a shoulder and a boot. Slow, and it hurts.
const BARE := "_bare"  # added to "planks" when asked of the host
const BARE_PLANK_SECONDS := 8.4 / 1.35
const BARE_HURT := 0.35  # of pulling planks by hand
const BARE_LOSE := 0.5
const BARE_BASH_PERIOD := 1.4 / 1.35
const BARE_BASH_STAMINA := 5.0
const BARE_BASH_HURT := 0.04  # a blow

## A lock pick opens a lock quietly and leaves the door shut; it may snap first.
const PICK_BREAK := 0.3

static var pick_break := PICK_BREAK  # tests make the pick sure to hold or to snap

const SECONDS := {"pry": 2.8 / 1.35, "planks": 3.5 / 1.35, "pick": 6.0, "break": 1.5 / 1.35}
const NOISE := {"pry": 10.0, "planks": 8.0, "bash": 30.0, "pick": 3.0}
const BASH_PERIOD := 0.85 / 1.35
const BASH_STAMINA := 4.0


## Door ids are d_<x>_<z> for the front door of the building at (x, z), d_<x>_<z>_<side><at> for its other outer
## doors and d_<x>_<z>_r<floor>_<x>_<z> for its room doors.
static func building_of(door_id: String) -> String:
	var parts := door_id.split("_")
	return "_".join(parts.slice(0, 3))


## The state the seed gives a door. Room doors are never locked.
static func initial(world_seed: int, door_id: String) -> int:
	if door_id.contains("_r"):
		return OPEN
	if forced >= 0:
		return forced
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(world_seed ^ ("lock:" + building_of(door_id)).hash()) + 5
	var r := rng.randf()
	if secured.has(building_of(door_id)):
		return BOARDED if r < 0.5 else LOCKED
	if r < BOARDED_SHARE:
		return BOARDED
	return LOCKED if r < BOARDED_SHARE + LOCKED_SHARE else OPEN


## {open, barricade, locked} of a door now. `locks` holds the doors players locked, unlocked or picked.
static func door(states: Dictionary, bars: Dictionary, world_seed: int, id: String, locks: Dictionary = {}) -> Dictionary:
	var used := states.has(id)
	var first := OPEN if used or spared.has(id) else initial(world_seed, id)
	return {"open": bool(states.get(id, false)),
		"barricade": int(bars.get(id, BOARD_HP if first == BOARDED else 0)),
		"locked": bool(locks.get(id, first == LOCKED))}
