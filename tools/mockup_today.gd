extends SceneTree
## Shared parts of the mock-up sheets of 2026-12-31 (tools/mockup_today_*.gd): a page with captions, small 3D stages
## with the game's camera angle and light, people, and simple shapes. Not used by the game. Needs a window.

const YAW := PI / 4.0  # as player.gd
const PITCH := -0.6155
const WIDTH := 2400
const NEW := "#c59b34"
const HAVE := "#93ad6a"

var UI: GDScript
var Exterior: GDScript
var Model: GDScript
var CharData: GDScript
var Furniture: GDScript  # container.gd
var Grit: GDScript
var page: VBoxContainer
var page_vp: SubViewport
var stages: Array[SubViewport] = []


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	root.get_node("/root/SaveSystem").dir = "user://screenshot_saves"  # never touch real saves
	UI = load("res://scripts/ui.gd")
	Exterior = load("res://scripts/exterior.gd")
	Model = load("res://scripts/character_model.gd")
	CharData = load("res://scripts/character_data.gd")
	Furniture = load("res://scripts/container.gd")
	Grit = load("res://scripts/grit.gd")
	await build()
	quit(0)


func build() -> void:
	pass


# ---------------------------------------------------------------- the page

func begin(title: String, note: String) -> void:
	page_vp = SubViewport.new()
	page_vp.size = Vector2i(WIDTH, 400)
	page_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(page_vp)
	var back := ColorRect.new()
	back.color = Color("#24231f")
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page_vp.add_child(back)
	page = VBoxContainer.new()
	page.theme = UI.theme()
	page.add_theme_constant_override("separation", 10)
	page.position = Vector2(20, 20)
	page.custom_minimum_size = Vector2(WIDTH - 40, 0)
	page_vp.add_child(page)
	var head: HBoxContainer = UI.hbox(24)
	page.add_child(head)
	var card: PanelContainer = UI.card(UI.PAN, 24, "yellow")
	card.add_child(UI.label(title, 48, UI.INK, true))
	head.add_child(card)
	head.add_child(UI.wrapped(note, 32, UI.TEXT))


func heading(text: String) -> void:
	page.add_child(UI.label(text, 36, UI.YELLOW, true))


## A picture of a stage, with one caption [name, small print, "new" or "have" or ""] per equal share of its width.
func strip(vp: SubViewport, captions: Array, into: Container = null) -> void:
	var box: VBoxContainer = UI.vbox(2)
	(into if into != null else page).add_child(box)
	var pic := TextureRect.new()
	pic.texture = vp.get_texture()
	box.add_child(pic)
	var row: HBoxContainer = UI.hbox(0)
	row.custom_minimum_size.x = vp.size.x
	box.add_child(row)
	for c in captions:
		var col: VBoxContainer = UI.vbox(0)
		col.custom_minimum_size.x = float(vp.size.x) / captions.size()
		row.add_child(col)
		var tag: String = c[2] if c.size() > 2 else ""
		for line in [[c[0], 30, UI.TEXT if tag == "" else Color(NEW if tag == "new" else HAVE)], [c[1], 25, UI.DIM]]:
			if line[1] == 25 and line[0] == "":
				continue
			var l: Label = UI.wrapped(line[0], line[1], line[2])
			l.custom_minimum_size.x = col.custom_minimum_size.x - 12
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			col.add_child(l)


func finish(file: String) -> void:
	for i in 10:
		await process_frame
	page_vp.size = Vector2i(WIDTH, int(page.size.y) + 40)
	for i in 12:
		await process_frame
	var path := ProjectSettings.globalize_path("res://build/screenshots/mockups_today/" + file)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var img := page_vp.get_texture().get_image()
	var err := img.save_png(path)
	print("%s %s %s" % ["wrote" if err == OK else "FAILED to write", path, img.get_size()])


# ---------------------------------------------------------------- a stage

## `look` is the middle of the picture, `cam_size` its height in metres.
func stage(size: Vector2i, cam_size: float, look := Vector3(0, 0.86, 0), night := false, ground := true) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()  # noon and midnight, from world.gd _update_lighting
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.09, 0.1, 0.13) if night else Color(0.43, 0.43, 0.41)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.4, 0.48, 0.72) if night else Color(0.68, 0.68, 0.66)
	env.ambient_light_energy = 0.7 if night else 0.82
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.72
	env.adjustment_contrast = 1.08
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, 35, 0)
	sun.light_energy = 0.3 if night else 0.75
	sun.light_color = Color(0.55, 0.65, 1.0) if night else Color(1.0, 0.95, 0.83)
	vp.add_child(sun)
	if ground:
		bx(vp, Vector3(120, 0.02, 120), Vector3(0, -0.012, 0), Color(0.36, 0.37, 0.36))
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = cam_size
	cam.far = 300.0
	cam.rotation = Vector3(PITCH, YAW, 0)
	vp.add_child(cam)
	cam.position = look + cam.basis * Vector3(0, 0, 100)
	cam.current = true
	return vp


## A holder in the middle of caption `i` of `n`, `near` metres towards the camera, turned `turn` from facing it.
func spot(vp: SubViewport, i: float, n: int, turn := 0.0, near := 0.0) -> Node3D:
	var cam: Camera3D = vp.get_camera_3d()
	var wide := cam.size * vp.size.x / vp.size.y
	var h := Node3D.new()
	vp.add_child(h)
	h.position = Vector3((i + 0.5 - n * 0.5) * wide / n, 0, near).rotated(Vector3.UP, YAW)
	h.rotation.y = YAW + turn
	return h


# ---------------------------------------------------------------- shapes

func _add(parent: Node, mesh: Mesh, at: Vector3, color: Color, rot := Vector3.ZERO, alpha := 1.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = at
	m.rotation = rot
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color, alpha)
	mat.roughness = 0.9
	if alpha < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.material_override = mat
	parent.add_child(m)
	return m


func bx(parent: Node, size: Vector3, at: Vector3, color: Color, rot := Vector3.ZERO, alpha := 1.0) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _add(parent, b, at, color, rot, alpha)


## A cylinder or cone along y: radius below, radius above, length.
func cy(parent: Node, r0: float, r1: float, long: float, at: Vector3, color: Color, rot := Vector3.ZERO, sides := 8) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = r0
	c.top_radius = r1
	c.height = long
	c.radial_segments = sides
	c.rings = 1
	return _add(parent, c, at, color, rot)


func ball(parent: Node, r: Vector3, at: Vector3, color: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 8
	s.rings = 4
	var m := _add(parent, s, at, color, rot)
	m.scale = r
	return m


## A straight rod from a to b.
func rod(parent: Node, a: Vector3, b: Vector3, r: float, color: Color) -> MeshInstance3D:
	var m := cy(parent, r, r, a.distance_to(b), (a + b) * 0.5, color, Vector3.ZERO, 6)
	m.quaternion = Quaternion(Vector3.UP, a.direction_to(b))
	return m


func words(parent: Node, text: String, at: Vector3, px: float, color: Color, rot := Vector3.ZERO) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = UI.font(true)
	l.font_size = 64
	l.outline_size = 0
	l.pixel_size = px / 64.0
	l.modulate = color
	l.position = at
	l.rotation = rot
	parent.add_child(l)
	return l


## A piece of the game's furniture.
func piece(parent: Node, kind: String, at: Vector3, yaw := 0.0, variant := 0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = Furniture.mesh_of(kind, variant)
	m.material_override = Grit.furniture_material()
	m.position = at
	m.rotation.y = yaw
	parent.add_child(m)
	return m


# ---------------------------------------------------------------- people

func person(parent: Node3D, look: Dictionary) -> Node3D:
	var m = Model.new()
	parent.add_child(m)
	m.setup(Color("#4a78c2"), Color("#35384f"))
	var whole := {"gender": "male", "hair_style": "short", "hair_color": "#1b1410", "skin": "#c68e63"}
	whole.merge(look, true)
	m.dress(CharData.sanitize(whole))
	m.set_process(false)
	return m


func zombie(parent: Node3D, look: Dictionary, who := "zombie3") -> Node3D:
	var m = Model.new()
	parent.add_child(m)
	m.setup_dead(who)
	if not look.is_empty():
		m._look.merge(look, true)
		m._refresh()
	m.set_process(false)
	return m


## The proposed build: a smaller head, and slim, average or heavy.
func shape(m: Node3D, build := "average") -> void:
	var k: Array = {"slim": [0.9, 0.86, 0.88], "average": [1.0, 1.0, 1.0], "heavy": [1.16, 1.32, 1.18]}[build]
	m._head.scale = Vector3.ONE * 0.86
	m._head.position.y -= 0.028
	m._torso.scale = Vector3(k[0], 1.0, k[1])
	for a in [m._arm_l, m._arm_r]:
		a.position.x *= k[0]
		a.scale = Vector3(k[2], 1.0, k[2])
	for l in [m._leg_l, m._leg_r]:
		l.position.x *= lerpf(1.0, k[0], 0.7)
		l.scale = Vector3(k[2], 1.0, k[2])
