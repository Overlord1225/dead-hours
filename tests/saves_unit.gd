extends SceneTree
## Headless test of PLAN section 4 (saves). Run with its own user folder, so that nothing real is touched:
##   APPDATA=<empty folder> godot --headless --fixed-fps 60 --path <project> --script res://tests/saves_unit.gd
## Add `-- write-fixture` to store the world of this run as tests/fixtures/save_1_0.json. Do that only for a release
## whose saves must keep loading: the stored file is what later versions are checked against.

const FIXTURE := "res://tests/fixtures/save_1_0.json"

var fails := 0
var w
var p


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var saves = root.get_node("/root/SaveSystem")
	saves.dir = "user://saves_test"
	var gs = root.get_node("/root/GameState")
	gs.map_name = "suburb"
	var net = root.get_node("/root/Net")
	var writing := OS.get_cmdline_user_args().has("write-fixture")
	var fixture: Dictionary = {} if writing else JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	net.pending_load = fixture.duplicate(true)
	for uid in fixture.get("players", {}):  # play as its host, whatever device wrote it
		if uid != "joiner":
			net.player_uid = uid
	net.host(8958, 2, false)
	change_scene_to_file("res://scenes/world.tscn")
	for i in 3000:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null and current_scene._world_ready and not current_scene.loading:
			break
	w = current_scene

	if writing:
		p.create_character({"profession": "carpenter"})
		p.invulnerable = true
		p.inv.add("canned_beans", 3)
		for i in 10:
			await physics_frame
		w.save_now()
		w.saved_players["joiner"] = p.to_save()
		w.seen_names["joiner"] = "Ana"
		var data: Dictionary = w._save_data()
		data["game"] = "1.0.0"
		data["name"] = "Host"
		data["players"] = {net.player_uid: data["players"][net.player_uid], "joiner": data["players"]["joiner"]}
		FileAccess.open(FIXTURE, FileAccess.WRITE).store_string(JSON.stringify(data))
		print("fixture written")
		quit()
		return

	# ---- item 5: a stored 1.0 save still loads
	var Slots = load("res://scripts/save_slots.gd")
	check("the stored save is not called old", not Slots.old(fixture))
	check("and loads as that world, not a new one", gs.world_seed == int(fixture["seed"]) and gs.day == int(fixture["day"]),
		"seed %d" % gs.world_seed)
	check("with its characters", w.saved_players.has("joiner") and w.seen_names.get("joiner") == "Ana")

	# ---- item 1: the admin record
	check("a world starts without the admin mark", not w.rules_by_admin and w._save_data()["rules_changed_by_admin"] == false)
	var chat = w.get_node("Chat")
	chat.run_command("/pvp off", 0, true)
	check("a command that changes nothing leaves it", not w.rules_by_admin)
	chat.run_command("/pvp on", 0, true)
	var stored: Dictionary = JSON.parse_string(JSON.stringify(w._save_data()))
	w.rules_by_admin = false
	w._load_save(stored)
	check("a changed rule is recorded in the save", w.rules_by_admin)

	# ---- item 3: the delete warning
	var Menu = load("res://scripts/menu.gd")
	var others: String = Menu.others_warning({"players": {net.player_uid: {}, "joiner": {}}, "names": {"joiner": "Ana"}})
	check("deleting a world with others warns and names them", others.contains("1 other player has") and others.contains("Ana"), others)
	check("a world with only the host does not", Menu.others_warning({"players": {net.player_uid: {}}}) == "")

	# ---- item 4: recovery, on the host
	var Recovery = load("res://scripts/recovery.gd")
	var code: String = w._code_for("joiner")
	check("a code is 12 letters in three groups and stays the same", code.length() == 14 and Recovery.normalize(code) == code
		and w._code_for("joiner") == code and w._code_for("other") != code, str(code.length()))
	w.fallen.erase("joiner")
	var was: Dictionary = w.saved_players["joiner"]
	for i in 5:
		w.recover("new-device", "AAAA-AAAA-AAAA", "10.0.0.9")
	check("five wrong codes block that address, even for the right code",
		w.recover("new-device", code, "10.0.0.9").begins_with("Too many") and w.saved_players.has("joiner"))
	w.beds["joiner"] = {"id": "b", "x": 1.0, "z": 1.0, "floor": 0}
	w.bag_owners[77] = "joiner"
	var problem: String = w.recover("new-device", code.to_lower().replace("-", ""), "10.0.0.10")
	check("the right code moves the character to the new device", problem == "" and w.saved_players.get("new-device") == was
		and not w.saved_players.has("joiner") and w.seen_names.get("new-device") == "Ana" and w.beds.has("new-device")
		and w.bag_owners[77] == "new-device" and w.recovery["new-device"] == code, problem)
	check("the code is kept in the save", JSON.parse_string(JSON.stringify(w._save_data()))["recovery"]["new-device"] == code)
	check("the host's character cannot be taken", not w.recover("thief", w._code_for(net.player_uid), "10.0.0.11").is_empty()
		and w.saved_players.has(net.player_uid))

	for s in root.get_node("/root/Sfx").get_children():
		s.stop()
	await create_timer(0.3).timeout
	print("---- saves done: %d failure(s) ----" % fails)
	quit(fails)
