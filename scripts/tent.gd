extends MeshInstance3D
## The canvas of one tent (high_value.gd draws it): see-through while the player is inside, so they can be seen.

var inside := Rect2()  # the ground it covers
var _seen_through := false
var _canvas: StandardMaterial3D


func _ready() -> void:
	_canvas = StandardMaterial3D.new()
	_canvas.vertex_color_use_as_albedo = true
	_canvas.vertex_color_is_srgb = true
	_canvas.roughness = 0.95
	_canvas.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = _canvas


func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("local_player") as Node3D
	var now := player != null and player.position.y < 1.0 and inside.has_point(Vector2(player.position.x, player.position.z))
	if now != _seen_through:
		_seen_through = now
		_canvas.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if now else BaseMaterial3D.TRANSPARENCY_DISABLED
		_canvas.albedo_color.a = 0.22 if now else 1.0
