extends Control
## On-screen controls: a floating move stick on the left half; ATTACK, USE (beside it, under the thumb), RELOAD,
## SNEAK, RUN (on or off) and the WEAPON switcher on the right half. WEAPON: a tap swaps to the
## last weapon, a hold opens a wheel to slide over and let go (Q on a keyboard). ATTACK is an aim stick: hold it and drag to aim,
## and the player attacks by itself. A tap, or a finger held still, does nothing. RELOAD shows while a gun is
## in hand. USE stands apart from the others and is greyed with nothing in reach. Driving, HORN, EXIT and LIGHTS take the places of ATTACK, USE
## and SNEAK. The buttons can be resized and moved in Settings. Colours come from ui.gd.

const UI := preload("res://scripts/ui.gd")
const STICK_R := 100.0  # the ring: full walking speed
const DRAG_PIXELS := 24.0  # a thumb this near to where it went down is not aiming
const AIM_TRAVEL := 130.0  # pixels of drag for full reach: ATTACK is this far from the screen edges
const ATTACK_SLACK := 15.0  # a thumb this far outside the ATTACK circle still counts
const PINCH_TOGETHER := 250  # ms: a finger on the stick side and a second one this soon after are a pinch
const HOLD := 300  # ms on WEAPON before the wheel opens
const WHEEL := 170.0  # from the wheel's middle to each weapon
## name -> [from the right edge, from the bottom, radius]
const BUTTONS := {"attack": [130.0, 130.0, 86.0], "use": [470.0, 130.0, 62.0], "reload": [400.0, 270.0, 52.0], "sneak": [225.0, 375.0, 52.0],
	"weapon": [290.0, 110.0, 60.0], "run": [110.0, 375.0, 52.0]}
const PAIR_GROWS_TO := 1.15  # SNEAK and RUN grow no further: larger, they no longer fit between USE and the menu button
const VERB_ICONS := {"OPEN": "door", "CLOSE": "door", "WATER": "water", "FILL": "water", "PUMP": "water", "SLEEP": "bed",
	"SEARCH": "bag", "LOOT": "bag", "STORE": "bag", "EXIT": "exit", "LOCKED": "lock", "DRIVE": "exit", "CRAFT": "craft", "COOK": "food",
	"REFUEL": "fuel", "SIPHON": "fuel"}

var move_vector := Vector2.ZERO
var aim_vector := Vector2.ZERO  # screen axes, length 0..1, zero while not aiming
var sprint_held := false:  # RUN is on
	set(v):
		if v != sprint_held:
			sprint_held = v
			queue_redraw()
var vehicle_mode := false:  # driving: HORN, EXIT and LIGHTS
	set(v):
		if v != vehicle_mode:
			vehicle_mode = v
			queue_redraw()
var lights_on := false
var crouch_on := false  # shown highlighted; the player owns the real state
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
var use_label := "USE"  # the action for what is in reach
var use_active := false  # something is in reach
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
	var d: Array = BUTTONS[button]
	var moved: Array = Settings.button_pos.get(button, [])
	var spread := 1.0 + (Settings.button_size - 1.0) * 0.6  # larger buttons stand further apart
	var from := Vector2(moved[0], moved[1]) if moved.size() == 2 else Vector2(d[0], d[1]) * spread
	if moved.size() != 2 and button in ["run", "sneak"]:
		from = _pair_at(button, view, spread)
	var x := view.x - from.x
	if Settings.left_handed:
		x = view.x - x
	return {"pos": Vector2(x, view.y - from.y), "r": _size_of(button)}


## SNEAK and RUN stand side by side under the minimap. Larger than usual, they also have to get past the menu button
## above RUN (left handed, the chat button) and past USE below SNEAK, so both move inwards together.
static func _pair_at(button: String, view: Vector2, spread: float) -> Vector2:
	var r := _size_of("run")
	var y := minf(float(BUTTONS["run"][1]) * spread, view.y - 228.0 - r)  # 224 is the foot of the minimap
	var run_x: float = float(BUTTONS["run"][0]) * spread
	var under := 330.0 if Settings.left_handed else 282.0  # the foot of the chat or the menu button, 128 wide
	if y + r > view.y - under:
		run_x = maxf(run_x, 132.0 + r)
	var apart := maxf((float(BUTTONS["sneak"][0]) - float(BUTTONS["run"][0])) * spread, r * 2.0 + 4.0)
	var sneak_x := run_x + apart
	var use: Array = BUTTONS["use"]
	var need: float = float(use[2]) * Settings.button_size + r + 4.0
	var high := y - float(use[1]) * spread
	if need > absf(high):
		sneak_x = maxf(sneak_x, float(use[0]) * spread + sqrt(need * need - high * high))
	return Vector2(sneak_x - apart if button == "run" else sneak_x, y)


func _at(button: String) -> Vector2:
	return button_at(button, get_viewport_rect().size)["pos"]


func _r(button: String) -> float:
	return _size_of(button)


static func _size_of(button: String) -> float:
	var grow: float = Settings.button_size
	if button in ["run", "sneak"]:
		grow = minf(grow, PAIR_GROWS_TO)
	return float(BUTTONS[button][2]) * grow


func _attack_pos() -> Vector2:
	return _at("attack")


func _interact_pos() -> Vector2:
	return _at("use")


func _crouch_pos() -> Vector2:
	return _at("sneak")


func _reload_pos() -> Vector2:
	return _at("reload")


## True if a mouse click there is for the controls, not a shot.
func on_weapon(at: Vector2) -> bool:
	return not vehicle_mode and (wheel_open or at.distance_to(_at("weapon")) < _r("weapon"))


func set_use(label: String) -> void:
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
	var at := _held_from if _holder == -2 else _at("weapon")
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
			and _pos.distance_to(_origin) < DRAG_PIXELS:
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


func _reset() -> void:
	_stick_id = -1
	_aim_id = -1
	_free.clear()
	_spin_id = -1
	_turn = 0.0
	_holder = -3
	wheel_open = false
	move_vector = Vector2.ZERO
	aim_vector = Vector2.ZERO
	queue_redraw()


func _process(delta: float) -> void:
	var focus := get_viewport().gui_get_focus_owner()
	var q := Input.is_physical_key_pressed(KEY_Q) and not focus is LineEdit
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
	if not Settings.stick_shown and move_vector.length() > 0.5:
		Settings.stick_shown = true
		Settings.save_settings()
	if not Settings.attack_shown and aiming:
		Settings.attack_shown = true
		Settings.save_settings()
	if enabled and not (Settings.stick_shown and Settings.attack_shown):
		_hint_t += delta
		queue_redraw()


func _input(e: InputEvent) -> void:
	if not enabled:
		if _stick_id != -1 or _aim_id != -1 or _holder != -3 or not _free.is_empty():
			_reset()
		return
	# A real mouse (a PC) can use WEAPON too.
	if e is InputEventMouseButton:
		if e.device != InputEvent.DEVICE_ID_EMULATION and e.button_index == MOUSE_BUTTON_LEFT and not vehicle_mode:
			if not e.pressed and _holder == -1:
				_release_weapon()
			elif e.pressed and _holder == -3 and e.position.distance_to(_at("weapon")) < _r("weapon"):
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
			var right := not on_stick_side
			if right and not vehicle_mode and _holder == -3 and e.position.distance_to(_at("weapon")) < _r("weapon"):
				_hold_weapon(e.index, e.position)
			elif on_stick_side and _stick_id == -1 and not _pinch_down(e.index, e.position, true):
				_stick_id = e.index
				_stick_at = Time.get_ticks_msec()
				_origin = e.position
				_pos = e.position
			elif right and e.position.distance_to(_interact_pos()) < _r("use"):
				_interact_flag = use_active  # greyed, it takes the touch and does nothing
			elif right and gun_mode and not vehicle_mode and e.position.distance_to(_reload_pos()) < _r("reload"):
				_reload_flag = true
			elif right and not vehicle_mode and e.position.distance_to(_at("run")) < _r("run"):
				sprint_held = not sprint_held
			elif right and e.position.distance_to(_crouch_pos()) < _r("sneak"):
				if vehicle_mode:
					_lights_flag = true
				else:
					_crouch_flag = true
			elif right and vehicle_mode and e.position.distance_to(_attack_pos()) < _r("attack"):
				_horn_flag = true
			elif right and _aim_id == -1 and not vehicle_mode \
					and e.position.distance_to(_attack_pos()) < _r("attack") + ATTACK_SLACK:
				_aim_id = e.index
				_aim_origin = e.position
				_aim_pos = e.position
			elif not _free.has(e.index) and _stick_id != e.index:
				_pinch_down(e.index, e.position, on_stick_side)
		else:
			if e.index == _holder:
				_release_weapon()
			_free.erase(e.index)
			if e.index == _spin_id:
				_spin_id = -1
			if e.index == _stick_id:
				_stick_id = -1
				move_vector = Vector2.ZERO
			elif e.index == _aim_id:
				_aim_id = -1
				aim_vector = Vector2.ZERO
		queue_redraw()
	elif e is InputEventScreenDrag:
		if e.index == _holder:
			_move_weapon(e.position)
		elif _free.has(e.index):
			_pinch_drag(e.index, e.position)
		elif e.index == _stick_id:
			_pos = e.position
			move_vector = ((_pos - _origin) / _radius()).limit_length(1.0)
		elif e.index == _aim_id:
			_aim_pos = e.position
			var off := _aim_pos - _aim_origin
			var pixels := off.length()
			# A finger that only wobbles on the button is not aiming.
			aim_vector = Vector2.ZERO if pixels <= DRAG_PIXELS \
				else off / pixels * clampf((pixels - DRAG_PIXELS) / (AIM_TRAVEL - DRAG_PIXELS), 0.05, 1.0)
		queue_redraw()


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
	var view := get_viewport_rect().size
	var rest := Vector2(view.x - 200.0 if Settings.left_handed else 200.0, view.y - 200.0)
	var center := _origin if _stick_id != -1 else rest
	var ring := _radius()
	draw_circle(center, ring, Color(UI.INK, 0.36))
	draw_arc(center, ring - 4.0, 0.0, TAU, 64, UI.BONE, 8.0, true)
	var knob := center if _stick_id == -1 else center + (_pos - _origin).limit_length(ring)
	_sign(knob, 84.0 * Settings.joystick_size, "white", Color.TRANSPARENT, "octagon")

	var verb := use_label.capitalize()
	var u := _r("use")
	var ink := UI.INK if use_active else Color(UI.BONE, 0.45)
	_sign(_interact_pos(), u * 2.25, "yellow" if use_active else "steel", ink, "diamond", use_active)
	_icon(VERB_ICONS.get(use_label, "hand"), _interact_pos() - Vector2(0, u * 0.24), u * 0.64, ink)
	_text(verb, _interact_pos() + Vector2(0, u * 0.34), 28 if verb.length() < 7 else 22, ink)
	if vehicle_mode:
		_round(_attack_pos(), _r("attack"), "horn", "Horn")
		_round(_crouch_pos(), _r("sneak"), "light", "", lights_on)
		return
	_round(_crouch_pos(), _r("sneak"), "sneak", "", crouch_on)
	_round(_at("run"), _r("run"), "run", "", sprint_held)
	if gun_mode:
		_round(_reload_pos(), _r("reload"), "reload", "")
		if reload_part > 0.0:
			draw_arc(_reload_pos(), _r("reload") + 8.0, -PI * 0.5, -PI * 0.5 + TAU * reload_part, 48, UI.YELLOW, 7.0, true)

	var atk := _attack_pos()
	var ar := _r("attack")
	if aiming:
		draw_circle(_aim_origin, AIM_TRAVEL, Color(UI.RED, 0.18))
	# the stop sign
	_sign(atk, ar * 2.0, "red", UI.BONE, "octagon")
	_weapon_picture(weapon_id, atk, ar, UI.BONE)
	if aiming:
		draw_circle(_aim_origin + (_aim_pos - _aim_origin).limit_length(AIM_TRAVEL), 40.0, Color(UI.BONE, 0.7))

	var wp := _at("weapon")
	var wr := _r("weapon")
	_sign(wp, wr * 1.85, "yellow" if _holder != -3 else "white", UI.INK)
	_weapon_picture(weapon_id, wp - Vector2(0, wr * 0.2 if ammo_text != "" else 0.0), wr * 1.05, UI.INK)
	if ammo_text != "":
		_text(ammo_text, wp + Vector2(0, wr * 0.52), int(maxf(22.0, wr * 0.48)), UI.INK)
	_draw_hint(center)
	if wheel_open:
		_draw_wheel()


func _weapon_picture(id: String, at: Vector2, side: float, color: Color) -> void:
	if id == "":
		_icon("fist", at, side, color)
	else:
		draw_texture_rect(UI.item_icon(id, 128), Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side), false, color)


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
	draw_line(from, at, Color(1, 1, 1, 0.35), 10.0, true)
	_icon("hand", at + Vector2(12, 34), 84.0, Color.WHITE)
