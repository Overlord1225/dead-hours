extends SceneTree
## Headless test of the Status, Gear and Craft tabs in the real game, with real clicks and touches.
## Run: godot --headless --fixed-fps 60 --path <project> --script res://tests/screens_unit.gd

var fails := 0
var p
var hud
var status
var gear
var craft


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _initialize():
	_run()


func frames(k: int) -> void:
	for i in k:
		await process_frame


## A click where a mouse or an emulated finger would make it.
func click(at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		e.pressed = down
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
		await frames(2)


func tap(at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventScreenTouch.new()
		e.position = at
		e.pressed = down
		Input.parse_input_event(e)
		await frames(2)


func find(under: Node, named: String) -> Node:
	var found := under.find_child(named, true, false)
	return found


func button_in(under: Node, named: String) -> Button:
	var n := find(under, named)
	if n == null or n is Button:
		return n
	return n.find_children("*", "Button", true, false)[0]


func words(under: Node) -> String:
	return " ".join(under.find_children("*", "Label", true, false).map(func(l): return l.text))


## The buttons on show that a finger could miss.
func small_buttons(under: Control) -> Array:
	return under.find_children("*", "Button", true, false).filter(func(b):
		return b.is_visible_in_tree() and (b.size.x < 87.5 or b.size.y < 87.5)).map(func(b): return "%s %s" % [b.name, b.size])


func _run() -> void:
	await process_frame
	root.size = Vector2i(1600, 720)
	root.get_node("/root/SaveSystem").dir = "user://screens_test_saves"  # never touch real saves
	root.get_node("/root/GameState").map_name = "lab"
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(18983, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	for i in 1200:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null and current_scene._world_ready and not current_scene.loading:
			break
	check("lab world loads", p != null)
	if p == null:
		_end()
		return
	current_scene._spawn_timer = 1.0e9
	p.create_character({"profession": "carpenter"})
	p.invulnerable = true
	await frames(30)
	hud = p.hud
	status = hud.status_screen
	gear = hud.gear_screen
	craft = hud.craft_screen
	var tabs: Array = hud._tab_btns.map(func(b): return b.text)
	check("the tabs are Bag, Status, Gear, Skills and Craft", tabs == ["Bag", "Status", "Gear", "Skills", "Craft"], str(tabs))
	await _infection()
	await _status()
	await _gear()
	await _craft()
	_end()


func _heal() -> void:
	p.wounds.clear()
	p.clear_infection()
	p.bleeding = false
	p.health = p.max_health
	p.sick = 0.0


func _infection() -> void:
	_heal()
	p.invulnerable = false
	for i in 4000:
		p.health = p.max_health
		p.take_damage(0.0, true)
		if p.infected:
			break
	p.invulnerable = true
	var bitten: Array = p.wounds.filter(func(w): return w["type"] == "bite" and w["part"] == p.infected_part)
	check("an infecting bite remembers its part", p.infected and not bitten.is_empty(), p.infected_part)
	p.wounds.clear()
	p.infect("legs")
	var state: Dictionary = p.to_save()
	state = JSON.parse_string(JSON.stringify(state))  # as it is kept by the host and in a save
	p.clear_infection()
	p.load_save(state)
	check("the infected part is saved and loaded", p.infected and p.infected_part == "legs", p.infected_part)
	state.erase("infected_part")
	state["wounds"] = [{"part": "arms", "type": "bite", "treated": true, "age": 1.0, "heal": 1.0}]
	p.load_save(state)
	check("an older save takes the part of the bite it has", p.infected_part == "arms", p.infected_part)
	state["wounds"] = []
	p.load_save(state)
	check("and the torso without one", p.infected and p.infected_part == "torso", p.infected_part)
	state["infected"] = false
	p.load_save(state)
	check("a healthy save has no infected part", not p.infected and p.infected_part == "")


## The popup's lines and buttons under its title, top to bottom.
func lines_of(side: Node) -> Array:
	return side.get_children().slice(1).map(func(c): return String(c.name) if c is Button else (c as Label).text)


func _status() -> void:
	_heal()
	p.inv.clear()
	p.bandage_luck = false
	p._add_wound("head", "scratch")
	p._add_wound("arms", "bite")
	p._add_wound("legs", "fracture")
	p.infect("arms")
	hud._open_health()
	await frames(6)
	check("Status opens with no popup", hud._tab == hud.Tab.STATUS and status.picked == "" and not status._popup.visible, status.picked)
	check("Status has no Gear and Wounds switch", not words(status).contains("Wounds") and status.find_children("*", "Button", true, false).all(func(b): return b.text != "Gear" and b.text != "Wounds"))
	check("the infected part is shown infected", status.part_state("arms") == "infected" and status.part_state("torso") == "healthy"
		and status.part_state("legs") == "fracture" and status.part_state("head") == "bleeding")
	var side: Node = status._side
	await click((status._tags["arms"] as Button).get_global_rect().get_center())
	check("a label opens the popup", status._popup.visible and status.picked == "arms")
	check("it asks for antibiotics and says there are none", words(side).contains("Infected: use antibiotics")
		and words(side).contains("No antibiotics") and find(side, "Use_antibiotics") == null, words(side))
	check("with no bandage it offers to craft one", find(side, "Use_bandage") == null
		and side.find_children("*", "Button", true, false).any(func(b): return b.text == "Craft a bandage"))
	check("the labels, chips and buttons are large enough", small_buttons(status).is_empty(), str(small_buttons(status)))
	check("nothing about what is not carried", not words(side).contains("first aid"), words(side))
	await click(Vector2(1590, 710))
	check("a click outside closes the popup", not status._popup.visible and status.picked == "")
	p.inv.add("antibiotics", 1)
	p.inv.add("bandage", 3)
	p.inv.add("splint", 1)
	p.inv.add("first_aid_kit", 1)
	for screen in [Vector2i(1600, 720), Vector2i(1280, 720)]:
		root.size = screen
		await frames(6)
		var seen: Rect2 = status.get_viewport_rect()
		for part in ["head", "torso", "arms", "legs"]:
			status.pick(part)
			await frames(3)
			var box: Rect2 = status._popup.get_global_rect()
			check("%s: the %s popup is whole on the screen" % [screen, part], seen.encloses(box), "%s %s" % [box, seen])
		status.pick("torso")
		await frames(3)
		check("a healthy part says so", words(side).contains("Healthy") and side.find_children("*", "Button", true, false).is_empty(), words(side))
	root.size = Vector2i(1600, 720)
	await frames(6)
	status.close()
	p.inv.clear()
	for part in ["head", "torso", "arms", "legs"]:
		status.close()
		await frames(2)
		var at: Vector2 = status._body.get_global_position() + status._body.part_point(part)
		await click(at)
		check("a click on the body's %s picks it" % part, status.picked == part, status.picked)
		status.close()
		await frames(2)
		await click((status._tags[part] as Button).get_global_rect().get_center())
		check("a click on the %s label picks it" % part, status.picked == part, status.picked)
	status.close()
	await frames(2)
	await tap(status._body.get_global_position() + status._body.part_point("torso"))
	check("a finger tap on the body picks a part", status.picked == "torso", status.picked)

	p.inv.add("antibiotics", 1)
	p.inv.add("bandage", 1)
	p.inv.add("splint", 1)
	status.pick("arms")
	await frames(2)
	check("each problem has its own line with its button under it, bleeding first", lines_of(status._side)
		== ["Bleeding", "Use_bandage", "Infected: use antibiotics", "Use_antibiotics"], str(lines_of(status._side)))
	p.inv.add("first_aid_kit", 1)
	await frames(2)
	check("a first aid kit says it treats all wounds", lines_of(status._side).slice(4)
		== ["First aid kit: treats all wounds", "Use_first_aid_kit"], str(lines_of(status._side)))
	p.inv.remove("first_aid_kit", 1)
	p.inv.add("penicillin", 1)
	p.inv.add("trauma_kit", 1)
	await frames(2)
	check("penicillin and a trauma kit work from the body popup too", lines_of(status._side)
		== ["Bleeding", "Use_bandage", "Infected: use antibiotics", "Use_antibiotics", "Use_penicillin",
		"Trauma kit: treats all wounds", "Use_trauma_kit"], str(lines_of(status._side)))
	p.inv.remove("penicillin", 1)
	p.inv.remove("trauma_kit", 1)
	await frames(2)
	button_in(status._side, "Use_antibiotics").pressed.emit()
	await frames(2)
	check("antibiotics on the infected part cure it", not p.infected and p.inv.count_of("antibiotics") == 0 and status.part_state("arms") != "infected")
	button_in(status._side, "Use_bandage").pressed.emit()
	await frames(2)
	check("Use bandages that part's wound", p.wounds.any(func(w): return w["part"] == "arms" and w["treated"])
		and not p.wounds.any(func(w): return w["part"] == "head" and w["treated"]) and status.part_state("arms") == "bandaged")
	status.pick("legs")
	await frames(2)
	button_in(status._side, "Use_splint").pressed.emit()
	await frames(2)
	check("Use splints a broken leg", status.part_state("legs") == "bandaged" and status._word("legs") == "Splinted")
	check("the last treatment closes the popup", not status._popup.visible)
	status.pick("head")
	await frames(2)
	for b in status._side.find_children("*", "Button", true, false):
		if b.text == "Craft a bandage":
			b.pressed.emit()
	await frames(3)
	check("Craft a bandage opens its recipe", hud._tab == hud.Tab.CRAFT and craft._pick.get("data", {}).get("out", "") == "bandage", str(craft._pick))
	hud.toggle_panel(false)
	_heal()
	p.inv.clear()
	p.inv.add("rehydration_salts", 1)
	p.sick = 60.0
	p.thirst = 10.0
	hud._open_health()
	await frames(6)
	await click(status._chip_btns["thirsty"].get_global_rect().get_center())
	check("an effect chip opens the popup", status._popup.visible and words(status._side).contains("Drink clean water"), words(status._side))
	await click(status._chip_btns["sick"].get_global_rect().get_center())
	check("another chip moves it", status.effect == "sick" and find(status._side, "Use_rehydration_salts") != null, words(status._side))
	button_in(status._side, "Use_rehydration_salts").pressed.emit()
	await frames(3)
	check("the salts are used and the popup closes", p.inv.count_of("rehydration_salts") == 0 and not status._popup.visible)
	p.thirst = 80.0
	hud.toggle_panel(false)


func _gear() -> void:
	p.inv.clear()
	for id in ["jacket", "leather_jacket", "beanie", "bat", "pistol"]:
		p.inv.add(id, 1)
	p.wear_stack(p.inv.stacks[0])
	hud.toggle_panel(true)
	hud._on_tab(hud.Tab.GEAR)
	await frames(6)
	await click(button_in(gear, "Slot_outer").get_global_rect().get_center())
	check("Gear shows the worn jacket", words(gear._side).contains("Outer: Jacket"), words(gear._side))
	check("Gear's buttons are large enough", small_buttons(gear).is_empty(), str(small_buttons(gear)))
	button_in(gear._side, "Wear_leather_jacket").pressed.emit()
	await frames(2)
	check("Wear puts on the one from the bag", p.inv.worn["outer"]["id"] == "leather_jacket")
	button_in(gear._side, "TakeOff").pressed.emit()
	await frames(2)
	check("Take off empties the slot", not p.inv.worn.has("outer") and words(gear._side).contains("Outer: nothing"))
	for id in ["tshirt", "hoodie"]:
		p.inv.add(id, 1)
		p.wear_stack(p.inv.stacks[-1])
	p.wear_stack(p.inv.stacks[0])  # the jacket, over both
	p._update_look()
	check("three tops are worn at once", p.inv.worn.size() >= 3 and p.inv.worn["torso"]["id"] == "tshirt"
		and p.inv.worn["mid"]["id"] == "hoodie" and p.inv.worn["outer"]["id"] == "jacket", str(p.inv.worn.keys()))
	check("the outermost shows, the next one under it", p.look_top_style == "jacket" and p.look_data()["under_style"] == "hoodie",
		str(p.look_data()))
	var all: float = p._protection("torso")
	var best: float = float(root.get_node("/root/ItemDB").info("jacket")["protect"])
	check("layers stop more than one, to a limit", all > best and all <= p.LAYER_PROTECT_CAP, "%.3f %.3f" % [all, best])
	var heavy: float = p.inv.weight()
	p.heat = 1.4
	var wrapped: float = p._heat_felt()
	for slot in ["mid", "outer"]:
		p.take_off(slot)
	check("layers make the heat worse", wrapped > p._heat_felt() and is_equal_approx(p._heat_felt(), 1.4), "%.3f" % wrapped)
	p.heat = 1.0
	check("every layer is carried weight", heavy >= float(root.get_node("/root/ItemDB").info("jacket")["weight"]) + float(root.get_node("/root/ItemDB").info("hoodie")["weight"])
		+ float(root.get_node("/root/ItemDB").info("tshirt")["weight"]), "%.2f" % heavy)
	# an old save: every top sat in "torso"
	var old: Dictionary = p.inv.to_save()
	var at := 0
	for i in old["stacks"].size():
		if old["stacks"][i]["id"] == "hoodie":
			at = i
	old["worn"] = {"torso": at}
	p.inv.load_save(old)
	check("an old save's hoodie moves to the middle layer", p.inv.worn.has("mid") and not p.inv.worn.has("torso"), str(p.inv.worn.keys()))
	await click(button_in(gear, "Slot_weapon").get_global_rect().get_center())
	check("an empty slot can be picked", gear.picked == "weapon", gear.picked)
	button_in(gear._side, "Wear_bat").pressed.emit()
	await frames(2)
	check("Hold takes the weapon in hand", p.inv.equipped.get("id", "") == "bat")
	var before: float = gear._body.turn()
	var from: Vector2 = gear._body.get_global_rect().get_center()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.button_mask = MOUSE_BUTTON_MASK_LEFT
	down.pressed = true
	down.position = from
	down.global_position = from
	Input.parse_input_event(down)
	await frames(2)
	for i in 5:
		var move := InputEventMouseMotion.new()
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		move.position = from + Vector2(30 * (i + 1), 0)
		move.global_position = move.position
		move.relative = Vector2(30, 0)
		Input.parse_input_event(move)
		await frames(1)
	var up := down.duplicate()
	up.pressed = false
	up.button_mask = 0
	Input.parse_input_event(up)
	await frames(2)
	check("a drag turns the character", absf(gear._body.turn() - before) > 0.5, "%.2f %.2f" % [before, gear._body.turn()])
	hud.toggle_panel(false)


func _craft() -> void:
	p.inv.clear()
	p.inv.add("cloth", 7)
	p.inv.add("raw_chicken", 3)
	hud.show_craft()
	await frames(6)
	check("a workbench opens the Craft tab on everything", hud._tab == hud.Tab.CRAFT and craft._category == "All")
	var labels := words(craft._list)
	check("what can be made comes first", labels.find("Can make now") >= 0 and labels.find("Can make now") < labels.find("Missing something"))
	check("Craft's buttons are large enough", small_buttons(craft).is_empty(), str(small_buttons(craft)))
	button_in(craft._list, "recipe_bandage").pressed.emit()
	await frames(2)
	var need: int = p.recipe_ins(craft._pick["data"])["cloth"]
	button_in(craft._detail, "Plus").pressed.emit()
	await frames(2)
	check("plus raises the amount and the need", craft._amount == 2 and words(craft._detail).contains("7 / %d" % (need * 2)), words(craft._detail))
	button_in(craft._detail, "Minus").pressed.emit()
	await frames(2)
	check("minus lowers it", craft._amount == 1)
	button_in(craft._detail, "Max").pressed.emit()
	await frames(2)
	check("Max takes all there is for", craft._amount == 7 / need, str(craft._amount))
	button_in(craft._detail, "Make").pressed.emit()
	await frames(2)
	check("crafting closes the menu, like eating", not hud.panel_open() and p._state_now() == "craft")
	check("nothing is made before the ring fills", p.inv.count_of("bandage") == 0)
	for i in 7 / need:  # one at a time: not waited out here
		p.finish_use()
	check("Craft N makes N", p.inv.count_of("bandage") == 7 / need and p.inv.count_of("cloth") == 7 % need, str(p.inv.count_of("bandage")))
	hud.toggle_panel(false)

	hud.show_cook("stove")
	await frames(4)
	check("a stove opens Cooking", hud._tab == hud.Tab.CRAFT and craft._category == "Cooking" and craft._pick.get("kind", "") == "cook")
	button_in(craft._detail, "Max").pressed.emit()
	button_in(craft._detail, "Make").pressed.emit()
	await frames(2)
	for i in 3:  # one at a time, 20 s each: not waited out here
		p.finish_use()
	check("Cook N cooks N", p.inv.count_of("cooked_chicken") == 3 and p.inv.count_of("raw_chicken") == 0)
	hud.toggle_panel(false)

	p.inv.add("bat", 1)
	p.inv.add("repair_kit", 1)
	var bat: Dictionary = p.inv.stacks.filter(func(s): return s["id"] == "bat")[0]
	bat["dur"] = 10
	hud.toggle_panel(true)
	hud._on_tab(hud.Tab.CRAFT)
	craft._tabs.get_child(craft.CATEGORIES.find("Repair")).pressed.emit()
	await frames(3)
	check("a damaged weapon is a repair row", find(craft._list, "repair_bat") != null and craft._pick.get("kind", "") == "repair")
	button_in(craft._detail, "Make").pressed.emit()
	await frames(2)
	check("repairing closes the menu and fills the ring", not hud.panel_open() and p._state_now() == "craft")
	check("nothing is mended or used before the ring fills", ItemDB_dur(bat) == 10 and p.inv.count_of("repair_kit") == 1)
	p.stop_use()
	p.finish_use()
	check("stopping a repair keeps the kit", ItemDB_dur(bat) == 10 and p.inv.count_of("repair_kit") == 1)
	p.start_repair(bat)
	p.finish_use()
	check("Repair mends it with a kit", ItemDB_dur(bat) > 10 and p.inv.count_of("repair_kit") == 0, str(ItemDB_dur(bat)))
	hud.toggle_panel(false)
	hud.show_cook("campfire")
	hud.toggle_panel(false)
	hud.toggle_panel(true)
	await frames(2)
	check("the fire is forgotten when the screen closes", craft.cook_source == "")
	hud.toggle_panel(false)


func ItemDB_dur(s: Dictionary) -> int:
	return root.get_node("/root/ItemDB").dur_now(int(s["dur"]))


func _end() -> void:
	print("---- screens unit done: ", fails, " failure(s) ----")
	quit(1 if fails > 0 else 0)
