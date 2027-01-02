// Dims everything but the rooms in sight and the ground seen through open outer doors and windows, and the rooms in
// sight a little (indoor_view.gd). The plane
// lies on the ground; a pixel is judged by what the view towards the camera passes through from there.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, fog_disabled, cull_disabled, shadows_disabled;

uniform vec4 lit;  // min x, min z, max x, max z of the building
uniform float lift = 0.0;  // height of what is lit; it covers ground away from the camera
uniform vec2 toward = vec2(1.0);  // the ground towards the camera that 1 m of height covers (GEOM.toward)
uniform vec2 eye;  // where the sight distances were measured from
uniform sampler2D sight : filter_nearest;  // one row of distances, by angle
uniform float amount = 0.0;
uniform float base = 0.0;  // height of the player's floor
uniform vec4 lit_rooms[32];  // the rooms in sight
uniform int lit_count = 0;
uniform vec4 dark_rooms[64];  // the other rooms of that floor
uniform int dark_count = 0;
uniform vec3 open_doors[8];  // open outer doors of the rooms in sight: x, z, and how near the player is, 0 to 1
uniform int open_door_count = 0;
uniform float near_share = 1.0;  // of `amount` close to the eye
uniform float dim_far = 10.0;  // m from the eye where the dark is full
uniform float inside_dim = 0.0;  // of `amount` over the rooms in sight

const float DOOR_LIT = 3.5;  // m around an open outer door that stay lit
const float DOOR_FADE = 8.0;  // m from it where only the sight lines count
const float DIM_FROM = 2.0;  // m from the eye where the dark starts to deepen

varying vec2 ground;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

// Whether the view from the ground here towards the camera passes through the box of `rect` from `low` to `high`
// (GEOM.covers).
bool through(vec4 rect, float low, float high) {
	vec2 step_to = mix(toward, vec2(0.0001), lessThan(abs(toward), vec2(0.0001)));
	vec2 a = (rect.xy - ground) / step_to;
	vec2 b = (rect.zw - ground) / step_to;
	float lo = max(max(min(a.x, b.x), min(a.y, b.y)), low);
	float hi = min(min(max(a.x, b.x), max(a.y, b.y)), high);
	return lo <= hi;
}

void fragment() {
	float open = 0.0;
	bool found = false;
	bool under_roof = false;  // what is seen here is inside the building
	for (int i = 0; i < lit_count && !found; i++) {
		if (through(lit_rooms[i], base, lift + 0.1)) {
			open = 1.0;
			found = true;
			under_roof = true;
		}
	}
	for (int i = 0; i < dark_count && !found; i++) {
		found = through(dark_rooms[i], base, lift + 0.1);
	}
	if (!found && through(lit, 0.0, lift)) {  // stairs, gaps between rooms and the storeys below
		open = 1.0;
		found = true;
		under_roof = true;
	}
	if (!found) {
		vec2 d = ground - eye;
		int bins = textureSize(sight, 0).x;
		float u = fract(atan(d.y, d.x) / TAU) * float(bins) - 0.5;
		int i = int(floor(u));
		float far = mix(texelFetch(sight, ivec2((i + bins) % bins, 0), 0).r,
			texelFetch(sight, ivec2((i + bins + 1) % bins, 0), 0).r, fract(u));
		if (far > 0.0) {
			open = 1.0 - smoothstep(far - 0.5, far + 0.2, length(d));
		}
		// No hard edge of the sight lines close to an open door: it cut a black wedge into the ground and the leaf.
		for (int k = 0; k < open_door_count; k++) {
			open = max(open, open_doors[k].z * (1.0 - smoothstep(DOOR_LIT, DOOR_FADE, distance(ground, open_doors[k].xy))));
		}
	}
	ALBEDO = vec3(0.0);
	// Like a lamp in a room: the farther from the player, the darker. Judged about 1 m above the player's floor.
	float deep = smoothstep(DIM_FROM, dim_far, distance(ground + toward * (base + 1.0), eye));
	ALPHA = amount * (under_roof ? inside_dim : (1.0 - open) * mix(near_share, 1.0, deep));
}
