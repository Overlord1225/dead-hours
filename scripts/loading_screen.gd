extends CanvasLayer
## Covers the screen while a world is built: the chosen map from above, a drop to its streets, then a glide
## over them for at least GLIDE_SECONDS. A broken clock's hand and a bar follow the real progress.
## The menu puts it under the tree's root, so that it lives through the change of scene.

const UI := preload("res://scripts/ui.gd")
const ABOVE_SECONDS := 1.0
const DROP_SECONDS := 0.4
const GLIDE_SECONDS := 3.0
const GLIDE_SPEED := 130.0  # px per second

var map_name := "town"
var _t := 0.0  # counts drawn frames only: a long stall while the world is built does not eat the glide
var _share := 0.0
var _root: Control
var _strip: TextureRect
var _above: TextureRect
var _clock: Control
var _bar: UI.Tape


## The loading screen already up, or a new one under `parent`.
static func show_in(parent: Node, map: String) -> Node:
	var held := parent.get_tree().root.get_node_or_null("Loading")
	if held != null and not held.is_queued_for_deletion():
		return held
	var screen = load("res://scripts/loading_screen.gd").new()
	screen.name = "Loading"
	screen.map_name = map
	parent.add_child(screen)
	return screen


func _ready() -> void:
	layer = 10  # above the HUD
	_root = Control.new()
	_root.theme = UI.theme()
	_root.clip_contents = true
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	_root.add_child(UI.shade(UI.INK))  # it also stops taps from reaching what is under it
	_strip = _picture("strip-" + map_name)
	_above = _picture("map-" + map_name)
	_above.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED

	# the place's name on a green road sign, and hazard tape that paints itself as the world is built
	for x in [120, 620]:
		var pole := UI.post(Rect2(x, 0, 30, 200))
		pole.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		pole.offset_top = -200
		pole.offset_bottom = 0
		_root.add_child(pole)
	var sign_card := UI.card(UI.PAN, 30, "green")
	sign_card.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	sign_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	sign_card.offset_left = 64
	sign_card.offset_right = 714
	sign_card.offset_bottom = -108
	sign_card.custom_minimum_size = Vector2(650, 136)
	_root.add_child(sign_card)
	var row := UI.hbox(28)
	sign_card.add_child(row)
	_clock = Control.new()
	_clock.custom_minimum_size = Vector2(88, 88)
	_clock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_clock.draw.connect(_draw_clock)
	row.add_child(_clock)
	row.add_child(UI.label(str(UI.MAPS.get(map_name, [map_name.capitalize()])[0]), 62, UI.BONE, true))
	_bar = UI.tape(56)
	_bar.share = 0.0
	_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bar.offset_top = -88
	_bar.offset_bottom = -32
	_root.add_child(_bar)

	if map_name in UI.CREDIT_MAPS:
		var credit := UI.card(UI.PAN, 14, "white")
		credit.add_child(UI.label(UI.CREDIT, 24, UI.INK))
		credit.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 24)
		credit.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_root.add_child(credit)
	_animate()


func _picture(file: String) -> TextureRect:
	var r := TextureRect.new()
	var path := "res://assets/ui/%s.webp" % file
	if ResourceLoader.exists(path):
		r.texture = load(path)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_root.add_child(r)
	return r


func _animate() -> void:
	var view := _root.size
	var still: bool = Settings.less_motion
	if _strip.texture != null:
		_strip.size = Vector2(view.y * _strip.texture.get_width() / _strip.texture.get_height(), view.y)
		var glide := 0.0 if still else maxf(0.0, _t - ABOVE_SECONDS) * GLIDE_SPEED
		_strip.position.x = -minf(300.0 + glide, maxf(0.0, _strip.size.x - view.x))
	_above.size = view
	_above.pivot_offset = view * 0.5
	var drop := clampf((_t - ABOVE_SECONDS * 0.5) / (ABOVE_SECONDS * 0.5 + DROP_SECONDS), 0.0, 1.0)
	_above.scale = Vector2.ONE * (1.0 if still else 1.0 + 3.0 * drop * drop)
	_above.modulate.a = 1.0 - clampf((_t - ABOVE_SECONDS) / DROP_SECONDS, 0.0, 1.0)


func _draw_clock() -> void:
	var c := Vector2(44, 44)
	_clock.draw_arc(c, 38, 0.0, TAU, 64, UI.BONE, 9.0, true)
	_clock.draw_line(c, c + Vector2(22, 0), UI.BONE, 8.0)
	_clock.draw_line(c, c + Vector2.UP.rotated(TAU * _share) * 28.0, UI.BONE, 6.0)


func _process(delta: float) -> void:
	_t += minf(delta, 0.05)
	_animate()
	_clock.queue_redraw()


func set_progress(share: float) -> void:
	_share = share
	_bar.share = share


## True once the street has been glided over long enough. Without a display there is nothing to see.
func watched() -> bool:
	return DisplayServer.get_name() == "headless" or _t >= ABOVE_SECONDS + DROP_SECONDS + GLIDE_SECONDS


func finish() -> void:
	name = "LoadingDone"  # a new one may be asked for in this frame
	queue_free()
