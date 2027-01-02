extends Control
## The minimap beside the Pause sign and the big map it opens (tap, or M). Both show the map's picture with north
## up, however the view is turned; the player's arrow turns instead. The player, teammates and the loot bag of the last
## death are drawn over it. The picture is one texture (map_renderer.gd), so a redraw is a few quads.

const PlayerBadge := preload("res://scripts/player_badge.gd")
const UI := preload("res://scripts/ui.gd")
const MapData := preload("res://scripts/map_data.gd")
const MapRenderer := preload("res://scripts/map_renderer.gd")
const LayoutEditor := preload("res://scripts/layout_editor.gd")
const FROM_RIGHT := -LayoutEditor.MAP_AT.position.x  # the screen edge to the minimap's left side
const SPAN := 150.0  # meters across the minimap
const ZOOM_MAX := 4.0  # pixels per meter on the big map
const OPEN_PPM := 2.0  # the big map opens this close, on the player
const TAP := 14.0  # pixels a finger may move before the map is dragged
const SEE_CAR := 30.0  # meters: a car this near has been seen, and stays on the big map

var hud
var world: Node
var small: Button
var big: Control
var _small_view: View
var _big_view: View
var _thread: Thread
var _hint: Label
var _wait := 0.0
var _seen: Array = []  # what the last redraw showed
var _fingers := {}  # finger or -1 (mouse) -> position, on the big map
var _travel := 0.0


func setup(the_hud, the_world: Node) -> void:
	hud = the_hud
	world = the_world
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_small()
	_build_big()
	_load_picture()


func _build_small() -> void:
	var at: Rect2 = LayoutEditor.MAP_AT
	small = Button.new()
	small.focus_mode = Control.FOCUS_NONE
	small.anchor_left = 1.0
	small.anchor_right = 1.0
	small.offset_left = at.position.x
	small.offset_top = at.position.y
	small.offset_right = at.position.x + at.size.x
	small.offset_bottom = at.position.y + at.size.y
	var frame := UI.plate("yellow", UI.INK, 0)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		small.add_theme_stylebox_override(state, frame)
	small.pressed.connect(open)
	add_child(small)
	_small_view = View.new()
	_small_view.owner_map = self
	_small_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_small_view.offset_left = 10
	_small_view.offset_top = 10
	_small_view.offset_right = -10
	_small_view.offset_bottom = -10
	_small_view.ppm = (at.size.x - 20.0) / SPAN
	small.add_child(_small_view)


func _build_big() -> void:
	big = Control.new()
	big.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	big.visible = false
	big.gui_input.connect(_on_big_input)
	add_child(big)
	_big_view = View.new()
	_big_view.owner_map = self
	_big_view.full = true
	_big_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	big.add_child(_big_view)
	var title := UI.card(UI.PAN, 20, "yellow")
	title.position = Vector2(32, 28)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_child(UI.label(UI.MAPS[world.map.map_name][0] if UI.MAPS.has(world.map.map_name) else "Map", 40, UI.INK, true))
	big.add_child(title)
	var buttons := UI.vbox(14)
	buttons.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	buttons.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	buttons.offset_right = -32
	buttons.offset_left = -128
	buttons.offset_top = 24
	big.add_child(buttons)
	for b in [["", "x", close], ["+", "", zoom.bind(1.5)], ["-", "", zoom.bind(1.0 / 1.5)], ["", "user", _centre]]:
		var button := UI.button(b[0], 96, 96, "", b[1], 44)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(b[2])
		buttons.add_child(button)
	_hint = UI.label("", 24, UI.TEXT)
	var hint := _hint
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 20)
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	big.add_child(hint)


# ---------------------------------------------------------------- the picture

func _load_picture() -> void:
	var path := MapRenderer.mini_path(world.map)
	if ResourceLoader.exists(path):
		_use(load(path))
		return
	# A map with no picture of its own: draw one aside, from a copy of the map.
	_thread = Thread.new()
	var name: String = world.map.map_name
	_thread.start(func():
		var made := MapRenderer.render_mini(MapData.load_map(name))
		_use_image.call_deferred(made))


func _use_image(img: Image) -> void:
	_use(ImageTexture.create_from_image(img))


func _use(tex: Texture2D) -> void:
	_small_view.picture = tex
	_big_view.picture = tex
	_small_view.queue_redraw()
	_big_view.queue_redraw()


func has_picture() -> bool:
	return _small_view.picture != null


func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()


# ---------------------------------------------------------------- open, close, pan, zoom

func is_open() -> bool:
	return big != null and big.visible


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


func open() -> void:
	if is_open() or hud.is_panel_open() or hud.player.dead or world.loading:
		return
	big.visible = true
	_hint.text = Settings.words("Drag to move, pinch to zoom, X to close", "Drag to move, scroll to zoom, X or %s to close" % Settings.key_name("map"))
	_fingers.clear()
	hud.controls.enabled = false
	_big_view.ppm = minf(ZOOM_MAX, maxf(OPEN_PPM, _fit() * 2.0))
	_centre()


func close() -> void:
	if not is_open():
		return
	big.visible = false
	hud.controls.enabled = not hud.is_panel_open()


## Pixels per meter at which the whole map fits the screen.
func _fit() -> float:
	var size: Vector2 = world.map.world_rect().size
	return minf(minf(big.size.x, big.size.y) / maxf(size.x, size.y), ZOOM_MAX)


func zoom(factor: float, about := Vector2.INF) -> void:
	var old := _big_view.ppm
	_big_view.ppm = clampf(old * factor, _fit(), ZOOM_MAX)
	if about != Vector2.INF:  # what is under `about` stays there
		var from_middle := about - _big_view.size * 0.5
		_big_view.centre += from_middle / old - from_middle / _big_view.ppm
	_big_view.queue_redraw()


func pan(pixels: Vector2) -> void:
	var rect: Rect2 = world.map.world_rect()
	_big_view.centre = (_big_view.centre - pixels / _big_view.ppm).clamp(rect.position, rect.end)
	_big_view.queue_redraw()


## The player in the middle.
func _centre() -> void:
	var at: Vector3 = hud.player.position
	_big_view.centre = Vector2(at.x, at.z)
	_big_view.queue_redraw()


func _on_big_input(e: InputEvent) -> void:
	# The first finger also arrives as a mouse: only the real mouse counts as one.
	if e is InputEventMouse and e.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		zoom(1.2 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2, e.position)
	elif (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT) or e is InputEventScreenTouch:
		var id: int = e.index if e is InputEventScreenTouch else -1
		if e.pressed:
			if _fingers.is_empty():
				_travel = 0.0
			else:
				_travel = INF  # two fingers are never a tap
			_fingers[id] = e.position
		else:
			_fingers.erase(id)  # a tap does nothing: only the X leaves the map
	elif e is InputEventMouseMotion or e is InputEventScreenDrag:
		var id: int = e.index if e is InputEventScreenDrag else -1
		if not _fingers.has(id):
			return
		var was: Vector2 = _fingers[id]
		_travel += was.distance_to(e.position)
		if _fingers.size() == 1:
			if _travel >= TAP:
				pan(e.position - was)
		else:
			var other := was
			for f in _fingers:
				if f != id:
					other = _fingers[f]
			pan((e.position - was) * 0.5)
			if other.distance_to(was) > 24.0:
				zoom(other.distance_to(e.position) / other.distance_to(was), (other + e.position) * 0.5)
		_fingers[id] = e.position
	big.accept_event()


# ---------------------------------------------------------------- what is on it

## The player, the others and the bag, as [kind, world position, facing on screen or name]; others add their colour.
func marks() -> Array:
	var out: Array = []
	var me = hud.player
	for zone in world.map.high_value:
		out.append(["skull", zone["area"].get_center(), ""])
	for p in get_tree().get_nodes_in_group("players"):
		if p != me and not p.dead:
			out.append(["mate", Vector2(p.position.x, p.position.z), p.display_name, world.color_of(p.name.to_int())])
	var bag: Dictionary = world.built.get(world.my_bag, {})
	if not bag.is_empty() and bag["type"] == "lootbag":
		out.append(["bag", Vector2(bag["pos"].x, bag["pos"].z), ""])
	for vid in world._vehicle_nodes:
		var car: Node3D = world._vehicle_nodes[vid]
		if car.position.distance_to(me.position) < SEE_CAR:
			world.seen_cars[vid] = true
	for vid in world.seen_cars:
		var st: Dictionary = world.vehicle_state.get(vid, {})
		if not st.is_empty() and float(st["hp"]) > 0.0:
			var at: Vector3 = world._vehicle_pos(vid)
			out.append(["car", Vector2(at.x, at.z), ""])
	var yaw: float = me.rotation.y
	out.append(["me", Vector2(me.position.x, me.position.z), Vector2(sin(yaw), cos(yaw))])
	return out


func _process(delta: float) -> void:
	if hud.player == null:
		return
	small.visible = not hud.is_panel_open() and not hud.player.dead and not world.loading
	if is_open() and hud.player.dead:
		close()
	_wait -= delta
	if _wait > 0.0 or not (small.visible or is_open()):
		return
	_wait = 0.05
	var now := marks()
	if now != _seen:
		_seen = now
		_small_view.centre = now.back()[1]
		_small_view.queue_redraw()
		_big_view.queue_redraw()


## The map picture around `centre` (world x, z) at `ppm` pixels per meter, with the marks on it.
class View extends Control:
	const PLACE_PX := 28  # the size of a place name, the same at every zoom
	var owner_map
	var picture: Texture2D
	var centre := Vector2.ZERO
	var ppm := 1.0
	var full := false  # the big map: names, and nothing held to the edge

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true

	func to_screen(at: Vector2) -> Vector2:
		return size * 0.5 + (at - centre) * ppm

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), UI.INK)
		var map = owner_map.world.map
		if picture != null:
			var rect: Rect2 = map.world_rect()
			draw_set_transform_matrix(Transform2D(0.0, Vector2(ppm, ppm), 0.0, to_screen(rect.position)))
			draw_texture_rect(picture, Rect2(Vector2.ZERO, picture.get_size() / MapRenderer.mini_scale(map)), false)
			draw_set_transform_matrix(Transform2D.IDENTITY)
		var font: Font = UI.font(true)
		if full:
			_places(map, font)
		for m in owner_map.marks():
			var at := to_screen(m[1])
			match m[0]:
				"mate":
					var r := 15.0 if full else 13.0
					draw_texture_rect(PlayerBadge.texture(m[3]), Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false)
					draw_string(font, at + Vector2(-r, r * 0.46), PlayerBadge.initial(m[2]), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0,
						int(r * 1.35), PlayerBadge.letter_color(m[3]))
					if full:
						draw_string_outline(font, at + Vector2(-100, -r - 6), m[2], HORIZONTAL_ALIGNMENT_CENTER, 200, 24, 6, UI.INK)
						draw_string(font, at + Vector2(-100, -r - 6), m[2], HORIZONTAL_ALIGNMENT_CENTER, 200, 24, UI.BONE)
				"bag":
					_bag(at)
				"skull":
					_skull(at)
				"car":
					if full:
						_car(at)
				"me":
					var f: Vector2 = m[2]
					var side := f.orthogonal()
					var arrow := PackedVector2Array([at + f * 16.0, at - f * 11.0 + side * 11.0, at - f * 5.0, at - f * 11.0 - side * 11.0])
					draw_colored_polygon(arrow, UI.HEALTH)
					arrow.append(arrow[0])
					draw_polyline(arrow, UI.BONE, 2.5, true)
		if not full:  # where the map's up is on the screen
			var n := Vector2(size.x * 0.5, 16.0)
			draw_string_outline(font, n + Vector2(-20, 9), "N", HORIZONTAL_ALIGNMENT_CENTER, 40, 26, 6, UI.INK)
			draw_string(font, n + Vector2(-20, 9), "N", HORIZONTAL_ALIGNMENT_CENTER, 40, 26, UI.BONE)

	## The villages and districts whose name fits: the more important first, none over another. Zoomed in, more fit.
	func place_labels(map, font: Font) -> Array:
		var shown: Array = []  # [name, Rect2]
		for p in map.places:
			var box := font.get_string_size(p["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, PLACE_PX) + Vector2(16, 0)
			var rect := Rect2(to_screen(p["at"]) - box * 0.5, box)
			if not shown.any(func(s): return s[1].grow(6.0).intersects(rect)):
				shown.append([p["name"], rect])
		return shown

	func _places(map, font: Font) -> void:
		for s in place_labels(map, font):
			var rect: Rect2 = s[1]
			var base := rect.position + Vector2(0, font.get_ascent(PLACE_PX))
			draw_string_outline(font, base, s[0], HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, PLACE_PX, 8, UI.INK)
			draw_string(font, base, s[0], HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, PLACE_PX, UI.YELLOW)

	## A car seen: a light car shape on a dark plate.
	func _car(at: Vector2) -> void:
		draw_rect(Rect2(at - Vector2(14, 11), Vector2(28, 22)), UI.INK)
		draw_rect(Rect2(at - Vector2(10, 2), Vector2(20, 7)), UI.WATER)
		draw_rect(Rect2(at - Vector2(6, 7), Vector2(12, 6)), UI.WATER)
		for x in [-6.0, 6.0]:
			draw_circle(at + Vector2(x, 6), 3.0, UI.BONE)

	## A high-value zone: a red skull.
	func _skull(at: Vector2) -> void:
		var k := 1.0 if full else 0.8
		for edge in [[3.0, UI.INK], [0.0, UI.HEALTH]]:  # a dark rim, then the red
			var out: float = edge[0]
			draw_circle(at + Vector2(0, -3) * k, 11.0 * k + out, edge[1])
			draw_rect(Rect2(at + Vector2(-7, 2) * k, Vector2(14, 10) * k).grow(out), edge[1])
		for x in [-4.5, 4.5]:
			draw_circle(at + Vector2(x, -2) * k, 3.2 * k, UI.INK)
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, 2) * k, at + Vector2(2, 6) * k, at + Vector2(-2, 6) * k]), UI.INK)
		for x in [-2.5, 2.5]:
			draw_line(at + Vector2(x, 8) * k, at + Vector2(x, 12) * k, UI.INK, 1.5 * k)

	## The bag sign; off the minimap it waits at the edge with a point towards where the bag is.
	func _bag(at: Vector2) -> void:
		var shown := at.clamp(Vector2(32, 32), size - Vector2(32, 32)) if not full else at
		if shown != at:
			var way := (at - size * 0.5).normalized()
			var side := way.orthogonal()
			draw_colored_polygon(PackedVector2Array([shown + way * 30.0, shown + way * 12.0 + side * 13.0, shown + way * 12.0 - side * 13.0]), UI.BONE)
		draw_rect(Rect2(shown - Vector2(15, 15), Vector2(30, 30)), UI.BONE)
		draw_rect(Rect2(shown - Vector2(13, 13), Vector2(26, 26)), UI.RED)
		draw_texture_rect(UI.icon("bag", 48), Rect2(shown - Vector2(11, 11), Vector2(22, 22)), false, UI.BONE)
