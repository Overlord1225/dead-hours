extends Node3D
## An item lying on the ground. State lives in world.gd; this node is just the visual + pickup prompt.

const WeaponModels := preload("res://scripts/weapon_models.gd")
const GROUND_SIZE := 1.25  # a little over life size, to be made out from the camera

var gid := 0
var item_id := ""
var mods := 0  # a gun's attachments
var count := 1


func _ready() -> void:
	add_to_group("interactables")
	if WeaponModels.has(item_id):
		_lie_down()
		return
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.35, 0.25, 0.35)
	mesh.mesh = box
	mesh.position.y = 0.15
	var mat := StandardMaterial3D.new()
	mat.albedo_color = ItemDB.color_of(item_id)
	mesh.material_override = mat
	add_child(mesh)


## A weapon or an attachment, flat on the ground, turned by chance but the same for everyone.
func _lie_down() -> void:
	var item := WeaponModels.build(item_id, mods)
	item.scale = Vector3.ONE * GROUND_SIZE
	var box := item.mesh.get_aabb()
	var lie := Basis(Vector3.BACK, PI * 0.5) if item_id in WeaponModels.FORWARD else Basis(Vector3.RIGHT, PI * 0.5)
	if item_id == "stone":
		lie = Basis.IDENTITY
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
