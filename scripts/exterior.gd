extends RefCounted
## The outside look of buildings, yards and trees, drawn from code with vertex colours and one shared material.
## No collision here: yards() and ruin() return the boxes of what is solid, for chunk_builder.gd. Everything comes from the building id or the position, so every peer draws the same.

const GEOM := preload("res://scripts/building_geometry.gd")
const Grit := preload("res://scripts/grit.gd")
const WALL_TOP := 2.4  # m above a floor; a roof node sits 0.1 above it
const EAVE := 0.5  # m a pitched roof reaches past the walls
const FLAT_OVER := 0.3
const LARGE_SIDE := 20  # m; a building with both sides longer gets a flat roof
const WALL_COLORS := [Color(0.86, 0.8, 0.66), Color(0.62, 0.76, 0.78), Color(0.83, 0.6, 0.48), Color(0.66, 0.75, 0.55),
	Color(0.9, 0.73, 0.42), Color(0.78, 0.78, 0.76), Color(0.86, 0.66, 0.68), Color(0.72, 0.65, 0.52),
	Color(0.55, 0.65, 0.8), Color(0.9, 0.88, 0.8)]
const RED := Color(0.66, 0.2, 0.15)
const GREEN := Color(0.22, 0.46, 0.27)
const BLUE := Color(0.2, 0.36, 0.62)
const RUST := Color(0.55, 0.32, 0.17)
const GREY := Color(0.54, 0.56, 0.58)
const MAROON := Color(0.45, 0.16, 0.18)
const TEAL := Color(0.17, 0.45, 0.45)
const CONCRETE := Color(0.5, 0.49, 0.45)
const WHITE := Color(0.88, 0.89, 0.87)
const WOOD := Color(0.42, 0.29, 0.17)
const BROWN := Color(0.4, 0.23, 0.14)
const HOUSE_ROOFS := [RED, GREEN, BLUE, RUST, GREY, MAROON, TEAL, RED, GREEN]
const KIND_WALLS := {"church": Color(0.92, 0.89, 0.8), "school": Color(0.9, 0.8, 0.5), "hospital": WHITE,
	"clinic": WHITE, "police": Color(0.6, 0.7, 0.85), "civic": Color(0.88, 0.85, 0.72), "mall": Color(0.85, 0.78, 0.72),
	"gas": Color(0.85, 0.85, 0.82), "warehouse": Color(0.6, 0.62, 0.62)}
const SIGNS := {"mall": ["CITY MALL", BLUE], "market": ["PUBLIC MARKET", GREEN], "police": ["POLICE", BLUE],
	"civic": ["BARANGAY HALL", GREEN], "school": ["ELEMENTARY SCHOOL", MAROON], "hospital": ["HOSPITAL", RED],
	"clinic": ["CLINIC", RED], "gas": ["GAS STATION", RED]}
const SHOP_SIGNS := ["SARI-SARI STORE", "BOTICA", "HARDWARE", "BAKERY", "CARINDERIA", "GROCERY", "LOAD + PADALA",
	"PAWNSHOP"]
const HOMES := ["house", "rowhouse", "shack", "apartment", "farm"]
const CAMP_LOOKS := ["camp_hut", "tarp_tent", "cabin"]
const THATCH := Color(0.66, 0.54, 0.28)
const BAMBOO := Color(0.62, 0.47, 0.24)
const YELLOW := Color(0.9, 0.72, 0.2)
const ORANGE := Color(0.85, 0.45, 0.14)
const GRIME := Color(0.36, 0.32, 0.25)
const BLOOD := Color(0.27, 0.035, 0.025)
# What sets a building type apart (tools/suburb_templates.py); what is left out follows from the kind. "roof": colours
# to pick from, "wall", "flat" or pitched, "hip", "steep", "sign": [text, board colour].
const LOOKS := {
	"rowhouse_social": {"flat": false, "hip": false, "steep": 0.3, "roof": [GREY, RUST, RED]},
	"rowhouse_econ": {"flat": false, "hip": false, "roof": [RED, TEAL, GREEN]},
	"duplex": {"hip": false, "steep": 0.6, "roof": [BLUE, MAROON, GREEN]},
	"townhouse": {"flat": true, "roof": [CONCRETE, GREY]},
	"bungalow": {"hip": true, "steep": 0.35},
	"openmarket": {"hip": true, "steep": 0.55, "roof": [MAROON, TEAL, BLUE]},
	"nipa_hut": {"hip": true, "steep": 0.95, "roof": [THATCH], "wall": BAMBOO},
	"bahay_kubo": {"flat": false, "hip": true, "steep": 0.95, "roof": [THATCH], "wall": BAMBOO},
	"ancestral_house": {"flat": false, "hip": true, "steep": 0.5, "roof": [Color(0.6, 0.29, 0.2)], "wall": Color(0.48, 0.32, 0.21)},
	"shack": {"flat": false, "hip": false, "steep": 0.2, "roof": [RUST, GREY]},
	# the mountain map: "rise" lifts the cap on the height of the roof, "eave" is how far it reaches past the walls
	"bale": {"flat": false, "hip": true, "steep": 1.2, "rise": 4.0, "eave": 0.9, "roof": [THATCH, RUST, THATCH], "wall": WOOD},
	"granary": {"flat": false, "hip": true, "steep": 1.2, "rise": 3.4, "eave": 0.8, "roof": [THATCH, RUST, THATCH], "wall": WOOD},
	"lodge": {"flat": false, "hip": false, "steep": 0.45, "roof": [GREEN, RUST], "wall": Color(0.5, 0.36, 0.23),
		"sign": ["LODGE", GREEN]},
	"view_deck": {"flat": false, "hip": true, "steep": 0.4, "roof": [RUST, GREEN], "wall": WOOD,
		"sign": ["VIEW DECK + SOUVENIRS", MAROON]},
	"trail_shed": {"flat": false, "hip": false, "steep": 0.35, "roof": [RUST, GREY], "wall": WOOD},
	"town_hall": {"flat": false, "hip": true, "steep": 0.45, "wall": Color(0.9, 0.86, 0.74), "roof": [GREEN],
		"sign": ["TOWN HALL", MAROON]},
	"ranger_station": {"flat": false, "hip": false, "steep": 0.55, "roof": [GREEN], "wall": Color(0.45, 0.42, 0.28),
		"sign": ["FOREST RANGER", GREEN]},
	"carving_workshop": {"flat": false, "hip": false, "steep": 0.4, "roof": [RUST, BROWN], "wall": WOOD,
		"sign": ["WOODCARVING", RUST]},
	"sawmill_shed": {"flat": false, "hip": false, "steep": 0.3, "roof": [GREY, RUST], "wall": Color(0.45, 0.43, 0.4),
		"sign": ["SAWMILL", RUST]},
	"cabin": {"flat": false, "hip": false, "steep": 0.75, "rise": 3.0, "eave": 0.6, "roof": [RUST, BROWN, GREY],
		"wall": Color(0.4, 0.27, 0.16)},
	"camp_hut": {"flat": false, "hip": true, "steep": 0.95, "roof": [THATCH], "wall": BAMBOO},
	"tarp_tent": {"flat": false, "hip": false, "steep": 1.5, "rise": 3.0, "eave": 0.85, "roof": [BLUE, ORANGE, TEAL, GREEN],
		"wall": Color(0.4, 0.43, 0.27)},
	"house_two": {"hip": false, "roof": [RED, BLUE, GREEN]},
	"farmhouse": {"hip": false, "steep": 0.7, "roof": [RUST, RED], "wall": Color(0.72, 0.65, 0.52)},
	"apartment_row": {"flat": true, "roof": [CONCRETE]},
	"boarding_house": {"flat": true, "roof": [TEAL, CONCRETE], "sign": ["BEDSPACE", TEAL]},
	"sari_sari_house": {"flat": false, "sign": ["SARI-SARI STORE", RED]},
	"sari_sari": {"flat": false, "hip": false, "steep": 0.25, "roof": [RUST, BLUE], "sign": ["SARI-SARI", RED]},
	"carinderia": {"flat": false, "roof": [ORANGE, RED], "wall": Color(0.92, 0.82, 0.55), "sign": ["CARINDERIA", ORANGE]},
	"market_stall": {"roof": [GREEN, BLUE, ORANGE], "steep": 0.25, "sign": ["GULAY + ISDA", GREEN]},
	"public_market": {"flat": false, "roof": [GREEN, RUST], "steep": 0.3, "sign": ["PUBLIC MARKET", GREEN]},
	"convenience_store": {"flat": true, "wall": WHITE, "roof": [GREY], "sign": ["24H MART", GREEN]},
	"fast_food": {"flat": true, "wall": Color(0.95, 0.9, 0.8), "roof": [RED], "sign": ["CHICKEN HOUSE", RED]},
	"bakery": {"flat": false, "wall": Color(0.93, 0.78, 0.5), "roof": [MAROON], "sign": ["PANADERIA", MAROON]},
	"water_station": {"flat": true, "wall": Color(0.6, 0.82, 0.92), "roof": [BLUE], "sign": ["WATER REFILL", BLUE]},
	"pharmacy": {"flat": true, "wall": WHITE, "roof": [GREEN], "sign": ["BOTICA", GREEN]},
	"hardware_store": {"flat": false, "hip": false, "steep": 0.28, "wall": Color(0.85, 0.7, 0.35), "roof": [GREY],
		"sign": ["HARDWARE", BLUE]},
	"shophouse": {"flat": true, "roof": [CONCRETE], "sign": ["PAWNSHOP", MAROON]},
	"gas_station_big": {"sign": ["GASOLINE + MART", BLUE]},
	"classroom_block": {"flat": false, "hip": true, "steep": 0.4},
	"school_2f": {"flat": true, "roof": [GREEN], "sign": ["HIGH SCHOOL", MAROON]},
	"day_care": {"flat": false, "wall": Color(0.95, 0.72, 0.75), "roof": [YELLOW], "sign": ["DAY CARE", ORANGE]},
	"health_station": {"flat": false, "hip": true, "wall": WHITE, "roof": [TEAL], "sign": ["HEALTH CENTER", TEAL]},
	"barangay_hall": {"flat": false, "roof": [BLUE], "sign": ["BARANGAY HALL", BLUE]},
	"covered_court": {"flat": false, "hip": false, "steep": 0.22, "wall": Color(0.55, 0.6, 0.68),
		"roof": [GREY, TEAL], "sign": ["COVERED COURT", BLUE]},
	"evacuation_center": {"flat": true, "wall": Color(0.93, 0.86, 0.6), "roof": [ORANGE], "sign": ["EVACUATION CENTER", ORANGE]},
	"chapel": {"wall": Color(0.95, 0.93, 0.85), "roof": [BLUE, TEAL]},
	"grain_warehouse": {"sign": ["RICE MILL", RUST]},
	"municipal_hall": {"flat": false, "hip": true, "steep": 0.45, "wall": Color(0.95, 0.92, 0.82), "roof": [MAROON],
		"sign": ["MUNICIPAL HALL", MAROON]},
	"city_hall": {"flat": false, "hip": true, "steep": 0.45, "wall": Color(0.95, 0.92, 0.82), "roof": [MAROON],
		"sign": ["CITY HALL", MAROON]},
	"hospital": {"flat": true, "wall": WHITE, "roof": [GREY], "sign": ["HOSPITAL", RED]},
	"parish_church": {"flat": false, "hip": false, "steep": 0.6, "wall": Color(0.92, 0.89, 0.8), "roof": [RUST, RED]},
	"warehouse": {"flat": false, "hip": false, "steep": 0.22, "wall": Color(0.66, 0.67, 0.66), "roof": [GREY, RUST]},
	"shophouse_3f": {"flat": true, "roof": [CONCRETE], "sign": ["LENDING + PAWN", BLUE]},
	"office_3f": {"flat": true, "wall": Color(0.78, 0.8, 0.82), "roof": [CONCRETE], "sign": ["OFFICE SPACE", TEAL]},
	"jeepney_terminal": {"flat": false, "hip": false, "steep": 0.18, "roof": [GREEN], "sign": ["JEEPNEY TERMINAL", GREEN]},
	"fire_station": {"flat": true, "wall": Color(0.78, 0.22, 0.18), "roof": [GREY], "sign": ["FIRE STATION", RED]},
}

## Triangles with a colour each, turned into one mesh.
class Shape:
	static var _mat: StandardMaterial3D
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var origin := Vector3.ZERO  # subtracted from every point
	var edges := false  # keep where on its face each vertex is (UV) and the face's size (UV2), for grit.gd
	var _uv := PackedVector2Array()
	var _uv2 := PackedVector2Array()

	static func _shared() -> StandardMaterial3D:
		if _mat == null:
			_mat = StandardMaterial3D.new()
			_mat.vertex_color_use_as_albedo = true
			_mat.vertex_color_is_srgb = true
			_mat.roughness = 0.9
		return _mat

	## `out` is roughly where the face looks; the winding follows from it.
	func tri(a: Vector3, b: Vector3, c: Vector3, color: Color, out: Vector3) -> void:
		var n := (b - a).cross(c - a)
		if n.length_squared() < 0.000001:
			return
		if n.dot(out) > 0.0:  # front faces wind clockwise
			var swap := b
			b = c
			c = swap
		else:
			n = -n
		n = n.normalized()
		for p: Vector3 in [a, b, c]:
			verts.append(p - origin)
			normals.append(n)
			colors.append(color)

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, out: Vector3) -> void:
		var first := verts.size()
		tri(a, b, c, color, out)
		tri(a, c, d, color, out)
		if edges:
			var size := Vector2(a.distance_to(b), a.distance_to(d))
			for i in range(first, verts.size()):
				var p := verts[i] + origin
				_uv.append(Vector2(absf((p - a).dot(a.direction_to(b))), absf((p - a).dot(a.direction_to(d)))))
				_uv2.append(size)

	## A box over the ground rect `r` from y0 to y1, without its underside.
	func box(r: Rect2, y0: float, y1: float, color: Color) -> void:
		var x0 := r.position.x
		var z0 := r.position.y
		var x1 := r.end.x
		var z1 := r.end.y
		quad(Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), color, Vector3.UP)
		quad(Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), color, Vector3.BACK)
		quad(Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), color, Vector3.RIGHT)
		quad(Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), color, Vector3.FORWARD)
		quad(Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), color, Vector3.LEFT)

	func node(node_name: String, material: Material = null) -> MeshInstance3D:
		var m := MeshInstance3D.new()
		m.name = node_name
		if not verts.is_empty():
			var arrays: Array = []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_COLOR] = colors
			if edges:
				arrays[Mesh.ARRAY_TEX_UV] = _uv
				arrays[Mesh.ARRAY_TEX_UV2] = _uv2
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			m.mesh = mesh
		m.material_override = material if material != null else _shared()
		return m


# Vertex colours as on the shared material. What would cover the inside of the building the player is in is not drawn:
# the same test as indoor_dark.gdshader, on the ground behind the point. indoor_view.gd sets the building.
const TREE_CODE := """
shader_type spatial;

uniform vec4 lit = vec4(0.0);  // min x, min z, max x, max z of the building; nothing outdoors
uniform float lift = 0.0;
uniform vec2 toward = vec2(1.0);
uniform vec4 peek = vec4(0.0);  // the local player and the radius kept in sight around them, 0 for none
uniform vec3 eye = vec3(0.0, 1.0, 0.0);  // from the ground towards the camera

varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// What hangs between the camera and the player is cut away, with only a thin rim of dots: a whole screen of them
	// crawls as the player walks.
	if (peek.w > 0.0 && at.y > 0.7) {
		vec3 rel = at - peek.xyz;
		float near = dot(rel, eye);
		float off = length(rel - eye * near);
		if (near > 0.4 && off < peek.w) {
			float dots = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
			if (dots >= smoothstep(0.85 * peek.w, peek.w, off)) {
				discard;
			}
		}
	}
	if (lit.z > lit.x && at.y > 0.3) {
		vec2 step_to = mix(toward, vec2(0.0001), lessThan(abs(toward), vec2(0.0001)));
		vec2 ground = at.xz - step_to * at.y;
		vec2 a = (lit.xy - ground) / step_to;
		vec2 b = (lit.zw - ground) / step_to;
		if (max(max(min(a.x, b.x), min(a.y, b.y)), 0.0) <= min(min(max(a.x, b.x), max(a.y, b.y)), min(lift, at.y))) {
			discard;
		}
	}
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 0.9;
}
"""
static var _trees: ShaderMaterial


static func tree_material() -> ShaderMaterial:
	if _trees == null:
		var shader := Shader.new()
		shader.code = TREE_CODE
		_trees = ShaderMaterial.new()
		_trees.shader = shader
	return _trees


static func pick(key: String, salt: int, count: int) -> int:
	return posmod(hash("%s/%d" % [key, salt]), count)


static func wall_color(b: Dictionary) -> Color:
	var kind: String = b["kind"]
	var look: Dictionary = LOOKS.get(b.get("look", ""), {})
	var clean: Color = look.get("wall", KIND_WALLS.get(kind, WALL_COLORS[pick(b["id"], 1, WALL_COLORS.size())]))
	return clean.lerp(GRIME, 0.25 + pick(b["id"], 2, 5) * 0.06)


# ---------------------------------------------------------------- roofs

## The roof of the floor area `r` of building `b` (a piece of a large building has less than b["full"]), with what
## stands on it and hangs from it: it all hides with the roof. `top` is the height of the top storey's floor.
## Meta "rise" is how high it reaches above the node.
static func roof(b: Dictionary, r: Rect2i, top: float) -> MeshInstance3D:
	var full: Rect2i = b["full"]
	var kind: String = b["kind"]
	var id: String = b["id"]
	var y := top + WALL_TOP + 0.1
	var s := Shape.new()
	var mid := Rect2(r).get_center()
	s.origin = Vector3(mid.x, y, mid.y)
	var rise := 0.1
	var signs: Array = []
	var flat: bool = LOOKS.get(b.get("look", ""), {}).get("flat", mini(full.size.x, full.size.y) > LARGE_SIDE
			or kind in ["apartment", "mall", "hospital", "clinic", "police", "gas"] or (kind == "store" and pick(id, 2, 2) == 0))
	if r != full or flat:
		rise = _flat(s, b, r, y)
	else:
		rise = _pitched(s, b, y)
	if r == full:
		_front(s, b, y, signs)
	elif kind == "mall":
		for door in b["doors"]:  # the piece with a door on the front carries the sign
			if door["side"] == _front_side(b):
				_sign(s, signs, kind, id, Vector2(door["pos"]), door["side"], 16.0, y)
				rise = maxf(rise, 3.0)
				break
	var m := s.node("Roof")
	m.material_override = Grit.roof_material()
	m.position = s.origin
	m.set_meta("rise", rise)
	for label in signs:
		label.position -= s.origin
		m.add_child(label)
	return m


static func _roof_color(b: Dictionary) -> Color:
	return _new_roof_color(b).lerp(GRIME, 0.2 + pick(b["id"], 12, 5) * 0.06)


static func _new_roof_color(b: Dictionary) -> Color:
	var id: String = b["id"]
	var own: Array = LOOKS.get(b.get("look", ""), {}).get("roof", [])
	if not own.is_empty():
		return own[pick(id, 3, own.size())]
	match b["kind"]:
		"church": return [RED, MAROON, GREEN][pick(id, 3, 3)]
		"school": return [GREEN, RED, BLUE][pick(id, 3, 3)]
		"shack": return [RUST, GREY, RUST.darkened(0.2), GREY.darkened(0.15)][pick(id, 3, 4)]
		"warehouse": return [GREY, GREY.lightened(0.2), RUST, TEAL.lerp(GREY, 0.5)][pick(id, 3, 4)]
		"market": return [GREEN, BLUE, RUST][pick(id, 3, 3)]
		"civic": return GREEN
		"hospital", "clinic": return WHITE
		"police": return BLUE.lerp(GREY, 0.3)
		"gas": return WHITE
		"mall": return Color(0.68, 0.68, 0.66)
		"apartment": return CONCRETE
		"store": return [CONCRETE, GREY, RED, BLUE, GREEN, RUST][pick(id, 3, 6)]
	return HOUSE_ROOFS[pick(id, 3, HOUSE_ROOFS.size())]


## A gable or hip roof over the whole building. Returns its rise.
static func _pitched(s: Shape, b: Dictionary, y: float) -> float:
	var full := Rect2(b["full"])
	var kind: String = b["kind"]
	var id: String = b["id"]
	var color := _roof_color(b)
	var wall := wall_color(b)
	var along_x := full.size.x >= full.size.y
	var length := maxf(full.size.x, full.size.y)
	var width := minf(full.size.x, full.size.y)
	var look: Dictionary = LOOKS.get(b.get("look", ""), {})
	var steep: float = look.get("steep", {"church": 0.8, "shack": 0.25, "warehouse": 0.28, "market": 0.3}.get(kind, 0.5))
	var hip: bool = look.get("hip", kind in ["school", "civic"] or (kind in ["house", "store"] and pick(id, 4, 2) == 0))
	var eave: float = look.get("eave", EAVE)
	var half := width * 0.5 + eave
	var rise := minf(half * steep, look.get("rise", 3.5 if kind == "church" else 2.3))
	var long := length + eave * 2.0
	# Points are (u along the ridge, v across it) from the eave corner.
	var o := full.position - Vector2(eave, eave)
	var at := func(u: float, v: float, h: float) -> Vector3:
		var p := o + (Vector2(u, v) if along_x else Vector2(v, u))
		return Vector3(p.x, y - 0.15 + h, p.y)
	var up := func(t: float) -> float: return (rise + 0.15) * t / half
	var across := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
	var ends := Vector3(1, 0, 0) if along_x else Vector3(0, 0, 1)
	var cuts := _cuts(long, half if hip else -1.0)
	for i in cuts.size() - 1:
		var u0: float = cuts[i]
		var u1: float = cuts[i + 1]
		var t0: float = minf(half, minf(u0, long - u0)) if hip else half
		var t1: float = minf(half, minf(u1, long - u1)) if hip else half
		var shade := color if i % 2 == 0 else color.darkened(0.16)  # corrugation
		var wear := pick(id, 200 + i, 14)  # sheets rusted through, replaced or gone
		if wear < 3:
			shade = shade.lerp(RUST.darkened(0.25), 0.4 + wear * 0.25)
		elif wear == 3:
			shade = color.darkened(0.45)  # a sheet gone: much darker and it reads as a cut in the roof
		s.quad(at.call(u0, 0.0, 0.0), at.call(u1, 0.0, 0.0), at.call(u1, t1, up.call(t1)), at.call(u0, t0, up.call(t0)),
			shade, Vector3.UP - across)
		s.quad(at.call(u0, half * 2.0, 0.0), at.call(u1, half * 2.0, 0.0), at.call(u1, half * 2.0 - t1, up.call(t1)),
			at.call(u0, half * 2.0 - t0, up.call(t0)), shade, Vector3.UP + across)
	for end in [0, 1]:
		var u := 0.0 if end == 0 else long
		var out := -ends if end == 0 else ends
		if hip:
			var side_cuts := _cuts(half * 2.0, half)
			for i in side_cuts.size() - 1:
				var v0: float = side_cuts[i]
				var v1: float = side_cuts[i + 1]
				var t0 := minf(v0, half * 2.0 - v0)
				var t1 := minf(v1, half * 2.0 - v1)
				var shade := color if i % 2 == 0 else color.darkened(0.16)
				s.quad(at.call(u, v0, 0.0), at.call(u, v1, 0.0), at.call(absf(u - t1), v1, up.call(t1)),
					at.call(absf(u - t0), v0, up.call(t0)), shade, Vector3.UP + out)
		else:  # the triangle of wall under the slopes
			var w := absf(u - eave)
			s.tri(at.call(w, eave, 0.05), at.call(w, half * 2.0 - eave, 0.05), at.call(w, half, rise + 0.1), wall, out)
	# ridge cap
	var cap := color.lightened(0.25)
	var from := half if hip else 0.0
	var a: Vector3 = at.call(from, half - 0.18, rise + 0.2)
	var c: Vector3 = at.call(long - from, half + 0.18, rise + 0.2)
	if long - from * 2.0 > 0.1:
		s.box(Rect2(a.x, a.z, c.x - a.x, c.z - a.z), y + rise - 0.1, y + rise + 0.08, cap)
	var centre := full.get_center()
	if kind == "market" or kind == "warehouse":  # raised vent along the ridge
		var size := Vector2(length * 0.6, width * 0.22)
		if not along_x:
			size = Vector2(size.y, size.x)
		var vent := Rect2(centre - size * 0.5, size)
		s.box(vent, y + rise - 0.6, y + rise + 0.45, wall.darkened(0.35))
		s.box(vent.grow(0.35), y + rise + 0.45, y + rise + 0.65, color.lightened(0.15))
		return rise + 0.7
	if kind == "church":  # a tower with a cross over the front
		var side := minf(width * 0.34, 4.0)
		var foot := Vector2(centre.x, full.end.y - side * 0.5 - 0.1) if not along_x \
			else Vector2(full.end.x - side * 0.5 - 0.1, centre.y)
		var tower := Rect2(foot - Vector2(side, side) * 0.5, Vector2(side, side))
		var high := rise + 2.6
		s.box(tower, y - 0.2, y + high, wall)
		s.box(tower.grow(-side * 0.3), y + high - 1.6, y + high - 0.5, wall.darkened(0.6))
		_pyramid(s, tower.grow(0.3), y + high, y + high + 1.8, color)
		s.box(Rect2(foot - Vector2(0.11, 0.11), Vector2(0.22, 0.22)), y + high + 1.6, y + high + 3.2, WHITE)
		s.box(Rect2(foot + Vector2(-0.55, -0.11), Vector2(1.1, 0.22)), y + high + 2.55, y + high + 2.8, WHITE)
		return high + 3.2
	return rise + 0.2


## Where the corrugation strips of a slope start and end; `half` (>= 0) adds the corners of a hip.
static func _cuts(length: float, half: float) -> Array:
	var n := maxi(2, roundi(length / 0.7))
	var out: Array = []
	for i in n + 1:
		out.append(length * i / n)
	if half >= 0.0:
		for extra in [half, length - half]:
			if extra > 0.0 and extra < length:
				out.append(extra)
		out.sort()
	return out


static func _pyramid(s: Shape, r: Rect2, y0: float, y1: float, color: Color) -> void:
	var a := Vector3(r.position.x, y0, r.position.y)
	var b := Vector3(r.end.x, y0, r.position.y)
	var c := Vector3(r.end.x, y0, r.end.y)
	var d := Vector3(r.position.x, y0, r.end.y)
	var mid := r.get_center()
	var tip := Vector3(mid.x, y1, mid.y)
	s.tri(a, b, tip, color, Vector3(0, 1, -1))
	s.tri(b, c, tip, color.darkened(0.1), Vector3(1, 1, 0))
	s.tri(c, d, tip, color, Vector3(0, 1, 1))
	s.tri(d, a, tip, color.darkened(0.1), Vector3(-1, 1, 0))


## A flat roof with a rim in the building's colour and things on top. Returns its rise.
static func _flat(s: Shape, b: Dictionary, r: Rect2i, y: float) -> float:
	var full: Rect2i = b["full"]
	var kind: String = b["kind"]
	var id: String = b["id"]
	var color := _roof_color(b)
	var lo := Vector2(r.position)
	var hi := Vector2(r.end)
	var edges: Array = []  # which sides of this piece are outer
	if r.position.x == full.position.x:
		lo.x -= FLAT_OVER
		edges.append("w")
	if r.position.y == full.position.y:
		lo.y -= FLAT_OVER
		edges.append("n")
	if r.end.x == full.end.x:
		hi.x += FLAT_OVER
		edges.append("e")
	if r.end.y == full.end.y:
		hi.y += FLAT_OVER
		edges.append("s")
	var area := Rect2(lo, hi - lo)
	s.box(area, y - 0.2, y + 0.1, color)
	for i in clampi(int(area.get_area() / 30.0), 1, 8):  # stains and junk
		var at := area.position + Vector2(pick(id, 210 + i, 97), pick(id, 230 + i, 89)) / 100.0 * area.size
		var stain := Rect2(at, Vector2(0.6 + pick(id, 250 + i, 20) * 0.1, 0.5 + pick(id, 270 + i, 15) * 0.1)).intersection(area)
		if stain.has_area():
			s.box(stain, y + 0.1, y + 0.11 + i * 0.002, color.darkened(0.3) if i % 3 else RUST.darkened(0.3))
	var rim := wall_color(b).darkened(0.12)
	match kind:
		"mall": rim = BLUE
		"hospital", "clinic": rim = RED
		"police": rim = BLUE
		"gas": rim = RED
	for e in edges:
		var strip: Rect2 = {"w": Rect2(lo.x, lo.y, 0.35, area.size.y), "e": Rect2(hi.x - 0.35, lo.y, 0.35, area.size.y),
			"n": Rect2(lo.x, lo.y, area.size.x, 0.35), "s": Rect2(lo.x, hi.y - 0.35, area.size.x, 0.35)}[e]
		s.box(strip, y + 0.1, y + 0.55, rim)
	var inner := Rect2(r).grow(-minf(1.2, mini(r.size.x, r.size.y) * 0.5))
	var whole := Rect2(full)
	var centre := whole.get_center()
	if kind == "hospital" or kind == "clinic":
		var arm := minf(whole.size.x, whole.size.y) * 0.22
		for bar in [Rect2(centre - Vector2(arm, arm * 0.35), Vector2(arm * 2.0, arm * 0.7)),
				Rect2(centre - Vector2(arm * 0.35, arm), Vector2(arm * 0.7, arm * 2.0))]:
			var part: Rect2 = bar.intersection(area)
			if part.has_area():
				s.box(part, y + 0.1, y + 0.16, RED)
		return 0.6
	if kind == "gas":
		s.box(area.grow(-0.9), y + 0.1, y + 0.16, RED)
		return 0.6
	if kind == "mall" or kind == "warehouse":  # rows of skylights or ribs, on one grid for every piece
		var step := 8.0
		var x := floorf(area.position.x / step) * step
		while x < area.end.x:
			var strip := Rect2(x + 2.0, whole.position.y + 3.0, 2.5 if kind == "mall" else 0.4, whole.size.y - 6.0)
			strip = strip.intersection(inner)
			if strip.has_area():
				s.box(strip, y + 0.1, y + 0.3, Color(0.55, 0.75, 0.85) if kind == "mall" else color.darkened(0.25))
			x += step
	if not inner.has_area():
		return 0.6
	var things := clampi(int(inner.get_area() / 60.0), 1, 5)
	var rise := 0.8
	for i in things:
		var spot := inner.position + Vector2(pick(id, 20 + i, 100), pick(id, 40 + i, 100)) / 100.0 * inner.size
		if i == 0 and kind in ["apartment", "store", "police"]:  # water tank on legs
			var tank := Rect2(spot - Vector2(0.7, 0.7), Vector2(1.4, 1.4))
			if inner.encloses(tank):
				s.box(tank.grow(-0.45), y + 0.1, y + 0.6, Color(0.25, 0.25, 0.27))
				_drum(s, spot, y + 0.6, y + 2.0, 0.75, BLUE.lightened(0.15))
				rise = 2.0
				continue
		var unit := Rect2(spot - Vector2(0.6, 0.45), Vector2(1.2, 0.9)).intersection(inner)
		if unit.has_area():
			s.box(unit, y + 0.1, y + 0.65, color.darkened(0.3) if i % 2 == 0 else WHITE.darkened(0.1))
	return rise


static func _drum(s: Shape, at: Vector2, y0: float, y1: float, radius: float, color: Color) -> void:
	var sides := 8
	for i in sides:
		var a := Vector2.from_angle(TAU * i / sides) * radius + at
		var b := Vector2.from_angle(TAU * (i + 1) / sides) * radius + at
		var out := (a + b) * 0.5 - at
		s.quad(Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), color,
			Vector3(out.x, 0.0, out.y))
		s.tri(Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), Vector3(at.x, y1 + 0.2, at.y), color.lightened(0.12), Vector3.UP)


## The wall with the front door. A piece of a large building may not hold that door, so map_data.gd names the side.
static func _front_side(b: Dictionary) -> String:
	var side: String = b.get("front", "")
	if side == "":
		side = "s" if b["doors"].is_empty() else b["doors"][0]["side"]
	return side


## Sign and awning, only on the side of the front door.
static func _front(s: Shape, b: Dictionary, y: float, signs: Array) -> void:
	var kind: String = b["kind"]
	if kind != "store" and not SIGNS.has(kind) and not LOOKS.get(b.get("look", ""), {}).has("sign"):
		return
	var full := Rect2(b["full"])
	var side := _front_side(b)
	var out := Vector2(GEOM.OUTWARD[side])
	var along := Vector2(absf(out.y), absf(out.x))
	var run := full.size.x if along.x > 0.0 else full.size.y
	# centred on the wall, so that it does not stick out past a corner
	var at := full.get_center() + out * full.size * 0.5
	_sign(s, signs, kind, b["id"], at, side, run, y, b.get("look", ""))
	if kind == "store" or kind == "market":
		var color: Color = [RED, GREEN, BLUE, RUST, TEAL][pick(b["id"], 5, 5)]
		var n := maxi(2, roundi((run - 0.6) / 0.8))
		var step := (run - 0.6) / n
		for i in n:
			var a := at + along * (-(run - 0.6) * 0.5 + i * step)
			var c := a + along * step
			var shade := color if i % 2 == 0 else WHITE
			s.quad(Vector3(a.x + out.x * 0.15, y - 0.35, a.y + out.y * 0.15), Vector3(c.x + out.x * 0.15, y - 0.35, c.y + out.y * 0.15),
				Vector3(c.x + out.x * 1.3, y - 0.6, c.y + out.y * 1.3), Vector3(a.x + out.x * 1.3, y - 0.6, a.y + out.y * 1.3),
				shade, Vector3(out.x, 2.0, out.y))


## A board with a name, standing on the roof edge above `at` on the wall facing `side`.
static func _sign(s: Shape, signs: Array, kind: String, id: String, at: Vector2, side: String, run: float, y: float,
		look: String = "") -> void:
	var text: String = SHOP_SIGNS[pick(id, 6, SHOP_SIGNS.size())]
	var color: Color = [RED, BLUE, GREEN, MAROON, TEAL][pick(id, 7, 5)]
	if SIGNS.has(kind):
		text = SIGNS[kind][0]
		color = SIGNS[kind][1]
	var own: Array = LOOKS.get(look, {}).get("sign", [])
	if not own.is_empty():
		text = own[0]
		color = own[1]
	var out := Vector2(GEOM.OUTWARD[side])
	var across := side in ["n", "s"]  # the board runs along x
	var grow := 2.6 if kind == "mall" else 1.0
	var wide := minf(run - 0.6, (1.0 + text.length() * 0.42) * grow)
	var mid := at + out * (EAVE + 0.05)
	var half := Vector2(wide * 0.5, 0.09) if across else Vector2(0.09, wide * 0.5)
	s.box(Rect2(mid - half, half * 2.0), y - 0.15, y - 0.15 + 1.2 * grow, color)
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.outline_size = 0
	label.pixel_size = minf(0.0105 * grow, (wide - 0.3) / (text.length() * 40.0))
	label.modulate = Color.WHITE
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.position = Vector3(mid.x + out.x * 0.11, y - 0.15 + 0.6 * grow, mid.y + out.y * 0.11)
	label.double_sided = false
	label.rotation.y = atan2(out.x, out.y)
	signs.append(label)


# ---------------------------------------------------------------- yards

## Paths from the front doors and things beside the homes, for one chunk's plan, into `s`. Only where nothing of
## this chunk stands, and only inside the chunk (`area`). Returns what is solid: [{at: Vector2, yaw, size: Vector3}].
static func yards(s: Shape, plan: Dictionary, area: Rect2) -> Array:
	var solids: Array = []
	if plan.get("clean", false):  # the playtest world
		return solids
	var keep := _ways(plan)  # doors, gates and loot: nothing solid there
	var taken: Array = []  # Rect2
	var roads: Array = []
	for r in plan["roads"]:
		roads.append(Rect2(r))
	for r in plan["water"]:
		taken.append(Rect2(r))
	for w in plan["walls"]:
		taken.append(Rect2(Vector2(w[0]), Vector2(w[1] - w[0])).abs().grow(0.3))
	for b in plan["buildings"]:
		taken.append(Rect2(b["full"]).grow(0.2))
	for t in plan["trees"]:
		taken.append(Rect2(t - Vector2(0.6, 0.6), Vector2(1.2, 1.2)))
	taken.append_array(_trodden(plan))
	var buildings: Array = plan["buildings"].filter(func(b): return b["rect"] == b["full"] and not b["doors"].is_empty())
	# Camp shelters get the remains of a cooking fire instead of a path and yard things.
	for b in buildings:
		if b.get("look", "") in CAMP_LOOKS and pick(b["id"], 7, 3) > 0:
			var door: Dictionary = b["doors"][0]
			var side: Vector2 = {"n": Vector2(0, -1), "s": Vector2(0, 1), "w": Vector2(-1, 0), "e": Vector2(1, 0)}[door["side"]]
			var at := Vector2(door["pos"]) + side * 2.6 + Vector2(side.y, side.x) * 1.4
			var room := Rect2(at - Vector2(0.9, 0.9), Vector2(1.8, 1.8))
			if area.encloses(room) and not (taken + roads + keep).any(func(r): return r.intersects(room)):
				taken.append(room)
				_campfire(s, at, b["id"])
				solids.append(_solid(at, Vector2(1.4, 1.4), 0.5))
	buildings = buildings.filter(func(b): return not b.get("look", "") in CAMP_LOOKS)
	for b in buildings:
		var door: Dictionary = b["doors"][0]
		var out: Vector2 = {"n": Vector2(0, -1), "s": Vector2(0, 1), "w": Vector2(-1, 0), "e": Vector2(1, 0)}[door["side"]]
		var across := Vector2(out.y, out.x).abs()
		var at := Vector2(door["pos"])
		var wide := 1.2 if b["kind"] in HOMES else 2.4
		var color := CONCRETE if pick(b["id"], 8, 3) > 0 else Color(0.45, 0.36, 0.25)
		for i in 7:  # one metre at a time, as far as a road
			var tile := Rect2(at + out * i - across * wide * 0.5, Vector2.ZERO).expand(at + out * (i + 1) + across * wide * 0.5)
			var probe := tile.grow(-0.1)
			if not area.encloses(tile) or roads.any(func(r): return r.intersects(probe)) \
					or i > 0 and taken.any(func(r): return r.intersects(probe)):
				break
			s.box(tile, 0.0, 0.025 + pick(b["id"], 20, 6) * 0.002, color if i % 2 == 0 else color.darkened(0.08))
		taken.append(Rect2(at - across * wide, Vector2.ZERO).expand(at + out * 7.0 + across * wide))
	# Power poles beside some gates, and wires between those of one chunk.
	var poles: Array = []
	for p in plan["posts"]:
		var at := Vector2(p)
		for q in plan["posts"]:  # away from the other end of its gate
			if q != p and Vector2(p).distance_to(Vector2(q)) <= 2.1:
				at += (Vector2(p) - Vector2(q)).normalized() * 0.6
				break
		if area.has_point(at) and at != Vector2(p) and pick("%d,%d" % [p.x, p.y], 30, 9) == 0 \
				and not (roads + taken).any(func(r): return r.has_point(at)):
			s.box(Rect2(at - Vector2(0.14, 0.14), Vector2(0.28, 0.28)), 0.0, 6.4, CONCRETE)
			s.box(Rect2(at - Vector2(0.75, 0.06), Vector2(1.5, 0.12)), 6.0, 6.12, WOOD)
			solids.append(_solid(at, Vector2(0.28, 0.28), 6.4))
			poles.append(at)
			taken.append(Rect2(at - Vector2(0.3, 0.3), Vector2(0.6, 0.6)))
	poles.sort()
	for i in poles.size() - 1:
		var a: Vector2 = poles[i]
		var b: Vector2 = poles[i + 1]
		if a.distance_to(b) > 30.0:
			continue
		var side := (b - a).normalized().orthogonal() * 0.015
		for high: float in [5.7, 6.1]:
			s.quad(Vector3(a.x - side.x, high, a.y - side.y), Vector3(b.x - side.x, high, b.y - side.y),
				Vector3(b.x + side.x, high, b.y + side.y), Vector3(a.x + side.x, high, a.y + side.y),
				Color(0.07, 0.07, 0.07), Vector3.UP)
	taken.append_array(roads)
	for b in plan["buildings"]:  # and the step out of every door, not only the one with the path
		for d in b["doors"]:
			var out: Vector2 = {"n": Vector2(0, -1), "s": Vector2(0, 1), "w": Vector2(-1, 0), "e": Vector2(1, 0)}[d["side"]]
			var across := Vector2(out.y, out.x).abs() * 0.6
			taken.append(Rect2(Vector2(d["pos"]) - across, Vector2.ZERO).expand(Vector2(d["pos"]) + out * 2.5 + across))
	for b in buildings:
		if not b["kind"] in HOMES:
			continue
		var full := Rect2(b["full"])
		var placed := 0
		for i in 10:
			if placed >= 4:
				break
			var side := pick(b["id"], 100 + i, 4)
			var t := 0.12 + pick(b["id"], 120 + i, 77) / 100.0
			var at: Vector2 = [Vector2(full.position.x + full.size.x * t, full.position.y - 1.3),
				Vector2(full.position.x + full.size.x * t, full.end.y + 1.3),
				Vector2(full.position.x - 1.3, full.position.y + full.size.y * t),
				Vector2(full.end.x + 1.3, full.position.y + full.size.y * t)][side]
			var item := pick(b["id"], 140 + i, 4)
			var along_x := side < 2
			var half := Vector2(0.8, 0.8)
			if item == 1 or item == 3:  # long things lie along the wall
				half = Vector2(1.5, 0.5) if along_x else Vector2(0.5, 1.5)
			var room := Rect2(at - half, half * 2.0)
			if not area.encloses(room) or (taken + keep).any(func(r): return r.intersects(room)):
				continue
			taken.append(room)
			placed += 1
			match item:
				0:
					_tank(s, at, b["id"])
					solids.append(_solid(at, Vector2(1.4, 1.4), 1.7))
				1:
					_laundry(s, at, half, b["id"] + str(i))
					solids.append(_solid(at, Vector2(2.9, 0.2) if along_x else Vector2(0.2, 2.9), 1.0))
				2:
					for p in _plants(s, at, b["id"] + str(i)):
						solids.append(_solid(p, Vector2(0.36, 0.36), 0.6))
				3:
					_bench(s, at, along_x)
					solids.append(_solid(at, Vector2(1.8, 0.5) if along_x else Vector2(0.5, 1.8), 0.55))
	return solids


## Where people and carts go on a mountain map, and the rice fields: nothing is set down there.
static func _trodden(plan: Dictionary) -> Array:
	var out: Array = []
	for r in plan.get("paddy", []):
		out.append(Rect2(r[0]))
	for key in ["trails", "tracks"]:
		for r in plan.get(key, []):
			out.append(Rect2(r))
	return out


## A solid box of `size` on the ground, its middle at `at`.
static func _solid(at: Vector2, size: Vector2, high: float) -> Dictionary:
	return {"at": at, "yaw": 0.0, "size": Vector3(size.x, high, size.y)}


## The ground in front of doors, in gates and at loot and parked vehicles.
static func _ways(plan: Dictionary) -> Array:
	var out: Array = []
	for b in plan["buildings"]:
		for d in b["doors"]:
			out.append(Rect2(Vector2(d["pos"]) - Vector2(1.5, 1.5), Vector2(3, 3)))
	for p in plan["posts"]:
		out.append(Rect2(Vector2(p) - Vector2(2, 2), Vector2(4, 4)))
	for c in plan["containers"]:
		out.append(Rect2(c["pos"] - Vector2(1.2, 1.2), Vector2(2.4, 2.4)))
	for v in plan["vehicles"]:
		out.append(Rect2(Vector2(v["pos"].x, v["pos"].z) - Vector2(4, 4), Vector2(8, 8)))
	return out


## A dead fire: a ring of stones, ash, two charred logs and a pot on some.
static func _campfire(s: Shape, at: Vector2, id: String) -> void:
	s.box(Rect2(at - Vector2(0.45, 0.45), Vector2(0.9, 0.9)), 0.0, 0.05, Color(0.3, 0.29, 0.28))
	for i in 7:
		var p := at + Vector2.from_angle(TAU * i / 7.0) * 0.6
		s.box(Rect2(p - Vector2(0.14, 0.14), Vector2(0.28, 0.28)), 0.0, 0.18, CONCRETE.darkened(0.1 * (i % 3)))
	s.box(Rect2(at - Vector2(0.45, 0.08), Vector2(0.9, 0.16)), 0.05, 0.19, Color(0.1, 0.08, 0.07))
	s.box(Rect2(at - Vector2(0.08, 0.4), Vector2(0.16, 0.8)), 0.05, 0.17, Color(0.16, 0.1, 0.07))
	if pick(id, 11, 2) == 0:
		_drum(s, at, 0.19, 0.45, 0.2, Color(0.2, 0.2, 0.22))


static func _tank(s: Shape, at: Vector2, id: String) -> void:
	s.box(Rect2(at - Vector2(0.7, 0.7), Vector2(1.4, 1.4)), 0.0, 0.2, CONCRETE)
	_drum(s, at, 0.2, 1.5, 0.6, [BLUE.lightened(0.1), GREY.lightened(0.2), GREEN][pick(id, 9, 3)])


static func _laundry(s: Shape, at: Vector2, half: Vector2, id: String) -> void:
	var along := Vector2(1, 0) if half.x > half.y else Vector2(0, 1)
	for end in [-1.4, 1.4]:
		s.box(Rect2(at + along * end - Vector2(0.07, 0.07), Vector2(0.14, 0.14)), 0.0, 1.7, WOOD)
	var line := Rect2(at - along * 1.4, Vector2.ZERO).expand(at + along * 1.4).grow(0.03)
	s.box(line, 1.62, 1.68, WHITE)
	for i in 4:
		var c: Color = [WHITE, RED, BLUE, Color(0.9, 0.8, 0.3), TEAL][pick(id, i, 5)]
		var from := at + along * (-1.2 + i * 0.65)
		var cloth := Rect2(from, Vector2.ZERO).expand(from + along * 0.45).grow(0.03)
		s.box(cloth, 1.0 + pick(id, 10 + i, 3) * 0.1, 1.62, c)


## Returns where the pots stand.
static func _plants(s: Shape, at: Vector2, id: String) -> Array:
	var pots: Array = []
	for i in 3:
		var p := at + Vector2(pick(id, i, 11) - 5, pick(id, 5 + i, 11) - 5) * 0.1
		s.box(Rect2(p - Vector2(0.18, 0.18), Vector2(0.36, 0.36)), 0.0, 0.35, Color(0.65, 0.32, 0.2))
		var leaf: Color = [Color(0.25, 0.5, 0.2), Color(0.4, 0.58, 0.22), Color(0.75, 0.25, 0.4)][pick(id, 8 + i, 3)]
		_blob(s, Vector3(p.x, 0.6, p.y), Vector3(0.35, 0.35, 0.35), leaf)
		pots.append(p)
	return pots


static func _bench(s: Shape, at: Vector2, along_x: bool) -> void:
	var seat := Vector2(1.8, 0.5) if along_x else Vector2(0.5, 1.8)
	var r := Rect2(at - seat * 0.5, seat)
	s.box(r, 0.4, 0.52, WOOD.lightened(0.2))
	var leg := Vector2(0.15, 0.5) if along_x else Vector2(0.5, 0.15)
	s.box(Rect2(r.position, leg), 0.0, 0.4, WOOD)
	s.box(Rect2(r.end - leg, leg), 0.0, 0.4, WOOD)


# ---------------------------------------------------------------- trees

## A six-pointed lump of leaves.
static func _blob(s: Shape, c: Vector3, size: Vector3, color: Color) -> void:
	var ring: Array = []
	for i in 6:
		var v := Vector2.from_angle(TAU * i / 6.0)
		ring.append(c + Vector3(v.x * size.x, 0.0, v.y * size.z))
	for i in 6:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 6]
		var out := (a + b) * 0.5 - c
		var shade := color if i % 2 == 0 else color.darkened(0.08)
		s.tri(a, b, c + Vector3(0, size.y, 0), shade.lightened(0.08), out + Vector3.UP)
		s.tri(a, b, c - Vector3(0, size.y * 0.7, 0), shade.darkened(0.2), out + Vector3.DOWN)


static func _cone(s: Shape, at: Vector3, radius: float, height: float, color: Color) -> void:
	for i in 6:
		var a := Vector2.from_angle(TAU * i / 6.0) * radius
		var b := Vector2.from_angle(TAU * (i + 1) / 6.0) * radius
		var out := (a + b) * 0.5
		s.tri(at + Vector3(a.x, 0, a.y), at + Vector3(b.x, 0, b.y), at + Vector3(0, height, 0),
			color if i % 2 == 0 else color.darkened(0.08), Vector3(out.x, 0.5, out.y))


## `forest` -1 is the lowland mix. On a mountain map it is the chunk's floor (0 open, 1 woodlot, 2 deep pine forest):
## pines and broadleaf trees, no coconuts.
static func tree(s: Shape, p: Vector2, forest: int = -1) -> void:
	var key := "%.1f,%.1f" % [p.x, p.y]
	var base := Vector3(p.x, 0.0, p.y)
	var size := 0.85 + pick(key, 1, 50) / 100.0
	var kind: int = [0, 1, 1, 2, 2, 3, 4, 4][pick(key, 2, 8)]
	if forest >= 0:
		var mix: Array = [[0, 1, 1, 1, 3, 4], [0, 0, 0, 1, 1, 1, 1, 4], [0, 0, 0, 0, 0, 0, 0, 1]][forest]
		kind = mix[pick(key, 2, mix.size())]
		if forest == 2:
			size *= 1.12
	var trunk := func(top: Vector3, thick: float) -> void:
		for i in 5:
			var a := Vector2.from_angle(TAU * i / 5.0)
			var b := Vector2.from_angle(TAU * (i + 1) / 5.0)
			var out := (a + b) * 0.5
			s.quad(base + Vector3(a.x, 0, a.y) * thick, base + Vector3(b.x, 0, b.y) * thick,
				top + Vector3(b.x, 0, b.y) * thick * 0.6, top + Vector3(a.x, 0, a.y) * thick * 0.6,
				WOOD, Vector3(out.x, 0, out.y))
	match kind:
		4:  # dead: a bare trunk and branches
			var crown := base + Vector3(0, 2.2 * size, 0)
			trunk.call(crown + Vector3(0, 0.8 * size, 0), 0.24)
			for i in 5:
				var v := Vector2.from_angle(TAU * i / 5.0 + pick(key, 7, 60) * 0.1)
				var from := base + Vector3(0, (1.9 + i * 0.26) * size, 0)
				var tip := from + Vector3(v.x, 0.55 + pick(key, 8 + i, 6) * 0.1, v.y) * size
				var side := Vector3(-v.y, 0, v.x) * 0.09
				s.tri(from + side, from - side, tip, WOOD.darkened(0.2), Vector3(v.x, 1, v.y))
				s.tri(from + Vector3(0, 0.15, 0), from - Vector3(0, 0.05, 0), tip, WOOD.darkened(0.35), Vector3(-v.y, 0, v.x))
		0:  # pine
			trunk.call(base + Vector3(0, 1.3 * size, 0), 0.2)
			_cone(s, base + Vector3(0, 1.0 * size, 0), 1.1 * size, 1.7 * size, Color(0.15, 0.26, 0.17))
			_cone(s, base + Vector3(0, 2.0 * size, 0), 0.8 * size, 1.6 * size, Color(0.2, 0.3, 0.18))
		1:  # mango: a wide round crown
			trunk.call(base + Vector3(0, 1.6 * size, 0), 0.25)
			var leaf := Color(0.22, 0.3, 0.14).lerp(Color(0.45, 0.36, 0.15), pick(key, 3, 100) / 100.0)
			_blob(s, base + Vector3(0, 2.3 * size, 0), Vector3(1.5, 1.1, 1.5) * size, leaf)
			_blob(s, base + Vector3(0.7, 2.8, 0.2) * size, Vector3(0.9, 0.8, 0.9) * size, leaf.lightened(0.07))
		2:  # coconut
			var lean := Vector2.from_angle(pick(key, 4, 63) * 0.1) * 0.8
			var top := base + Vector3(lean.x, 4.0 * size, lean.y)
			trunk.call(top, 0.2)
			for i in 7:
				var v := Vector2.from_angle(TAU * i / 7.0 + pick(key, 5, 10) * 0.1)
				var way := Vector3(v.x, 0, v.y) * size
				var side := Vector3(-v.y, 0, v.x) * 0.38 * size
				var knee := top + way * 1.1 + Vector3(0, 0.35, 0)
				var tip := top + way * 2.1 - Vector3(0, 0.45, 0)
				var green := Color(0.34, 0.4, 0.17) if i % 2 == 0 else Color(0.55, 0.45, 0.2)
				s.tri(top, knee + side, knee - side, green, Vector3.UP)
				s.tri(knee + side, tip, knee - side, green, Vector3.UP)
			_blob(s, top - Vector3(0, 0.15, 0), Vector3(0.3, 0.3, 0.3), Color(0.45, 0.35, 0.12))
		3:  # banana clump
			var leaf := Color(0.45, 0.47, 0.2)
			for i in 5:
				var v := Vector2.from_angle(TAU * i / 5.0 + pick(key, 6, 10) * 0.1)
				var way := Vector3(v.x, 0, v.y) * size
				var side := Vector3(-v.y, 0, v.x) * 0.3 * size
				var from := base + Vector3(0, 0.9 * size, 0)
				var knee := from + way * 0.6 + Vector3(0, 0.8 * size, 0)
				var tip := from + way * 1.25 + Vector3(0, 0.45 * size, 0)
				s.quad(from, knee + side, tip, knee - side, leaf if i % 2 == 0 else leaf.darkened(0.12), Vector3.UP)
			trunk.call(base + Vector3(0, 1.0 * size, 0), 0.18)


# ---------------------------------------------------------------- ruin

const WRECK_OUT: Array[float] = [1.1, 0.7, 0.3]  # metres past the last of the road that a wreck's middle may lie


## What the outbreak left in one chunk: wrecked cars at the roadsides, rubbish, blood, rubble and tall weeds. All of it
## goes into `s` and follows from the chunk's cell, so every peer sees the same. Returns what is solid (wrecks, rubbish
## bags, tyres and drums): [{at: Vector2, yaw: float, size: Vector3}]. `yard` is what yards() set down: no rubbish in it.
static func ruin(s: Shape, plan: Dictionary, area: Rect2, yard: Array = []) -> Array:
	if plan.get("clean", false):  # the playtest world: no wrecks, rubbish, blood or weeds
		return []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("ruin/%d,%d" % [area.position.x, area.position.y])
	var roads: Array = plan["roads"].map(func(r): return Rect2(r))
	var built: Array = []  # Rect2 nothing stands on
	for r in plan["water"]:
		built.append(Rect2(r))
	for b in plan["buildings"]:
		built.append(Rect2(b["full"]).grow(0.3))
	built.append_array(_trodden(plan))
	# Far from any road or house in the mountains, nothing was left behind.
	var wild: bool = plan.get("theme", "") == "mountain" and plan["buildings"].is_empty() and plan["roads"].is_empty()
	var keep: Array = built.duplicate()  # also what a wreck must leave free
	for b in plan["buildings"]:
		for d in b["doors"]:
			keep.append(Rect2(Vector2(d["pos"]) - Vector2(3, 3), Vector2(6, 6)))
	for t in plan["trees"]:
		keep.append(Rect2(t - Vector2(0.6, 0.6), Vector2(1.2, 1.2)))
	for w in plan["walls"]:
		keep.append(Rect2(Vector2(w[0]), Vector2(w[1] - w[0])).abs().grow(0.4))
	for c in plan["containers"]:
		keep.append(Rect2(c["pos"] - Vector2(1.5, 1.5), Vector2(3, 3)))
	for v in plan["vehicles"]:
		keep.append(Rect2(Vector2(v["pos"].x, v["pos"].z) - Vector2(4, 4), Vector2(8, 8)))
	for y in yard:  # no wreck in a tent or through a barrier
		if y.get("zone", false):
			var reach := Vector2.ONE * maxf(y["size"].x, y["size"].z)
			keep.append(Rect2(y["at"] - reach * 0.5, reach))
	# A road can be hundreds of small rects: look points up in a grid of 1 m cells instead (1 road, 2 built on).
	var side := int(area.size.x)
	var cells := PackedByteArray()
	cells.resize(side * side)
	_mark(cells, area, roads, 1)
	_mark(cells, area, built, 2)
	var at_cell := func(p: Vector2) -> int:
		if not area.has_point(p):
			return 0
		var c := Vector2i((p - area.position).floor())
		return cells[c.y * side + c.x]
	var on_road := func(p: Vector2) -> bool: return at_cell.call(p) & 1 != 0
	var free := func(p: Vector2) -> bool: return area.has_point(p) and at_cell.call(p) & 2 == 0

	var wrecks: Array = []
	if not roads.is_empty():
		var most: int = [0, 0, 1, 1, 1, 2][rng.randi() % 6]
		for attempt in 12:
			if wrecks.size() >= most:
				break
			var r: Rect2 = roads[rng.randi() % roads.size()]
			var p := r.position + Vector2(rng.randf(), rng.randf()) * r.size
			if not area.grow(-4.0).has_point(p) or not on_road.call(p):
				continue
			# The road runs the way one can go furthest; the wreck was pushed to its edge.
			var along := Vector2.RIGHT
			var best := -1
			for k in 8:
				var dir := Vector2.from_angle(PI * k / 8.0)
				var n := 0
				for i in range(1, 9):
					n += int(on_road.call(p + dir * i)) + int(on_road.call(p - dir * i))
				if n > best:
					best = n
					along = dir
			var across := along.orthogonal() * (1.0 if rng.randf() < 0.5 else -1.0)
			var edge := p
			for i in 24:
				if not on_road.call(edge + across * 0.5):
					break
				edge += across * 0.5
			var yaw := -along.angle() + rng.randf_range(-0.2, 0.2)
			# As far off the road as there is room for, so that it can be driven past.
			var at := Vector2.INF
			for out: float in WRECK_OUT:
				var spot := edge + across * out
				var room := Rect2(spot - Vector2(2.3, 2.3), Vector2(4.6, 4.6))
				# Its middle line is off the road from end to end: never one left across a junction.
				if [-1.8, 0.0, 1.8].any(func(d): return on_road.call(spot + along * d)):
					continue
				if area.encloses(room) and not keep.any(func(k): return k.intersects(room)) \
						and not wrecks.any(func(w): return w["at"].distance_to(spot) < 7.0):
					at = spot
					break
			if at == Vector2.INF:
				continue
			_wreck(s, at, yaw, rng)
			wrecks.append({"at": at, "yaw": yaw, "size": Vector3(4.0, 1.3, 2.1), "wreck": true})
	for w in wrecks:
		_mark(cells, area, [Rect2(w["at"] - Vector2(2, 2), Vector2(4, 4))], 2)

	for i in (0 if wild and plan.get("forest", 0) > 0 else 260):  # overgrown: clumps of dry grass, thick against walls
		var p := area.position + Vector2(rng.randf(), rng.randf()) * area.size
		if i < 110 and not plan["buildings"].is_empty():
			var full := Rect2(plan["buildings"][rng.randi() % plan["buildings"].size()]["full"]).grow(0.55)
			var t := rng.randf()
			p = [Vector2(lerpf(full.position.x, full.end.x, t), full.position.y),
				Vector2(lerpf(full.position.x, full.end.x, t), full.end.y),
				Vector2(full.position.x, lerpf(full.position.y, full.end.y, t)),
				Vector2(full.end.x, lerpf(full.position.y, full.end.y, t))][rng.randi() % 4]
		if free.call(p) and not on_road.call(p):
			_tuft(s, p, rng)
	# Bags, tyres and drums are solid: never on a road, a door, a gate or loot.
	var clear: Array = keep + _ways(plan)
	for y in yard:
		var size := Vector2(y["size"].x, y["size"].z)
		clear.append(Rect2(y["at"] - size * 0.5, size).grow(0.1))
	var fits := func(room: Rect2) -> bool:
		return area.encloses(room) and not clear.any(func(r): return r.intersects(room)) \
				and not roads.any(func(r): return r.intersects(room)) \
				and not wrecks.any(func(w): return room.grow(2.3).has_point(w["at"]))
	var solids: Array = []
	for i in (0 if wild else 16):  # rubbish: papers, bags, planks, rubble, tyres
		var p := area.position + Vector2(rng.randf(), rng.randf()) * area.size
		if i < 8 and not roads.is_empty():
			var r: Rect2 = roads[rng.randi() % roads.size()]
			p = r.position + Vector2(rng.randf(), rng.randf()) * r.size + Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5))
		if free.call(p):
			var heap := _junk(s, p, rng, on_road.call(p), fits)
			for h in heap:  # the next heap does not go into this one
				var size := Vector2(h["size"].x, h["size"].z)
				clear.append(Rect2(h["at"] - size * 0.5, size))
			solids.append_array(heap)
	for i in (0 if wild else 4):  # blood on the ground
		var p := area.position + Vector2(rng.randf(), rng.randf()) * area.size
		if i < 2 and not roads.is_empty():
			var r: Rect2 = roads[rng.randi() % roads.size()]
			p = r.position + Vector2(rng.randf(), rng.randf()) * r.size
		if free.call(p):
			_blood(s, p, 0.040 + i * 0.002, rng)  # no two in one plane
	for b in plan["buildings"]:
		for d in b["doors"]:
			if rng.randf() < 0.45 and area.has_point(Vector2(d["pos"])):
				var out: Vector2 = {"n": Vector2(0, -1), "s": Vector2(0, 1), "w": Vector2(-1, 0), "e": Vector2(1, 0)}[d["side"]]
				_blood(s, Vector2(d["pos"]) + out * rng.randf_range(0.7, 1.8), 0.05, rng)
				_blood(s, Vector2(d["pos"]) - out * rng.randf_range(0.8, 1.6), 0.032, rng)  # and inside
	return wrecks + solids


static func _mark(cells: PackedByteArray, area: Rect2, rects: Array, bit: int) -> void:
	var side := int(area.size.x)
	for r: Rect2 in rects:
		var part := area.intersection(r)
		for z in range(floori(part.position.y - area.position.y), ceili(part.end.y - area.position.y)):
			for x in range(floori(part.position.x - area.position.x), ceili(part.end.x - area.position.x)):
				cells[z * side + x] |= bit


## A box turned by `yaw` about the up axis, its middle at `at` + `off` (in its own axes).
static func _turned(s: Shape, at: Vector2, yaw: float, off: Vector2, size: Vector2, y0: float, y1: float,
		color: Color, lean: float = 0.0) -> void:
	var x := Vector3(cos(yaw), 0, -sin(yaw))
	var z := Vector3(sin(yaw), 0, cos(yaw))
	var mid := Vector3(at.x, 0, at.y) + x * off.x + z * off.y
	var hx := x * size.x * 0.5
	var hz := z * size.y * 0.5
	var low: Array = [mid - hx - hz, mid + hx - hz, mid + hx + hz, mid - hx + hz]
	var high: Array = []
	for i in 4:
		var p: Vector3 = low[i]
		low[i] = p + Vector3(0, y0 + (lean if i == 1 or i == 2 else 0.0), 0)
		high.append(p + Vector3(0, y1 + (lean if i == 1 or i == 2 else 0.0), 0))
	s.quad(high[0], high[1], high[2], high[3], color, Vector3.UP)
	for i in 4:
		var j := (i + 1) % 4
		var out: Vector3 = [-z, x, z, -x][i]
		s.quad(low[i], low[j], high[j], high[i], color.darkened(0.1 if i % 2 == 0 else 0.22), out)


static func _wreck(s: Shape, at: Vector2, yaw: float, rng: RandomNumberGenerator) -> void:
	# Only rust, primer and soot: a car with bright paint and glass is one that drives.
	var paint: Color = [RUST, RUST.darkened(0.25), RUST.darkened(0.45), Color(0.3, 0.27, 0.24)][rng.randi() % 4]
	var burnt := rng.randf() < 0.4
	if burnt:
		paint = Color(0.13, 0.11, 0.1)
		_turned(s, at, yaw, Vector2.ZERO, Vector2(5.0, 3.0), 0.0, 0.03, Color(0.1, 0.09, 0.08))
	_turned(s, at, yaw, Vector2.ZERO, Vector2(4.0, 1.8), 0.15, 0.7, paint)  # down on its rims
	_turned(s, at, yaw, Vector2(-0.35, 0), Vector2(1.8, 1.5), 0.7, 0.72, Color(0.05, 0.04, 0.04))  # the gutted inside
	_turned(s, at, yaw, Vector2(-0.6, 0.15), Vector2(1.1, 1.5), 1.05, 1.14, paint.darkened(0.15))  # what is left of the roof
	for end in [-1.0, 0.9]:  # pillars
		_turned(s, at, yaw, Vector2(end, 0), Vector2(0.14, 1.7), 0.7, 1.05 if end < 0.0 else 0.9, paint)
	_turned(s, at, yaw, Vector2(1.55, 0.1), Vector2(1.0, 1.6), 0.71, 0.77, paint.darkened(0.35), rng.randf_range(0.2, 0.6))  # open bonnet
	for i in 4:
		if rng.randf() < 0.45:  # most wheels are gone
			_turned(s, at, yaw, Vector2(-1.35 if i < 2 else 1.35, -0.9 if i % 2 == 0 else 0.9), Vector2(0.7, 0.28),
				0.0, 0.6, Color(0.07, 0.07, 0.07))
	for i in 3:  # rust
		_turned(s, at, yaw, Vector2(rng.randf_range(-1.6, 1.6), 0), Vector2(rng.randf_range(0.3, 0.8), 1.84), 0.3,
			rng.randf_range(0.45, 0.75), RUST.darkened(0.3))
	# what fell off, and a door hanging open
	_turned(s, at, yaw + 0.9, Vector2(0.4, 1.6), Vector2(1.0, 0.7), 0.0, 0.05, paint.darkened(0.1))
	for i in 6:
		var p := at + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.8, 3.0)
		_turned(s, p, rng.randf() * TAU, Vector2.ZERO, Vector2(rng.randf_range(0.15, 0.5), 0.2), 0.0, 0.08, paint.darkened(0.3))


static func _tuft(s: Shape, p: Vector2, rng: RandomNumberGenerator) -> void:
	var color: Color = [Color(0.55, 0.48, 0.24), Color(0.44, 0.42, 0.2), Color(0.3, 0.34, 0.15), Color(0.62, 0.52, 0.3)][rng.randi() % 4]
	var high := rng.randf_range(0.25, 0.65)
	var turn := rng.randf() * TAU
	for i in 5:
		var v := Vector2.from_angle(turn + TAU * i / 5.0)
		var base := Vector3(p.x + v.x * 0.14, 0, p.y + v.y * 0.14)
		var side := Vector3(-v.y, 0, v.x) * 0.07
		var tip := base + Vector3(v.x * 0.25, high * (0.7 + 0.15 * (i % 3)), v.y * 0.25)
		s.tri(base - side, base + side, tip, color if i % 2 == 0 else color.darkened(0.15), Vector3(1, 0.6, 1))


## Returns what of it is solid. `fits` says whether a solid thing may stand on a rect.
static func _junk(s: Shape, p: Vector2, rng: RandomNumberGenerator, on_road: bool, fits: Callable) -> Array:
	var solids: Array = []
	var yaw := rng.randf() * TAU
	var kind := rng.randi() % 5
	if on_road and (kind == 1 or kind == 4):  # only flat things lie on a road
		kind = [0, 2, 3][rng.randi() % 3]
	match kind:
		0:  # papers
			for i in 6:
				var at := p + Vector2(rng.randf_range(-1.2, 1.2), rng.randf_range(-1.2, 1.2))
				_turned(s, at, rng.randf() * TAU, Vector2.ZERO, Vector2(0.3, 0.22), 0.0, 0.045 + i * 0.002,
					Color(0.68, 0.65, 0.55) if i % 3 else Color(0.5, 0.25, 0.2))
		1:  # rubbish bags
			if not fits.call(Rect2(p - Vector2(0.7, 0.7), Vector2(1.4, 1.4))):
				return solids
			solids.append(_solid(p, Vector2(1.1, 1.1), 0.6))
			for i in 3:
				var at := p + Vector2.from_angle(yaw + i * 2.1) * 0.35
				_blob(s, Vector3(at.x, 0.2, at.y), Vector3(0.35, 0.3, 0.35), Color(0.09, 0.09, 0.1) if i else Color(0.16, 0.2, 0.22))
		2:  # broken planks
			for i in 4:  # a dropped stack, lying much the same way: crossed at one point they read as a star
				var at := p + Vector2.from_angle(yaw) * rng.randf_range(-0.5, 0.5)
				_turned(s, at, -yaw + rng.randf_range(-0.25, 0.25), Vector2(0, (i - 1.5) * 0.27),
					Vector2(rng.randf_range(0.6, 1.3), 0.13), 0.0, 0.05 + i * 0.004, WOOD.lerp(GRIME, rng.randf()))
		3:  # rubble
			for i in 9:
				var at := p + Vector2.from_angle(rng.randf() * TAU) * rng.randf() * 0.9
				var big := rng.randf_range(0.12, 0.4)
				_turned(s, at, rng.randf() * TAU, Vector2.ZERO, Vector2(big, big * 0.8), 0.0, minf(big * 0.6, 0.06) + i * 0.002,
					CONCRETE.lerp(GRIME, rng.randf()))
		4:  # a tyre and a fallen drum
			if fits.call(Rect2(p - Vector2(0.42, 0.42), Vector2(0.84, 0.84))):
				_drum(s, p, 0.0, 0.25, 0.42, Color(0.08, 0.08, 0.08))
				_drum(s, p, 0.25, 0.27, 0.2, Color(0.2, 0.18, 0.15))
				solids.append(_solid(p, Vector2(0.8, 0.8), 0.5))
			var drum := p + Vector2.from_angle(yaw)
			if fits.call(Rect2(drum - Vector2(0.32, 0.32), Vector2(0.64, 0.64))):
				_drum(s, drum, 0.0, 0.8, 0.32, RUST.darkened(0.15))
				solids.append(_solid(drum, Vector2(0.6, 0.6), 0.8))
	return solids


## A ragged dark stain at height y, sometimes with a smear that leads away.
static func _blood(s: Shape, p: Vector2, y: float, rng: RandomNumberGenerator) -> void:
	var centre := Vector3(p.x, y, p.y)
	var size := rng.randf_range(0.25, 0.55)
	var ring: Array = []
	var turn := rng.randf() * TAU
	for i in 18:  # a round pool with a wavy edge: few long sides read as a cut-out shape
		var reach := size * (1.0 + 0.22 * sin(i * TAU * 2.0 / 18.0 + turn) + rng.randf_range(-0.1, 0.1))
		var v := Vector2.from_angle(TAU * i / 18.0) * reach
		ring.append(centre + Vector3(v.x, 0, v.y))
	for i in 18:
		s.tri(centre, ring[i], ring[(i + 1) % 18], BLOOD, Vector3.UP)
	for i in 7:  # drops around it
		var at := p + Vector2.from_angle(rng.randf() * TAU) * size * rng.randf_range(1.3, 2.2)
		var drop := rng.randf_range(0.04, 0.11)
		_turned(s, at, rng.randf() * TAU, Vector2.ZERO, Vector2(drop, drop * 0.7), y - 0.01, y, BLOOD)
	var way := Vector2.from_angle(rng.randf() * TAU)
	for i in rng.randi() % 7:
		var at := p + way * (size + i * 0.4) + way.orthogonal() * rng.randf_range(-0.2, 0.2)
		_turned(s, at, -way.angle(), Vector2.ZERO, Vector2(0.3, 0.2 - i * 0.02), y - 0.01, y + 0.001, BLOOD.darkened(0.2))
