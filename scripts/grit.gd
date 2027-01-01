extends RefCounted
## The worn look of interiors and of people: one small noise picture, made in code, shared by the floors, walls and
## furniture, and the materials that sample it. It adds no meshes and no draw calls.

# Metres left clean past a floor side that is not a wall (a large building is cut at chunk borders).
const OPEN_SIDE := 4.0

# Red: broad mottling. Green: fine grain. Blue: blots, for stains and blood.
static var _noise: ImageTexture
static var _grime: ImageTexture
static var _floor_shader: Shader
static var _furniture: ShaderMaterial
static var _meshes := {}  # [size, open sides] -> ArrayMesh
static var _roof: ShaderMaterial
static var _street: ShaderMaterial
static var _car_shader: Shader

const FLOOR_CODE := """
shader_type spatial;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec3 base : source_color;
uniform vec2 tile;  // zero: plain concrete
uniform float stagger;
uniform float stains;

varying vec2 world_at;
varying vec2 size;

float rnd(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	size = UV2;
}

void fragment() {
	vec3 big = texture(grain, world_at * 0.11).rgb;
	vec3 mid = texture(grain, world_at * 0.43 + 0.31).rgb;
	float fine = texture(grain, world_at * 1.9).g;
	// faded and muddy
	vec3 color = mix(base, vec3(dot(base, vec3(0.3, 0.59, 0.11))), 0.25) * vec3(0.9, 0.86, 0.8);
	color *= 0.7 + 0.6 * fine;
	if (tile.x > 0.0) {
		vec2 at = world_at / tile;
		at.x += floor(at.y) * stagger;
		float one = rnd(floor(at));
		color *= 0.82 + 0.36 * one;  // no two tiles or planks alike
		if (one > 0.94) {
			color *= 0.65;  // one replaced or burnt
		}
		vec2 edge = min(fract(at), 1.0 - fract(at)) * tile;  // metres to the nearest joint
		color *= 0.55 + 0.45 * smoothstep(0.006, 0.03, min(edge.x, edge.y));
	}
	float stain = smoothstep(0.52, 0.72, big.b * 0.65 + mid.r * 0.35);
	color = mix(color, color * vec3(0.45, 0.35, 0.22), stain * (0.75 + 0.25 * stains));
	// scuffs along one way, and cracks
	float scratch = texture(grain, vec2(world_at.x * 2.7, world_at.y * 0.21)).g;
	color *= 1.0 - 0.3 * smoothstep(0.64, 0.74, scratch) * smoothstep(0.45, 0.6, mid.r);
	float crack = 1.0 - smoothstep(0.004, 0.014, abs(texture(grain, world_at * 0.23 + 0.7).r - 0.5));
	color *= 1.0 - 0.6 * crack * smoothstep(0.5, 0.65, big.r);
	// dirt gathered along the walls and in the corners
	vec2 near = min(UV, size - UV);
	float ragged = (mid.g - 0.5) * 0.5;
	float corner = smoothstep(0.0, 0.7, near.x + ragged) * smoothstep(0.0, 0.7, near.y + ragged);
	color *= mix(0.4, 1.0, corner);
	// debris: scraps of paper and broken bits, in some of the cells of a fine grid, more of them near the walls
	vec2 cell = floor(world_at / 0.28);
	float pick = rnd(cell + 7.3);
	if (pick > 0.965 - 0.08 * (1.0 - corner)) {
		float a = pick * 97.0;
		vec2 d = (fract(world_at / 0.28) - 0.5) * mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		if (abs(d.x) < 0.1 + 0.25 * rnd(cell) && abs(d.y) < 0.07 + 0.1 * rnd(cell.yx)) {
			color = mix(vec3(0.04, 0.03, 0.022), vec3(0.33, 0.29, 0.2), step(0.6, rnd(cell + 1.7))) * (0.6 + 0.8 * fine);
		}
	}
	// old blood, in a few places
	float blood = texture(grain, world_at * 0.19 + 0.53).b + (mid.g - 0.5) * 0.22;
	float drops = step(0.84, texture(grain, world_at * 0.9 + 0.11).b) * step(0.66, big.g);
	color = mix(color, vec3(0.085, 0.008, 0.004) * (0.6 + 0.8 * fine), max(smoothstep(0.81, 0.84, blood), drops) * 0.9);
	ALBEDO = color;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
"""

# Vertex colours as on the shared material, worn, with dark edges. UV and UV2 are those of Exterior.Shape with edges:
# where on its face a point is, and the face's size, in metres.
const FURNITURE_CODE := """
shader_type spatial;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = vec2(at.x + at.z * 0.7, at.y + at.z * 0.7);
	float mid = texture(grain, p * 0.6).r;
	float fine = texture(grain, p * 2.6).g;
	float blot = texture(grain, p * 0.35 + 0.4).b;
	vec3 color = pow(COLOR.rgb, vec3(2.2));
	color = mix(color, vec3(dot(color, vec3(0.3, 0.59, 0.11))), 0.3) * vec3(0.86, 0.82, 0.76);
	color *= 0.68 + 0.64 * fine;
	color = mix(color, color * vec3(0.45, 0.34, 0.22), smoothstep(0.55, 0.72, blot * 0.6 + mid * 0.4) * 0.8);
	float scratch = texture(grain, vec2(p.x * 3.3, p.y * 0.25)).g;
	color = mix(color, color * 1.8 + 0.02, smoothstep(0.7, 0.76, scratch) * step(0.55, mid) * 0.6);  // scraped pale
	vec2 near = min(UV, UV2 - UV);
	color *= mix(0.35, 1.0, smoothstep(0.004, 0.045 + 0.03 * mid, min(near.x, near.y)));
	ALBEDO = color;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
"""


# Vertex colours of the roof mesh (Exterior.Shape), weathered: rust, moss, streaks down the slope and dark patches.
const ROOF_CODE := """
shader_type spatial;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;

varying vec3 at;
varying vec3 facing;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec2 p = at.xz + vec2(at.y * 0.37);
	vec3 big = texture(grain, p * 0.11).rgb;
	vec3 mid = texture(grain, p * 0.47 + 0.31).rgb;
	float fine = texture(grain, p * 2.3).g;
	vec3 color = pow(COLOR.rgb, vec3(2.2));
	color = mix(color, vec3(dot(color, vec3(0.3, 0.59, 0.11))), 0.3) * vec3(0.9, 0.85, 0.77);
	color *= 0.66 + 0.68 * fine;
	// rust and old stains
	float rust = smoothstep(0.53, 0.68, big.b * 0.6 + mid.r * 0.4);
	color = mix(color, vec3(0.13, 0.05, 0.018) * (0.5 + fine), rust * 0.75);
	// moss and soot
	color = mix(color, color * vec3(0.38, 0.4, 0.26), smoothstep(0.56, 0.72, big.r * 0.7 + mid.g * 0.3) * 0.85);
	// streaks, down the slope of a pitched roof
	vec2 down = length(facing.xz) > 0.1 ? normalize(facing.xz) : vec2(0.0, 1.0);
	float streak = texture(grain, vec2(dot(at.xz, vec2(down.y, -down.x)) * 1.9, dot(at.xz, down) * 0.14)).g;
	color *= 1.0 - 0.4 * smoothstep(0.6, 0.74, streak);
	float crack = 1.0 - smoothstep(0.004, 0.016, abs(texture(grain, p * 0.25 + 0.7).r - 0.5));
	color *= 1.0 - 0.5 * crack * smoothstep(0.5, 0.65, big.g);
	// patches and holes
	color *= 1.0 - 0.65 * smoothstep(0.8, 0.83, texture(grain, p * 0.21 + 0.53).b + (mid.g - 0.5) * 0.2);
	ALBEDO = color;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
"""

# A car in use: dusty and a little scratched, far from a wreck. The noise sits on each part, so it does not crawl
# over a car that drives.
const CAR_CODE := """
shader_type spatial;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform vec3 paint : source_color;
uniform float wear = 1.0;  // 0 brand new, 1 worn, 2 badly worn (vehicle_model.gd wear_of)

varying vec3 on_part;
varying vec3 facing;
varying float height;

void vertex() {
	on_part = VERTEX;
	facing = abs(NORMAL);
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	// laid flat on each face, so that nothing is drawn out into streaks
	vec2 p = facing.x > 0.5 ? on_part.zy : (facing.y > 0.5 ? on_part.xz + 0.37 : on_part.xy + 0.71);
	float mid = texture(grain, p * 0.55 + 0.2).r;
	float fine = texture(grain, p * 2.4).g;
	float blot = texture(grain, p * 0.4 + 0.45).b;
	float low = 1.0 - smoothstep(0.5, 1.4, mod(height, 2.8));
	float used = min(wear, 1.0);
	float bad = max(wear - 1.0, 0.0);
	float grey = dot(paint, vec3(0.3, 0.59, 0.11));
	// paint faded by the sun: greyer and duller the older, chalky in patches on the worst
	vec3 color = mix(paint, vec3(grey), 0.2 * used + 0.14 * bad) * (1.0 - 0.12 * used - 0.06 * bad);
	color = mix(color, vec3(grey * 0.8 + 0.1), smoothstep(0.52, 0.72, mid) * 0.22 * bad);
	color *= 1.0 + (fine - 0.5) * 0.09 * used;
	// dents: shaded on one side and catching the light on the other
	float hollow = texture(grain, p * 0.45 + 0.7).r;
	float slope = hollow - texture(grain, p * 0.45 + vec2(0.7, 0.74)).r;
	color *= 1.0 + clamp(slope * 5.0, -0.3, 0.3) * smoothstep(0.62, 0.72, hollow) * (0.1 * used + 0.4 * bad);
	// road dirt, more of it low down
	float dust = (1.0 - smoothstep(0.35, 1.15 + 0.35 * bad, mod(height, 2.8) + (mid - 0.5) * 0.7)) * 0.75
			+ smoothstep(0.62 - 0.08 * bad, 0.8, mid) * (0.08 + 0.1 * bad);
	color = mix(color, vec3(0.14, 0.105, 0.065) * (0.7 + 0.6 * fine), clamp(dust, 0.0, 0.9) * used);
	// chips and scratches
	float scratch = texture(grain, vec2(p.x * 2.6, p.y * 0.3)).g;
	color = mix(color, color * 1.6 + 0.04, smoothstep(0.7 - 0.06 * bad, 0.78, scratch) * step(0.5, mid) * 0.6 * used);
	// rust: spots on the worn, eaten-through patches with an orange edge on the worst
	float rusting = blot + (fine - 0.5) * 0.1 + low * 0.14 - 0.07;  // it starts low down
	float rust = smoothstep(0.82 - 0.08 * bad, 0.88 - 0.08 * bad, rusting);
	vec3 rusted = mix(vec3(0.23, 0.085, 0.022), vec3(0.075, 0.03, 0.012), smoothstep(0.75, 0.85, blot + 0.1 * bad));
	color = mix(color, rusted * (0.75 + 0.5 * fine), rust * 0.75 * used);
	ALBEDO = color;
	ROUGHNESS = mix(0.28, 0.72 + 0.18 * used, used);
	SPECULAR = mix(0.55, 0.3, used);
}
"""


## Things of the street (street.gd): worn as furniture is, with road dirt low down in place of dark edges, which their
## mesh has no sizes for.
static func street_material() -> ShaderMaterial:
	if _street == null:
		var shader := Shader.new()
		shader.code = FURNITURE_CODE.replace("vec2 near = min(UV, UV2 - UV);", "") \
				.replace("color *= mix(0.35, 1.0, smoothstep(0.004, 0.045 + 0.03 * mid, min(near.x, near.y)));",
				"color = mix(color, vec3(0.055, 0.04, 0.025), (1.0 - smoothstep(0.1, 0.55 + 0.4 * mid, at.y)) * 0.6);")
		_street = ShaderMaterial.new()
		_street.shader = shader
		_street.set_shader_parameter("grain", noise())
	return _street


static func roof_material() -> ShaderMaterial:
	if _roof == null:
		var shader := Shader.new()
		shader.code = ROOF_CODE
		_roof = ShaderMaterial.new()
		_roof.shader = shader
		_roof.set_shader_parameter("grain", noise())
	return _roof


static func car_material(paint: Color, wear: float = 1.0) -> ShaderMaterial:
	if _car_shader == null:
		_car_shader = Shader.new()
		_car_shader.code = CAR_CODE
	var mat := ShaderMaterial.new()
	mat.shader = _car_shader
	mat.set_shader_parameter("grain", noise())
	mat.set_shader_parameter("paint", paint)
	mat.set_shader_parameter("wear", wear)
	return mat


static func noise() -> ImageTexture:
	if _noise == null:
		var layers: Array[PackedByteArray] = []
		for i in 3:
			var n := FastNoiseLite.new()
			n.seed = 7 + i * 31
			n.frequency = [0.03, 0.09, 0.045][i]
			n.fractal_octaves = 3
			layers.append(n.get_seamless_image(128, 128).get_data())
		var data := PackedByteArray()
		data.resize(128 * 128 * 3)
		for i in 128 * 128:
			for k in 3:
				data[i * 3 + k] = layers[k][i]
		var img := Image.create_from_data(128, 128, false, Image.FORMAT_RGB8, data)
		img.generate_mipmaps()
		_noise = ImageTexture.create_from_image(img)
	return _noise


## Grey grain and dirt blots, laid over the colours of a body, its clothes and what it carries.
static func grime() -> ImageTexture:
	if _grime == null:
		var src := noise().get_image()
		var img := Image.create(src.get_width(), src.get_height(), false, Image.FORMAT_RGB8)
		for y in img.get_height():
			for x in img.get_width():
				var c := src.get_pixel(x, y)
				var v := 1.0 - 0.1 * (1.0 - c.g) - 0.2 * smoothstep(0.58, 0.78, c.b)
				img.set_pixel(x, y, Color(v, v * 0.985, v * 0.955))  # a little muddy
		img.generate_mipmaps()
		_grime = ImageTexture.create_from_image(img)
	return _grime


static func floor_material(base: Color, tile: Vector2, stagger: float, stains: float) -> ShaderMaterial:
	if _floor_shader == null:
		_floor_shader = Shader.new()
		_floor_shader.code = FLOOR_CODE
	var mat := ShaderMaterial.new()
	mat.shader = _floor_shader
	mat.set_shader_parameter("grain", noise())
	mat.set_shader_parameter("base", base)
	mat.set_shader_parameter("tile", tile)
	mat.set_shader_parameter("stagger", stagger)
	mat.set_shader_parameter("stains", stains)
	return mat


static func furniture_material() -> ShaderMaterial:
	if _furniture == null:
		var shader := Shader.new()
		shader.code = FURNITURE_CODE
		_furniture = ShaderMaterial.new()
		_furniture.shader = shader
		_furniture.set_shader_parameter("grain", noise())
	return _furniture


## The top of a floor of `size`, centred on its node: UV is metres from its -x -z corner, UV2 its size. A side in
## `open` (west, north, east, south) has no wall, so no dirt gathers there.
static func floor_mesh(size: Vector2, open: Array) -> ArrayMesh:
	var key := [size, open]
	if not _meshes.has(key):
		var from := Vector2(OPEN_SIDE if open[0] else 0.0, OPEN_SIDE if open[1] else 0.0)
		var span := size + from + Vector2(OPEN_SIDE if open[2] else 0.0, OPEN_SIDE if open[3] else 0.0)
		var verts := PackedVector3Array()
		var uv := PackedVector2Array()
		var uv2 := PackedVector2Array()
		var normals := PackedVector3Array()
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			var at := (corner - Vector2(0.5, 0.5)) * size
			verts.append(Vector3(at.x, 0.0, at.y))
			uv.append(from + corner * size)
			uv2.append(span)
			normals.append(Vector3.UP)
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_meshes[key] = mesh
	return _meshes[key]
