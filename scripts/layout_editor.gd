extends Control
## "Move the buttons": the touch buttons shown where they are, each dragged by a finger or the mouse.

const UI := preload("res://scripts/ui.gd")
const Touch := preload("res://scripts/touch_controls.gd")
const ICONS := {"attack": "fist", "use": "hand", "reload": "reload", "sneak": "sneak"}
## The places the HUD keeps (hud.gd), as [corner, offset, size]: pause, bag, chat and the bars.
const PAUSE_AT := Rect2(-128, 24, 96, 96)  # x from the right edge
const BAG_AT := Rect2(-128, 182, 96, 96)  # x from the right edge
const CHAT_AT := Rect2(32, 230, 96, 96)
const BARS_AT := Rect2(0, 0, 380, 200)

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


## A button cannot be left on any of these.
func _taken() -> Array:
	var right := Vector2(size.x, 0)
	return [Rect2(PAUSE_AT.position + right, PAUSE_AT.size), Rect2(BAG_AT.position + right, BAG_AT.size), CHAT_AT, BARS_AT]


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UI.SCREEN)
	for r in _taken():
		draw_style_box(UI.box(UI.SLOT), r)
	for button in Touch.BUTTONS:
		var b: Dictionary = Touch.button_at(button, size)
		draw_circle(b["pos"], b["r"], UI.RED if button == "attack" else UI.SURFACE)
		draw_arc(b["pos"], b["r"] - 1.5, 0.0, TAU, 64, UI.BONE, 3.0, true)
		var side: float = b["r"]
		draw_texture_rect(UI.icon(ICONS[button], 96), Rect2(b["pos"] - Vector2.ONE * side * 0.5, Vector2.ONE * side), false, UI.BONE)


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
		for taken: Rect2 in _taken():
			if at.distance_to(at.clamp(taken.position, taken.end)) < r:
				return
		var x := at.x if Settings.left_handed else size.x - at.x
		Settings.button_pos[_held] = [x, size.y - at.y]
		queue_redraw()
