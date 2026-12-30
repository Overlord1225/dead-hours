extends StaticBody3D
## Wall segment: a solid box. Body origin is the box center. Material is shared by all walls.

const CUT_H := 0.5  # m left standing of a cut wall

static var _mat: StandardMaterial3D

var size := Vector3(1.0, 2.4, 0.3)
var cut := false
var _mesh: MeshInstance3D


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(0.62, 0.57, 0.5)
	return _mat


## Knee high while it would be in the way of the view. Collision never changes.
func set_cut(on: bool) -> void:
	cut = on
	if _mesh != null:
		_mesh.scale.y = CUT_H / size.y if on else 1.0
		_mesh.position.y = (CUT_H - size.y) * 0.5 if on else 0.0


func _ready() -> void:
	add_to_group("barriers")  # no reaching or hitting through
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	add_child(col)

	_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	_mesh.mesh = box
	add_child(_mesh)
	_mesh.material_override = material()
	set_cut(cut)
