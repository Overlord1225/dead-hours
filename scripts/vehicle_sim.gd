extends RefCounted
## Driving maths for vehicles as pure static functions, so a headless test can run them without a scene.
## `s` is a VehicleDB stats dictionary. Throttle is in [-1, 1]: positive is gas, negative is brake, then reverse.

const BRAKE_FACTOR := 2.0  # braking while moving forward is this much stronger than accelerating
const REVERSE_FACTOR := 1.0


## New signed speed (m/s, negative is reverse) after one step.
static func step_speed(speed: float, throttle: float, s: Dictionary, delta: float, has_fuel: bool) -> float:
	if not has_fuel:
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
	return clampf(speed, -float(s["reverse_speed"]), float(s["max_speed"]))


## Yaw change in radians for one step. `steer` is in [-1, 1], positive is right. Steering needs speed, is
## reversed when rolling backwards, and gets a little heavier at full speed.
static func yaw_delta(steer: float, speed: float, s: Dictionary, delta: float) -> float:
	var grip := clampf(speed / 4.0, -1.0, 1.0)
	var heavy := 1.0 - 0.35 * clampf(absf(speed) / float(s["max_speed"]), 0.0, 1.0)
	return -steer * float(s["turn"]) * heavy * grip * delta


## Litres burnt in one step with the engine running. The burn grows with the distance covered.
static func fuel_burn(speed: float, s: Dictionary, delta: float) -> float:
	return (float(s["idle_burn"]) + absf(speed) * float(s["burn_100m"]) / 100.0) * delta
