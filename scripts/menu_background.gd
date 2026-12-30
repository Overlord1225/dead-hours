extends Control
## The moving street behind the menus: a strip of game screenshots of one map gliding slowly back and forth,
## dimmed. The strips are assets/ui/strip-<map>.webp.

const UI := preload("res://scripts/ui.gd")
const GLIDE_SECONDS := 70.0  # one way

var map_name := ""
var _pic: TextureRect
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pic = TextureRect.new()
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pic)
	var dim := UI.shade()
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	if map_name != "":
		set_map(map_name)


func set_map(map: String) -> void:
	map_name = map
	if _pic == null:
		return
	var path := "res://assets/ui/strip-%s.webp" % map
	_pic.texture = load(path if ResourceLoader.exists(path) else "res://assets/ui/strip-town.webp")
	_place()


func _place() -> void:
	var tex := _pic.texture
	_pic.size = Vector2(size.y * tex.get_width() / tex.get_height(), size.y)
	var room := maxf(0.0, _pic.size.x - size.x)
	_pic.position.x = -room * pingpong(_t / GLIDE_SECONDS, 1.0)


func _process(delta: float) -> void:
	if _pic.texture == null or not is_visible_in_tree():
		return
	if not Settings.less_motion:
		_t += minf(delta, 0.1)
	_place()
