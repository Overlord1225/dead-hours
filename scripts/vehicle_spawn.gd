extends RefCounted
## Which vehicles need a key, and where each key is hidden. Pure data: the same world seed, vehicle and containers
## always give the same answer, so it can be worked out again whenever the vehicle's area is visited.

const VehicleDB := preload("res://scripts/vehicle_db.gd")


## The container that holds the key of `vehicle` (a vehicle of a map plan), "" if it is unlocked. `containers` are
## {id, pos: Vector2} in any order. The map's `locked` flag decides if it has one, else KEYED_SHARE need a key.
## A vehicle with no container within KEY_RADIUS_WIDE is left unlocked.
static func key_container(world_seed: int, vehicle: Dictionary, containers: Array) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(world_seed ^ ("keys:%s" % vehicle["id"]).hash()) + 3
	var keyed: bool = bool(vehicle["locked"]) if vehicle.has("locked") else rng.randf() < VehicleDB.KEYED_SHARE
	if not keyed:
		return ""
	var vpos := Vector2((vehicle["pos"] as Vector3).x, (vehicle["pos"] as Vector3).z)
	for radius in [VehicleDB.KEY_RADIUS, VehicleDB.KEY_RADIUS_WIDE]:
		var near: Array = []
		for ct in containers:
			if (ct["pos"] as Vector2).distance_to(vpos) < radius:
				near.append(str(ct["id"]))
		if not near.is_empty():
			near.sort()
			return near[rng.randi() % near.size()]
	return ""
