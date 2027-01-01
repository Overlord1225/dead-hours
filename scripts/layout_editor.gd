extends Control
## "Move the buttons": the touch buttons shown where they are, each dragged by a finger or the mouse.

const UI := preload("res://scripts/ui.gd")
const Touch := preload("res://scripts/touch_controls.gd")
const ICONS := {"attack": "fist", "use": "hand", "reload": "reload", "sneak": "sneak", "weapon": "pistol", "run": "run"}
## The places the HUD keeps (hud.gd), as [corner, offset, size]: pause, bag, minimap, chat and the bars.
const PAUSE_AT := Rect2(-128, 24, 96, 96)  # x from the right edge
const BAG_AT := Rect2(-128, 135, 96, 96)  # x from the right edge
const CHAT_AT := Rect2(440, 24, 96, 96)  # beside the bars: RUN stands where it was
const BARS_AT := Rect2(0, 0, 380, 200)
const MAP_AT := Rect2(-352, 24, 200, 200)  # x from the right edge

var _held := ""


func _ready() -> void:
	theme = UI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bar := UI.hbox(14)
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 32)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(bar)
	var reset := UI.button("Reset", 200)
	reset.pressed.connect(func():
		Settings.button_pos = {}
		Settings.apply()
		queue_redraw())
	bar.add_child(reset)
	var done := UI.button("Done", 200, 84, "Primary")
	done.pressed.connect(func():
		Settings.apply()
		queue_free())
	bar.add_child(done)


## A button cannot be left on any of these, on a screen of `view`.
static func taken(view: Vector2) -> Array:
	var right := Vector2(view.x, 0)
	return [Rect2(PAUSE_AT.position + right, PAUSE_AT.size), Rect2(BAG_AT.position + right, BAG_AT.size), Rect2(MAP_AT.position + right, MAP_AT.size), CHAT_AT, BARS_AT]


func _draw() -> void:
	draw_style_box(UI.plate("steel", Color.TRANSPARENT, 0, false), Rect2(Vector2.ZERO, size))
	for r in taken(size):
		draw_style_box(UI.box(Color(UI.INK, 0.6), 0, 0, 3, Color(UI.BONE, 0.3)), r)
	for button in Touch.BUTTONS:
		var b: Dictionary = Touch.button_at(button, size)
		var paint: String = {"attack": "red", "use": "yellow"}.get(button, "white")
		var shape: String = {"attack": "octagon", "use": "diamond"}.get(button, "")
		var side: float = b["r"] * (2.0 if button == "attack" else (2.25 if button == "use" else 1.85))
		if button == "attack":  # a joystick: its ring around the knob
			draw_circle(b["pos"], b["r"], Color(UI.INK, 0.36))
			draw_arc(b["pos"], b["r"] - 4.0, 0.0, TAU, 64, UI.RED, 8.0, true)
			side = b["r"] * 1.5
		draw_style_box(UI.plate(paint, UI.BONE if button == "attack" else UI.INK, 0, true, shape), Rect2(b["pos"] - Vector2.ONE * side * 0.5, Vector2.ONE * side))
		draw_texture_rect(UI.icon(ICONS[button], 96), Rect2(b["pos"] - Vector2.ONE * b["r"] * 0.5, Vector2.ONE * b["r"]), false, UI.BONE if button == "attack" else UI.INK)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_held = ""
		if e.pressed:
			for button in Touch.BUTTONS:
				var b: Dictionary = Touch.button_at(button, size)
				if e.position.distance_to(b["pos"]) < b["r"]:
					_held = button
	elif e is InputEventMouseMotion and _held != "":
		var r: float = Touch.button_at(_held, size)["r"]
		var at: Vector2 = e.position.clamp(Vector2(r, r), size - Vector2(r, r))
		for kept: Rect2 in taken(size):
			if at.distance_to(at.clamp(kept.position, kept.end)) < r:
				return
		var x := at.x if Settings.left_handed else size.x - at.x
		Settings.button_pos.erase(_held)  # the last moved goes last: the others make way for it
		Settings.button_pos[_held] = [x, size.y - at.y]
		queue_redraw()
