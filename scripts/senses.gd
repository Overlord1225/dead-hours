extends RefCounted
## What zombies can see and hear: the distances and the line-of-sight test.

const SIGHT_DAY := 14.0
const SIGHT_NIGHT := 8.0
const SIGHT_LIT := 16.0  # a player with lights on is seen from this far, however dark
const SIGHT_CONE := 1.2  # radians, half-angle
const NEAR_SENSE := 3.5  # all round
const MUFFLE := 0.5  # share of a noise's reach that gets through a wall or a shut door
const SENSE_EVERY := 0.2  # s between a zombie's looks: rays are not cast every frame
const SEARCH_SECONDS := 8.0  # spent searching where a player was last seen
const EDGE := 1.3  # up to this multiple of the sight range a zombie half notices
const EDGE_LEVEL := 0.6  # the most it half notices
const SEARCH_LEVEL := 0.75  # how noticed a player is while still being looked for
const NOISE_DRAW := 1.25  # zombies are drawn by noise from this many times its radius
const EYE := 1.6  # m, a zombie's eyes and a standing player's head
const LOW_HEAD := 1.2  # m, a crouched or seated player's head
const LOW_WINDOW_HEAD := 1.25  # m: a head lower than this is below a window sill


## How far a zombie sees. `daylight` is 0 at night and 1 by day, `stealth` the player's own factor, `mult` the server's.
static func sight_range(daylight: float, lit: bool, stealth: float, mult: float) -> float:
	var r := lerpf(SIGHT_NIGHT, SIGHT_DAY, daylight)
	if lit:
		return maxf(r, SIGHT_LIT) * mult  # a light gives a sneaking player away too
	return r * stealth * mult


## 1 when a zombie with a clear line sees the player, less when the player is just out of its range, else 0.
static func notice(d: float, reach: float, near: float, facing: bool) -> float:
	if d < reach and (facing or d < near):
		return 1.0
	if not facing:
		return 0.0
	return clampf((reach * EDGE - d) / (reach * (EDGE - 1.0)), 0.0, 1.0) * EDGE_LEVEL


## Whether a noise `d` metres away is heard.
static func hears(d: float, radius: float, mult: float, walled: bool) -> bool:
	return d < radius * mult * (MUFFLE if walled else 1.0)


## Whether something stands in the line. For sight every solid thing does (walls, shut doors, furniture, as high as
## they are); with `walls_only` just the barriers do, which is what muffles noise. Sight goes through a window with no
## boards on it, noise only through a broken one; a head below the sill is hidden by it.
static func blocked(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, walls_only := false) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	var skip: Array[RID] = []
	for i in 8:  # passing over players, zombies and the like
		query.exclude = skip
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return false
		var body: Node = hit["collider"]
		if body.is_in_group("barriers") if walls_only else (body is StaticBody3D and not body.is_in_group("see_through")):
			if not (body.is_in_group("windowed") and (walls_only or fposmod(minf(from.y, to.y), 2.8) >= LOW_WINDOW_HEAD)
					and body.lets_through(hit["position"], walls_only)):
				return true
		skip.append(hit["rid"])
	return false
