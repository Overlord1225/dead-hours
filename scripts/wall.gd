extends StaticBody3D
## Wall segment: a solid box. Body origin is the box center. All walls share one material, which paints the windows,
## and walls of one size, colour and window states share a mesh. A window is no hole in the box: windows.gd says what
## each one is like.

const Grit := preload("res://scripts/grit.gd")
const Windows := preload("res://scripts/windows.gd")
const CUT_H := 0.5  # m left standing of a cut wall

const CODE := """
shader_type spatial;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;

varying float height;  // above the floor the wall stands on
varying vec3 paint;
varying vec2 world_at;
varying vec2 face_at;  // along the wall, and up
varying float weather;  // 1 on the faces that look out of the building
varying flat float pane_style;  // whole windows: 0 plain glass, 1 jalousie, 2 capiz shell
varying flat vec2 origin_at;
varying flat int states;  // 2 bits a window (windows.gd), the first window lowest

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
	weather = mod(UV2.y, 2.0);
	pane_style = floor(UV2.y * 0.5);
	states = int(UV.y + 0.5);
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
		int here = (states >> (2 * int(floor(UV.x / slot)))) & 3;
		if (here == 3 && d < 0.84 && height > 0.62 && height < 2.22) {  // torn out: a ragged hole, wider than the frame was
			float x = mod(UV.x, slot) - slot * 0.5;
			float ragged = (texture(grain, vec2(x, height) * 0.9 + origin_at).r - 0.5) * 0.34;
			float inside_by = min(0.66 - d, min(height - 0.78, 2.06 - height)) + ragged;
			if (inside_by > 0.0) {
				color = inside_by < 0.07 ? vec3(0.16, 0.09, 0.04) * (0.6 + fine) : vec3(0.004);
			}
		} else if (d < 0.66 && height > 0.82 && height < 2.02) {
			bool glass = d < 0.56 && height > 0.92 && height < 1.92 && d > 0.035;
			color = glass ? vec3(0.025, 0.045, 0.055) + vec3(0.02, 0.035, 0.04) * step(1.45, height + d * 0.5) : vec3(0.3, 0.28, 0.24);
			// What this window is like now: 0 whole, 1 boarded, 2 broken, 3 torn out.
			int state = (states >> (2 * int(floor(UV.x / slot)))) & 3;
			float x = mod(UV.x, slot) - slot * 0.5;
			bool pane = d < 0.56 && height > 0.92 && height < 1.92;
			if (glass && state == 0) {  // glass, paler towards the top
				color = vec3(0.09, 0.16, 0.19) + vec3(0.05, 0.07, 0.08) * step(1.45, height + d * 0.5);
				if (pane_style > 1.5) {  // capiz: small pale panes in a wooden lattice
					vec2 cell = fract(vec2(x, height - 0.92) / 0.14);
					color = min(cell.x, cell.y) < 0.14 ? vec3(0.09, 0.045, 0.022)
						: vec3(0.45, 0.47, 0.37) * (0.8 + 0.3 * rnd(floor(vec2(x, height - 0.92) / 0.14)));
				} else if (pane_style > 0.5) {  // jalousie: glass louvres, one over the other
					float slat = fract((height - 0.92) / 0.125);
					color = slat < 0.14 ? vec3(0.03, 0.05, 0.06) : mix(vec3(0.16, 0.27, 0.3), vec3(0.38, 0.52, 0.55), slat);
				}
			}
			if (pane && state != 0) {  // no glass: a black hole, with shards left in the frame
				float tooth = abs(fract(x * 4.3 + height) - 0.5);
				float shard = min(min(height - 0.92, 1.92 - height), 0.56 - d);
				color = shard < 0.02 + 0.22 * tooth * rnd(origin_at + vec2(floor(x * 4.3 + height), 2.0))
					? vec3(0.09, 0.16, 0.19) : vec3(0.004);
			}
			if (state == 1) {  // boarded: three crooked planks, a little wider than the frame
				float fate = rnd(origin_at + vec2(floor(UV.x / slot) * 7.0, 1.0));
				float tilt = x * (fate - 0.5) * 0.28;
				float board = fract((height - 0.82 + tilt) / 0.4);
				if (board < 0.7) {
					color = vec3(0.23, 0.13, 0.055) * (0.75 + 0.5 * rnd(vec2(floor((height - 0.82 + tilt) / 0.4), fate)));
					if (abs(d - 0.54) < 0.03 && abs(board - 0.35) < 0.08) {
						color = vec3(0.02);  // nails
					}
				}
			}
			// as worn as the wall: grain, old stains, streaks and the dust of the sill
			color *= 0.75 + 0.5 * fine;
			color = mix(color, color * vec3(0.5, 0.39, 0.24), smoothstep(0.5, 0.72, mid.b * 0.6 + big.r * 0.4) * 0.8);
			color *= 1.0 - 0.25 * step(0.75, rnd(vec2(floor(run * 11.0), 5.0)));
			color = mix(color, vec3(0.09, 0.068, 0.042),
					(1.0 - smoothstep(0.92, 1.22, height + (mid.g - 0.5) * 0.4)) * 0.5 * step(0.02, color.g));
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
static var _meshes := {}  # [size, colour, windows, outward, window states] -> ArrayMesh

var size := Vector3(1.0, 2.4, 0.3)
var color := PLAIN
var windows := false
var outward := Vector2.ZERO  # x, z out of the building for a wall on its outside, zero for a wall inside
var cut := false
var states := 0  # of its windows, 2 bits each (set_states)
var inside := PLAIN  # the paint of its faces indoors
var style := 0  # of its whole windows: 0 plain, 1 jalousie, 2 capiz
var _mesh: MeshInstance3D
var _debris := {}  # window number -> Node3D of what is left of a torn out one
const DEBRIS_WOOD := Color(0.36, 0.24, 0.13)
static var _stick: BoxMesh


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
static func _box(size: Vector3, color: Color, windows: bool, outward: Vector2, states: int = 0,
		inside: Color = PLAIN, style: int = 0) -> ArrayMesh:
	var key := [size, color, windows, outward, states, inside, style]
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
		colors.append(color if outside else inside)
		uv.append(Vector2((verts[i].x if along_x else verts[i].z) + length * 0.5, states))
		uv2.append(Vector2(length if windows and long_face else 0.0, (1.0 if outside else 0.0) + 2.0 * style))
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TANGENT] = null
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes[key] = mesh
	return mesh


## Paints its windows again. `looks` has windows.gd's state of each, in the order of Windows.spots().
func set_states(looks: Array) -> void:
	var packed := 0
	for k in looks.size():
		packed |= int(looks[k]) << (2 * k)
	states = packed
	if _mesh != null:
		_mesh.mesh = _box(size, color, windows, outward, states, inside, style)
		_add_debris()


## Broken bits of frame in and under each torn out window.
func _add_debris() -> void:
	for k in Windows.count(maxf(size.x, size.z)):
		if (states >> (2 * k)) & 3 != Windows.DESTROYED or _debris.has(k):
			continue
		if _stick == null:
			_stick = BoxMesh.new()
			_stick.size = Vector3.ONE
			var mat := StandardMaterial3D.new()
			mat.albedo_color = DEBRIS_WOOD
			_stick.material = mat
		var length := maxf(size.x, size.z)
		var along_x := size.x >= size.z
		var u := length / Windows.count(length) * (k + 0.5) - length * 0.5
		var node := Node3D.new()
		node.position = Vector3(u if along_x else 0.0, -size.y * 0.5, 0.0 if along_x else u)
		node.rotation.y = 0.0 if along_x else -PI * 0.5  # its x runs along the wall
		add_child(node)
		_debris[k] = node
		var stubs := Node3D.new()
		stubs.name = "Stubs"
		stubs.visible = not cut
		node.add_child(stubs)
		var floor_bits := Node3D.new()
		floor_bits.name = "Floor"
		node.add_child(floor_bits)
		var deep := minf(size.x, size.z) * 0.5 + 0.04
		for face in [-1.0, 1.0]:
			# [x, y, length, tilt]: pieces of the frame hanging at its corners
			for b in [[-0.52, 1.85, 0.46, 1.1], [0.55, 1.1, 0.55, 1.75], [-0.4, 0.93, 0.34, -0.25], [0.35, 1.93, 0.3, -0.6]]:
				_bit(stubs, Vector3(b[0], b[1], face * deep), Vector3(b[2], 0.08, 0.07), Vector3(0, 0, b[3]))
			for i in 4:
				_bit(floor_bits, Vector3(-0.55 + i * 0.36, 0.06, face * (deep + 0.14 + 0.12 * ((i * 3) % 4))),
					Vector3(0.52 - 0.07 * i, 0.05, 0.09), Vector3(0, 0.9 * i * face + 0.4, 0))


func _bit(parent: Node3D, at: Vector3, box: Vector3, turn: Vector3) -> void:
	var m := MeshInstance3D.new()
	m.mesh = _stick
	m.transform = Transform3D(Basis.from_euler(turn) * Basis.from_scale(box), at)
	parent.add_child(m)


## The frame at `at` bursts: if it is one of this wall's, its pieces drop from the sill to the floor.
func burst(at: Vector3) -> void:
	for k in _debris:
		var node: Node3D = _debris[k]
		if node.global_position.distance_to(at) < 0.2:
			var floor_bits: Node3D = node.get_node("Floor")
			floor_bits.position.y = Windows.SILL
			create_tween().tween_property(floor_bits, "position:y", 0.0, 0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)


## Knee high while it would be in the way of the view. Collision never changes.
func set_cut(on: bool) -> void:
	cut = on
	if _mesh != null:
		_mesh.scale.y = CUT_H / size.y if on else 1.0
		_mesh.position.y = (CUT_H - size.y) * 0.5 if on else 0.0
	for node in _debris.values():
		node.get_node("Stubs").visible = not on


func _ready() -> void:
	add_to_group("barriers")  # no reaching or hitting through
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	add_child(col)
	if windows:
		add_to_group("windowed_walls")
		add_to_group("windowed")  # senses.gd asks it whether a ray goes through glass

	_mesh = MeshInstance3D.new()
	_mesh.mesh = _box(size, color, windows, outward, states, inside, style)
	add_child(_mesh)
	_mesh.material_override = material()
	_add_debris()
	set_cut(cut)


## Whether `point` on this wall is in the opening of a window that lets through sight, or with `noise` sound.
func lets_through(point: Vector3, noise: bool) -> bool:
	if not windows:
		return false
	var floor_y := position.y - size.y * 0.5
	var up := point.y - floor_y
	if up < Windows.SILL or up > Windows.HEAD:
		return false
	var along := 0 if size.x >= size.z else 1
	var at := Vector2(point.x, point.z)
	var spots := Windows.spots(global_position, size)
	for k in spots.size():
		if absf(at[along] - spots[k][along]) > Windows.HALF_GLASS:
			continue
		var state := (states >> (2 * k)) & 3
		return state >= Windows.BROKEN or not noise and state == Windows.WHOLE
	return false
