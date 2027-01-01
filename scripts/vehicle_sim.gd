extends RefCounted
## Driving maths for vehicles as pure static functions, so a headless test can run them without a scene.
## `s` is a VehicleDB stats dictionary. Throttle is in [-1, 1]: positive is gas, negative is brake, then reverse.

const BRAKE_FACTOR := 2.0  # braking while moving forward is this much stronger than accelerating
const REVERSE_FACTOR := 1.0


## The share of its top speeds a vehicle reaches on each ground (world.ground_at), by the "class" of its type.
const GROUND := {
	"car": {"road": 1.0, "track": 0.6, "trail": 0.35, "grass": 0.35, "woodlot": 0.25, "forest": 0.2, "paddy": 0.1},
	"pickup": {"road": 1.0, "track": 0.8, "trail": 0.45, "grass": 0.5, "woodlot": 0.35, "forest": 0.25, "paddy": 0.15},
	"motorcycle": {"road": 1.0, "track": 0.9, "trail": 0.75, "grass": 0.6, "woodlot": 0.45, "forest": 0.3, "paddy": 0.2},
	"jeep": {"road": 1.0, "track": 1.0, "trail": 0.65, "grass": 0.85, "woodlot": 0.6, "forest": 0.4, "paddy": 0.35},
	"quad": {"road": 1.0, "track": 1.0, "trail": 0.9, "grass": 0.9, "woodlot": 0.75, "forest": 0.6, "paddy": 0.45},
}
const ROUGH_BRAKE := 8.0  # m/s per second: how hard rough ground brakes a vehicle that comes onto it faster


static func ground_mult(s: Dictionary, kind: String) -> float:
	return float(GROUND[s.get("class", "car")].get(kind, 1.0))


## New signed speed (m/s, negative is reverse) after one step. `ground` is a ground_mult share.
static func step_speed(speed: float, throttle: float, s: Dictionary, delta: float, engine_ok: bool, top_mult: float = 1.0,
		ground: float = 1.0) -> float:
	var was := absf(speed)
	if not engine_ok:
		throttle = minf(throttle, 0.0)  # no engine: no gas, but the brake and the reverse still push
		if throttle == 0.0:
			return move_toward(speed, 0.0, float(s["drag"]) * delta)
	var accel: float = float(s["accel"])
	if throttle > 0.05:
		if speed < 0.0:
			speed += throttle * accel * BRAKE_FACTOR * delta  # gas while rolling backwards brakes first
		else:
			speed += throttle * accel * delta
	elif throttle < -0.05:
		if speed > 0.0:
			speed += throttle * accel * BRAKE_FACTOR * delta
		else:
			speed += throttle * accel * REVERSE_FACTOR * delta
	else:
		speed = move_toward(speed, 0.0, float(s["drag"]) * delta)
	var top: float = float(s["max_speed"]) * top_mult * ground
	var back: float = float(s["reverse_speed"]) * ground
	if ground < 1.0:  # it slows down to the limit instead of jumping there
		top = maxf(top, was - ROUGH_BRAKE * delta)
		back = maxf(back, was - ROUGH_BRAKE * delta)
	return clampf(speed, -back, top)


## Yaw change in radians for one step. `steer` is in [-1, 1], positive is right. Steering needs speed, is
## reversed when rolling backwards, and gets a little heavier at full speed.
static func yaw_delta(steer: float, speed: float, s: Dictionary, delta: float) -> float:
	var grip := clampf(speed / 4.0, -1.0, 1.0)
	var heavy := 1.0 - 0.35 * clampf(absf(speed) / float(s["max_speed"]), 0.0, 1.0)
	return -steer * float(s["turn"]) * heavy * grip * delta


## Litres burnt in one step with the engine running. The burn grows with the distance covered, and rough ground burns
## more per metre in the same proportion as the speed it takes away (`ground` as in step_speed).
static func fuel_burn(speed: float, s: Dictionary, delta: float, ground: float = 1.0) -> float:
	return (float(s["idle_burn"]) + absf(speed) * float(s["burn_100m"]) / 100.0 * (2.0 - ground)) * delta


# ---------------------------------------------------------------- damage, flipping, repair (Phase 7.4)

const DAMAGED_BELOW := 0.5  # hp fraction: below it the vehicle smokes and loses top speed
const DAMAGED_TOP_MULT := 0.75
const ROLL_REF_SPEED := 15.0  # m/s, the sedan's top speed: stress 1.0 is full lock at this speed on a vehicle with roll_limit 1
const ROLL_STRESS := 0.85  # steering stress above this builds up towards a flip
const ROLL_FLIP := 0.03  # built-up amount that flips the vehicle
const SIDE_FLIP := 0.6  # side impact stress that flips it
const FLIP_HP_LOSS := 0.25  # fraction of max hp lost when flipping


## "ok", "damaged" or "wrecked".
static func hp_state(hp: float, s: Dictionary) -> String:
	if hp <= 0.0:
		return "wrecked"
	return "damaged" if hp < float(s["hp"]) * DAMAGED_BELOW else "ok"


static func top_mult(hp: float, s: Dictionary) -> float:
	return DAMAGED_TOP_MULT if hp_state(hp, s) == "damaged" else 1.0


## Hit points lost hitting something solid at `impact` m/s. A heavy vehicle loses less; "crash" scales it.
static func crash_hp(impact: float, s: Dictionary) -> float:
	return maxf(0.0, impact - 4.0) * 7.0 / sqrt(float(s["mass"])) * float(s.get("crash", 1.0))


## Damage a zombie takes when run over at `speed`. Below 3 m/s the vehicle only pushes.
static func zombie_damage(speed: float) -> int:
	if absf(speed) < 3.0:
		return 0
	return int(clampf(absf(speed) * 14.0, 0.0, 200.0))


static func zombie_hp_cost(speed: float, s: Dictionary) -> float:
	return 0.35 * absf(speed) / float(s["mass"])


## Speed factor after hitting a zombie. A light vehicle is slowed more.
static func zombie_slow(s: Dictionary) -> float:
	return clampf(1.0 - 0.15 / float(s["mass"]), 0.5, 0.95)


static func roll_stress(steer: float, speed: float, s: Dictionary) -> float:
	return absf(steer) * absf(speed) / (ROLL_REF_SPEED * float(s["roll_limit"]))


## Build-up of flip danger: grows while the steering stress is high, fades when it is not.
static func roll_step(acc: float, steer: float, speed: float, s: Dictionary, delta: float) -> float:
	var stress := roll_stress(steer, speed, s)
	if stress > ROLL_STRESS:
		return acc + (stress - ROLL_STRESS) * delta
	return maxf(0.0, acc - 0.5 * delta)


## A hit from the side: `lateral` is how much of the hit direction is sideways (0..1).
static func side_flips(speed: float, lateral: float, s: Dictionary) -> bool:
	return lateral > 0.7 and absf(speed) * lateral / (ROLL_REF_SPEED * float(s["roll_limit"])) > SIDE_FLIP


static func repair_seconds(crafting: int) -> float:
	return maxf(3.0, 6.0 - float(crafting))


static func right_seconds(crafting: int) -> float:
	return maxf(4.0, 10.0 - float(crafting))


static func repair_amount(crafting: int) -> float:
	return 40.0 + 10.0 * float(crafting)


# ---------------------------------------------------------------- noise and lights (Phase 7.5)

const HORN_NOISE := 80.0  # metres: zombies this close to a sounding horn come to it
const HORN_COOLDOWN := 2.0  # seconds between two horn blasts of one vehicle
const MAX_LIT_VEHICLES := 4  # headlight spots drawn at once, nearest first


## How far zombies hear a running engine: quiet at idle, loud at full speed, louder when damaged.
static func noise_radius(speed: float, s: Dictionary, hp: float) -> float:
	var f := clampf(absf(speed) / float(s["max_speed"]), 0.0, 1.0)
	var r := lerpf(float(s["noise_idle"]), float(s["noise_full"]), f)
	return r * (1.25 if hp_state(hp, s) == "damaged" else 1.0)


## Burst of noise when somebody starts the engine.
static func start_noise_radius(s: Dictionary) -> float:
	return float(s["noise_idle"]) * 1.6


# ---------------------------------------------------------------- hotwiring (Phase 7.6b)

const HOTWIRE_NOISE_START := 30.0  # metres, heard when somebody starts working on the ignition
const HOTWIRE_NOISE_DONE := 45.0  # metres, heard when the engine catches


static func hotwire_seconds(crafting: int) -> float:
	return maxf(8.0, 17.0 - float(crafting))
