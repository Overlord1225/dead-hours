extends Control
## "Move the buttons": the touch buttons, the move stick and the chat shown where they are, each dragged by a finger
## or the mouse. The chat is also resized by its lower right corner.

const UI := preload("res://scripts/ui.gd")
const Touch := preload("res://scripts/touch_controls.gd")
const ICONS := {"attack": "fist", "use": "hand", "reload": "reload", "sneak": "sneak", "weapon": "pistol", "run": "run"}
## The places the HUD keeps (hud.gd), as [corner, offset, size]: pause, bag, minimap, chat and the bars.
const PAUSE_AT := Rect2(-128, 24, 96, 96)  # x from the right edge
const BAG_AT := Rect2(-128, 246, 96, 96)  # x from the right edge
const CHAT_AT := Rect2(-128, 135, 96, 96)  # x from the right edge: between pause and menu
const BARS_AT := Rect2(0, 0, 380, 200)
const MAP_AT := Rect2(-352, 24, 200, 200)  # x from the right edge
const STATUS_AT := Rect2(0, 0, 430, 290)  # the bars, the needs and two rows of status chips: the chat never covers it
const CHAT_DEFAULT := Rect2(430, 100, 495, 300)  # beside them, short of the minimap at 16:9
const CHAT_MIN := Vector2(420, 260)
const GRIP := 64.0  # the chat's resize corner
const BAR_Y := [408.0, 8.0, 628.0]  # Reset and Done: under the chat, over it, or at the bottom

var _bar: Control
var _held := ""  # a button, "stick", "chat" or "size"
var _grab := Vector2.ZERO  # from the chat's corner to where it was taken


func _ready() -> void:
	theme = UI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bar := UI.hbox(14)
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, BAR_Y[0])
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(bar)
	_bar = bar
	var reset := UI.button("Reset", 200)
	reset.pressed.connect(func():
		Settings.button_pos = {}
		Settings.stick_pos = []
		Settings.chat_rect = []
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
	return [Rect2(PAUSE_AT.position + right, PAUSE_AT.size), Rect2(BAG_AT.position + right, BAG_AT.size), Rect2(MAP_AT.position + right, MAP_AT.size), Rect2(CHAT_AT.position + right, CHAT_AT.size), BARS_AT]


## Where the chat opens on a touch screen of `view`: where it was put, kept on the screen and off the bars.
static func chat_at(view: Vector2) -> Rect2:
	var put: Array = Settings.chat_rect
	var r := CHAT_DEFAULT if put.size() != 4 else Rect2(put[0], put[1], put[2], put[3])
	r.size = r.size.clamp(CHAT_MIN, Vector2(view.x - STATUS_AT.end.x, view.y - CHAT_DEFAULT.position.y))
	r.position = r.position.clamp(Vector2.ZERO, view - r.size)
	if r.intersects(STATUS_AT):
		r.position.x = STATUS_AT.end.x
	return r


func _draw() -> void:
	draw_style_box(UI.plate("steel", Color.TRANSPARENT, 0, false), Rect2(Vector2.ZERO, size))
	for r in taken(size):
		draw_style_box(UI.box(Color(UI.INK, 0.6), 0, 0, 3, Color(UI.BONE, 0.3)), r)
	var chat := chat_at(size)
	for y: float in BAR_Y:  # out of the chat's way, so that its corner can always be taken
		if not chat.intersects(Rect2(_bar.position.x, y, _bar.size.x, _bar.size.y)):
			_bar.position.y = y
			break
	draw_style_box(UI.box(Color(UI.INK, 0.45), 8, 0, 3, UI.YELLOW), chat)
	draw_string(UI.font(true), chat.position + Vector2(20, chat.size.y * 0.5), "CHAT", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UI.BONE)
	draw_rect(Rect2(chat.end - Vector2.ONE * GRIP, Vector2.ONE * GRIP), UI.YELLOW)
	var stick := Touch.stick_rest(size)
	var ring := Touch.STICK_R * Settings.joystick_size
	Touch.stick_base(self, stick, ring)
	draw_style_box(UI.plate("white", Color.TRANSPARENT, 0, true, "octagon"), Rect2(stick - Vector2.ONE * 42.0 * Settings.joystick_size, Vector2.ONE * 84.0 * Settings.joystick_size))
	for button in Touch.BUTTONS:
		var b: Dictionary = Touch.button_at(button, size)
		var paint: String = {"attack": "red", "use": "yellow"}.get(button, "white")
		var shape: String = {"attack": "octagon", "use": "diamond"}.get(button, "")
		var side: float = b["r"] * (Touch.KNOB if button == "attack" else (2.25 if button == "use" else 1.85))
		if button == "attack":
			Touch.stick_base(self, b["pos"], b["r"])
		draw_style_box(UI.plate(paint, UI.BONE if button == "attack" else UI.INK, 0, true, shape), Rect2(b["pos"] - Vector2.ONE * side * 0.5, Vector2.ONE * side))
		draw_texture_rect(UI.icon(ICONS[button], 96), Rect2(b["pos"] - Vector2.ONE * b["r"] * 0.5, Vector2.ONE * b["r"]), false, UI.BONE if button == "attack" else UI.INK)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_held = _under(e.position) if e.pressed else ""
	elif e is InputEventMouseMotion and _held == "stick":
		_move_stick(e.position)
	elif e is InputEventMouseMotion and _held in ["chat", "size"]:
		var r := chat_at(size)
		if _held == "chat":
			r.position = e.position - _grab
		else:
			r.size = e.position + _grab - r.position
		Settings.chat_rect = [r.position.x, r.position.y, r.size.x, r.size.y]
		r = chat_at(size)
		Settings.chat_rect = [r.position.x, r.position.y, r.size.x, r.size.y]
		queue_redraw()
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


## What a press at `at` takes hold of. The chat lies under the rest.
func _under(at: Vector2) -> String:
	var chat := chat_at(size)
	_grab = at - chat.position
	if Rect2(chat.end - Vector2.ONE * GRIP, Vector2.ONE * GRIP).has_point(at):
		_grab = chat.end - at
		return "size"
	for button in Touch.BUTTONS:
		var b: Dictionary = Touch.button_at(button, size)
		if at.distance_to(b["pos"]) < b["r"]:
			return button
	if at.distance_to(Touch.stick_rest(size)) < Touch.STICK_R * Settings.joystick_size:
		return "stick"
	return "chat" if chat.has_point(at) else ""


## The stick stays on its own half of the screen, whole, and off the bars.
func _move_stick(at: Vector2) -> void:
	var r := Touch.STICK_R * Settings.joystick_size
	var from_side := size.x - at.x if Settings.left_handed else at.x
	var x := clampf(from_side, r, size.x * 0.5 - r)
	var y := clampf(size.y - at.y, r, size.y - STATUS_AT.end.y)
	Settings.stick_pos = [x, y]
	queue_redraw()
