// Darkens everything but the building the player is in and what its open doors let them see (indoor_view.gd).
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, fog_disabled, cull_disabled, shadows_disabled;

uniform vec4 lit;  // min x, min z, max x, max z of the building
uniform float lift = 0.0;  // height of what is lit; at this camera angle it covers as much ground towards -x and -z
uniform vec2 eye;  // where the sight distances were measured from
uniform sampler2D sight : filter_nearest;  // one row of distances, by angle
uniform float amount = 0.0;

varying vec2 ground;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float lo = max(max(lit.x - ground.x, lit.y - ground.y), 0.0);
	float hi = min(min(lit.z - ground.x, lit.w - ground.y), lift);
	float open = step(lo, hi);
	vec2 d = ground - eye;
	int bins = textureSize(sight, 0).x;
	float u = fract(atan(d.y, d.x) / TAU) * float(bins) - 0.5;
	int i = int(floor(u));
	float far = mix(texelFetch(sight, ivec2((i + bins) % bins, 0), 0).r,
		texelFetch(sight, ivec2((i + bins + 1) % bins, 0), 0).r, fract(u));
	if (far > 0.0) {
		open = max(open, 1.0 - smoothstep(far - 0.5, far + 0.2, length(d)));
	}
	ALBEDO = vec3(0.0);
	ALPHA = amount * (1.0 - open);
}
