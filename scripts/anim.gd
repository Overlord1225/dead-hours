extends RefCounted
## Poses and timings of every animation, as approved in tools/mockup_animations.gd, and which one a body shows.
## Pure: no scene access, so it can be unit tested. character_model.gd puts the poses on the bodies.
##
## A pose is a dictionary of angles (rad) and offsets (m), a missing value being its default. al, ar: arm, forward is
## negative. el, er: elbow, negative bends. ol, or: arm out to the side. hl, hr: leg, forward is negative. kl, kr:
## knee, positive bends. lean: forward positive. twist: shoulders. head, look, roll: nod, turn and tilt of the head.
## pitch, tip: the whole body, forward positive and sideways. x, y, z: moved. wpn: the weapon's own angle (a blade
## 0 up, 1.57 ahead; a gun 0 level). plant: false when the feet do not have to reach the floor.

## Fighting moves, as character_model.act numbers them.
const ACTS := ["swing", "shot", "stomp", "shove", "kick", "ram"]  # the last two break doors and boards
## Things seen once, sent by a player as a number (player.emote). The order is part of the protocol.
const EMOTES := ["", "eat", "drink", "craft", "bandage", "search", "door", "car", "grab", "reach", "reach_up", "crouch"]
## Things that last while they are done (player.pose_state). The order is part of the protocol.
const STATES := ["", "sleep", "climb", "pry", "reload", "work", "ride", "eat", "drink", "cook", "fall", "getup", "craft"]
## The hands-only actions: a ring fills over the head.
const RING := ["eat", "drink", "craft", "bandage", "cook"]
## Those down on one knee.
const KNEELING := ["craft", "bandage", "work", "cook"]
## Moves that move the arms only, so that the legs keep walking under them.
const UPPER := ["blunt", "blade", "thrust", "sling", "recoil", "shove", "aim", "drawn", "ready_blunt", "ready_blade",
	"ready_thrust", "reload", "flinch", "stagger", "lunge"]

## name -> [seconds of the whole move in the mock-up, where in it the game starts, where it ends]
const CLIPS := {
	"blunt": [1.1, 0.2, 1.0], "blade": [0.9, 0.2, 1.0], "thrust": [1.2, 0.25, 1.0], "sling": [1.8, 0.66, 1.0],
	"recoil": [0.9, 0.3, 0.75], "shove": [0.9, 0.15, 1.0], "stomp": [0.7, 0.0, 1.0], "kick": [0.6, 0.0, 1.0], "ram": [0.6, 0.0, 1.0],
	"eat": [1.6, 0.0, 1.0], "drink": [1.63, 0.0, 1.0], "craft": [1.19, 0.0, 1.0], "bandage": [1.6, 0.0, 1.0],
	"search": [1.6, 0.0, 1.0], "door": [0.6, 0.0, 1.0], "car": [0.8, 0.0, 1.0], "grab": [1.2, 0.0, 1.0],
	"reach": [1.1, 0.0, 1.0], "reach_up": [1.2, 0.0, 1.0], "crouch": [1.3, 0.0, 1.0],
	"lunge": [1.4, 0.3, 1.0], "stagger": [1.0, 0.0, 1.0], "flinch": [1.4, 0.29, 0.75],
	"fall": [1.3, 0.0, 1.0], "getup": [1.2, 0.0, 1.0], "death": [2.4, 0.0, 1.0],
}

## Metres walked in one cycle of the legs, per radian of phase: the footfalls follow the speed.
const RATE := {"walk": 2.4, "run": 1.6, "sneak": 1.8, "limp": 2.4, "zombie": 1.7, "crawl": 4.4}
const CRAWL_SECONDS := 1.8
const ZOMBIE_CLIMB_SECONDS := 2.4  # through a torn out window
const ZOMBIE_GETUP_SECONDS := 2.6 * 1.5  # the dead are slower off the ground than the "getup" clip of the living


## The seconds a clip takes in the game.
static func seconds(clip: String) -> float:
	var c: Array = CLIPS[clip]
	return float(c[0]) * (float(c[2]) - float(c[1]))


## Where in the move's own time (0 to 1) `part` (0 to 1) of the game's clip is.
static func time_of(clip: String, part: float) -> float:
	var c: Array = CLIPS[clip]
	return lerpf(float(c[1]), float(c[2]), clampf(part, 0.0, 1.0))


## The clip of a fighting move with a weapon of class `cls` in hand (combat.gd), "" or "fist" for none.
static func act_clip(kind: int, cls: String) -> String:
	match ACTS[posmod(kind, ACTS.size())]:
		"stomp":
			return "stomp"
		"shove":
			return "shove"
		"shot":
			return "sling" if cls == "sling" else "recoil"
		"kick":
			return "kick"
		"ram":
			return "ram"
	match cls:
		"blunt":
			return "blunt"
		"polearm":
			return "thrust"
	return "blade"


## How a gun of class `cls` (combat.gd) is held to fire.
static func hold_of(cls: String) -> String:
	if cls in ["rifle", "shotgun", "mg", "crossbow"]:
		return "long"
	return "blow" if cls == "blowgun" else ""


## How it is loaded: "mag", "shell" (round by round), "draw" (a string) or "dart".
static func feed_of(id: String, cls: String) -> String:
	if cls == "shotgun" or cls == "flare" or id in ["revolver", "heavy_revolver", "paltik", "bolt_rifle", "improvised_rifle"]:
		return "shell"
	if cls == "crossbow":
		return "draw"
	return "dart" if cls == "blowgun" else "mag"


## The pose held in the stance: 1 melee, 2 gun.
static func stance_pose(stance: int, cls: String) -> String:
	if stance == 0:
		return ""
	if stance == 2:
		return "drawn" if cls == "sling" else "aim"
	return "ready_" + ("blunt" if cls == "blunt" else ("thrust" if cls == "polearm" else "blade"))


## Which animation a body shows. `s` may hold: lurking, dead, downed, rising, crawler, zombie (bools), clip and held (names,
## "" for none), stance, cls (weapon class), speed (m/s), crouching, running, limping.
static func select(s: Dictionary) -> String:
	if s.get("dead", false) or s.get("lurking", false):
		return "death"
	if s.get("crawler", false):
		return "crawl"  # it has lost a leg: down for good
	if s.get("downed", false):
		return "fall"
	if s.get("rising", false):
		return "getup"
	if s.get("held", "") in ["fall", "getup"]:
		return s["held"]  # a fall is seen out, whatever else was being shown
	var speed: float = s.get("speed", 0.0)
	var moving := speed > 0.4
	var clip: String = s.get("clip", "")
	if clip != "":
		return clip
	var held: String = s.get("held", "")
	if held != "":
		return held
	if s.get("zombie", false):
		return "zwalk"
	var ready := stance_pose(int(s.get("stance", 0)), str(s.get("cls", "")))
	if ready != "":
		return ready
	if not moving:
		return "sneak" if s.get("crouching", false) else ("limp" if s.get("limping", false) else "idle")
	if s.get("crouching", false):
		return "sneak"
	if s.get("limping", false):
		return "limp"
	return "run" if s.get("running", false) else "walk"


## Blends between keys [time, pose]. A value missing from a key counts as its default.
static func keys(t: float, frames: Array) -> Dictionary:
	var i := 0
	while i < frames.size() - 2 and t >= frames[i + 1][0]:
		i += 1
	var a: Array = frames[i]
	var b: Array = frames[i + 1]
	var f := smoothstep(0.0, 1.0, clampf((t - a[0]) / (b[0] - a[0]), 0.0, 1.0))
	var out := {}
	for k in a[1].keys() + b[1].keys():
		var base: Variant = {"el": -0.15, "er": -0.15, "ol": 0.04, "or": 0.04, "plant": true}.get(k, 0.0)
		var from: Variant = a[1].get(k, base)
		var to: Variant = b[1].get(k, base)
		out[k] = from if from is bool else lerpf(from, to, f)
	return out


## A walk cycle: `reach` of the legs, `knee` bend of the leg coming forward, `arms` swing.
static func _gait(t: float, reach: float, knee: float, arms: float, lean: float, crouch: float, elbow: float) -> Dictionary:
	var s := sin(t * TAU)
	var co := cos(t * TAU)
	return {"hl": s * reach - crouch, "hr": -s * reach - crouch,
		"kl": crouch * 2.0 + maxf(0.0, -co) * knee, "kr": crouch * 2.0 + maxf(0.0, co) * knee,
		"al": -s * arms, "ar": s * arms, "el": elbow - maxf(0.0, s) * arms * 0.5, "er": elbow - maxf(0.0, -s) * arms * 0.5,
		"lean": lean, "twist": s * 0.08}


## Standing, walking and the like. `t` is the part of a leg cycle, `amount` 0 standing to 1 at full speed, `clock`
## seconds for what goes on while standing still.
static func moving(name: String, t: float, amount: float, clock: float) -> Dictionary:
	var a := clampf(amount, 0.0, 1.0)
	var breathe := sin(clock * TAU / 3.0)
	match name:
		"walk":
			var walk := _gait(t, 0.42 * a, 1.0 * a, 0.55 * a, 0.06, 0.03 * a, -0.35)
			walk["y"] = absf(cos(t * TAU)) * 0.035 * a
			return walk
		"run":
			var run := _gait(t, 0.8, 1.5, 0.9, 0.3, 0.12, -1.3)
			run["y"] = absf(cos(t * TAU)) * 0.05
			return run
		"sneak":
			var low := _gait(t, 0.3 * a, 0.6 * a, 0.15 * a, 0.55, 0.6, -0.9)
			low["al"] = float(low["al"]) - 0.55
			low["ar"] = float(low["ar"]) - 0.55
			low["head"] = -0.4
			return low
		"limp":
			var u := fposmod(t, 1.0)
			var limp := _gait(pow(u, 0.7), 0.3 * a, 0.6 * a, 0.2 * a, 0.22, 0.04, -0.2)
			var wave := sin(u * TAU) * a
			limp["hr"] = float(limp["hr"]) * 0.45 - 0.05
			limp["kr"] = 0.05
			limp["ar"] = -0.45
			limp["er"] = -0.5
			limp["tip"] = maxf(0.0, -wave) * 0.16
			limp["roll"] = maxf(0.0, -wave) * -0.15
			return limp
	return {"lean": 0.02 + breathe * 0.015, "al": breathe * 0.04, "ar": -breathe * 0.04, "ol": 0.07 + breathe * 0.02,
		"or": 0.07 + breathe * 0.02, "head": breathe * 0.04, "look": sin(clock * TAU / 6.0) * 0.2}


## A zombie on its feet, holding itself as its gait says (character_model.GAITS).
static func zombie(t: float, amount: float, gait: Dictionary) -> Dictionary:
	var a := clampf(amount, 0.0, 1.0)
	var wave := sin(t * TAU) * a
	var p := _gait(t, 0.28 * a * float(gait["stride"]), 0.35 * a, 0.0, float(gait["lean"]) + 0.04 * a, 0.08 * a, -0.2)
	p["kr"] = 0.08 * a
	p["al"] = float(gait["arms"][0]) + wave * 0.12
	p["ar"] = float(gait["arms"][1]) - wave * 0.15
	p["tip"] = wave * (0.04 + float(gait["sway"]))
	p["roll"] = float(gait.get("tilt", 0.15)) + wave * 0.12
	p["head"] = 0.12
	return p


## Dragging itself on its front after losing a leg.
static func crawl(t: float) -> Dictionary:
	var pull := 0.5 - 0.5 * cos(t * TAU)
	var wave := sin(t * TAU)
	return {"pitch": 1.44, "y": 0.2, "z": -0.85 + pull * 0.12, "plant": false, "head": -1.0, "roll": wave * 0.2,
		"al": -3.0 + pull * 1.1, "el": -0.2 - pull * 0.9, "ar": -2.0 - pull * 0.9, "er": -1.1 + pull * 0.9,
		"ol": 0.35, "or": 0.35, "lean": -0.12, "twist": wave * 0.18, "hl": 0.05, "kl": 0.15,
		"hr": -0.05 - pull * 0.25, "kr": 0.1 + pull * 0.5}


const _AIM := {"ar": -1.45, "er": -0.12, "or": -0.22, "al": -1.4, "el": -0.35, "ol": -0.4, "wpn": 0.0, "hl": -0.25,
	"kl": 0.2, "hr": 0.2, "kr": 0.15, "lean": 0.08, "head": 0.06}
## The stock against the shoulder, the other hand out along the barrel.
const _AIM_LONG := {"ar": -0.5, "er": -1.4, "or": -0.16, "al": -1.35, "el": -0.25, "ol": -0.42, "wpn": 0.0, "hl": -0.25,
	"kl": 0.2, "hr": 0.2, "kr": 0.15, "lean": 0.1, "head": 0.1}
## The tube at the mouth, one hand there and the other further along it.
const _AIM_BLOW := {"ar": -1.45, "er": -2.15, "or": -0.15, "erz": -0.8, "al": -1.55, "el": -0.55, "ol": -0.45, "wpn": 0.0,
	"hl": -0.25, "kl": 0.2, "hr": 0.2, "kr": 0.15, "lean": 0.06, "head": 0.04}
const _DRAWN := {"al": -1.57, "el": 0.0, "ol": 0.0, "ar": -1.2, "er": -2.3, "or": 0.45, "wpn": 0.0, "twist": 0.45,
	"head": 0.08, "hl": -0.3, "hr": 0.25, "kl": 0.25, "kr": 0.15, "lean": -0.06}
const _BLUNT := {"ar": -0.5, "er": -1.2, "al": -0.3, "el": -1.0, "wpn": 0.5, "hl": -0.25, "kl": 0.25, "hr": 0.2, "kr": 0.15}
const _BLADE := {"ar": -0.6, "er": -1.1, "al": -0.4, "el": -1.3, "wpn": 0.9, "hl": -0.3, "kl": 0.35, "hr": 0.25, "kr": 0.2}
const _THRUST := {"ar": 0.25, "er": -1.5, "al": -0.6, "el": -0.65, "ol": -0.4, "wpn": 1.57, "hl": -0.4, "kl": 0.4,
	"hr": 0.3, "kr": 0.25, "twist": 0.4}
## Kneeling on one knee.
const _KNEEL := {"hl": -1.5, "kl": 1.5, "hr": 0.05, "kr": 1.6, "lean": 0.2, "head": 0.35, "ol": -0.3, "or": -0.3}


## The pose of a move at its own time `t` (0 to 1). `clock` seconds drive what repeats within it.
## `hold` is how the gun in hand is held (hold_of): "", "long", "blow", and for reloading also how it is fed.
static func pose(name: String, t: float, clock: float = 0.0, hold: String = "") -> Dictionary:
	var at_aim: Dictionary = _AIM_LONG if hold == "long" else (_AIM_BLOW if hold == "blow" else _AIM)
	match name:
		"aim":
			return at_aim
		"drawn":
			return _DRAWN
		"ready_blunt":
			return _BLUNT
		"ready_blade":
			return _BLADE
		"ready_thrust":
			return _THRUST
		"blunt":
			return keys(t, [[0.0, _BLUNT],
				[0.34, {"ar": -2.5, "er": -1.1, "al": -2.1, "el": -1.2, "or": -0.2, "wpn": -1.3, "twist": 0.6, "lean": -0.15, "hl": -0.25, "kl": 0.3, "hr": 0.25, "kr": 0.3}],
				[0.5, {"ar": -0.8, "er": -0.1, "al": -0.9, "el": -0.5, "or": -0.35, "wpn": 2.3, "twist": -0.55, "lean": 0.4, "hl": -0.55, "kl": 0.6, "hr": 0.4, "kr": 0.1}],
				[0.66, {"ar": -0.3, "er": -0.4, "al": -0.4, "el": -0.7, "or": -0.45, "wpn": 2.8, "twist": -0.7, "lean": 0.35, "hl": -0.5, "kl": 0.55, "hr": 0.35, "kr": 0.1}],
				[1.0, _BLUNT]])
		"blade":
			return keys(t, [[0.0, _BLADE],
				[0.3, {"ar": -1.9, "er": -1.7, "or": 0.5, "al": -0.8, "el": -1.3, "wpn": -0.6, "twist": 0.45, "hl": -0.3, "kl": 0.35, "hr": 0.25, "kr": 0.2}],
				[0.46, {"ar": -1.15, "er": -0.1, "or": -0.5, "al": -0.2, "el": -1.3, "wpn": 2.0, "twist": -0.5, "lean": 0.25, "hl": -0.45, "kl": 0.5, "hr": 0.35, "kr": 0.15}],
				[0.62, {"ar": -0.5, "er": -0.5, "or": -0.5, "al": -0.2, "el": -1.3, "wpn": 2.6, "twist": -0.55, "lean": 0.2, "hl": -0.4, "kl": 0.45, "hr": 0.3, "kr": 0.15}],
				[1.0, _BLADE]])
		"thrust":
			return keys(t, [[0.0, _THRUST],
				[0.34, {"ar": 0.55, "er": -1.6, "al": -0.35, "el": -0.7, "ol": -0.45, "wpn": 1.55, "twist": 0.7, "lean": -0.08, "hl": -0.2, "kl": 0.25, "hr": 0.25, "kr": 0.5}],
				[0.5, {"ar": -1.35, "er": -0.1, "al": -1.55, "el": -0.05, "ol": -0.3, "wpn": 1.62, "twist": -0.15, "lean": 0.45, "hl": -0.9, "kl": 0.9, "hr": 0.6, "kr": 0.05, "z": 0.12}],
				[0.66, {"ar": -1.35, "er": -0.1, "al": -1.55, "el": -0.05, "ol": -0.3, "wpn": 1.62, "twist": -0.15, "lean": 0.4, "hl": -0.85, "kl": 0.85, "hr": 0.6, "kr": 0.05, "z": 0.1}],
				[1.0, _THRUST]])
		"sling":
			var rest := {"wpn": 0.9, "al": -0.3, "el": -0.5}
			return keys(t, [[0.0, rest], [0.2, {"al": -1.57, "el": 0.0, "ol": 0.0, "ar": -1.45, "er": -0.2, "or": -0.3, "wpn": 0.0, "hl": -0.2, "hr": 0.2, "kl": 0.15, "kr": 0.1}],
				[0.5, _DRAWN], [0.68, _DRAWN],
				[0.73, {"al": -1.75, "el": -0.1, "ar": -0.9, "er": -2.3, "or": 0.6, "wpn": 0.5, "twist": 0.5}], [1.0, _DRAWN]])
		"recoil":
			# A small rise only: the flash and tracer leave level, and must not float off the barrel.
			var kick := at_aim.duplicate()
			kick.merge({"ar": float(at_aim["ar"]) - 0.12, "er": float(at_aim["er"]) - 0.08, "al": float(at_aim["al"]) - 0.12,
				"wpn": -0.14, "lean": -0.08, "head": -0.08, "z": -0.05}, true)
			return keys(t, [[0.0, at_aim], [0.3, at_aim], [0.37, kick], [0.62, at_aim], [1.0, at_aim]])
		"reload":
			# The gun comes down to the belt, and what goes into it says what the free hand does.
			var up := at_aim
			var low := {"ar": -0.15, "er": -1.3, "or": -0.15, "wpn": -0.35, "head": 0.4, "lean": 0.12, "al": -0.2, "el": -1.3, "ol": -0.4}
			var belt := low.duplicate()
			belt.merge({"al": 0.15, "el": -0.9, "ol": 0.15}, true)
			var slap := low.duplicate()
			slap.merge({"al": -0.35, "el": -1.45, "wpn": -0.45}, true)
			match hold:
				"shell":  # one round after another from the belt into the broken-open gun
					var open := low.duplicate()
					open.merge({"wpn": 0.5}, true)
					var take := open.duplicate()
					take.merge({"al": 0.15, "el": -0.9, "ol": 0.15}, true)
					var push := open.duplicate()
					push.merge({"al": -0.3, "el": -1.4}, true)
					return keys(t, [[0.0, up], [0.14, open], [0.26, take], [0.38, push], [0.5, take], [0.62, push], [0.74, take],
						[0.86, push], [1.0, up]])
				"draw":  # nose down, both hands haul the string back, then a bolt is laid in
					var down := {"ar": -0.5, "er": -0.5, "al": -0.5, "el": -0.5, "or": -0.2, "ol": -0.25, "wpn": 1.4, "lean": 0.55, "head": 0.3}
					var haul := down.duplicate()
					haul.merge({"ar": -0.15, "er": -1.6, "al": -0.15, "el": -1.6, "lean": 0.2}, true)
					return keys(t, [[0.0, up], [0.18, down], [0.42, haul], [0.6, belt], [0.78, slap], [1.0, up]])
				"dart":  # a dart from the pouch into the mouth end
					var tip := {"ar": -1.0, "er": -1.2, "or": -0.15, "wpn": -0.5, "al": -0.9, "el": -1.3, "ol": -0.35, "head": 0.2}
					var pouch := tip.duplicate()
					pouch.merge({"al": 0.15, "el": -0.9, "ol": 0.15}, true)
					return keys(t, [[0.0, up], [0.2, tip], [0.45, pouch], [0.7, tip], [0.82, tip], [1.0, up]])
			return keys(t, [[0.0, up], [0.16, low], [0.38, belt], [0.6, low], [0.7, slap], [0.8, low], [1.0, up]])
		"shove":
			var ready := {"al": -0.8, "el": -2.0, "ar": -0.8, "er": -2.0, "hl": -0.2, "hr": 0.2, "kl": 0.2, "kr": 0.2}
			return keys(t, [[0.0, {}], [0.25, ready], [0.45, {"al": -1.55, "el": -0.05, "ar": -1.55, "er": -0.05, "lean": 0.35, "hl": -0.7, "kl": 0.7, "hr": 0.5, "z": 0.12}],
				[0.62, {"al": -1.45, "el": -0.2, "ar": -1.45, "er": -0.2, "lean": 0.28, "hl": -0.6, "kl": 0.6, "hr": 0.45, "z": 0.1}], [1.0, {}]])
		"stomp":  # the knee high, then the whole weight down through the heel, both knees giving
			var down := {"hr": -0.7, "kr": 0.75, "hl": -0.35, "kl": 0.9, "lean": 0.48, "head": 0.4, "ol": 0.3, "or": 0.3,
				"al": 0.35, "ar": 0.25, "el": -0.5, "er": -0.5}
			return keys(t, [[0.0, {}], [0.34, {"hr": -1.75, "kr": 1.9, "kl": 0.15, "lean": -0.14, "head": 0.35, "ol": 0.35, "or": 0.35,
				"al": -0.35, "ar": -0.25, "el": -1.0, "er": -1.0}],
				[0.48, down], [0.68, down], [1.0, {}]])
		"kick":  # the knee up, then the sole driven into it, the body leaning away
			var out := {"hr": -1.5, "kr": 0.05, "hl": 0.12, "kl": 0.2, "lean": -0.42, "head": 0.35, "al": -0.8, "ar": 0.6, "el": -0.9,
				"er": -0.6, "ol": 0.5, "or": 0.55, "twist": -0.2, "z": 0.2}
			return keys(t, [[0.0, {}], [0.3, {"hr": -1.6, "kr": 2.1, "kl": 0.2, "lean": -0.1, "al": -0.6, "ar": 0.3, "el": -1.2,
				"er": -1.0, "ol": 0.35, "or": 0.35, "twist": 0.2, "z": -0.08}],
				[0.48, out], [0.64, out], [0.82, {"hr": -1.0, "kr": 1.6, "lean": -0.1, "ol": 0.2, "or": 0.2}], [1.0, {}]])
		"ram":  # drawn back with the arm tucked in, then the whole shoulder thrown at it
			var wind := {"z": -0.35, "twist": -0.55, "lean": -0.1, "tip": 0.08, "hl": -0.35, "kl": 0.55, "hr": 0.4, "kr": 0.5,
				"al": -0.5, "el": -2.0, "ar": 0.15, "er": -2.4, "or": -0.1, "ol": -0.2, "head": 0.1}
			var hit := {"z": 0.42, "twist": 1.35, "lean": 0.38, "tip": -0.28, "hl": -0.9, "kl": 0.85, "hr": 0.7, "kr": 0.15,
				"al": -0.4, "el": -2.1, "ar": 0.35, "er": -2.5, "or": -0.2, "ol": -0.25, "head": 0.25, "look": -1.0, "roll": -0.25}
			var back := {"z": 0.16, "twist": 0.6, "lean": 0.08, "tip": -0.08, "hl": -0.4, "kl": 0.45, "hr": 0.35, "kr": 0.3,
				"al": -0.4, "el": -1.4, "ar": 0.15, "er": -1.8, "look": -0.3}
			return keys(t, [[0.0, {}], [0.3, wind], [0.48, hit], [0.6, hit], [0.76, back], [1.0, {}]])
		"eat", "drink":  # no item: the right hand goes to the mouth
			var low := {"al": 0.0, "ar": -0.35, "er": -1.2, "or": -0.25}
			var mouth := {"al": 0.0, "ar": -1.55, "er": -2.2, "or": -0.15, "erz": -0.85, "head": 0.1}
			if name == "drink":
				mouth["head"] = -0.3
				return keys(t, [[0.0, low], [0.25, mouth], [0.75, mouth], [1.0, low]])
			return keys(t, [[0.0, low], [0.35, mouth], [0.6, mouth], [1.0, low]])
		"craft", "bandage", "work", "cook":  # down on one knee, both hands working in front
			var a := clock * TAU * 2.0 / 1.6
			var p := _KNEEL.duplicate()
			p.merge({"al": -0.65 + sin(a) * 0.12, "el": -1.15 + cos(a) * 0.25, "ar": -0.65 - sin(a) * 0.12, "er": -1.15 - cos(a) * 0.25})
			return p
		"search":  # bent over it, the hands turning things over
			var a := clock * TAU * 1.6
			var down := {"lean": 0.75, "head": 0.1, "hl": -0.5, "kl": 0.6, "hr": 0.1, "kr": 0.35, "ol": -0.15, "or": -0.15,
				"al": -1.35 + sin(a) * 0.25, "el": -0.55 + cos(a) * 0.35, "ar": -1.35 - sin(a) * 0.25, "er": -0.55 - cos(a) * 0.35,
				"twist": sin(a * 0.5) * 0.15}
			return keys(t, [[0.0, {}], [0.2, down], [0.8, down], [1.0, {}]])
		"door":  # the right hand out to the handle, then a push
			return keys(t, [[0.0, {}], [0.35, {"ar": -1.2, "er": -0.75, "al": 0.1, "lean": 0.12, "hl": -0.2, "kl": 0.2, "twist": -0.15}],
				[0.6, {"ar": -1.5, "er": -0.1, "al": 0.15, "lean": 0.3, "hl": -0.5, "kl": 0.5, "hr": 0.35, "twist": -0.35, "z": 0.08}],
				[1.0, {}]])
		"reach":  # both hands out to open it, leaning in
			var out := {"ar": -1.35, "er": -0.35, "al": -1.2, "el": -0.5, "lean": 0.25, "head": 0.1, "hl": -0.2, "kl": 0.2}
			return keys(t, [[0.0, {}], [0.3, out], [0.75, out], [1.0, {}]])
		"reach_up":  # a hand up to the top of something tall
			var up := {"ar": -2.6, "er": -0.25, "al": -1.1, "el": -0.7, "head": -0.35, "lean": -0.06}
			return keys(t, [[0.0, {}], [0.3, up], [0.75, up], [1.0, {}]])
		"crouch":  # down on one knee to it and up again
			var down := _KNEEL.duplicate()
			down.merge({"al": -0.9, "el": -0.8, "ar": -1.05, "er": -0.7})
			return keys(t, [[0.0, {}], [0.3, down], [0.75, down], [1.0, {}]])
		"car":  # duck the head, a leg in, sit down
			return keys(t, [[0.0, {}], [0.3, {"ar": -1.1, "er": -0.6, "al": -0.7, "el": -0.8, "lean": 0.35, "head": 0.2, "hl": -0.3, "kl": 0.4}],
				[0.65, {"lean": 0.6, "head": 0.35, "hr": -1.5, "kr": 1.3, "hl": -0.2, "kl": 0.5, "ar": -1.2, "er": -0.4, "al": -0.9, "el": -0.7, "plant": false, "y": -0.12}],
				[1.0, {"lean": 0.1, "hr": -1.5, "kr": 1.5, "hl": -1.5, "kl": 1.5, "ar": -0.9, "er": -0.8, "al": -0.9, "el": -0.8, "plant": false, "y": -0.35}]])
		"grab":  # struggles while it holds on
			var shake := sin(clock * TAU * 2.0 / 1.2)
			return {"z": -0.06 + shake * 0.03, "lean": -0.2 + shake * 0.1, "twist": shake * 0.2, "al": -1.3, "el": -1.2 + shake * 0.2,
				"ar": -1.2, "er": -1.1 - shake * 0.2, "head": -0.2, "roll": -0.35, "hl": -0.35, "kl": 0.4, "hr": 0.45, "kr": 0.3}
		"window":
			return keys(t, [[0.0, {"z": 0.0}],
				[0.16, {"z": 0.2, "al": -1.2, "el": -0.4, "ar": -1.2, "er": -0.4, "lean": 0.35, "kl": 0.4, "kr": 0.4, "hl": -0.2, "hr": -0.2}],
				[0.34, {"z": 0.35, "y": 0.25, "al": -0.9, "ar": -0.9, "lean": 0.75, "hl": -1.9, "kl": 1.6, "hr": 0.2, "kr": 0.4, "plant": false, "head": -0.4}],
				[0.54, {"z": 0.65, "y": 0.38, "al": -0.4, "ar": -0.5, "lean": 0.95, "hl": -1.7, "kl": 1.3, "hr": -1.3, "kr": 2.1, "plant": false, "head": -0.6}],
				[0.72, {"z": 0.97, "y": 0.18, "lean": 0.55, "hl": -0.3, "kl": 0.3, "hr": -1.6, "kr": 1.9, "al": 0.5, "ar": 0.3, "plant": false, "head": -0.2}],
				[0.86, {"z": 1.2, "hl": -0.9, "kl": 1.6, "hr": -0.8, "kr": 1.5, "lean": 0.4, "al": -0.6, "ar": -0.6}],
				[1.0, {"z": 1.3}]])
		"zwindow":  # the dead: hands on the sill, belly over it, head first down the other side and up again
			# The body moves through the window meanwhile (zombie.gd): z holds the middle of it on the sill.
			var idle := {"al": -1.4, "ar": -1.4, "lean": 0.12}
			return keys(t, [[0.0, idle],
				[0.18, {"al": -2.1, "ar": -1.8, "el": -0.5, "er": -0.8, "lean": 0.35, "head": -0.5, "kl": 0.5, "kr": 0.4, "hl": -0.3}],
				[0.36, {"pitch": 0.65, "y": 0.45, "z": -0.45, "al": -2.5, "ar": -2.2, "lean": 0.3, "hl": -0.9, "kl": 1.2, "kr": 0.3, "head": -0.8, "plant": false}],
				[0.54, {"pitch": 1.5, "y": 1.08, "z": -0.9, "al": -2.6, "ar": -2.9, "ol": 0.35, "or": 0.25, "hl": 0.15, "kl": 0.7, "hr": -0.4, "kr": 1.1, "head": -1.0, "roll": 0.3, "plant": false}],
				[0.72, {"pitch": 2.1, "y": 0.95, "z": -0.55, "al": -3.0, "ar": -2.8, "el": -0.9, "er": -0.6, "hl": 0.5, "kl": 0.9, "hr": 0.1, "kr": 0.6, "head": -0.9, "tip": 0.15, "plant": false}],
				[0.86, {"pitch": 1.2, "y": 0.18, "z": -0.15, "al": -1.9, "ar": -1.7, "el": -1.1, "er": -0.9, "hl": -0.7, "kl": 1.5, "hr": -0.3, "kr": 1.2, "head": -0.7, "plant": false}],
				[1.0, idle]])
		"pry":
			var rest := {"ar": -0.95, "er": -0.7, "al": -1.0, "el": -0.75, "ol": -0.4, "or": -0.15, "wpn": 1.75, "hl": -0.45, "kl": 0.45, "hr": 0.4, "kr": 0.2, "lean": 0.2}
			var heave := rest.duplicate()
			heave.merge({"ar": -0.55, "er": -1.35, "al": -0.55, "el": -1.4, "wpn": 1.35, "lean": -0.25, "twist": 0.3, "hl": -0.6, "kl": 0.3, "hr": 0.35, "kr": 0.6, "z": -0.1}, true)
			var through := rest.duplicate()
			through.merge({"lean": -0.35, "ar": -0.3, "er": -1.2, "al": -0.4, "wpn": 0.9, "z": -0.1, "twist": 0.4}, true)
			return keys(t, [[0.0, rest], [0.2, heave], [0.34, rest], [0.56, heave], [0.66, through], [0.8, through], [1.0, rest]])
		"ride":  # astride a motorcycle or quad, hands on the bars
			return {"lean": 0.28, "head": -0.2, "hl": -1.35, "hr": -1.35, "kl": 1.4, "kr": 1.4, "ol": 0.28, "or": 0.28,
				"al": -0.85, "ar": -0.85, "el": -0.55, "er": -0.55, "plant": false, "y": -0.38}
		"sleep":  # on the back, breathing
			var b := sin(clock * TAU / 4.0)
			return {"pitch": -1.55, "y": 0.14, "plant": false, "al": -0.05 + b * 0.03, "ar": -0.1, "ol": 0.2, "or": 0.22,
				"hl": -0.06, "kl": 0.1, "hr": -0.02, "kr": 0.05, "roll": 0.3, "head": 0.1 + b * 0.03}
		"lunge":
			var idle := {"al": -1.3, "ar": -1.2, "el": -0.25, "er": -0.25, "lean": 0.15, "roll": 0.15, "hl": -0.1, "kl": 0.2, "kr": 0.15, "hr": 0.05}
			return keys(t, [[0.0, idle],
				[0.3, {"z": -0.15, "al": -0.9, "ar": -0.8, "el": -1.3, "er": -1.3, "lean": -0.2, "head": -0.4, "hl": -0.2, "kl": 0.5, "hr": 0.2, "kr": 0.6}],
				[0.46, {"z": 0.3, "al": -1.85, "ar": -1.7, "ol": 0.3, "or": 0.3, "lean": 0.6, "head": -0.55, "hl": -0.9, "kl": 0.7, "hr": 0.65, "kr": 0.1}],
				[0.58, {"z": 0.32, "al": -1.2, "ar": -1.15, "el": -1.2, "er": -1.2, "ol": -0.25, "or": -0.25, "lean": 0.75, "head": 0.35, "hl": -0.8, "kl": 0.8, "hr": 0.6, "kr": 0.2}],
				[1.0, idle]])
		"stagger":
			var idle := {"al": -1.3, "ar": -1.2, "lean": 0.15, "roll": 0.15}
			return keys(t, [[0.0, idle],
				[0.14, {"z": -0.08, "lean": -0.45, "twist": 0.55, "head": -0.6, "al": -0.3, "ar": 0.4, "ol": 0.8, "or": 0.9, "hl": -0.5, "kl": 0.2, "kr": 0.2}],
				[0.34, {"z": -0.3, "lean": -0.3, "twist": 0.35, "al": -0.7, "ar": 0.1, "ol": 0.6, "or": 0.7, "hl": -0.35, "kl": 0.5, "hr": 0.55, "kr": 0.35}],
				[0.6, {"z": -0.38, "lean": 0.55, "head": 0.4, "al": -0.5, "ar": -0.4, "hl": -0.55, "kl": 0.9, "hr": 0.1, "kr": 0.7}],
				[1.0, idle]])
		"flinch":
			var idle := {"al": -1.3, "ar": -1.2, "lean": 0.15, "roll": 0.15}
			return keys(t, [[0.0, idle], [0.29, idle], [0.38, {"al": -1.0, "ar": -0.8, "lean": -0.25, "head": -0.3, "twist": 0.3, "z": -0.1}], [0.75, idle], [1.0, idle]])
		"fall":
			return keys(t, [[0.0, {"al": -1.3, "ar": -1.2, "lean": 0.15}],
				[0.15, {"lean": -0.45, "head": -0.5, "al": -2.0, "ar": -1.6, "ol": 0.5, "or": 0.5, "hl": -0.4, "kl": 0.2}],
				[0.32, {"pitch": -0.7, "y": 0.05, "hl": -1.0, "kl": 0.9, "hr": -0.3, "kr": 0.4, "al": -2.3, "ar": -2.0, "ol": 0.6, "or": 0.6, "plant": false, "head": 0.3}],
				[0.45, {"pitch": -1.6, "y": 0.2, "hl": -0.6, "kl": 0.7, "hr": -0.15, "al": -2.7, "ar": -2.5, "ol": 0.6, "or": 0.7, "plant": false}],
				[0.55, {"pitch": -1.52, "y": 0.17, "hl": -0.2, "kl": 0.3, "al": -2.8, "ar": -0.3, "ol": 0.7, "or": 1.0, "plant": false, "roll": 0.4}],
				[1.0, {"pitch": -1.55, "y": 0.16, "hl": -0.15, "kl": 0.25, "al": -2.8, "ar": -0.2, "ol": 0.7, "or": 1.05, "plant": false, "roll": 0.45}]])
		"getup":  # up on the hands, one leg drawn under, onto a knee, a push off it and up
			var flat := {"pitch": -1.55, "y": 0.16, "al": -0.2, "ar": -0.3, "ol": 0.8, "or": 0.9, "plant": false}
			var sit := {"y": -0.73, "z": -0.6, "lean": -0.5, "hl": -1.6, "kl": 0.15, "hr": -2.2, "kr": 1.8, "al": 0.9, "ar": 0.85,
				"el": -0.1, "er": -0.1, "ol": 0.35, "or": 0.35, "head": 0.45, "plant": false}
			var tuck := {"y": -0.66, "z": -0.4, "lean": 0.35, "hl": -1.3, "kl": 2.5, "hr": -2.2, "kr": 1.8, "al": 0.5, "ar": -0.9,
				"el": -0.2, "er": -0.6, "ol": 0.4, "twist": 0.35, "head": 0.1, "plant": false}
			var knee := {"z": -0.12, "hl": -1.5, "kl": 1.5, "hr": 0.05, "kr": 1.6, "lean": 0.35, "al": -0.55, "el": -0.7, "ar": -0.75,
				"er": -0.35, "head": -0.1, "y": -0.4, "plant": false}
			var push := {"hl": -0.95, "kl": 1.35, "hr": 0.3, "kr": 0.9, "lean": 0.65, "al": -0.8, "el": -0.3, "ar": -0.8,
				"er": -0.3, "head": -0.45, "y": -0.21, "plant": false}
			return keys(t, [[0.0, flat], [0.08, flat], [0.28, sit], [0.46, tuck], [0.64, knee], [0.8, push], [1.0, {}]])
		"zgetup":  # the dead: bolt upright from the waist, then over onto hands and knee, and lurching up
			var flat := {"pitch": -1.55, "y": 0.16, "al": -0.1, "ar": -0.15, "ol": 0.5, "or": 0.7, "plant": false}
			var stir := flat.duplicate()
			stir.merge({"head": 0.7, "roll": 0.5, "ar": -0.7, "er": -1.2}, true)
			var bolt := {"y": -0.73, "z": -0.6, "lean": 0.05, "hl": -1.57, "kl": 0.05, "hr": -1.57, "kr": 0.2, "al": -1.45,
				"ar": -1.3, "el": -0.1, "er": -0.1, "head": -0.15, "roll": 0.55, "plant": false}
			var roll := {"y": -0.65, "z": -0.4, "lean": 0.75, "twist": 0.6, "tip": 0.2, "hl": -1.3, "kl": 2.4, "hr": -1.5, "kr": 0.5,
				"al": -0.9, "ar": 0.35, "el": -0.2, "er": -0.1, "head": 0.4, "roll": 0.2, "plant": false}
			var crawl := {"z": -0.12, "hl": -1.5, "kl": 1.5, "hr": 0.05, "kr": 1.6, "lean": 1.15, "al": -1.5, "ar": -1.35, "el": -0.1,
				"er": -0.25, "head": -0.9, "roll": -0.2, "y": -0.4, "plant": false}
			var lurch := {"hl": -0.6, "kl": 1.15, "hr": 0.2, "kr": 0.8, "lean": 0.85, "al": -0.35, "ar": -0.2, "head": 0.45,
				"roll": 0.55, "tip": -0.12, "y": -0.14, "plant": false}
			return keys(t, [[0.0, flat], [0.08, flat], [0.2, stir], [0.36, bolt], [0.46, bolt], [0.58, roll], [0.72, crawl],
				[0.86, lurch], [1.0, {"lean": 0.15, "al": -1.3, "ar": -1.2, "roll": 0.15}]])
		"death":
			return keys(t, [[0.0, {}], [0.15, {"lean": -0.2, "head": -0.4, "al": -0.5, "ar": -0.3, "ol": 0.5, "or": 0.6}],
				[0.32, {"hl": -0.8, "kl": 1.6, "hr": -0.6, "kr": 1.3, "lean": 0.35, "head": 0.5, "ol": 0.3, "or": 0.3}],
				[0.55, {"pitch": -1.5, "y": 0.17, "z": -0.1, "hl": -0.15, "kl": 0.35, "hr": 0.0, "plant": false, "ol": 1.0, "or": 1.3, "al": -0.3, "roll": 0.5}],
				[1.0, {"pitch": -1.57, "y": 0.15, "z": -0.1, "hl": -0.1, "kl": 0.25, "plant": false, "ol": 0.9, "or": 1.35, "al": -0.2, "roll": 0.65}]])
	return {}
