extends SceneTree
## Walks a scripted route across a map in a real game world and reports frame time, chunk build cost, memory.
## Usage: godot [--headless] --path . --script res://tools/benchmark.gd -- [map] [speed m/s] [view distance 0-3] [drive]
## With `drive` (City only) the route is driven in a real sedan at its top speed along the CBD street z = -29, with
## vehicle streaming on, then 8 more vehicles are made at once to measure what loaded vehicles cost in memory.
## Without --headless it also reports draw calls (headless renders nothing, so GPU time is not measured).
## Output: printed, and written to build/bench_<map>.txt.

const ROUTE := [Vector3(-700, 0, -700), Vector3(-700, 0, 16), Vector3(290, 0, 16), Vector3(304, 0, 40),
	Vector3(304, 0, 690), Vector3(-500, 0, 690)]  # west edge, highway, over the river, south along the highway, port

const DriveHelper := preload("res://tests/drive_helper.gd")
const DRIVE_START := Vector3(-440, 0, -29)  # west end of the CBD street
const DRIVE_END_X := -96.0  # east end of the CBD
const DRIVE_LANE_Z := -29.0

var map_name := "city"
var speed := 20.0
var frames := 0
var booted := false
var player
var world
var leg := 0
var times: Array[float] = []
var stalls33 := 0
var stalls100 := 0
var peak_mem := 0.0
var peak_nodes := 0
var peak_draw := 0
var peak_chunks := 0
var started_usec := 0
var load_wait := 0
var last_usec := 0
var drive_mode := false
var drive_stage := 0
var drive_vid := ""
var car
var drive_wait := 0
var peak_vehicles := 0
var reported := false


func _process(_engine_delta: float) -> bool:
	if reported:
		return false
	# Wall-clock frame time: the engine's delta can be smoothed or fixed (headless), this cannot.
	var now := Time.get_ticks_usec()
	var delta := float(now - last_usec) / 1e6 if last_usec > 0 else 0.016
	last_usec = now
	frames += 1
	if not booted:
		booted = true
		var args := OS.get_cmdline_user_args()
		if args.size() > 0:
			map_name = args[0]
		if args.size() > 1:
			speed = float(args[1])
		if args.size() > 2:
			root.get_node("/root/Settings").view_distance = int(args[2])
		drive_mode = args.has("drive")
		root.get_node("/root/GameState").map_name = map_name
		var net = root.get_node("/root/Net")
		net.pending_load = {}
		net.host()
		change_scene_to_file("res://scenes/world.tscn")
		return false
	world = current_scene
	if world == null or world.name != "World":
		return false
	if player == null:
		player = get_first_node_in_group("local_player")
		if player == null:
			return false
		player.create_character({"profession": "carpenter", "gender": "male", "hair_style": "short"})
		player.invulnerable = true
		player.collision_mask = 0  # fly through trees and walls: the route is a straight line, not a walkable path
		player.position = ROUTE[0]
		return false
	if load_wait < 120:  # let the start area stream in before timing
		load_wait += 1
		return false
	if drive_mode and drive_stage < 4:
		_drive_setup()
		return false
	if started_usec == 0:
		started_usec = Time.get_ticks_usec()
		world.chunk_stats = {"built": 0, "total_ms": 0.0, "max_ms": 0.0}
	times.append(delta * 1000.0)
	if frames % 300 == 0:
		print("... leg %d, pos %s, chunks %d, last frame %.1f ms" % [leg, str(player.position.round()), world._chunks.size(), delta * 1000.0])
	if delta > 0.1:
		stalls100 += 1
	elif delta > 0.033:
		stalls33 += 1
	peak_mem = maxf(peak_mem, OS.get_static_memory_usage() / 1048576.0)
	peak_nodes = maxi(peak_nodes, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
	peak_draw = maxi(peak_draw, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	peak_chunks = maxi(peak_chunks, world._chunks.size())
	if drive_mode:
		peak_vehicles = maxi(peak_vehicles, get_nodes_in_group("vehicles").size())
		player.controls.move_vector = DriveHelper.input_for(car, car.position.x + 9.0, DRIVE_LANE_Z, float(car.stats["max_speed"]))
		if car.position.x >= DRIVE_END_X:
			player.controls.move_vector = Vector2.ZERO
			_report()
		return false
	var to: Vector3 = ROUTE[leg + 1] - player.position
	to.y = 0.0
	var step := speed * delta
	if to.length() <= step:
		player.position = ROUTE[leg + 1]
		leg += 1
		if leg + 1 >= ROUTE.size():
			_report()
			return false
	else:
		player.position += to.normalized() * step
	player.position.y = 0.0
	return false


## Gets the host player into a sedan at the west end of the CBD street: find one, walk up, enter, move it to the start.
func _drive_setup() -> void:
	match drive_stage:
		0:
			player.position = DRIVE_START  # vehicles exist only where somebody has been
			drive_wait += 1
			if drive_wait <= 180:
				return  # the host is still reading the chunks around the start
			var best := 1e9
			for k in world.vehicle_state:
				var st: Dictionary = world.vehicle_state[k]
				var d: float = (st["pos"] as Vector3).distance_to(DRIVE_START)
				if str(st["type"]) == "sedan" and d < best:
					best = d
					drive_vid = k
			player.position = (world.vehicle_state[drive_vid]["pos"] as Vector3) + Vector3(2.8, 0, 0)
			drive_wait = 0
			drive_stage = 1
		1:
			drive_wait += 1
			car = world._vehicle_nodes.get(drive_vid)
			if car != null and drive_wait > 90:
				player.inv.add("key:%s:%s" % [car.type, drive_vid], 1)
				car.interact(player)
				drive_wait = 0
				drive_stage = 2
		2:
			drive_wait += 1
			if player.driving != null:
				car.collision_mask = 0  # the street is full of parked vehicles: fly through them, the benchmark measures streaming
				car.position = DRIVE_START
				car.rotation.y = PI * 0.5
				car.fuel = car.max_fuel
				drive_wait = 0
				drive_stage = 3
			elif drive_wait > 600:
				push_error("benchmark: could not get into the vehicle")
				quit(1)
		3:
			drive_wait += 1
			if drive_wait > 150:  # let the street stream in around the new position
				drive_stage = 4
				load_wait = 120
				world.chunk_stats = {"built": 0, "total_ms": 0.0, "max_ms": 0.0}
				started_usec = 0


func _report() -> void:
	reported = true
	var sorted := times.duplicate()
	sorted.sort()
	var n := sorted.size()
	var total := 0.0
	for t in times:
		total += t
	var cs: Dictionary = world.chunk_stats
	var lines := [
		"map %s, speed %.0f m/s, view distance %d (radius %d chunks)" % [map_name, speed,
			root.get_node("/root/Settings").view_distance, root.get_node("/root/Settings").load_radius()],
		"frames %d in %.1f s" % [n, float(Time.get_ticks_usec() - started_usec) / 1e6],
		"frame ms: avg %.2f, p50 %.2f, p95 %.2f, p99 %.2f, max %.2f" % [total / n, sorted[n / 2], sorted[int(n * 0.95)], sorted[int(n * 0.99)], sorted[n - 1]],
		"frames over 33 ms: %d, over 100 ms: %d" % [stalls33 + stalls100, stalls100],
		"chunks built %d, main-thread ms: avg %.2f, max %.2f; most chunks loaded at once %d" % [cs["built"], cs["total_ms"] / maxf(1.0, cs["built"]), cs["max_ms"], peak_chunks],
		"peak static memory %.0f MB, peak nodes %d, peak draw calls %d%s" % [peak_mem, peak_nodes, peak_draw, " (headless: not measured)" if DisplayServer.get_name() == "headless" else ""],
		"zombies at end %d" % get_nodes_in_group("zombies").size(),
	]
	if drive_mode:
		lines.append("driven in a sedan at %.1f m/s along the CBD street, most vehicle nodes loaded at once %d" % [float(car.stats["max_speed"]), peak_vehicles])
		lines.append(await _vehicle_memory())
	for l in lines:
		print(l)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build"))
	var f := FileAccess.open("res://build/bench_%s.txt" % map_name, FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	quit(0)


## Makes 8 more vehicle nodes at once and reports what they cost in memory and nodes.
func _vehicle_memory() -> String:
	await process_frame
	await process_frame
	var mem0 := OS.get_static_memory_usage() / 1048576.0
	var nodes0 := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var loaded0 := get_nodes_in_group("vehicles").size()
	var made: Array = []
	for k in world.vehicle_state:
		if made.size() >= 8:
			break
		if not world._vehicle_nodes.has(k):
			world._stream_vehicle(k, true)
			made.append(k)
	await process_frame
	await process_frame
	var mem1 := OS.get_static_memory_usage() / 1048576.0
	var nodes1 := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var loaded1 := get_nodes_in_group("vehicles").size()
	return "8 more vehicles: loaded %d -> %d, memory +%.1f MB (%.2f MB each), nodes +%d (%.0f each)" % [loaded0, loaded1,
		mem1 - mem0, (mem1 - mem0) / maxf(1.0, float(made.size())), nodes1 - nodes0, float(nodes1 - nodes0) / maxf(1.0, float(made.size()))]
