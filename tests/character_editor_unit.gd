extends SceneTree
## Headless character editor test: the colour strip, and the Body and Hair tabs. Fingers are played as mouse events.
## Run: godot --headless --path <project> --script res://tests/character_editor_unit.gd

const CharData := preload("res://scripts/character_data.gd")

var fails := 0
var editor
var strip


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _initialize() -> void:
	_run()


func frames(n: int) -> void:
	for i in n:
		await process_frame


func mouse(at: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = at
	e.global_position = at
	root.push_input(e, true)


func move(at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	e.position = at
	e.global_position = at
	root.push_input(e, true)


func tap(at: Vector2) -> void:
	mouse(at, true)
	mouse(at, false)


## A finger pressed on the strip's frame and slid `boxes` boxes (positive brings the later colours in).
func slide(boxes: float) -> void:
	var from: Vector2 = strip.get_global_transform_with_canvas() * strip.frame_middle()
	var to := from - Vector2(boxes * strip.step(), 0)
	mouse(from, true)
	move(from.lerp(to, 0.5))
	move(to)
	mouse(to, false)


## What is wrong with the way a strip's boxes sit, "" for nothing.
func _uneven(s) -> String:
	var boxes: Array = s.boxes()
	if boxes.size() < 5 or boxes.size() % 2 == 0:
		return "%d boxes" % boxes.size()
	var gap: float = boxes[0].position.x
	for i in boxes.size():
		var b: Rect2 = boxes[i]
		if not is_equal_approx(b.size.x, b.size.y) or not b.size.is_equal_approx(boxes[0].size) \
				or not Rect2(Vector2.ZERO, s.size).encloses(b):
			return "box %d is %s in %s" % [i, b, s.size]
		if i > 0 and absf(b.position.x - boxes[i - 1].end.x - gap) > 0.01:
			return "gap %d" % i
	if absf(s.size.x - boxes[-1].end.x - gap) > 0.01 or gap < 7.9 or gap > 12.0:
		return "gap or margins %s %s" % [gap, s.size.x - boxes[-1].end.x]
	if not boxes[boxes.size() / 2].get_center().is_equal_approx(s.frame_middle()):
		return "off centre"
	return ""


func rects() -> Array:
	var out: Array = [editor._tabs.get_global_rect(), editor._next.get_global_rect(), editor.name_edit.get_global_rect()]
	for b in editor._tabs.get_children():
		out.append(b.get_global_rect())
	return out


func _run() -> void:
	await process_frame
	root.size = Vector2i(1600, 720)
	var UI = load("res://scripts/ui.gd")
	editor = load("res://scripts/character_editor.gd").new()
	editor.theme = UI.theme()
	root.add_child(editor)
	editor.setup({"hair_color": "#1c1511", "top": "#c24a4a"})
	editor.position = Vector2(32, 16)
	editor.size = Vector2(1536, 684)
	await frames(3)

	check("Body and Hair are tabs of their own", editor.TABS == ["Profession", "Body", "Hair", "Clothes"], str(editor.TABS))
	var first := rects()
	var moved := ""
	for i in editor.TABS.size():
		editor.show_tab(i)
		await frames(3)
		if rects() != first:
			moved += "%s %s " % [editor.TABS[i], str(rects())]
	check("changing tab moves nothing", moved == "", moved)
	# Every strip a tab needs is there without a tap, and on the screen, down to the narrowest view (1280x720).
	var wanted := {2: ["hair_color", "beard_color"], 3: ["top", "legs", "shoe_color", "hat_color"]}
	for width in [1536, 1216]:
		editor.size = Vector2(width, 684)
		for tab in wanted:
			editor.show_tab(tab)
			await frames(3)
			var bad := ""
			for key in wanted[tab]:
				var s = editor._strips[key]
				var r: Rect2 = s.get_global_rect()
				if not s.is_visible_in_tree() or not editor.get_global_rect().encloses(r) or r.size.x < s.step() * 3 						or r.end.y > editor._next.get_global_rect().position.y:
					bad += "%s %s " % [key, r]
			check("%s at %d: its strips are all in sight" % [editor.TABS[tab], width], bad == "", bad)
		check("nothing is pushed off the screen at %d" % width, editor.get_global_rect().size == Vector2(width, 684)
			and editor.get_global_rect().encloses(editor._next.get_global_rect())
			and editor.get_global_rect().encloses(editor._tabs.get_global_rect()), str(rects()))
	editor.size = Vector2(1536, 684)
	editor.show_tab(2)
	await frames(3)
	check("the Hair tab looks at the head", editor._camera.size < 1.0)
	editor.size = Vector2(1216, 684)
	editor.show_tab(1)
	await frames(3)
	check("the Body tab shows the whole person", editor._camera.size > 2.0)
	var swatches: Array = editor._pages[1].find_children("*", "GridContainer", true, false)[0].get_children()
	var room := Rect2(editor.global_position, Vector2(editor.size.x, editor._next.get_global_rect().position.y - editor.global_position.y))
	var hidden := swatches.filter(func(b): return not room.encloses(b.get_global_rect()))
	check("every skin tone is in sight at 1216", swatches.size() == CharData.SKIN_TONES.size() and hidden.is_empty(), str(hidden.size()))
	editor.size = Vector2(1536, 684)

	# The strip: an existing colour shows as the nearest box and stays as it is until slid.
	editor.show_tab(2)
	await frames(3)
	strip = editor._strips["hair_color"]
	check("an off-strip colour shows as the nearest box", strip.colors[strip.index] == "#1b1410", str(strip.index))
	check("and is not changed by looking", editor.data["hair_color"] == "#1c1511", editor.data["hair_color"])
	slide(0.3)
	check("a nudge short of the next box changes nothing", editor.data["hair_color"] == "#1c1511", editor.data["hair_color"])
	slide(3.0)
	check("the box slid into the frame is chosen", strip.index == 3 and editor.data["hair_color"] == CharData.HAIR_WHEEL[3],
		"%d %s" % [strip.index, editor.data["hair_color"]])
	slide(1.4)
	check("it settles on the nearest box", strip.index == 4 and is_equal_approx(strip.scroll, 4.0), str(strip.scroll))
	var count := CharData.HAIR_WHEEL.size()
	slide(-6.0)
	check("the row goes round past the first box", strip.index == count - 2 and editor.data["hair_color"] == CharData.HAIR_WHEEL[-2], str(strip.index))
	slide(3.0)
	check("and past the last", strip.index == 1 and editor.data["hair_color"] == CharData.HAIR_WHEEL[1], str(strip.index))
	slide(-4.0)
	tap(strip.get_global_transform_with_canvas() * (strip.frame_middle() - Vector2(strip.step() * 2, 0)))
	check("a tapped box slides into the frame", strip.index == CharData.HAIR_WHEEL.size() - 5
		and editor.data["hair_color"] == CharData.HAIR_WHEEL[-5], str(strip.index))
	check("the beard has the hair colours", editor._strips["beard_color"].colors == CharData.HAIR_WHEEL)
	editor.data["hair_color"] = "#a8321c"
	editor._refresh()
	check("a strip follows a colour set elsewhere", strip.colors[strip.index] == "#a8321c")
	editor.random_look()
	check("a random look moves the strips", strip.colors[strip.index] == CharData.HAIR_WHEEL[strip.nearest(strip.colors, Color(editor.data["hair_color"]))])

	# Clothes, and a hat that still has its own colour.
	editor.show_tab(3)
	editor._choose("top_style", "duster")
	editor._choose("legs_style", "jeans")
	check("a bottom is chosen under the duster", editor._styles["legs_style"][0].text == "Jeans"
		and editor.get_data()["legs_style"] == "jeans", editor._styles["legs_style"][0].text)
	editor._choose("hat", "cap")
	await frames(3)
	for key in ["top", "legs", "shoe_color", "hat_color"]:
		check("%s has the cloth colours" % key, editor._strips[key].colors == CharData.CLOTH_WHEEL)
	strip = editor._strips["hat_color"]
	check("an unpainted hat stays unpainted until slid", editor.data["hat_color"] == "")
	slide(1.0)
	check("and takes the slid colour", editor.data["hat_color"] == CharData.CLOTH_WHEEL[strip.index], editor.data["hat_color"])
	# One finger, many moves: every strip must follow it the whole way.
	var short := ""
	for key in ["top", "legs", "shoe_color", "hat_color"]:
		strip = editor._strips[key]
		var start: int = strip.index
		var from: Vector2 = strip.get_global_transform_with_canvas() * strip.frame_middle()
		mouse(from, true)
		for i in range(1, 21):
			move(from - Vector2(strip.step() * 5.0 * i / 20.0, 0))
		mouse(from - Vector2(strip.step() * 5.0, 0), false)
		var went: int = posmod(strip.index - start, strip.colors.size())
		if went != 5:
			short += "%s went %d of 5; " % [key, went]
	check("one slide carries every strip as far as the finger", short == "", short)
	strip = editor._strips["hat_color"]
	editor._choose("hat", "none")
	slide(2.0)
	check("no hat, no hat colour", strip.disabled and editor.data["hat_color"] == "")
	# Only whole boxes, evenly set out, whatever the width: 1280x720 up to 2400x1080 (1600x720 in the game's units).
	var uneven := ""
	for width in range(1216, 1537, 7):
		editor.size = Vector2(width, 684)
		for tab in wanted:
			editor.show_tab(tab)
			await frames(2)
			for key in wanted[tab]:
				var why := _uneven(editor._strips[key])
				if why != "":
					uneven += "%s at %d: %s; " % [key, width, why]
	check("whole boxes, equal gaps and margins, the chosen one in the middle", uneven == "", uneven.left(600))
	editor.show_tab(2)
	await frames(2)
	strip = editor._strips["hair_color"]
	var rest: Array = strip.boxes()
	var from: Vector2 = strip.get_global_transform_with_canvas() * strip.frame_middle()
	mouse(from, true)
	move(from - Vector2(strip.step() * 1.4, 0))
	check("a finger held between two boxes still shows them whole", strip.boxes() == rest and _uneven(strip) == "")
	mouse(from - Vector2(strip.step() * 1.4, 0), false)
	# Styles by side: the gender's first, the other a tap away, and nothing out of reach.
	editor._choose("gender", "female")
	check("the gender chooses the side shown", editor._side == "female"
		and editor._side_picks.all(func(p): return p.selected == 1))
	var unreachable := ""
	for pair in [["hair_style", CharData.HAIR_STYLES], ["beard", CharData.BEARDS], ["top_style", CharData.TOP_STYLES],
			["legs_style", CharData.LEG_STYLES]]:
		var seen := {}
		for side in CharData.GENDERS:
			editor.show_side(side)
			var list := CharData.styles_for(pair[0], pair[1], side)
			for i in list.size() + 1:
				editor._flip(pair[0], pair[1], 1)
				seen[editor.data[pair[0]]] = true
				if not list.has(editor.data[pair[0]]):
					unreachable += "%s strayed on %s; " % [editor.data[pair[0]], side]
		if seen.size() != pair[1].size():
			unreachable += "%s %d of %d; " % [pair[0], seen.size(), pair[1].size()]
	check("the arrows keep to the side and the two sides reach everything", unreachable == "", unreachable)
	editor.show_side("male")
	editor.data["top_style"] = "duster"
	editor._refresh()
	check("a style of the other side stays as it is", editor.get_data()["top_style"] == "duster")
	editor._flip("top_style", CharData.TOP_STYLES, -1)
	check("and an arrow leaves it for this side", CharData.styles_for("top_style", CharData.TOP_STYLES, "male").has(editor.data["top_style"]))
	editor._choose("gender", "male")
	var strayed := ""
	for i in 40:
		editor.random_look()
		for key in ["hair_style", "top_style", "legs_style"]:
			if CharData.ONE_SIDE["female"][key].has(editor.data[key]):
				strayed += editor.data[key] + " "
	check("a random look keeps to the gender's side", strayed == "" and editor._side == "male", strayed.left(200))
	editor.free()
	print("FAILS: ", fails)
	quit(1 if fails > 0 else 0)
