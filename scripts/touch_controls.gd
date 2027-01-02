extends Control
## On-screen controls: a move stick on the left half (floating, or locked in its place) with RUN (on or off) above it;
## ATTACK, RELOAD, WEAPON, SNEAK and USE in an arc on the right. WEAPON: a tap swaps to the
## last weapon, a hold opens a wheel to slide over and let go (Q on a keyboard). ATTACK is an aim stick: hold it and drag to aim,
## and the player attacks by itself. A tap, or a finger held still, does nothing. RELOAD shows while a gun is
## in hand. USE stands apart from the others and is greyed with nothing in reach. Driving, there is no stick: gas and
## brake arrows on one side, steering arrows, HORN, LIGHTS and EXIT on the other (Settings swaps the sides). The arrows
## set move_vector. The buttons can be resized, and those on foot moved, in Settings. Colours come from ui.gd.
## With a keyboard and mouse (Settings.touch) the buttons are not drawn: only the weapon, in the corner, what E does
## and the wheel.

const UI := preload("res://scripts/ui.gd")
const LayoutEditor := preload("res://scripts/layout_editor.gd")
const STICK_R := 100.0  # the ring: full walking speed
const DRAG_PIXELS := 24.0  # a thumb this near to where it went down is not aiming
const AIM_TRAVEL := 130.0  # pixels of drag for full reach
const LEAST_TRAVEL := 45.0  # full reach near a screen edge, where there is no room for the whole drag
const EDGE_STRIP := 200.0  # a control this near an edge also takes the thumb between it and the edge
const STICK_AT := Vector2(260, 230)  # the move stick: from its side's edge, from the bottom
const ATTACK_SLACK := 15.0  # a thumb this far outside the ATTACK circle still counts
const PINCH_TOGETHER := 250  # ms: a finger on the stick side and a second one this soon after are a pinch
const HOLD := 300  # ms on WEAPON before the wheel opens
const WHEEL := 170.0  # from the wheel's middle to each weapon
## name -> [from the right edge, from the bottom, radius], mirrored when left handed. RUN's first number is from the
## edge on the stick's side, so that it stays by the stick on a screen of any width.
## SNEAK, WEAPON and RELOAD ring ATTACK, and USE sits outside them: every gap between neighbours is about 30.
const BUTTONS := {"attack": [200.0, 175.0, 86.0], "use": [476.0, 267.0, 64.0], "reload": [370.0, 163.0, 54.0], "sneak": [188.0, 345.0, 54.0],
	"weapon": [325.0, 300.0, 60.0], "run": [110.0, 405.0, 54.0]}  # RUN: 150 out from the stick and 175 above it
## Driving: name -> [from its side's edge, from the bottom]. "up" and "down" are on the pedal side, the rest on the
## other; the two sides are the left and the right, or the other way round with Settings.drive_swapped.
const DRIVE := {"up": [130.0, 280.0], "down": [130.0, 130.0], "left": [280.0, 130.0], "right": [130.0, 130.0],
	"horn": [130.0, 280.0], "lights": [280.0, 280.0], "exit": [430.0, 280.0]}
const ARROW := 100.0  # an arrow's plate
const KNOB := 1.3  # the side of ATTACK's sign, in radii of the button
const HORN_R := 54.0  # HORN and LIGHTS
const PAD_SLACK := 15.0  # a thumb this far outside a pair of arrows still counts
const LOCKED_REACH := 1.6  # a locked stick answers a thumb this many rings from its middle
const VERB_ICONS := {"OPEN": "door", "CLOSE": "door", "WATER": "water", "FILL": "water", "PUMP": "water", "SLEEP": "bed",
	"SEARCH": "bag", "LOOT": "bag", "STORE": "bag", "EXIT": "exit", "LOCKED": "lock", "PICK": "lock", "DRIVE": "exit", "CRAFT": "craft", "COOK": "food",
	"REFUEL": "fuel", "SIPHON": "fuel"}

static var _placed := {}  # button -> where it is, for the screen and settings in _placed_for
static var _placed_for := []

var move_vector := Vector2.ZERO
var aim_vector := Vector2.ZERO  # screen axes, length 0..1, zero while not aiming
var sprint_held := false:  # RUN is on
	set(v):
		if v != sprint_held:
			sprint_held = v
			queue_redraw()
var vehicle_mode := false:  # driving: arrows, HORN, LIGHTS and EXIT
	set(v):
		if v != vehicle_mode:
			vehicle_mode = v
			_reset()  # a finger held on the stick or an arrow does not carry over
var lights_on := false
var crouch_on := false:  # shown highlighted; the player owns the real state
	set(v):
		if v != crouch_on:
			crouch_on = v
			queue_redraw()
var gun_mode := false:  # a gun is in hand: the RELOAD button shows
	set(v):
		if v != gun_mode:
			gun_mode = v
			queue_redraw()
var reload_part := 0.0:  # how far a reload is, drawn around RELOAD
	set(v):
		if v != reload_part:
			reload_part = v
			queue_redraw()
var weapon_id := "":  # drawn on ATTACK, "" is a fist
	set(v):
		if v != weapon_id:
			weapon_id = v
			queue_redraw()
var ammo_text := "":  # "7 / 34" under the gun on WEAPON
	set(v):
		if v != ammo_text:
			ammo_text = v
			queue_redraw()
## Set false while a full-screen UI is open. blocked: screen Rect2s (HUD buttons) that ignore touches here.
var enabled := true:
	set(v):
		enabled = v
		visible = v
		if not v:
			_reset()  # a finger held through a menu must not go on aiming afterwards
var blocked: Array = []

var _stick_id := -1
var _origin := Vector2.ZERO
var _pos := Vector2.ZERO
var _stick_down := Vector2.ZERO  # where the stick finger landed; a locked stick's _origin is elsewhere
var _pads := {}  # finger id -> ["steer" or "pedal", position], for fingers on the arrows
var _aim_id := -1
var _aim_origin := Vector2.ZERO
var _aim_pos := Vector2.ZERO
var _free := {}  # finger id -> position, for fingers on no control: one turns the view, two pinch
var _spin_id := -1  # the finger that turns the view: one that was alone on no control from the start
var _spin_from := 0.0  # where it landed, x
var _spinning := false  # it has moved far enough to be a drag
var _turn := 0.0  # pixels dragged sideways, not yet taken
var _stick_at := 0  # ms, when the stick finger went down
var _zoom := 1.0
var _interact_flag := false
var _use_id := -9  # the finger on USE, -9 when none
var use_held: bool:
	get:
		return _use_id != -9
var use_label := "USE"  # the action for what is in reach
var use_active := false  # something is in reach
var use_prompt := ""  # the same in a sentence, shown beside the E key
var _crouch_flag := false
var _horn_flag := false
var _lights_flag := false
var _reload_flag := false
## Fists, then each carried weapon: {"id", "text" (rounds), "held"}.
var weapons: Array = []:
	set(v):
		if v != weapons:
			weapons = v
			queue_redraw()
var wheel_open := false
var _weapon_flag := -2  # -1 swap, else an index into weapons
var _holder := -3  # what presses WEAPON: a finger id, -1 the mouse, -2 the Q key, -3 nothing
var _held_at := 0
var _held_from := Vector2.ZERO
var _held_to := Vector2.ZERO
var _q_was := false
var _hint_t := 0.0


## True while a finger is on ATTACK and dragged.
var aiming: bool:
	get:
		return _aim_id != -1 and aim_vector != Vector2.ZERO


func _radius() -> float:
	return STICK_R * Settings.joystick_size


## Where a button sits and how large it is, on a screen of `view`. Also used by the layout editor.
static func button_at(button: String, view: Vector2) -> Dictionary:
	var key := [view, Settings.left_handed, Settings.button_size, Settings.joystick_size, Settings.button_pos.hash(), Settings.stick_pos.hash()]
	if key != _placed_for:
		_placed_for = key
		_placed = _place(view)
	return {"pos": _placed[button], "r": _size_of(button)}


## Every button's place. One the player moved stays where it was put, and the others at their own places; a button
## that would lie on another, on a place the HUD keeps or off the screen goes to the nearest free spot. The one
## moved last is placed first, so it is the others that make way.
static func _place(view: Vector2) -> Dictionary:
	var order: Array = Settings.button_pos.keys().filter(func(k): return BUTTONS.has(k))
	order.reverse()
	for button in BUTTONS:
		if not button in order:
			order.append(button)
	var out := {}
	for button in order:
		out[button] = _free_spot(button, _wanted(button, view), view, out)
	return out


## Where a button would stand if it had the screen to itself.
static func _wanted(button: String, view: Vector2) -> Vector2:
	var d: Array = BUTTONS[button]
	var moved: Array = Settings.button_pos.get(button, [])
	var spread := _spread()
	var from := Vector2(moved[0], moved[1]) if moved.size() == 2 else Vector2(d[0], d[1]) * spread
	if moved.size() != 2 and button == "run":
		# A larger stick ring pushes RUN up, as far as the menu button allows.
		var r := _size_of(button)
		var stick := stick_rest(view)
		var from_side := view.x - stick.x if Settings.left_handed else stick.x
		var up := view.y - stick.y
		var clear := up + STICK_R * Settings.joystick_size + r
		from = Vector2(view.x - maxf(r, from_side - (STICK_AT.x - float(d[0]))), minf(maxf(up + float(d[1]) - STICK_AT.y, clear), view.y - 232.0 - r))
	var x := view.x - from.x
	if Settings.left_handed:
		x = view.x - x
		if moved.size() != 2 and button == "run":
			x = minf(x, view.x + LayoutEditor.PAUSE_AT.position.x - _size_of(button) - 6.0)  # left of pause, chat and menu
			var stick := stick_rest(view)
			var need := STICK_R * Settings.joystick_size + _size_of(button)
			var dy := absf(stick.y - (view.y - from.y))
			if dy < need and Vector2(x, view.y - from.y).distance_to(stick) < need:
				x = stick.x - sqrt(need * need - dy * dy)  # past a large stick ring
	return Vector2(x, view.y - from.y)


## Larger buttons stand further apart.
static func _spread() -> float:
	return 1.0 + (Settings.button_size - 1.0) * 0.6


## The spot nearest to `at` where `button` is wholly on the screen and clear of `placed` and of the HUD.
static func _free_spot(button: String, at: Vector2, view: Vector2, placed: Dictionary) -> Vector2:
	var r := _size_of(button)
	var edge := Vector2.ONE * r
	var start := at.clamp(edge, view - edge)
	if _is_free(start, r, view, placed):
		return start
	for ring in range(1, 200):
		var best := Vector2.INF
		for i in 64:
			var p := (at + Vector2.from_angle(TAU * i / 64) * ring * 6.0).clamp(edge, view - edge)
			if p.distance_squared_to(at) < best.distance_squared_to(at) and _is_free(p, r, view, placed):
				best = p
		if best != Vector2.INF:
			return best
	return start


static func _is_free(at: Vector2, r: float, view: Vector2, placed: Dictionary) -> bool:
	for other in placed:
		if at.distance_to(placed[other]) < r + _size_of(other) + 2.0:
			return false
	for kept: Rect2 in LayoutEditor.taken(view):
		if at.distance_to(at.clamp(kept.position, kept.end)) < r:
			return false
	return true


func _at(button: String) -> Vector2:
	return button_at(button, get_viewport_rect().size)["pos"]


func _r(button: String) -> float:
	return _size_of(button)


static func _size_of(button: String) -> float:
	return float(BUTTONS[button][2]) * Settings.button_size


## Where a driving control sits on a screen of `view`. The arrows keep left on the left when the sides are swapped.
func drive_at(control: String) -> Vector2:
	var view := get_viewport_rect().size
	var on_left := (control in ["up", "down"]) != Settings.drive_swapped
	var name := control
	if on_left and control in ["left", "right"]:
		name = "right" if control == "left" else "left"
	var from := Vector2(DRIVE[name][0], DRIVE[name][1]) * _spread()
	return Vector2(from.x if on_left else view.x - from.x, view.y - from.y)


## The ground a thumb can use for a pair of arrows, sliding from one to the other.
func _pad_rect(a: String, b: String) -> Rect2:
	var half := Vector2.ONE * (ARROW * Settings.button_size * 0.5 + PAD_SLACK)
	return Rect2(drive_at(a) - half, half * 2.0).merge(Rect2(drive_at(b) - half, half * 2.0))


## A pair of arrows takes the thumb on it and between it and the screen edges beside it.
func _on_pad(at: Vector2, a: String, b: String) -> bool:
	var r := _pad_rect(a, b)
	var view := get_viewport_rect().size
	if r.position.x <= EDGE_STRIP:
		r = r.expand(Vector2(-1.0, r.position.y))
	if view.x - r.end.x <= EDGE_STRIP:
		r = r.expand(Vector2(view.x + 1.0, r.position.y))
	return r.expand(Vector2(r.position.x, view.y + 1.0)).has_point(at)


## move_vector from the fingers on the arrows: x steers, y is -1 for gas and 1 for brake.
func _update_drive() -> void:
	var v := Vector2.ZERO
	var steer := _pad_rect("left", "right").get_center()
	var pedal := _pad_rect("up", "down").get_center()
	for pad: Array in _pads.values():
		if pad[0] == "steer":
			v.x += signf(pad[1].x - steer.x)
		else:
			v.y += signf(pad[1].y - pedal.y)
	move_vector = v.clamp(-Vector2.ONE, Vector2.ONE)


## Where the stick rests, and stays when locked, on a screen of `view`. Also used by the layout editor.
static func stick_rest(view: Vector2) -> Vector2:
	var put: Array = Settings.stick_pos
	var from := STICK_AT if put.size() != 2 else Vector2(put[0], put[1])
	return Vector2(view.x - from.x if Settings.left_handed else from.x, view.y - from.y)


func _stick_rest() -> Vector2:
	return stick_rest(get_viewport_rect().size)


## True if `at` is on the square of half side `r` around `centre`, or between it and a screen edge close by: a thumb
## there has nothing else to want, and must not be lost in the gap.
func _reaches(at: Vector2, centre: Vector2, r: float) -> bool:
	var view := get_viewport_rect().size
	var box := Rect2(centre - Vector2.ONE * r, Vector2.ONE * r * 2.0)
	if box.position.x <= EDGE_STRIP:
		box = box.expand(Vector2(-1.0, centre.y))
	if view.x - box.end.x <= EDGE_STRIP:
		box = box.expand(Vector2(view.x + 1.0, centre.y))
	if view.y - box.end.y <= EDGE_STRIP:
		box = box.expand(Vector2(centre.x, view.y + 1.0))
	return box.has_point(at)


## The drag `off` from `from` as -1..1 of `travel` pixels. Toward an edge closer than that, the room there is to the
## edge is the whole of it: a thumb that went down near an edge can still push all the way.
func _deflect(off: Vector2, from: Vector2, travel: float) -> Vector2:
	var view := get_viewport_rect().size
	var room := Vector2(from.x if off.x < 0.0 else view.x - from.x, from.y if off.y < 0.0 else view.y - from.y)
	var full := room.clamp(Vector2.ONE * minf(LEAST_TRAVEL, travel), Vector2.ONE * travel)
	return (off / full).limit_length(1.0)


func _attack_pos() -> Vector2:
	return _at("attack")


func _interact_pos() -> Vector2:
	return drive_at("exit") if vehicle_mode else _at("use")  # driving, USE is EXIT, with a place of its own


func _crouch_pos() -> Vector2:
	return _at("sneak")


func _reload_pos() -> Vector2:
	return _at("reload")


## True if a mouse click there is for the controls, not a shot.
func on_weapon(at: Vector2) -> bool:
	return not vehicle_mode and (wheel_open or at.distance_to(_weapon_pos()) < _r("weapon"))


## WEAPON's place: with no buttons around it, the corner.
func _weapon_pos() -> Vector2:
	return _at("weapon") if Settings.touch else get_viewport_rect().size - Vector2.ONE * (_r("weapon") + 30.0)


func set_use(label: String, prompt := "") -> void:
	if prompt != use_prompt:
		use_prompt = prompt
		queue_redraw()
	var active := label != ""
	if label == "":
		label = "USE"
	if label != use_label or active != use_active:
		use_label = label
		use_active = active
		queue_redraw()


## True once per interact tap.
func take_interact() -> bool:
	var f := _interact_flag
	_interact_flag = false
	return f


## True once per crouch tap.
func take_crouch() -> bool:
	var f := _crouch_flag
	_crouch_flag = false
	return f


## True once per HORN tap (while driving).
func take_horn() -> bool:
	var f := _horn_flag
	_horn_flag = false
	return f


## True once per LIGHTS tap (while driving).
func take_lights() -> bool:
	var f := _lights_flag
	_lights_flag = false
	return f


## True once per RELOAD tap.
func take_reload() -> bool:
	var f := _reload_flag
	_reload_flag = false
	return f


## A number key: the nth carried weapon, as the wheel numbers them (0 is fists).
func pick_weapon(n: int) -> void:
	_weapon_flag = n


## The weapon asked for since the last call: -2 none, -1 the last one, else an index into weapons.
func take_weapon() -> int:
	var f := _weapon_flag
	_weapon_flag = -2
	return f


func _hold_weapon(by: int, at: Vector2) -> void:
	_holder = by
	_held_at = Time.get_ticks_msec()
	_held_from = at
	_held_to = at


func _release_weapon() -> void:
	if not wheel_open:
		_weapon_flag = -1
	elif _picked() >= 0:
		_weapon_flag = _picked()
	_holder = -3
	wheel_open = false
	queue_redraw()


func _move_weapon(at: Vector2) -> void:
	_held_to = at
	if at.distance_to(_held_from) > 50.0:
		wheel_open = true
	queue_redraw()


## The wheel stands around WEAPON (or the mouse, for the Q key), pushed in from the screen's edges.
func _wheel_middle() -> Vector2:
	var edge := Vector2.ONE * (WHEEL + 66.0)
	var at := _held_from if _holder == -2 else _weapon_pos()
	return at.clamp(edge, get_viewport_rect().size - edge)


func _wheel_at(i: int) -> Vector2:
	return _wheel_middle() + Vector2.UP.rotated(TAU * i / weapons.size()) * WHEEL


func _picked() -> int:
	if _held_to.distance_to(_held_from) < 30.0:
		return -1
	for i in weapons.size():
		if _held_to.distance_to(_wheel_at(i)) < 76.0:
			return i
	return -1


## How much further out to look, from the pinching since the last call (below 1: closer).
func take_zoom() -> float:
	var f := _zoom
	_zoom = 1.0
	return f


## Pixels dragged sideways to turn the view since the last call.
func take_turn() -> float:
	var f := _turn
	_turn = 0.0
	return f


## A finger on no control. Returns true if it is part of a pinch, which then keeps it from the move stick.
func _pinch_down(id: int, at: Vector2, on_stick_side: bool) -> bool:
	if _free.size() >= 2:
		return false
	# A stick finger that has not moved yet and only just landed was the first finger of a pinch.
	if _free.is_empty() and _stick_id != -1 and Time.get_ticks_msec() - _stick_at < PINCH_TOGETHER \
			and _pos.distance_to(_stick_down) < DRAG_PIXELS:
		_free[_stick_id] = _pos
		_stick_id = -1
		move_vector = Vector2.ZERO
	if on_stick_side and _stick_id == -1 and _free.is_empty():
		return false
	_free[id] = at
	_spin_id = id if _free.size() == 1 else -1
	_spin_from = at.x
	_spinning = false
	return true


func _pinch_drag(id: int, at: Vector2) -> void:
	if id == _spin_id:
		if _spinning:
			_turn += at.x - _free[id].x
		elif absf(at.x - _spin_from) > DRAG_PIXELS:
			_spinning = true
	var before := _pinch_span()
	_free[id] = at
	var after := _pinch_span()
	if before > DRAG_PIXELS and after > DRAG_PIXELS:
		_zoom *= before / after


func _pinch_span() -> float:
	var p: Array = _free.values()
	return p[0].distance_to(p[1]) if p.size() == 2 else 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Settings.changed.connect(queue_redraw)
	Settings.device_changed.connect(_device_changed)
	var eye: Control = preload("res://scripts/detect_eye.gd").new()
	eye.name = "Eye"
	add_child(eye)


func _device_changed() -> void:
	if not Settings.touch:
		_reset()
		sprint_held = false  # there is no RUN to turn off
	queue_redraw()


func _reset() -> void:
	_stick_id = -1
	_aim_id = -1
	_free.clear()
	_pads.clear()
	_spin_id = -1
	_turn = 0.0
	_holder = -3
	wheel_open = false
	move_vector = Vector2.ZERO
	aim_vector = Vector2.ZERO
	queue_redraw()


func _process(delta: float) -> void:
	var focus := get_viewport().gui_get_focus_owner()
	var q := Settings.down("weapon") and not focus is LineEdit and not _mouse_on_ui()
	if q and not _q_was and enabled and not vehicle_mode and _holder == -3:
		_hold_weapon(-2, get_viewport().get_mouse_position())
	elif _holder == -2:
		_move_weapon(get_viewport().get_mouse_position())
		if not q:
			_release_weapon()
	_q_was = q
	if _holder != -3 and not wheel_open and Time.get_ticks_msec() - _held_at >= HOLD:
		wheel_open = true
		queue_redraw()
	if not Settings.stick_shown and not vehicle_mode and move_vector.length() > 0.5:
		Settings.stick_shown = true
		Settings.save_settings()
	if not Settings.attack_shown and aiming:
		Settings.attack_shown = true
		Settings.save_settings()
	if enabled and Settings.touch and not (Settings.stick_shown and Settings.attack_shown):
		_hint_t += delta
		queue_redraw()


## A weapon key that is a mouse button does not fire over a menu or a HUD button.
func _mouse_on_ui() -> bool:
	if not (Settings.binds["weapon"] as Array).any(func(code): return code < 0):
		return false
	var mp := get_viewport().get_mouse_position()
	return not enabled or blocked.any(func(r: Rect2): return r.has_point(mp))


func _input(e: InputEvent) -> void:
	if not enabled:
		if _stick_id != -1 or _aim_id != -1 or _holder != -3 or not _free.is_empty() or not _pads.is_empty():
			_reset()
		return
	# A PC has no touch buttons, so a finger on its screen presses none.
	if Settings.desktop and (e is InputEventScreenTouch or e is InputEventScreenDrag):
		return
	# A real mouse (a PC) can use WEAPON too.
	if e is InputEventMouseButton:
		if e.device != InputEvent.DEVICE_ID_EMULATION and e.button_index == MOUSE_BUTTON_LEFT and not vehicle_mode:
			if not e.pressed and _holder == -1:
				_release_weapon()
			elif e.pressed and _holder == -3 and e.position.distance_to(_weapon_pos()) < _r("weapon"):
				_hold_weapon(-1, e.position)
		return
	if e is InputEventMouseMotion:
		if _holder == -1:
			_move_weapon(e.position)
		return
	var half := get_viewport_rect().size.x * 0.5
	if e is InputEventScreenTouch:
		var on_stick_side: bool = (e.position.x < half) != Settings.left_handed
		if e.pressed:
			for r in blocked:
				if r.has_point(e.position):
					return
			_forget(e.index)  # a phone may lose a release: a new press of that finger starts over
			if vehicle_mode:
				_press_driving(e.index, e.position)
			else:
				_press_on_foot(e.index, e.position, on_stick_side)
		else:
			if e.index == _holder:
				_release_weapon()
			_forget(e.index)
		queue_redraw()
	elif e is InputEventScreenDrag:
		if e.index == _holder:
			_move_weapon(e.position)
		elif _free.has(e.index):
			_pinch_drag(e.index, e.position)
		elif _pads.has(e.index):
			_pads[e.index][1] = e.position
			_update_drive()
		elif e.index == _stick_id:
			_pos = e.position
			move_vector = _deflect(_pos - _origin, _origin, _radius())
		elif e.index == _aim_id:
			_aim_pos = e.position
			var off := _aim_pos - _aim_origin
			var pixels := off.length()
			# A finger that only wobbles on the button is not aiming.
			aim_vector = Vector2.ZERO if pixels <= DRAG_PIXELS \
				else off / pixels * clampf(_deflect(off, _aim_origin, AIM_TRAVEL).length() * (pixels - DRAG_PIXELS) / pixels \
					* AIM_TRAVEL / (AIM_TRAVEL - DRAG_PIXELS), 0.05, 1.0)
		queue_redraw()


## The buttons come before the stick: one may stand on the stick's half, moved there or on a narrow screen.
func _press_on_foot(id: int, at: Vector2, on_stick_side: bool) -> void:
	if _holder == -3 and at.distance_to(_at("weapon")) < _r("weapon"):
		_hold_weapon(id, at)
	elif at.distance_to(_interact_pos()) < _r("use"):
		_interact_flag = use_active  # greyed, it takes the touch and does nothing
		_use_id = id
	elif gun_mode and at.distance_to(_reload_pos()) < _r("reload"):
		_reload_flag = true
	elif at.distance_to(_at("run")) < _r("run"):
		sprint_held = not sprint_held
	elif at.distance_to(_crouch_pos()) < _r("sneak"):
		_crouch_flag = true
	elif _aim_id == -1 and (at.distance_to(_attack_pos()) < _r("attack") + ATTACK_SLACK \
			or _reaches(at, _attack_pos(), _r("attack")) and (at - _attack_pos()).dot(get_viewport_rect().size * 0.5 - _attack_pos()) < 0.0):
		_aim_id = id
		_aim_origin = at
		_aim_pos = at
	else:
		var stick := on_stick_side and _stick_id == -1 \
			and (not Settings.lock_stick or at.distance_to(_stick_rest()) < _radius() * LOCKED_REACH or _reaches(at, _stick_rest(), _radius()))
		if stick and not _pinch_down(id, at, true):
			_stick_id = id
			_stick_at = Time.get_ticks_msec()
			_stick_down = at
			_origin = _stick_rest() if Settings.lock_stick else at
			_pos = at
			move_vector = _deflect(_pos - _origin, _origin, _radius())
		elif not _free.has(id) and _stick_id != id:
			_pinch_down(id, at, stick)


func _press_driving(id: int, at: Vector2) -> void:
	var horn := HORN_R * Settings.button_size
	if at.distance_to(_interact_pos()) < _r("use"):
		_interact_flag = use_active
	elif at.distance_to(drive_at("horn")) < horn:
		_horn_flag = true
	elif at.distance_to(drive_at("lights")) < horn:
		_lights_flag = true
	elif _on_pad(at, "left", "right"):
		_pads[id] = ["steer", at]
		_update_drive()
	elif _on_pad(at, "up", "down"):
		_pads[id] = ["pedal", at]
		_update_drive()
	else:
		_pinch_down(id, at, false)


## Lets go of whatever finger `id` was on, WEAPON aside.
func _forget(id: int) -> void:
	if id == _use_id:
		_use_id = -9
	_free.erase(id)
	if _pads.erase(id):
		_update_drive()
	if id == _spin_id:
		_spin_id = -1
	if id == _stick_id:
		_stick_id = -1
		move_vector = Vector2.ZERO
	elif id == _aim_id:
		_aim_id = -1
		aim_vector = Vector2.ZERO


# ---------------------------------------------------------------- drawing

var _plates := {}

func _icon(icon_name: String, at: Vector2, side: float, color: Color = UI.BONE) -> void:
	draw_texture_rect(UI.icon(icon_name, 96), Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side), false, color)


func _text(text: String, at: Vector2, size_px: int, color: Color = UI.TEXT) -> void:
	var f := UI.font(true)
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	draw_string(f, at + Vector2(-w * 0.5, size_px * 0.35), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)


## A road sign of `side` pixels centred on `at`. Plates are kept so their wear does not crawl between frames.
func _sign(at: Vector2, side: float, paint: String, line: Color, shape := "", worn := true) -> void:
	var key := paint + shape
	if not _plates.has(key):
		_plates[key] = UI.plate(paint, line, 0, worn, shape)
	draw_style_box(_plates[key], Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side))


## A square sign button: an icon, with a word under it when the icon alone would not do.
func _round(at: Vector2, r: float, icon_name: String, word: String, on := false) -> void:
	_sign(at, r * 1.85, "yellow" if on else "white", UI.INK)
	if word == "":
		_icon(icon_name, at, r, UI.INK)
		return
	_icon(icon_name, at - Vector2(0, r * 0.2), r * 0.8, UI.INK)
	_text(word, at + Vector2(0, r * 0.46), int(maxf(20.0, r * 0.46)), UI.INK)


func _draw() -> void:
	if not Settings.touch:
		_draw_keys()
		return
	if vehicle_mode:
		_draw_driving()
		return
	var center := _origin if _stick_id != -1 else _stick_rest()
	var ring := _radius()
	stick_base(self, center, ring)
	var knob := center if _stick_id == -1 else center + (_pos - _origin).limit_length(ring)
	_sign(knob, 84.0 * Settings.joystick_size, "white", Color.TRANSPARENT, "octagon")

	_draw_use()
	_round(_crouch_pos(), _r("sneak"), "sneak", "", crouch_on)
	_round(_at("run"), _r("run"), "run", "", sprint_held)
	if gun_mode:
		_round(_reload_pos(), _r("reload"), "reload", "")
		if reload_part > 0.0:
			draw_arc(_reload_pos(), _r("reload") + 8.0, -PI * 0.5, -PI * 0.5 + TAU * reload_part, 48, UI.YELLOW, 7.0, true)

	# ATTACK is one joystick, drawn as a fighting game stick: a worn base like the move stick's, and on it the red sign
	# as the knob that follows the thumb's drag. The ground a thumb has for it is larger than what is drawn.
	var ar := _r("attack")
	var grip := _knob_at()
	stick_base(self, _attack_pos(), ar)
	_sign(grip, ar * KNOB, "red", UI.BONE, "octagon")
	_weapon_picture(weapon_id, grip, ar * 0.8, UI.BONE)

	_draw_weapon()
	_draw_hint(center)
	if wheel_open:
		_draw_wheel()


## What a stick stands on, drawn on `on`: also by the layout editor.
static func stick_base(on: CanvasItem, at: Vector2, r: float) -> void:
	on.draw_circle(at, r, Color(UI.INK, 0.36))
	on.draw_arc(at, r - 4.0, 0.0, TAU, 64, UI.BONE, 8.0, true)


## Where the ATTACK knob is drawn: on its base, or leaning the way the thumb drags.
func _knob_at() -> Vector2:
	var at := _attack_pos()
	if _aim_id != -1:
		at += (_aim_pos - _aim_origin).limit_length(AIM_TRAVEL) * (_r("attack") / AIM_TRAVEL)
	return at


func _draw_weapon() -> void:
	var wp := _weapon_pos()
	var wr := _r("weapon")
	_sign(wp, wr * 1.85, "yellow" if _holder != -3 else "white", UI.INK)
	_weapon_picture(weapon_id, wp - Vector2(0, wr * 0.2 if ammo_text != "" else 0.0), wr * 1.05, UI.INK)
	if ammo_text != "":
		_text(ammo_text, wp + Vector2(0, wr * 0.52), int(maxf(22.0, wr * 0.48)), UI.INK)


## Keyboard and mouse: the weapon with its key, sneaking, and what the keys do here. A PC shows the weapon and the action, no keys.
func _draw_keys() -> void:
	var view := get_viewport_rect().size
	if not vehicle_mode:
		var wp := _weapon_pos()
		var wr := _r("weapon")
		_draw_weapon()
		if gun_mode and reload_part > 0.0:
			draw_arc(wp, wr + 8.0, -PI * 0.5, -PI * 0.5 + TAU * reload_part, 48, UI.YELLOW, 7.0, true)
		if not Settings.desktop:
			var held := Settings.key_name("weapon")
			_key_card(Vector2(minf(wp.x, view.x - 90.0), wp.y - wr - 30.0), held + "  " + Settings.key_name("reload") if gun_mode else held, "")
			if crouch_on:
				_round(wp - Vector2(wr * 2.4, 0), wr * 0.7, "sneak", "", true)
	if vehicle_mode and not Settings.desktop:
		var k := func(action: String) -> String: return Settings.key_name(action)
		_key_card(Vector2(view.x * 0.5, view.y - 150.0), "", "%s gas   %s brake   %s %s steer   %s horn   %s lights" % [
			k.call("up"), k.call("down"), k.call("left"), k.call("right"), k.call("horn"), k.call("lights")])
	if use_active:
		var said := use_prompt if use_prompt != "" else use_label.capitalize()
		_key_card(Vector2(view.x * 0.5, view.y - (210.0 if vehicle_mode else 60.0)), "" if Settings.desktop else "Press " + Settings.key_name("use"), said)  # a PC shows the action, no key
	if wheel_open:
		_draw_wheel()


## A dark card centred on `at`: a key in yellow, then what it does.
func _key_card(at: Vector2, key: String, said: String) -> void:
	var f := UI.font(true)
	var key_w := f.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x if key != "" else 0.0
	var said_w := f.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x if said != "" else 0.0
	var gap := 18.0 if key != "" and said != "" else 0.0
	var w := key_w + gap + said_w
	draw_style_box(UI.box(Color(UI.INK, 0.82), 8, 0, 2, Color(UI.BONE, 0.5)), Rect2(at - Vector2(w * 0.5 + 16.0, 24.0), Vector2(w + 32.0, 48.0)))
	var x := at.x - w * 0.5
	if key != "":
		draw_string(f, Vector2(x, at.y + 10.0), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, UI.YELLOW)
	if said != "":
		draw_string(f, Vector2(x + key_w + gap, at.y + 10.0), said, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, UI.TEXT)


## USE, or EXIT while driving.
func _draw_use() -> void:
	var verb := use_label.capitalize()
	var u := _r("use")
	var ink := UI.INK if use_active else Color(UI.BONE, 0.45)
	_sign(_interact_pos(), u * 2.25, "yellow" if use_active else "steel", ink, "diamond", use_active)
	_icon(VERB_ICONS.get(use_label, "hand"), _interact_pos() - Vector2(0, u * 0.24), u * 0.64, ink)
	_text(verb, _interact_pos() + Vector2(0, u * 0.34), 22 if verb.length() < 7 else 20, ink)


func _draw_driving() -> void:
	_draw_use()
	var horn := HORN_R * Settings.button_size
	_round(drive_at("horn"), horn, "horn", "")
	_round(drive_at("lights"), horn, "light", "", lights_on)
	var grow: float = Settings.button_size
	for arrow in [["up", Vector2.UP], ["down", Vector2.DOWN], ["left", Vector2.LEFT], ["right", Vector2.RIGHT]]:
		var at := drive_at(arrow[0])
		var dir: Vector2 = arrow[1]
		_sign(at, ARROW * grow, "yellow" if move_vector.dot(dir) > 0.5 else "white", UI.INK)
		var shape := PackedVector2Array()
		for q in [Vector2(0, -32), Vector2(30, 0), Vector2(12, 0), Vector2(12, 30), Vector2(-12, 30), Vector2(-12, 0), Vector2(-30, 0)]:
			shape.append(at + (q * grow).rotated(Vector2.UP.angle_to(dir)))
		draw_colored_polygon(shape, UI.INK)


func _weapon_picture(id: String, at: Vector2, side: float, color: Color) -> void:
	if id == "":
		_icon("fist", at, side, color)
	else:
		draw_texture_rect(UI.item_icon(id, 128), Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side), false, UI.item_tint(id, color))


func _draw_wheel() -> void:
	var middle := _wheel_middle()
	draw_circle(middle, WHEEL + 72.0, Color(UI.INK, 0.82))
	draw_arc(middle, WHEEL + 68.0, 0.0, TAU, 96, UI.YELLOW, 6.0, true)
	var picked := _picked()
	for i in weapons.size():
		var w: Dictionary = weapons[i]
		var at := _wheel_at(i)
		var on := i == picked
		_sign(at, 120.0 if on else 108.0, "yellow" if on else ("white" if w["held"] else "steel"), UI.INK if on or w["held"] else UI.BONE)
		var ink: Color = UI.INK if on or w["held"] else UI.BONE
		var has_text: bool = w["text"] != ""
		_weapon_picture(w["id"], at - Vector2(0, 12 if has_text else 0), 64.0, ink)
		if has_text:
			_text(w["text"], at + Vector2(0, 30), 26, ink)
	var shown: int = picked
	for i in weapons.size():
		if shown < 0 and weapons[i]["held"]:
			shown = i
	if shown >= 0:
		var id: String = weapons[shown]["id"]
		_text("Fists" if id == "" else ItemDB.item_name(id), middle, 34)


## A moving hand that shows the stick, then ATTACK, the first time only.
func _draw_hint(stick: Vector2) -> void:
	if Settings.stick_shown and Settings.attack_shown:
		return
	var from := _attack_pos()
	var push := Vector2(-90, -60)
	if not Settings.stick_shown:
		from = stick
		push = Vector2(0, -130)
	var at := from + push * smoothstep(0.0, 1.0, fmod(_hint_t, 1.8) / 1.2)
	draw_line(from, at, Color(UI.BONE, 0.35), 10.0, true)
	_icon("hand", at + Vector2(12, 34), 84.0, UI.BONE)
