extends SceneTree
## Headless client for the chat and admin command test (tests/run_chat.ps1).
## Args after "--": <role A|B> <port>. A is the admin and drives every step.
## B records what it hears and acts on cues that A sends with /say.

var role := "A"
var port := 9133
var net
var fails := 0
var booted := false
var heard: Array = []  # [speaker, text]
var notices: Array = []
var world
var chat
var me
var home := Vector3.ZERO
var rejections: Array = []  # reasons the server gave for refusing or removing us


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _process(_delta: float) -> bool:
	if not booted:
		booted = true
		_run()
	return false


func sleep(seconds: float) -> void:
	await create_timer(seconds).timeout


## Waits until cond() is true; false after the timeout.
func wait(cond: Callable, seconds: float = 8.0) -> bool:
	var limit := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < limit:
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())


func heard_text(text: String) -> bool:
	return heard.any(func(m): return m[1] == text)


func noticed(part: String) -> bool:
	return notices.any(func(n): return str(n).contains(part))


func other() -> Node:
	for p in get_nodes_in_group("players"):
		if p != me:
			return p
	return null


func _finish() -> void:
	print("---- client ", role, " done: ", fails, " failure(s) ----")
	quit(1 if fails > 0 else 0)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0]
	port = int(args[1])
	net = root.get_node("/root/Net")
	net.player_uid = "srv-test-" + role
	net.player_name = "Client" + role
	net.rejected.connect(func(reason): rejections.append(reason))
	await process_frame
	if not await _join():
		check("joined", false)
		_finish()
		return
	if role == "A":
		await _admin()
	else:
		await _follower()
	_finish()


func _join() -> bool:
	var on_connected := func():
		if current_scene == null or current_scene.scene_file_path != "res://scenes/menu.tscn":  # else the menu does it
			change_scene_to_file("res://scenes/world.tscn")
	if not net.connected.is_connected(on_connected):
		net.connected.connect(on_connected)
	var before := rejections.size()
	net.join("127.0.0.1", port)
	var ok := await wait(func():
		if rejections.size() > before:
			return true
		return (current_scene != null and current_scene.name == "World" and current_scene._world_ready
			and get_first_node_in_group("local_player") != null), 40.0)
	if not ok or rejections.size() > before:
		return false
	world = current_scene
	me = get_first_node_in_group("local_player")
	me.create_character({"profession": "security_guard"})
	me.invulnerable = true
	chat = world.get_node_or_null("Chat")
	if chat == null:
		check("world has a Chat node", false)
		return false
	chat.message.connect(func(speaker, _peer, text): heard.append([speaker, text]))
	chat.notice.connect(func(text): notices.append(text))
	return true


func cue(name: String) -> void:
	chat.send("/say cue:" + name)


func _admin() -> void:
	check("sees the other client", await wait(func(): return other() != null, 60.0))
	await sleep(1.0)
	cue("come")
	await sleep(2.0)

	chat.send("near")
	check("own message comes back", await wait(func(): return heard_text("near")))

	cue("far")
	await sleep(2.0)
	chat.send("far")
	chat.send("/say all")
	await sleep(3.0)
	cue("report_far")
	await sleep(1.0)
	cue("back")
	await sleep(2.0)

	cue("perm")
	check("non-admin command refused", await wait(func(): return heard_text("permok"), 10.0), str(heard))

	await sleep(11.0)  # let B's rate limit window empty
	cue("spam")
	await sleep(3.0)
	var got := heard.filter(func(m): return m[0] == "ClientB" and str(m[1]).begins_with("s")).size()
	check("six quick messages give five", got == 5, str(got))

	await sleep(11.0)
	cue("long")
	check("long message is cut to 120", await wait(func():
		return heard.any(func(m): return m[0] == "ClientB" and str(m[1]) == "x".repeat(120))), str(heard.back()))

	chat.send("/players")
	check("/players lists names and ids", await wait(func(): return noticed("ClientB") and noticed("srv-test-B")), str(notices))
	chat.send("/time abc")
	check("bad time shows usage", await wait(func(): return noticed("Usage: /time")))
	chat.send("/weather snow")
	check("bad weather shows usage", await wait(func(): return noticed("Usage: /weather")))
	chat.send("/time 22")
	chat.send("/weather storm")
	await sleep(3.0)
	cue("env")
	check("time and weather reach the other client", await wait(func(): return heard_text("env ok")), str(heard.back()))

	chat.send("/difficulty silly")
	check("bad difficulty shows usage", await wait(func(): return noticed("Usage: /difficulty")), str(notices))
	chat.send("/difficulty hard")
	check("difficulty is set", await wait(func(): return noticed("Difficulty is hardcore.")), str(notices))
	cue("rules")
	check("the rule reaches the other client", await wait(func(): return heard_text("rules ok")), str(heard.back()))

	await _admin_players()
	cue("done")
	await sleep(1.0)


func apart() -> float:
	var o := other()
	return 1.0e9 if o == null else Vector2(o.position.x - me.position.x, o.position.z - me.position.z).length()


func _admin_players() -> void:
	cue("far")
	await sleep(2.0)
	chat.send("/tp ClientB")
	check("/tp moves me to the player", await wait(func(): return apart() < 2.5), str(apart()))
	me.position += Vector3(-30, 0, 0)
	await sleep(1.5)
	chat.send("/tp ClientB ClientA")
	check("/tp brings a player to another", await wait(func(): return apart() < 2.5), str(apart()))

	cue("drive")
	check("B is driving", await wait(func(): return other() != null and other().in_car, 10.0))
	me.position = other().position + Vector3(10, 0, 0)
	await sleep(1.5)
	chat.send("/tp ClientB ClientA")
	check("a driver is taken out of the car", await wait(func(): return other() != null and not other().in_car and apart() < 2.5), str(apart()))
	cue("report_drive")
	await sleep(1.0)

	chat.send("/kick ClientA")
	check("cannot kick yourself", await wait(func(): return noticed("yourself")), str(notices))
	chat.send("/kick ClientB")
	check("kicked player leaves", await wait(func(): return other() == null))
	check("kicked player can come back", await wait(func(): return other() != null, 40.0))
	await sleep(3.0)

	chat.send("/ban ClientB")
	check("banned player leaves", await wait(func(): return other() == null))
	await sleep(10.0)  # B tries to rejoin meanwhile
	check("banned player stays out", other() == null)
	chat.send("/unban ClientB")
	check("unbanned player returns", await wait(func(): return other() != null, 40.0))
	await sleep(3.0)

	cue("die")
	check("B is dead", await wait(func(): return other() != null and other().dead))
	check("B leaves a loot bag", await wait(func(): return world.built.values().any(func(b): return b["type"] == "lootbag")))
	check("no device id reaches clients in the loot bag", not str(world.built).contains("srv-test"), str(world.built))
	notices.clear()
	chat.send("/tp ClientB")
	check("/tp refuses a dead player", await wait(func(): return noticed("dead")), str(notices))


func _follower() -> void:
	var next := 0
	var idle := Time.get_ticks_msec()
	while Time.get_ticks_msec() - idle < 90000:
		await process_frame
		if not rejections.is_empty():
			await _removed()
			idle = Time.get_ticks_msec()
		if next >= heard.size():
			continue
		var m: Array = heard[next]
		next += 1
		if m[0] != "[SERVER]" or not str(m[1]).begins_with("cue:"):
			continue
		idle = Time.get_ticks_msec()
		var name := str(m[1]).substr(4)
		if name == "done":
			return
		await _on_cue(name)


## Kicked or banned: check the reason and the return to the menu, then get back in.
func _removed() -> void:
	var reason := str(rejections.pop_front())
	check("returned to the menu", await wait(func(): return current_scene != null and current_scene.name != "World"), reason)
	if reason.contains("banned"):
		await sleep(2.0)
		check("rejoin refused while banned", not await _join() and not rejections.is_empty() and str(rejections.back()).contains("banned"), str(rejections))
		var back := false
		for i in 15:
			await sleep(3.0)
			if await _join():
				back = true
				break
		check("rejoined after unban", back)
		rejections.clear()
	else:
		check("told about the kick", reason.contains("kicked"), reason)
		await sleep(2.0)
		check("rejoined after kick", await _join())
		check("a player who joins gets the rules", net.rules["difficulty"] == "hardcore", str(net.rules))


func _on_cue(name: String) -> void:
	match name:
		"drive":
			var cars := get_nodes_in_group("vehicles")
			cars.sort_custom(func(a, b): return a.id < b.id)
			me.position = cars[0].position + Vector3(2.5, 0, 0)
			await sleep(1.5)
			me.inv.add("key:%s:%s" % [cars[0].type, cars[0].id], 1)
			cars[0].interact(me)
		"report_drive":
			check("driver seat left after teleport", me.driving == null and not me.in_car)
		"die":
			# Eight different stacks: the death penalty takes at most five, so a loot bag is always made.
			for id in ["crackers", "soda", "bandage", "cloth", "plank", "nails", "splint", "antibiotics"]:
				me.inv.add(id, 1)
			me.invulnerable = false
			me._die()
		"come":
			if other():
				me.position = other().position + Vector3(2, 0, 0)
			home = me.position
		"far":
			me.position = home + Vector3(40, 0, 0)
		"report_far":
			check("near message heard", heard_text("near"))
			check("far message heard", heard_text("far"))
			check("/say reaches far away", heard_text("all"))
		"back":
			me.position = home
		"perm":
			chat.send("/time 3")
			chat.send("/pvp on")
			var refused := await wait(func(): return noticed("permission"))
			check("told there is no permission", refused)
			check("told there is no permission for rules", await wait(func(): return noticed("permission to use /pvp")) and not net.rules["pvp"], str(notices))
			if refused:
				chat.send("permok")
		"spam":
			for i in 6:
				chat.send("s%d" % i)
		"long":
			chat.send("x".repeat(500))
		"rules":
			var got := await wait(func(): return net.rules["difficulty"] == "hardcore" and noticed("Difficulty is hardcore."))
			check("told about the new difficulty", got, str(net.rules) + str(notices))
			if got:
				chat.send("rules ok")
		"env":
			var state = root.get_node("/root/GameState")
			var ok: bool = absf(state.time - 22.0) < 0.5 and state.weather == "storm"
			check("clock and weather changed", ok, "%s %s" % [state.time, state.weather])
			if ok:
				chat.send("env ok")
