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
	var to := from - Vector2(boxes * strip.STEP, 0)
	mouse(from, true)
	move(from.lerp(to, 0.5))
	move(to)
	mouse(to, false)


func open(key: String) -> void:
	tap(editor._color_buttons[key].get_global_rect().get_center())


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
	var keys := ["hair_color", "beard_color"]
	editor.show_tab(2)
	await frames(3)
	check("hair and beard are on the Hair tab", keys.all(func(k): return editor._color_buttons[k].is_visible_in_tree()))
	check("the Hair tab looks at the head", editor._camera.size < 1.0)
	editor.show_tab(1)
	await frames(3)
	check("the Body tab shows the whole person", editor._camera.size > 2.0)

	# The strip: an existing colour shows as the nearest box and stays as it is until slid.
	editor.show_tab(2)
	await frames(3)
	strip = editor._strip
	open("hair_color")
	await frames(3)
	check("a colour button opens the strip", strip.visible)
	check("an off-strip colour shows as the nearest box", strip.colors[strip.index] == "#1b1410", str(strip.index))
	check("and is not changed by looking", editor.data["hair_color"] == "#1c1511", editor.data["hair_color"])
	slide(0.3)
	check("a nudge short of the next box changes nothing", editor.data["hair_color"] == "#1c1511", editor.data["hair_color"])
	slide(3.0)
	check("the box slid into the frame is chosen", strip.index == 3 and editor.data["hair_color"] == CharData.HAIR_WHEEL[3],
		"%d %s" % [strip.index, editor.data["hair_color"]])
	check("the strip stays open after a slide", strip.visible)
	slide(1.4)
	check("it settles on the nearest box", strip.index == 4 and is_equal_approx(strip.scroll, 4.0), str(strip.scroll))
	slide(-50.0)
	check("it stops at the first box", strip.index == 0 and editor.data["hair_color"] == CharData.HAIR_WHEEL[0])
	slide(99.0)
	check("it stops at the last box", strip.index == CharData.HAIR_WHEEL.size() - 1 and editor.data["hair_color"] == CharData.HAIR_WHEEL[-1])
	var to_global: Transform2D = strip.get_global_transform_with_canvas()
	tap(to_global * (strip.frame_middle() - Vector2(strip.STEP * 2, 0)))
	check("a tapped box slides into the frame", strip.visible and strip.index == CharData.HAIR_WHEEL.size() - 3
		and editor.data["hair_color"] == CharData.HAIR_WHEEL[-3], str(strip.index))
	tap(to_global * strip.frame_middle())
	check("a tap on the framed box closes the strip", not strip.visible)
	open("beard_color")
	await frames(3)
	check("the beard has the hair colours", strip.colors == CharData.HAIR_WHEEL)
	var kept: String = editor.data["beard_color"]
	tap(to_global * Vector2(20, 20 if strip.plate().position.y > 60 else strip.size.y - 20))
	check("a tap off the strip closes it and keeps the colour", not strip.visible and editor.data["beard_color"] == kept)
	open("beard_color")
	editor.show_tab(3)
	await frames(3)
	check("another tab closes the strip", not strip.visible)

	# Clothes, and a hat that still has its own colour.
	editor._choose("hat", "cap")
	for key in ["top", "legs", "shoe_color", "hat_color"]:
		open(key)
		await frames(3)
		check("%s has the cloth colours" % key, strip.visible and strip.colors == CharData.CLOTH_WHEEL)
		var plate: Rect2 = strip.plate()
		check("%s: the strip is on the screen" % key, Rect2(Vector2.ZERO, strip.size).encloses(plate), str(plate))
		if key == "hat_color":
			check("an unpainted hat stays unpainted until slid", editor.data["hat_color"] == "")
			slide(1.0)
			check("and takes the slid colour", editor.data["hat_color"] == CharData.CLOTH_WHEEL[strip.index])
		strip.close()
	editor._choose("hat", "none")
	open("hat_color")
	check("no hat, no hat colour", not strip.visible)
	editor.free()
	print("FAILS: ", fails)
	quit(1 if fails > 0 else 0)
