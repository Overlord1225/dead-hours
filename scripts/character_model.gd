extends Node3D
## Rounded low-poly humanoid, animated by how fast the parent moves and what it is doing (anim.gd has the poses).
## Works for players and zombies. Emits `step` once per stride for footstep sounds.
## Every part is one mesh with its colours in the vertices. Near by, arms and legs are cut at elbow and knee, so a
## body is 10 draw calls; far away it is 6 again and moves less often.
## The model moves itself: its position and its rotation about x and z belong to the animation, its yaw does not.
## Meshes are cached by look and shared between bodies: zombie looks come from a small set (ZOMBIE_LOOKS).

signal step

const CharData := preload("res://scripts/character_data.gd")
const Extras := preload("res://scripts/character_extras.gd")
const Grit := preload("res://scripts/grit.gd")
const WeaponModels := preload("res://scripts/weapon_models.gd")
const Anim := preload("res://scripts/anim.gd")
const Fx := preload("res://scripts/fx.gd")

const SKIN := Color(0.87, 0.7, 0.55)
const ZOMBIE_SKIN := Color(0.55, 0.68, 0.45)
const ELBOW := 0.30  # m below the shoulder
const KNEE := 0.43  # m below the hip
const BLEND := 20.0  # per second, how fast a body takes up another pose
const NEAR := 12.0  # m from the local player: every frame, jointed
const MID := 22.0  # further off than this it is drawn unjointed
const MID_EVERY := 3  # frames between poses
const FAR_EVERY := 6
const POSE_KEYS := {"el": -0.15, "er": -0.15, "ol": 0.04, "or": 0.04}  # defaults that are not 0
const DOWN_TINT := Color(0.85, 0.18, 0.14)
const DOWN_SHARE := 0.65
const JERK := 0.35  # rad the limbs of a downed body jerk
const JERK_SHARE := 0.35  # of each half second spent jerking
const ARM_LENGTH := 0.62  # shoulder to finger tips
const ARM_HALF := 0.075  # no less than the hand reaches ahead of the arm's axis
const ARM_EASE := 4.0  # rad/s the arms come back up

const DARK := Color(0.13, 0.12, 0.12)
const SOLE := Color(0.62, 0.6, 0.56)
const BLOOD := Color(0.3, 0.05, 0.04)
const SHIRT := Color(0.8, 0.78, 0.72)  # what shows under an open jacket

# The build. Arms reach 0.31 m from the middle at most, inside the collision capsule.
const SEGS := 8  # sides of a body or head
const LIMB_SEGS := 6
const SHOULDER := 1.40  # height of the arm pivots
const HIP := 0.86  # height of the leg pivots
const HEAD_SIZE := 1.05
const HEAD_Y := 1.612
const NECK_SIZE := 1.15
const WIDE := 1.06  # body width
const THICK := 1.12  # limb width
## Body types, looks only: torso width, torso depth, limb width.
const BUILDS := {"slim": [0.9, 0.86, 0.88], "average": [1.0, 1.0, 1.0], "heavy": [1.16, 1.32, 1.18]}

## y, half width, half depth, z offset; chin to crown of a head before HEAD_SIZE
const HEAD := [
	[-0.115, 0.0, 0.0, 0.012], [-0.105, 0.040, 0.045, 0.010], [-0.075, 0.064, 0.072, 0.006], [-0.03, 0.079, 0.090, 0.002],
	[0.02, 0.084, 0.095, 0.0], [0.065, 0.075, 0.084, 0.0], [0.100, 0.048, 0.054, 0.0], [0.115, 0.0, 0.0, 0.0],
]
## Share of the arm a sleeve covers.
const SLEEVES := {"tshirt": 0.42, "long_sleeve": 0.9, "tank": 0.0, "jacket": 0.93, "hoodie": 0.91, "polo": 0.42, "uniform": 0.46, "vest": 0.42,
	"sando": 0.0, "jersey": 0.0, "duster": 0.22, "barong": 0.9}

## What zombies wear: the name picks one, with its colours (see setup_dead).
const ZOMBIE_LOOKS := [
	{"gender": "male", "hair_style": "short", "top_style": "tshirt", "legs_style": "trousers", "shoes": "sneakers"},
	{"gender": "male", "hair_style": "bald", "top_style": "long_sleeve", "legs_style": "shorts", "shoes": "slippers"},
	{"gender": "female", "hair_style": "long", "top_style": "tank", "legs_style": "jeans", "shoes": "shoes"},
	{"gender": "male", "hair_style": "buzz", "top_style": "tshirt", "legs_style": "cargo", "shoes": "boots"},
	{"gender": "female", "hair_style": "ponytail", "top_style": "jacket", "legs_style": "trousers", "shoes": "shoes"},
	{"gender": "male", "hair_style": "curly", "top_style": "long_sleeve", "legs_style": "jeans", "shoes": "slippers"},
	# locals
	{"local": "vendor", "build": "heavy", "gender": "female", "hair_style": "bun", "top_style": "tshirt", "top": "#8c6a7a",
		"legs_style": "shorts", "legs": "#5a4a55", "shoes": "slippers"},
	{"local": "driver", "gender": "male", "hair_style": "buzz", "top_style": "polo", "top": "#3f6f80", "legs_style": "jeans",
		"legs": "#33415c", "shoes": "slippers", "hat": "cap", "belt": "belt_bag"},
	{"local": "student", "build": "slim", "gender": "female", "hair_style": "long", "top_style": "polo", "top": "#bdb9a8",
		"legs_style": "school_skirt", "legs": "#26345c", "shoes": "shoes", "back": "backpack"},
	{"local": "nurse", "gender": "female", "hair_style": "bob", "top_style": "tshirt", "top": "#6fa8a0", "legs_style": "trousers",
		"legs": "#5d9189", "shoes": "shoes", "hat": "nurse"},
	{"local": "police", "gender": "male", "hair_style": "short", "top_style": "uniform", "top": "#33466b", "legs_style": "trousers",
		"legs": "#1f2740", "shoes": "boots", "hat": "police", "belt": "belt"},
]

## How a zombie holds itself and walks, the speed being the same for all: stride rate, leg swing, side sway (rad),
## arms (left, right), forward lean and head tilt (rad).
const GAIT := {"cadence": 1.0, "stride": 1.0, "sway": 0.0, "arms": [-1.4, -1.4], "lean": 0.12}
const GAITS := {
	"vendor": {"cadence": 1.5, "stride": 0.5, "sway": 0.03, "arms": [-1.25, -1.3], "lean": 0.18},  # slow shuffle
	"driver": {"cadence": 0.8, "stride": 1.0, "sway": 0.12, "arms": [-1.55, -1.25], "lean": 0.1},  # sways
	"student": {"cadence": 1.4, "stride": 1.2, "sway": 0.0, "arms": [-1.5, -1.45], "lean": 0.24},  # quick
	"nurse": {"cadence": 1.0, "stride": 0.8, "sway": 0.04, "arms": [-1.3, -1.55], "lean": 0.12, "tilt": 0.45},  # head tilted
	"police": {"cadence": 0.85, "stride": 0.8, "sway": 0.0, "arms": [-1.4, -1.4], "lean": 0.02},  # stiff
}

const LINE_COLOR := Color(0.55, 0.75, 0.95)  # for one without a colour of their own
const SPOTTED := Color(1.0, 0.62, 0.05)
const MASK_CODE := """
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
stencil_mode write, 2;

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
"""
# The body swollen by the width of the line, drawn only outside the mask above: a line, never a filled shape.
const LINE_CODE := """
shader_type spatial;
render_mode unshaded, cull_front, depth_test_inverted, depth_draw_never, shadows_disabled, fog_disabled;
stencil_mode read, compare_not_equal, 2;

uniform vec4 color : source_color;
uniform float grow = 0.025;

void vertex() {
	VERTEX += NORMAL * grow;
}

void fragment() {
	ALBEDO = color.rgb;
	ALPHA = 0.95;
}
"""

static var _mats := {}
static var _meshes := {}
static var _halves := {}  # limb mesh -> [the part above the joint, the part below]
static var _silhouette_mat: StandardMaterial3D
static var _rims := {}  # colour and whether lying -> the zombie's rim
static var _unseen_mat: StandardMaterial3D
static var _line_shaders := {}  # name -> Shader
var team: Variant  # the Color of this player's line, null for none (player.gd)
var friend_shape := 0  # see set_friend_shape
var _mask_mat: ShaderMaterial  # marks the body on screen, so that the line goes around it and never over it
var _line_mats: Array = [null, null]  # the line where something is in front, and the line drawn always
var _solid := {}  # part -> its own material, while only the line is drawn
var _shaded := false  # the silhouette is asked for
var outlined := false  # a zombie the attack reaches (player.gd)
var spotting := false  # a zombie that has seen the local player (zombie.gd)

var variant := 0  # which clothes and tears a zombie has, an index into ZOMBIE_LOOKS
var _look: Dictionary = {}  # a character_data dictionary

var _torso: MeshInstance3D
var _head: MeshInstance3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_meshes: Array = []
var _leg_meshes: Array = []
var _zombie := false
var _last := Vector3.ZERO
var _have_last := false
var _phase := 0.0
var _speed := 0.0
var _prev_sin := 0.0

var stance := 0  # 0 none, 1 melee, 2 gun
var crouching := false
var running := false
var limping := false
var crawler := false  # a zombie that lost a leg
var dead := false  # plays the fall of death and stays down
var held := ""  # what goes on until it is changed, one of Anim.STATES
var held_seconds := 1.0  # how long one round of it takes
var _act := -1  # the fighting move being shown, -1 for none
var _clip := ""  # the move being played once
var _clip_t := 0.0  # s into it
var _held_t := 0.0
var _was_held := ""
var _rising := false
var _age := 0.0
var _clock := randf() * 6.0  # so that bodies do not breathe in step
var _cur := {}  # the pose as it is now
var _skipped := 0  # frames since the pose was last set
var _owed := 0.0  # s of them
var _far := false  # drawn unjointed
var _lowers: Array = []  # forearms left and right, then shins
var _joints: Array = []
var _whole := {}  # limb mesh instance -> its mesh in one piece
var _base: Array = []  # where torso, head, arms and legs stand at rest
var _ring: MultiMeshInstance3D
var shift := Vector3.ZERO  # m the body is drawn away from where it stands, set by player.gd
var bed: Node3D  # lain on while asleep, set by player.gd
var _turned := false  # turned to lie along a bed
var _marks := {}  # what this clip has already set off
var _dust_t := 0.0
var _bands: Array = []  # the slingshot's two, while drawn
var _mag: MeshInstance3D  # the fresh magazine on its way from the belt
var downed := false
var lurking := false  # a zombie lying as if dead until someone is near
var arm_room := INF  # m of free space ahead of a zombie's shoulders, set by zombie.gd
var _arm_lift := PI * 0.5  # rad the arms may be raised now
var _up_mats := {}  # mesh -> the material it had before going down
var _jerk_t := randf()  # so a heap of bodies does not twitch in step
var _held_spec := ""
var _held_node: Node3D
var _lamp: SpotLight3D


static func _mat(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.albedo_texture = Grit.grime()  # worn and grimy, as the rooms are
		m.uv1_triplanar = true  # in the part's own space, so it does not swim as the body moves
		m.uv1_scale = Vector3.ONE * 1.5
		m.roughness = 0.95
		# Marked where it is seen, so that a door outline (door.gd) is never drawn over a character.
		m.stencil_mode = BaseMaterial3D.STENCIL_MODE_CUSTOM
		m.stencil_flags = BaseMaterial3D.STENCIL_FLAG_WRITE
		m.stencil_reference = 1
		_mats[key] = m
	return _mats[key]


func setup(top: Color, legs: Color, skin: Color = SKIN, zombie: bool = false) -> void:
	_zombie = zombie
	_look = CharData.defaults()
	_look["top"] = "#" + top.to_html(false)
	_look["legs"] = "#" + legs.to_html(false)
	_look["skin"] = "#" + skin.to_html(false)
	if zombie:
		_look.merge(ZOMBIE_LOOKS[variant], true)
		_look["hair_color"] = "#1b1410"
		_look["beard_color"] = "#1b1410"
		_look["shoe_color"] = "#3a2f28"
	_torso = _part(self, Vector3(0, 1.15, 0))
	_head = _part(self, Vector3(0, HEAD_Y, 0))
	_arm_l = _pivot(_arm_meshes)
	_arm_r = _pivot(_arm_meshes)
	_leg_l = _pivot(_leg_meshes)
	_leg_r = _pivot(_leg_meshes)
	for limb in _arm_meshes + _leg_meshes:
		var joint := Node3D.new()
		limb.get_parent().add_child(joint)
		joint.position.y = -(ELBOW if _arm_meshes.has(limb) else KNEE)
		_joints.append(joint)
		var lower := _part(joint, Vector3(0, -joint.position.y, 0))
		_lowers.append(lower)
	_refresh()
	if zombie:
		var gait := _gait()
		_arm_l.rotation.x = gait["arms"][0]
		_arm_r.rotation.x = gait["arms"][1]
		_torso.rotation.x = gait["lean"]
		_head.position.z = 0.06
		_base[1].z = 0.06
		_head.rotation = Vector3(0.12, 0.0, _tilt())


func _gait() -> Dictionary:
	return GAITS.get(str(_look.get("local", "")), GAIT)


func _tilt() -> float:
	return float(_gait().get("tilt", [0.12, -0.16, 0.2, -0.08, -0.2, 0.06][variant % 6]))


## Forward lean of the torso, set only for a standing zombie.
func pitch() -> float:
	return float(_gait()["lean"]) if _zombie else 0.0


## A zombie, or with `posed` off its body. `who` picks the clothes, the same on every device.
func setup_dead(who: String, posed: bool = true) -> void:
	variant = who.hash() % ZOMBIE_LOOKS.size()
	var shade := float(variant) / ZOMBIE_LOOKS.size()
	setup(Color.from_hsv(0.08 + shade * 0.5, 0.3, 0.35), Color(0.2 + shade * 0.1, 0.22, 0.28), ZOMBIE_SKIN, true)
	if not posed:
		for n in [_arm_l, _arm_r, _torso, _head]:
			n.rotation = Vector3.ZERO
		_head.position.z = 0.0
		_base[1].z = 0.0


## Puts on a whole look, a sanitized character_data dictionary. Players and the editor preview.
func dress(look: Dictionary) -> void:
	if _torso == null:
		return
	_look = look.duplicate()
	_refresh()


## Puts a weapon in the hand: "id", or "id:attachments" for a gun. "" empties the hand.
func hold(spec: String) -> void:
	if spec == _held_spec or _arm_r == null:
		return
	_held_spec = spec
	if _held_node != null:
		_held_node.queue_free()
		_held_node = null
	var id := spec.get_slice(":", 0)
	if not WeaponModels.has(id):
		return
	var left := id == "tirador"  # held out in the left, drawn with the right
	var grip := Node3D.new()
	(_joints[0 if left else 1] as Node3D).add_child(grip)
	grip.position = Vector3(-0.034 if left else 0.034, -0.555 + ELBOW, 0.055)
	grip.rotation.x = 1.0 if id == "sibat" else (1.5 if left else PI * 0.5)
	var item := WeaponModels.build(id, spec.get_slice(":", 1).to_int())
	if id == "sumpit":  # held near its back end, not the middle
		item.position.z = 0.3
	grip.add_child(item)
	_held_node = grip
	grip.set_meta("carry", grip.rotation.x)
	grip.visible = friend_shape != 2
	_lamp = null
	if spec.get_slice(":", 1).to_int() & WeaponModels.FLASHLIGHT:
		_lamp = SpotLight3D.new()
		_lamp.rotation.y = PI  # a spot shines along -z, the gun points along z
		_lamp.position.z = 0.15
		_lamp.spot_range = 14.0
		_lamp.spot_angle = 24.0
		_lamp.light_energy = 4.0
		_lamp.light_color = Color(1.0, 0.93, 0.75)
		_lamp.visible = false
		item.add_child(_lamp)


## The gun's flashlight, if it has one, on or off.
func lamp(on: bool) -> void:
	if is_instance_valid(_lamp):
		_lamp.visible = on


## Tints the body while it lies, so that it does not pass for dead.
func set_downed(on: bool) -> void:
	if on == downed or _torso == null:
		return
	downed = on
	_rising = not on
	_clip = ""
	_clip_t = 0.0 if _age > 0.5 else 60.0  # one already down when first seen does not fall again
	if on:
		for m in _parts():
			_up_mats[m] = m.material_override
			m.material_override = _mat(m.material_override.albedo_color.lerp(DOWN_TINT, DOWN_SHARE))
	else:
		for m in _up_mats:
			m.material_override = _up_mats[m]
		_up_mats.clear()


## Lies as the dead do, with nothing to give it away, until it gets up.
func set_lurking(on: bool) -> void:
	if on == lurking or _torso == null:
		return
	lurking = on
	_rising = not on
	_clip = ""
	_clip_t = 60.0 if on else 0.0  # it was lying there before anyone saw it


## A flat shape drawn where something stands in front of the body.
func set_silhouette(on: bool) -> void:
	_shaded = on
	_overlay()


## A thin bright rim around the body, for what is in attack range.
func set_outline(on: bool) -> void:
	outlined = on
	_overlay()


## An amber rim on a zombie that has seen the local player. The attack's red goes over it.
func set_spotting(on: bool) -> void:
	if on != spotting:
		spotting = on
		_overlay()


## The player's colour, null for none. It is the colour of the line around them (set_friend_shape).
func set_team(color: Variant) -> void:
	if typeof(color) == typeof(team) and color == team:
		return
	team = color
	for line: ShaderMaterial in _line_mats:
		if line != null:
			line.set_shader_parameter("color", _line_color())


## A thin line around the body, by which a hidden player is found: 0 none, 1 where something stands in front of the
## body (which is drawn as usual), 2 the line and nothing else, for one who would not be drawn at all, 3 the line all
## round a body that is drawn as usual, under a tree.
func set_friend_shape(mode: int) -> void:
	if _torso == null or mode == friend_shape:
		return
	for m in _solid:
		m.material_override = _solid[m]
	_solid.clear()
	friend_shape = mode
	if mode != 0:
		if _mask_mat == null:
			_mask_mat = _shader_mat("mask", MASK_CODE, 106)
		var i := 0 if mode == 1 else 1
		if _line_mats[i] == null:
			var code := LINE_CODE if mode == 1 else LINE_CODE.replace("depth_test_inverted", "depth_test_disabled")
			_line_mats[i] = _shader_mat("line%d" % i, code, 107)
			_line_mats[i].set_shader_parameter("color", _line_color())
		_mask_mat.next_pass = _line_mats[i]
	if mode == 2:
		if _unseen_mat == null:
			_unseen_mat = StandardMaterial3D.new()
			_unseen_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_unseen_mat.albedo_color = Color(0, 0, 0, 0)
		for m in _parts():
			_solid[m] = m.material_override
			m.material_override = _unseen_mat
	if _held_node != null:
		_held_node.visible = mode != 2
	_overlay()


func _line_color() -> Color:
	return team if team != null else LINE_COLOR


static func _shader_mat(key: String, code: String, priority: int) -> ShaderMaterial:
	if not _line_shaders.has(key):
		var shader := Shader.new()
		shader.code = code
		_line_shaders[key] = shader
	var m := ShaderMaterial.new()
	m.shader = _line_shaders[key]
	m.render_priority = priority  # over the darkness indoors (indoor_view.gd, 100); every mask before every line
	return m


static func _flat_line(color: Color) -> ShaderMaterial:
	var mask := _shader_mat("mask", MASK_CODE, 106)
	var line := _shader_mat("line1", LINE_CODE.replace("depth_test_inverted", "depth_test_disabled"), 107)
	line.set_shader_parameter("color", color)
	mask.next_pass = line
	return mask


static func _rim(color: Color, grow: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_FRONT
	m.grow = true
	m.grow_amount = grow
	m.albedo_color = color
	return m


## All share the overlay of the parts; a player's line wins, then the silhouette, which is for the hidden, then the
## attack's red.
func _overlay() -> void:
	if _torso == null:
		return
	var rim: Material = null
	if outlined or spotting:
		var color := Color(0.93, 0.06, 0.05) if outlined else SPOTTED
		var key := "%s%s" % [color.to_html(), crawler]
		if not _rims.has(key):
			# A body on the ground is half in it, which would eat a swollen rim: it gets a line drawn over all.
			_rims[key] = _flat_line(color) if crawler else _rim(color, 0.04)
		rim = _rims[key]
	if _shaded and _silhouette_mat == null:
		_silhouette_mat = StandardMaterial3D.new()
		_silhouette_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_silhouette_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_silhouette_mat.depth_test = BaseMaterial3D.DEPTH_TEST_INVERTED
		_silhouette_mat.albedo_color = Color(0.55, 0.75, 0.95, 0.55)
	var want: Material = _silhouette_mat if _shaded else rim
	if friend_shape != 0:
		want = _mask_mat
	if _torso.material_overlay == want:
		return
	for m in _parts():
		m.material_overlay = want


## Mixes `color` into the whole body, for good.
func tint(color: Color, share: float) -> void:
	for m in _parts():
		m.material_override = _mat(m.material_override.albedo_color.lerp(color, share))


## Short bursts in the limbs, two a second.
func _twitch(delta: float) -> void:
	_jerk_t += delta
	var burst := fmod(_jerk_t, 0.5) / (0.5 * JERK_SHARE)
	if burst >= 1.0:
		return
	var a := sin(burst * PI) * JERK * sin(_jerk_t * 40.0)
	_arm_l.rotation.x += a
	_arm_r.rotation.x -= a
	_leg_l.rotation.x -= a
	_leg_r.rotation.x += a


func _parts() -> Array:
	return [_torso, _head] + _arm_meshes + _leg_meshes + _lowers


## A move of a fighting player: 0 swing, 1 shot, 2 stomp, 3 shove, 4 kick, 5 shoulder (breaking in).
func act(kind: int) -> void:
	_act = kind
	_start(Anim.act_clip(kind, _weapon_class()))


## Plays a move once (anim.gd CLIPS).
func play(clip: String) -> void:
	if Anim.CLIPS.has(clip):
		_act = -1
		_start(clip)


func _start(clip: String) -> void:
	_clip = clip
	_clip_t = 0.0
	_marks.clear()
	if clip == "recoil":
		_cur.clear()  # the gun is up at once: its flash goes off in this same frame
	_skipped = FAR_EVERY  # show it at once


## True while `clip` is playing.
func playing(clip: String) -> bool:
	return _clip == clip


## Dead or alive again. `fall` shows the fall even on a body that is new to the screen.
func set_dead(on: bool, fall: bool = false) -> void:
	if on == dead:
		return
	dead = on
	_clip = ""
	_clip_t = 0.0 if fall or _age > 0.5 else 60.0
	_marks.clear()
	_cur.clear()


## Limbs in one piece, for a body that does not move: fewer draw calls, and each limb is one mesh.
func whole() -> void:
	_far = true
	_set_joints()


## Lies as the fall of death leaves a body.
func lie() -> void:
	dead = true
	_put(Anim.pose("death", 1.0))


func _feed() -> String:
	return Anim.feed_of(_held_spec.get_slice(":", 0), _weapon_class())


## The class of the weapon in hand (combat.gd), "" with none.
func _weapon_class() -> String:
	var db: Node = get_node_or_null("/root/ItemDB") if is_inside_tree() else null
	if db == null or _held_spec == "":
		return ""
	var id := _held_spec.get_slice(":", 0)
	var info: Dictionary = db.info(id)
	if id == "axe":
		return "blunt"  # swung in both hands, as it looks; what it does is decided elsewhere
	if info.get("type", "") == "firearm":
		return str(info.get("class", "pistol"))
	return str(info.get("class", "blunt" if info.get("type", "") == "melee" else ""))


func _process(delta: float) -> void:
	if delta <= 0.0 or _torso == null:
		return
	var gp := _body_pos()
	if _have_last:
		var d := gp - _last
		d.y = 0.0
		_speed = lerpf(_speed, d.length() / delta, 0.3)
	_last = gp
	_have_last = true
	_age += delta
	_clock += delta

	var moving := _speed > 0.4
	var gait := _gait() if _zombie else GAIT
	var rate: float = Anim.RATE["crawl" if crawler else ("zombie" if _zombie else _gait_name())]
	if moving:
		var was := sin(_phase)
		_phase += _speed * delta * rate * float(gait["cadence"])
		if was * sin(_phase) < 0.0 and not crawler:
			step.emit()
	_advance(delta, moving)

	_skipped += 1
	_owed += delta
	var every := _detail()
	if _skipped < every:
		return
	var passed := _owed
	_skipped = 0
	_owed = 0.0
	_apply(passed, moving, gait)


func _gait_name() -> String:
	if crouching:
		return "sneak"
	if limping:
		return "limp"
	return "run" if running else "walk"


## Moves the clip on and drops it when it is over or walked away from.
func _advance(delta: float, moving: bool) -> void:
	if dead or downed or lurking or _rising:
		_clip_t += delta
		if _rising and _clip_t >= _getup_seconds():
			_rising = false
			_clip_t = 0.0
		return
	if held != _was_held:
		if _was_held == "sleep" and held == "" and not moving:
			_start("getup")  # off the bed or the ground, not snapped upright
		_marks.clear()
		_was_held = held
		_held_t = 0.0
		_skipped = FAR_EVERY
		if held == "" and not _cur.is_empty():
			_cur["z"] = 0.0  # a climb ends where the body has been put
			_cur["y"] = 0.0
	_held_t += delta
	if _clip == "":
		return
	_clip_t += delta
	var cancel: bool = moving and _act < 0 and _clip != "car" and not _zombie
	if cancel or _clip_t >= Anim.seconds(_clip):
		_clip = ""
		_act = -1


## How long getting up off the ground takes this body.
func _getup_seconds() -> float:
	return Anim.ZOMBIE_GETUP_SECONDS if _zombie else Anim.seconds("getup")


## Seconds into a move: of the held state by that name (a player's fall), else of the clip.
func _played(name: String) -> float:
	return _held_t if held == name else _clip_t


## How many frames pass between poses, by how far from the local player, and whether limbs are jointed.
func _detail() -> int:
	var every := 1
	var far := false
	if is_inside_tree():
		var lp := get_tree().get_first_node_in_group("local_player") as Node3D
		if lp != null:
			var d := Vector2(global_position.x - lp.global_position.x, global_position.z - lp.global_position.z).length()
			if d > MID:
				every = FAR_EVERY
				far = true
			elif d > NEAR:
				every = MID_EVERY
	if far != _far:
		_far = far
		_set_joints()
	return every if is_visible_in_tree() else FAR_EVERY


## Near: the limbs in two halves. Far: in one piece, which is fewer draw calls.
func _set_joints() -> void:
	var uppers := _arm_meshes + _leg_meshes
	for i in uppers.size():
		var whole: Mesh = _whole[uppers[i]]
		uppers[i].mesh = whole if _far else _halves[whole][0]
		_lowers[i].visible = not _far and not (crawler and i == 2)


## The pose the body should be in now: the animation's name and its values.
func _target(moving: bool, gait: Dictionary) -> Array:
	var cls := _weapon_class()
	var name: String = Anim.select({"dead": dead, "downed": downed, "rising": _rising, "lurking": lurking, "crawler": crawler, "zombie": _zombie,
		"clip": _clip, "held": held, "stance": stance, "cls": cls, "speed": _speed, "crouching": crouching,
		"running": running, "limping": limping})
	var cycle := _phase / TAU
	var amount := clampf(_speed / (2.0 if _zombie else 3.0), 0.0, 1.0)
	var p: Dictionary
	match name:
		"zwalk":
			p = Anim.zombie(cycle, amount, gait)
		"crawl":
			p = Anim.crawl(cycle)
		"idle", "walk", "run", "sneak", "limp":
			p = Anim.moving(name, cycle, amount, _clock)
		"fall", "getup", "death":
			var long := _getup_seconds() if name == "getup" else Anim.seconds(name)
			var shown: String = "zgetup" if _zombie and name == "getup" else name
			p = Anim.pose(shown, Anim.time_of(name, _played(name) / long), _clock)
		"climb":
			p = Anim.pose("zwindow" if _zombie else "window", clampf(_held_t / held_seconds, 0.0, 1.0))
		"pry":
			p = Anim.pose(name, fposmod(_held_t / held_seconds, 1.0))
		"reload":
			var feed := _feed()
			p = Anim.pose(name, clampf(_held_t / held_seconds, 0.0, 1.0), 0.0, Anim.hold_of(cls) if feed == "mag" else feed)
		"sleep", "work", "cook":
			p = Anim.pose(name, 0.0, _held_t)
		_:
			var t := 0.0
			if _clip == name:
				t = Anim.time_of(name, _clip_t / Anim.seconds(name))
			elif held == name:
				t = clampf(_held_t / held_seconds, 0.0, 1.0)
			p = Anim.pose(name, t, _clip_t, Anim.hold_of(cls))
	# The legs keep walking under a move of the arms.
	if moving and Anim.UPPER.has(name):
		var legs := Anim.zombie(cycle, amount, gait) if _zombie else Anim.moving(_gait_name(), cycle, amount, _clock)
		p = p.duplicate()
		for k in ["hl", "hr", "kl", "kr"]:
			p[k] = legs[k]
		p.erase("z")
	return [name, p]


func _apply(delta: float, moving: bool, gait: Dictionary) -> void:
	var target := _target(moving, gait)
	var name: String = target[0]
	var want: Dictionary = target[1]
	var k := 1.0 if _cur.is_empty() or _far else 1.0 - exp(-BLEND * delta)
	for key in want.keys() + _cur.keys():
		if key == "plant":
			continue
		var base: float = POSE_KEYS.get(key, 0.0)
		if key == "wpn" and not want.has(key):
			_cur.erase(key)
			continue
		_cur[key] = lerpf(float(_cur.get(key, want.get(key, base))), float(want.get(key, base)), k)
	_cur["plant"] = want.get("plant", true)
	if _zombie:
		_lift(delta)
	_put(_cur)
	if downed:
		_twitch(delta)
	_effects(name, delta)


## Sets the body to pose `p` (see anim.gd).
func _put(p: Dictionary) -> void:
	var hl: float = p.get("hl", 0.0)
	var hr: float = p.get("hr", 0.0)
	var kl: float = p.get("kl", 0.0)
	var kr: float = p.get("kr", 0.0)
	var drop := 0.0
	if p.get("plant", true):
		var low_l := KNEE * cos(hl) + (HIP - KNEE) * cos(hl + kl)
		var low_r := KNEE * cos(hr) + (HIP - KNEE) * cos(hr + kr)
		drop = HIP - maxf(low_l, low_r)
	var moved := Vector3(p.get("x", 0.0), p.get("y", 0.0), p.get("z", 0.0))
	rotation.x = p.get("pitch", 0.0)
	rotation.z = p.get("tip", 0.0)
	var frame := get_parent() as Node3D
	if held == "sleep" and is_instance_valid(bed) and is_inside_tree():
		# Along the mattress, the head on the pillow, whichever way the body itself faces.
		global_rotation = Vector3(rotation.x, bed.global_rotation.y, 0.0)
		global_position = bed.to_global(Vector3(0.0, 0.5 + moved.y, 0.75))
		_turned = true
	else:
		if _turned:
			rotation.y = 0.0
			_turned = false
		if shift != Vector3.ZERO and frame != null and is_inside_tree():
			moved += frame.global_basis.inverse() * shift
		position = moved
	var al: float = p.get("al", 0.0)
	var ar: float = p.get("ar", 0.0)
	var el: float = p.get("el", -0.15)
	var er: float = p.get("er", -0.15)
	if _zombie and not dead and not downed and not crawler:
		# Arms come down far enough to stop short of a wall ahead, straight.
		if al < -_arm_lift:
			al = -_arm_lift
			el = 0.0
		if ar < -_arm_lift:
			ar = -_arm_lift
			er = 0.0
	var lean: float = p.get("lean", 0.0)
	var twist: float = p.get("twist", 0.0)
	var up := Basis(Vector3.UP, twist) * Basis(Vector3.RIGHT, lean)
	var pivot := Vector3(0, HIP, 0)
	var sink := Vector3(0, -drop, 0)
	var turns := [Vector3.ZERO, Vector3(p.get("head", 0.0), p.get("look", 0.0), p.get("roll", 0.0)),
		Vector3(al, 0.0, -float(p.get("ol", 0.04))), Vector3(ar, 0.0, p.get("or", 0.04))]
	var nodes := [_torso, _head, _arm_l, _arm_r]
	for i in 4:
		var n: Node3D = nodes[i]
		n.position = pivot + up * (_base[i] - pivot) + sink
		if lean == 0.0 and twist == 0.0:
			n.rotation = turns[i]
		else:
			var size := n.scale
			n.basis = (up * Basis.from_euler(turns[i])).scaled_local(size)
	_leg_l.position = _base[4] + sink
	_leg_r.position = _base[5] + sink
	_leg_l.rotation.x = hl
	_leg_r.rotation.x = hr
	_joints[0].rotation.x = el
	_joints[1].rotation = Vector3(er, 0.0, p.get("erz", 0.0))  # erz brings the hand in toward the face
	_joints[2].rotation.x = kl
	_joints[3].rotation.x = kr
	if _held_node != null:
		var left: bool = _held_node.get_parent() == _joints[0]
		if p.has("wpn"):
			_held_node.rotation.x = float(p["wpn"]) - ((al + el) if left else (ar + er)) - lean
		else:
			_held_node.rotation.x = _held_node.get_meta("carry")


## Zombies: arms may be raised this far, short of a wall ahead. At once down, and back up gently.
func _lift(delta: float) -> void:
	var most := PI
	var free := (arm_room - ARM_HALF - 0.02) / ARM_LENGTH
	if free < 1.0:
		most = asin(maxf(free, 0.0))
	_arm_lift = minf(most, _arm_lift + ARM_EASE * delta)


# ---------------------------------------------------------------- effects of a move

## True once, when the clip playing has come to `at` of its own time.
func _reached(mark: String, t: float, at: float) -> bool:
	if t < at or _marks.has(mark):
		return false
	_marks[mark] = true
	return true


func _effects(name: String, delta: float) -> void:
	var ring_on: bool = Anim.RING.has(name)
	if ring_on:
		if _ring == null:
			_ring = Fx.ring()
			add_child(_ring)
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		var over := global_position + Vector3(0, 1.58 if Anim.KNEELING.has(name) else 1.98, 0)
		var part := _held_t / held_seconds if held == name else _clip_t / Anim.seconds(name)
		Fx.fill_ring(_ring, over, cam.global_basis if cam else Basis.IDENTITY, part)
	if _ring != null:
		_ring.visible = ring_on
	_props(name)
	if _far or not is_visible_in_tree():
		return
	var host: Node = get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	var floor_at := _body_pos()
	var ahead := _facing()
	var t := 0.0
	if Anim.CLIPS.has(name):
		t = Anim.time_of(name, _played(name) / Anim.seconds(name))
	match name:
		"sling":
			if _held_node != null and _reached("loose", t, 0.7):
				Fx.spray(host, _held_node.to_global(Vector3(0, 0.13, 0)), ahead * 6.0, 0.0, 1, Color("#8d897d"), 0.045, 0.0, 0.18)
		"reload":
			# The old magazine drops.
			if _held_node != null and _feed() == "mag" and _held_t / held_seconds > 0.2 and _reached("drop%d" % int(_held_t / held_seconds), 1.0, 0.0):
				Fx.spray(host, _held_node.to_global(Vector3(0, -0.08, -0.02)), Vector3.ZERO, 0.05, 1, Color("#1c1c20"), 0.07, 6.0, 0.6)
		"pry":
			var round := _held_t / held_seconds
			if fposmod(round, 1.0) > 0.62 and _reached("give%d" % int(round), 1.0, 0.0):
				Fx.spray(host, floor_at + ahead * 0.55 + Vector3(0, 1.05, 0), Vector3(0, 0.8, 0) - ahead * 0.9, 0.7, 12,
					Color("#a9835a"), 0.05)
		"run":
			_dust_t -= delta
			if _dust_t <= 0.0 and _speed > 3.0:
				_dust_t = 0.23
				Fx.puff(host, floor_at - ahead * 0.2 + Vector3(0, 0.05, 0), Fx.DUST, 0.07, 0.65)
		"recoil":
			if _held_node != null and not _weapon_class() in ["blowgun", "crossbow"] and _reached("flash", t, 0.3):
				var muzzle := _held_node.to_global(Vector3(0, 0.047, _muzzle_length()))
				if _weapon_class() == "flare":  # a burning red ball, not a bullet's flash and streak
					Fx.spray(host, muzzle, ahead * 14.0 + Vector3(0, 2.0, 0), 0.04, 8, Color("#ff4326"), 0.09, 3.0, 0.9)
				else:
					Fx.muzzle(host, muzzle, ahead)
		"kick", "ram":
			if _reached("hit", t, 0.48):  # dust and splinters off what was struck
				var at := floor_at + ahead * 0.75 + Vector3(0, 1.0 if name == "kick" else 1.3, 0)
				Fx.puff(host, at, Fx.DUST, 0.09, 0.5)
				Fx.spray(host, at, Vector3(0, 0.8, 0) - ahead * 0.9, 0.7, 8, Color("#a9835a"), 0.045)
		"stomp":
			if _reached("stomp", t, 0.46):
				Fx.puff(host, floor_at + ahead * 0.3 + Vector3(0, 0.04, 0), Fx.DUST, 0.07, 0.4)
		"fall", "death":
			# A body already down when it was first seen raises no dust.
			if _played(name) < 30.0 and _reached("land", t, 0.45 if name == "fall" else 0.55):
				var at := Vector3(_torso.global_position.x, floor_at.y, _torso.global_position.z)  # under where it hits
				Fx.puff(host, at + Vector3(0, 0.05, 0), Fx.DUST, 0.1, 0.6)
				var level := Fx.blood()
				if name == "death" and level > 0:
					Fx.stain(host, at, 0.28 if level == 2 else 0.14, 6 if level == 2 else 1)
		"crawl":
			var level := Fx.blood()
			if level > 0 and _speed > 0.3:
				_dust_t -= delta
				if _dust_t <= 0.0:
					_dust_t = 0.45 if level == 2 else 0.9
					Fx.stain(host, floor_at - ahead * 0.6, 0.09 if level == 2 else 0.05, 2)
		"grab":
			if Fx.blood() > 0 and _reached("bite%d" % int(_clip_t / 0.6), _clip_t, 0.3):
				var level := Fx.blood()
				Fx.spray(host, floor_at + Vector3(0, 1.42, 0) + ahead * 0.1, ahead * 0.3 + Vector3(0, 0.6, 0),
					1.0 if level == 2 else 0.5, 18 if level == 2 else 5, Fx.BLOOD, 0.035)


## The way the body faces, level. By the yaw alone: a pitched model's own z axis points at the sky or the floor.
func _facing() -> Vector3:
	var frame := get_parent() as Node3D
	var turned := Basis(Vector3.UP, rotation.y)
	if frame != null:
		turned = frame.global_basis * turned
	var ahead := turned.z * Vector3(1, 0, 1)
	return ahead.normalized() if ahead.length() > 0.1 else Vector3.BACK


## Where the body stands, not where a move has shifted the model to.
func _body_pos() -> Vector3:
	var parent := get_parent() as Node3D
	return parent.global_position if parent != null else global_position


## The slingshot's bands with the stone in them, and the magazine in the reloading hand.
func _props(name: String) -> void:
	var drawn := false
	if _held_node != null and not _far and is_inside_tree():
		if name == "drawn":
			drawn = true
		elif name == "sling":
			drawn = Anim.time_of(name, _clip_t / Anim.seconds(name)) < 0.7
	if drawn and _bands.is_empty():
		for i in 3:
			var piece := _box_piece(Color("#a8483f") if i < 2 else Color("#8d897d"))
			piece.top_level = true
			add_child(piece)
			_bands.append(piece)
	for i in _bands.size():
		_bands[i].visible = drawn
	if drawn:
		var hand: Vector3 = _joints[1].to_global(Vector3(0, -0.28, 0.04))
		for i in 2:
			var fork := _held_node.to_global(Vector3(-0.04 if i == 0 else 0.04, 0.13, 0))
			var along := fork.direction_to(hand)
			var side := along.cross(Vector3.UP).normalized()
			_bands[i].global_transform = Transform3D(Basis(side * 0.012, along * fork.distance_to(hand), side.cross(along) * 0.012),
				(fork + hand) * 0.5)
		_bands[2].global_transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.045), hand)
	var part := _held_t / held_seconds
	var carrying := name == "reload" and _feed() == "mag" and part > 0.36 and part < 0.7
	if carrying and _mag == null:
		_mag = _box_piece(Color("#3a3a40"))
		_joints[0].add_child(_mag)
		_mag.position = Vector3(0, -0.29, 0.04)
		_mag.scale = Vector3(0.03, 0.11, 0.045)
	if _mag != null:
		_mag.visible = carrying


func _box_piece(color: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	m.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	m.material_override = mat
	return m


## How far the gun in hand reaches ahead of the grip.
func _muzzle_length() -> float:
	var far := 0.19
	if _held_node != null:
		for m in _held_node.find_children("*", "MeshInstance3D", true, false):
			var box: AABB = (m as MeshInstance3D).get_aabb()
			far = maxf(far, (_held_node.global_transform.affine_inverse() * (m as MeshInstance3D).global_transform * box).end.z)
	return far


## The lost leg ends at the knee, with a stump.
func set_crawler(on: bool) -> void:
	if on == crawler or _torso == null:
		return
	crawler = on
	_skipped = FAR_EVERY
	_cur.clear()
	_set_joints()
	var stump := _joints[2].get_node_or_null("Stump") as MeshInstance3D
	if stump == null:
		stump = MeshInstance3D.new()
		stump.name = "Stump"
		var ball := SphereMesh.new()
		ball.radius = 0.055
		ball.height = 0.08
		ball.radial_segments = 8
		ball.rings = 4
		stump.mesh = ball
		_joints[2].add_child(stump)
	stump.material_override = _mat(Color(0.29, 0.05, 0.04) if Fx.blood() > 0 else Color(0.17, 0.15, 0.14))
	stump.visible = on
	_overlay()


# ---------------------------------------------------------------- meshes

func _part(parent: Node3D, pos: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.position = pos
	m.material_override = _mat(Color.WHITE)
	parent.add_child(m)
	return m


func _pivot(into: Array) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	into.append(_part(n, Vector3.ZERO))
	return n


func _refresh() -> void:
	var female: bool = _look["gender"] == "female"
	var ax := (0.164 if female else 0.188) * WIDE
	var lx := (0.080 if female else 0.086) * WIDE
	_arm_l.position = Vector3(-ax, SHOULDER, 0)
	_arm_r.position = Vector3(ax, SHOULDER, 0)
	_leg_l.position = Vector3(-lx, HIP, 0)
	_leg_r.position = Vector3(lx, HIP, 0)
	var k: Array = BUILDS.get(str(_look.get("build", "average")), BUILDS["average"])
	_torso.scale = Vector3(k[0], 1.0, k[1])
	_arm_l.position.x = -ax * k[0]
	_arm_r.position.x = ax * k[0]
	for n in [_arm_l, _arm_r, _leg_l, _leg_r]:
		n.scale = Vector3(k[2], 1.0, k[2])
	_leg_l.position.x = -lx * lerpf(1.0, k[0], 0.7)
	_leg_r.position.x = lx * lerpf(1.0, k[0], 0.7)
	_base = [Vector3(0, 1.15, 0), Vector3(0, HEAD_Y, _base[1].z if _base.size() > 1 else 0.0),
		_arm_l.position, _arm_r.position, _leg_l.position, _leg_r.position]
	var z := variant if _zombie else -1
	var g: String = _look["gender"]
	var skin: String = _look["skin"]
	var top: Array = [g, _look["top"], _look["top_style"], skin, z, _look.get("under", ""), _look.get("under_style", "")]
	var worn := [_look["legs_style"]]
	for key in ["belt", "back", "slung"]:
		worn.append(_look.get(key, "none"))
	_torso.mesh = _cached(["torso", _look["legs"]] + top + worn, _build_torso)
	_head.mesh = _cached(["head", g, _look["hair_style"], _look["hair_color"], _look["beard"], _look.get("beard_color", ""),
		_look.get("hat", "none"), _look.get("hat_color", ""), _look.get("glasses", "none"), skin, z], _build_head)
	for side in 2:
		var s := -1.0 if side == 0 else 1.0
		_cut(side, _arm_meshes[side], _cached(["arm", side] + top, _build_arm.bind(s)), ELBOW)
		_cut(side + 2, _leg_meshes[side], _cached(["leg", side, g, _look["legs"], _look["legs_style"], _look["shoes"],
			_look["shoe_color"], skin, z], _build_leg.bind(s)), KNEE)


func _cached(key: Array, build: Callable) -> Mesh:
	var k := str(key)
	if not _meshes.has(k):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		build.call(st)
		st.generate_normals()
		st.index()
		_meshes[k] = st.commit()
	return _meshes[k]


## Gives a limb its mesh, cut across at `down` m below its pivot (limb `i` of the four).
func _cut(i: int, upper: MeshInstance3D, whole: Mesh, down: float) -> void:
	if not _halves.has(whole):
		_halves[whole] = _split(whole as ArrayMesh, down)
	_whole[upper] = whole
	upper.mesh = whole if _far else _halves[whole][0]
	_lowers[i].mesh = _halves[whole][1]


## [above, below] of a mesh cut at height -down. The lower half gets a knuckle that fills the gap when bent.
static func _split(whole: ArrayMesh, down: float) -> Array:
	var halves := [SurfaceTool.new(), SurfaceTool.new()]
	for st in halves:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := Color(0, 0, 0, 0)
	var cuts: Array[Vector3] = []
	for surface in whole.get_surface_count():
		var arr := whole.surface_get_arrays(surface)
		var pts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var col: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for i in range(0, idx.size(), 3):
			var tri := []
			for k in 3:
				var v := idx[i + k]
				tri.append([pts[v], nrm[v], col[v]])
			for half in 2:
				var side := 1.0 if half == 0 else -1.0
				var poly := []
				for k in 3:
					var p: Array = tri[k]
					var q: Array = tri[(k + 1) % 3]
					var dp: float = (p[0].y + down) * side
					var dq: float = (q[0].y + down) * side
					if dp >= 0.0:
						poly.append(p)
					if (dp >= 0.0) != (dq >= 0.0):
						var f := dp / (dp - dq)
						var cut := [p[0].lerp(q[0], f), p[1].lerp(q[1], f).normalized(), p[2].lerp(q[2], f)]
						poly.append(cut)
						if half == 0:
							rim += cut[2]
							cuts.append(cut[0])
				for k in range(1, poly.size() - 1):
					for p in [poly[0], poly[k], poly[k + 1]]:
						halves[half].set_color(p[2])
						halves[half].set_normal(p[1])
						halves[half].add_vertex(p[0])
	if not cuts.is_empty():
		var low := cuts[0]
		var high := cuts[0]
		var mid := Vector3.ZERO
		for c in cuts:
			low = low.min(c)
			high = high.max(c)
			mid += c
		mid /= cuts.size()
		mid.y = -down
		_knuckle(halves[1], mid, clampf((high.x - low.x) * 0.44, 0.025, 0.08), Color(rim / cuts.size(), 1.0))
	return [halves[0].commit(), halves[1].commit()]


static func _knuckle(st: SurfaceTool, at: Vector3, r: float, color: Color) -> void:
	var point := func(i: int, j: int) -> Vector3:
		var a := PI * j / 3.0
		return Vector3(sin(TAU * i / 6.0) * sin(a), -cos(a), cos(TAU * i / 6.0) * sin(a))
	for j in 3:
		for i in 6:
			for v in [point.call(i, j), point.call(i, j + 1), point.call(i + 1, j + 1), point.call(i, j), point.call(i + 1, j + 1),
					point.call(i + 1, j)]:
				st.set_color(color)
				st.set_normal(v)
				st.add_vertex(at + v * r)


func _color(key: String) -> Color:
	return Color(str(_look[key]))


func _tri(st: SurfaceTool, p: Array, c: Array) -> void:
	if (p[1] - p[0]).cross(p[2] - p[0]).length_squared() < 1e-13:
		return
	for i in 3:
		st.set_color(c[i])
		st.add_vertex(p[i])


## A grid of points, rows bottom to top and columns anticlockwise seen from above; `closed` joins the last column to the first.
func _grid(st: SurfaceTool, pts: Array, cols: Array, closed := true) -> void:
	for j in pts.size() - 1:
		var n: int = pts[j].size()
		for i in (n if closed else n - 1):
			var k := (i + 1) % n
			_tri(st, [pts[j][i], pts[j + 1][i], pts[j + 1][k]], [cols[j][i], cols[j + 1][i], cols[j + 1][k]])
			_tri(st, [pts[j][i], pts[j + 1][k], pts[j][k]], [cols[j][i], cols[j + 1][k], cols[j][k]])


## Rings [y, half width, half depth, z offset, colour, ragged m, x offset] bottom to top. `square` over 2 flattens the sides.
func _loft(st: SurfaceTool, rings: Array, segs: int, square := 2.0, xf := Transform3D.IDENTITY, stains: Array = []) -> void:
	var pts := []
	var cols := []
	for r in rings:
		var row := []
		var crow := []
		for i in segs:
			var a := TAU * (i + 0.5) / segs
			var s := sin(a)
			var c := cos(a)
			var rag: float = r[5] * (1.0 if i % 2 == 0 else -0.6) * (0.6 + 0.4 * sin(i * 2.3 + variant)) if r.size() > 5 else 0.0
			var v := Vector3(signf(s) * pow(absf(s), 2.0 / square) * r[1], r[0] + rag, signf(c) * pow(absf(c), 2.0 / square) * r[2] + r[3])
			if r.size() > 6:
				v.x += r[6]
			var col: Color = r[4]
			for stain in stains:
				var d: float = v.distance_to(stain[0]) / stain[1]
				col = col.lerp(BLOOD, clampf(1.5 - 1.5 * d, 0.0, 0.85))
			row.append(xf * v)
			crow.append(col)
		pts.append(row)
		cols.append(crow)
	_grid(st, pts, cols)


func _ball(st: SurfaceTool, at: Vector3, r: Vector3, color: Color, segs := 6, rows := 4, basis := Basis.IDENTITY) -> void:
	var rings := []
	for j in rows + 1:
		var a := PI * j / rows
		rings.append([-cos(a) * r.y, sin(a) * r.x, sin(a) * r.z, 0.0, color])
	_loft(st, rings, segs, 2.0, Transform3D(basis, at))


## A flat band lying on a surface: up the front, and down again if it goes over to the back. `half` per point.
func _band(st: SurfaceTool, path: Array, half: Array, color: Color) -> void:
	var pts := []
	var cols := []
	for i in path.size():
		pts.append([path[i] - Vector3(half[i], 0, 0), path[i] + Vector3(half[i], 0, 0)])
		cols.append([color, color])
	_grid(st, pts, cols, false)


## Half the width of the neck in metres.
func _neck() -> float:
	return (0.048 if _look["gender"] == "female" else 0.055) * NECK_SIZE


## The point of the torso's front (side 1) or back (-1) at height y and x from the middle, by its rings.
func _surface(rings: Array, y: float, x: float, side: float) -> Vector3:
	var lo: Array = rings[0]
	var hi: Array = rings[-1]
	for i in rings.size() - 1:
		if y >= rings[i][0] and y <= rings[i + 1][0] and rings[i + 1][0] > rings[i][0]:
			lo = rings[i]
			hi = rings[i + 1]
			break
	var t := clampf(inverse_lerp(lo[0], hi[0], y), 0.0, 1.0) if hi[0] > lo[0] else 0.0
	var w := lerpf(lo[1], hi[1], t)
	var d := lerpf(lo[2], hi[2], t)
	# the two corners of the eight-sided ring the point lies between
	var near := Vector2(pow(sin(PI / SEGS), 0.8) * w, pow(cos(PI / SEGS), 0.8) * d)
	var far := Vector2(pow(sin(3.0 * PI / SEGS), 0.8) * w, pow(cos(3.0 * PI / SEGS), 0.8) * d)
	var depth := near.y if absf(x) <= near.x else lerpf(near.y, far.y, clampf(inverse_lerp(near.x, far.x, absf(x)), 0.0, 1.0))
	return Vector3(x, y, side * depth + lerpf(lo[3], hi[3], t))


## Height of the top of the shoulders, where a strap goes over.
func _shoulder(_rings: Array) -> float:
	return lerpf(HIP, SHOULDER, 1.10) - 1.15 + 0.022


## A strap over one shoulder, lying on the body from height `front_low` over to height `back_low`. It bends
## where the body does (at the rings), and each of its edges follows the surface by itself.
func _strap(st: SurfaceTool, rings: Array, x: float, front_low: float, back_low: float, half: float, color: Color, off := 0.007) -> void:
	var high := lerpf(HIP, SHOULDER, 1.10) - 1.15
	var path := []  # [height, side]
	var heights := func(low: float) -> Array:
		var out := [low]
		for r in rings:
			if r[0] > out[-1] + 0.001 and r[0] <= high + 0.001:
				out.append(r[0])
		return out
	for y in heights.call(front_low):
		path.append([y, 1.0])
	var down: Array = heights.call(back_low)
	down.reverse()
	path.append([INF, 0.0])  # the top
	for y in down:
		path.append([y, -1.0])
	var pts := []
	var cols := []
	for p in path:
		var row := []
		for edge in [x - half, x + half]:
			row.append(Vector3(edge, _shoulder(rings), -0.012) if p[1] == 0.0
				else _surface(rings, p[0], edge, p[1]) + Vector3(0, off, p[1] * off))
		pts.append(row)
		cols.append([color, color])
	_grid(st, pts, cols, false)


# ---------------------------------------------------------------- body

## What shows of the layer beneath an open jacket or a vest.
func _under_color() -> Color:
	var c := str(_look.get("under", ""))
	return Color(c) if c != "" else SHIRT


func _build_torso(st: SurfaceTool) -> void:
	var female: bool = _look["gender"] == "female"
	var style: String = _look["top_style"]
	var tank: bool = SLEEVES[style] <= 0.0
	var t := _color("top")
	var s := _color("skin")
	var low := t.darkened(0.22)
	var hem := t.darkened(0.12)
	var l := _color("legs").darkened(0.06)
	var upper := s if tank else t.lightened(0.04)
	var collar := s if tank else hem
	# heights run from the hip joint (0) to the shoulder joint (1)
	var neck := _neck() / WIDE
	var body := [
		[-0.10, 0.060, 0.060, 0.0, l], [-0.02, 0.140, 0.098, -0.004, l], [0.10, 0.158, 0.106, -0.004, l],
		[0.06, 0.160, 0.108, -0.004, low], [0.06, 0.172, 0.120, -0.004, hem], [0.11, 0.173, 0.121, -0.004, hem],
		[0.30, 0.161, 0.112, 0.0, t], [0.50, 0.160, 0.111, 0.004, t], [0.74, 0.186, 0.124, 0.006, t],
		[0.90, 0.200, 0.116, 0.0, t], [0.90, 0.199, 0.115, 0.0, t],
		[1.02, 0.188, 0.096, -0.008, t if tank else upper], [1.10, 0.128, 0.078, -0.012, upper],
		[1.12, neck + 0.014, neck + 0.010, -0.010, collar], [1.155, neck + 0.006, neck + 0.006, -0.012, collar],
		[1.155, neck - 0.012, neck - 0.012, -0.012, s.darkened(0.2) if tank else low],
	]
	if female:
		body[6] = [0.30, 0.142, 0.102, 0.0, t]
		body[7] = [0.50, 0.134, 0.098, 0.002, t]
		body[8] = [0.74, 0.160, 0.128, 0.016, t]
		body[9] = [0.90, 0.176, 0.112, 0.004, t]
		body[10] = [0.90, 0.175, 0.111, 0.004, t]
		body[11] = [1.02, 0.165, 0.090, -0.008, t if tank else upper]
		body[12] = [1.10, 0.114, 0.074, -0.012, upper]
	if tank:  # a clean top edge: the same ring again, in skin
		var edge: Array = body[11].duplicate()
		edge[4] = s
		body.insert(12, edge)
	if _look["legs_style"] == "school_trousers":  # a dark waistband
		body[4] = body[4].duplicate()
		body[4][4] = DARK
		body[5] = body[5].duplicate()
		body[5][4] = DARK
	if _zombie:
		body[4].append(0.03)
	var bulk := 1.07 if style == "jacket" or style == "hoodie" else 1.0
	var rings := []
	for i in body.size():
		var ring: Array = body[i].duplicate()
		ring[0] = lerpf(HIP, SHOULDER, ring[0]) - 1.15
		ring[1] *= WIDE
		ring[2] *= WIDE * (bulk if i >= 3 and i <= 12 else 1.0)
		rings.append(ring)
	var stains := []
	if _zombie:
		stains = [[Vector3(0.05, 0.12, 0.13), 0.17], [Vector3(-0.12, -0.10, 0.10), 0.11]] if variant % 2 == 0 else [[Vector3(-0.06, 0.02, 0.13), 0.20], [Vector3(0.12, 0.2, -0.08), 0.12]]
	_loft(st, rings, SEGS, 2.5, Transform3D.IDENTITY, stains)
	# The middle of the chest and of the back are flat: bands are laid just off them.
	var front := func(i: int) -> Vector3: return Vector3(0, rings[i][0], rings[i][2] * 0.94 + rings[i][3] + 0.004)
	var back := func(i: int) -> Vector3: return Vector3(0, rings[i][0], -rings[i][2] * 0.94 + rings[i][3] - 0.004)
	if tank:
		var x := 0.084 if female else 0.095  # outside the neck, so that they run over the shoulders
		for side in [-1.0, 1.0]:  # straps
			_strap(st, rings, side * x, rings[11][0], rings[11][0], 0.019, t)
		var trim := Color("#26345c") if t.get_luminance() > 0.35 else Color("#e6e3da")
		if style == "sando" or style == "jersey":  # a coloured edge along the neckline
			for way in [1.0, -1.0]:
				var path := [_surface(rings, rings[11][0] - 0.008, 0.0, way) + Vector3(0, 0, way * 0.006),
					_surface(rings, rings[11][0] + 0.008, 0.0, way) + Vector3(0, 0, way * 0.006)]
				if way < 0.0:
					path.reverse()
				_band(st, path, [x, x], Color("#2f6fa8") if style == "sando" and t.get_luminance() > 0.35 else trim)
		if style == "jersey":
			for side in [-1.0, 1.0]:  # side stripes
				for i in range(5, 10):
					var from := Vector3(side * (rings[i][1] * 0.938 + 0.001), rings[i][0], rings[i][3])
					var to := Vector3(side * (rings[i + 1][1] * 0.938 + 0.001), rings[i + 1][0], rings[i + 1][3])
					if from.distance_to(to) > 0.001:
						Extras.box(self, st, (from + to) * 0.5, Vector3(0.008, from.distance_to(to), 0.06), trim,
							Basis(Quaternion(Vector3.UP, from.direction_to(to))))
			var seven: float = front.call(8).z + 0.006  # the number
			Extras.box(self, st, Vector3(0, rings[8][0] + 0.045, seven), Vector3(0.085, 0.022, 0.008), trim)
			Extras.box(self, st, Vector3(0.004, rings[8][0] - 0.022, seven - 0.003), Vector3(0.024, 0.13, 0.008), trim,
				Basis(Vector3.BACK, -0.42))
	elif style == "barong":  # a stand collar, a button line and two bands of embroidery
		var lift := Vector3(0, 0, 0.004)
		_band(st, [front.call(5) + lift, front.call(7) + lift, front.call(9) + lift, front.call(11) + lift], [0.005, 0.005, 0.005, 0.005],
			t.darkened(0.3))
		for side in [-1.0, 1.0]:
			for i in 7:
				var y: float = lerpf(rings[11][0], rings[6][0], i / 6.0)
				Extras.box(self, st, _surface(rings, y, side * 0.043, 1.0) + lift, Vector3(0.024, 0.024, 0.006),
					t.darkened(0.2 if i % 2 == 0 else 0.1), Basis(Vector3.BACK, PI * 0.25))
			_band(st, [front.call(11) + Vector3(side * 0.032, 0, 0.008), front.call(12) + Vector3(side * 0.026, 0, 0.008)],
				[0.022, 0.014], t.lightened(0.3))
	elif style == "jacket":  # open, with a shirt under it
		_band(st, [front.call(5), front.call(6), front.call(7), front.call(8), front.call(9), front.call(11), front.call(12)],
			[0.012, 0.016, 0.022, 0.03, 0.038, 0.048, 0.04], _under_color())
		for side in [-1.0, 1.0]:  # lapels
			var x := Vector3(side, 0, 0)
			_band(st, [front.call(8) + x * 0.037 + Vector3(0, 0, 0.003), front.call(9) + x * 0.052 + Vector3(0, 0, 0.003),
				front.call(11) + x * 0.058 + Vector3(0, 0, 0.003)], [0.006, 0.018, 0.012], t.darkened(0.3))
	elif style == "hoodie":
		_ball(st, Vector3(0, rings[11][0], -0.105), Vector3(0.105, 0.07, 0.055), t.darkened(0.16), 8, 4)  # the hood, down
		_band(st, [front.call(5), front.call(6)], [0.07, 0.05], t.darkened(0.2))  # pocket
		for side in [-1.0, 1.0]:  # drawstrings
			var x := Vector3(side * 0.028, 0, 0.002)
			_band(st, [front.call(8) + x, front.call(9) + x, front.call(11) + x, front.call(12) + x], [0.005, 0.005, 0.005, 0.005], SHIRT)
	elif style == "polo" or style == "uniform":
		var lift := Vector3(0, 0, 0.004)
		_band(st, [front.call(7), front.call(9), front.call(11)], [0.006, 0.006, 0.006], t.darkened(0.25))  # the placket
		for side in [-1.0, 1.0]:  # the collar
			var x := Vector3(side, 0, 0)
			_band(st, [front.call(11) + x * 0.042 + lift, front.call(12) + x * 0.028 + lift], [0.022, 0.012], t.lightened(0.18))
		if style == "uniform":
			for side in [-1.0, 1.0]:  # pocket flaps
				var x := Vector3(side * 0.052, 0, 0.003)
				_band(st, [front.call(8) + x, front.call(9) + x], [0.022, 0.022], t.darkened(0.2))
			_ball(st, front.call(9) + Vector3(0.052, 0.035, 0.008), Vector3(0.018, 0.022, 0.008), Color(0.85, 0.7, 0.25), 6, 3)  # badge
			_band(st, [front.call(4), front.call(5)], [0.11, 0.11], DARK)  # belt
	elif style == "vest":  # a work vest over a shirt
		_band(st, [front.call(5), front.call(8), front.call(9), front.call(11), front.call(12)], [0.016, 0.022, 0.028, 0.045, 0.035], SHIRT)
		for side in [-1.0, 1.0]:  # tool pockets
			var x := Vector3(side * 0.06, 0, 0.004)
			_band(st, [front.call(5) + x, front.call(7) + x], [0.03, 0.028], t.darkened(0.3))
	Extras.torso(self, st, rings, _look)


func _build_arm(st: SurfaceTool, side: float) -> void:
	var style: String = _look["top_style"]
	var k: float = THICK * (0.88 if _look["gender"] == "female" else 1.0)
	var bulk := 1.12 if style == "jacket" or style == "hoodie" else 1.0
	var sleeve: float = SLEEVES[style]
	if _zombie and side > 0.0 and variant % 2 == 1:
		sleeve *= 0.6
	var t := _color("top")
	if style == "vest":  # the sleeves are those of what is under it
		t = _under_color()
		var under := str(_look.get("under_style", ""))
		if under != "":
			sleeve = SLEEVES[under]
			bulk = 1.12 if under == "jacket" or under == "hoodie" else 1.0
	var s := _color("skin")
	var wrist := -ARM_LENGTH + 0.135  # the hand is 0.135 m
	var hz := 0.042
	# along the bare arm: share of the way to the wrist, half thickness, forward bend
	var arm := [[1.0, 0.028, 0.040], [0.80, 0.036, 0.024], [0.62, 0.041, 0.010], [0.50, 0.038, 0.0], [0.30, 0.046, 0.0]]
	var rings := [
		[wrist - 0.135, 0.0, 0.0, hz + 0.030, s], [wrist - 0.128, 0.012, 0.022, hz + 0.028, s.darkened(0.12)],
		[wrist - 0.095, 0.019, 0.036, hz + 0.018, s.darkened(0.05)], [wrist - 0.055, 0.022, 0.040, hz + 0.008, s],
		[wrist - 0.02, 0.021, 0.030, hz, s],
	]
	for a in arm:
		if sleeve <= 0.0 or a[0] > sleeve + 0.03:
			rings.append([wrist * a[0], a[1] * k, a[1] * k * 1.04, a[2], s])
	if sleeve <= 0.0:  # a bare shoulder
		rings.append_array([
			[wrist * 0.18, 0.050 * k, 0.054 * k, 0.0, s], [-0.025, 0.050 * k, 0.056 * k, -0.002, s],
			[0.010, 0.036 * k, 0.044 * k, -0.004, s], [0.030, 0.0, 0.0, -0.006, s],
		])
	else:
		var cuff := t.darkened(0.14)
		var cr := (0.052 if sleeve < 0.6 else 0.042) * k * bulk
		var bend := maxf(0.0, (sleeve - 0.5) * 0.09)
		rings.append([wrist * sleeve + 0.012, cr * 0.72, cr * 0.72, bend, s.darkened(0.35)])
		rings.append([wrist * sleeve, cr, cr * 1.05, bend, cuff, 0.028 if _zombie else 0.0])
		rings.append([wrist * sleeve + 0.03, cr, cr * 1.05, bend, cuff])
		if sleeve >= 0.6:
			rings.append([wrist * 0.50, 0.047 * k * bulk, 0.049 * k * bulk, 0.0, t])
		rings.append_array([
			[wrist * 0.18, 0.052 * k * bulk, 0.056 * k * bulk, 0.0, t], [-0.025, 0.052 * k * bulk, 0.058 * k * bulk, -0.002, t],
			[0.010, 0.040 * k * bulk, 0.047 * k * bulk, -0.004, t.lightened(0.04)], [0.032, 0.0, 0.0, -0.006, t.lightened(0.04)],
		])
	# the shoulder leans into the body and the elbow stands off it
	for ring in rings:
		while ring.size() < 6:
			ring.append(0.0)
		var y: float = ring[0]
		ring.append(side * (0.034 * smoothstep(0.0, 0.3, -y) - 0.040 * smoothstep(-0.06, 0.035, y)))
	var stains := [[Vector3(side * 0.034, -ARM_LENGTH, 0.05), 0.17]] if _zombie else []
	_loft(st, rings, LIMB_SEGS, 2.0, Transform3D.IDENTITY, stains)
	_ball(st, Vector3(side * 0.022, wrist - 0.052, hz + 0.042), Vector3(0.012, 0.034, 0.013),
		s.lerp(BLOOD, 0.6) if _zombie else s, 5, 3, Basis(Vector3.RIGHT, -0.5))  # thumb


## Rings of a foot and what is on it, from the sole to the ankle.
func _foot(g: float) -> Array:
	var style: String = _look["shoes"]
	var c := _color("shoe_color")
	var s := _color("skin")
	var sole := c.darkened(0.55)
	if style == "sneakers" or style == "high_tops":
		sole = SOLE
	elif style == "slippers":
		sole = c
	var rings := [
		[g, 0.0, 0.0, 0.035, sole.darkened(0.4)], [g, 0.043, 0.118, 0.036, sole.darkened(0.3)], [g + 0.026, 0.047, 0.124, 0.037, sole],
	]
	if style == "sandals":  # a bare foot, a strap over the toes and one round the heel
		var strap := c.lightened(0.05)
		rings.append_array([
			[g + 0.026, 0.040, 0.108, 0.034, s], [g + 0.046, 0.040, 0.100, 0.028, s], [g + 0.046, 0.046, 0.102, 0.028, strap],
			[g + 0.062, 0.044, 0.090, 0.018, strap], [g + 0.062, 0.040, 0.084, 0.016, s], [g + 0.096, 0.035, 0.050, -0.006, s],
			[g + 0.096, 0.042, 0.050, -0.010, strap], [g + 0.116, 0.042, 0.048, -0.010, strap], [g + 0.116, 0.034, 0.040, -0.010, s],
		])
		return rings
	if style == "slippers":  # a bare foot on a flat sole, with a strap over it
		rings.append_array([
			[g + 0.026, 0.040, 0.108, 0.034, s], [g + 0.046, 0.040, 0.100, 0.028, s], [g + 0.046, 0.046, 0.102, 0.028, c],
			[g + 0.074, 0.043, 0.078, 0.008, c], [g + 0.074, 0.037, 0.070, 0.006, s], [g + 0.110, 0.034, 0.040, -0.010, s],
		])
		return rings
	rings.append_array([
		[g + 0.026, 0.046, 0.122, 0.037, c], [g + 0.056, 0.044, 0.108, 0.026, c], [g + 0.080, 0.041, 0.075, 0.004, c.lightened(0.06)],
		[g + 0.110, 0.040, 0.050, -0.010, c],
	])
	if style == "boots":
		rings.append_array([[g + 0.165, 0.052, 0.060, -0.010, c], [g + 0.190, 0.054, 0.063, -0.010, c.lightened(0.1)]])
	elif style == "rubber_boots":
		rings.append_array([[g + 0.200, 0.050, 0.056, -0.010, c], [g + 0.310, 0.058, 0.064, -0.010, c],
			[g + 0.310, 0.060, 0.066, -0.010, c.darkened(0.35)], [g + 0.335, 0.060, 0.066, -0.010, c.darkened(0.35)]])
	elif style == "high_tops":
		rings.append_array([[g + 0.140, 0.047, 0.054, -0.010, c], [g + 0.150, 0.048, 0.056, -0.010, SOLE]])
	return rings


func _build_leg(st: SurfaceTool, side: float) -> void:
	var k: float = THICK * (0.93 if _look["gender"] == "female" else 1.0)
	var style: String = _look["legs_style"]
	var g := -HIP
	var l := _color("legs")
	var s := _color("skin")
	var shoe: String = _look["shoes"]
	var boots := shoe == "boots" or shoe == "rubber_boots"
	var hem := l.darkened(0.2)
	var shorts := style in ["shorts", "capri", "jersey_shorts", "school_skirt"]
	var torn := _zombie and not shorts and (variant % 2 == 0) == (side > 0.0)  # one trouser leg is torn at the knee
	var rings := _foot(g)
	var top_of_shoe := g + (0.330 if shoe == "rubber_boots" else (0.180 if boots else (0.140 if shoe == "high_tops" else 0.085)))
	var knee_end := g * (0.72 if style == "capri" else (0.32 if style == "school_skirt" else 0.55))  # where short legs end
	if shorts or torn:
		if not boots:
			rings.append([g + 0.13, 0.036 * k, 0.038 * k, -0.010, s.darkened(0.08)])
		rings.append([maxf(knee_end + g * 0.11, top_of_shoe + 0.03), 0.049 * k, 0.053 * k, -0.014, s])
		rings.append([knee_end, 0.044 * k, 0.048 * k, -0.002, s.darkened(0.3 if torn else 0.08)])
		rings.append([knee_end + g * 0.01, 0.062 * k, 0.067 * k, 0.0, hem, 0.045 if torn else 0.0])
	else:
		var wide := 1.1 if style == "cargo" or style == "work" else (0.94 if style == "jeans" or style == "joggers" else 1.0)
		var cuff := l.lightened(0.25) if style == "jeans" else hem  # jeans are turned up
		rings.append_array([
			[top_of_shoe + 0.015, 0.040 * k, 0.044 * k, -0.010, hem.darkened(0.4)], [top_of_shoe, 0.055 * k * wide, 0.062 * k * wide, -0.006, cuff],
			[top_of_shoe + 0.035, 0.054 * k * wide, 0.060 * k * wide, -0.008, cuff], [top_of_shoe + 0.036, 0.053 * k * wide, 0.059 * k * wide, -0.008, l.darkened(0.06)],
			[g * 0.64, 0.060 * k * wide, 0.067 * k * wide, -0.012, l],
		])
	var faded := l.lightened(0.14) if style == "jeans" else l
	var thigh := 1.07 if style == "cargo" else 1.0
	rings.append_array([
		[g * 0.47, 0.062 * k * thigh, 0.067 * k * thigh, 0.004, faded], [g * 0.24, 0.074 * k * thigh, 0.082 * k * thigh, 0.004, faded],
		[g * 0.05, 0.081 * k, 0.092 * k, -0.002, l.darkened(0.05)], [0.05, 0.062 * k, 0.076 * k, -0.004, l.darkened(0.15)], [0.075, 0.0, 0.0, 0.0, l],
	])
	var stains := [[Vector3(0.0, g * 0.52, 0.06), 0.13]] if torn else []
	_loft(st, rings, LIMB_SEGS, 2.3, Transform3D(Basis(Vector3.UP, side * 0.12), Vector3.ZERO), stains)
	if style == "school_trousers":  # a pressed crease
		_band(st, [Vector3(0, g * 0.7, 0.058 * k), Vector3(0, g * 0.45, 0.070 * k), Vector3(0, g * 0.1, 0.09 * k)],
			[0.004, 0.004, 0.004], l.lightened(0.2))
	if style == "joggers" or style == "jersey_shorts":  # a stripe down the outside
		var trim := l.lightened(0.55)
		var spots := [[0.86, 0.054], [0.64, 0.057], [0.47, 0.063], [0.24, 0.075], [0.05, 0.082]]  # ankle to hip
		if style == "jersey_shorts":
			trim = Color("#26345c") if l.get_luminance() > 0.35 else Color("#e6e3da")
			spots = [[0.55, 0.062], [0.47, 0.063], [0.24, 0.075], [0.05, 0.082]]
		var pts := []
		var cols := []
		var xf := Basis(Vector3.UP, side * 0.12)
		for p in spots:
			var at := Vector3(side * (p[1] * k + 0.004), g * p[0], -0.004)
			var half := Vector3(0, 0, 0.014 * side)
			pts.append([xf * (at + half), xf * (at - half)])
			cols.append([trim, trim])
		_grid(st, pts, cols, false)
	if style == "work":  # knee pads
		_ball(st, Vector3(0, g * 0.52, 0.054 * k), Vector3(0.040, 0.052, 0.018), l.darkened(0.35), 6, 4)
	if style == "cargo" or style == "work":  # a pocket on the thigh
		_ball(st, Vector3(side * 0.074 * k, g * 0.34, 0.0), Vector3(0.022, 0.07, 0.052), l.darkened(0.18), 6, 4)


# ---------------------------------------------------------------- head and hair

## A point of the skull at height y in direction a (0 is the face).
func _skull(y: float, a: float) -> Vector3:
	for i in HEAD.size() - 1:
		if y <= HEAD[i + 1][0]:
			var t := clampf(inverse_lerp(HEAD[i][0], HEAD[i + 1][0], y), 0.0, 1.0)
			if HEAD[i + 1][1] == 0.0 or HEAD[i][1] == 0.0:  # round over the poles
				t = 1.0 - sqrt(1.0 - t) if HEAD[i + 1][1] == 0.0 else sqrt(t)
			return Vector3(sin(a) * lerpf(HEAD[i][1], HEAD[i + 1][1], t), y, cos(a) * lerpf(HEAD[i][2], HEAD[i + 1][2], t) + lerpf(HEAD[i][3], HEAD[i + 1][3], t))
	return Vector3(0, y, HEAD[-1][3])


func _build_head(st: SurfaceTool) -> void:
	var s := _color("skin")
	var xf := Transform3D(Basis.from_scale(Vector3.ONE * HEAD_SIZE), Vector3.ZERO)
	var female: bool = _look["gender"] == "female"
	var rings := []
	for r in HEAD:
		var jaw := 0.92 if female and r[0] < -0.02 else 1.0
		rings.append([r[0], r[1] * jaw, r[2], r[3], s.darkened(0.10) if r[0] < -0.1 else s])
	_loft(st, rings, SEGS, 2.15, xf, [[Vector3(0.0, -0.085, 0.09), 0.055]] if _zombie else [])
	# the neck runs down into the collar
	var neck := _neck() / HEAD_SIZE
	var base: float = (lerpf(HIP, SHOULDER, 1.09) - HEAD_Y) / HEAD_SIZE
	var back := -0.012 / HEAD_SIZE
	_loft(st, [[base, neck, neck, back, s.darkened(0.25)], [-0.10, neck, neck, back, s.darkened(0.25)], [-0.05, neck, neck, back, s.darkened(0.2)]], 8, 2.0, xf)
	for side in [-1.0, 1.0]:
		_ball(st, xf * Vector3(side * 0.083, -0.008, -0.004), Vector3(0.010, 0.026, 0.016) * HEAD_SIZE, s.darkened(0.08), 5, 3)
	_build_hair(st, xf)
	_build_beard(st, xf)
	Extras.head(self, st, _look)


func _build_beard(st: SurfaceTool, xf: Transform3D) -> void:
	var kind: String = _look["beard"]
	if kind == "none":
		return
	var c := Color(str(_look.get("beard_color", _look["hair_color"])))
	if kind == "stubble":
		_jaw(st, xf, c.lerp(_color("skin"), 0.55), 0.004, 1.35, -0.048)
		return
	if kind == "beard":
		_jaw(st, xf, c, 0.016, 1.45, -0.048)
	if kind == "goatee":
		_jaw(st, xf, c, 0.012, 0.42, -0.072)
	for side in [-1.0, 1.0]:  # the moustache
		var v := _skull(-0.04, side * 0.2)
		_ball(st, xf * (v + Vector3(0, 0, 0.008)), Vector3(0.022, 0.010, 0.010) * HEAD_SIZE, c, 6, 3)


## Hair on the jaw: a shell from under the chin up to `top` at the mouth, `spread` rad to each side.
func _jaw(st: SurfaceTool, xf: Transform3D, c: Color, thick: float, spread: float, top: float) -> void:
	var cols_n := 9
	var rows := 4
	var pts := []
	var cols := []
	for j in rows + 1:
		var row := []
		var crow := []
		for i in cols_n:
			var a := lerpf(-spread, spread, float(i) / (cols_n - 1))
			var high := lerpf(top - 0.012, maxf(top, -0.005), smoothstep(0.55, 1.4, absf(a)))  # up to the sideburns
			var y := lerpf(-0.108, high, float(j) / rows)
			var v := _skull(y, a)
			var out := Vector3(v.x, 0, v.z).normalized()
			row.append(xf * (v + out * (thick if j < rows and i > 0 and i < cols_n - 1 else 0.002)))
			crow.append(c.darkened(0.2 if j == 0 else (0.05 if i % 2 == 0 else 0.0)))
		pts.append(row)
		cols.append(crow)
	_grid(st, pts, cols, false)


func _build_hair(st: SurfaceTool, xf: Transform3D) -> void:
	var style: String = _look["hair_style"]
	if style == "bald":
		return
	var c := _color("hair_color")
	var thick := 0.018
	var front := 0.068  # height of the hairline over the brow, at the temple and at the nape
	var temple := -0.012
	var nape := -0.075
	match style:
		"buzz":
			thick = 0.010
			temple = 0.015
			nape = -0.055
			c = c.lerp(_color("skin"), 0.22)
		"long", "bob":
			thick = 0.020
			front = 0.074
		"bun", "ponytail", "pigtails":
			thick = 0.013
			front = 0.076
			temple = 0.0
		"curly":
			thick = 0.024
		"spiky":
			thick = 0.012
			temple = 0.01
			nape = -0.055
		"undercut", "mohawk":  # shaved sides
			thick = 0.006
			temple = 0.02
			nape = -0.035
			c = c.lerp(_color("skin"), 0.4 if style == "undercut" else 0.55)
		"afro":
			thick = 0.03
		"braid":
			thick = 0.015
			front = 0.074
		"side_part":
			front = 0.074
		"center_part":
			front = 0.082
		"slick":
			thick = 0.010
			front = 0.088
			temple = 0.0
		"crew":
			thick = 0.010
			front = 0.080
			temple = 0.018
			nape = -0.052
		"mullet":
			thick = 0.014
			front = 0.076
		"top_knot":
			thick = 0.008
			front = 0.078
			temple = 0.012
			nape = -0.05
		"pixie":
			thick = 0.020
			temple = -0.03
			nape = -0.062
		"shoulder", "bangs":
			thick = 0.019
			front = 0.074
		"high_pony", "twin_braids", "twin_buns":
			thick = 0.013
			front = 0.076
			temple = 0.0
	var hatted: bool = _look.get("hat", "none") != "none"
	if hatted:  # a hat presses the hair down: nothing of it may stand through
		thick = minf(thick, 0.010)
	var drop := Vector3(0, -0.045 if hatted else 0.0, 0)  # tied hair sits under the rim
	_cap(st, xf, c, thick, front, temple, nape)
	var light := c.lightened(0.07)
	match style:
		"long":
			_curtain(st, xf, c, thick, [0.045, 0.0, -0.06, -0.13, -0.19, -0.225], [1.0, 1.05, 1.07, 1.07, 1.0, 0.86])
		"bob":
			_curtain(st, xf, c, thick, [0.045, 0.0, -0.04, -0.07, -0.09, -0.098], [1.0, 1.1, 1.18, 1.22, 1.15, 0.95])
		"undercut" when not hatted:
			var full := _color("hair_color")
			for p in [[0.0, 0.118, 0.035], [0.0, 0.122, -0.015], [0.0, 0.11, -0.06], [-0.04, 0.108, 0.025], [0.04, 0.108, 0.025]]:
				_lump(st, xf, Vector3(p[0], p[1], p[2]), Vector3(0.046, 0.026, 0.05), full)
		"mohawk" when not hatted:
			var full := _color("hair_color")
			for p in [[0.098, 0.078], [0.13, 0.045], [0.145, 0.0], [0.135, -0.048], [0.108, -0.085], [0.068, -0.103]]:
				_lump(st, xf, Vector3(0, p[0], p[1]), Vector3(0.018, 0.038, 0.032), full)
		"afro":
			for row in ([[0.0, 9, 0.088]] if hatted else [[0.13, 6, 0.055], [0.09, 9, 0.095], [0.035, 9, 0.105]]):
				for i in row[1]:
					var a: float = TAU * (i + 0.5) / row[1]
					if cos(a) > (0.75 if row[0] > 0.06 else 0.1):
						continue
					_lump(st, xf, Vector3(sin(a) * row[2], row[0], cos(a) * row[2] - 0.012), Vector3.ONE * 0.048, light if i % 2 == 0 else c)
			if not hatted:
				_lump(st, xf, Vector3(0, 0.14, -0.01), Vector3(0.075, 0.048, 0.075), c)
		"braid":
			var at := Vector3(0, 0.02, -0.108) + drop
			for i in 7:
				_lump(st, xf, at, Vector3(0.032 - i * 0.002, 0.026, 0.024), light if i % 2 == 0 else c)
				at += Vector3(0, -0.036, -0.006 if i < 2 else 0.001)
			_lump(st, xf, at + Vector3(0, 0.012, 0), Vector3(0.016, 0.012, 0.016), DARK)
		"bun":
			var low := Vector3(0, -0.11 if hatted else 0.0, 0)
			_lump(st, xf, Vector3(0, 0.112, -0.112) + low, Vector3(0.046, 0.044, 0.044), light)
			_lump(st, xf, Vector3(0, 0.092, -0.088) + low, Vector3(0.034, 0.034, 0.034), DARK)
		"ponytail":
			_lump(st, xf, Vector3(0, 0.05, -0.105) + drop, Vector3(0.028, 0.028, 0.028), DARK)
			_lump(st, xf, Vector3(0, 0.03, -0.138) + drop, Vector3(0.042, 0.052, 0.038), light)
			_lump(st, xf, Vector3(0, -0.035, -0.148) + drop, Vector3(0.036, 0.058, 0.032), c)
			_lump(st, xf, Vector3(0, -0.098, -0.14) + drop, Vector3(0.022, 0.044, 0.022), c)
		"pigtails":
			for side in [-1.0, 1.0]:
				_lump(st, xf, Vector3(side * 0.088, 0.0, -0.042), Vector3(0.022, 0.022, 0.022), DARK)
				_lump(st, xf, Vector3(side * 0.112, -0.04, -0.045), Vector3(0.034, 0.052, 0.034), light)
				_lump(st, xf, Vector3(side * 0.124, -0.1, -0.038), Vector3(0.026, 0.042, 0.026), c)
		"curly":
			for row in ([[0.0, 10], [-0.035, 9]] if hatted else [[0.105, 6], [0.07, 10], [0.025, 10], [-0.025, 9]]):
				for i in row[1]:
					var a: float = TAU * (i + 0.5) / row[1]
					if cos(a) > (0.8 if row[0] > 0.06 else 0.2):  # the face stays clear
						continue
					var v := _skull(row[0], a)
					_lump(st, xf, v + Vector3(v.x, row[0] * 0.3, v.z) * 0.22, Vector3.ONE * 0.034, light if i % 2 == 0 else c)
			if not hatted:
				_lump(st, xf, Vector3(0, 0.128, 0.0), Vector3(0.048, 0.034, 0.048), light)
		"side_part" when not hatted:  # swept over from a parting on the left
			_lump(st, xf, Vector3(0.014, 0.096, 0.044), Vector3(0.068, 0.036, 0.052), c)
			_lump(st, xf, Vector3(0.046, 0.084, 0.044), Vector3(0.040, 0.034, 0.046), light)
			_lump(st, xf, Vector3(-0.046, 0.090, 0.032), Vector3(0.032, 0.026, 0.046), c)
		"center_part":
			for side in [-1.0, 1.0]:
				if not hatted:
					_lump(st, xf, Vector3(side * 0.040, 0.092, 0.050), Vector3(0.042, 0.032, 0.046), light)
				_lump(st, xf, Vector3(side * 0.078, 0.050, 0.060), Vector3(0.018, 0.040, 0.024), c)
		"slick" when not hatted:
			_lump(st, xf, Vector3(0, 0.090, -0.004), Vector3(0.074, 0.040, 0.088), c)
			_lump(st, xf, Vector3(0, 0.070, -0.088), Vector3(0.060, 0.042, 0.028), light)
		"crew" when not hatted:
			_lump(st, xf, Vector3(0, 0.090, 0.018), Vector3(0.068, 0.034, 0.072), c)
		"mullet":
			_curtain(st, xf, c, thick, [0.02, -0.04, -0.08, -0.12, -0.155, -0.175], [0.95, 1.02, 1.1, 1.18, 1.16, 1.0], 2.15)
		"top_knot" when not hatted:
			var full := _color("hair_color")
			_lump(st, xf, Vector3(0, 0.130, -0.012), Vector3(0.028, 0.018, 0.028), DARK)
			_lump(st, xf, Vector3(0, 0.158, -0.018), Vector3(0.040, 0.034, 0.040), full)
		"pixie":
			if not hatted:
				_lump(st, xf, Vector3(-0.028, 0.095, 0.066), Vector3(0.058, 0.024, 0.032), light)
				_lump(st, xf, Vector3(0, 0.110, -0.030), Vector3(0.062, 0.028, 0.062), c)
			for side in [-1.0, 1.0]:  # a wisp before each ear
				_lump(st, xf, Vector3(side * 0.080, -0.030, 0.034), Vector3(0.012, 0.030, 0.016), c)
		"shoulder":
			_curtain(st, xf, c, thick, [0.045, 0.0, -0.05, -0.10, -0.14, -0.158], [1.0, 1.07, 1.12, 1.18, 1.22, 1.08])
		"bangs":
			_curtain(st, xf, c, thick, [0.045, 0.0, -0.06, -0.13, -0.19, -0.225], [1.0, 1.05, 1.07, 1.07, 1.0, 0.86])
			for i in 5:  # cut straight across the brow
				var x := (i - 2) * 0.030
				_lump(st, xf, Vector3(x, 0.060 if hatted else 0.076, 0.092 - absf(x) * 0.22),
					Vector3(0.019, 0.015 if hatted else 0.028, 0.010), c if i % 2 == 0 else light)
		"high_pony":
			var at := [Vector3(0, 0.096, -0.080), Vector3(0, 0.092, -0.114), Vector3(0, 0.048, -0.134), Vector3(0, -0.008, -0.138),
				Vector3(0, -0.058, -0.128)]
			var big := [0.028, 0.040, 0.040, 0.032, 0.020]
			for i in at.size():
				_lump(st, xf, at[i] + (Vector3(0, -0.08, 0.01) if hatted else Vector3.ZERO),
					Vector3(big[i], big[i] * 1.2, big[i]), DARK if i == 0 else (light if i % 2 == 1 else c))
		"twin_braids":
			for side in [-1.0, 1.0]:
				var at := Vector3(side * 0.078, -0.030, -0.062)
				for i in 6:
					_lump(st, xf, at, Vector3(0.026 - i * 0.002, 0.024, 0.022), light if i % 2 == 0 else c)
					at += Vector3(side * 0.007, -0.033, 0.006 if i > 1 else 0.0)
				_lump(st, xf, at + Vector3(0, 0.010, 0), Vector3(0.014, 0.010, 0.014), DARK)
		"twin_buns":
			for side in [-1.0, 1.0]:
				var at := Vector3(side * 0.076, -0.028, -0.078) if hatted else Vector3(side * 0.064, 0.125, -0.028)
				_lump(st, xf, at, Vector3(0.040, 0.038, 0.040), light)
				_lump(st, xf, at * Vector3(0.85, 0.86, 0.8), Vector3(0.030, 0.026, 0.030), DARK)
		"spiky" when not hatted:
			for row in [[0.11, 4], [0.09, 8], [0.055, 9]]:
				for i in row[1]:
					var a: float = TAU * (i + 0.25) / row[1]
					if row[0] < 0.07 and cos(a) > 0.5:
						continue
					var v := _skull(row[0], a)
					var up := Vector3(v.x * 7.0, 0.7, v.z * 7.0 + 0.15).normalized()
					_loft(st, [[-0.01, 0.027, 0.027, 0.0, c], [0.06, 0.0, 0.0, 0.0, light]], 5, 2.0,
						xf * Transform3D(Basis(Quaternion(Vector3.UP, up)), v))


## A ball of hair, placed and sized in head units.
func _lump(st: SurfaceTool, xf: Transform3D, at: Vector3, r: Vector3, c: Color) -> void:
	_ball(st, xf * at, r * HEAD_SIZE, c, 6, 4)


func _hairline(a: float, front: float, temple: float, nape: float) -> float:
	var d := absf(wrapf(a, -PI, PI))
	if d < 0.75:
		return front - 0.012 * d
	if d < 1.2:
		return lerpf(front - 0.009, temple, smoothstep(0.75, 1.2, d))
	return lerpf(temple, nape, smoothstep(1.55, 2.3, d))


## The hair on the skull: a shell that starts at the hairline. Lifted a little to one side over the brow.
func _cap(st: SurfaceTool, xf: Transform3D, c: Color, thick: float, front: float, temple: float, nape: float) -> void:
	# a thin shell takes the sides of the skull under it, or skin shows through in specks
	var segs := SEGS if thick <= 0.011 else SEGS + 4
	var rows := 6
	var pts := []
	var cols := []
	for j in rows + 1:
		var row := []
		var crow := []
		for i in segs:
			var a := TAU * (i + 0.5) / segs
			var low := _hairline(a, front, temple, nape)
			if thick > 0.01 and cos(a) > 0.3:  # an uneven fringe, higher at the parting
				low += (0.007 if i % 2 == 0 else -0.007) + 0.012 * sin(a * 1.6 + 0.4)
			var t := maxf(0.0, float(j - 1) / (rows - 1))
			var y := lerpf(low, 0.115, sin(t * PI * 0.5))
			var v := _skull(y, a)
			var out := (v - Vector3(0, 0.0, -0.004)).normalized()
			var th := 0.0 if j == 0 else thick
			if j > 0 and thick > 0.01:
				var face := maxf(0.0, cos(a))
				th += 0.012 * face * (1.0 - t) * (0.7 + 0.5 * sin(a + 0.6))  # a fringe
				if j < rows:
					th += 0.004 * (1.0 if i % 2 == 0 else -1.0)  # locks
			row.append(xf * (v + out * th - Vector3(0, 0.002 if j == 0 else 0.0, 0)))
			crow.append(c.darkened(0.25 * (1.0 - t)).lightened(0.05 * t + (0.04 if i % 2 == 0 else 0.0)) if j > 0 else c.darkened(0.4))
		pts.append(row)
		cols.append(crow)
	_grid(st, pts, cols)


## Hair that hangs: a curtain with an inside, behind the head from `from` rad each side of the face, `levels` high to low.
func _curtain(st: SurfaceTool, xf: Transform3D, c: Color, thick: float, levels: Array, flare: Array, from := 1.32) -> void:
	var n := 11
	var pts := []
	var cols := []
	for inside in 2:
		for q in levels.size():
			var j: int = levels.size() - 1 - q if inside == 0 else q
			var row := []
			var crow := []
			for i in n:
				var a := lerpf(from, TAU - from, float(i) / (n - 1))
				var edge := i == 0 or i == n - 1
				var v := _skull(0.045, a)
				var r := Vector3(v.x, 0, v.z)
				r += r.normalized() * thick
				r *= flare[j]
				if inside == 1:
					r -= r.normalized() * (0.0 if edge else 0.022)
				r.y = levels[j] + (0.03 if edge and j > 2 else 0.0)
				row.append(xf * r)
				crow.append(c.darkened(0.45 if inside == 1 else 0.05 * j + (0.06 if i % 2 == 0 else 0.0)))
			pts.append(row)
			cols.append(crow)
	pts.append(pts[0])
	cols.append(cols[0])
	_grid(st, pts, cols, false)
