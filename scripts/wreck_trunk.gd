extends Node3D
## Interaction point at the back of a wreck at the roadside. Its trunk holds what any trunk might, once: containers
## never refill. Some lids are jammed and take a hammer or a crowbar.

const Extras := preload("res://scripts/loot_extras.gd")
const BreakIn := preload("res://scripts/break_in.gd")
const Opening := preload("res://scripts/opening.gd")
const BACK := 2.3  # m from the middle of the wreck to just behind it (its bonnet points along local +x)

var cid := ""


## The point behind a wreck of exterior.gd ({at, yaw}).
static func make(wreck: Dictionary) -> Node3D:
	var n: Node3D = (load("res://scripts/wreck_trunk.gd") as GDScript).new()
	var at: Vector2 = wreck["at"]
	var yaw: float = wreck["yaw"]
	n.cid = Extras.wreck_id(at)
	n.position = Vector3(at.x - cos(yaw) * BACK, 0.8, at.y + sin(yaw) * BACK)
	n.rotation.y = yaw + PI * 0.5  # its back (-z) points away from the wreck, as a car's trunk does
	return n


func _ready() -> void:
	add_to_group("interactables")
	add_to_group("wreck_trunks")
	add_to_group("openables")


func open_id() -> String:
	return cid


func set_open(on: bool) -> void:
	Opening.set_on(self, on, "trunk", Vector3(1.8, 1.0, 4.4))  # a sedan's
	var lid := get_node_or_null("Opening") as Node3D
	if lid != null:
		lid.rotation.y = PI


## Nothing left to do once it was seen empty, so it leaves USE to whatever else is near.
func wants(_player: Node) -> bool:
	return not get_tree().current_scene.is_known_empty(cid)


func _jammed() -> bool:
	return Extras.stuck(GameState.world_seed, cid) and not get_tree().current_scene.opened_trunks.has(cid)


func prompt() -> String:
	return "Pry open the trunk" if _jammed() else "Search the wreck's trunk"


func verb(_player: Node) -> String:
	return "PRY" if _jammed() else "SEARCH"


func interact(player: Node) -> void:
	var world := get_tree().current_scene
	if _jammed():
		if not player._has_pry_tool():
			player.toast("The lid is jammed. A hammer or crowbar would open it")
			return
		player.start_break(self, "trunk")
		return
	_search(player)


## The jammed lid has given (player.gd).
func open_lid(player: Node) -> void:
	get_tree().current_scene.opened_trunks[cid] = true
	_search(player)


func _search(player: Node) -> void:
	var world := get_tree().current_scene
	player.show_emote(Opening.motion("trunk"))
	world.open_container.rpc_id(1, cid, "trunk")
