extends RefCounted
## Pure weapon math, no scene access, so it can be unit tested. Positions are flat (y is ignored).
## Weapon classes: fist, blunt, blade, sword (melee) and pistol, smg, rifle, shotgun, mg, crossbow, flare (ranged).

const MELEE_CLASSES := ["fist", "blunt", "blade", "sword", "polearm"]
const ZOMBIE_RADIUS := 0.45
const PVP_DAMAGE := 0.5  # of what the same hit does to a zombie: no single hit kills a healthy player
const PVP_MAX_HIT := 170.0  # the most a hit may claim; no weapon reaches it
const PVP_MAX_DIST := 35.0
const MAX_SPREAD := 0.6
const MELEE_EXTRA := 0.2  # m every blow reaches past its weapon's own range: a zombie is a body, not a point
const CLOSE_RANGE := 0.6  # melee always connects inside this distance, whatever the arc

const KNOCKDOWN := {"fist": 0.10, "blade": 0.12, "sword": 0.20, "blunt": 0.30, "pistol": 0.10, "rifle": 0.35, "shotgun": 0.50,
	"polearm": 0.15, "sling": 0.05, "blowgun": 0.0, "throw": 0.08,
	"smg": 0.08, "mg": 0.25, "crossbow": 0.25, "flare": 0.2}
const KNOCK_PER_LEVEL := 0.03  # per combat level
const KNOCK_MAX := 0.75

const STOMP_RANGE := 1.4  # m to a downed zombie
const STOMP_DAMAGE := 25.0
const STOMP_COOLDOWN := 0.7
const STOMP_STAMINA := 6.0
const STOMP_NOISE := 4.0

const PRESSED_RANGE := 0.85  # a zombie this near is pressed against the player
const SHOVE_RANGE := 1.4  # a shove reaches every zombie this near, all around
const SHOVE_PUSH := 1.2  # m
const SHOVE_KNOCK := 0.2  # chance that it falls
const SHOVE_STAMINA := 12.0
const SHOVE_COOLDOWN := 2.5  # until the next shove
const SHOVE_RECOVER := 0.5  # until the next attack
const SHOVE_NOISE := 3.0

const STANCE_SPEED := 0.44  # of walking speed: 1.76 m/s, a zombie walks 2.2
const TIRED_SPEED := 0.8  # movement while out of breath
const TIRED_COOLDOWN := 1.5  # swings, stomps and shoves while out of breath

# A hard enough hit that does not kill may take a zombie's leg off: it crawls from then on (zombie.gd).
const LEG_DAMAGE_MIN := 20
const CRAWL_SPEED := 0.35  # of a zombie's walking speed
static var leg_chance := 0.12  # tests set it

# Gun attachments, as bits.
const SUPPRESSOR := 1
const SCOPE := 2
const EXT_MAG := 4
const FLASHLIGHT := 8
const SLING := 16
const ATTACHMENT_BITS := {"suppressor": SUPPRESSOR, "scope": SCOPE, "ext_mag": EXT_MAG, "flashlight": FLASHLIGHT, "gun_sling": SLING}

const SUPPRESSOR_WEAR := 1.0 / 30.0  # chance per shot that it gives out
const LONG_GUNS := ["rifle", "shotgun", "mg", "crossbow"]
const DRAW_SECONDS := 0.8  # before a long gun brought up can fire
const SLING_SECONDS := 0.25


## `st` with a gun's attachments at work: half the noise, a tighter aim and longer reach, half as many rounds again.
static func attached(st: Dictionary, mods: int) -> Dictionary:
	if mods & SUPPRESSOR:
		st["noise"] = float(st["noise"]) * 0.5
	if mods & SCOPE:
		st["spread"] = float(st["spread"]) * 0.6
		st["settle_spread"] = float(st["settle_spread"]) * 0.5
		st["range"] = float(st["range"]) * 1.25
	if mods & EXT_MAG:
		st["mag"] = ceili(int(st["mag"]) * 1.5)
	return st


const HEADSHOT_MULT := 2.5
const HEADSHOT_PER_LEVEL := 0.05  # per combat level


const HEAD_SETTLE := 0.5  # how far the aim must have settled for a shot to go for the head
const STRAY := 0.35  # of such shots at combat 0 and a settled aim, the share that lands lower
const STRAY_PER_LEVEL := 0.05  # per combat level
const STRAY_UNSETTLED := 0.5  # more of them, the less settled the aim
const LEG_HIT_MULT := 0.7  # damage of a head shot that strayed to a leg


## Chance that a hit on a zombie takes it in the head: a shot only once the aim is half settled and standing still
## (5% at combat 0, 30% at 5), a swing from combat 1 on (25% at 5).
static func headshot_chance(ranged: bool, level: int, settled: float = 1.0, moving: bool = false) -> float:
	if not ranged:
		return HEADSHOT_PER_LEVEL * level
	return 0.0 if moving or settled < HEAD_SETTLE else HEADSHOT_PER_LEVEL * (level + 1)


## Chance that a shot aimed at the head lands on the body or a leg instead.
static func stray_chance(level: int, settled: float) -> float:
	return clampf(STRAY - STRAY_PER_LEVEL * level + STRAY_UNSETTLED * (1.0 - settled), 0.0, 1.0)


const CROSSHAIR_MIN := 1.0  # m from the player
const LOCK_RADIUS := 1.8  # m around the crosshair in which it locks onto a target
const LOCK_HOLD := 1.5  # m the crosshair may move before the lock is looked for again
const LOCK_SECONDS := 0.35  # on the same target before the first shot
const LOCK_CONE := 0.6  # rad either side of the drag in which a target is taken, when none is by the crosshair
const LOCK_BREAK := 0.35  # rad the drag must turn from where it was to take the lock off a target

const VIEW_CROSSHAIR := 0.92  # furthest the crosshair goes from the middle to the edge of the screen
const VIEW_SELF := 0.7  # and the character
const VIEW_SPEED := 5.0  # per second, how fast the view follows

const FIST := {"class": "fist", "damage": 10, "range": 1.5, "arc": 0.8, "cooldown": 0.5, "noise": 4.0, "targets": 1, "stamina": 5}


## A stone in the hand: a blow with it up close, and thrown, when it is lost.
const STONE_STRIKE := {"type": "melee", "class": "fist", "damage": 16, "range": 1.5, "arc": 0.7, "cooldown": 0.45, "noise": 3.0,
	"stamina": 5}
const STONE_THROW := {"type": "firearm", "class": "throw", "damage": 18, "range": 8.0, "cooldown": 1.0, "spread": 0.08,
	"move_spread": 0.12, "recoil": 0.02, "noise": 2.0, "lure": 8.0, "ammo": "stone", "mag": 0, "settle_spread": 0.08,
	"settle": 0.6, "full_to": 4.0, "far_damage": 0.6}


## Normalised stats for an item info dictionary. Empty or unknown input means bare fists. `throwing` is of a thing
## that can be both.
static func stats(info: Dictionary, throwing: bool = false) -> Dictionary:
	if info.get("throwable", false):
		return stats(STONE_THROW if throwing else STONE_STRIKE)
	var t: String = str(info.get("type", ""))
	if t != "melee" and t != "firearm":
		var bare := FIST.duplicate()
		bare["range"] = float(bare["range"]) + MELEE_EXTRA
		return bare
	var cls: String = str(info.get("class", "blunt" if t == "melee" else "pistol"))
	var s := {
		"class": cls,
		"damage": float(info["damage"]),
		"range": float(info["range"]) + (MELEE_EXTRA if t == "melee" else 0.0),
		"noise": float(info["noise"]),
		"cooldown": float(info.get("cooldown", 0.5)),
		"targets": int(info.get("targets", 1)),
		"arc": float(info.get("arc", 0.8)),
		"spread": float(info.get("spread", 0.0)),
		"move_spread": float(info.get("move_spread", 0.0)),
		"recoil": float(info.get("recoil", 0.0)),
		"pellets": int(info.get("pellets", 1)),
		"ammo": str(info.get("ammo", "")),
		"mag": int(info.get("mag", 0)),
		"reload": float(info.get("reload", 0.0)),
		"settle_spread": float(info.get("settle_spread", 0.0)),
		"settle": float(info.get("settle", 0.0)),
		"full_to": float(info.get("full_to", 0.0)),
		"far_damage": float(info.get("far_damage", 1.0)),
		"stamina": float(info.get("stamina", 0.0)),
		"close": float(info.get("close", 0.0)),
		"close_damage": float(info.get("close_damage", 1.0)),
		"jam": float(info.get("jam", 0.0)),
		"lure": float(info.get("lure", 0.0)),
		"knockdown": float(info.get("knockdown", 0.0)),  # the least chance, over the class's own
	}
	return s


## A gun or thrower with no magazine takes each round straight from the bag.
static func bag_fed(st: Dictionary) -> bool:
	return is_ranged(st["class"]) and int(st["mag"]) == 0


static func is_ranged(cls: String) -> bool:
	return not MELEE_CLASSES.has(cls)


## Chance that a hit with this weapon class knocks a zombie down, 0 for an unknown class.
static func knock_chance(cls: String, level: int) -> float:
	if not KNOCKDOWN.has(cls):
		return 0.0
	return minf(float(KNOCKDOWN[cls]) + KNOCK_PER_LEVEL * level, KNOCK_MAX)


## Index of the offset (flat, from the player) nearest to the crosshair `spot`, among those at most LOCK_RADIUS
## from it and at most `reach` from the player. -1 for none.
static func pick_target(spot: Vector3, offsets: Array, reach: float) -> int:
	var best := -1
	var best_d := INF
	for i in offsets.size():
		var o: Vector3 = offsets[i]
		var d := Vector2(o.x - spot.x, o.z - spot.z).length()
		if d <= LOCK_RADIUS and Vector2(o.x, o.z).length() <= reach and d < best_d:
			best = i
			best_d = d
	return best


## Index of the offset within `reach` that is closest in bearing to `dir`, at most `cone` off it. -1 for none.
static func pick_bearing(dir: Vector3, offsets: Array, reach: float, cone: float) -> int:
	var best := -1
	var best_a := cone
	var flat := Vector2(dir.x, dir.z)
	for i in offsets.size():
		var o := Vector2(offsets[i].x, offsets[i].z)
		var a := absf(flat.angle_to(o))
		if o.length() <= reach and a <= best_a:
			best = i
			best_a = a
	return best


## Index of the offset nearest to the player, at most `reach` away. -1 for none.
static func pick_nearest(offsets: Array, reach: float) -> int:
	var best := -1
	var best_d := reach
	for i in offsets.size():
		var d := Vector2(offsets[i].x, offsets[i].z).length()
		if d <= best_d:
			best = i
			best_d = d
	return best


## How many metres a unit screen direction (right, up) can go before it leaves a screen of half size `half`.
static func screen_reach(right: float, up: float, half: Vector2) -> float:
	var reach := INF
	if absf(right) >= 0.001:
		reach = half.x / absf(right)
	if absf(up) >= 0.001:
		reach = minf(reach, half.y / absf(up))
	return reach


## The view while a gun is aimed `dist` m away, where the screen ends `edge` m away: x is how far the camera
## shifts towards the crosshair in metres, y the zoom.
static func aim_view(dist: float, edge: float) -> Vector2:
	return Vector2(dist * VIEW_SELF / (VIEW_SELF + VIEW_CROSSHAIR), maxf(1.0, dist / (edge * (VIEW_SELF + VIEW_CROSSHAIR))))


## Half-angle of the shot cone right now: base + movement penalty + recoil, tighter when crouched and still.
## `settled` (0 to 1) is how far the aim has settled on its target.
static func spread_now(st: Dictionary, moving: bool, recoil: float, steady: bool, settled: float = 1.0) -> float:
	var s: float = float(st["spread"]) + float(st.get("settle_spread", 0.0)) * (1.0 - settled) + recoil
	if moving:
		s += float(st["move_spread"])
	elif steady:
		s *= 0.7
	return clampf(s, 0.0, MAX_SPREAD)


## Share of a gun's damage left after `dist` m: all of it up to full_to, then a straight line down to far_damage at
## the gun's range, and far_damage beyond. Melee always does all of it.
static func falloff(st: Dictionary, dist: float) -> float:
	if not is_ranged(st["class"]):
		return 1.0
	var from: float = st["full_to"]
	var to: float = st["range"]
	if dist <= from:
		return 1.0
	return lerpf(1.0, float(st["far_damage"]), clampf((dist - from) / (to - from), 0.0, 1.0))


## True when a zombie at offset `to` (flat, from the player) is inside the melee swing.
static func in_melee_arc(forward: Vector3, to: Vector3, st: Dictionary) -> bool:
	var flat := Vector3(to.x, 0.0, to.z)
	var dist := flat.length()
	if dist >= float(st["range"]):
		return false
	if dist < CLOSE_RANGE:
		return true
	return flat.angle_to(Vector3(forward.x, 0.0, forward.z)) <= float(st["arc"])


## Distance along `dir` from `origin` where a shot hits a circle at `point`, or -1 if it misses.
static func ray_circle(origin: Vector3, dir: Vector3, point: Vector3, radius: float) -> float:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var rel := Vector3(point.x - origin.x, 0.0, point.z - origin.z)
	var along := rel.dot(d)
	if along <= 0.0:
		return -1.0
	var side := (rel - d * along).length()
	if side > radius:
		return -1.0
	return along - sqrt(maxf(radius * radius - side * side, 0.0))


## Directions for one trigger pull: one random direction inside the cone, or a pellet each for shotguns.
static func shot_dirs(aim: Vector3, st: Dictionary, spread: float, rng: RandomNumberGenerator) -> Array:
	var base := Vector3(aim.x, 0.0, aim.z).normalized()
	var out: Array = []
	for i in maxi(int(st["pellets"]), 1):
		out.append(base.rotated(Vector3.UP, rng.randf_range(-spread, spread)))
	return out


## Resolve shots against flat target positions. wall_dist(dir) gives the distance to the nearest wall along
## a direction (INF for none). Returns {target index: number of shots that hit it}; a shot hits the nearest
## target on its line that is not behind a wall.
static func resolve_shots(origin: Vector3, dirs: Array, targets: Array, reach: float, wall_dist: Callable) -> Dictionary:
	var hits := {}
	for dir in dirs:
		var limit := minf(reach, float(wall_dist.call(dir)))
		var best := -1
		var best_d := INF
		for i in targets.size():
			var d := ray_circle(origin, dir, targets[i], ZOMBIE_RADIUS)
			if d >= 0.0 and d <= limit and d < best_d:
				best_d = d
				best = i
		if best >= 0:
			hits[best] = int(hits.get(best, 0)) + 1
	return hits


## Points of a ground fan (sector outline) for the crosshair: origin, then an arc from -half to +half.
static func fan_points(origin: Vector3, dir: Vector3, half: float, radius: float, steps: int = 14) -> PackedVector3Array:
	var pts := PackedVector3Array([origin])
	var base := Vector3(dir.x, 0.0, dir.z).normalized()
	for i in steps + 1:
		var a := -half + 2.0 * half * float(i) / float(steps)
		pts.append(origin + base.rotated(Vector3.UP, a) * radius)
	return pts


static func circle_points(center: Vector3, radius: float, steps: int = 24) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for i in steps + 1:
		var a := TAU * float(i) / float(steps)
		pts.append(center + Vector3(cos(a), 0.0, sin(a)) * radius)
	return pts


## Whether a hit of `amount` damage takes the leg, `roll` being 0 to 1.
static func takes_leg(amount: int, roll: float) -> bool:
	return amount >= LEG_DAMAGE_MIN and roll < leg_chance


static func pvp_damage(amount: float) -> float:
	return clampf(amount, 0.0, PVP_MAX_HIT) * PVP_DAMAGE
