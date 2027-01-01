extends Node3D
## An item lying on the ground. State lives in world.gd; this node is just the visual + pickup prompt.

const WeaponModels := preload("res://scripts/weapon_models.gd")
const ItemModels := preload("res://scripts/item_models.gd")
const GROUND_SIZE := 1.25  # a little over life size, to be made out from the camera
const STONE_SIZE := 2.4  # stones are small and the colour of the road: larger still
const OUTLINE_WIDTH := 0.03  # m, the rim round a heap of stones

static var _rim: StandardMaterial3D

var gid := 0
var item_id := ""
var mods := 0  # a gun's attachments
var count := 1


func _ready() -> void:
	add_to_group("interactables")
	if WeaponModels.has(item_id) and item_id != "stone":  # stones lie in a heap of their own (item_models.gd)
		_lie_down()
		return
	var thing := ItemModels.build_item(item_id)
	thing.scale = Vector3.ONE * (STONE_SIZE if item_id == "stone" else GROUND_SIZE)
	thing.rotation.y = fmod(gid * 2.4, TAU)
	add_child(thing)
	if item_id == "stone":
		_outline(thing)


## A bright rim, so that stones are made out on the road.
func _outline(thing: Node3D) -> void:
	if _rim == null:
		_rim = StandardMaterial3D.new()
		_rim.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_rim.cull_mode = BaseMaterial3D.CULL_FRONT
		_rim.grow = true
		_rim.grow_amount = OUTLINE_WIDTH / STONE_SIZE
		_rim.albedo_color = Color(0.96, 0.84, 0.35)
	var meshes: Array = thing.find_children("*", "MeshInstance3D", true, false)
	if thing is MeshInstance3D:
		meshes.append(thing)
	for m: MeshInstance3D in meshes:
		m.material_overlay = _rim


## A weapon or an attachment, flat on the ground, turned by chance but the same for everyone.
func _lie_down() -> void:
	var item := WeaponModels.build(item_id, mods)
	item.scale = Vector3.ONE * GROUND_SIZE
	var box := item.mesh.get_aabb()
	var lie := Basis(Vector3.BACK, PI * 0.5) if item_id in WeaponModels.FORWARD else Basis(Vector3.RIGHT, PI * 0.5)
	var flat := Transform3D(Basis(Vector3.UP, fmod(gid * 2.4, TAU)) * lie, Vector3.ZERO)
	var low := (flat * box).position.y * GROUND_SIZE
	var middle := flat * box.get_center() * GROUND_SIZE
	item.transform = Transform3D(flat.basis.scaled(Vector3.ONE * GROUND_SIZE), Vector3(-middle.x, 0.03 - low, -middle.z))
	add_child(item)


func prompt() -> String:
	return "Pick up %s x%d" % [ItemDB.item_name(item_id), count]


func verb(_player: Node) -> String:
	return "PICK UP"


func interact(_player: Node) -> void:
	get_tree().current_scene.request_pickup.rpc_id(1, gid)
