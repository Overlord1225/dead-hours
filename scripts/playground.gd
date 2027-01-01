extends Node3D
## What the playtest world adds to a map whose map.json has "playground": {signs: [{text, x, z}], lines: [[x, z, w, d]],
## dummies: [[x, z]]}. Every peer builds the same from the map. Other maps never make this node.

const Dummy := preload("res://scripts/dummy.gd")
const PAINT := Color(0.95, 0.9, 0.55)

var world: Node


func _init(world_: Node) -> void:
	world = world_
	name = "Playground"


func _ready() -> void:
	var data: Dictionary = world.map.playground
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = PAINT
	for r in data.get("lines", []):
		var mesh := BoxMesh.new()
		mesh.size = Vector3(r[2], 0.02, r[3])
		mesh.material = paint
		var line := MeshInstance3D.new()
		line.mesh = mesh
		line.position = Vector3(r[0] + r[2] * 0.5, 0.05, r[1] + r[3] * 0.5)
		add_child(line)
	for s in data.get("signs", []):
		var l := Label3D.new()
		l.text = s["text"]
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.font_size = int(s.get("size", 96))
		l.outline_size = 24
		l.pixel_size = 0.008
		l.modulate = PAINT
		l.position = Vector3(s["x"], float(s.get("y", 2.4)), s["z"])
		add_child(l)
	var spots: Array = data.get("dummies", [])
	for i in spots.size():
		var d := Dummy.new()
		d.name = "Dummy%d" % i  # the same on every peer: hits are told by node path
		d.position = Vector3(spots[i][0], 0.0, spots[i][1])
		d.add_to_group("zombies")
		d.set_meta("kind", "zombie")
		world.entities.add_child(d)


## Host, new world only: the first door of the house is locked and the others are boarded, to break in by either.
static func shut_house(w: Node) -> void:
	for b in w.map.large_buildings():
		var doors: Array = b["doors"]
		for i in doors.size():
			w.door_locks[doors[i]["id"]] = i == 0
			w.door_barricade[doors[i]["id"]] = 0 if i == 0 else w.BreakIn.BOARD_HP


## A crate's items with each ["type:<item type>", stacks] turned into a full stack of every item of that type.
static func expand(items: Array, db: Node) -> Array:
	var out: Array = []
	for entry in items:
		var what := str(entry[0])
		if not what.begins_with("type:"):
			out.append(entry)
			continue
		for id in db.ITEMS:
			if db.ITEMS[id]["type"] == what.substr(5):
				out.append([id, int(db.ITEMS[id].get("stack", 1)) * int(entry[1])])
	return out
