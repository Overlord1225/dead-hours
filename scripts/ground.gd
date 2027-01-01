extends RefCounted
## The ground of a chunk: grass with patches of bare earth, and soil, water, roads, the floor of a forest, rice paddies,
## jeep tracks and trails painted from masks of 1 m cells.
## The mask is blurred and cut at the half in the shader, so a diagonal road gets straight edges, not steps.

const MARGIN := 3  # cells of the neighbour chunks in the mask, so edges meet across chunks
const CODE := """
shader_type spatial;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D mask : filter_linear, repeat_disable;  // r: road, g: soil, b: water, a: forest (half: woodlot)
uniform sampler2D ways : filter_linear, repeat_disable;  // r: paddy, g: its tone * 80, b: jeep track, a: trail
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
		vec4 m = texture(mask, (ground - corner) / cells);
		vec4 w = texture(ways, (ground - corner) / cells);
		// Forest floor: dark earth under fallen needles and leaves, moss where it is damp.
		float woods = m.a + (fine - 0.5) * 0.35;
		vec3 litter = mix(vec3(0.25, 0.19, 0.11), vec3(0.17, 0.2, 0.09), smoothstep(0.42, 0.62, mid)) * (0.75 + 0.5 * speck);
		color = mix(color, litter, clamp((woods - 0.15) * 1.6, 0.0, 0.92));
		// Rice paddies: one tone each.
		if (w.r > 0.01) {
			float tone = floor(w.g * 255.0 / 80.0 + 0.5);
			// Rows of plants, broken and uneven.
			float row = abs(fract(ground.y * 1.6 + (fine - 0.5) * 0.9) - 0.5);
			float tuft = (1.0 - smoothstep(0.14, 0.4, row)) * smoothstep(0.3, 0.55, speck + (fine - 0.5) * 0.4);
			vec3 paddy = mix(vec3(0.27, 0.24, 0.17), vec3(0.34, 0.39, 0.38), smoothstep(0.45, 0.75, mid));  // flooded
			paddy = mix(paddy, vec3(0.3, 0.42, 0.14), tuft * 0.35);
			if (tone > 2.5) {
				paddy = mix(vec3(0.42, 0.34, 0.2), vec3(0.3, 0.3, 0.14), smoothstep(0.4, 0.65, fine)) * (0.75 + 0.5 * speck);
			} else if (tone > 1.5) {
				paddy = mix(vec3(0.5, 0.39, 0.13), vec3(0.68, 0.55, 0.2), tuft) * (0.85 + 0.3 * fine);
			} else if (tone > 0.5) {
				paddy = mix(vec3(0.2, 0.26, 0.13), vec3(0.34, 0.5, 0.13), tuft) * (0.88 + 0.24 * fine);
			}
			color = mix(color, vec3(0.28, 0.2, 0.12), smoothstep(0.2, 0.4, w.r));  // the mud dike round it
			color = mix(color, paddy, smoothstep(0.52, 0.66, w.r));
		}
		vec3 soil = vec3(0.34, 0.23, 0.14) * (0.85 + 0.3 * step(0.5, fract(ground.y * 0.8)));
		color = mix(color, soil, smoothstep(0.45, 0.55, m.g));
		color = mix(color, vec3(0.42, 0.37, 0.25), smoothstep(0.15, 0.35, m.b));  // bank
		color = mix(color, vec3(0.19, 0.27, 0.27) * (0.85 + 0.3 * fine), smoothstep(0.44, 0.52, m.b));
		// A jeep track is two earth ruts with grass between; a trail is a narrow line of bare earth.
		float rut = w.b + (fine - 0.5) * 0.16;
		vec3 earth = vec3(0.39, 0.28, 0.17) * (0.8 + 0.4 * speck);
		color = mix(color, earth, smoothstep(0.38, 0.48, rut));
		color = mix(color, vec3(0.29, 0.31, 0.14) * (0.8 + 0.4 * speck), smoothstep(0.82, 0.92, rut));
		float trod = w.a + (fine - 0.5) * 0.28;
		color = mix(color, earth * 0.85, smoothstep(0.3, 0.45, trod) * 0.6);
		color = mix(color, earth * 1.1, smoothstep(0.58, 0.7, trod));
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


## The material for the chunk whose min corner is `corner`, `size` m square. `layers` holds, for this chunk and its
## neighbours: roads, soil, water, tracks, trails ([Rect2i]), paddy ([[Rect2i, tone]]) and forest ([[Rect2i, 1 or 2]]).
static func material(corner: Vector2i, size: int, layers: Dictionary) -> ShaderMaterial:
	return painted(corner, size, masks(corner, size, layers))


## The two mask images of that material, empty where there is only grass. Touches nothing shared: any thread may call it.
static func masks(corner: Vector2i, size: int, layers: Dictionary) -> Array[Image]:
	var n := size + MARGIN * 2
	var first := corner - Vector2i(MARGIN, MARGIN)
	var area := Rect2i(first, Vector2i(n, n))
	var paddy: Array = layers["paddy"].map(func(p): return p[0])
	var all: Array = layers["roads"] + layers["soil"] + layers["water"] + layers["tracks"] + layers["trails"] + paddy \
		+ layers["forest"].map(func(p): return p[0])
	if not all.any(func(r): return area.intersects(r)):
		return []
	var full := func(rects: Array) -> Array: return rects.map(func(r): return [r, 255])
	var mask := _image(area, [full.call(layers["roads"]), full.call(layers["soil"]), full.call(layers["water"]),
		layers["forest"].map(func(p): return [p[0], 128 if p[1] == 1 else 255])])
	# The tone is not blurred; it reaches one cell past each paddy, so that a paddy's edge keeps it.
	var tones: Array = layers["paddy"].map(func(p): return [p[0].grow(1), p[1] * 80])
	tones.append_array(layers["paddy"].map(func(p): return [p[0], p[1] * 80]))
	var ways := _image(area, [full.call(paddy), tones, full.call(layers["tracks"]), full.call(layers["trails"])], 1)
	return [mask, ways]


## The material for what masks() returned.
static func painted(corner: Vector2i, size: int, images: Array[Image]) -> ShaderMaterial:
	if images.is_empty():
		if _plain == null:
			_plain = _material()
		return _plain
	var mat := _material()
	mat.set_shader_parameter("mask", ImageTexture.create_from_image(images[0]))
	mat.set_shader_parameter("ways", ImageTexture.create_from_image(images[1]))
	mat.set_shader_parameter("corner", Vector2(corner - Vector2i(MARGIN, MARGIN)))
	mat.set_shader_parameter("cells", float(size + MARGIN * 2))
	mat.set_shader_parameter("painted", 1.0)
	return mat


## An RGBA image over `area`: each of the four layers is a list of [Rect2i, byte], painted in order and blurred,
## but for the layer `sharp`.
static func _image(area: Rect2i, layers: Array, sharp: int = -1) -> Image:
	var n := area.size.x
	var data := PackedByteArray()
	data.resize(n * n * 4)
	for layer in 4:
		var cells := PackedByteArray()
		cells.resize(n * n)
		var any := false
		for entry in layers[layer]:
			var part := area.intersection(entry[0])
			for z in range(part.position.y - area.position.y, part.end.y - area.position.y):
				for x in range(part.position.x - area.position.x, part.end.x - area.position.x):
					cells[z * n + x] = entry[1]
					any = true
		if not any:
			continue
		if layer != sharp:
			cells = _blur(_blur(cells, n), n)
		for i in n * n:
			data[i * 4 + layer] = cells[i]
	return Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, data)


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
