extends RefCounted
## The windows painted on outer walls (wall.gd): where they are, what each one is like, and the numbers of getting
## through one. Pure, so the host and every client agree without sending the windows: only the ones that were broken,
## boarded or unboarded are sent and saved.

const BreakIn := preload("res://scripts/break_in.gd")

enum {WHOLE, BOARDED, BROKEN, DESTROYED}  # DESTROYED: the frame smashed out, for good

static var forced := -1  # tests set a state for every window; -1 is normal play
static var barred := {}  # ids of the windows of barricaded homes (house_state.gd), filled as they are built

const SPACING := 2.6  # m of wall to one window
const MIN_WALL := 2.0  # m; a shorter wall has none
const HALF_GLASS := 0.56  # m to either side of its middle
const SILL := 0.92  # m above the floor
const HEAD := 1.92
const BOARDED_SHARE := 0.35  # of all windows
const BROKEN_SHARE := 0.15
const REACH := 1.3  # m from the middle of a window to use it
const HOLD := 0.6  # s of holding USE at a shut door that turns its lock
const CLIMB_SECONDS := 2.0 / 1.35
const CUT_CHANCE := 0.1
const SEED_PLANKS := 1  # pulled off a window that was found boarded; one the players boarded gives back BreakIn.PLANKS


## How many windows a wall `length` metres long has.
static func count(length: float) -> int:
	return 0 if length < MIN_WALL else maxi(1, floori(length / SPACING))


## The middles (world x, z) of the windows of a wall box of `size` around `pos`, the same places wall.gd paints.
static func spots(pos: Vector3, size: Vector3) -> Array[Vector2]:
	var along_x := size.x >= size.z
	var length := maxf(size.x, size.z)
	var out: Array[Vector2] = []
	var n := count(length)
	for k in n:
		var u := length / n * (k + 0.5) - length * 0.5
		out.append(Vector2(pos.x + (u if along_x else 0.0), pos.z + (0.0 if along_x else u)))
	return out


static func id_of(at: Vector2, floor_no: int) -> String:
	return "w_%d_%d_%d" % [roundi(at.x * 10.0), roundi(at.y * 10.0), floor_no]


## Where the window `id` is, at the height of its floor.
static func pos_of(id: String) -> Vector3:
	var parts := id.split("_")
	if parts.size() != 4:
		return Vector3.INF
	return Vector3(int(parts[1]) * 0.1, int(parts[3]) * 2.8, int(parts[2]) * 0.1)


## The state the world seed gives a window.
static func initial(world_seed: int, id: String) -> int:
	if forced >= 0:
		return forced
	if BreakIn.spared.has(id):
		return WHOLE
	if barred.has(id):
		return BOARDED
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(world_seed ^ id.hash()) + 11
	var r := rng.randf()
	if r < BOARDED_SHARE:
		return BOARDED
	return BROKEN if r < BOARDED_SHARE + BROKEN_SHARE else WHOLE


## {broken, barricade, placed} of a window now. `placed` is true for boards a player put up. A window found boarded
## has no glass left behind its boards.
static func info(broken: Dictionary, bars: Dictionary, world_seed: int, id: String, gone: Dictionary = {}) -> Dictionary:
	if gone.has(id):
		return {"broken": true, "barricade": 0, "placed": false, "gone": true}
	var first := initial(world_seed, id)
	return {"broken": bool(broken.get(id, first != WHOLE)),
		"barricade": int(bars.get(id, BreakIn.BOARD_HP if first == BOARDED else 0)),
		"placed": bars.has(id) and int(bars[id]) > 0, "gone": false}


## What wall.gd paints for this window.
static func look(window: Dictionary) -> int:
	if window.get("gone", false):
		return DESTROYED
	if int(window["barricade"]) > 0:
		return BOARDED
	return BROKEN if window["broken"] else WHOLE
