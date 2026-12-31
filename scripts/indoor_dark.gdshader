// Blacks out everything but the building the player is in and what a peek out of a window shows (indoor_view.gd).
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, fog_disabled, cull_disabled, shadows_disabled;

uniform vec4 lit;  // min x, min z, max x, max z of the building
uniform float lift = 0.0;  // height of what is lit; it covers ground away from the camera
uniform vec2 toward = vec2(1.0);  // the ground towards the camera that 1 m of height covers (GEOM.toward)
uniform vec2 eye;  // where the sight distances were measured from
uniform sampler2D sight : filter_nearest;  // one row of distances, by angle
uniform float amount = 0.0;

varying vec2 ground;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	// How far towards the camera, in metres of height, the ground here is under the building (GEOM.covers).
	vec2 step_to = mix(toward, vec2(0.0001), lessThan(abs(toward), vec2(0.0001)));
	vec2 a = (lit.xy - ground) / step_to;
	vec2 b = (lit.zw - ground) / step_to;
	float lo = max(max(min(a.x, b.x), min(a.y, b.y)), 0.0);
	float hi = min(min(max(a.x, b.x), max(a.y, b.y)), lift);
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
