extends SceneTree
## Design mock-up of the new Status screen. Not used by the game: it draws the screen with made-up numbers and saves
## build/screenshots/mockup_status_*.png.
## Usage: godot --path . --script res://tools/mockup_status.gd    (needs a window)

const SIZE := Vector2i(1600, 720)
const VIEWS := ["character", "wounds", "treat"]
const HEALTHY := Color("#8d8a82")
const SCRATCH := Color("#e8c63c")
const BLEEDING := Color("#e8801e")
const INFECTED := Color("#c7282d")
const FRACTURE := Color("#8e55b8")

var UI: GDScript
var Model: GDScript
var screen: Control
var view := 0
var wait := 0
var booted := false


func _process(_delta: float) -> bool:
	if not booted:
		booted = true
		UI = load("res://scripts/ui.gd")
		Model = load("res://scripts/character_model.gd")
		DisplayServer.window_set_size(SIZE)
		root.size = SIZE
		root.content_scale_size = SIZE
		_draw_screen()
		return false
	wait += 1
	if wait < 20:
		return false
	var path := ProjectSettings.globalize_path("res://build/screenshots/mockup_status_%s.png" % VIEWS[view])
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := root.get_texture().get_image().save_png(path)
	print("%s %s" % ["wrote" if err == OK else "FAILED to write", path])
	view += 1
	wait = 0
	if view >= VIEWS.size():
		return true
	_draw_screen()
	return false


func _at(c: Control, r: Rect2, parent: Control = screen) -> Control:
	parent.add_child(c)
	c.position = r.position
	c.size = r.size
	return c


func _text(text: String, at: Vector2, size: int, color: Color, bold := false, parent: Control = screen) -> void:
	var l: Label = UI.label(text, size, color, bold)
	parent.add_child(l)
	l.position = at


func _panel(r: Rect2, color: Color, border := Color.TRANSPARENT) -> void:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", UI.box(color, 0, 0, 3 if border.a > 0.0 else 0, border))
	_at(p, r)


func _draw_screen() -> void:
	if screen != null:
		screen.queue_free()
	screen = Control.new()
	screen.theme = UI.theme()
	root.add_child(screen)
	screen.size = Vector2(SIZE)
	_at(UI.steel(), Rect2(Vector2.ZERO, SIZE))
	_rail()
	_needs()
	_body(view > 0)
	match VIEWS[view]:
		"character": _gear_side()
		"wounds": _wound_list()
		"treat": _treat()


func _rail() -> void:
	_panel(Rect2(0, 0, 136, SIZE.y), Color(UI.INK, 0.62))
	var y := 8
	for t in [["Bag", "bag"], ["Status", "hp"], ["Skills", "skill"], ["Craft", "craft"]]:
		var b: Button = UI.button(t[0], 120, 112, "Primary" if t[0] == "Status" else "Flat", t[1], 25)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		_at(b, Rect2(8, y, 120, 112))
		y += 120
	_at(UI.button("", 96, 96, "", "x"), Rect2(20, 610, 96, 96))


## The top strip: food, water, rest and what ails you.
func _needs() -> void:
	var x := 160
	for n in [["food", "Food", 62, Color("#e8b04a")], ["water", "Water", 38, Color("#6fbcf0")], ["moon", "Rest", 81, Color("#bfa3e6")],
			["hp", "Health", 54, UI.HEALTH]]:
		_panel(Rect2(x, 16, 220, 76), Color(UI.INK, 0.6))
		var icon := TextureRect.new()
		icon.texture = UI.icon(n[0], 44)
		icon.modulate = n[3]
		_at(icon, Rect2(x + 12, 32, 44, 44))
		_text(n[1], Vector2(x + 68, 20), 26, UI.TEXT)
		_text(str(n[2]), Vector2(x + 170, 20), 28, UI.TEXT, true)
		_panel(Rect2(x + 68, 62, 138, 16), UI.INK)
		_panel(Rect2(x + 68, 62, 138 * n[2] / 100.0, 16), n[3])
		x += 232
	for chip in [["blood", "Bleeding", BLEEDING, Vector2(1096, 14)], ["x", "Broken leg", FRACTURE, Vector2(1300, 14)],
			["blood", "Infected", INFECTED, Vector2(1096, 62)]]:
		var b: Button = UI.button(chip[1], 0, 44, "Glass", chip[0], 22)
		b.add_theme_color_override("icon_normal_color", chip[2])
		_at(b, Rect2(chip[3], Vector2(190, 44)))
	_text("31 C, clear", Vector2(1302, 70), 18, UI.DIM)


## The character in the middle: dressed and armed, or a plain body with each part in the colour of its state.
func _body(wounds: bool) -> void:
	_panel(Rect2(360, 108, 500, 596), Color(UI.INK, 0.55))
	var box := SubViewportContainer.new()
	box.stretch = true
	_at(box, Rect2(360, 108, 500, 596))
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	box.add_child(vp)
	var model = Model.new()
	vp.add_child(model)
	model.setup(Color("#4a78c2"), Color("#35384f"))
	var look: Dictionary = load("res://scripts/character_data.gd").defaults()
	look.merge({"top_style": "jacket", "top": "#6b5b3e", "legs_style": "cargo", "legs": "#3d4a35", "shoes": "boots", "shoe_color": "#2c2420"}, true)
	model.dress(look)
	model.rotation.y = -0.25
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.55
	cam.position = Vector3(0, 0.9, 4.0)
	vp.add_child(cam)
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(-0.7, 0.5, 0)
	vp.add_child(light)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	vp.add_child(env)
	if not wounds:
		_bat(model._arm_l)  # the hand on our left is their right
	else:
		# The game keeps wounds by head, torso, arms and legs, not by side: both arms and both legs show the same.
		_paint(model._head, SCRATCH)
		_paint(model._torso, BLEEDING)
		for m in model._arm_meshes:
			_paint(m, INFECTED)
		for m in model._leg_meshes:
			_paint(m, FRACTURE)
		_band(model._arm_l, -0.34)
		_band(model._arm_r, -0.34)
	var toggle: Button = UI.button("Wounds: on" if wounds else "Wounds: off", 220, 72, "Primary" if wounds else "Glass", "hp", 28)
	_at(toggle, Rect2(500, 624, 220, 72))
	_text("Drag to turn", Vector2(370, 112), 20, UI.DIM)


func _paint(part: MeshInstance3D, color: Color) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	part.material_override = m


func _cylinder(parent: Node3D, radius: float, length: float, pos: Vector3, color: Color) -> void:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius * 0.85
	c.height = length
	m.mesh = c
	m.position = pos
	_paint(m, color)
	parent.add_child(m)


func _bat(arm: Node3D) -> void:
	var grip := Node3D.new()
	grip.position = Vector3(0, -0.56, 0.08)
	grip.rotation.x = -1.0
	arm.add_child(grip)
	_cylinder(grip, 0.04, 0.75, Vector3(0, -0.26, 0), Color("#b08450"))


func _band(arm: Node3D, y: float) -> void:
	var side := signf(arm.position.x)
	_cylinder(arm, 0.075, 0.11, Vector3(side * 0.03, y, 0.01), Color.WHITE)


## A wardrobe slot beside the body, with a line to the part it dresses.
func _slot(id: String, title: String, at: Vector2, to: Vector2) -> void:
	var line := Line2D.new()
	line.points = [at + Vector2(48, 48), to]
	line.width = 3.0
	line.default_color = Color(UI.BONE, 0.6)
	screen.add_child(line)
	_at(UI.slot(id, 1, 0.8 if id != "" else -1.0, false, 96), Rect2(at, Vector2(96, 96)))
	_text(title, at + Vector2(0, 98), 20, UI.DIM)


func _gear_side() -> void:
	_slot("", "Head", Vector2(384, 160), Vector2(590, 190))
	_slot("jacket", "Body", Vector2(740, 250), Vector2(640, 340))
	_slot("boots", "Feet", Vector2(384, 500), Vector2(580, 590))
	_slot("cargo_pants", "Legs", Vector2(740, 430), Vector2(636, 470))
	_slot("bat", "In hand", Vector2(384, 310), Vector2(545, 440))
	_panel(Rect2(884, 108, 692, 596), Color(UI.INK, 0.55))
	_text("Body: Jacket", Vector2(908, 124), 34, UI.TEXT, true)
	_text("Warmth +3, protection 15%, 48 of 60 left", Vector2(908, 176), 24, UI.DIM)
	_text("In your bag", Vector2(908, 232), 28, UI.TEXT, true)
	var y := 280
	for item in [["raincoat", "Raincoat", "Warmth +2, keeps rain off"], ["tshirt", "T-shirt", "Warmth +1"]]:
		_at(UI.slot(item[0], 1, 1.0, false, 88), Rect2(908, y, 88, 88))
		_text(item[1], Vector2(1012, y + 6), 28, UI.TEXT)
		_text(item[2], Vector2(1012, y + 48), 22, UI.DIM)
		_at(UI.button("Wear", 160, 80, "Primary"), Rect2(1392, y + 4, 160, 80))
		y += 104
	_at(UI.button("Take off", 220, 84), Rect2(908, 598, 220, 84))
	_text("Tap a slot around your character to change it.", Vector2(1150, 626), 22, UI.DIM)


func _mark(part: String, state: String, icon: String, color: Color, at: Vector2, to: Vector2) -> void:
	var line := Line2D.new()
	line.points = [at + Vector2(97, 30), to]
	line.width = 3.0
	line.default_color = color
	screen.add_child(line)
	_panel(Rect2(at, Vector2(194, 62)), UI.INK, color)
	var pic := TextureRect.new()
	pic.texture = UI.icon(icon, 40)
	pic.modulate = color
	_at(pic, Rect2(at + Vector2(8, 11), Vector2(40, 40)))
	_text(part, at + Vector2(54, 4), 22, UI.TEXT, true)
	_text(state, at + Vector2(54, 32), 18, color)


func _marks() -> void:
	_mark("Head", "Scratched", "hp", SCRATCH, Vector2(656, 140), Vector2(624, 180))
	_mark("Torso", "Bleeding", "blood", BLEEDING, Vector2(372, 240), Vector2(590, 300))
	_mark("Arms", "Infected, bandaged", "blood", INFECTED, Vector2(660, 270), Vector2(668, 350))
	_mark("Legs", "Broken", "x", FRACTURE, Vector2(660, 500), Vector2(636, 520))


func _wound_list() -> void:
	_marks()
	_panel(Rect2(884, 108, 692, 596), Color(UI.INK, 0.55))
	_text("Wounds", Vector2(908, 124), 34, UI.TEXT, true)
	var y := 180
	for w in [["Arms", "Bite, bandaged, infected", INFECTED, "Antibiotics"], ["Torso", "Deep cut, bleeding", BLEEDING, "Bandage"],
			["Legs", "Broken", FRACTURE, "Splint"], ["Head", "Scratch", SCRATCH, "Bandage"]]:
		_panel(Rect2(908, y, 644, 88), UI.INK)
		_panel(Rect2(908, y, 14, 88), w[2])
		_text(w[0], Vector2(938, y + 8), 28, UI.TEXT, true)
		_text(w[1], Vector2(938, y + 50), 22, UI.DIM)
		if w[3] != "":
			_at(UI.button(w[3], 200, 76, "Primary", "", 26), Rect2(1340, y + 6, 200, 76))
		y += 98
	var x := 908
	for k in [["Healthy", HEALTHY], ["Scratch", SCRATCH], ["Bleeding", BLEEDING], ["Infected", INFECTED], ["Broken", FRACTURE], ["Bandaged", Color.WHITE]]:
		_panel(Rect2(x, 662, 20, 20), k[1])
		_text(k[0], Vector2(x + 26, 656), 20, UI.DIM)
		x += 110


## What a tap on a part opens.
func _treat() -> void:
	_marks()
	_panel(Rect2(658, 268, 198, 66), Color.TRANSPARENT, Color.WHITE)  # the part tapped
	_panel(Rect2(884, 108, 692, 596), Color(UI.INK, 0.55))
	_text("Arms", Vector2(908, 124), 44, UI.TEXT, true)
	_text("Bite. Infected: health drains slowly.", Vector2(908, 190), 28, INFECTED)
	_text("Bandaged. Bleeding stopped.", Vector2(908, 232), 24, UI.DIM)
	var y := 290
	for a in [["antibiotics", "Take antibiotics", "You have 2. Cures the infection.", true], ["bandage", "Bandage", "Already bandaged.", false],
			["splint", "Splint", "Nothing is broken here.", false]]:
		_at(UI.slot(a[0], 1, -1.0, false, 88), Rect2(908, y, 88, 88))
		var b: Button = UI.button(a[1], 320, 88, "Primary" if a[3] else "", "", 30)
		b.disabled = not a[3]
		_at(b, Rect2(1012, y, 320, 88))
		_text(a[2], Vector2(1012, y + 90), 20, UI.DIM)
		y += 120
	_at(UI.button("Back", 180, 80, "Glass"), Rect2(1372, 604, 180, 80))
