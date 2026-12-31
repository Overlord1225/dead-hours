extends Node3D
## Interaction point at the back of a car. Opens the trunk as a searchable container.

var vehicle_id := ""


func _ready() -> void:
	add_to_group("interactables")


func prompt() -> String:
	return "Search trunk"


func verb(_player: Node) -> String:
	return "SEARCH"


func interact(player: Node) -> void:
	player.show_emote("search")
	get_tree().current_scene.open_container.rpc_id(1, vehicle_id + "_trunk", "trunk")
