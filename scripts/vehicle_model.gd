extends RefCounted
## Builds the eight vehicle models from boxes and cylinders (original shapes, no imported assets).
## build(type, paint) returns a Node3D facing +Z with Marker3D children "LampL" and "LampR" (headlight spots)
## and "Body" holding the meshes, so the whole body can be rolled over when the vehicle flips.

const VehicleDB := preload("res://scripts/vehicle_db.gd")
const Grit := preload("res://scripts/grit.gd")

const GLASS := Color(0.16, 0.24, 0.32)
const TYRE := Color(0.07, 0.07, 0.07)
const CHROME := Color(0.78, 0.8, 0.82)
const DARK := Color(0.12, 0.12, 0.13)
const LAMP := Color(1.0, 0.95, 0.75)
const TAIL := Color(0.8, 0.1, 0.1)

enum {NEW, WORN, BATTERED}

static var _mats := {}
static var _wear := WORN  # of the model being built


## How worn the vehicle `id` is: 1 in 10 brand new, 6 worn, 3 badly worn. It follows from the id alone, so it is the
## same for every player and after a load.
static func wear_of(id: String) -> int:
	var n := posmod(("wear:" + id).hash(), 10)
	return NEW if n == 0 else (BATTERED if n >= 7 else WORN)


## Worn paint (grit.gd); what glows stays clean.
static func _mat(c: Color, glow: bool = false) -> Material:
	var key := str(c) + ("g" if glow else str(_wear))
	if not _mats.has(key) and not glow:
		_mats[key] = Grit.car_material(c, _wear)
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		if glow:
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = 0.6
		_mats[key] = m
	return _mats[key]


static func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, glow: bool = false) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.position = pos
	m.material_override = _mat(color, glow)
	parent.add_child(m)
	return m


## A wheel on its own pivot, so that vehicle.gd can roll it and turn the front ones: a tyre, a hub and two bars
## across the hub, without which a turning cylinder looks still.
static func _wheel(parent: Node3D, pos: Vector3, r: float = 0.36, w: float = 0.26) -> void:
	var pivot := Node3D.new()
	pivot.position = pos
	pivot.set_meta("wheel", r)
	parent.add_child(pivot)
	var hub := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = r * 0.55
	disc.bottom_radius = r * 0.55
	disc.height = w + 0.02
	disc.radial_segments = 10
	hub.mesh = disc
	hub.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	hub.material_override = _mat(CHROME)
	pivot.add_child(hub)
	for i in 2:
		var bar := _box(pivot, Vector3(w + 0.04, r * 1.05, r * 0.16), Vector3.ZERO, DARK)
		bar.rotation.x = i * PI * 0.5
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = w
	c.radial_segments = 12
	m.mesh = c
	m.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	m.material_override = _mat(TYRE)
	pivot.add_child(m)


## Four wheels at the given x offset (centre line to wheel) and z positions.
static func _wheels4(parent: Node3D, x: float, z_front: float, z_back: float, r: float = 0.36) -> void:
	for sx in [-1.0, 1.0]:
		for z in [z_front, z_back]:
			_wheel(parent, Vector3(sx * x, r, z), r)


## Lamp meshes get their own materials (not the shared cache) so one vehicle can switch its lamps on. The pairs
## [material, lit colour] are kept in the root's meta "lamp_mats".
static func _lamp_box(root: Node3D, body: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var m := _box(body, size, pos, color)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color.darkened(0.35)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.0
	m.material_override = mat
	var list: Array = root.get_meta("lamp_mats", [])
	list.append([mat, color])
	root.set_meta("lamp_mats", list)


static func _lamps(root: Node3D, body: Node3D, front_z: float, back_z: float, x: float, y: float) -> void:
	for sx in [-1.0, 1.0]:
		_lamp_box(root, body, Vector3(0.32, 0.2, 0.08), Vector3(sx * x, y, front_z), LAMP)
		_lamp_box(root, body, Vector3(0.28, 0.16, 0.06), Vector3(sx * x, y, back_z), TAIL)
	var l := Marker3D.new()
	l.name = "LampL"
	l.position = Vector3(x, y, front_z + 0.1)
	root.add_child(l)
	var r := Marker3D.new()
	r.name = "LampR"
	r.position = Vector3(-x, y, front_z + 0.1)
	root.add_child(r)


static func build(type: String, paint: Color, wear: int = WORN) -> Node3D:
	_wear = wear
	var root := Node3D.new()
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	match type:
		"pickup":
			_pickup(root, body, paint)
		"jeepney":
			_jeepney(root, body, paint)
		"tricycle":
			_tricycle(root, body, paint)
		"van":
			_van(root, body, paint)
		"motorcycle":
			_motorcycle(root, body, paint)
		"quad":
			_quad(root, body, paint)
		"jeep":
			_jeep(root, body, paint)
		_:
			_sedan(root, body, paint)
	if wear == BATTERED:
		_batter(body)
	return root


## Bumpers, racks and rails knocked askew: what is long, thin and chrome no longer sits straight.
static func _batter(body: Node3D) -> void:
	var tilt := 0.07
	for m in body.get_children():
		if not m is MeshInstance3D:
			continue  # a wheel's pivot
		var box := (m as MeshInstance3D).mesh as BoxMesh
		if box != null and m.material_override == _mat(CHROME) and box.size.x > 0.7 and box.size.y < 0.2:
			m.rotation.z = tilt
			m.position.y -= 0.05
			tilt = -tilt * 0.6


static func _sedan(root: Node3D, body: Node3D, paint: Color) -> void:
	_wheels4(body, 0.86, 1.4, -1.4)
	_box(body, Vector3(1.8, 0.65, 4.4), Vector3(0, 0.68, 0), paint)
	_box(body, Vector3(1.64, 0.1, 1.2), Vector3(0, 1.03, 1.4), paint.lightened(0.05))  # hood
	_box(body, Vector3(1.6, 0.58, 2.2), Vector3(0, 1.28, -0.35), paint.darkened(0.12))  # cabin
	_box(body, Vector3(1.62, 0.4, 1.9), Vector3(0, 1.3, -0.35), GLASS)  # windows
	_box(body, Vector3(1.4, 0.06, 2.0), Vector3(0, 1.6, -0.35), paint.darkened(0.2))  # roof
	_box(body, Vector3(1.84, 0.14, 0.14), Vector3(0, 0.5, 2.2), CHROME)  # bumpers
	_box(body, Vector3(1.84, 0.14, 0.14), Vector3(0, 0.5, -2.2), CHROME)
	_lamps(root, body, 2.2, -2.2, 0.62, 0.78)


static func _pickup(root: Node3D, body: Node3D, paint: Color) -> void:
	_wheels4(body, 0.88, 1.6, -1.5, 0.4)
	_box(body, Vector3(1.9, 0.7, 5.0), Vector3(0, 0.78, 0), paint.darkened(0.05))
	_box(body, Vector3(1.8, 0.8, 1.6), Vector3(0, 1.5, 0.9), paint)  # cab
	_box(body, Vector3(1.82, 0.45, 1.3), Vector3(0, 1.58, 0.95), GLASS)
	_box(body, Vector3(1.7, 0.1, 1.5), Vector3(0, 1.93, 0.9), paint.darkened(0.2))
	# open bed: floor and three walls
	_box(body, Vector3(1.8, 0.06, 2.29), Vector3(0, 1.11, -1.3), DARK)  # above the body under it, not level with it
	_box(body, Vector3(0.1, 0.45, 2.3), Vector3(0.895, 1.35, -1.3), paint.darkened(0.1))
	_box(body, Vector3(0.1, 0.45, 2.3), Vector3(-0.895, 1.35, -1.3), paint.darkened(0.1))
	_box(body, Vector3(1.8, 0.45, 0.1), Vector3(0, 1.35, -2.445), paint.darkened(0.1))
	_box(body, Vector3(1.8, 0.45, 0.1), Vector3(0, 1.35, -0.2), paint.darkened(0.1))
	_box(body, Vector3(1.94, 0.14, 0.14), Vector3(0, 0.55, 2.5), CHROME)
	_box(body, Vector3(1.94, 0.14, 0.14), Vector3(0, 0.55, -2.5), CHROME)
	_lamps(root, body, 2.5, -2.5, 0.68, 0.9)


## Long open-sided body, chrome hood and grille, roof canopy on posts, roof rack, painted side stripe.
static func _jeepney(root: Node3D, body: Node3D, paint: Color) -> void:
	var stripe := Color(0.52, 0.44, 0.22)
	var accent := Color(0.4, 0.16, 0.12)
	_wheels4(body, 0.92, 2.0, -1.9, 0.44)
	_box(body, Vector3(2.0, 0.75, 6.2), Vector3(0, 0.85, 0), paint)
	_box(body, Vector3(2.02, 0.16, 6.1), Vector3(0, 0.95, 0), stripe)  # side stripe
	_box(body, Vector3(1.8, 0.08, 6.2), Vector3(0, 0.42, 0), DARK)  # undercarriage
	_box(body, Vector3(1.8, 0.7, 1.7), Vector3(0, 1.45, 2.2), paint.lightened(0.05))  # hood
	_box(body, Vector3(1.6, 0.5, 0.1), Vector3(0, 1.45, 3.1), CHROME)  # grille
	for sx in [-1.0, 1.0]:
		_box(body, Vector3(0.16, 0.4, 0.5), Vector3(sx * 0.7, 1.5, 3.12), CHROME)
	# cab roof and windscreen
	_box(body, Vector3(1.9, 0.06, 1.9), Vector3(0, 2.45, 1.3), paint.darkened(0.1))
	_box(body, Vector3(1.82, 0.85, 0.08), Vector3(0, 2.0, 1.5), GLASS)
	# passenger canopy on posts, open sides
	_box(body, Vector3(2.0, 0.08, 3.9), Vector3(0, 2.5, -1.4), accent)
	for sx in [-1.0, 1.0]:
		for z in [0.5, -1.0, -3.2]:
			_box(body, Vector3(0.07, 1.2, 0.07), Vector3(sx * 0.95, 1.9, z), CHROME)
	# benches along both sides
	for sx in [-1.0, 1.0]:
		_box(body, Vector3(0.5, 0.12, 2.8), Vector3(sx * 0.72, 1.15, -1.0), DARK)
		_box(body, Vector3(0.1, 0.4, 2.8), Vector3(sx * 0.945, 1.4, -1.0), DARK)
	# roof rack with a bundle
	_box(body, Vector3(1.7, 0.08, 2.4), Vector3(0, 2.62, -1.4), DARK)
	_box(body, Vector3(1.0, 0.35, 0.8), Vector3(0.2, 2.82, -1.3), Color(0.5, 0.42, 0.3))
	_box(body, Vector3(2.04, 0.18, 0.18), Vector3(0, 0.62, 3.1), CHROME)
	_box(body, Vector3(2.04, 0.18, 0.18), Vector3(0, 0.62, -3.1), CHROME)
	_lamps(root, body, 3.1, -3.1, 0.7, 1.1)


## Motorcycle with a sidecar on the right (-X) for the passenger.
static func _tricycle(root: Node3D, body: Node3D, paint: Color) -> void:
	_wheel(body, Vector3(0, 0.36, 1.05), 0.36, 0.14)  # front
	_wheel(body, Vector3(0, 0.36, -0.7), 0.36, 0.2)  # rear
	_wheel(body, Vector3(-0.95, 0.3, -0.2), 0.3, 0.14)  # sidecar
	_box(body, Vector3(0.36, 0.45, 1.6), Vector3(0, 0.75, 0.15), paint)  # frame and tank
	_box(body, Vector3(0.4, 0.14, 0.7), Vector3(0, 1.0, -0.35), DARK)  # seat
	_box(body, Vector3(0.1, 0.6, 0.1), Vector3(0, 0.75, 0.95), CHROME)  # fork
	_box(body, Vector3(0.9, 0.06, 0.06), Vector3(0, 1.1, 0.8), CHROME)  # handlebar
	# sidecar: passenger cabin with a roof and a rounded-looking front
	_box(body, Vector3(0.8, 0.45, 1.4), Vector3(-0.85, 0.6, -0.2), paint.darkened(0.1))
	_box(body, Vector3(0.8, 0.05, 0.1), Vector3(-0.85, 0.82, 0.55), paint)
	_box(body, Vector3(0.7, 0.55, 0.08), Vector3(-0.85, 1.05, 0.4), GLASS)
	_box(body, Vector3(0.9, 0.06, 1.3), Vector3(-0.85, 1.55, -0.3), paint.lightened(0.1))
	for z in [0.35, -0.95]:
		_box(body, Vector3(0.05, 0.7, 0.05), Vector3(-1.22, 1.2, z), CHROME)
		_box(body, Vector3(0.05, 0.7, 0.05), Vector3(-0.48, 1.2, z), CHROME)
	_box(body, Vector3(0.1, 0.1, 1.5), Vector3(-0.45, 0.55, -0.2), DARK)  # strut to the bike
	_lamps(root, body, 1.4, -1.0, 0.2, 0.95)


## A trail bike: high mudguards, a tank, a long seat, a rack behind.
static func _motorcycle(root: Node3D, body: Node3D, paint: Color) -> void:
	_wheel(body, Vector3(0, 0.36, 0.7), 0.36, 0.13)
	_wheel(body, Vector3(0, 0.36, -0.68), 0.36, 0.17)
	_box(body, Vector3(0.22, 0.28, 0.7), Vector3(0, 0.5, 0.0), DARK)  # engine
	_box(body, Vector3(0.28, 0.06, 0.3), Vector3(0, 0.4, 0.05), CHROME)
	_box(body, Vector3(0.34, 0.26, 0.5), Vector3(0, 0.82, 0.18), paint)  # tank
	_box(body, Vector3(0.28, 0.1, 0.78), Vector3(0, 0.85, -0.42), DARK)  # seat
	_box(body, Vector3(0.24, 0.06, 0.4), Vector3(0, 0.8, -0.86), paint.darkened(0.1))  # rear guard
	_box(body, Vector3(0.22, 0.06, 0.45), Vector3(0, 0.8, 0.74), paint)  # front guard
	for sx in [-1.0, 1.0]:
		var fork := _box(body, Vector3(0.06, 0.8, 0.06), Vector3(sx * 0.1, 0.75, 0.6), CHROME)
		fork.rotation.x = -0.32
	_box(body, Vector3(0.74, 0.05, 0.05), Vector3(0, 1.16, 0.46), DARK)  # handlebar
	for sx in [-1.0, 1.0]:
		_box(body, Vector3(0.14, 0.08, 0.08), Vector3(sx * 0.34, 1.16, 0.46), TYRE)  # grips
	_box(body, Vector3(0.1, 0.1, 0.6), Vector3(-0.18, 0.46, -0.6), CHROME)  # exhaust
	_box(body, Vector3(0.4, 0.04, 0.3), Vector3(0, 0.94, -0.915), CHROME)  # rack
	_lamps(root, body, 0.72, -1.04, 0.07, 1.0)


## Four fat tyres, racks front and back, handlebars.
static func _quad(root: Node3D, body: Node3D, paint: Color) -> void:
	for sx in [-1.0, 1.0]:
		for z in [0.65, -0.65]:
			_wheel(body, Vector3(sx * 0.46, 0.34, z), 0.34, 0.32)
	_box(body, Vector3(0.6, 0.3, 1.5), Vector3(0, 0.6, 0), DARK)  # frame and engine
	_box(body, Vector3(0.62, 0.26, 0.6), Vector3(0, 0.84, 0.3), paint)  # tank
	_box(body, Vector3(0.44, 0.14, 0.8), Vector3(0, 0.88, -0.38), DARK)  # seat
	for sx in [-1.0, 1.0]:
		for z in [0.65, -0.65]:
			_box(body, Vector3(0.4, 0.07, 0.62), Vector3(sx * 0.42, 0.74, z), paint.darkened(0.08))  # mudguards
	for z in [0.88, -0.88]:  # racks
		_box(body, Vector3(0.9, 0.05, 0.05), Vector3(0, 0.92, z), CHROME)
		_box(body, Vector3(0.9, 0.05, 0.05), Vector3(0, 0.92, z - signf(z) * 0.3), CHROME)
		for sx in [-0.42, 0.0, 0.42]:
			_box(body, Vector3(0.05, 0.05, 0.34), Vector3(sx, 0.92, z - signf(z) * 0.15), CHROME)
	_box(body, Vector3(0.1, 0.35, 0.1), Vector3(0, 1.05, 0.4), DARK)
	_box(body, Vector3(0.95, 0.06, 0.06), Vector3(0, 1.22, 0.38), DARK)  # handlebar
	_lamps(root, body, 0.96, -0.98, 0.18, 0.78)


## Short open 4x4: flat bonnet, upright windscreen, roll bar, spare wheel on the back.
static func _jeep(root: Node3D, body: Node3D, paint: Color) -> void:
	_wheels4(body, 0.8, 1.25, -1.2, 0.44)
	_box(body, Vector3(1.5, 0.14, 3.5), Vector3(0, 0.55, 0), DARK)  # chassis
	_box(body, Vector3(1.4, 0.45, 1.1), Vector3(0, 0.9, 1.25), paint)  # bonnet
	_box(body, Vector3(1.1, 0.34, 0.08), Vector3(0, 0.9, 1.83), DARK)  # grille
	for i in 5:
		_box(body, Vector3(0.06, 0.3, 0.06), Vector3(-0.4 + i * 0.2, 0.9, 1.87), CHROME)
	for sx in [-1.0, 1.0]:
		_box(body, Vector3(0.12, 0.6, 2.4), Vector3(sx * 0.79, 0.92, -0.65), paint.darkened(0.06))  # sides
		for z in [1.25, -1.2]:
			_box(body, Vector3(0.34, 0.1, 1.0), Vector3(sx * 0.78, 0.96, z), DARK)  # flared guards
		_box(body, Vector3(0.08, 0.75, 0.08), Vector3(sx * 0.72, 1.5, 0.66), DARK)  # windscreen posts
		_box(body, Vector3(0.1, 0.9, 0.1), Vector3(sx * 0.74, 1.6, -0.6), DARK)  # roll bar
	_box(body, Vector3(1.52, 0.6, 0.12), Vector3(0, 0.92, -1.84), paint.darkened(0.06))  # tailgate
	_box(body, Vector3(1.5, 0.6, 0.1), Vector3(0, 0.95, 0.68), paint.darkened(0.1))  # firewall
	_box(body, Vector3(1.52, 0.08, 0.08), Vector3(0, 1.86, 0.66), DARK)
	_box(body, Vector3(1.4, 0.5, 0.05), Vector3(0, 1.55, 0.66), GLASS)
	_box(body, Vector3(1.58, 0.1, 0.1), Vector3(0, 2.05, -0.6), DARK)
	for z in [0.0, -1.0]:
		_box(body, Vector3(1.3, 0.14, 0.5), Vector3(0, 0.82, z), DARK)  # seats
		_box(body, Vector3(1.3, 0.55, 0.12), Vector3(0, 1.15, z - 0.28), DARK)
	var spare := MeshInstance3D.new()
	var tyre := CylinderMesh.new()
	tyre.top_radius = 0.4
	tyre.bottom_radius = 0.4
	tyre.height = 0.24
	tyre.radial_segments = 12
	spare.mesh = tyre
	spare.rotation.x = PI * 0.5
	spare.position = Vector3(0.2, 1.05, -2.0)
	spare.material_override = _mat(TYRE)
	body.add_child(spare)
	_box(body, Vector3(1.75, 0.18, 0.18), Vector3(0, 0.6, 1.9), CHROME)
	_box(body, Vector3(1.75, 0.18, 0.18), Vector3(0, 0.6, -1.9), CHROME)
	_lamps(root, body, 1.9, -1.9, 0.52, 1.0)


static func _van(root: Node3D, body: Node3D, paint: Color) -> void:
	_wheels4(body, 0.9, 1.6, -1.6, 0.4)
	_box(body, Vector3(2.0, 0.7, 5.2), Vector3(0, 0.8, 0), paint)
	_box(body, Vector3(1.9, 1.0, 4.2), Vector3(0, 1.65, -0.5), paint.lightened(0.04))  # box body
	_box(body, Vector3(1.84, 0.7, 1.2), Vector3(0, 1.5, 1.9), paint.darkened(0.04))  # short nose
	_box(body, Vector3(1.8, 0.5, 0.08), Vector3(0, 1.8, 1.7), GLASS)  # windscreen
	for sx in [-1.0, 1.0]:
		_box(body, Vector3(0.06, 0.45, 1.4), Vector3(sx * 0.96, 1.85, 0.2), GLASS)
		_box(body, Vector3(0.06, 0.45, 1.2), Vector3(sx * 0.96, 1.85, -1.4), GLASS)
	_box(body, Vector3(1.8, 0.08, 4.0), Vector3(0, 2.2, -0.5), paint.darkened(0.2))
	_box(body, Vector3(2.04, 0.14, 0.14), Vector3(0, 0.55, 2.6), CHROME)
	_box(body, Vector3(2.04, 0.14, 0.14), Vector3(0, 0.55, -2.6), CHROME)
	_lamps(root, body, 2.6, -2.6, 0.7, 0.92)
