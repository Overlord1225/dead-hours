extends SceneTree
## Design mock-up of the Status screen (batch 8). Not used by the game: it draws the screen with the game's look and
## character model and made-up numbers, and saves build/screenshots/mockup_status_character.png, _wounds.png (a part
## picked) and _treat.png (a part picked, nothing to treat it with).
## Usage: godot --path . --script res://tools/mockup_status.gd    (needs a window)

const SIZE := Vector2i(1600, 720)
const VIEWS := ["character", "wounds", "treat"]
# state colours of the body; every state also has its own icon and word
const STATE := {"healthy": ["Healthy", Color("#8d8a83")], "scratched": ["Scratched", Color("#e6c62f")],
	"bleeding": ["Bleeding", Color("#e8761f")], "infected": ["Infected", Color("#c4232b")],
	"fracture": ["Broken", Color("#8b52c4")], "bandaged": ["Bandaged", Color("#f4f1e8")]}
const MARKS := {
	"healthy": "M4 13l5 5L20 6",
	"scratched": "M8 4L5 20M14 4l-3 16M20 4l-3 16",
	"bleeding": "M12 3c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11z",
	"infected": "M12 7a5 5 0 1 0 .1 0M12 2v5M12 17v5M2 12h5M17 12h5M5 5l3 3M16 16l3 3M19 5l-3 3M8 16l-3 3",
	"fracture": "M3 21l7-7 3 2-1-6 3 1 6-8",
	"bandaged": "M3 15L15 3l6 6L9 21zM9 11l.1 0M15 13l.1 0M12 12l.1 0",
}

var UI: GDScript
var DB: Node
var canvas: SubViewport
var page: Control
var view := 0
var wait := 0
var booted := false


func _process(_delta: float) -> bool:
	if not booted:
		booted = true
		UI = load("res://scripts/ui.gd")
		DB = root.get_node("ItemDB")
		DisplayServer.window_set_size(SIZE)
		canvas = SubViewport.new()
		canvas.size = SIZE
		canvas.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(canvas)
		_build()
		return false
	wait += 1
	if wait < 20:
		return false
	var path := ProjectSettings.globalize_path("res://build/screenshots/mockup_status_%s.png" % VIEWS[view])
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := canvas.get_texture().get_image().save_png(path)
	print("%s %s" % ["wrote" if err == OK else "FAILED to write", path])
	view += 1
	wait = 0
	if view >= VIEWS.size():
		return true
	_build()
	return false


func _build() -> void:
	if page:
		page.queue_free()
	page = Control.new()
	page.theme = UI.theme()
	page.size = Vector2(SIZE)
	canvas.add_child(page)
	page.add_child(UI.steel())
	_rail()
	_needs(str(VIEWS[view]))
	var wounds: bool = view > 0
	_stage(wounds)
	var seg = UI.Segmented.new()
	_put(seg, 1096, 146, 480, 88)
	seg.setup(["Gear", "Wounds"], 1 if wounds else 0, 88.0)
	if view == 0:
		_gear_side()
	elif view == 1:
		_wound_side()
	else:
		_treat_side()


func _put(c: Control, x: float, y: float, w: float, h: float) -> Control:
	page.add_child(c)
	c.position = Vector2(x, y)
	c.size = Vector2(w, h)
	return c


func _text(t: String, x: float, y: float, size: int, color: Color, bold := false) -> Label:
	var l: Label = UI.label(t, size, color, bold)
	page.add_child(l)
	l.position = Vector2(x, y)
	return l


func _rect(x: float, y: float, w: float, h: float, color: Color) -> void:
	var r := ColorRect.new()
	r.color = color
	_put(r, x, y, w, h)


func _mark(state: String, px: int, color: Color) -> TextureRect:
	var img := Image.new()
	img.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="%s" fill="none" stroke="#ffffff" stroke-width="2.8"/></svg>' % MARKS[state], px / 24.0)
	return UI.icon_rect(ImageTexture.create_from_image(img), color)


## A square of the state's colour with the state's icon on it.
func _chip_mark(state: String, x: float, y: float, side: float) -> void:
	var color: Color = STATE[state][1]
	_rect(x, y, side, side, UI.INK)
	_rect(x + 3, y + 3, side - 6, side - 6, color)
	var ink: Color = Color.WHITE if state in ["infected", "fracture"] else UI.INK
	_put(_mark(state, int(side * 0.66), ink), x, y, side, side)


func _rail() -> void:
	_rect(0, 0, 136, 720, Color(UI.INK, 0.62))
	var tabs := [["Bag", "bag"], ["Status", "hp"], ["Skills", "skill"], ["Craft", "craft"]]
	for i in tabs.size():
		var b: Button = UI.button(tabs[i][0], 120, 112, "Flat", tabs[i][1], 25)
		b.toggle_mode = true
		b.button_pressed = i == 1
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		_put(b, 8, 8 + i * 120, 120, 112)
	_put(UI.button("", 96, 96, "", "x"), 20, 612, 96, 96)


## Needs on top: four bars, then the status effects.
func _needs(which: String) -> void:
	var hurt := which != "character"
	var rows := [["Health", "heart", UI.HEALTH, 58 if hurt else 92], ["Food", "food", Color("#e8b04a"), 64],
		["Water", "water", Color("#6fbcf0"), 27 if hurt else 71], ["Rest", "moon", Color("#bfa3e6"), 83]]
	for i in rows.size():
		var x := 152.0 + i * 358.0
		_rect(x, 10, 346, 70, UI.GLASS)
		_put(UI.icon_rect(UI.icon(rows[i][1], 40), rows[i][2]), x + 14, 20, 48, 48)
		_text(rows[i][0], x + 70, 16, 26, UI.TEXT)
		var n := _text(str(rows[i][3]), x + 250, 13, 30, UI.TEXT, true)
		n.size = Vector2(78, 30)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_rect(x + 70, 52, 258, 16, UI.INK)
		_rect(x + 72, 54, 254.0 * rows[i][3] / 100.0, 12, rows[i][2])
	var effects: Array = [["Heavy load", "bag"]] if not hurt else [["Bleeding", "blood"], ["Infected (early)", "blood"],
		["Broken bone", "hp"], ["Thirsty", "water"]]
	var row: HBoxContainer = UI.hbox(14)
	_put(row, 152, 88, 1200, 48)
	for e in effects:
		var card := PanelContainer.new()
		var plain: StyleBox = UI.box(UI.BONE)
		plain.content_margin_left = 14
		plain.content_margin_right = 16
		card.add_theme_stylebox_override("panel", plain)
		card.custom_minimum_size = Vector2(0, 48)
		var h: HBoxContainer = UI.hbox(8)
		h.add_child(UI.icon_rect(UI.icon(e[1], 30), UI.INK))
		var l: Label = UI.label(e[0], 26, UI.INK)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(l)
		card.add_child(h)
		row.add_child(card)
	_text("31 C, clear", 1420, 96, 26, UI.TEXT)


# ---------------------------------------------------------------- the character

## The middle of the screen: the model with its slots (gear) or its part tags (wounds).
func _stage(wounds: bool) -> void:
	_rect(152, 146, 924, 564, UI.GLASS)
	_model(wounds)
	if not wounds:
		# slot, caption, item, x, y
		var slots := [["head", "Head", "beanie", 176, 162], ["torso", "Torso", "jacket", 176, 342], ["weapon", "Weapon", "bat", 176, 522],
			["legs", "Legs", "jeans", 908, 252], ["feet", "Feet", "boots", 908, 432]]
		for s in slots:
			var b: Button = UI.slot(s[2], 1, 0.7, s[0] == "torso", 144)
			_put(b, s[3], s[4], 144, 144)
			var cap := _text(s[1], s[3], s[4] + 148, 26, UI.TEXT)
			cap.size = Vector2(144, 26)
			cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_put(UI.icon_rect(UI.icon("reload", 36), UI.DIM), 496, 660, 40, 40)
		_text("Drag to turn", 546, 664, 26, UI.DIM)
		return
	# part, name, state, tag x, tag y, point on the body
	var tags := [["head", "Head", "bleeding", 172, 164, Vector2(597, 212)], ["torso", "Torso", "bandaged", 796, 250, Vector2(644, 352)],
		["arms", "Arms", "infected", 172, 330, Vector2(549, 388)], ["legs", "Legs", "fracture", 796, 470, Vector2(636, 530)]]
	for t in tags:
		var x: float = t[3]
		var y: float = t[4]
		var picked: bool = t[0] == "arms"
		var ink: Color = UI.YELLOW if picked else Color(UI.BONE, 0.75)
		var line := Line2D.new()
		line.points = PackedVector2Array([Vector2(x if x > 500 else x + 260, y + 52), t[5]])
		line.width = 4
		line.default_color = ink
		page.add_child(line)
		_rect(t[5].x - 7, t[5].y - 7, 14, 14, ink)
		var b := Button.new()
		b.add_theme_stylebox_override("normal", UI.box(Color(UI.INK, 0.95), 0, 0, 7 if picked else 3, ink))
		_put(b, x, y, 260, 104)
		_chip_mark(t[2], x + 14, y + 20, 64)
		_text(t[1], x + 92, y + 12, 32, UI.TEXT, true)
		_text(STATE[t[2]][0], x + 92, y + 60, 28, UI.TEXT)
	var keys := STATE.keys()
	for i in keys.size():  # the legend
		var x := 168.0 + (i % 3) * 172.0 + (0.0 if i < 3 else 0.0)
		var y := 600.0 + int(i / 3) * 50.0
		if i % 3 == 0:
			x = 172.0
		_chip_mark(keys[i], x, y, 40)
		_text(STATE[keys[i]][0], x + 48, y + 7, 26, UI.TEXT)


func _model(wounds: bool) -> void:
	var holder := SubViewportContainer.new()
	holder.stretch = true
	_put(holder, 364, 156, 500, 500 if not wounds else 440)
	var port := SubViewport.new()
	port.own_world_3d = true
	port.transparent_bg = true
	port.msaa_3d = Viewport.MSAA_4X
	port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	holder.add_child(port)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.68)
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	port.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.6, 0.5, 0)
	sun.light_energy = 0.85
	port.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1.96
	cam.position = Vector3(0, 0.92, 4)
	port.add_child(cam)
	var m = load("res://scripts/character_model.gd").new()
	port.add_child(m)
	m.setup(Color("#3d5a80"), Color("#2f4a7a"))
	var data: GDScript = load("res://scripts/character_data.gd")
	var look := {"gender": "male", "hair_style": "short", "top_style": "jacket", "top": "#3d5a80", "legs_style": "jeans",
		"legs": "#2f4a7a", "shoes": "boots", "shoe_color": "#4a3320", "beard": "stubble"}
	if wounds:
		look = {"gender": "male", "hair_style": "bald", "top_style": "tshirt", "legs_style": "trousers", "shoes": "shoes"}
	m.dress(data.sanitize(look))
	m.rotation.y = 0.0 if wounds else 0.45
	m._arm_l.rotation.z = -0.13
	m._arm_r.rotation.z = 0.13
	if wounds:
		_colour(m._head, "bleeding", false)
		_colour(m._torso, "healthy", false)
		for a in m._arm_meshes:
			_colour(a, "infected", true)
		for l in m._leg_meshes:
			_colour(l, "fracture", false)
		for i in 3:  # the bandage round the belly
			_band(m, Vector3(0, 1.0 + i * 0.06, 0.0), 0.19, 0.042, 0.7)
	else:
		_hat(m)
		_bat(m._arm_r)


## A plain body part in one colour; the picked one gets an outline.
func _colour(mesh: MeshInstance3D, state: String, picked: bool) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = STATE[state][1]
	mesh.material_override = mat
	if picked:
		var line := StandardMaterial3D.new()
		line.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		line.cull_mode = BaseMaterial3D.CULL_FRONT
		line.albedo_color = Color("#ffe27a")
		line.grow = true
		line.grow_amount = 0.012
		mat.next_pass = line


func _solid(into: Node3D, mesh: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.position = at
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	n.material_override = mat
	into.add_child(n)
	return n


func _band(into: Node3D, at: Vector3, radius: float, h: float, flat: float) -> void:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = h
	c.radial_segments = 16
	_solid(into, c, at, STATE["bandaged"][1]).scale.z = flat


## Stand-ins: the game's model has no hat or weapon meshes yet (batch 9).
func _hat(m: Node3D) -> void:
	var dome := SphereMesh.new()
	dome.radius = 0.130
	dome.height = 0.130
	dome.is_hemisphere = true
	_solid(m, dome, Vector3(0, 1.725, -0.008), Color("#a83232")).scale = Vector3(1, 1.1, 1.1)
	var brim := CylinderMesh.new()
	brim.top_radius = 0.134
	brim.bottom_radius = 0.134
	brim.height = 0.035
	_solid(m, brim, Vector3(0, 1.728, -0.008), Color("#7c2525")).scale.z = 1.1


func _bat(arm: Node3D) -> void:
	var grip := Node3D.new()
	grip.position = Vector3(0.03, -0.55, 0.07)
	grip.rotation = Vector3(1.15, 0, 0)
	arm.add_child(grip)
	var c := CylinderMesh.new()
	c.bottom_radius = 0.018
	c.top_radius = 0.045
	c.height = 0.72
	_solid(grip, c, Vector3(0, 0.28, 0), Color("#b5834a"))


# ---------------------------------------------------------------- the right side

func _side() -> void:
	_rect(1096, 244, 480, 466, Color(UI.INK, 0.45))


func _item_row(y: float, id: String, facts: String, verb: String, off := false) -> void:
	_rect(1110, y, 452, 104, Color(UI.INK, 0.62))
	_put(UI.icon_rect(UI.item_icon(id, 64), UI.BONE), 1114, y + 14, 76, 76)
	_text(DB.item_name(id), 1196, y + 16, 26, UI.TEXT)
	_text(facts, 1196, y + 62, 24, UI.TEXT if not off else UI.HOT)
	var b: Button = UI.button(verb, 0, 88, "Primary", "", 28)
	b.disabled = off
	_put(b, 1428, y + 8, 128, 88)


func _gear_side() -> void:
	_side()
	_text("Torso: Jacket", 1118, 258, 32, UI.TEXT, true)
	_text("Stops 20% of bites. 42 of 60 left.", 1118, 304, 26, UI.TEXT)
	_put(UI.button("Take off", 0, 88, "", "", 30), 1110, 342, 452, 88)
	_text("In your bag", 1118, 444, 30, UI.TEXT, true)
	_item_row(486, "leather_jacket", "Stops 50% of bites", "Wear")
	_item_row(596, "raincoat", "Keeps rain off", "Wear")


func _wound_side() -> void:
	_side()
	_text("Arms", 1118, 256, 34, UI.TEXT, true)
	_chip_mark("infected", 1118, 302, 48)
	_text("Bite: bleeding, infected", 1176, 311, 28, UI.TEXT)
	_text("A bandage stops the bleeding.", 1118, 362, 26, UI.TEXT)
	_text("Antibiotics cure the infection.", 1118, 396, 26, UI.TEXT)
	_item_row(440, "bandage", "You have 3", "Use")
	_item_row(552, "antibiotics", "You have 1", "Use")
	_text("No first aid kit (treats all).", 1118, 668, 24, UI.TEXT)


func _treat_side() -> void:
	_side()
	_text("Arms", 1118, 256, 34, UI.TEXT, true)
	_chip_mark("infected", 1118, 302, 48)
	_text("Bite: bleeding, infected", 1176, 311, 28, UI.TEXT)
	_item_row(362, "bandage", "You have 0", "Use", true)
	_item_row(474, "antibiotics", "You have 0", "Use", true)
	_put(UI.button("Craft a bandage", 0, 92, "Primary", "craft", 30), 1110, 594, 452, 92)
