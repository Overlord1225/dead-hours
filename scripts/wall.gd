extends StaticBody3D
## Wall segment: a solid box. Body origin is the box center. Material is shared by all walls.

static var _mat: StandardMaterial3D

var size := Vector3(1.0, 2.4, 0.3)


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(0.62, 0.57, 0.5)
	return _mat


func _ready() -> void:
	add_to_group("barriers")  # no reaching or hitting through
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	add_child(col)

	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material()
	add_child(mesh)
