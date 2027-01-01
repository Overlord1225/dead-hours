extends Node3D
## The body a killed zombie leaves. World state lives in world.gd; this node only shows it: no collision,
## nothing to hit, and it never moves. Bodies rot, and staying by them makes a player sick (player.gd).

const ModelScript := preload("res://scripts/character_model.gd")
const Anim := preload("res://scripts/anim.gd")
const JUST_NOW := 0.03  # game hours within which a new body is still falling
const GEOM := preload("res://scripts/building_geometry.gd")

const FRESH_HOURS := 24.0  # game hours until a body rots
const GONE_HOURS := 72.0  # game hours until nothing is left
const MAX := 40  # the oldest goes first: phones
const NEAR := 1.2  # m from a fresh body that counts as staying by it
const NEAR_ROTTEN := 2.0
const SICK_AFTER := 20.0  # s by fresh bodies until a player is sick
const SICK_AFTER_ROTTEN := 10.0
const ROT_TINT := Color(0.18, 0.24, 0.14)

# Getting rid of a body: "burn" takes matches and is heard, "bury" takes a shovel, outdoors at ground level.
const REACH := 2.2
const SECONDS := {"burn": 4.0, "bury": 10.0}
const BURN_NOISE := 18.0  # burying makes none
const FIRE_SECONDS := 15.0
const BURY_STAMINA := 25.0
const BURY_WEAR := 4  # durability off the shovel

var cid := 0
var zombie_name := ""  # the clothes are chosen by the zombie's name
var born := 0.0  # GameState.abs_hours() of the death
var crawler := false  # it had lost a leg
var searched := false  # this player has looked in its pockets

var _model: Node3D
var _rotten := false
var _falling := 0.0  # s of the fall left to show


func _ready() -> void:
	add_to_group("corpses")
	add_to_group("interactables")
	_model = ModelScript.new()
	add_child(_model)
	_model.setup_dead(zombie_name, false)  # not posed as a zombie: the arms lie by its sides
	_model.set_crawler(crawler)
	if not crawler and GameState.abs_hours() - born < JUST_NOW:
		_falling = Anim.seconds("death")
		_model.set_dead(true, true)
	else:
		_settle()
	_process(0.0)


## Lies still for good: nothing more to work out.
func _settle() -> void:
	_falling = 0.0
	_model.set_process(false)
	_model.whole()
	_model.lie()


## The container of its pockets (loot_extras.gd).
func pockets() -> String:
	return "body_%d" % cid  # not "c_": map containers are c_<x>_<z>_<k>


## False once the pockets were seen empty and the player has nothing to use on it, so it leaves the USE button to a door.
func wants(player: Node) -> bool:
	return visible and (how_for(player) != "" or not get_tree().current_scene.is_known_empty(pockets()))


## Searched first. With nothing to burn or bury it with, it can be searched again while something is left in it.
func _search_first(player: Node) -> bool:
	return not get_tree().current_scene.is_known_empty(pockets()) and (not searched or how_for(player) == "")


## The shovel in hand buries, else matches burn, else a shovel in the bag buries. "" with neither.
static func how_for(player: Node) -> String:
	if str(player.inv.equipped.get("id", "")) == "shovel":
		return "bury"
	if player.inv.count_of("matches") > 0:
		return "burn"
	return "bury" if player.inv.count_of("shovel") > 0 else ""


func prompt() -> String:
	var player := get_tree().get_first_node_in_group("local_player")
	if _search_first(player):
		return "Search the body"
	var both: bool = player.inv.count_of("matches") > 0 and player.inv.count_of("shovel") > 0
	if how_for(player) == "burn":
		return "Burn body (equip the shovel to bury)" if both else "Burn body"
	return "Bury body (put the shovel away to burn)" if both else "Bury body"


func verb(player: Node) -> String:
	return "SEARCH" if _search_first(player) else how_for(player).to_upper()


func interact(player: Node) -> void:
	if _search_first(player):
		searched = true
		player.show_emote("search")
		get_tree().current_scene.open_container.rpc_id(1, pockets(), "body")
		return
	player.start_dispose(self, how_for(player))


func is_rotten() -> bool:
	return GameState.abs_hours() - born >= FRESH_HOURS


func _process(delta: float) -> void:
	if _falling > 0.0:
		_falling -= delta
		if _falling <= 0.0:
			_settle()
	if not _rotten and is_rotten():
		_rotten = true
		_model.tint(ROT_TINT, 0.7)
	var lp := get_tree().get_first_node_in_group("local_player")
	visible = lp == null or position.y - lp.position.y <= GEOM.STOREY * 0.5 and get_tree().current_scene.can_see(position)
