extends StaticBody3D
## Wall segment: a solid box. Body origin is the box center. All walls share one material, which paints the windows
## (looks only), and walls of one size and colour share a mesh.

const Grit := preload("res://scripts/grit.gd")
const CUT_H := 0.5  # m left standing of a cut wall

const CODE := """
shader_type spatial;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;

varying float height;  // above the floor the wall stands on
varying vec3 paint;
varying vec2 world_at;
varying vec2 face_at;  // along the wall, and up
varying float weather;  // 1 on the faces that look out of the building
varying flat vec2 origin_at;

float rnd(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	// The hair added keeps the foot of a wall at 0: rounded just below it, mod would call it 2.8 and the dirt would flicker.
	height = mod((MODEL_MATRIX * vec4(VERTEX, 1.0)).y + 0.01, 2.8) - 0.01;
	paint = pow(COLOR.rgb, vec3(2.2));
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	origin_at = MODEL_MATRIX[3].xz * 0.137;
	face_at = vec2(world_at.x + world_at.y, (MODEL_MATRIX * vec4(VERTEX, 1.0)).y);
	weather = UV2.y;
}

void fragment() {
	vec3 color = paint;
	// Worn all over: dull, mottled, stained and cracked paint.
	vec3 big = texture(grain, face_at * 0.13).rgb;
	vec3 mid = texture(grain, face_at * 0.47 + 0.31).rgb;
	float fine = texture(grain, face_at * 2.1).g;
	color = mix(color, vec3(dot(color, vec3(0.3, 0.59, 0.11))), 0.2) * vec3(0.93, 0.89, 0.82);
	color *= 0.78 + 0.44 * fine;
	color = mix(color, color * vec3(0.5, 0.39, 0.24), smoothstep(0.54, 0.74, big.b * 0.6 + mid.r * 0.4) * 0.8);
	float crack = 1.0 - smoothstep(0.004, 0.014, abs(texture(grain, face_at * 0.27 + 0.7).r - 0.5));
	color *= 1.0 - 0.55 * crack * smoothstep(0.52, 0.66, big.r);
	// outside, splashes from the ground and streaks from above
	float run = world_at.x + world_at.y;
	float streak = rnd(vec2(floor(run * 4.0), 3.0));
	color *= 1.0 - 0.12 * weather * step(0.8, streak) * smoothstep(2.4 - streak * 1.8, 2.4, height);
	color = mix(color, vec3(0.07, 0.055, 0.035), (1.0 - smoothstep(0.1, 0.45 + 0.15 * sin(run * 2.3) * sin(run * 0.9), height)) * 0.4 * weather);
	// UV.x: metres from one end of a long face; UV2.x: its length, 0 on faces without windows
	if (UV2.x >= 2.0) {
		float slot = UV2.x / max(1.0, floor(UV2.x / 2.6));
		float d = abs(mod(UV.x, slot) - slot * 0.5);
		if (d < 0.66 && height > 0.82 && height < 2.02) {
			bool glass = d < 0.56 && height > 0.92 && height < 1.92 && d > 0.035;
			color = glass ? vec3(0.025, 0.045, 0.055) + vec3(0.02, 0.035, 0.04) * step(1.45, height + d * 0.5) : vec3(0.3, 0.28, 0.24);
			// Every window has its own fate, the same for everyone: the wall's place and the window's number.
			float fate = rnd(origin_at + vec2(floor(UV.x / slot) * 7.0, 1.0));
			float x = mod(UV.x, slot) - slot * 0.5;
			if (fate < 0.35) {  // boarded: three crooked planks, a little wider than the frame
				float tilt = x * (fate - 0.17) * 0.8;
				float board = fract((height - 0.82 + tilt) / 0.4);
				if (board < 0.7) {
					color = vec3(0.23, 0.13, 0.055) * (0.75 + 0.5 * rnd(vec2(floor((height - 0.82 + tilt) / 0.4), fate)));
					if (abs(d - 0.54) < 0.03 && abs(board - 0.35) < 0.08) {
						color = vec3(0.02);  // nails
					}
				}
			} else if (fate < 0.7 && glass) {  // broken: a black hole with shards left in the frame
				float a = atan(height - 1.42, x);
				float edge = 0.28 + 0.2 * rnd(vec2(floor(a * 2.6), fate));
				if (length(vec2(x, height - 1.42)) < edge + 0.12 * abs(fract(a * 2.6) - 0.5)) {
					color = vec3(0.004);
				}
			}
		}
	}
	// inside faces: skirting, dirt creeping up from the floor, and now and then old blood
	float inside = 1.0 - weather;
	color *= 1.0 - 0.4 * inside * step(height, 0.1);
	color *= 1.0 - inside * 0.45 * (1.0 - smoothstep(0.05, 0.75, height + (mid.g - 0.5) * 0.5));
	float blood = texture(grain, face_at * 0.23 + 0.53).b + (mid.g - 0.5) * 0.25;
	color = mix(color, vec3(0.075, 0.007, 0.004), inside * smoothstep(0.8, 0.83, blood) * 0.85);
	ALBEDO = color;
	ROUGHNESS = 0.95;
}
"""
const PLAIN := Color(0.66, 0.61, 0.54)

static var _mat: ShaderMaterial
static var _unit: Array  # the mesh arrays of a 1 m cube
static var _meshes := {}  # [size, colour, windows, outward] -> ArrayMesh

var size := Vector3(1.0, 2.4, 0.3)
var color := PLAIN
var windows := false
var outward := Vector2.ZERO  # x, z out of the building for a wall on its outside, zero for a wall inside
var cut := false
var _mesh: MeshInstance3D


static func material() -> ShaderMaterial:
	if _mat == null:
		var shader := Shader.new()
		shader.code = CODE
		_mat = ShaderMaterial.new()
		_mat.shader = shader
		_mat.set_shader_parameter("grain", Grit.noise())
	return _mat


## A box of `size` with the colour in its vertices and, on its two long faces, where along them a vertex is.
## `color` goes on the faces that show outside (`outward` and the two ends, which close the corners); the faces
## indoors are plain. A wall inside is drawn a hair short of its box, so it never flickers through another wall.
static func _box(size: Vector3, color: Color, windows: bool, outward: Vector2) -> ArrayMesh:
	var key := [size, color, windows, outward]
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
	var inner := outward == Vector2.ZERO
	var out := Vector3(outward.x, 0.0, outward.y)
	for i in verts.size():
		verts[i] *= size
		if inner:
			verts[i] *= Vector3(1.0 - 0.012 / size.x if along_x else 1.0, 1.0, 1.0 if along_x else 1.0 - 0.012 / size.z)
			verts[i].y = minf(verts[i].y, size.y * 0.5 - 0.006)
		var end_face := absf(normals[i].x if along_x else normals[i].z) > 0.5
		var outside := not inner and (normals[i].dot(out) > 0.5 or end_face)
		var long_face := absf(normals[i].z if along_x else normals[i].x) > 0.5
		colors.append(color if outside else PLAIN)
		uv.append(Vector2((verts[i].x if along_x else verts[i].z) + length * 0.5, 0.0))
		uv2.append(Vector2(length if windows and long_face else 0.0, 1.0 if outside else 0.0))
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
	_mesh.mesh = _box(size, color, windows, outward)
	add_child(_mesh)
	_mesh.material_override = material()
	set_cut(cut)
