extends SceneTree
## Headless unit test: vehicle type data and models (Phase 7.1).
## Run: godot --headless --path <project> --script res://tests/vehicle_unit.gd

const VehicleDB := preload("res://scripts/vehicle_db.gd")
const VehicleModel := preload("res://scripts/vehicle_model.gd")

const REQUIRED := ["name", "seats", "max_fuel", "burn_100m", "idle_burn", "max_speed", "reverse_speed", "accel", "turn", "drag",
	"hp", "trunk_kg", "mass", "roll_limit", "noise_idle", "noise_full", "size", "seat_pos"]
const DISTRICTS := ["housing", "cbd", "market", "civic", "informal", "port", "outskirts", "highway"]

var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _count_meshes(n: Node) -> int:
	var c := 1 if n is MeshInstance3D else 0
	for ch in n.get_children():
		c += _count_meshes(ch)
	return c


func _process(_delta: float) -> bool:
	check("the five types exist", VehicleDB.TYPES.size() == 5 and VehicleDB.has_type("sedan") and VehicleDB.has_type("pickup")
		and VehicleDB.has_type("jeepney") and VehicleDB.has_type("tricycle") and VehicleDB.has_type("van"))
	for t in VehicleDB.TYPES:
		var s: Dictionary = VehicleDB.TYPES[t]
		var missing := ""
		for k in REQUIRED:
			if not s.has(k):
				missing += k + " "
		check(t + ": has every required key", missing == "", missing)
		if missing != "":
			continue
		check(t + ": seats match the seat positions", int(s["seats"]) == (s["seat_pos"] as Array).size() and int(s["seats"]) >= 1)
		check(t + ": numbers are in range", s["max_fuel"] >= 15.0 and s["max_fuel"] <= 90.0 and s["max_speed"] >= 6.0 and s["max_speed"] <= 20.0
			and s["accel"] > 0.0 and s["turn"] > 0.0 and s["hp"] >= 40.0 and s["trunk_kg"] >= 0.0 and s["roll_limit"] > 0.0 and s["roll_limit"] <= 1.0
			and s["burn_100m"] > 0.0 and s["noise_full"] > s["noise_idle"])
		var size: Vector3 = s["size"]
		var inside := true
		for sp in s["seat_pos"]:
			if absf(sp.x) > size.x * 0.5 + 0.3 or absf(sp.z) > size.z * 0.5:
				inside = false
		check(t + ": seats sit inside the footprint", inside)
		var m: Node3D = VehicleModel.build(t, Color(0.5, 0.2, 0.2))
		check(t + ": model has a body, two lamps and meshes", m.has_node("Body") and m.has_node("LampL") and m.has_node("LampR") and _count_meshes(m) >= 12)
		check(t + ": lamps are at the front", m.get_node("LampL").position.z > 0.5 and m.get_node("LampL").position.x > 0.0 and m.get_node("LampR").position.x < 0.0)
		m.free()
	check("the jeepney is the biggest and the tricycle the smallest", VehicleDB.TYPES["jeepney"]["seats"] == 8 and VehicleDB.TYPES["tricycle"]["hp"] < VehicleDB.TYPES["sedan"]["hp"])
	check("roll limits: tricycle flips easiest, sedan hardest", VehicleDB.TYPES["tricycle"]["roll_limit"] < VehicleDB.TYPES["pickup"]["roll_limit"]
		and VehicleDB.TYPES["pickup"]["roll_limit"] < VehicleDB.TYPES["jeepney"]["roll_limit"]
		and VehicleDB.TYPES["jeepney"]["roll_limit"] < VehicleDB.TYPES["van"]["roll_limit"]
		and VehicleDB.TYPES["van"]["roll_limit"] < VehicleDB.TYPES["sedan"]["roll_limit"])
	check("an unknown type gives the default stats", VehicleDB.stats("nope")["name"] == "Sedan")
	for d in DISTRICTS:
		var ok: bool = VehicleDB.SPAWN_WEIGHTS.has(d)
		if ok:
			for t in VehicleDB.SPAWN_WEIGHTS[d]:
				ok = ok and VehicleDB.has_type(t)
		check("spawn weights for " + d + " name real types", ok)
	var counts := {}
	for i in 1000:
		var t := VehicleDB.pick_type("market", float(i) / 1000.0)
		counts[t] = int(counts.get(t, 0)) + 1
	check("market spawns mostly jeepneys and tricycles", int(counts.get("jeepney", 0)) > 300 and int(counts.get("tricycle", 0)) > 200 and counts.has("van"))
	check("district picks cover only listed types", VehicleDB.pick_type("housing", 0.999) in VehicleDB.SPAWN_WEIGHTS["housing"])
	check("fuel shares add up to 1", absf(VehicleDB.FUEL_SHARE_PUMPS + VehicleDB.FUEL_SHARE_CARS + VehicleDB.FUEL_SHARE_CANS - 1.0) < 0.001)
	print("vehicle unit done: ", fails, " failure(s)")
	quit(fails)
	return true
