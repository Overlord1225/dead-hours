extends SceneTree
## Headless multiplayer test, host half. Hosts a game and verifies what the client (tests/mp_client.gd)
## does arrives on the host: spawn, movement, doors, loot, building, driving, disconnect.
## Run with tests/run_mp.ps1, or: godot --headless --path <project> --script res://tests/mp_host.gd

const TIMEOUT_MS := 150000

var step := 0
var sf := 0
var t_start := 0
var booted := false
var gs
var net
var world
var player
var client_node
var client_start := Vector3.ZERO
var client_far := 0.0
var car_vid := ""
var car_start := Vector3.ZERO
var car_far := 0.0
var car_was_driven := false
var host_door := ""
var done := {}
var order := [
	"client moves (host sees replicated position)",
	"client display name replicates",
	"client door toggle reaches host",
	"client loot taken from host container",
	"client placed object reaches host",
	"client driver registered on host",
	"driven car position replicates",
	"car released after client exit",
	"client disconnect removes its player",
	"client look replicates (gender, hair, skin, facial hair and its colour)",
	"client profession replicates (the host applies its modifiers)",
	"client item stored in furniture reaches host",
]
var fails := 0
var _disc := false
var had_client := false


func now() -> int:
	return Time.get_ticks_msec()


func mark(name: String, cond: bool) -> void:
	if cond and not done.has(name):
		done[name] = true
		print("PASS  ", name)


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _boot() -> void:
	load("res://scripts/break_in.gd").forced = 0  # OPEN: no locked or boarded doors
	gs = root.get_node("/root/GameState")
	net = root.get_node("/root/Net")
	net.player_uid = "mp-test-host"
	net.player_name = "MPHost"
	net.pending_load = {}
	root.get_node("/root/SaveSystem").dir = "user://mp_test_saves"  # never touch real saves
	print("host() = ", net.host())
	get_multiplayer().peer_disconnected.connect(func(id):
		_disc = true
		print("peer_disconnected ", id, " at ", Time.get_ticks_msec() - t_start, " ms"))
	change_scene_to_file("res://scenes/world.tscn")
	sf = now()


func _process(_delta: float) -> bool:
	if not booted:
		booted = true
		_boot()
		return false
	world = current_scene
	match step:
		0:
			if world != null and world.name == "World" and get_first_node_in_group("local_player") != null:
				player = get_first_node_in_group("local_player")
				check("host world loaded", world._world_ready)
				player.create_character({"profession": "carpenter"})
				player.invulnerable = true
				check("host character created", player.created)
				print("LOCKS ", _locks())
				world.add_corpse("EarlyBody", player.position + Vector3(25, 0, 0), 0.0)  # there before the client joins
				step = 1
				sf = now()
				t_start = now()
		1:
			var others := _client_players()
			if not others.is_empty():
				client_node = others[0]
				had_client = true
				client_start = client_node.position
				check("client joined and spawned on host", true)
				check("client node named after its peer id", int(str(client_node.name)) > 1, str(client_node.name))
				_add_zombie(client_start + Vector3(20, 0, 0))
				step = 2
				sf = now()
				print("host waiting for client actions")
			elif now() - sf > 60000:
				check("client joined and spawned on host", false, "timeout, was the client started?")
				_finish()
		2:
			if now() - sf > 6000:
				var count := get_nodes_in_group("players").size()
				check("rejected old client was not spawned", count == 2, "players=%d" % count)
				var doors := get_nodes_in_group("doors")
				doors.sort_custom(func(a, b): return a.id < b.id)
				if doors.size() > 0:
					host_door = doors[doors.size() - 1].id
					world.request_door(host_door)
				step = 3
		3:
			_watch()
			if done.size() == order.size():
				_finish()
			elif now() - t_start > TIMEOUT_MS:
				_finish()
	return false


## A zombie that appears with the client already in: the one it knocks down.
func _add_zombie(at: Vector3) -> void:
	var z = world.ZOMBIE_SCENE.instantiate()
	z.name = "Z999"
	z.set_meta("kind", "zombie")
	z.position = at
	world.entities.add_child(z, true)
	world._announce_entity(z, "zombie")


## The seeded state of 20 fixed doors, as this side sees them.
func _locks() -> String:
	var BreakIn = load("res://scripts/break_in.gd")
	var was: int = BreakIn.forced
	BreakIn.forced = -1
	var out := ""
	for i in 20:
		out += str(BreakIn.initial(gs.world_seed, "d_%d_0_0" % i))
	BreakIn.forced = was
	return out


func _client_players() -> Array:
	var out: Array = []
	for p in get_nodes_in_group("players"):
		if p != player:
			out.append(p)
	return out


func _watch() -> void:
	var gone: bool = client_node == null or not is_instance_valid(client_node) or not client_node.is_inside_tree()
	if not gone:
		client_far = maxf(client_far, client_node.position.distance_to(client_start))
		mark(order[0], client_far > 2.0)
		mark(order[1], str(client_node.display_name) == "MPClient")
		mark(order[9], client_node.look_gender == "female" and client_node.look_hair == "long" and client_node.look_skin == "#5a3520" \
			and client_node.look_beard == "goatee" and client_node.look_beard_color == "#a8321c")
		mark(order[10], client_node.profession == "security_guard")
	var other_door := false
	for id in world.door_state:
		if id != host_door:
			other_door = true
	mark(order[2], other_door)
	var looted := false
	for cid in world.container_state:
		looted = true
		var st: Dictionary = world.container_state[cid]
		mark(order[11], st.has("cap") and st["items"].any(func(s): return s["id"] == "crate_kit"))
	mark(order[3], looted)
	mark(order[4], world.built.size() > 0)
	for vid in world.vehicle_state:
		var d: int = int(world.vehicle_state[vid]["driver"])
		if d > 1 and car_vid == "":
			car_vid = vid
			car_was_driven = true
			var cn = world._vehicle_nodes.get(vid)
			if cn:
				car_start = cn.position
			mark(order[5], true)
	if car_vid != "":
		var cn2 = world._vehicle_nodes.get(car_vid)
		if cn2:
			car_far = maxf(car_far, cn2.position.distance_to(car_start))
			mark(order[6], car_far > 1.0)
		if car_was_driven and int(world.vehicle_state[car_vid]["driver"]) == 0:
			mark(order[7], true)
	if had_client and (gone or _client_players().is_empty()):
		mark(order[8], true)


func _finish() -> void:
	for name in order:
		if not done.has(name):
			fails += 1
			print("FAIL  ", name, "  (never observed)")
	print("max client move seen: %.2f  max car move seen: %.2f" % [client_far, car_far])
	print("---- host done: ", fails, " failure(s) ----")
	quit(1 if fails > 0 else 0)
	step = 99
