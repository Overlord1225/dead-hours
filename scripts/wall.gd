extends StaticBody3D
## Wall segment: a solid box. Body origin is the box center. All walls share one material, which paints the windows
## (looks only), and walls of one size and colour share a mesh.

const CUT_H := 0.5  # m left standing of a cut wall

const CODE := """
shader_type spatial;

varying float height;  // above the floor the wall stands on
varying vec3 paint;

void vertex() {
	height = mod((MODEL_MATRIX * vec4(VERTEX, 1.0)).y, 2.8);
	paint = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	vec3 color = paint;
	if (height < 0.3) {
		color *= 0.6;  // plinth
	}
	// UV.x: metres from one end of a long face; UV2.x: its length, 0 on faces without windows
	if (UV2.x >= 2.0) {
		float slot = UV2.x / max(1.0, floor(UV2.x / 2.6));
		float d = abs(mod(UV.x, slot) - slot * 0.5);
		if (d < 0.66 && height > 0.82 && height < 2.02) {
			bool glass = d < 0.56 && height > 0.92 && height < 1.92 && d > 0.035;
			color = glass ? vec3(0.03, 0.08, 0.13) + vec3(0.04, 0.09, 0.13) * step(1.45, height + d * 0.5) : vec3(0.75);
		}
	}
	ALBEDO = color;
	ROUGHNESS = 0.95;
}
"""
const PLAIN := Color(0.66, 0.61, 0.54)

static var _mat: ShaderMaterial
static var _unit: Array  # the mesh arrays of a 1 m cube
static var _meshes := {}  # [size, colour, windows] -> ArrayMesh

var size := Vector3(1.0, 2.4, 0.3)
var color := PLAIN
var windows := false
var cut := false
var _mesh: MeshInstance3D


static func material() -> ShaderMaterial:
	if _mat == null:
		var shader := Shader.new()
		shader.code = CODE
		_mat = ShaderMaterial.new()
		_mat.shader = shader
	return _mat


## A box of `size` with the colour in its vertices and, on its two long faces, where along them a vertex is.
static func _box(size: Vector3, color: Color, windows: bool) -> ArrayMesh:
	var key := [size, color, windows]
	if _meshes.has(key):
		return _meshes[key]
	if _unit.is_empty():
		_unit = BoxMesh.new().get_mesh_arrays()
	var arrays := _unit.duplicate()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var along_x := size.x >= size.z
	var length := maxf(size.x, size.z)
	for i in verts.size():
		verts[i] *= size
		var long_face := absf(normals[i].z if along_x else normals[i].x) > 0.5
		colors.append(color)
		uv.append(Vector2((verts[i].x if along_x else verts[i].z) + length * 0.5, 0.0))
		uv2.append(Vector2(length if windows and long_face else 0.0, 0.0))
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TANGENT] = null
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes[key] = mesh
	return mesh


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
	_mesh.mesh = _box(size, color, windows)
	add_child(_mesh)
	_mesh.material_override = material()
	set_cut(cut)
