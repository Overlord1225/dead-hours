extends Control
## The character model on a screen. The Gear tab shows it dressed, holding its weapon, and turns it by a drag.
## The Status tab shows it as a plain body whose parts are coloured by their wounds and picked by a tap or click.

signal tapped(part: String)

const CharData := preload("res://scripts/character_data.gd")
const UI := preload("res://scripts/ui.gd")
const ModelScript := preload("res://scripts/character_model.gd")

const PLAIN := {"gender": "male", "hair_style": "bald", "top_style": "tshirt", "legs_style": "trousers", "shoes": "shoes"}
const PARTS := ["head", "torso", "arms", "legs"]
const TAP_SLACK := 12.0  # pixels a finger may move and still be a tap
const PICK_REACH := 40.0  # a tap this near a part counts for it
const PICKED_LINE := UI.YELLOW
const BANDAGE := UI.BONE

var turnable := false
var plain := false

var _port: SubViewport
var _cam: Camera3D
var _model: Node3D
var _extras: Array[Node] = []  # bandages, the hat and the weapon
var _paint := {}  # part -> {"mat": StandardMaterial3D, "color": Color, "pulse": bool}
var _from := Vector2.ZERO
var _down := false
var _moved := false
var _t := 0.0


func _init(is_plain := false, can_turn := false) -> void:
	plain = is_plain
	turnable = can_turn


func _ready() -> void:
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	_port = SubViewport.new()
	_port.own_world_3d = true
	_port.transparent_bg = true
	_port.msaa_3d = Viewport.MSAA_4X
	_port.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	holder.add_child(_port)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.68)
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	_port.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.6, 0.5, 0)
	sun.light_energy = 0.85
	_port.add_child(sun)
	_cam = Camera3D.new()
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = 1.96
	_cam.position = Vector3(0, 0.92, 4)
	_port.add_child(_cam)
	_model = ModelScript.new()
	_port.add_child(_model)
	_model.setup(Color("#3d5a80"), Color("#2f4a7a"))
	if plain:
		_model.dress(CharData.sanitize(PLAIN))
	else:
		_model.rotation.y = 0.45
	_model._arm_l.rotation.z = -0.13
	_model._arm_r.rotation.z = 0.13


func turn() -> float:
	return _model.rotation.y


func _meshes(part: String) -> Array:
	match part:
		"head": return [_model._head]
		"torso": return [_model._torso]
		"arms": return _model._arm_meshes
	return _model._leg_meshes


# ---------------------------------------------------------------- dressed

## Shows a whole look, with the hat and the weapon in hand (stand-ins: the model has no meshes of its own for them).
func dress(look: Dictionary, hat: String, weapon: String) -> void:
	_model.dress(CharData.sanitize(look))
	_clear_extras()
	if hat != "":
		var color := Color(str(ItemDB.info(hat).get("color", "#a83232")))
		var dome := SphereMesh.new()
		dome.radius = 0.130
		dome.height = 0.130
		dome.is_hemisphere = true
		_solid(_model, dome, Vector3(0, 1.725, -0.008), color).scale = Vector3(1, 1.1, 1.1)
		_solid(_model, _cylinder(0.134, 0.134, 0.035), Vector3(0, 1.728, -0.008), color.darkened(0.3)).scale.z = 1.1
	if weapon != "":
		_hold(weapon)


func _hold(id: String) -> void:
	var info: Dictionary = ItemDB.info(id)
	var color := Color(str(info.get("color", "#7d8590")))
	var grip := Node3D.new()
	grip.position = Vector3(0.03, -0.55, 0.07)
	grip.rotation = Vector3(2.2, 0, 0)  # down and forward, so that it stays in a narrow view
	_model._arm_r.add_child(grip)
	_extras.append(grip)
	match str(info.get("class", "")):
		"blunt":
			_solid(grip, _cylinder(0.04, 0.018, 0.72), Vector3(0, 0.28, 0), color)
		"blade", "sword":
			var length: float = {"knife": 0.22, "axe": 0.62, "machete": 0.5, "sword": 0.75}.get(id, 0.4)
			_solid(grip, _cylinder(0.018, 0.018, 0.16), Vector3(0, 0.02, 0), Color("#4a3320"))
			var blade := BoxMesh.new()
			blade.size = Vector3(0.012, length, 0.05)
			_solid(grip, blade, Vector3(0, 0.1 + length * 0.5, 0), color)
			if id == "axe":
				var head := BoxMesh.new()
				head.size = Vector3(0.03, 0.14, 0.18)
				_solid(grip, head, Vector3(0, length, 0.07), Color("#8d9098"))
		_:  # a gun points the way the arm does
			var barrel := BoxMesh.new()
			var length: float = 0.22 if id == "pistol" else 0.75
			barrel.size = Vector3(0.045, length, 0.07)
			grip.rotation = Vector3(PI - 0.25, 0, 0)
			_solid(grip, barrel, Vector3(0, length * 0.35, 0), color.lightened(0.15))


# ---------------------------------------------------------------- plain body

## colors: part -> Color. pulsing: parts with a wound. bandaged: parts with a white band. picked gets an outline.
func paint(colors: Dictionary, pulsing: Array, bandaged: Array, picked: String) -> void:
	_clear_extras()
	_paint.clear()
	for part in PARTS:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = colors[part]
		if part == picked:
			var line := StandardMaterial3D.new()
			line.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			line.cull_mode = BaseMaterial3D.CULL_FRONT
			line.albedo_color = PICKED_LINE
			line.grow = true
			line.grow_amount = 0.014
			mat.next_pass = line
		for m in _meshes(part):
			m.material_override = mat
		_paint[part] = {"mat": mat, "color": colors[part], "pulse": part in pulsing}
	for part in bandaged:
		match part:
			"head":
				_solid(_model, _cylinder(0.125, 0.125, 0.05), Vector3(0, 1.70, 0), BANDAGE)
			"torso":
				_solid(_model, _cylinder(0.19, 0.19, 0.16), Vector3(0, 1.06, 0), BANDAGE).scale.z = 0.72
			"arms":
				for m in _model._arm_meshes:
					_solid(m, _cylinder(0.062, 0.062, 0.1), Vector3(0, -0.3, 0), BANDAGE)
			"legs":
				for m in _model._leg_meshes:
					_solid(m, _cylinder(0.09, 0.09, 0.12), Vector3(0, -0.4, 0), BANDAGE)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_t += delta
	var beat := 0.5 + 0.5 * sin(_t * 5.0)
	for part in _paint:
		var p: Dictionary = _paint[part]
		if p["pulse"]:
			p["mat"].albedo_color = (p["color"] as Color).lerp(Color.WHITE, 0.3 * beat)


func _clear_extras() -> void:
	for n in _extras:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.queue_free()
	_extras.clear()


func _cylinder(top: float, bottom: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = 16
	return c


func _solid(into: Node3D, mesh: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.position = at
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	n.material_override = mat
	into.add_child(n)
	_extras.append(n)
	return n


# ---------------------------------------------------------------- picking

## The rectangle one mesh covers on this control.
func _screen_rect(m: MeshInstance3D) -> Rect2:
	var box := m.get_aabb()
	var out := Rect2()
	for i in 8:
		var p := _cam.unproject_position(m.global_transform * box.get_endpoint(i)) * size / Vector2(_port.size)
		out = Rect2(p, Vector2.ZERO) if i == 0 else out.expand(p)
	return out


## The middle of a part on this control; of a pair, the one on the screen's left.
func part_point(part: String) -> Vector2:
	var best := _screen_rect(_meshes(part)[0]).get_center()
	for m in _meshes(part):
		var at := _screen_rect(m).get_center()
		if at.x < best.x:
			best = at
	return best


## The part under `at`, the smallest when several overlap, else the nearest within reach. "" when nothing is near.
func part_at(at: Vector2) -> String:
	var best := ""
	var area := INF
	var near := ""
	var reach := PICK_REACH
	for part in PARTS:
		for m in _meshes(part):
			var r := _screen_rect(m)
			if r.has_point(at):
				if r.get_area() < area:
					area = r.get_area()
					best = part
			else:
				var d := at.distance_to(at.clamp(r.position, r.end))
				if d < reach:
					reach = d
					near = part
	return best if best != "" else near


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_down = true
			_moved = false
			_from = e.position
		elif _down:
			_down = false
			var part := part_at(e.position) if plain and not _moved else ""
			if part != "":
				tapped.emit(part)
	elif e is InputEventMouseMotion and _down:
		if e.position.distance_to(_from) > TAP_SLACK:
			_moved = true
		if turnable and _moved:
			_model.rotation.y += e.relative.x * 0.012
