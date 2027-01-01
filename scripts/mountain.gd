extends RefCounted
## What a mountain map draws and stands on the flat ground: terrace walls with their steps, bridges, and the shading,
## ferns and rocks that make the forest read as a slope. See the chunk keys in map_data.gd.

const Exterior := preload("res://scripts/exterior.gd")
const MAP := preload("res://scripts/map_data.gd")
const WALL_H := 1.0  # a stone face, and what it blocks
const WALL_T := 0.35
const STONE := Color(0.46, 0.43, 0.37)
const LIP := Color(0.27, 0.28, 0.13)  # the grassy top of a wall
const WOOD := Color(0.4, 0.29, 0.18)
const OLD_WOOD := Color(0.31, 0.26, 0.2)
const CONCRETE := Color(0.5, 0.49, 0.45)
const STEEL := Color(0.38, 0.27, 0.2)
const POST_OFF := 0.85  # the middle of a footbridge post from the middle line: 1.5 m stays free between the two
const POST := 0.2
const SHADE_STUB := 3.0  # a height line piece shorter than this at the end of a line is not shaded
const SHADE_END := 3.0  # over this the shading of a line that ends dies away

# One mesh for all the walls of a chunk. UV is the unit vector from the wall to its low side. Seen from the low side
# the wall shows its stone face; from the high side it is only a low mud edge with a shadow beyond it, so that the eye
# can tell which side is higher from any camera turn. `camera_toward` is the ground direction towards the camera. A wall
# seen nearly end on is part way between the two, so that nothing pops as the view turns.
const CODE := """
shader_type spatial;
render_mode cull_disabled;

global uniform vec2 camera_toward;

varying float face;
varying vec3 at;
varying vec2 low;

void vertex() {
	low = UV;
	face = smoothstep(-0.25, 0.25, dot(UV, normalize(camera_toward)));
	VERTEX.y *= mix(0.22, 1.0, face);
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float rnd(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 color = COLOR.rgb;
	if (UV2.y > 0.5) {  // the face: rows of stones, mortar between them, moss and damp at the foot
		float along = dot(at.xz, vec2(-low.y, low.x));
		float row = floor(at.y / 0.25);
		float u = along / 0.42 + rnd(vec2(row, 3.0));
		vec2 stone = vec2(floor(u), row);
		color *= 0.72 + 0.55 * rnd(stone);
		float gap = max(step(0.9, fract(u)), step(0.84, fract(at.y / 0.25)));
		color *= 1.0 - 0.45 * gap * face;
		color = mix(color, vec3(0.2, 0.25, 0.1), smoothstep(0.65, 1.0, rnd(stone + 7.0)) * 0.55 + (1.0 - smoothstep(0.0, 0.3, at.y)) * 0.4);
		color = mix(vec3(0.27, 0.2, 0.12), color, face);  // from behind: a mud edge
	}
	ALBEDO = pow(color, vec3(2.2));
	ROUGHNESS = 0.95;
}
"""

# The shadow beyond the mud edge, only where no stone face shows: dark at the wall, gone 0.9 m out. COLOR.a is 1 at
# the wall and 0 at the far edge; UV as above.
const SHADOW_CODE := """
shader_type spatial;
render_mode cull_disabled, unshaded, depth_draw_never;

global uniform vec2 camera_toward;

varying float face;

void vertex() {
	face = smoothstep(-0.25, 0.25, dot(UV, normalize(camera_toward)));
}

void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ALPHA = 0.65 * COLOR.a * (1.0 - face);
}
"""

static var _mat: ShaderMaterial
static var _wall_shadow: ShaderMaterial
static var _shade: StandardMaterial3D


## Also makes the global `camera_toward`, which world.gd sets every frame.
static func wall_material() -> ShaderMaterial:
	if _mat == null:
		RenderingServer.global_shader_parameter_add(&"camera_toward", RenderingServer.GLOBAL_VAR_TYPE_VEC2, Vector2(1, 1))
		var shader := Shader.new()
		shader.code = CODE
		_mat = ShaderMaterial.new()
		_mat.shader = shader
	return _mat


static func _wall_shadow_material() -> ShaderMaterial:
	if _wall_shadow == null:
		var shader := Shader.new()
		shader.code = SHADOW_CODE
		_wall_shadow = ShaderMaterial.new()
		_wall_shadow.shader = shader
	return _wall_shadow


static func _shade_material() -> StandardMaterial3D:
	if _shade == null:
		_shade = StandardMaterial3D.new()
		_shade.vertex_color_use_as_albedo = true
		_shade.vertex_color_is_srgb = true
		_shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shade.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _shade


## Terrace walls, steps, bridges and forest shading of one chunk plan, as children of `chunk`. Rocks and ferns go into
## `things` (the chunk's outdoor shape). Fills `solid` with the cells the walls block.
static func build(chunk: Node3D, plan: Dictionary, area: Rect2, solid: Array, things: Exterior.Shape) -> void:
	_terraces(chunk, plan, solid)
	for s in plan["steps"]:
		_steps(things, s[0], s[1])
	for bridge in plan["bridges"]:
		_bridge(chunk, things, bridge)
	_contours(chunk, plan["contours"], plan["contours_near"])
	if plan["forest"] > 0:
		_floor_plants(things, plan, area)


static func _terraces(chunk: Node3D, plan: Dictionary, solid: Array) -> void:
	var walls: Array = plan["terraces"]
	if walls.is_empty():
		return
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var shadow_verts := PackedVector3Array()
	var shadow_colors := PackedColorArray()
	var shadow_uv := PackedVector2Array()
	var body := StaticBody3D.new()
	body.name = "TerraceBody"
	body.add_to_group("see_through")  # low enough to look and shoot over
	for w in walls:
		var a: Vector2 = w[0]
		var b: Vector2 = w[1]
		var d := (b - a).normalized()
		var low := Vector2(-d.y, d.x)  # the right hand side, going from a to b
		var h := low * WALL_T * 0.5
		var quad := func(p: Array, color: Color, normal: Vector3, flags: Vector2) -> void:
			for i in [0, 1, 2, 0, 2, 3]:
				verts.append(p[i])
				normals.append(normal)
				colors.append(color)
				uv.append(low)
				uv2.append(flags)
		var at := func(p: Vector2, y: float) -> Vector3:
			return Vector3(p.x, y, p.y)
		var n := Vector3(low.x, 0.0, low.y)
		var ext := d * 0.06  # a little over the ends, so that pieces of a curve join
		var a0 := a - ext
		var b0 := b + ext
		quad.call([at.call(a0 + h, 0.0), at.call(b0 + h, 0.0), at.call(b0 + h, WALL_H), at.call(a0 + h, WALL_H)],
			STONE, n, Vector2(0, 1))
		quad.call([at.call(a0 - h, WALL_H), at.call(b0 - h, WALL_H), at.call(b0 + h, WALL_H), at.call(a0 + h, WALL_H)],
			LIP, Vector3.UP, Vector2.ZERO)
		for end in [[a0, -d], [b0, d]]:
			quad.call([at.call(end[0] + h, 0.0), at.call(end[0] - h, 0.0), at.call(end[0] - h, WALL_H), at.call(end[0] + h, WALL_H)],
				STONE.darkened(0.15), Vector3(end[1].x, 0.0, end[1].y), Vector2(0, 1))
		var shadow := [at.call(a0 + h, 0.06), at.call(b0 + h, 0.06), at.call(b0 + low * 0.9, 0.06), at.call(a0 + low * 0.9, 0.06)]
		for i in [0, 1, 2, 0, 2, 3]:
			shadow_verts.append(shadow[i])
			shadow_colors.append(Color(0.08, 0.07, 0.04, 1.0 if i < 2 else 0.0))
			shadow_uv.append(low)
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(a.distance_to(b), WALL_H, WALL_T)
		col.shape = shape
		col.position = at.call((a + b) * 0.5, WALL_H * 0.5)
		col.rotation.y = -d.angle()
		body.add_child(col)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, wall_material())
	arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = shadow_verts
	arrays[Mesh.ARRAY_COLOR] = shadow_colors
	arrays[Mesh.ARRAY_TEX_UV] = shadow_uv
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(1, _wall_shadow_material())
	var m := MeshInstance3D.new()
	m.name = "Terraces"
	m.mesh = mesh
	chunk.add_child(m)
	chunk.add_child(body)
	solid.append_array(MAP.terrace_cells(walls, plan["steps"]))


## Three flat stones in the gap of a wall, each a little higher towards the high side. Only drawn.
static func _steps(s: Exterior.Shape, at: Vector2, up: Vector2) -> void:
	var yaw := -up.orthogonal().angle()
	for i in 3:
		Exterior._turned(s, at + up * (i - 1) * 0.4, yaw, Vector2.ZERO, Vector2(1.45, 0.4), 0.0, 0.08 + i * 0.1,
			STONE.lightened(0.04 * i))


static func _bridge(chunk: Node3D, s: Exterior.Shape, bridge: Dictionary) -> void:
	var a: Vector2 = bridge["a"]
	var b: Vector2 = bridge["b"]
	var w: float = bridge["w"]
	var kind: String = bridge["kind"]
	var length := a.distance_to(b)
	var d := (b - a) / length
	var side := d.orthogonal()
	var yaw := -d.angle()
	var mid := (a + b) * 0.5
	# A box along the bridge: `u` metres from its middle, `v` across.
	var box := func(u: float, v: float, du: float, dv: float, y0: float, y1: float, color: Color) -> void:
		Exterior._turned(s, mid + d * u + side * v, yaw, Vector2.ZERO, Vector2(du, dv), y0, y1, color)
	for v: float in [-1.0, 1.0]:  # shadow on the water, so that the deck reads as higher
		box.call(0.0, v * (w * 0.5 + 0.35), length - 1.6, 0.7, 0.003, 0.008, Color(0.07, 0.11, 0.11))
	match kind:
		"concrete":
			box.call(0.0, 0.0, length, w, 0.01, 0.04, CONCRETE)
			for v: float in [-1.0, 1.0]:
				box.call(0.0, v * (w * 0.5 - 0.15), length, 0.3, 0.04, 0.55, CONCRETE.darkened(0.12))
				for i in int(length / 2.0):
					box.call(-length * 0.5 + 1.0 + i * 2.0, v * (w * 0.5 - 0.15), 0.35, 0.34, 0.55, 0.65, CONCRETE.lightened(0.06))
		"steel", "hanging":
			var n := int(length / 0.4)
			var step := length / n
			for i in n:
				var shade := 0.06 * (i % 3) + (0.12 if i % 7 == 3 else 0.0)
				box.call(-length * 0.5 + (i + 0.5) * step, 0.0, step - 0.07, w if kind == "steel" else w - 0.5, 0.01, 0.05,
					WOOD.darkened(shade))
			if kind == "steel":
				for v: float in [-1.0, 1.0]:
					var off := v * (w * 0.5 - 0.08)
					box.call(0.0, off, length, 0.16, 0.0, 0.06, STEEL.darkened(0.25))
					box.call(0.0, off, length, 0.08, 0.9, 0.98, STEEL)
					for i in int(length / 1.8) + 1:
						box.call(-length * 0.5 + 0.2 + i * 1.8, off, 0.1, 0.1, 0.0, 0.9, STEEL.darkened(0.1))
			else:
				_cables(s, a, b)
		"log":
			for i in 5:
				var v := lerpf(-w * 0.5 + 0.3, w * 0.5 - 0.3, i / 4.0)
				box.call((i % 2) * 0.2 - 0.1, v, length - 0.2 - (i % 3) * 0.15, 0.44, 0.0, 0.1 + (i % 2) * 0.02,
					OLD_WOOD.lightened(0.07 * (i % 3)))
			for u: float in [-length * 0.25, length * 0.25]:
				box.call(u, 0.0, 0.18, w - 0.2, 0.1, 0.13, OLD_WOOD.darkened(0.3))
	if kind in ["hanging", "log"]:
		var body := StaticBody3D.new()
		body.name = "BridgePosts"
		body.add_to_group("see_through")
		var high := 1.9 if kind == "hanging" else 0.9
		for end: float in [-1.0, 1.0]:
			for v: float in [-1.0, 1.0]:
				var p := mid + d * end * length * 0.5 + side * v * POST_OFF
				Exterior._turned(s, p, yaw, Vector2.ZERO, Vector2(POST, POST), 0.0, high, OLD_WOOD.darkened(0.15))
				var col := CollisionShape3D.new()
				var shape := BoxShape3D.new()
				shape.size = Vector3(POST, 1.4, POST)
				col.shape = shape
				col.position = Vector3(p.x, 0.7, p.y)
				col.rotation.y = yaw
				body.add_child(col)
		chunk.add_child(body)


## Two sagging hand cables from post top to post top, with the ropes that hang the planks from them.
static func _cables(s: Exterior.Shape, a: Vector2, b: Vector2) -> void:
	var d := (b - a).normalized()
	var side := d.orthogonal()
	var parts := maxi(6, int(a.distance_to(b)))
	for v: float in [-1.0, 1.0]:
		var off: Vector2 = side * v * POST_OFF
		var last := Vector3.ZERO
		for i in parts + 1:
			var t := float(i) / parts
			var p := a.lerp(b, t) + off
			var point := Vector3(p.x, 1.85 - 0.9 * sin(PI * t), p.y)
			if i > 0:
				_rope(s, last, point, 0.06, Color(0.16, 0.14, 0.12))
				_rope(s, point, Vector3(p.x - side.x * v * 0.2, 0.05, p.y - side.y * v * 0.2), 0.03, Color(0.3, 0.25, 0.18))
			last = point


static func _rope(s: Exterior.Shape, from: Vector3, to: Vector3, thick: float, color: Color) -> void:
	var way := (to - from).normalized()
	var x := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized() * thick * 0.5
	var y := way.cross(x)
	for pair in [[x, y], [y, -x], [-x, -y], [-y, x]]:
		s.quad(from + pair[0], to + pair[0], to + pair[1], from + pair[1], color, pair[0] + pair[1])


## Light above and shade below each height line, as on a slope. Both are soft: nothing on the line itself, the most a
## little way off it, and they die away where a line ends. `near` is what the chunks around have of the same lines.
static func _contours(chunk: Node3D, contours: Array, near: Array) -> void:
	if contours.is_empty():
		return
	var key := func(p: Vector2) -> Vector2i: return Vector2i((p * 10.0).round())
	var all: Array = contours + near
	var met := {}  # end of a line -> how many pieces have it
	for c in all:
		for p in [c[0], c[1]]:
			met[key.call(p)] = met.get(key.call(p), 0) + 1
	# A piece on its own, or a stub at the end of a line, reads as a dark patch: leave it out.
	var drop := func(c: Array) -> bool:
		var a_free: bool = met[key.call(c[0])] < 2
		var b_free: bool = met[key.call(c[1])] < 2
		return a_free and b_free or (a_free or b_free) and c[0].distance_to(c[1]) < SHADE_STUB
	var kept := all.filter(func(c): return not drop.call(c))
	var joined := {}  # end -> how many kept pieces have it
	var way := {}  # end -> the sum of their downhill directions, so that the bands of a bend meet
	for c in kept:
		var low: Vector2 = (c[1] - c[0]).normalized().orthogonal() * -1.0
		for p in [c[0], c[1]]:
			joined[key.call(p)] = joined.get(key.call(p), 0) + 1
			way[key.call(p)] = way.get(key.call(p), Vector2.ZERO) + low
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	for c in contours:
		if drop.call(c):
			continue
		var a: Vector2 = c[0]
		var b: Vector2 = c[1]
		var length := a.distance_to(b)
		var low_a: Vector2 = way[key.call(a)].normalized()
		var low_b: Vector2 = way[key.call(b)].normalized()
		var free_a: bool = joined[key.call(a)] < 2
		var free_b: bool = joined[key.call(b)] < 2
		# along the piece: [place 0 to 1, strength]
		var along: Array = [[0.0, 0.0 if free_a else 1.0]]
		var ramp := minf(SHADE_END / length, 0.5)
		if free_a:
			along.append([ramp, 1.0])
		if free_b and (not free_a or ramp < 0.5):
			along.append([1.0 - ramp, 1.0])
		along.append([1.0, 0.0 if free_b else 1.0])
		var deep := 0.22 if c[2] > 0 else 0.17
		# [metres downhill, alpha] across each band
		for band in [[Color(0.03, 0.04, 0.01), [[0.0, 0.0], [0.6, deep], [2.6, 0.0]]],
				[Color(0.5, 0.45, 0.22), [[-1.0, 0.0], [-0.4, 0.1], [0.0, 0.0]]]]:
			var across: Array = band[1]
			for k in along.size() - 1:
				for n in across.size() - 1:
					var quad: Array = []
					for corner in [[along[k], across[n]], [along[k + 1], across[n]], [along[k + 1], across[n + 1]],
							[along[k], across[n + 1]]]:
						var u: float = corner[0][0]
						var p: Vector2 = a.lerp(b, u) + low_a.lerp(low_b, u) * corner[1][0]
						quad.append([Vector3(p.x, 0.012, p.y), Color(band[0], corner[1][1] * corner[0][1])])
					for i in [0, 1, 2, 0, 2, 3]:
						verts.append(quad[i][0])
						colors.append(quad[i][1])
	if verts.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var m := MeshInstance3D.new()
	m.name = "Slopes"
	m.mesh = mesh
	m.material_override = _shade_material()
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(m)


## At most 60 ferns and grass tufts on the forest floor, more of them and rocks under the steep height lines. Nothing
## grows on a way or in water, and none of it stops anybody.
static func _floor_plants(s: Exterior.Shape, plan: Dictionary, area: Rect2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("forest/%d,%d" % [area.position.x, area.position.y])
	var keep: Array = []
	for key in ["roads", "trails", "tracks", "water"]:
		for r in plan[key]:
			keep.append(Rect2(r).grow(0.3))
	for r in plan["paddy"]:
		keep.append(Rect2(r[0]))
	for b in plan["buildings"]:
		keep.append(Rect2(b["full"]).grow(0.5))
	var free := func(p: Vector2) -> bool:
		return area.has_point(p) and not keep.any(func(r): return r.has_point(p))
	var steep: Array = plan["contours"].filter(func(c): return c[2] > 0)
	var count := 60 if plan["forest"] == 2 else 30
	for i in count:
		var p := area.position + Vector2(rng.randf(), rng.randf()) * area.size
		if i < count / 2 and not steep.is_empty():
			var c: Array = steep[rng.randi() % steep.size()]
			var d: Vector2 = (c[1] - c[0]).normalized()
			p = c[0].lerp(c[1], rng.randf()) + Vector2(-d.y, d.x) * rng.randf_range(0.1, 1.3)
			if i % 3 == 0 and free.call(p):
				var size := rng.randf_range(0.25, 0.65)
				Exterior._blob(s, Vector3(p.x, size * 0.3, p.y), Vector3(size, size * 0.7, size * 0.8),
					STONE.darkened(rng.randf_range(0.15, 0.4)))
				continue
		if not free.call(p):
			continue
		if rng.randf() < 0.6:
			_fern(s, p, rng)
		else:
			Exterior._tuft(s, p, rng)


static func _fern(s: Exterior.Shape, p: Vector2, rng: RandomNumberGenerator) -> void:
	var size := rng.randf_range(0.35, 0.75)
	var color := Color(0.16, 0.28, 0.12).lerp(Color(0.34, 0.38, 0.14), rng.randf())
	var turn := rng.randf() * TAU
	var base := Vector3(p.x, 0.04, p.y)
	for i in 6:
		var v := Vector2.from_angle(turn + TAU * i / 6.0)
		var way := Vector3(v.x, 0.0, v.y) * size
		var side := Vector3(-v.y, 0.0, v.x) * size * 0.22
		var knee := base + way * 0.6 + Vector3(0, size * 0.55, 0)
		var tip := base + way + Vector3(0, size * 0.25, 0)
		s.tri(base, knee + side, tip, color, Vector3.UP)
		s.tri(base, tip, knee - side, color.darkened(0.15), Vector3.UP)
