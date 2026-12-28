extends SceneTree
## Headless unit test: vehicle type data and models (Phase 7.1).
## Run: godot --headless --path <project> --script res://tests/vehicle_unit.gd

const VehicleDB := preload("res://scripts/vehicle_db.gd")
const VehicleModel := preload("res://scripts/vehicle_model.gd")
const VehicleSim := preload("res://scripts/vehicle_sim.gd")
const MapData := preload("res://scripts/map_data.gd")

const REQUIRED := ["name", "seats", "max_fuel", "burn_100m", "idle_burn", "max_speed", "reverse_speed", "accel", "turn", "drag",
	"open", "hp", "trunk_kg", "mass", "roll_limit", "noise_idle", "noise_full", "size", "seat_pos"]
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
	# Driving maths (Phase 7.2): run one second of full gas, brake, reverse, steering and fuel per type.
	var cross := {}
	for t in VehicleDB.TYPES:
		var s: Dictionary = VehicleDB.TYPES[t]
		var sp := 0.0
		for i in 600:  # 10 s at 60 Hz, full gas
			sp = VehicleSim.step_speed(sp, 1.0, s, 1.0 / 60.0, true)
		check(t + ": full gas reaches the top speed", absf(sp - float(s["max_speed"])) < 0.01, str(sp))
		var half := 0.0
		for i in 60:
			half = VehicleSim.step_speed(half, 1.0, s, 1.0 / 60.0, true)
		check(t + ": one second of gas gives accel m/s", absf(half - float(s["accel"])) < 0.05, str(half))
		var braked := sp
		for i in 30:
			braked = VehicleSim.step_speed(braked, -1.0, s, 1.0 / 60.0, true)
		check(t + ": half a second of brake slows it by 1 accel", absf((sp - braked) - float(s["accel"]) * VehicleSim.BRAKE_FACTOR * 0.5) < 0.05, str(braked))
		var rv := 0.0
		for i in 600:
			rv = VehicleSim.step_speed(rv, -1.0, s, 1.0 / 60.0, true)
		check(t + ": reverse stops at the reverse speed", absf(rv + float(s["reverse_speed"])) < 0.01, str(rv))
		var coast := sp
		for i in 60 * 30:
			coast = VehicleSim.step_speed(coast, 0.0, s, 1.0 / 60.0, true)
		check(t + ": letting go of the stick stops it", coast == 0.0)
		var dry := sp
		for i in 60 * 30:
			dry = VehicleSim.step_speed(dry, 1.0, s, 1.0 / 60.0, false)
		check(t + ": no fuel means no gas, the car rolls to a stop", dry == 0.0)
		check(t + ": no steering at a standstill", VehicleSim.yaw_delta(1.0, 0.0, s, 0.1) == 0.0)
		check(t + ": right steer turns clockwise, reversing flips it", VehicleSim.yaw_delta(1.0, 8.0, s, 0.1) < 0.0 and VehicleSim.yaw_delta(1.0, -3.0, s, 0.1) > 0.0)
		cross[t] = VehicleSim.yaw_delta(1.0, minf(float(s["max_speed"]), 6.0), s, 1.0)
		var litres := 0.0
		for i in 60 * 10:  # 10 s at the top speed
			litres += VehicleSim.fuel_burn(float(s["max_speed"]), s, 1.0 / 60.0)
		var metres: float = float(s["max_speed"]) * 10.0
		check(t + ": fuel burn matches litres per 100 m", absf(litres - (metres * float(s["burn_100m"]) / 100.0 + float(s["idle_burn"]) * 10.0)) < 0.01, str(litres))
		check(t + ": a full tank drives at least 5 km", float(s["max_fuel"]) / (float(s["burn_100m"]) / 100.0) >= 5000.0)
	check("the tricycle turns tighter than the jeepney", absf(cross["tricycle"]) > absf(cross["jeepney"]))
	# Damage, flipping and repair (Phase 7.4).
	for t in VehicleDB.TYPES:
		var s: Dictionary = VehicleDB.TYPES[t]
		check(t + ": hp states", VehicleSim.hp_state(float(s["hp"]), s) == "ok" and VehicleSim.hp_state(float(s["hp"]) * 0.49, s) == "damaged" and VehicleSim.hp_state(0.0, s) == "wrecked")
		check(t + ": a damaged vehicle is slower", VehicleSim.top_mult(float(s["hp"]) * 0.3, s) < 1.0 and VehicleSim.top_mult(float(s["hp"]), s) == 1.0)
		var sp := 0.0
		for i in 600:
			sp = VehicleSim.step_speed(sp, 1.0, s, 1.0 / 60.0, true, VehicleSim.DAMAGED_TOP_MULT)
		check(t + ": damaged top speed is 75%", absf(sp - float(s["max_speed"]) * 0.75) < 0.01)
		check(t + ": a slow bump costs nothing, a hard hit costs hp", VehicleSim.crash_hp(4.0, s) == 0.0 and VehicleSim.crash_hp(float(s["max_speed"]), s) > 0.0)
		check(t + ": one crash at top speed does not wreck it from full", VehicleSim.crash_hp(float(s["max_speed"]), s) < float(s["hp"]))
		check(t + ": running over a zombie at speed costs a little hp", VehicleSim.zombie_hp_cost(float(s["max_speed"]), s) < float(s["hp"]) * 0.2)
		# Steering at one speed for 3 s: find the lowest speed at which full lock flips it.
		var flip_speed := 99.0
		for k in range(40, 200):
			var v: float = float(k) / 10.0
			var acc := 0.0
			for i in 180:
				acc = VehicleSim.roll_step(acc, 1.0, v, s, 1.0 / 60.0)
			if acc > VehicleSim.ROLL_FLIP:
				flip_speed = v
				break
		cross["flip_" + t] = flip_speed
		check(t + ": steering gently never flips it", VehicleSim.roll_step(0.0, 0.3, float(s["max_speed"]), s, 3.0) <= VehicleSim.ROLL_FLIP)
		check(t + ": a hard side hit flips it, a glancing one does not", VehicleSim.side_flips(15.0, 0.95, s) and not VehicleSim.side_flips(15.0, 0.3, s) and not VehicleSim.side_flips(2.0, 0.95, s))
	check("zombie damage: nothing when slow, a kill when fast", VehicleSim.zombie_damage(2.0) == 0 and VehicleSim.zombie_damage(8.0) >= 100)
	check("a light vehicle loses more speed on a zombie", VehicleSim.zombie_slow(VehicleDB.TYPES["tricycle"]) < VehicleSim.zombie_slow(VehicleDB.TYPES["jeepney"]))
	check("flip order: tricycle < pickup < jeepney < van < sedan", cross["flip_tricycle"] < cross["flip_pickup"] and cross["flip_pickup"] < cross["flip_jeepney"]
		and cross["flip_jeepney"] < cross["flip_van"] and cross["flip_van"] < cross["flip_sedan"], str([cross["flip_tricycle"], cross["flip_pickup"], cross["flip_jeepney"], cross["flip_van"], cross["flip_sedan"]]))
	check("only the fastest types can flip at all, the sedan only near top speed", cross["flip_sedan"] > 11.0 and cross["flip_tricycle"] < 8.0, str(cross))
	check("crafting shortens repair and righting, and adds hp", VehicleSim.repair_seconds(3) < VehicleSim.repair_seconds(0) and VehicleSim.right_seconds(5) < VehicleSim.right_seconds(0)
		and VehicleSim.repair_amount(5) > VehicleSim.repair_amount(0))
	# Noise and lights (Phase 7.5).
	for t in VehicleDB.TYPES:
		var s: Dictionary = VehicleDB.TYPES[t]
		check(t + ": noise grows with speed from idle to full", VehicleSim.noise_radius(0.0, s, float(s["hp"])) == float(s["noise_idle"])
			and VehicleSim.noise_radius(float(s["max_speed"]), s, float(s["hp"])) == float(s["noise_full"])
			and VehicleSim.noise_radius(float(s["max_speed"]) * 0.5, s, float(s["hp"])) > float(s["noise_idle"]))
		check(t + ": a damaged engine is louder", VehicleSim.noise_radius(5.0, s, float(s["hp"]) * 0.3) > VehicleSim.noise_radius(5.0, s, float(s["hp"])))
		check(t + ": reversing is as loud as going forward", VehicleSim.noise_radius(-5.0, s, float(s["hp"])) == VehicleSim.noise_radius(5.0, s, float(s["hp"])))
		check(t + ": starting the engine is louder than idling", VehicleSim.start_noise_radius(s) > float(s["noise_idle"]))
	check("the horn carries farther than any engine", VehicleSim.HORN_NOISE > float(VehicleDB.TYPES["jeepney"]["noise_full"]))
	check("the jeepney is the loudest and the tricycle the quietest", VehicleDB.TYPES["jeepney"]["noise_full"] > VehicleDB.TYPES["sedan"]["noise_full"]
		and VehicleDB.TYPES["tricycle"]["noise_full"] < VehicleDB.TYPES["sedan"]["noise_full"])
	for t in VehicleDB.TYPES:
		var m: Node3D = VehicleModel.build(t, Color(0.4, 0.4, 0.4))
		check(t + ": model has 4 lamp materials for the lights", (m.get_meta("lamp_mats", []) as Array).size() == 4)
		m.free()
	# Fuel pumps (Phase 7.6).
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var total := 0.0
	var dry := 0
	var lo := 999.0
	var hi := 0.0
	for i in 4000:
		var l := VehicleDB.pump_litres(rng.randf(), rng.randf())
		total += l
		lo = minf(lo, l)
		hi = maxf(hi, l)
		if l < 20.0:
			dry += 1
	check("pump litres average about 100", total / 4000.0 > 85.0 and total / 4000.0 < 115.0, str(total / 4000.0))
	check("pump litres stay between 0 and 180", lo >= 0.0 and hi <= 180.0)
	check("about 15% of the pumps are nearly dry", dry > 4000 * 0.1 and dry < 4000 * 0.2, str(dry))
	check("a can is 10 L", VehicleDB.CAN_LITRES == 10.0)
	var city = MapData.load_map("city")
	check("city loads for the pump check", city.ok(), str(city.errors))
	var pumps := 0
	for tid in ["gas_station", "gas_station_b"]:
		var np: int = (city.templates[tid].get("pumps", []) as Array).size()
		check(tid + " has pumps", np >= 2)
		pumps += np
	var in_city := 0
	var found := {}
	for c in city.data_chunks():
		for ct in city.plan(c)["containers"]:
			if ct["kind"] == "pump":
				in_city += 1
				found[ct["id"]] = true
		city.drop_plan(c)
	check("the City has pumps at its 4 gas stations", in_city >= 8 and found.size() == in_city, str(in_city))
	var kinds := {}
	var fuel_sum := 0.0
	var wreck_hp := 0
	var count := 0
	for v in city.all_vehicles():
		count += 1
		kinds[v["type"]] = int(kinds.get(v["type"], 0)) + 1
		fuel_sum += float(v["fuel"])
		check("vehicle %s has a known type and hp within it" % v["id"], VehicleDB.has_type(v["type"]) and float(v["hp"]) > 0.0 and float(v["hp"]) <= float(VehicleDB.stats(v["type"])["hp"]) + 0.01 and float(v["fuel"]) <= float(VehicleDB.stats(v["type"])["max_fuel"])) if count <= 5 else null
	check("the City has about 353 vehicles", count > 300 and count < 400, str(count))
	check("the City mixes all five vehicle types", kinds.size() == 5, str(kinds))
	check("parked vehicles hold about 25% of the 1,600 L budget", fuel_sum > 250.0 and fuel_sum < 550.0, str(fuel_sum))
	check("the City fuel budget is about 1000 L in pumps", float(in_city) * 100.0 > 700.0 and float(in_city) * 100.0 < 1300.0)
	var db_items = load("res://scripts/loot_tables.gd")
	var ok_items := true
	for table in db_items.LOOT:
		for e in db_items.LOOT[table]:
			if str(e[0]).begins_with("fuel_can") and not (str(e[0]) in ["fuel_can", "fuel_can_empty"]):
				ok_items = false
	check("loot tables use only the two fuel can items", ok_items)
	var full_weight := 0
	for table in db_items.LOOT:
		for e in db_items.LOOT[table]:
			if e[0] == "fuel_can":
				full_weight += int(e[1])
	check("full cans are rare in loot (only in car trunks)", full_weight <= 2, str(full_weight))
	# Keys (Phase 7.6b).
	var kid := VehicleDB.key_id("jeepney", "v_1_2_3")
	check("key ids round trip", VehicleDB.is_key_id(kid) and VehicleDB.key_info(kid)["name"] == "Jeepney key" and VehicleDB.key_info(kid)["key_for"] == "v_1_2_3")
	check("ordinary ids are not keys", not VehicleDB.is_key_id("fuel_can") and not VehicleDB.is_key_id("key:sedan") and VehicleDB.key_info("plank").is_empty())
	check("about 4 in 5 vehicles need a key", VehicleDB.KEYED_SHARE == 0.8 and VehicleDB.KEY_RADIUS < VehicleDB.KEY_RADIUS_WIDE)
	check("hotwire tools exist as items", VehicleDB.HOTWIRE_TOOLS.size() >= 3 and VehicleDB.HOTWIRE_CRAFTING == 2)
	print("vehicle unit done: ", fails, " failure(s)")
	quit(fails)
	return true
