extends StaticBody3D
## Wall segment: a solid box. Body origin is the box center. Material is shared by all walls.

const FADE_ALPHA := 0.25

static var _mat: StandardMaterial3D
static var _faded_mat: StandardMaterial3D

var size := Vector3(1.0, 2.4, 0.3)
var faded := false
var _mesh: MeshInstance3D


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(0.62, 0.57, 0.5)
	return _mat


## Shared by every faded wall. A material, not GeometryInstance3D.transparency, which the phone renderer ignores.
static func faded_material() -> StandardMaterial3D:
	if _faded_mat == null:
		_faded_mat = material().duplicate()
		_faded_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_faded_mat.albedo_color.a = FADE_ALPHA
	return _faded_mat


## See-through while it stands between the camera and the local player. Collision never changes.
func set_faded(on: bool) -> void:
	faded = on
	if _mesh != null:
		_mesh.material_override = faded_material() if on else material()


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
	set_faded(faded)
