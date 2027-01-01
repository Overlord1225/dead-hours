extends SceneTree
## Cross-City drive test client (Phase 7.8), started by tests/run_city_drive.ps1 against a dedicated City server.
## Args after "--": <role A|B|C> <port> <result file>
##   A  driver: pours a can into a pickup parked near a gas station, drives to the pump and fuels up, drives on
##      down the road into streets that were not loaded when it set off, parks and gets out. Writes where the vehicle stands to the result file.
##   B  passenger: rides along the whole way and gets out at the destination.
##   C  joins after the server restarted from its save and checks the vehicle stands where A left it.

const DriveHelper := preload("res://tests/drive_helper.gd")
const MapData := preload("res://scripts/map_data.gd")
const VehicleDB := preload("res://scripts/vehicle_db.gd")

# The route, from the map data (maps/city) and its street props: a pickup, the pumps 20 m west of it, and about 500 m of
# road south-east, clear of posts and wrecks. If the map is rebuilt, pick a new one.
const CAR_AT := Vector2(1715.2, -1217.7)
const PUMP_CHUNKS := [Vector2i(52, -39), Vector2i(53, -39)]  # the two pumps stand on either side of a chunk border
const STOP_PT := Vector2(1696.5, -1220.3)  # just south of the pumps
const ROUTE: Array[Vector2] = [STOP_PT, Vector2(1687.5, -1216.8), Vector2(1676.5, -1220.5), Vector2(1633.2, -1250.4),
	Vector2(1620.1, -1256.6), Vector2(1607.3, -1248.6), Vector2(1589.5, -1221.4), Vector2(1578.5, -1209.5),
	Vector2(1565.3, -1194.9), Vector2(1554.5, -1178.5), Vector2(1541.3, -1163.9), Vector2(1519.2, -1131.9),
	Vector2(1469.2, -1070.7), Vector2(1424.8, -1007.9), Vector2(1399.0, -978.1), Vector2(1375.5, -944.5)]
const DEST := Vector2(1375.5, -944.5)
const CRUISE := 9.0  # m/s

var role := "A"
var port := 9124
var out_path := ""
var net
var world
var player
var booted := false
var phase := "join"
var pf := 0  # msec when the phase began
var fails := 0
var vid := ""
var car: Node3D
var pump_id := ""
var pump_pos := Vector2.ZERO
var pump_litres := 0.0
var fuel_before_pump := 0.0
var fuel_start := 0.0
var driven := 0.0
var last_pos := Vector3.ZERO
var best_left := 99999.0
var best_left_at := 0
var seg := 1  # the leg of ROUTE being driven: ROUTE[seg - 1] to ROUTE[seg]
var unloaded := 0  # frames the chunk under the moving vehicle was not loaded
var met := {}  # zombies that came within reach of the vehicle at speed
var max_seat_off := 0.0
var expected := {}
var stage := 0  # step inside a phase, so each action runs once
var frames := 0


func now() -> int:
	return Time.get_ticks_msec()


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func go(p: String) -> void:
	phase = p
	pf = now()
	stage = 0


func bail(msg: String) -> void:
	check(msg, false, "phase=%s car=%s" % [phase, _car_info()])
	finish()


func finish() -> void:
	print("---- client %s done: %d failure(s) ----" % [role, fails])
	quit(1 if fails > 0 else 0)
	phase = "over"


func _car_info() -> String:
	if car == null or not is_instance_valid(car):
		return "none"
	return "frames=%d pos=%s rot=%.2f speed=%.1f hp=%.0f fuel=%.1f flipped=%s driver=%d" % [frames, str(car.position.round()), car.rotation.y, car.speed, car.hp, car.fuel, car.flipped, car.driver]


func _seats() -> Array:
	return world.vehicle_state[vid]["seats"] if vid != "" and world.vehicle_state.has(vid) else []


func _boot() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0] if args.size() > 0 else "A"
	port = int(args[1]) if args.size() > 1 else 9124
	out_path = args[2] if args.size() > 2 else ""
	net = root.get_node("/root/Net")
	net.player_uid = "city-drive-" + role
	net.player_name = "Drive" + role
	print("join() = ", net.join("127.0.0.1", port))
	net.connected.connect(func():
		print("connected (version accepted)")
		change_scene_to_file("res://scenes/world.tscn"))
	pf = now()


## The start vehicle: the pickup, sedan or van that stands where the route begins.
func _pick_vehicle() -> String:
	for k in world.vehicle_state:
		var st: Dictionary = world.vehicle_state[k]
		var p: Vector3 = st["pos"]
		if str(st["type"]) in ["pickup", "sedan", "van"] and Vector2(p.x, p.z).distance_to(CAR_AT) < 3.0:
			return k
	return ""


## Pick the gas station pump with the most fuel. Pumps roll their litres from the world seed and their id, so
## this client can work out what the host holds without asking.
func _pick_pump() -> void:
	var city = MapData.load_map("city")
	var containers: Array = []
	for c in PUMP_CHUNKS:
		containers.append_array(city.plan(c)["containers"])
	var best := -1.0
	for ct in containers:
		if str(ct["kind"]) != "pump":
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = absi(root.get_node("/root/GameState").world_seed ^ str(ct["id"]).hash()) + 7
		var litres := VehicleDB.pump_litres(rng.randf(), rng.randf())
		if litres > best:
			best = litres
			pump_id = str(ct["id"])
			pump_pos = ct["pos"]
			pump_litres = litres

func _car_node() -> Node3D:
	return world._vehicle_nodes.get(vid)


func _tank_of(c: Node3D) -> Node:
	for ch in c.get_children():
		if ch.get("vehicle") == c:
			return ch
	return null


func _track_motion() -> void:
	if car == null or not is_instance_valid(car):
		return
	if last_pos != Vector3.ZERO:
		driven += car.position.distance_to(last_pos)
	last_pos = car.position
	for z in get_nodes_in_group("zombies"):
		if is_instance_valid(z) and absf(car.speed) > 3.0 and z.position.distance_to(car.position) < 3.5:
			met[z.name] = true


func _drive_to(tx: float, tz: float, v_des: float) -> void:
	player.controls.move_vector = DriveHelper.input_for(car, tx, tz, v_des)


func _chunk(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / 32.0), floori(z / 32.0))


## Metres of ROUTE still to drive.
func _left() -> float:
	var d := Vector2(car.position.x, car.position.z).distance_to(ROUTE[seg])
	for i in range(seg + 1, ROUTE.size()):
		d += ROUTE[i - 1].distance_to(ROUTE[i])
	return d


## Steers along ROUTE: aims a little way ahead of where the vehicle is beside the leg, slower into a bend.
func _follow(v_des: float) -> void:
	var at := Vector2(car.position.x, car.position.z)
	var a := ROUTE[seg - 1]
	var b := ROUTE[seg]
	var along := (at - a).dot((b - a).normalized())
	if seg < ROUTE.size() - 1 and (along > a.distance_to(b) - 4.0 or at.distance_to(b) < 5.0):
		seg += 1
		return _follow(v_des)
	var ahead := maxf(along, 0.0) + 7.0
	var aim := a + (b - a).normalized() * ahead
	if ahead > a.distance_to(b):
		aim = b if seg == ROUTE.size() - 1 else b + (ROUTE[seg + 1] - b).normalized() * (ahead - a.distance_to(b))
	var off := absf(angle_difference(car.rotation.y, atan2(aim.x - at.x, aim.y - at.y)))
	_drive_to(aim.x, aim.y, 3.0 if off > 0.35 else v_des)


func _process(_delta: float) -> bool:
	if not booted:
		booted = true
		_boot()
		return false
	world = current_scene
	frames += 1
	if phase == "over":
		return false
	if phase == "join":
		var ok: bool = world != null and world.name == "World" and world._world_ready and get_first_node_in_group("local_player") != null
		if ok:
			player = get_first_node_in_group("local_player")
			player.create_character({"profession": "security_guard"})
			player.invulnerable = true
			check("%s joined the City server and got the world" % role, not world.multiplayer.is_server() and root.get_node("/root/GameState").map_name == "city")
			go("peers" if role != "C" else "verify")
		elif now() - pf > 90000:
			bail("joined the City server")
		return false
	if role == "A":
		_run_a()
	elif role == "B":
		_run_b()
	else:
		_run_c()
	return false


# ---------------------------------------------------------------- driver

func _run_a() -> void:
	var p = player
	match phase:
		"peers":
			if get_nodes_in_group("players").size() >= 2:
				p.position = Vector3(CAR_AT.x + 8.0, 0.0, CAR_AT.y)  # vehicles exist only where somebody has been
				go("scout")
			elif now() - pf > 120000:
				bail("A sees the passenger join")
		"scout":
			if now() - pf > 6000:
				vid = _pick_vehicle()
				check("A found the vehicle at the start of the route", vid != "", str(world.vehicle_state.size()))
				if vid == "":
					finish()
					return
				_pick_pump()
				check("A found a pump with fuel at the gas station", pump_id != "" and pump_litres >= 1.0, "%s %.1f L" % [pump_id, pump_litres])
				fuel_start = float(world.vehicle_state[vid]["fuel"])
				p.position = (world.vehicle_state[vid]["pos"] as Vector3) + Vector3(2.8, 0, 0)
				go("car_node")
		"car_node":
			car = _car_node()
			if car != null and now() - pf > 2500:
				check("the vehicle streamed in near A", true)
				go("pour")
			elif now() - pf > 30000:
				bail("the vehicle streamed in near A")
		"pour":
			if stage == 0:
				stage = 1
				p.inv.add("fuel_can", 1)
				var tank := _tank_of(car)
				check("the vehicle has a fuel flap", tank != null)
				if tank == null:
					finish()
					return
				tank.interact(p)
			elif float(world.vehicle_state[vid]["fuel"]) >= fuel_start + 9.0:
				check("A poured a can into the tank (+10 L)", true)
				go("enter")
			elif now() - pf > 8000:
				bail("A poured a can into the tank")
		"enter":
			if stage == 0:
				stage = 1
				p.inv.add(VehicleDB.key_id(car.type, vid), 1)
				car.interact(p)
			elif p.driving != null:
				check("A sits in the driver seat", true)
				go("wait_b")
			elif now() - pf > 8000:
				bail("A sits in the driver seat")
		"wait_b":
			p.controls.move_vector = Vector2.ZERO
			if int(_seats()[1]) != 0:
				check("the passenger is seated next to A", true)
				last_pos = Vector3.ZERO
				go("pump_in")
			elif now() - pf > 60000:
				bail("the passenger is seated")
		"pump_in":
			_track_motion()
			var d := Vector2(car.position.x - STOP_PT.x, car.position.z - STOP_PT.y).length()
			_drive_to(STOP_PT.x, STOP_PT.y, clampf(d * 0.4, 1.5, 4.0))
			if d < 2.0:
				p.controls.move_vector = Vector2.ZERO
				go("pump_stop")
			elif now() - pf > 60000 or car.flipped:
				bail("A pulls up at the pump")
		"pump_stop":
			p.controls.move_vector = Vector2.ZERO
			if absf(car.speed) < 0.2 and now() - pf > 400:
				var d := Vector2(car.position.x - pump_pos.x, car.position.z - pump_pos.y).length()
				check("the vehicle stopped within reach of the pump", d < 7.0, "%.1f m" % d)
				p.exit_vehicle()
				go("pump_exit")
			elif now() - pf > 10000:
				bail("the vehicle stops at the pump")
		"pump_exit":
			if now() - pf > 1500:
				check("A got out and the passenger stayed in", p.driving == null and int(_seats()[0]) == 0 and int(_seats()[1]) != 0, str(_seats()))
				p.position = Vector3(pump_pos.x, 0.0, pump_pos.y + 1.6)
				go("pump_use")
		"pump_use":
			if stage == 0 and now() - pf > 1500:
				stage = 1
				fuel_before_pump = float(world.vehicle_state[vid]["fuel"])
				world.use_pump(pump_id, p)
			elif stage == 1 and float(world.vehicle_state[vid]["fuel"]) > fuel_before_pump + minf(pump_litres, car.max_fuel - fuel_before_pump) - 1.0:
				var got: float = float(world.vehicle_state[vid]["fuel"]) - fuel_before_pump
				check("the pump filled the tank (%.0f L from a %.0f L pump)" % [got, pump_litres], got >= 0.5)
				go("pump_in2")
			elif now() - pf > 8000:
				bail("the pump fills the vehicle")
		"pump_in2":
			if stage == 0:
				stage = 1
				p.position = car.position + Vector3(2.6, 0, 0)
			elif stage == 1 and now() - pf > 1800:
				stage = 2
				car.interact(p)
			elif p.driving != null:
				best_left = _left()
				best_left_at = now()
				check("the end of the route is not loaded yet", not world._chunks.has(_chunk(DEST.x, DEST.y)))
				go("cruise")
			elif now() - pf > 8000:
				bail("A gets back in")
		"cruise":
			_track_motion()
			if not world._chunks.has(_chunk(car.position.x, car.position.z)):
				unloaded += 1
			var remaining := _left()
			_follow(clampf(remaining * 0.45, 2.0, CRUISE))
			if remaining < best_left - 2.0:
				best_left = remaining
				best_left_at = now()
			if seg == ROUTE.size() - 1 and remaining < 4.0:
				p.controls.move_vector = Vector2.ZERO
				go("park")
			elif (now() - best_left_at > 15000 and remaining > 12.0) or car.flipped or now() - pf > 150000:
				bail("A drives on to the end of the route")
		"park":
			p.controls.move_vector = Vector2.ZERO
			if absf(car.speed) < 0.2 and now() - pf > 300:
				var d := Vector2(car.position.x, car.position.z).distance_to(DEST)
				check("A reached the end of the route", d < 15.0, "%.0f m off" % d)
				check("the trip was about 500 m long", driven > 400.0 and driven < 700.0, "%.0f m" % driven)
				check("the streets streamed in ahead of the vehicle", unloaded == 0 and world._chunks.has(_chunk(DEST.x, DEST.y)), "%d frames on unloaded ground" % unloaded)
				check("the vehicle was not wrecked on the way", car.hp > 0.0 and not car.flipped, _car_info())
				p.exit_vehicle()
				go("exit")
			elif now() - pf > 10000:
				bail("the vehicle stops at the end of the route")
		"exit":
			if now() - pf > 1500:
				check("A got out and the vehicle is parked", p.driving == null and int(_seats()[0]) == 0)
				go("wait_b_out")
		"wait_b_out":
			var empty: bool = _seats().count(0) == _seats().size()
			if empty and now() - pf > 1500:
				check("the passenger got out too", true)
				var st: Dictionary = world.vehicle_state[vid]
				var pos: Vector3 = st["pos"]
				check("the host holds the parked position", pos.distance_to(car.position) < 1.5, "%s vs %s" % [str(pos), str(car.position)])
				var killed := 0
				for k in met:
					if get_nodes_in_group("zombies").filter(func(z): return z.name == k).is_empty():
						killed += 1
				print("info: zombies near the vehicle at speed: %d, gone afterwards: %d, driven %.0f m, hp %.0f, fuel %.1f" % [met.size(), killed, driven, car.hp, float(st["fuel"])])
				var f := FileAccess.open(out_path, FileAccess.WRITE)
				f.store_string(JSON.stringify({"vid": vid, "x": pos.x, "z": pos.z, "rot": float(st["rot"]), "fuel": float(st["fuel"]), "hp": float(st["hp"])}))
				f.close()
				finish()
			elif now() - pf > 30000:
				bail("the passenger gets out")


# ---------------------------------------------------------------- passenger

func _run_b() -> void:
	var p = player
	match phase:
		"peers":
			vid = _pick_vehicle()
			if vid != "" and get_nodes_in_group("players").size() >= 2 and int(world.vehicle_state[vid]["seats"][0]) != 0:
				p.position = (world.vehicle_state[vid]["pos"] as Vector3) + Vector3(3.2, 0, 1.0)
				go("car_node")
			elif now() - pf > 150000:
				bail("B sees the driver take the wheel")
		"car_node":
			car = _car_node()
			if car != null and now() - pf > 2500:
				go("enter")
			elif now() - pf > 30000:
				bail("the vehicle streamed in near B")
		"enter":
			if stage == 0:
				stage = 1
				p.inv.add(VehicleDB.key_id(car.type, vid), 1)
				car.interact(p)
			elif p.riding != null:
				check("B sits in the passenger seat", p.seat_idx == 1)
				go("ride")
			elif now() - pf > 8000:
				bail("B sits in the passenger seat")
		"ride":
			if p.riding == null:
				bail("B stays in the vehicle")
				return
			max_seat_off = maxf(max_seat_off, p.position.distance_to(car.seat_world_pos(p.seat_idx)))
			if Vector2(car.position.x, car.position.z).distance_to(DEST) < 15.0 and int(_seats()[0]) == 0 and absf(car._est_speed) < 0.3 and now() - pf > 3000:
				check("B stayed in the vehicle the whole way, through the pump stop", max_seat_off < 4.0, "off %.2f" % max_seat_off)
				check("B arrived at the end of the route", Vector2(car.position.x, car.position.z).distance_to(DEST) < 15.0, str(car.position))
				p.exit_vehicle()
				go("out")
			elif now() - pf > 280000:
				bail("B rides to the end of the route")
		"out":
			if now() - pf > 1500:
				check("B got out at the end of the route", p.riding == null and not p.in_car and p.position.distance_to(Vector3(DEST.x, 0.0, DEST.y)) < 40.0, str(p.position))
				finish()


# ---------------------------------------------------------------- after the restart

func _run_c() -> void:
	if phase != "verify":
		return
	phase = "running"
	var f := FileAccess.open(out_path, FileAccess.READ)
	if f == null:
		bail("C can read what A saved")
		return
	expected = JSON.parse_string(f.get_as_text())
	f.close()
	vid = str(expected["vid"])
	check("the reloaded world still has the vehicle", world.vehicle_state.has(vid))
	if world.vehicle_state.has(vid):
		var st: Dictionary = world.vehicle_state[vid]
		var pos: Vector3 = st["pos"]
		check("the vehicle stands where it was parked (%.0f, %.0f)" % [expected["x"], expected["z"]], Vector2(pos.x - float(expected["x"]), pos.z - float(expected["z"])).length() < 0.5, str(pos))
		check("the fuel survived the restart", absf(float(st["fuel"]) - float(expected["fuel"])) < 0.2, "%.2f vs %.2f" % [float(st["fuel"]), float(expected["fuel"])])
		check("the vehicle is empty after the restart", (st["seats"] as Array).count(0) == (st["seats"] as Array).size())
		var p = player
		p.position = pos + Vector3(3.0, 0, 0)
		# Wait for the vehicle to stream in and check the node stands in the same place.
		var t0 := now()
		while now() - t0 < 12000 and world._vehicle_nodes.get(vid) == null:
			await create_timer(0.3).timeout
		var n: Node3D = world._vehicle_nodes.get(vid)
		check("the vehicle node appears at the saved place", n != null and Vector2(n.position.x - pos.x, n.position.z - pos.z).length() < 0.6)
	finish()
