extends RefCounted
## The ground of a chunk: grass with patches of bare earth, and soil, water and roads painted from a mask of 1 m cells.
## The mask is blurred and cut at the half in the shader, so a diagonal road gets straight edges, not steps.

const MARGIN := 3  # cells of the neighbour chunks in the mask, so edges meet across chunks
const CODE := """
shader_type spatial;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D mask : filter_linear, repeat_disable;  // r: road, g: soil, b: water
uniform vec2 corner;  // world x, z of the mask's first cell
uniform float cells = 38.0;
uniform float painted = 0.0;
uniform float concrete = 0.0;  // 1: concrete slab roads (Villa), 0: asphalt

varying vec2 ground;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

vec3 linear(vec3 c) {
	return pow(c, vec3(2.2));
}

float rnd(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float big = texture(noise, ground / 97.0).r;
	float fine = texture(noise, ground / 11.0).r;
	float speck = texture(noise, ground / 2.3).r;
	float mid = texture(noise, ground.yx / 31.0 + 0.37).r;
	// Dead and overgrown: straw and sickly green, with bare and trampled earth.
	vec3 color = mix(vec3(0.25, 0.28, 0.15), vec3(0.47, 0.41, 0.22), smoothstep(0.32, 0.62, big));
	color = mix(color, vec3(0.19, 0.23, 0.12), smoothstep(0.55, 0.72, mid));
	color = mix(color, vec3(0.34, 0.27, 0.18), smoothstep(0.58, 0.72, fine) * 0.85);
	color *= 0.8 + 0.4 * speck;
	if (painted > 0.5) {
		vec3 m = texture(mask, (ground - corner) / cells).rgb;
		vec3 soil = vec3(0.34, 0.23, 0.14) * (0.85 + 0.3 * step(0.5, fract(ground.y * 0.8)));
		color = mix(color, soil, smoothstep(0.45, 0.55, m.g));
		color = mix(color, vec3(0.42, 0.37, 0.25), smoothstep(0.15, 0.35, m.b));  // bank
		color = mix(color, vec3(0.19, 0.27, 0.27) * (0.85 + 0.3 * fine), smoothstep(0.44, 0.52, m.b));
		vec3 shoulder = vec3(0.36, 0.3, 0.21) * (0.75 + 0.5 * speck);
		color = mix(color, shoulder, smoothstep(0.2, 0.3, m.r + (fine - 0.5) * 0.3));
		vec3 road = vec3(0.23, 0.23, 0.23) * (0.85 + 0.3 * speck);
		if (concrete > 0.5) {
			road = vec3(0.5, 0.49, 0.46) * (0.88 + 0.24 * speck);
			vec2 joint = abs(fract(ground / 3.0) - 0.5);
			road *= 1.0 - 0.3 * step(0.488, max(joint.x, joint.y));  // slab joints
		}
		road = mix(road, vec3(0.34, 0.29, 0.21), smoothstep(0.52, 0.72, mid) * 0.7);  // blown dirt
		road *= 1.0 - 0.45 * (1.0 - smoothstep(0.0, 0.025, abs(fine - 0.5))) * step(0.45, big);  // cracks
		road = mix(road, vec3(0.24, 0.27, 0.12), step(0.68, speck) * smoothstep(0.55, 0.7, fine));  // weeds
		road *= 1.0 - 0.5 * smoothstep(0.73, 0.8, texture(noise, ground / 19.0 + 0.71).r);  // oil and scorch
		color = mix(color, road, smoothstep(0.44, 0.52, m.r + (speck - 0.5) * 0.12));
	}
	// Litter: a few cells have a scrap of paper, a stone or a rag.
	vec2 cell = floor(ground * 3.0);
	float scrap = rnd(cell);
	if (scrap > 0.988) {
		vec2 in_cell = abs(fract(ground * 3.0) - 0.5);
		if (max(in_cell.x + in_cell.y * 0.4, in_cell.y) < 0.2 + 0.25 * rnd(cell + 5.0)) {
			color = scrap > 0.995 ? vec3(0.62, 0.6, 0.52) : vec3(0.16, 0.14, 0.12);
		}
	}
	ALBEDO = linear(color);
	ROUGHNESS = 1.0;
}
"""

static var _shader: Shader
static var _noise: ImageTexture
static var _plain: ShaderMaterial
static var concrete := false  # of the loaded map, set by chunk_builder.gd


static func _material() -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
		var gen := FastNoiseLite.new()
		gen.seed = 7
		gen.frequency = 0.06
		var img := gen.get_seamless_image(128, 128)
		img.generate_mipmaps()
		_noise = ImageTexture.create_from_image(img)
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("noise", _noise)
	mat.set_shader_parameter("concrete", 1.0 if concrete else 0.0)
	return mat


## The material for the chunk whose min corner is `corner`, `size` m square. `roads` and `soil` are the Rect2i of
## this chunk and its neighbours, and `water` likewise.
static func material(corner: Vector2i, size: int, roads: Array, soil: Array, water: Array) -> ShaderMaterial:
	var n := size + MARGIN * 2
	var first := corner - Vector2i(MARGIN, MARGIN)
	var area := Rect2i(first, Vector2i(n, n))
	if not (roads + soil + water).any(func(r): return area.intersects(r)):
		if _plain == null:
			_plain = _material()
		return _plain
	var data := PackedByteArray()
	data.resize(n * n * 3)
	var layers: Array = [roads, soil, water]
	for layer in 3:
		var cells := PackedByteArray()
		cells.resize(n * n)
		var any := false
		for r: Rect2i in layers[layer]:
			var part := area.intersection(r)
			for z in range(part.position.y - first.y, part.end.y - first.y):
				for x in range(part.position.x - first.x, part.end.x - first.x):
					cells[z * n + x] = 255
					any = true
		if not any:
			continue
		cells = _blur(_blur(cells, n), n)
		for i in n * n:
			data[i * 3 + layer] = cells[i]
	var mat := _material()
	mat.set_shader_parameter("mask", ImageTexture.create_from_image(Image.create_from_data(n, n, false, Image.FORMAT_RGB8, data)))
	mat.set_shader_parameter("corner", Vector2(first))
	mat.set_shader_parameter("cells", float(n))
	mat.set_shader_parameter("painted", 1.0)
	return mat


## A 3 x 3 box blur of an n x n grid; the rim repeats.
static func _blur(cells: PackedByteArray, n: int) -> PackedByteArray:
	var rows := PackedInt32Array()
	rows.resize(n * n)
	for z in n:
		var base := z * n
		for x in n:
			rows[base + x] = cells[base + maxi(x - 1, 0)] + cells[base + x] + cells[base + mini(x + 1, n - 1)]
	var out := PackedByteArray()
	out.resize(n * n)
	for z in n:
		var above := maxi(z - 1, 0) * n
		var below := mini(z + 1, n - 1) * n
		for x in n:
			out[z * n + x] = (rows[above + x] + rows[z * n + x] + rows[below + x]) / 9
	return out
