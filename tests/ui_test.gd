extends SceneTree
## Headless UI test: main menu screens, server list storage, settings persistence.
## Run: godot --headless --path <project> --script res://tests/ui_test.gd

const ServerStore := preload("res://scripts/server_store.gd")

var fails := 0
var step := 0
var menu
var settings
var frames := 0
var chat_started := false
var chat_done := false


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 1:
		root.get_node("/root/SaveSystem").dir = "user://ui_test_saves"  # never touch real saves
		settings = root.get_node("/root/Settings")
		change_scene_to_file("res://scenes/menu.tscn")
		return false
	if chat_started:
		if chat_done:
			print("---- ui done: ", fails, " failure(s) ----")
			quit(1 if fails > 0 else 0)
		return chat_done
	if frames < 5:
		return false
	menu = current_scene
	# Server address parsing.
	var p := ServerStore.parse_address("play.example.com", 8910)
	check("address without port uses default", p.get("host") == "play.example.com" and p.get("port") == 8910)
	p = ServerStore.parse_address(" 10.0.0.5:9000 ", 8910)
	check("address with port parsed", p.get("host") == "10.0.0.5" and p.get("port") == 9000)
	check("bad port rejected", ServerStore.parse_address("host:abc", 8910).is_empty())
	check("port out of range rejected", ServerStore.parse_address("host:70000", 8910).is_empty())
	check("empty address rejected", ServerStore.parse_address("", 8910).is_empty())
	check("address with spaces rejected", ServerStore.parse_address("a b", 8910).is_empty())

	# Saved list round trip.
	var list: Array = []
	ServerStore.add(list, "Home", "10.0.0.5", 9000)
	ServerStore.add(list, "Home renamed", "10.0.0.5", 9000)
	check("duplicate address updates, not duplicates", list.size() == 1 and list[0]["name"] == "Home renamed")
	var backup := ServerStore.load_all()
	ServerStore.save_all(list)
	var loaded := ServerStore.load_all()
	check("server list saves and loads", loaded.size() == 1 and loaded[0]["port"] == 9000)
	ServerStore.save_all(backup)

	# Menu screens.
	check("menu scene is the main menu", menu != null and menu.get_script() != null)
	var screens: Dictionary = menu._screens
	check("the eleven screens exist", screens.keys() == ["main", "maps", "solo_slot", "host_map", "host_slot", "host", "servers", "password", "characters", "settings", "credits"], str(screens.keys()))
	var offered: Array = screens["main"].find_children("*", "Button", true, false).map(func(b): return b.text)
	check("the main menu offers solo, multiplayer, settings and credits, and no Continue",
		offered.has("Solo") and offered.has("Multiplayer") and offered.has("Credits") and offered.has("Settings") and not offered.has("Character")
		and not offered.any(func(t): return t.begins_with("Continue")), str(offered))
	var net = root.get_node("/root/Net")
	check("solo host starts on loopback only", net.host(net.GAME_PORT, 1, true) == OK and net._broadcaster == null)
	net.leave()
	check("local host broadcasts for LAN", net.host() == OK and net._broadcaster != null)
	net.leave()
	check("main screen shown first", screens["main"].visible and not screens["servers"].visible)
	menu._show("servers")
	check("servers screen shows", screens["servers"].visible and not screens["main"].visible)
	menu._show("settings")
	check("settings screen shows", screens["settings"].visible)
	check("the name is set in Settings", screens["settings"].find_child("PlayerName", true, false) != null)
	var said := func(screen: String) -> Array: return screens[screen].find_children("*", "Label", true, false).map(func(l): return l.text)
	var ui = load("res://scripts/ui.gd")
	check("the map credit is on the Credits screen only", said.call("credits").has(ui.CREDIT)
		and not screens.keys().any(func(k): return k != "credits" and said.call(k).any(func(t): return t.contains(ui.CREDIT))))
	menu._show("main")
	check("the maps are Suburb, City and Forest, in that order; Playtest is hidden", menu._map_cards["solo"].keys() == ["suburb", "city", "ulap"]
		and menu._map_cards["host"].keys() == ["suburb", "city", "ulap"])
	var old_map: String = settings.last_map
	settings.last_map = "town"
	settings.save_settings()
	settings.load_settings()
	check("a saved Town choice becomes the suburb", settings.last_map == "suburb", settings.last_map)
	settings.last_map = old_map
	settings.save_settings()

	# Settings persistence.
	var old_master: float = settings.master
	settings.master = 0.25
	settings.view_distance = 2
	settings.left_handed = true
	settings.apply()
	settings.master = 1.0
	settings.view_distance = 0
	settings.left_handed = false
	settings.load_settings()
	check("settings reload from disk", is_equal_approx(settings.master, 0.25) and settings.view_distance == 2 and settings.left_handed)
	check("view distance maps to chunk radius", settings.load_radius() == 3)
	check("audio buses exist", AudioServer.get_bus_index("Music") != -1 and AudioServer.get_bus_index("SFX") != -1)
	settings.master = old_master
	settings.view_distance = 1
	settings.left_handed = false
	settings.apply()

	# Version handshake constants.
	check("game version set", net.GAME_VERSION != "" and net.PROTOCOL >= 1)
	check("host counts as verified", net.is_verified(1))
	check("unknown peer is not verified", not net.is_verified(12345))

	chat_started = true
	_layouts_then_chat()
	return false


## Menu layout first, then the game.
func _layouts_then_chat() -> void:
	await _menu_layouts()
	_chat_ui()


func _settle() -> void:
	for i in 4:
		await process_frame


## The things a finger works on a screen.
func _controls(under: Node) -> Array:
	return under.find_children("*", "Control", true, false).filter(func(c):
		return (c is BaseButton or c is LineEdit) and c.is_visible_in_tree() and not c.is_queued_for_deletion())


## Those that hang off the screen, and the pairs that lie on each other.
func _misplaced(under: Node) -> Array:
	var out: Array = []
	var screen: Rect2 = menu.get_viewport_rect()
	var all := _controls(under)
	for i in all.size():
		var r := _seen(all[i])
		if not r.has_area():
			continue  # scrolled out of its list
		if not screen.encloses(r):
			out.append("off screen: %s %s %s" % [all[i].get_class(), all[i].get("text"), r])
		for j in range(i + 1, all.size()):
			if _seen(all[j]).has_area() and r.grow(-1).intersects(_seen(all[j]).grow(-1)):
				out.append("overlap: %s %s and %s %s" % [all[i].get("text"), r, all[j].get("text"), all[j].get_global_rect()])
	return out


## The part of a control that shows: a scrolling list cuts off the rest.
func _seen(c: Control) -> Rect2:
	var r := c.get_global_rect()
	var up := c.get_parent()
	while up is Control:
		if up is ScrollContainer:
			r = r.intersection(up.get_global_rect())
		up = up.get_parent()
	return r


func _push(e: InputEvent) -> void:
	root.push_input(e, true)
	await process_frame


## A finger, or the mouse, held at `from` and pulled by `by`.
func _drag(from: Vector2, by: Vector2, mouse := false) -> void:
	for pressed in [true, false]:
		var at := from if pressed else from + by
		if mouse:
			var b := InputEventMouseButton.new()
			b.button_index = MOUSE_BUTTON_LEFT
			b.pressed = pressed
			b.position = at
			b.global_position = at
			await _push(b)
		else:
			var t := InputEventScreenTouch.new()
			t.pressed = pressed
			t.position = at
			await _push(t)
		if not pressed:
			break
		for i in range(1, 5):
			if mouse:
				var m := InputEventMouseMotion.new()
				m.button_mask = MOUSE_BUTTON_MASK_LEFT
				m.position = from + by * i / 4.0
				m.global_position = m.position
				await _push(m)
			else:
				var d := InputEventScreenDrag.new()
				d.position = from + by * i / 4.0
				await _push(d)


func _scrolls() -> void:
	menu._maps["solo"] = "suburb"
	menu._show("maps")
	await _settle()
	var card: Control = menu._map_cards["solo"]["suburb"]
	var list: ScrollContainer = card.get_parent().get_parent()
	for mouse in [false, true]:
		list.scroll_horizontal = 0
		await _settle()
		await _drag(card.get_global_rect().get_center(), Vector2(-300, 0), mouse)
		check("a drag on a map card scrolls the maps and picks none, mouse %s" % mouse,
			list.scroll_horizontal > 100 and menu._current == "maps", "%d %s" % [list.scroll_horizontal, menu._current])
	list.scroll_horizontal = 0
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = card.get_global_rect().get_center()
	await _push(wheel)
	check("the wheel scrolls the maps", list.scroll_horizontal > 0)
	menu._show("solo_slot")
	menu._slot_pick["solo"] = 0
	menu._show_slots("solo")
	await _settle()
	var slots: ScrollContainer = menu._slot_boxes["solo"].get_parent()
	slots.scroll_vertical = 0
	var second: Control = menu._slot_boxes["solo"].get_child(1).get_child(0)
	await _drag(second.get_global_rect().get_center(), Vector2(0, -200))
	check("a drag on a save slot scrolls the slots and picks none", slots.scroll_vertical > 0 and menu._slot_pick["solo"] == 0,
		"%d %d" % [slots.scroll_vertical, menu._slot_pick["solo"]])
	var pick: Control = menu._solo_difficulty
	for mouse in [false, true]:
		pick.selected = 1
		var easy: Control = pick.get_child(0)
		await _drag(easy.get_global_rect().get_center(), Vector2(pick.size.x / 3.0, 0), mouse)
		check("a swipe moves the difficulty on, and does not pick what was under it, mouse %s" % mouse, pick.selected == 2, str(pick.selected))
	wheel.position = pick.get_global_rect().get_center()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	await _push(wheel)
	check("the wheel steps the difficulty", pick.selected == 1, str(pick.selected))


func _servers_screen() -> void:
	var net = root.get_node("/root/Net")
	var ui = load("res://scripts/ui.gd")
	menu._show("servers")
	await _settle()
	menu._address_fields.visible = true
	menu._address_edit.text = "not an address"
	menu._on_add_server()
	check("a bad address closes the address box and says why", not menu._address_fields.visible
		and menu._status.text == "That is not a valid address and port.", menu._status.text)
	menu._join("10.255.255.1", 8910)
	await _settle()
	var at: Rect2 = menu._cancel_btn.get_global_rect()
	var screen: Rect2 = menu.get_viewport_rect()
	check("Cancel connection sits bottom right", menu._cancel_btn.visible and screen.end.x - at.end.x <= 60
		and screen.end.y - at.end.y <= 60, "%s %s" % [at, screen])
	var peer: WeakRef = weakref(net.multiplayer.multiplayer_peer)
	menu._process(9.0)
	check("still trying after 9 s", menu._connecting)
	menu._process(1.5)
	check("a join gives up after 10 s and says so", not menu._connecting and menu._status.text.contains("timed out")
		and not menu._cancel_btn.visible, menu._status.text)
	check("and leaves no live peer", net.multiplayer.multiplayer_peer is not ENetMultiplayerPeer and peer.get_ref() == null)
	menu._join("10.255.255.1", 8910)
	check("joining works again", menu._connecting and net.multiplayer.multiplayer_peer is ENetMultiplayerPeer)
	menu._cancel_btn.pressed.emit()
	check("cancel drops the peer", not menu._connecting and net.multiplayer.multiplayer_peer is not ENetMultiplayerPeer)
	menu._show("characters")
	for c in menu._character_list.get_children():
		c.queue_free()
	var row: Control = menu._character_row({"name": "Ann", "profession": "nurse", "server": "Home", "map": "suburb", "day": 3,
		"code": "ABCD-EFGH-JKLM", "host": "10.255.255.1", "port": 8910, "id": "x"})
	menu._character_list.add_child(row)
	await _settle()
	check("a character entry is about half as tall", row.size.y <= 92.0, str(row.size.y))
	var copy: Array = row.find_children("*", "Button", true, false).filter(func(b): return b.text == "Copy")
	check("its recovery code has a Copy button", copy.size() == 1)
	if copy.size() == 1:
		copy[0].pressed.emit()
		check("which says it copied", menu._status.text == "Recovery code copied.", menu._status.text)
	var slot: Control = menu._slot_row("solo", 0, {"day": 2}, false)
	var del: Button = slot.get_child(1)
	check("deleting a save is a red trash can", del.icon == ui.icon("trash", 44) and ui.ICONS.has("trash")
		and del.has_theme_stylebox_override("normal"))
	slot.free()


func _menu_layouts() -> void:
	menu.save_root = "user://ui_test_saves/menu"
	_wipe(menu.save_root)
	var was: Vector2i = root.size
	# 2400 x 1080 and 1200 x 540 phones both lay out as 1600 x 720; 1280 x 720 is the narrowest screen.
	for size: Vector2i in [Vector2i(2400, 1080), Vector2i(1200, 540), Vector2i(1280, 720)]:
		root.size = size
		menu._show("main")
		await _settle()
		var at := "%dx%d" % [size.x, size.y]
		var mid: float = menu.get_viewport_rect().size.x / 2.0
		var items := _controls(menu._screens["main"])
		check("main menu buttons are centred and stacked, " + at, items.size() >= 4
			and items.all(func(b): return absf(b.get_global_rect().get_center().x - mid) < 1.0)
			and range(1, items.size()).all(func(i): return items[i].get_global_rect().position.y >= items[i - 1].get_global_rect().end.y)
			and _misplaced(menu._screens["main"]).is_empty(), str(items.map(func(b): return b.get_global_rect())))
		for map in ["suburb", "playtest"]:
			menu._maps["host"] = map
			menu._open_host()
			await _settle()
			check("the map step fits, " + at, _misplaced(menu._screens["host_map"]).is_empty(), str(_misplaced(menu._screens["host_map"])))
			menu._show("host_slot")
			await _settle()
			check("the slot step fits, " + at, _misplaced(menu._screens["host_slot"]).is_empty(), str(_misplaced(menu._screens["host_slot"])))
			menu._show("host")
			await _settle()
			var host: Control = menu._screens["host"]
			check("Host a game has no scrollbar, " + at, host.find_children("*", "ScrollContainer", true, false).is_empty())
			check("Host a game shows every option on one screen, " + at, _misplaced(host).is_empty()
				and menu._host_rules.values().all(func(c): return c.is_visible_in_tree()), str(_misplaced(host)))
		menu._show("maps")
		await _settle()
		check("Solo fits the screen, " + at, _misplaced(menu._screens["maps"]).is_empty(), str(_misplaced(menu._screens["maps"])))
		menu._show("solo_slot")
		await _settle()
		check("the solo slot step fits, " + at, _misplaced(menu._screens["solo_slot"]).is_empty(), str(_misplaced(menu._screens["solo_slot"])))
		menu._ask("Delete slot 1?", "Day 1, Somebody. This world is lost for good.", "Delete", func(): pass)
		await _settle()
		var card: Control = menu._asking.find_children("*", "PanelContainer", true, false)[0]
		var inside: Rect2 = card.get_global_rect().grow(-16)  # clear of the painted frame
		var out := _controls(menu._asking).filter(func(b): return not inside.encloses(b.get_global_rect()))
		check("the question's buttons sit inside its box, " + at, out.is_empty(),
			"%s %s" % [inside, out.map(func(b): return b.get_global_rect())])
		menu._close_ask()
	root.size = Vector2i(1600, 720)
	menu._show("main")
	await _settle()
	check("the main menu has an Exit button", _controls(menu._screens["main"]).any(func(b): return b.text == "Exit"))
	await _scrolls()
	await _servers_screen()
	root.size = was
	menu._maps["host"] = "suburb"
	menu._maps["solo"] = "suburb"
	menu._slot_pick = {"solo": -1, "host": -1}
	menu._show("main")


## The chat panel in a solo game.
func _chat_ui() -> void:
	var net = root.get_node("/root/Net")
	root.get_node("/root/SaveSystem").dir = "user://ui_test_saves"  # the main menu points it at the real saves
	menu.save_root = "user://ui_test_saves/menu"
	net.host(net.GAME_PORT, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	var p: Node = null
	for i in 600:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null and current_scene._world_ready:
			break
	check("solo world loads", p != null)
	if p == null:
		chat_done = true
		return
	p.create_character({"profession": "security_guard"})
	p.invulnerable = true
	await process_frame
	var hud = p.hud
	if not hud.has_method("toggle_chat"):
		check("HUD has a chat panel", false)
		chat_done = true
		return
	hud.toggle_chat(true)
	await process_frame
	check("chat opens and counts as a panel", hud.is_chat_open() and hud.is_panel_open() and not p.controls.enabled)
	var panel = hud.chat_panel
	panel.emoji_grid.get_child(0).pressed.emit()
	check("an emoji goes into the text box", panel.input.text == panel.EMOJI[0], panel.input.text)
	check("24 emoji, one code point each", panel.EMOJI.size() == 24 and panel.EMOJI.all(func(e): return e.length() == 1))
	panel.input.text = "hello " + panel.EMOJI[0]
	panel.submit()
	await process_frame
	check("sent text is cleared and listed", panel.input.text == "" and panel.text().contains("hello"), panel.text())
	check("a bubble shows above the speaker", p._bubble.visible and p._bubble.text.begins_with("hello"))
	p._tick_bubble(6.0)
	check("the bubble goes away", not p._bubble.visible)
	hud.escape()
	check("escape closes chat and does not pause", not hud.is_chat_open() and not hud.is_pause_open() and p.controls.enabled)
	panel.input.text = "again"
	panel.submit()
	await process_frame
	await process_frame
	check("a new line shows as a toast while closed", hud._toast.text.contains("again"), hud._toast.text)
	hud.toggle_chat(true)
	hud.toggle_panel(true)
	check("opening the bag closes chat", not hud.is_chat_open())
	hud.toggle_panel(false)
	await _bag_screen(p)
	await _solo_death(p)
	await _host_settings()
	chat_done = true


## Four rows of the bag at once, the filters and the sort orders, and the settings' numbers.
func _bag_screen(p: Node) -> void:
	var hud = p.hud
	root.size = Vector2i(1600, 720)
	check("the bag carries 45 kg before skills", is_equal_approx(load("res://scripts/inventory.gd").new().max_weight, 45.0))
	p.inv.clear()
	for id in ["water_bottle", "bandage", "pipe", "cloth", "beanie", "ammo_9mm", "nails", "crackers"]:
		p.inv.add(id, 1)
	hud.toggle_panel(true)
	hud._set_tab(0)
	for i in 4:
		await process_frame
	var list: Control = hud._inv_box.get_parent()
	var grid: GridContainer = hud._inv_box.get_child(1)
	var fourth: Control = grid.get_child(grid.columns * 3)
	hud._select({"stack": p.inv.stacks[1]})  # with an item picked, the bar under the bag is at its tallest
	for i in 4:
		await process_frame
	grid = hud._inv_box.get_child(1)
	fourth = grid.get_child(grid.columns * 3)
	check("four rows of the bag show at once", fourth.get_global_rect().end.y <= list.get_global_rect().end.y + 0.5,
		"%s %s" % [fourth.get_global_rect(), list.get_global_rect()])
	var ids := func() -> Array: return hud._shown(p.inv.stacks).map(func(i): return p.inv.stacks[i]["id"])
	hud._set_filter("weapons")
	check("the Weapons filter shows weapons and ammo", ids.call() == ["ammo_9mm", "pipe"], str(ids.call()))
	hud._set_filter("materials")
	check("the Materials filter", ids.call() == ["cloth", "nails"], str(ids.call()))
	hud._set_filter("")
	hud._sort = 1
	check("sorted by name", ids.call().slice(0, 2) == ["ammo_9mm", "bandage"], str(ids.call()))
	hud._sort = 2
	check("sorted by weight, heaviest first", ids.call()[0] == "pipe", str(ids.call()))
	hud._sort = 0
	check("sorting leaves the bag itself as it was", p.inv.stacks[0]["id"] == "water_bottle")
	hud.toggle_panel(false)
	var panel: Control = load("res://scripts/settings_panel.gd").new()
	hud.add_child(panel)
	var words: Array = panel.find_children("*", "Label", true, false).map(func(l): return l.text)
	check("settings name the volumes and show numbers", words.has("Master") and words.has("SFX") and words.has("Music")
		and words.has("Stick size") and words.has("3D resolution") and words.any(func(t): return t.ends_with("%")), str(words))
	panel.queue_free()


func _back_to_menu() -> void:
	current_scene.leave_game()
	for i in 120:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == "res://scenes/menu.tscn":
			break
	menu = current_scene


func _enter_world() -> void:
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.name == "World" and current_scene._world_ready:
			break


## A world without a character of this player asks for one in the menu, before anything of it is loaded.
func _confirm_survivor(before: String) -> void:
	var net = root.get_node("/root/Net")
	check("a new world shows the character screen first " + before, menu._current == "creation" and menu._creation != null
		and not menu._entering and net.multiplayer.multiplayer_peer is not ENetMultiplayerPeer, menu._current)
	menu._creation.find_children("*", "HBoxContainer", false, false)[0].start_pressed.emit()


func _in_world_as_made() -> void:
	for i in 600:
		await process_frame
		if current_scene.local_player() != null and not current_scene.loading:
			break
	var p: Node = current_scene.local_player()
	check("and the world starts with that survivor", p.created and not p.hud._create.visible)


## The Game settings screen of a local host, and the difficulty picker of Solo.
func _host_settings() -> void:
	var net = root.get_node("/root/Net")
	var saves = root.get_node("/root/SaveSystem")
	var state = root.get_node("/root/GameState")
	menu = current_scene
	menu.save_root = "user://ui_test_saves/menu"  # never touch real saves
	var menu_root: String = menu.save_root
	var slots = load("res://scripts/save_slots.gd")
	_wipe(menu_root)
	# saves from before there were slots move into one and cannot be continued
	_write(menu_root.path_join("saves_solo/world_111.json"), {"seed": 111, "map": "suburb", "day": 5})
	_write(menu_root.path_join("saves/world_222.json"), {"seed": 222, "map": "suburb", "day": 6})
	menu._maps["solo"] = "suburb"
	menu._show("solo_slot")
	menu._slot_pick["solo"] = 0
	menu._show_slots("solo")
	check("an older save shows as Old version and cannot be continued", slots.old(slots.read(menu_root, "suburb", 0))
		and menu._continue["solo"].disabled and menu._go["solo"].text == "New", menu._go["solo"].text)
	check("its slot says so", menu.slot_words(slots.read(menu_root, "suburb", 0))[0] == "Old version")
	check("an older solo save lands in Solo, an older hosted one in Host", slots.read(menu_root, "suburb", 0).get("seed") == 111
		and slots.read(menu_root, "suburb", 1).is_empty() and slots.read(menu_root, "suburb", 0, "host").get("seed") == 222)
	_split_saves(menu_root, slots)

	menu._maps["host"] = "town"
	# Multiplayer goes map, save slot, setup, each with Back; joining is on the first of them.
	var press := func(screen: String, starts: String):
		menu._screens[screen].find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with(starts))[0].pressed.emit()
	menu._show("main")
	press.call("main", "Multiplayer")
	check("Multiplayer asks for the map first", menu._current == "host_map" and menu._map_cards["host"].size() == menu.MAP_IDS.size() - menu.HIDDEN_MAPS.size())
	press.call("host_map", "JOIN A GAME")
	check("joining is one tap from there", menu._current == "servers")
	menu._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check("and Back returns", menu._current == "host_map")
	menu._map_cards["host"]["city"].pressed.emit()
	check("a map leads to its save slots", menu._current == "host_slot" and menu._maps["host"] == "city")
	press.call("host_slot", "Next")
	check("a slot leads to the setup", menu._current == "host")
	for back in ["host_slot", "host_map", "main"]:
		menu._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		check("Back steps to " + back, menu._current == back, menu._current)
	menu._maps["host"] = "town"
	menu._open_host()
	menu._show("host")
	var c: Dictionary = menu._host_rules
	check("Host a game opens with the defaults, permadeath on, and starts nothing", menu._current == "host" and c["respawn"].button_pressed
		and c["difficulty"].selected == 1 and not c["keep_inventory"].button_pressed and not c["pvp"].button_pressed
		and not c["whitelist"].button_pressed and menu._host_password.text == "" and net.multiplayer.multiplayer_peer is not ENetMultiplayerPeer)
	check("no password field until its box is ticked", not menu._password_check.button_pressed and not menu._host_password.visible)
	menu._password_check.button_pressed = true
	check("ticking it shows the field", menu._host_password.visible)
	check("an empty slot offers Start and a greyed Continue", menu._go["host"].text == "Start" and menu._continue["host"].disabled)
	# Permadeath is turned off only past a warning.
	var yes_of := func() -> Button: return menu._asking.find_children("*", "Button", true, false).filter(func(b): return b.text == "Turn it off")[0]
	var tap := func():
		c["respawn"].button_pressed = not c["respawn"].button_pressed
		c["respawn"].pressed.emit()
	tap.call()
	check("unticking permadeath asks first", menu._asking != null and c["respawn"].button_pressed)
	menu._close_ask()
	check("keeping it leaves it ticked", c["respawn"].button_pressed)
	tap.call()
	yes_of.call().pressed.emit()
	check("and only a yes unticks it", not c["respawn"].button_pressed)
	c["difficulty"].selected = 2
	c["difficulty"].picked.emit(2)
	check("hardcore locks permadeath on", c["respawn"].button_pressed and c["respawn"].disabled)
	c["difficulty"].selected = 0
	c["difficulty"].picked.emit(0)
	check("and another difficulty unlocks it, as it was before", not c["respawn"].button_pressed and not c["respawn"].disabled)
	c["pvp"].button_pressed = true
	menu._host_password.text = "  open sesame  "
	menu._start_host()
	menu._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check("Back on the character screen returns to the setup and starts nothing", menu._current == "host" and menu._creation == null
		and not menu._entering and net.multiplayer.multiplayer_peer is not ENetMultiplayerPeer)
	menu._start_host()
	_confirm_survivor("(host)")
	var first: String = slots.dir(menu_root, "town", 0, "host")
	check("the chosen settings are in force, in slot 1", net.rules["respawn"] and net.rules["difficulty"] == "easy" and net.rules["pvp"]
		and net.password == "open sesame" and saves.dir == first and saves.lists_dir() == menu_root.path_join("saves"),
		"%s %s" % [net.rules, saves.dir])
	await _enter_world()
	await _in_world_as_made()
	current_scene.save_now()
	await _back_to_menu()
	menu._maps["host"] = "town"
	menu._open_host()
	menu._show("host")
	c = menu._host_rules
	check("the used slot shows the values of its save, permadeath locked", not c["respawn"].button_pressed and c["respawn"].disabled
		and c["difficulty"].selected == 0 and c["pvp"].button_pressed and menu._host_password.text == "open sesame"
		and not menu._continue["host"].disabled and menu._go["host"].text == "New" and menu._go["host"].disabled)
	check("an existing world's set up is locked, but for the password and the whitelist", c["pvp"].disabled and c["keep_inventory"].disabled
		and c["sight"].get_child(0).mouse_filter == Control.MOUSE_FILTER_IGNORE and not c["whitelist"].disabled and not menu._password_check.disabled)
	var data: Dictionary = slots.read(menu_root, "town", 0, "host")
	check("a hosted world takes no solo slot", slots.read(menu_root, "town", 0).is_empty())
	check("the save records version, name and time played", data.get("game") == net.GAME_VERSION
		and data.get("name") == net.player_name and data.has("played"), str(data.keys()))
	menu._host_password.text = "   "
	c["pvp"].button_pressed = false
	menu._start_host(true)
	check("a ticked box with no password starts nothing", not menu._entering and menu._status.text != "")
	menu._password_check.button_pressed = false
	menu._start_host(true)
	check("the save's set up holds; an unticked box is no password", net.rules["pvp"] and net.password == ""
		and net.pending_load.get("seed") == data.get("seed"))
	await _enter_world()
	await _back_to_menu()

	menu._show("servers")
	menu._address_fields.visible = true
	check("the port is filled in", menu._port_edit.text == "8910", menu._port_edit.text)
	var kept := ServerStore.load_all()
	menu._address_edit.text = "10.1.2.3"
	menu._port_edit.text = "9001"
	menu._on_add_server()
	var added: Array = ServerStore.load_all().filter(func(e): return e["host"] == "10.1.2.3")
	check("address and port are added from their two fields", added.size() == 1 and added[0]["port"] == 9001, str(added))
	ServerStore.save_all(kept)
	menu._servers = kept

	menu._maps["solo"] = "city"
	menu._show("solo_slot")
	check("a map without a save offers Start only", menu._continue["solo"].disabled and menu._solo_go.text == "Start")
	check("New game has a difficulty picker on Normal", menu._solo_difficulty.selected == 1)
	menu._solo_difficulty.selected = 2
	menu._start_solo(false)
	_confirm_survivor("(solo)")
	var hard: Dictionary = net.rules.duplicate()
	hard["difficulty"] = "normal"
	check("a new hardcore solo game is permadeath with every other setting at its default", net.solo and net.rules["difficulty"] == "hardcore"
		and not net.rules["respawn"] and hard == load("res://scripts/server_rules.gd").DEFAULTS and net.password == "", str(net.rules))
	await _enter_world()
	var seed_one: int = state.world_seed
	await _in_world_as_made()
	current_scene.save_now()
	await _back_to_menu()
	menu._maps["solo"] = "city"
	menu._show("solo_slot")
	check("a used slot offers Continue (day N) or New", not menu._solo_continue.disabled
		and menu._solo_continue.text == "Continue (day 1)" and menu._solo_go.text == "New", menu._solo_continue.text)
	menu._pick_map("solo", "town")
	check("Solo does not show hosted worlds", menu._solo_continue.disabled and menu._solo_go.text == "Start")
	menu._open_host()
	menu._pick_map("host", "city")
	check("Host does not show solo worlds", menu._continue["host"].disabled and menu._go["host"].text == "Start"
		and slots.read(menu_root, "city", 0, "host").is_empty())
	menu._show("solo_slot")
	menu._pick_map("solo", "city")

	menu._start_solo(false)
	check("New is greyed out on a used slot and starts nothing", menu._solo_go.disabled and menu._asking == null and not menu._entering
		and not slots.read(menu_root, "city", 0).is_empty())
	menu._slot_pick["solo"] = 1
	menu._show_slots("solo")
	check("the next slot is empty", menu._solo_go.text == "Start" and menu._solo_continue.disabled)
	menu._slot_pick["solo"] = 0
	menu._show_slots("solo")
	menu._start_solo(true)
	check("solo Continue uses the difficulty of the save", net.rules["difficulty"] == "hardcore" and state.world_seed != 0
		and net.pending_load.get("seed") == seed_one)
	await _enter_world()
	await _back_to_menu()

	menu._maps["solo"] = "city"
	menu._show("solo_slot")
	menu._ask_delete("solo", 0, slots.read(menu_root, "city", 0))
	var yes: Array = menu._asking.find_children("*", "Button", true, false).filter(func(b): return b.text == "Delete")
	check("delete asks first", yes.size() == 1 and not slots.read(menu_root, "city", 0).is_empty())
	yes[0].pressed.emit()
	check("and then empties the slot", slots.read(menu_root, "city", 0).is_empty() and menu._solo_go.text == "Start")


func _write(path: String, data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()


## 0.26.0 kept solo and hosted worlds in the same slots. What shows it was hosted goes to Host, the rest stays.
func _split_saves(menu_root: String, slots) -> void:
	var at := menu_root.path_join("split")
	var solo := {"seed": 1, "rules": {"difficulty": "hard"}, "players": {"a": {}}}
	var locked := {"seed": 2, "password": "x"}
	var ruled := {"seed": 3, "rules": {"pvp": true}}
	var shared := {"seed": 4, "players": {"a": {}, "b": {}}}
	_write(slots.dir(at, "city", 0).path_join("world_1.json"), solo)
	_write(slots.dir(at, "city", 1).path_join("world_2.json"), locked)
	_write(slots.dir(at, "city", 2).path_join("world_3.json"), ruled)
	_write(slots.dir(at, "ulap", 0).path_join("world_4.json"), shared)
	slots.split(at, ["city", "ulap"])
	var seed_at := func(map: String, slot: int, kind: String) -> int: return int(slots.read(at, map, slot, kind).get("seed", 0))
	check("a solo save stays in Solo", seed_at.call("city", 0, "solo") == 1 and seed_at.call("city", 0, "host") == 0)
	check("a hosted save moves to the same slot of Host", seed_at.call("city", 1, "host") == 2 and seed_at.call("city", 1, "solo") == 0
		and seed_at.call("city", 2, "host") == 3 and seed_at.call("ulap", 0, "host") == 4 and seed_at.call("ulap", 0, "solo") == 0)
	_write(slots.dir(at, "ulap", 1).path_join("world_5.json"), {"seed": 5, "password": "x"})
	slots.split(at, ["city", "ulap"])
	check("the sorting happens once", seed_at.call("ulap", 1, "solo") == 5)


func _wipe(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub in DirAccess.get_directories_at(dir):
		_wipe(dir.path_join(sub))
	for fn in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(fn))


## Solo respawns; a hardcore world ends with its character: the save is deleted and nothing brings it back.
func _solo_death(p: Node) -> void:
	var world = current_scene
	var net = root.get_node("/root/Net")
	var path := "user://ui_test_saves/world_%d.json" % root.get_node("/root/GameState").world_seed
	world.save_now()
	check("the solo world is saved", FileAccess.file_exists(path))
	p.invulnerable = false
	net.rules["respawn"] = true  # as the menu sets it below hardcore
	p._die()
	for i in 10:
		await process_frame
	check("a solo death keeps the world and offers a respawn", FileAccess.file_exists(path) and not world.world_over
		and p.hud._respawn_btn.visible, p.hud._death_label.text)
	p.respawn()
	for i in 30:
		await process_frame
	check("and respawning brings the character back", not p.dead and not p.hud._death.visible)
	net.rules["respawn"] = false  # hardcore
	p.invulnerable = false
	var bags: int = world.built.values().filter(func(b): return b["type"] == "lootbag").size()
	p._die()
	check("dying solo deletes the save at once", not FileAccess.file_exists(path))
	check("the screen says the world is over", p.hud._death.visible and p.hud._death_title.text == "This world is over"
		and p.hud._death_label.text.begins_with("You lasted until day 1. The save is deleted."), p.hud._death_label.text)
	check("no respawn button", not p.hud._respawn_btn.visible)
	check("no loot bag", world.built.values().filter(func(b): return b["type"] == "lootbag").size() == bags)
	world.save_now()
	world.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	p.respawn()
	for i in 30:
		await process_frame
	check("neither the file nor the character comes back", not FileAccess.file_exists(path) and p.dead)
	var menu_button: Array = p.hud._death.find_children("*", "Button", true, false).filter(func(b): return b.text == "Main menu")
	check("there is a Main menu button", menu_button.size() == 1)
	if menu_button.size() != 1:
		return
	menu_button[0].pressed.emit()
	for i in 120:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == "res://scenes/menu.tscn":
			break
	check("Main menu loads the menu", current_scene != null and current_scene.scene_file_path == "res://scenes/menu.tscn")
	check("and there is still no save", not FileAccess.file_exists(path))
