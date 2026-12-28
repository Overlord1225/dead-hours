extends RefCounted
## Scripted driving for headless tests and the benchmark: a joystick input that steers a vehicle towards a point,
## holds a speed, and picks a lane that clears the parked vehicles of an east-west road.

const VehicleSim := preload("res://scripts/vehicle_sim.gd")
const VehicleDB := preload("res://scripts/vehicle_db.gd")

const CAR_HALF := 1.0  # half the width of the widest vehicle we drive
const MARGIN := 0.5
const OWN_REACH := 3.0  # the driven vehicle is about this long in front of and behind its centre


## Joystick input (x steers, y is gas when negative) that heads for (tx, tz) at about `v_des` m/s.
## Steering is limited so the vehicle never builds up flip stress. It brakes only when too fast, it never reverses.
static func input_for(car: Node3D, tx: float, tz: float, v_des: float) -> Vector2:
	var want := atan2(tx - car.position.x, tz - car.position.z)  # heading is (sin rot, cos rot)
	var err := wrapf(want - car.rotation.y, -PI, PI)
	var limit := clampf(0.8 * VehicleSim.ROLL_STRESS * VehicleSim.ROLL_REF_SPEED * float(car.stats["roll_limit"]) / maxf(absf(car.speed), 1.0), 0.25, 1.0)
	var y := 0.0
	if car.speed < v_des - 0.4:
		y = -1.0
	elif car.speed > v_des + 0.8:
		y = 0.6
	return Vector2(clampf(-err * 2.0, -limit, limit), y)


## True when a car centred on z at x (and the stretch of road just ahead of it) misses every other vehicle of `vs`
## (a world vehicle_state dictionary).
static func lane_clear(vs: Dictionary, own_id: String, x0: float, x1: float, z: float) -> bool:
	for vid in vs:
		if vid == own_id:
			continue
		var st: Dictionary = vs[vid]
		var p: Vector3 = st["pos"]
		var sz: Vector3 = VehicleDB.stats(str(st.get("type", "sedan")))["size"]
		var rot := float(st["rot"])
		var hx := absf(sin(rot)) * sz.z * 0.5 + absf(cos(rot)) * sz.x * 0.5
		var hz := absf(cos(rot)) * sz.z * 0.5 + absf(sin(rot)) * sz.x * 0.5
		if p.x + hx + OWN_REACH < x0 or p.x - hx - OWN_REACH > x1:
			continue
		if absf(p.z - z) < hz + CAR_HALF + MARGIN:
			return false
	return true


## Z of the lane to aim at on an east-west road centred on base_z, between lo and hi: the one nearest the centre that is
## clear from x to x + reach.
static func lane_z(vs: Dictionary, own_id: String, x: float, reach: float, base_z: float, lo: float, hi: float) -> float:
	for r in [reach, reach * 0.4]:
		for off in [0.0, -1.0, 1.0, -2.0, 2.0, -3.0, 3.0, -4.0, 4.0, -5.0, 5.0]:
			var z: float = base_z + off
			if z >= lo and z <= hi and lane_clear(vs, own_id, x, x + r, z):
				return z
	return base_z
