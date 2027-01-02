extends StaticBody3D
## 3D door. World state (open, barricade) lives in world.gd; this node only shows it.
## Body origin is at floor level, centered in the doorway. The leaf swings around its left hinge.

const WALL := preload("res://scripts/wall.gd")

const SIZE := Vector3(2.0, 2.4, 0.2)
const LEAF_H := 2.39  # of the leaf and the posts as drawn: just under the wall top, so the two do not flicker
# Looks only. The walls reach 0.15 m into each side of the 2 m gap, so the leaf hangs inside that.
const LEAF_W := 1.62
# m from the middle of the doorway to the hinge: open, the leaf and its knobs stand clear of the wall beside it.
# tools/suburb_templates.py keeps furniture out of the swing from the same number (LEAF_AT).
const HANG := 0.7
static var _meshes := {}  # size and colour -> BoxMesh, shared by every door
const LEAF_COLOR := Color(0.09, 0.42, 0.45)  # unlike any wall, floor or piece of furniture
const TRIM_COLOR := Color(0.95, 0.85, 0.55)
const JAMB_W := 0.16
const JAMB_CUT_H := 0.85  # the posts stand above a cut wall, so the doorway shows from anywhere
const GEOM := preload("res://scripts/building_geometry.gd")
const Fx := preload("res://scripts/fx.gd")
const OUTLINE_RANGE := 6.0  # m: a shut door this near shows through what covers it
const MARK_RANGE := 14.0  # m: a door the camera cannot see is marked this near to the player
const OUTLINE_D := 0.44  # thicker than leaf, knob and jambs, so that a door in plain sight is not tinted
# Drawn only where something is in front of the door, and never over a character (character_model.gd marks them).
const OUTLINE_CODE := """
shader_type spatial;
render_mode unshaded, depth_test_inverted, depth_draw_never, shadows_disabled, fog_disabled;
stencil_mode read, compare_not_equal, 1;

uniform vec2 half_size;

varying vec3 at;
varying vec3 facing;

void vertex() {
	at = VERTEX;
	facing = NORMAL;
}

void fragment() {
	if (abs(facing.z) < 0.5) {
		discard;  // only the two broad faces: a door shape, not a box
	}
	vec2 edge = half_size - abs(at.xy);
	ALBEDO = vec3(1.0, 0.82, 0.42);
	ALPHA = min(edge.x, edge.y) < 0.08 ? 0.75 : 0.2;
}
"""
static var _outline_mat: ShaderMaterial

var id := ""
var open := false
var barricade := 0
var locked := false
var cut := false
var inner := false  # between two rooms: outlined only for someone in its building
var hinge := -1.0  # the end of the doorway the leaf hangs on, -1 or +1 along its own x

const SWING_S := 0.18  # seconds the leaf takes to swing

var outward := 0.0  # the way it swings, +1 or -1 along its own z; 0 until it is in a world that knows
var _outline: MeshInstance3D
var _mark: Label3D
var _col: CollisionShape3D
var _pivot: Node3D
var _planks: MeshInstance3D
var _jambs: Array[MeshInstance3D] = []
var _lintel: MeshInstance3D
var gone := false  # torn off its hinges for good (destroy)
var _wreck: Node3D  # the leaf as it came off
var _high: Array[MeshInstance3D] = []  # torn bits up the frame, hidden when it is cut down

const FALL_S := 0.7
const WOOD := Color(0.62, 0.45, 0.24)  # where it is freshly split


func _ready() -> void:
	add_to_group("doors")
	add_to_group("barriers")  # while shut: an open door has no collision
	add_to_group("interactables")
	set_meta("bash_id", "d:" + id)

	_col = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = SIZE
	_col.shape = shape
	_col.position.y = SIZE.y * 0.5
	add_child(_col)

	_pivot = Node3D.new()
	_pivot.position = Vector3(hinge * HANG, 0, 0)
	add_child(_pivot)
	var mid := -hinge * HANG  # of the leaf, from its hinge
	_part(_pivot, Vector3(LEAF_W, LEAF_H, SIZE.z), Vector3(mid, LEAF_H * 0.5, 0), LEAF_COLOR)
	# A bright top edge and a knob on both sides: they show on a leaf that is shut, open or cut down.
	_part(_pivot, Vector3(LEAF_W, 0.08, SIZE.z + 0.04), Vector3(mid, LEAF_H - 0.05, 0), TRIM_COLOR)
	_part(_pivot, Vector3(0.14, 0.14, SIZE.z + 0.08), Vector3(mid - hinge * (LEAF_W * 0.5 - 0.2), 1.1, 0), TRIM_COLOR)
	# The frame: two posts, a lintel and a threshold that stays when the leaf has swung away.
	for x in [-1.0, 1.0]:
		_jambs.append(_part(self, Vector3(JAMB_W, LEAF_H, 0.42), Vector3(x * (LEAF_W + JAMB_W) * 0.5, LEAF_H * 0.5, 0), TRIM_COLOR))
	# Under the wall top, not on it: it reaches past the wall and would stick out of a low roof.
	_lintel = _part(self, Vector3(LEAF_W + JAMB_W * 2.0, 0.16, 0.42), Vector3(0, SIZE.y - 0.11, 0), TRIM_COLOR)
	_part(self, Vector3(LEAF_W, 0.08, 0.7), Vector3(0, 0.04, 0), TRIM_COLOR.darkened(0.25))

	_planks = MeshInstance3D.new()
	var pbox := BoxMesh.new()
	pbox.size = Vector3(SIZE.x + 0.2, 0.25, 0.35)
	_planks.mesh = pbox
	_planks.position = Vector3(0, 1.2, 0)
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.65, 0.45, 0.25)
	_planks.material_override = pmat
	_planks.visible = false
	add_child(_planks)
	_add_outline()
	_add_mark()
	set_cut(cut)
	apply_state(open, barricade, true)


## The door's shape, seen through the walls and roofs that cover it.
func _add_outline() -> void:
	if _outline_mat == null:
		var shader := Shader.new()
		shader.code = OUTLINE_CODE
		_outline_mat = ShaderMaterial.new()
		_outline_mat.shader = shader
		_outline_mat.set_shader_parameter("half_size", Vector2(LEAF_W, SIZE.y) * 0.5)
	var box := BoxMesh.new()
	box.size = Vector3(LEAF_W, SIZE.y, OUTLINE_D)
	_outline = MeshInstance3D.new()
	_outline.mesh = box
	_outline.material_override = _outline_mat
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_outline.position.y = SIZE.y * 0.5
	_outline.visible = false
	add_child(_outline)
	var timer := Timer.new()
	timer.wait_time = 0.2
	timer.autostart = true
	timer.timeout.connect(_update_outline)
	add_child(timer)


## The marker over a door that cannot be seen.
func _add_mark() -> void:
	_mark = Label3D.new()
	_mark.text = "▼"
	_mark.font_size = 96
	_mark.outline_size = 24
	_mark.pixel_size = 0.006
	_mark.modulate = TRIM_COLOR
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.no_depth_test = true
	_mark.render_priority = 105  # over the darkness indoors (indoor_view.gd)
	_mark.outline_render_priority = 104
	_mark.position.y = SIZE.y + 0.5
	_mark.visible = false
	add_child(_mark)


## A shut door that cannot be seen is outlined and marked: for someone in its building, one in the rooms in sight,
## for someone outdoors an outer door.
func _update_outline() -> void:
	var player := get_tree().get_first_node_in_group("local_player") as Node3D
	var world := get_tree().current_scene
	var show := not open and player != null and world != null and world.has_method("camera_hides") \
		and player.global_position.distance_to(global_position) < MARK_RANGE \
		and GEOM.same_level(player.global_position.y, global_position.y)
	if show:
		var home: Rect2 = world.building_at(player.global_position)
		show = home.has_point(Vector2(global_position.x, global_position.z)) and world.can_see(global_position) \
			if home.has_area() else not inner
	if show:
		var flat: Vector3 = player.cam.global_basis.z * Vector3(1, 0, 1)
		show = world.camera_hides(global_position + Vector3(0, 1.2, 0) + flat.normalized() * 0.25, self)
	_mark.visible = show
	_outline.visible = show and player.global_position.distance_to(global_position) < OUTLINE_RANGE


## The side to swing to: out of the building, else the side with less standing near the doorway.
func _find_outward() -> void:
	var world := get_tree().current_scene
	if outward != 0.0 or world == null or not world.has_method("is_indoors") or not is_inside_tree():
		return
	var inside: Array = [1.0, -1.0].map(func(s): return world.is_indoors(global_transform * Vector3(0, 0, s)))
	if inside[0] != inside[1]:
		outward = -1.0 if inside[0] else 1.0
		return
	var near := [0, 0]
	for n in get_tree().get_nodes_in_group("interactables"):
		if n == self or not n is Node3D:
			continue
		var local: Vector3 = global_transform.affine_inverse() * n.global_position
		if absf(local.x) < 1.6 and absf(local.z) < 1.8 and absf(local.y) < 1.0:
			near[0 if local.z > 0.0 else 1] += 1
	outward = 1.0 if near[0] <= near[1] else -1.0


func _swing(silent: bool) -> void:
	_find_outward()
	# With the hinge on the left (-1), a negative turn carries the leaf to +z.
	var to := (hinge * PI * 0.5 * (outward if outward != 0.0 else 1.0)) if open else 0.0
	if silent:
		_pivot.rotation.y = to
	else:
		create_tween().tween_property(_pivot, "rotation:y", to, SWING_S)


## Torn off for good: the split leaf falls to `side` (-1 or +1 along its own z) and stays on the floor, the frame
## splintered where the hinges were. `silent` for one that was already so.
func destroy(side: int, silent: bool = false) -> void:
	if gone:
		return
	gone = true
	remove_from_group("interactables")
	if _pivot == null:
		return
	_pivot.visible = false
	_outline.visible = false
	_mark.visible = false
	var wood := LEAF_COLOR.darkened(0.25)
	var dark := Color(0.06, 0.04, 0.03)
	_wreck = Node3D.new()
	add_child(_wreck)
	var half := LEAF_W * 0.5
	# Two boards of the lower half split apart, and what is left above them.
	_part(_wreck, Vector3(half - 0.07, 1.25, SIZE.z), Vector3(-half * 0.5 - 0.03, 0.63, 0), wood).rotation.z = 0.04
	_part(_wreck, Vector3(half - 0.12, 0.95, SIZE.z), Vector3(half * 0.5 + 0.08, 0.48, 0), wood).rotation.z = -0.09
	_part(_wreck, Vector3(LEAF_W - 0.1, 0.9, SIZE.z), Vector3(0.04, 1.86, 0), wood).rotation.z = 0.06
	for i in 7:  # the jagged break
		var x := -half + 0.14 + i * (LEAF_W - 0.28) / 6.0
		_part(_wreck, Vector3(0.07, 0.22 + 0.13 * (i % 3), SIZE.z * 0.7), Vector3(x, 1.32 - 0.07 * (i % 2), 0), WOOD).rotation.z = 0.35 * (i % 3 - 1)
	for face in [-1.0, 1.0]:  # cracks and boot marks on both sides
		var z: float = face * (SIZE.z * 0.5 + 0.005)
		_part(_wreck, Vector3(0.04, 0.8, 0.01), Vector3(-0.3, 1.85, z), dark).rotation.z = 0.5
		_part(_wreck, Vector3(0.03, 0.5, 0.01), Vector3(-0.1, 2.0, z), dark).rotation.z = -0.6
		_part(_wreck, Vector3(0.24, 0.3, 0.01), Vector3(0.22, 1.72, z), dark).rotation.z = 0.25
	_part(_wreck, Vector3(0.14, 0.14, SIZE.z + 0.08), Vector3(-hinge * (half - 0.2), 1.1, 0), TRIM_COLOR.darkened(0.4))
	var jamb_x := hinge * (LEAF_W * 0.5 - 0.02)
	for y in [0.35, 1.2, 2.0]:  # torn hinges and splinters on the post
		var plate := _part(self, Vector3(0.07, 0.16, 0.1), Vector3(jamb_x, y, side * 0.1), dark)
		plate.rotation.z = 0.5 * hinge
		var spike := _part(self, Vector3(0.22, 0.05, 0.06), Vector3(jamb_x - hinge * 0.08, y + 0.14, side * 0.12), WOOD)
		spike.rotation = Vector3(0, 0.4, 0.6 * hinge)
		if y > JAMB_CUT_H:
			_high.append_array([plate, spike])
	for i in 6:  # chips on the floor
		var chip := _part(self, Vector3(0.24, 0.03, 0.05), Vector3(-0.65 + i * 0.26, 0.09, side * (0.3 + 0.17 * ((i * 5) % 4))), WOOD)
		chip.rotation.y = i * 1.3
	for bit in _high:
		bit.visible = not cut
	var lie := Vector3(side * PI * 0.5, 0.12 * hinge, 0)
	var rest := Vector3(-0.1 * hinge, SIZE.z * 0.5 + 0.02, side * 0.12)
	if silent:
		_wreck.rotation = lie
		_wreck.position = rest
		return
	Sfx.play("door", global_position)
	var world := get_tree().current_scene
	Fx.spray(world, global_position + Vector3(0, 1.2, 0), global_basis.z * side * 1.5, 0.8, 22, WOOD, 0.07, 8.0, 0.9)
	var tween := create_tween().set_parallel()
	tween.tween_property(_wreck, "rotation", lie, FALL_S).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tween.tween_property(_wreck, "position", rest, FALL_S * 0.6)
	var land := global_transform * Vector3(0, 0.1, side * 1.2)
	tween.chain().tween_callback(func(): Fx.puff(world, land, Fx.DUST, 0.2, 0.8))


## A box of one colour under `parent`.
func _part(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var key := [size, color]
	if not _meshes.has(key):
		var mesh := BoxMesh.new()
		mesh.size = size
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color.lerp(Color(0.2, 0.15, 0.1), 0.35)  # grubby, like the walls beside it
		mesh.material = mat
		_meshes[key] = mesh
	var part := MeshInstance3D.new()
	part.mesh = _meshes[key]
	part.position = at
	parent.add_child(part)
	return part


## Cut down like the walls around it (wall.gd). Collision never changes.
func set_cut(on: bool) -> void:
	cut = on
	if _pivot == null:
		return
	var share: float = WALL.CUT_H / SIZE.y if on else 1.0
	_pivot.scale.y = share
	_planks.scale.y = share
	_planks.position.y = 1.2 * share
	for jamb in _jambs:
		jamb.scale.y = JAMB_CUT_H / LEAF_H if on else 1.0
		jamb.position.y = (JAMB_CUT_H if on else LEAF_H) * 0.5
	_lintel.visible = not on
	for bit in _high:
		bit.visible = not on


func apply_state(is_open: bool, bar: int, silent: bool = false, is_locked: bool = false) -> void:
	if not silent and is_open != open:
		Sfx.play("door", global_position)
	open = is_open
	barricade = bar
	locked = is_locked
	if _col == null:
		return  # not in the tree yet (chunk builder sets the state first): _ready applies it
	_col.set_deferred("disabled", open)
	# Deferred when it comes with its chunk, which the world does not know yet.
	if silent:
		_swing.call_deferred(true)
	else:
		_swing(false)
	_planks.visible = barricade > 0 and not open
	if open:
		_outline.visible = false
		_mark.visible = false
	get_tree().call_group("indoor_view", "dirty")


func prompt() -> String:
	if barricade > 0:
		return "Barricaded"
	if locked and not open:
		return "Locked"
	return "Close door" if open else "Open door"


## Short action word for the USE button (at most 8 characters).
func verb(player: Node) -> String:
	match _how(player):
		"planks":
			return "PLANKS"
		"pry":
			return "PRY"
		"bash":
			return "BASH"
		"pick":
			return "PICK"
	return "CLOSE" if open else "OPEN"


func interact(player: Node) -> void:
	var how := _how(player)
	if locked and not open and how != "open":
		Sfx.play("locked", global_position)
		player.toast("The door is locked")
	if how == "open":
		player.show_emote("door")
		get_tree().current_scene.request_door.rpc_id(1, id)
	else:
		player.start_break(self, how)


## Whether `player` can turn its lock: a shut outer door, from inside.
func can_lock(player: Node) -> bool:
	var world := get_tree().current_scene
	return not open and not id.contains("_r") and not world.broken_locks.has(id) and world.is_indoors(player.position)


func toggle_lock(player: Node) -> void:
	var was := locked  # on the host the request changes it at once
	get_tree().current_scene.request_lock.rpc_id(1, id, not was)
	player.toast("Unlocked" if was else "Locked")


## What USE does for `player`: "open" (or close), "planks", "pry", "pick" or "bash". Nothing in the bag is needed:
## without a tool or a weapon the planks come off by hand and the door gives to a shoulder (break_in.gd).
func _how(player: Node) -> String:
	var tool: bool = player.inv.count_of("hammer") > 0 or player.inv.count_of("crowbar") > 0  # a hammer is risky
	if barricade > 0:
		return "planks" if tool or not player.has_melee() else "bash"
	if not locked or open or get_tree().current_scene.is_indoors(player.position):
		return "open"  # a lock opens by hand from inside
	if player.inv.count_of("lockpick") > 0:
		return "pick"
	return "pry" if tool else "bash"
