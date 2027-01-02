extends CharacterBody3D
## 3D player. Authority = owning peer (node name is the peer id). Position, rotation, health, dead flag,
## name, outfit colors and in-car flag replicate to others. Survival stats, skills, wounds, inventory and
## HUD exist only on the owning peer. World units are meters; the body origin is at the feet.

const CORPSE := preload("res://scripts/corpse.gd")
const Settle := preload("res://scripts/settle.gd")
const BreakIn := preload("res://scripts/break_in.gd")
const Windows := preload("res://scripts/windows.gd")
const InventoryScript := preload("res://scripts/inventory.gd")
const SkillsScript := preload("res://scripts/skills.gd")
const CharData := preload("res://scripts/character_data.gd")
const ModelScript := preload("res://scripts/character_model.gd")
const Smooth := preload("res://scripts/smooth.gd")
const HudScript := preload("res://scripts/hud.gd")
const TouchScript := preload("res://scripts/touch_controls.gd")
const Combat := preload("res://scripts/combat.gd")
const VehicleSim := preload("res://scripts/vehicle_sim.gd")
const UI := preload("res://scripts/ui.gd")
const CrosshairScript := preload("res://scripts/crosshair.gd")
const GEOM := preload("res://scripts/building_geometry.gd")
const Anim := preload("res://scripts/anim.gd")
const LIMP_HEALTH := 0.35  # of full health: below it one walks with a limp
const BED_REACH := 2.5  # m to the bed a sleeper is drawn on

const SPEED := 4.0  # m/s walking; a zombie does 2.2
const SPRINT_MULT := 1.6
const CROUCH_MULT := 0.6
const SPRINT_DRAIN := 20.0  # stamina per second while sprinting
const STAMINA_REGEN := 14.0
const STAMINA_DELAY := 0.8  # seconds after sprinting before stamina comes back
const STAMINA_RECOVER := 25.0  # once exhausted, sprint again only above this
const SPRINT_NOISE_EVERY := 0.8
const SPRINT_NOISE_RADIUS := 10.0
const WALK_NOISE_RADIUS := 4.0  # crouching is silent
const RECOIL_DECAY := 0.08  # radians of extra spread lost per second
const RECOIL_MAX := 0.3
const RECOIL_UNSETTLE := 0.4  # of its settling time, what a shot takes back from the aim
const INTERACT_RANGE := 1.8
const SINK_RANGE := 1.4
const VEHICLE_RANGE := 2.4
const ANY_WAY_RANGE := 0.8  # m: this near, USE works whichever way one faces
const USE_CONE := 0.25  # further off: the cosine of the widest angle from straight ahead
const CHEST := Vector3(0, 1.0, 0)  # reach is judged at this height above the floor
const CAM_YAW := PI / 4.0  # 45 degrees: the view at the start, turned by dragging from there (cam_yaw)
const TURN_PER_PIXEL := 0.006  # rad of view per pixel dragged
const YAW_SAVE_S := 0.5  # s of rest after a turn before the angle is written to disk
const CAM_PITCH := -0.6155  # about -35.26 degrees (true isometric)
const CAM_DISTANCE := 25.0
const CAM_SIZE := 11.0  # orthographic vertical extent in meters, before the player zooms
const CAM_SIZE_MIN := 8.0
const CAM_SIZE_MAX := 16.0
const WHEEL_STEP := 1.1  # zoom per notch of the mouse wheel

# Survival rates, per real second. 100 = fine, 0 = starving/dehydrated/exhausted.
const HUNGER_RATE := 100.0 / (55.0 * 60.0)  # full to empty in 55 real minutes
const THIRST_RATE := 100.0 / (35.0 * 60.0)  # in 35
const FATIGUE_RATE := 100.0 / (75.0 * 60.0)  # in 75
const REST_SECONDS := 12.0  # enough to get from empty to full at REST_RATE
const REST_RATE := 9.0  # fatigue regained per second while resting
# Health comes back slowly by itself, faster when well fed. Not while a wound bleeds, nor while infected or sick, so
# bleeding and illness kill if ignored. It does not come back while food, water or rest is at 0, so each of those kills.
const REGEN_RATE := 0.09  # health per second
const REGEN_FED_RATE := 0.36  # with food at REGEN_FED or more
const REGEN_FED := 75.0
const IDLE_AFTER := 5.0  # s of standing still, neither hit nor hitting, before health comes back faster
const IDLE_REGEN_MULT := 2.5
const SLEEP_SECONDS := 3.0  # the least a sleeper lies there; longer until rested

const FALL_SECONDS := 1.3  # going down and lying there; getting up takes Anim.seconds("getup") more
const FALL_IMMUNE := 5.0  # s after getting up in which nothing knocks them down again
const FALL_HURT_CHANCE := 0.4  # that a fall costs health and leaves a bleeding scratch on a leg
const FALL_HURT_MIN := 5.0
const FALL_HURT_MAX := 10.0
const HEAVY_HIT := 20.0  # damage of one blow that floors
# Bare hands keep a zombie at arm's length: while fighting with them a bite does this part of its damage, and wounds
# this part as often, so that one zombie costs about 3% of health on Normal. Only the zombies that were hit are held off.
const FIST_GUARD := 0.08
const FIST_GUARD_SECONDS := 1.0  # after a punch, shove or stomp that met a zombie
const STONE_SWAP_NEAR := 2.0  # m: a standing zombie this near takes the stones out of the hand
const STONE_SWAP_CLEAR := 3.0  # m: they come back once no zombie is this near
const CROWD := 3  # zombies this near make a hit floor them, sometimes
const CROWD_REACH := 1.6  # m
const CROWD_FALL := 0.3  # chance of it, also for the blow of a heavily built zombie
const CLIMB_FALL := 0.15  # chance of coming down badly from a window; certain when tired, loaded or lame
const RUN_OVER_SPEED := 3.0  # m/s of a vehicle that knocks down one on foot
const THROWN_IMPACT := 9.0  # of a crash that throws a rider off two wheels
const COOK_SECONDS := 14.0 / 1.35
const FULL := 99.0  # food, water or rest at this or more: no more eating, drinking or sleeping
const BARRICADE_SECONDS := 4.0
const BANDAGE_SECONDS := 4.0  # one bandage on one wound
const TAP_SAFE := 6  # drinks and fills from taps in a game day; then the tap gives nothing
const TAP_FULL := 95.0  # water at which a tap fills a bottle; under it they drink first
const SICK_ROTTEN := 60.0  # seconds sick after rotten food
const SICK_RISKY := 40.0  # after raw food, tap or dirty water (when it makes you sick)
const TAP_SICK := 0.08  # chance that tap water, from the tap or from a bottle filled there, makes one sick
const DIRTY_SICK := 0.15  # and dirty water
const RAW_SICK := 0.35  # and raw food
const SICK_CORPSE := 90.0  # after staying by dead bodies: long enough to be felt, 4.5 health
const SICK_DRAIN := 0.05  # health per second while sick
const SICK_THIRST := 1.5  # thirst multiplier while sick
const STARVE_DRAIN := 0.2  # health per second with no food left
const PARCHED_DRAIN := 0.4  # with no water
const SPENT_DRAIN := 0.05  # with no rest
const INFECTION_SERIOUS_AFTER := 450.0  # s an untreated infection takes to turn serious
const INFECTION_DRAIN_EARLY := 0.02  # health per second, early or half cured
const INFECTION_DRAIN_SERIOUS := 0.1
const INFECTION_SERIOUS_DOSES := 2  # doses of antibiotics a serious infection needs; an early one needs 1
const INFECT_CHANCE := 0.1  # that a bite wound infects
const RECOVER_EVERY := 30.0  # s between the body's chances to get over things by itself
const BLEED_STOP_CHANCE := 0.25  # each time, that an unbandaged scratch or laceration stops bleeding
const SCRATCH_HEAL_CHANCE := 0.2  # each time, that a scratch is healed
const INFECTION_CLEAR_CHANCE := 0.05  # each time, that an early infection goes by itself
const SICK_CLEAR_CHANCE := 0.2  # each time, that sickness passes early
const SPLINT_MEND_CHANCE := 0.05  # each time, that a splinted bone has knit early
const BONE_MEND_CHANCE := 0.02  # and one without a splint
const SCRATCH_FESTERS_AT := 60.0  # s an unbandaged scratch is left before it may turn bad
const SCRATCH_INFECT_CHANCE := 0.06  # and the chance that it does then
const BANDAGES_TWO := 0.35  # chance a laceration or bite needs two bandages
const BANDAGES_THREE := 0.15  # and three; else one does
const HEAVY_FRACTION := 0.75
const HEAVY_SPEED := 0.85

const FIST_DAMAGE := 10
const FIST_RANGE := 1.5
const FIST_NOISE := 4.0
const ATTACK_COOLDOWN := 0.5
const REPORT_SECONDS := 10.0
const BUBBLE_SECONDS := 5.0
const BARRICADE_HP := 15

# Wounds: bleed rate per second while untreated, and seconds of treated time until healed.
const WOUND_BLEED := {"scratch": 0.08, "laceration": 0.25, "bite": 0.4, "fracture": 0.0}
const WOUND_CLOTS := {"scratch": 30.0, "laceration": 90.0}  # s until an untreated wound stops bleeding by itself
const WOUND_HEAL := {"scratch": 40.0, "laceration": 200.0, "bite": 300.0, "fracture": 500.0}
const PART_SLOTS := {"head": ["head"], "torso": ["torso", "mid", "outer"], "arms": ["torso", "mid", "outer"], "legs": ["legs", "feet"]}
const LAYER_PROTECT_CAP := 0.65  # the most that tops worn over one another stop
const WARM_ENOUGH := 0.45  # warmth of the tops that the heat does not punish: one jacket
const WARM_MOST := 0.6  # warmth above that counts no further
const WARM_THIRST := 1.0 / 3.0  # extra thirst in the heat for each unit of it: 20% at WARM_MOST
const DEFAULT_TOP := "#4a78c2"
const DEFAULT_LEGS := "#35384f"

# Replicated to everyone.
var health := 100.0
var max_health := 100.0  # the profession's
var max_stamina := 100.0
var dead := false
var display_name := ""
var in_car := false
var seated_open := false  # replicated: riding in an open vehicle (jeepney, tricycle), so the body stays visible
var look_top := DEFAULT_TOP
var look_legs := DEFAULT_LEGS
var look_gender := "male"
var look_hair := "short"
var look_hair_color := "#5a3219"
var look_skin := "#e0b48e"
var look_top_style := "tshirt"
var look_legs_style := "trousers"
var look_shoes := "sneakers"
var look_beard := "none"
var look_beard_color := "#5a3219"
var look_shoe_color := CharData.DEFAULT_SHOES
var look_held := ""  # replicated: the weapon seen in the hand, see character_model.hold
var look_extra := ""  # body type, hat, bags and so on, as CharData.extra_of
var stealth_level := 0  # replicated so the host's zombies can scale how far they notice this player
var crouching := false  # replicated: zombies notice a crouched player from less far away
var sprinting := false
var stance := 0  # replicated: 0 none, 1 melee, 2 gun
var action := 0:  # replicated: counts fighting moves, the last three bits say which (see character_model.act)
	set(v):
		if v != action and _heard_action and _model:
			_model.act(v % 8)
		action = v
		_heard_action = true
var _heard_action := false  # another peer's first value is history, not a move to show
# Replicated, looks only: nothing in the game reads them, so a changed client can only move its own body about.
var emote := 0:  # counts things done once, the last four bits say which (Anim.EMOTES)
	set(v):
		if v != emote and _heard_emote and _model:
			_model.play(Anim.EMOTES[clampi(posmod(v, 16), 0, Anim.EMOTES.size() - 1)])
		emote = v
		_heard_emote = true
var _heard_emote := false
var opened := ""  # the thing they have open (container id or "s_<built id>"), "" none: every peer shows it (opening.gd)
var _open_from := Vector3.ZERO
var _open_left := 0.0  # s until it shuts by itself; 0: it stays while its screen is open
const OPEN_WALK := 1.0  # m from where it was opened
const OPEN_NOISE := 4.0  # m
var pose_state := 0:  # what goes on (Anim.STATES)
	set(v):
		pose_state = clampi(v, 0, Anim.STATES.size() - 1)
var limping := false
var _was_in_car := false
var _stood_at := Vector3.ZERO  # where it was before getting into a car
var _car_t := 0.0  # s of getting in that are left
var _dead_t := 0.0  # s since death
var _headshot := false  # the last hit rolled was one to the head

# Owner only.
var hunger := 100.0
var thirst := 100.0
var fatigue := 100.0
var stamina := 100.0
var exhausted := false  # out of breath: no sprinting until stamina recovers
var aiming := false  # aim stick or mouse is active this frame
var aim_dir := Vector3(0, 0, 1)
var _guards := {}  # zombie name -> s left of FIST_GUARD against it
var _melee_last := {}  # the melee weapon last in hand
var _stones_away := {}  # the stones swapped out of the hand by a close zombie
var _own_choice := false  # a weapon picked while swapped: no swapping until no zombie is near
var readying := false  # in the stance: ATTACK dragged, or the right mouse button
var on_target := false  # in the stance with something to hit
var crosshair := Vector3.ZERO  # flat offset from the player, while a gun is aimed in the stance
var locked: Node3D  # the zombie a gun aimed by touch is locked on
var _lock_t := 0.0  # s on that target
var _lock_at := Vector3.ZERO  # the crosshair when it was last looked for
var _lock_dir := Vector3.ZERO  # and the way of the drag
var _view_shift := Vector3.ZERO  # camera, away from the player
var _view_zoom := 1.0
var _cam_size := CAM_SIZE  # as zoomed by wheel or pinch
var reloading := false
var reload_part := 0.0  # 0 to 1, how far the reload is
var _reload_gun: Dictionary = {}  # the gun being reloaded
var _reload_t := 0.0
var _dry_told := false  # "Out of ammo" was said for this lock
var _settle_t := 0.0  # s the gun has settled, up to its "settle"
var _settle_on := 0  # instance id of the target it settles on
var _settle_gun: Dictionary = {}
var bleeding := false
var respawning := false  # asked the host where to wake up, waiting for the answer
var sick := 0.0  # seconds of sickness left
var tap_day := 0  # the game day tap_uses counts
var tap_uses := 0
var _corpse_t := 0.0  # s spent by dead bodies lately
var heavy := false  # carrying more than HEAVY_FRACTION of what the bag holds
var heat := 1.0  # thirst multiplier from the weather, see GameState.heat_mult
var infected := false
var infected_part := ""  # the part whose wound brought the infection
var infected_from := "bite"  # "bite" or "scratch"
var infection_t := 0.0  # s since infection
var infection_doses := 0  # taken against a serious infection
var wounds: Array = []
var profession := ""  # replicated: the host applies its modifiers to noticing and building
var look_base: Dictionary = CharData.defaults()  # what the player chose; worn clothes override the colours
var created := false
var skills = SkillsScript.new()
var inv = InventoryScript.new()
var hud
var controls: Control
var cam: Camera3D
var _glow: OmniLight3D
var cam_yaw := CAM_YAW  # where the camera looks from; everything that depends on the view reads this
var _yaw_save_t := 0.0  # above 0 while a turned or zoomed view is not yet saved
var near_prompt := ""
var near_verb := ""  # short word for the USE button, "" when nothing is in reach
var driving: Node3D  # the vehicle, when this player is in seat 0
var riding: Node3D  # the vehicle, when this player sits in another seat
var seat_idx := -1
var _task_car: Node3D  # vehicle being repaired or righted
var _task_kind := ""
var _task_t := 0.0
var _task_total := 0.0
var _break_door: Node3D  # door being broken in
var _break_how := ""  # "pry", "pick", "planks" or "bash"
var _break_t := 0.0  # s of work done, or until the next hit
var _break_from := 0  # what the boards of a door could take when the bashing began
var _body: Node3D  # corpse being burned or buried
var _body_how := ""
var _body_t := 0.0

var _near: Node3D
const THINGS_REACH := 6.0  # m: over VEHICLE_RANGE by the metre one may walk before they are looked up again, and then some
var _things: Array = []  # see _things_near
var _things_at := Vector3.INF
var _things_count := -1
var _things_until := 0
var _window := {}  # the window in reach, when nothing else is (world.window_near)
## Eating, drinking, cooking or barricading under way: {kind (an Anim state), t, total, from, and stack, recipe or tap}. Nothing is
## taken until the ring is full, so stopping loses nothing.
var _use := {}
var _fall_t := 0.0  # s left on the ground and getting up
var _fall_immune := 0.0
var _window_task := {}  # {how: "climb", "break", "planks" or "bash", window, t, to}, standing still until done
var _bashed := {}  # door id -> blows this player has landed on its lock
var _door_press: Node3D  # the door USE is being held at: a tap opens, a hold turns the lock
var _door_hold := 0.0
var _lock_hinted := false  # told once how to turn a lock
var asleep := false  # in bed until rested, or until they move or are hurt. The world goes on
var _sleep_t := 0.0  # s of SLEEP_SECONDS left
var _e_was := false
var _h_was := false
var _l_was := false
var _m_was := false
var _tab_was := false
var _mouse_pos := Vector2.ZERO  # of the real mouse, see _input
var _space_was := false
var _r_was := false
var mouse_aim := false  # a mouse is in use: the cursor aims, left click fires, right button takes the stance
var _attack_cd := 0.0
var _shove_cd := 0.0  # until the next shove
var _resting := 0.0
var _idle_t := 0.0  # s they have been idle, see IDLE_AFTER
var _idle_at := Vector3.ZERO
var _recover_t := 0.0  # s towards the next RECOVER_EVERY
var _report_t := REPORT_SECONDS
var _label: Label3D
var hidden_from_camera := false  # a wall, door or roof is in the way (world.gd), so the line shows
var under_leaves := false  # a tree is over them (world.gd): the line shows through the leaves
var _bubble: Label3D
var _bubble_t := 0.0
var _enter_was := false
var _model
var _draw: Node3D  # holds all that is seen, drawn smoothly for other players (smooth.gd)
var _smooth := Smooth.new()
var _light: OmniLight3D
var _applied_look := ""
var _stealth_t := 0.0
var _stamina_wait := 0.0
var _sprint_noise_t := 0.0  # until the next footstep noise
var _step_radius := 0.0  # of the last footstep noise, 0 when silent
var notice := 0.0  # 0..1, how much a zombie has noticed this player; the host tells the owner
var _recoil := 0.0
var _moving := false
var _c_was := false
var _f_was := false
var _weapon_keys_was := {}  # number key -> true while it is down
var lamp_off := false  # replicated: the gun's flashlight is switched off


func _enter_tree() -> void:
	set_multiplayer_authority(name.to_int())


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	# Players pass through each other: they all start and respawn on one spot, and two bodies in the same place
	# could not move at all.
	for other in get_tree().get_nodes_in_group("players"):
		if other != self:
			add_collision_exception_with(other)
			other.add_collision_exception_with(self)
	_build_body()
	_heard_action = is_multiplayer_authority()
	_heard_emote = _heard_action

	var cfg := SceneReplicationConfig.new()
	for prop in [^".:position", ^".:rotation", ^".:health", ^".:dead", ^".:display_name", ^".:in_car", ^".:seated_open",
			^".:look_top", ^".:look_legs", ^".:look_gender", ^".:look_hair", ^".:look_hair_color", ^".:look_skin",
			^".:look_top_style", ^".:look_legs_style", ^".:look_shoes", ^".:look_shoe_color", ^".:look_beard",
			^".:look_beard_color", ^".:look_extra", ^".:look_held",
			^".:stealth_level", ^".:crouching", ^".:sprinting", ^".:profession",
			^".:stance", ^".:action", ^".:emote", ^".:pose_state", ^".:limping", ^".:opened", ^".:lamp_off"]:
		cfg.add_property(prop)
		cfg.property_set_replication_mode(prop, SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"  # fixed name: auto names differ per peer and break the replication path
	sync.replication_config = cfg
	sync.root_path = ^".."
	# Children added after _enter_tree do not inherit authority; default is host (1).
	sync.set_multiplayer_authority(name.to_int())
	Net.gate_sync(sync)
	sync.synchronized.connect(func(): _smooth.push(position, rotation.y, int(in_car) + 2 * int(dead)))
	add_child(sync)

	if is_multiplayer_authority():
		display_name = Net.player_name
		add_to_group("local_player")
		cam = Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_cam_size = clampf(Settings.view_size, CAM_SIZE_MIN, CAM_SIZE_MAX)
		cam.size = _cam_size
		cam.near = 0.1
		cam.far = 80.0
		cam.top_level = true
		add_child(cam)
		cam.current = true
		# One soft light on the survivor, so that they and what is around them stay readable at night.
		_glow = OmniLight3D.new()
		_glow.position = Vector3(0, 2.6, 0)
		_glow.omni_range = 9.0
		_glow.light_color = Color(0.95, 0.9, 0.8)
		_glow.visible = false
		add_child(_glow)
		cam_yaw = Settings.view_yaw
		_update_camera()

		var layer := CanvasLayer.new()
		controls = TouchScript.new()
		layer.add_child(controls)
		add_child(layer)
		hud = HudScript.new()
		add_child(hud)
		hud.setup(self, controls)
		var xh := CrosshairScript.new()
		xh.player = self
		layer.add_child(xh)
		inv.changed.connect(_update_look)
		inv.changed.connect(_report_soon)
		skills.leveled.connect(_on_level_up)

		var restore: Dictionary = _world().take_pending_restore()
		if not restore.is_empty():
			load_save(restore)
		if not created:
			if GameState.new_character.is_empty():
				hud.show_creation()
			else:  # chosen in the menu, before the world loaded
				create_character.call_deferred(GameState.new_character)
				GameState.new_character = {}


func _world() -> Node:
	return get_node("../..")


func _build_body() -> void:
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = 1.7
	col.shape = shape
	col.position.y = 0.85
	add_child(col)

	_draw = Node3D.new()
	_draw.name = "Draw"
	add_child(_draw)
	_model = ModelScript.new()
	_draw.add_child(_model)
	_model.setup(Color(look_top), Color(look_legs))
	_model.step.connect(_on_step)
	_apply_look_to_model()

	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.pixel_size = 0.01
	_label.font_size = 40
	_label.position.y = 2.4
	_label.no_depth_test = true
	_draw.add_child(_label)

	# Above the darkness indoors (indoor_view.gd), as friends are seen through walls.
	_label.render_priority = 110
	_label.outline_render_priority = 109

	_bubble = Label3D.new()
	_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble.pixel_size = 0.01
	_bubble.font_size = 36
	_bubble.outline_size = 12
	_bubble.width = 520.0
	_bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bubble.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM  # grows upwards, away from the name
	_bubble.position.y = 3.05
	_bubble.no_depth_test = true
	_bubble.visible = false
	_bubble.render_priority = 113  # over the darkness indoors and over names: what is said is read
	_bubble.outline_render_priority = 112
	_draw.add_child(_bubble)

	# Night light so the area around each survivor stays readable.
	_light = OmniLight3D.new()
	_light.omni_range = 9.0
	_light.light_energy = 1.4
	_light.position.y = 2.5
	_light.visible = false
	_draw.add_child(_light)


func _look_key() -> String:
	return "|".join([look_top, look_legs, look_gender, look_hair, look_hair_color, look_skin,
		look_top_style, look_legs_style, look_shoes, look_shoe_color, look_beard, look_beard_color, look_extra])


func _apply_look_to_model() -> void:
	_applied_look = _look_key()
	# Values come from other devices: sanitize drops anything that is not a known style or a colour.
	_model.dress(CharData.sanitize(look_data()))


## What the character looks like now, worn clothes included.
func look_data() -> Dictionary:
	return CharData.extra_into(look_extra, {"gender": look_gender, "hair_style": look_hair, "hair_color": look_hair_color,
		"skin": look_skin, "top": look_top, "legs": look_legs, "top_style": look_top_style, "legs_style": look_legs_style,
		"shoes": look_shoes, "shoe_color": look_shoe_color, "beard": look_beard,
		"beard_color": look_beard_color})


func _on_step() -> void:
	if not dead and not in_car:
		Sfx.play("step", global_position, -8.0)


func _update_camera() -> void:
	cam.rotation = Vector3(CAM_PITCH, cam_yaw, 0.0)
	cam.global_position = global_position + _view_shift + cam.basis * Vector3(0, 0, CAM_DISTANCE)


## Turns the view as a drag of `pixels` sideways does. It stays at whatever angle it is left.
func turn_view(pixels: float) -> void:
	cam_yaw = wrapf(cam_yaw - pixels * TURN_PER_PIXEL, -PI, PI)
	if pixels != 0.0:
		Settings.view_yaw = cam_yaw
		_yaw_save_t = YAW_SAVE_S


## Writes a turned view once it has rested, or at once with `delta` = INF.
func _save_view(delta: float) -> void:
	if _yaw_save_t <= 0.0:
		return
	_yaw_save_t -= delta
	if _yaw_save_t <= 0.0:
		Settings.save_settings()


func _exit_tree() -> void:
	_save_view(INF)


## Eases the shift and zoom towards where an aimed gun wants them, and back again.
func _ease_view(delta: float) -> void:
	var shift := Vector3.ZERO
	var zoom := 1.0
	if readying and Combat.is_ranged(weapon_stats()["class"]) and crosshair.length() > 0.001:
		var u := crosshair.normalized()
		var vp := get_viewport().get_visible_rect().size
		var edge := Combat.screen_reach(u.dot(cam.basis.x), u.dot(cam.basis.y), Vector2(_cam_size * vp.x / vp.y, _cam_size) * 0.5)
		var view := Combat.aim_view(crosshair.length(), edge)
		shift = u * view.x
		zoom = view.y
	var k := 1.0 - exp(-Combat.VIEW_SPEED * delta)
	_view_shift = _view_shift.lerp(shift, k)
	_view_zoom = lerpf(_view_zoom, zoom, k)
	cam.size = _cam_size * _view_zoom


func _process(_delta: float) -> void:
	_place_drawn()
	if cam:
		zoom_view(controls.take_zoom())
		turn_view(controls.take_turn())
		_save_view(_delta)
		_ease_view(_delta)
		_update_camera()
	if is_multiplayer_authority():
		pose_state = Anim.STATES.find(_state_now())
		_tick_opened(_delta)
		limping = health < max_health * LIMP_HEALTH or wounds.any(func(w): return w["type"] == "fracture")
	_animate(_delta)
	# A death is seen out before the body goes, and so is getting into a car.
	var show_body := (not dead or _dead_t < Anim.seconds("death")) and (not in_car or seated_open or _car_t > 0.0)
	_model.visible = show_body
	_model.scale.y = 0.78 if (in_car and seated_open and Anim.STATES[pose_state] != "ride") else 1.0
	_label.visible = not dead and not is_multiplayer_authority()  # their own name and health are on the HUD
	_tick_bubble(_delta)
	# Someone more than half a storey above the local player is not drawn, name and light included.
	var lp := get_tree().get_first_node_in_group("local_player")
	var unseen: bool = lp != null and (position.y - lp.position.y > GEOM.STOREY * 0.5
		or lp != self and not get_tree().current_scene.can_see(position))
	var through := shows_through()
	visible = through or not unseen
	var shape := 0
	if through:
		shape = 2 if unseen else int(hidden_from_camera)
	elif is_multiplayer_authority() and not dead and not in_car:
		shape = int(hidden_from_camera)
	# Leaves are thinned to dots over a player, so nothing solid is "in front": the whole line is drawn.
	if under_leaves and shape != 2 and not dead and not in_car and (through or is_multiplayer_authority()):
		shape = 3
	_model.set_friend_shape(shape)
	collision_layer = 0 if (dead or in_car) else 1
	_light.visible = (not dead) and not unseen and GameState.daylight() < 0.5
	# Of a hundred whatever the profession's most is; only its owner has max_health, every peer the profession.
	_label.text = "%s\n%d" % [display_name, roundi(health / _mod("max_health"))]
	_show_colour()
	if _look_key() != _applied_look:
		_apply_look_to_model()
	if is_multiplayer_authority():
		look_held = str(inv.equipped.get("id", ""))
		var mods: int = ItemDB.mods_of(int(inv.equipped.get("dur", 0)))
		if mods > 0:
			look_held += ":%d" % mods
	_model.hold("" if dead or in_car else look_held)
	_model.lamp(GameState.daylight() < 0.5 and not lamp_off)


## Another player is drawn a little behind, gliding (smooth.gd). One in a car sits in the car as it is drawn.
func _place_drawn() -> void:
	var at := _smooth.sample(self)
	if in_car and not is_multiplayer_authority():
		for car in get_tree().get_nodes_in_group("vehicles"):
			var seat: int = car.seats.find(name.to_int())
			if seat >= 0:
				at = Transform3D(Basis(Vector3.UP, car.drawn().basis.get_euler().y), car.seat_world_pos(seat))
				break
	_draw.global_transform = at


## True for another player who is seen through walls and floors: friends are, unless players can hurt each other.
func shows_through() -> bool:
	return not is_multiplayer_authority() and not dead and not in_car and not Net.rules["pvp"]


## The player's colour, which the line around them is drawn in (character_model.gd).
func _show_colour() -> void:
	var world := _world()
	var id := name.to_int()
	_model.set_team(world.color_of(id) if world.peer_colors.has(id) else null)


## What goes on at the moment, one of Anim.STATES. Owner only.
func _state_now() -> String:
	if dead:
		return ""
	if _fall_t > 0.0:
		return "fall" if _fall_t > Anim.seconds("getup") else "getup"
	var mount: Node3D = driving if driving else riding
	if mount != null and mount.type in ["motorcycle", "quad"]:
		return "ride"
	if asleep or _resting > 0.0:
		return "sleep"
	if not _use.is_empty():
		return _use["kind"]
	if not _window_task.is_empty() and _window_task["how"] != "bash":
		return "climb" if _window_task["how"] == "climb" else "pry"
	if _break_door != null and _break_how != "bash":
		return "pry"
	if reloading:
		return "reload"
	return "work" if _body != null or _task_car != null else ""


## Hands the model what it needs to move, on every peer.
func _animate(delta: float) -> void:
	_model.stance = stance
	_model.crouching = crouching
	_model.running = sprinting
	_model.limping = limping
	_model.set_dead(dead)
	_dead_t = _dead_t + delta if dead else 0.0
	var state: String = Anim.STATES[pose_state]
	if state == "sleep" and _model.held != "sleep":
		_model.bed = _bed_near()
	_model.held = state
	match state:
		"climb":
			_model.held_seconds = Windows.CLIMB_SECONDS
		"eat", "drink", "craft":
			_model.held_seconds = Anim.seconds(state)
		"cook":
			_model.held_seconds = COOK_SECONDS
		"fall", "getup":
			_model.held_seconds = Anim.seconds(state)
		"reload":
			var info: Dictionary = ItemDB.info(look_held.get_slice(":", 0))
			_model.held_seconds = maxf(0.5, float(info.get("reload", 2.0)))
		_:
			_model.held_seconds = 2.6
	# Getting into a closed car: seen from where one stood, slipping into the seat.
	if in_car and not _was_in_car and not seated_open:
		_car_t = Anim.seconds("car")
		_model.play("car")
	elif not in_car:
		_stood_at = position
		_car_t = 0.0
	_was_in_car = in_car
	_car_t = maxf(0.0, _car_t - delta)
	_model.shift = (_stood_at - position).limit_length(3.0) * (_car_t / Anim.seconds("car")) if _car_t > 0.0 else Vector3.ZERO


func _bed_near() -> Node3D:
	var best: Node3D = null
	var best_d := BED_REACH
	for n in get_tree().get_nodes_in_group("interactables"):
		if n.get("kind") == "bed" and n.global_position.distance_to(global_position) < best_d:
			best = n
			best_d = n.global_position.distance_to(global_position)
	return best


## Owner only. Opens the thing `id` for every peer, for `secs`, or while its screen is open. Zombies close by may hear.
func open_thing(id: String, secs: float = 0.0) -> void:
	if not is_multiplayer_authority() or dead:
		return
	if id != opened:
		opened = id
		_open_from = position
		_world().noise.rpc_id(1, position, OPEN_NOISE * (0.5 if crouching else 1.0))
	_open_left = secs


## Shuts what is open once its screen is closed or they have gone from it.
func _tick_opened(delta: float) -> void:
	if opened == "":
		return
	if dead or _fall_t > 0.0 or position.distance_to(_open_from) > OPEN_WALK:
		opened = ""
	elif _open_left > 0.0:
		_open_left -= delta
		if _open_left <= 0.0:
			opened = ""
	elif not (hud.panel_open() or _use.get("kind", "") == "cook"):  # the stove burns on while they cook
		opened = ""


## Shows a thing done once on every peer (Anim.EMOTES).
func show_emote(what: String) -> void:
	if not is_multiplayer_authority():
		return
	@warning_ignore("integer_division")
	emote = (emote / 16 + 1) * 16 + Anim.EMOTES.find(what)


func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority() or dead or not created or _world().loading:
		return

	if _footing_due:
		_check_footing()
	_tick_body(delta)
	if not driving and not riding:
		_tick_corpses(delta)
	_tick_wounds_and_survival(delta)
	if health <= 0.0:
		_die()
		return

	var input := _keyboard_vector()
	if controls and controls.move_vector != Vector2.ZERO:
		input = controls.move_vector
	_poll_menu_keys()
	_poll_gear_keys()
	var typing := _typing()
	var e_down := _key("use") and not typing
	var interact: bool = (e_down and not _e_was) or (controls and controls.take_interact())
	_e_was = e_down
	var r_down: bool = _key("reload") and not typing and not hud.is_panel_open()
	var reload_tap: bool = controls != null and controls.take_reload()
	var reload_asked: bool = (r_down and not _r_was) or reload_tap
	_r_was = r_down
	if controls:
		var cls: String = weapon_stats()["class"]
		controls.gun_mode = Combat.is_ranged(cls) and cls != "throw"
	
	if _tick_fall(delta):
		return
	_tick_use(delta, input)
	_tick_break(delta, input)
	_tick_dispose(delta, input)
	if asleep:
		if input.length() > 0.3:
			stop_sleeping("You get up")
		else:
			_sleep_t -= delta
			hud.set_action("Sleeping", _done_percent(fatigue, 100.0))
			fatigue = minf(100.0, fatigue + REST_RATE * delta)
			if _sleep_t <= 0.0 and fatigue >= 100.0:
				stop_sleeping("You slept well")
		velocity = Vector3.ZERO
		_stand_down()
		return
	if not _window_task.is_empty():
		_tick_window_task(delta, input)
		velocity = Vector3.ZERO
		_stand_down()
		return
	if driving:
		sprinting = false
		crouching = false
		_stand_down()
		_drive(input, delta, interact)
		return
	_tick_task(delta, input)
	if riding:
		sprinting = false
		crouching = false
		_stand_down()
		_ride(delta, interact)
		return

	if _resting > 0.0:
		_resting -= delta
		fatigue = minf(100.0, fatigue + REST_RATE * delta)
		if fatigue >= 100.0 or input.length() > 0.3:
			_resting = 0.0
		velocity = Vector3.ZERO
		_stand_down()
		return

	# Camera-relative: screen-up moves along the camera's ground-projected forward.
	var dir := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, cam_yaw)
	_moving = dir.length() > 0.1
	var click := _read_aim()  # before the stance: it sets the walking speed
	_tick_stance(delta)
	velocity = dir * _move_speed()
	move_and_slide()
	position.y = _world().height_at(position)
	_tick_lock(delta)
	_tick_settle(delta)
	_tick_reload(delta, reload_asked)  # after the stance: sprinting cancels it
	var held_class: String = weapon_stats()["class"]
	stance = 0 if not readying else (2 if Combat.is_ranged(held_class) and held_class != "throw" else 1)
	if aiming:
		rotation.y = lerp_angle(rotation.y, atan2(aim_dir.x, aim_dir.z), 0.5)
	elif _moving:
		rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), 0.25)
	if _moving:
		skills.add_xp("fitness", (1.0 if sprinting else 0.5) * delta)

	_stealth_tick(delta)
	if _car_hits():
		fall()
	_update_near()
	var held: bool = e_down or controls != null and controls.use_held
	_tick_door_use(delta, interact, held)
	if interact and _near == null and _can_gather():
		_gather_stones()
	if interact and _near == null and not _window.is_empty():
		window_force(_window)

	_tick_outlines(delta)
	_attack_cd -= delta
	_shove_cd -= delta
	for id in _guards.keys():
		_guards[id] -= delta
		if _guards[id] <= 0.0:
			_guards.erase(id)
	_tick_stone_swap()
	_recoil = maxf(0.0, _recoil - RECOIL_DECAY * delta)
	on_target = readying and _next_action(aim_dir) != ""
	var space: bool = _key("shove") and not _typing() and not hud.is_panel_open()
	if space and not _space_was and _shove_cd <= 0.0 and _attack_cd <= 0.0 and not exhausted:
		_shove()
	_space_was = space
	if click:
		stop_use("You stopped")
	if _attack_cd <= 0.0:
		if click:
			_attack()
		elif on_target and controls and controls.aiming:
			_auto_attack()

	_report_t -= delta
	if _report_t <= 0.0:
		_report_t = REPORT_SECONDS
		report_state()


## Stealth trains while you are near zombies (6 to 14 m) without any of them on top of you.
func _stealth_tick(delta: float) -> void:
	_stealth_t -= delta
	if _stealth_t > 0.0:
		return
	_stealth_t = 0.5
	var near := false
	for z in get_tree().get_nodes_in_group("zombies"):
		var d: float = z.position.distance_to(position)
		if d < 4.0:
			return
		if d < 14.0 and d >= 6.0:
			near = true
	if near and _attack_cd <= 0.0:
		skills.add_xp("stealth", 0.7)


## Sprint, crouch and stamina for this frame. Needs _moving set.
func _tick_stance(delta: float) -> void:
	var c_down: bool = _key("sneak") and not _typing() and not hud.is_panel_open()
	if (c_down and not _c_was) or (controls and controls.take_crouch()):
		crouching = not crouching
		toast("Sneaking" if crouching else "Standing")
	_c_was = c_down
	var want_sprint: bool = (_key("run") and not _typing()) or (controls != null and controls.sprint_held)
	if exhausted and stamina >= STAMINA_RECOVER:
		exhausted = false
	sprinting = want_sprint and _moving and not readying and not crouching and not exhausted and stamina > 0.0
	if sprinting:
		_spend_stamina(SPRINT_DRAIN * delta)
		if exhausted:
			sprinting = false
			fall()  # ran until the legs gave
	else:
		_stamina_wait -= delta
		if _stamina_wait <= 0.0:
			var regen := STAMINA_REGEN + skills.lvl("fitness")
			if fatigue <= 0.0:
				regen *= 0.5
			stamina = minf(max_stamina, stamina + regen * delta)
	_tick_steps(delta)
	if controls:
		controls.crouch_on = crouching


## Footsteps zombies hear: loud sprinting, soft walking, none crouched or standing still.
func _tick_steps(delta: float) -> void:
	var radius := 0.0
	if sprinting:
		radius = SPRINT_NOISE_RADIUS
	elif _moving and not crouching:
		radius = WALK_NOISE_RADIUS
	_sprint_noise_t -= delta
	if radius > 0.0 and (_sprint_noise_t <= 0.0 or radius > _step_radius):  # breaking into a run is heard at once
		_sprint_noise_t = SPRINT_NOISE_EVERY
		_step_radius = radius
		_world().noise.rpc_id(1, position, radius * (1.0 - 0.06 * skills.lvl("stealth")) * _mod("notice"))
	elif _sprint_noise_t <= 0.0:
		_step_radius = 0.0


## From the host: how much a zombie has noticed this player, 0..1.
@rpc("any_peer", "call_local", "unreliable_ordered")
func set_notice(value: float) -> void:
	if multiplayer.get_remote_sender_id() in [0, 1]:
		notice = clampf(value, 0.0, 1.0)


## Sprinting and fighting tire: less with fitness, more under a heavy load.
func _spend_stamina(amount: float) -> void:
	stamina = maxf(0.0, stamina - amount * (1.0 - 0.06 * skills.lvl("fitness")) * (1.4 if heavy else 1.0) * _mod("stamina_drain"))
	_stamina_wait = STAMINA_DELAY
	if stamina <= 0.0 and not exhausted:
		exhausted = true
		toast("Out of breath")


## A speech bubble above the head for a few seconds.
func show_bubble(text: String) -> void:
	_bubble.text = text
	_bubble_t = BUBBLE_SECONDS
	_bubble.visible = not dead


func _tick_bubble(delta: float) -> void:
	_bubble_t -= delta
	var lp := get_tree().get_first_node_in_group("local_player")
	_bubble.visible = _bubble_t > 0.0 and not dead and (lp == null or GEOM.same_level(position.y, lp.position.y))


## True while a text field has the keyboard (a name, an address): game keys stay quiet.
func _typing() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f is LineEdit or f is TextEdit


## The movement keys (WASD and the arrows unless changed) as a movement vector (x right, y down). Zero while a menu is open or a text field has focus.
func _keyboard_vector() -> Vector2:
	if hud != null and hud.is_panel_open() or _typing():
		return Vector2.ZERO
	var v := Vector2.ZERO
	if _key("right"):
		v.x += 1.0
	if _key("left"):
		v.x -= 1.0
	if _key("down"):
		v.y += 1.0
	if _key("up"):
		v.y -= 1.0
	return v.limit_length(1.0)


## A PC's number keys: 1 picks fists, 2 to 6 carried weapons; its flashlight key turns the light of a gun in hand off and on.
func _poll_gear_keys() -> void:
	if not OS.has_feature("pc"):
		return
	for n in range(1, 7):
		var down := _key("weapon%d" % n) and not _typing()
		if down and not _weapon_keys_was.has(n):
			controls.pick_weapon(n - 1)  # 0 is fists. The HUD takes it, as a pick on the wheel
		if down:
			_weapon_keys_was[n] = true
		else:
			_weapon_keys_was.erase(n)
	var f := _key("flashlight") and not _typing()
	if f and not _f_was and not dead and not hud.is_panel_open() \
			and ItemDB.mods_of(int(inv.equipped.get("dur", 0))) & Combat.ATTACHMENT_BITS["flashlight"]:
		lamp_off = not lamp_off
	_f_was = f


## The chat, bag and map keys (Enter, Tab or I, M unless changed). Escape is the HUD's: it must work while the game is paused.
func _poll_menu_keys() -> void:
	var enter := _key("chat")
	if enter and not _enter_was and not dead and not _typing() and not hud.is_panel_open():
		hud.toggle_chat(true)
	_enter_was = enter
	var tab := _key("bag") and not _typing()
	if tab and not _tab_was and hud.bag_key_allowed():
		hud.toggle_panel()
	_tab_was = tab
	var m: bool = _key("map") and not _typing() and not dead and not hud.is_pause_open()
	if m and not _m_was:
		hud.minimap.toggle()
	_m_was = m


## Shows `factor` times as much of the world, within the limits.
func zoom_view(factor: float) -> void:
	_cam_size = clampf(_cam_size * factor, CAM_SIZE_MIN, CAM_SIZE_MAX)
	if factor != 1.0:  # kept for the next game
		Settings.view_size = _cam_size
		_yaw_save_t = YAW_SAVE_S


## True while a key or button of `action` is down. A mouse button does nothing over a HUD button, nor the left, right
## or wheel over a menu: those are the click's own.
func _key(action: String) -> bool:
	var mouse := true
	if (Settings.binds[action] as Array).any(func(code): return code < 0):
		var at := get_viewport().get_mouse_position()
		if controls and (controls.on_weapon(at) or controls.blocked.any(func(r: Rect2): return r.has_point(at))):
			mouse = false
		elif hud != null and hud.is_panel_open() and (Settings.binds[action] as Array).any(func(code): return code < 0 and -code <= MOUSE_BUTTON_WHEEL_RIGHT):
			mouse = false
	return Settings.down(action, mouse)


## The zoom keys (the wheel unless changed), unless a list or panel under the mouse took the event.
func _unhandled_input(e: InputEvent) -> void:
	if not is_multiplayer_authority() or not controls.enabled:
		return
	if Settings.pressed_by(e, "zoom_in"):
		zoom_view(1.0 / WHEEL_STEP)
	elif Settings.pressed_by(e, "zoom_out"):
		zoom_view(WHEEL_STEP)


## Follows the real mouse only. Godot also turns the first finger on the screen into a mouse (the menus need
## that), and such events must never aim or fire.
func _input(e: InputEvent) -> void:
	if not is_multiplayer_authority() or not e is InputEventMouse or e.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if e is InputEventMouseMotion:
		_mouse_pos = e.position
		mouse_aim = true
		if controls.enabled and Settings.down("turn"):
			turn_view(e.relative.x)
	elif e is InputEventMouseButton:
		_mouse_pos = e.position
		if e.pressed and Settings.pressed_by(e, "aim"):
			mouse_aim = true


## Reads the ATTACK stick and the mouse. Sets aiming, aim_dir, readying and crosshair; true while the left
## button is held.
func _read_aim() -> bool:
	aiming = false
	readying = false
	var reach: float = weapon_stats()["range"]
	if controls and controls.aiming and not hud.is_panel_open():
		var v: Vector2 = controls.aim_vector
		aim_dir = Vector3(v.x, 0.0, v.y).rotated(Vector3.UP, cam_yaw).normalized()
		crosshair = aim_dir * maxf(Combat.CROSSHAIR_MIN, v.length() * reach)
		aiming = true
		readying = true
	return _read_mouse(reach)


## Aim with the mouse cursor: the right button takes the stance, the left attacks. Mouse mode starts when the
## cursor moves and ends when a touch control is used.
func _read_mouse(reach: float) -> bool:
	var mp := _mouse_pos
	if controls and (controls.move_vector != Vector2.ZERO or controls.aiming):
		mouse_aim = false
	if cam == null or hud.is_panel_open():
		return false
	var click: bool = _key("attack") and not _typing()  # a click on a HUD button is not a shot
	var right: bool = _key("aim") and not _typing()
	if not (mouse_aim or click or right):
		return false
	var from := cam.project_ray_origin(mp)
	var ray := cam.project_ray_normal(mp)
	if absf(ray.y) <= 0.001:
		return false
	var hitp := from + ray * ((position.y + 1.0 - from.y) / ray.y)
	var flat := Vector3(hitp.x - position.x, 0.0, hitp.z - position.z)
	if flat.length() <= 0.2:
		return false
	aim_dir = flat.normalized()
	aiming = true
	if right:
		readying = true
		crosshair = flat.limit_length(reach)
	return click


## A gun aimed by touch locks on by itself: onto the target by the crosshair, else the one nearest the way of the
## drag. It holds, wherever the target walks, until the drag is turned away from where it was; onto
## another target if one lies that way, else the aim is free.
func _tick_lock(delta: float) -> void:
	var st := weapon_stats()
	if not (readying and controls and controls.aiming and Combat.is_ranged(st["class"])):
		locked = null
		return
	var reach: float = st["range"]
	var drag := aim_dir  # as the thumb has it: a lock turns aim_dir below
	var held: Node3D = null
	if is_instance_valid(locked) and _lockable(locked, reach):
		held = locked
	var found := held
	var turned := held != null and drag.angle_to(_lock_dir) > Combat.LOCK_BREAK
	if found == null or turned or Vector2(crosshair.x - _lock_at.x, crosshair.z - _lock_at.z).length() > Combat.LOCK_HOLD:
		var open := _targets().filter(func(t): return t.get("lurking") != true and _lockable(t, reach))
		var offsets := open.map(func(t): return _flat_to(t.position))
		var i := Combat.pick_target(crosshair, offsets, reach)
		if i < 0:
			i = Combat.pick_bearing(drag, offsets, reach, Combat.LOCK_CONE)
		if i >= 0:
			found = open[i]
		elif turned:  # dragged away from it into the open
			found = null
		_lock_at = crosshair
		_lock_dir = drag
	_lock_t = _lock_t + delta if found != null and found == held else 0.0
	if found != held:
		_dry_told = false
	locked = found
	if locked != null:
		var to := _flat_to(locked.position)
		if to.length() > 0.01:
			aim_dir = to.normalized()


func _lockable(t: Node3D, reach: float) -> bool:
	if not t.visible or _is_down(t) or not GEOM.same_level(t.position.y, position.y):
		return false
	var to := _flat_to(t.position)
	var d := to.length()
	return d <= reach and (d < 0.01 or _wall_dist(to / d) > d - Combat.ZOMBIE_RADIUS)


## Out of the stance: a menu, a vehicle, resting or death.
func _stand_down() -> void:
	readying = false
	stance = 0
	aiming = false
	on_target = false
	for z in get_tree().get_nodes_in_group("zombies"):
		z._model.set_outline(false)
	locked = null
	_lock_t = 0.0
	_settle_t = 0.0
	_settle_on = 0
	_cancel_reload()


## How far a gun aimed in the stance needs to see, 0 otherwise. Zombies use it to stay drawn.
func aim_sight() -> float:
	if not readying:  # asked by every zombie every frame
		return 0.0
	var st := weapon_stats()
	return float(st["range"]) + 1.0 if Combat.is_ranged(st["class"]) else 0.0


## The stance attacks by itself. A shot waits for the lock; shoves and stomps do not. A stone is not thrown by itself
## in a close fight.
func _auto_attack() -> void:
	if _next_action(aim_dir) == "weapon" and Combat.is_ranged(weapon_stats()["class"]) \
			and (not (locked != null and _lock_t >= Combat.LOCK_SECONDS) or _holds_stone_back()):
		var down := _stomp_target()
		if down != null:
			_stomp(down)
		return
	_attack()


# ---------------------------------------------------------------- settling

## The aim tightens while a gun stays on one target (the lock by touch, what is on the line by mouse) and loosens
## twice as fast with none. Another target or another weapon starts again.
func _tick_settle(delta: float) -> void:
	var st := weapon_stats()
	if not is_same(inv.equipped, _settle_gun):
		_settle_gun = inv.equipped
		_settle_t = 0.0
		_settle_on = 0
	var target: Node3D = null
	if aiming and Combat.is_ranged(st["class"]):
		target = locked if controls and controls.aiming else _weapon_target(aim_dir)
	if target == null:
		_settle_t = maxf(0.0, _settle_t - 2.0 * delta)
		return
	var id := target.get_instance_id()
	_settle_t = minf(float(st["settle"]), _settle_t + delta) if id == _settle_on else 0.0
	_settle_on = id


## How far the aim has settled, 0 to 1. Melee needs none.
func settled() -> float:
	var st := weapon_stats()
	if not Combat.is_ranged(st["class"]):
		return 1.0
	return clampf(_settle_t / float(st["settle"]), 0.0, 1.0)


# ---------------------------------------------------------------- reloading

## Moves rounds from the bag into the gun in hand, over its reload time.
func start_reload(by_hand: bool) -> void:
	var st := weapon_stats()
	if reloading or sprinting or not Combat.is_ranged(st["class"]) or Combat.bag_fed(st):
		return
	if ItemDB.loaded(int(inv.equipped["dur"])) >= int(st["mag"]):
		if by_hand:
			toast("Magazine is full")
		return
	if inv.count_of(st["ammo"]) <= 0:
		if by_hand:
			toast("Out of ammo")
		return
	reloading = true
	_reload_gun = inv.equipped
	_reload_t = 0.0
	_world().play_fx.rpc("reload", position)
	_world().noise.rpc_id(1, position, 4.0)


func _cancel_reload() -> void:
	if reloading and hud:
		hud.set_vehicle_text("")
	reloading = false
	reload_part = 0.0
	_reload_gun = {}
	if controls:
		controls.reload_part = 0.0


## Runs the reload, and starts one by itself when the gun in hand is empty.
func _tick_reload(delta: float, asked: bool) -> void:
	if reloading and (sprinting or not is_same(inv.equipped, _reload_gun)):
		_cancel_reload()
	var st := weapon_stats()
	if not Combat.is_ranged(st["class"]) or Combat.bag_fed(st):
		return
	if asked:
		start_reload(true)
	elif ItemDB.loaded(int(inv.equipped["dur"])) <= 0:
		start_reload(false)
	if not reloading:
		return
	_reload_t += delta
	var total: float = float(st["reload"]) * (1.0 - 0.06 * skills.lvl("combat"))
	reload_part = clampf(_reload_t / total, 0.0, 1.0)
	if controls:
		controls.reload_part = reload_part
	if _reload_t < total:
		hud.set_action("Reloading", _done_percent(_reload_t, total))
		return
	var gun := _reload_gun
	_cancel_reload()
	var have: int = ItemDB.loaded(int(gun["dur"]))
	var n: int = mini(int(st["mag"]) - have, inv.count_of(st["ammo"]))
	gun["dur"] = ItemDB.with_loaded(int(gun["dur"]), have + n)
	inv.remove(st["ammo"], n)
	_world().play_fx.rpc("reload", position)


## A gun in hand that cannot fire now.
func _gun_dry() -> bool:
	var st := weapon_stats()
	if Combat.bag_fed(st):
		return inv.count_of(st["ammo"]) <= 0
	return Combat.is_ranged(st["class"]) and (reloading or ItemDB.loaded(int(inv.equipped["dur"])) <= 0)


const JAM_SECONDS := 2.0
const STONES_AT_ONCE := 5
const STONES_ENOUGH := 10  # with fewer than this in the bag, USE picks more up


## A tirador's owner, or one with a stone in hand, outdoors with few stones left, and nothing else in reach.
func _can_gather() -> bool:
	return (inv.count_of("tirador") > 0 or inv.equipped.get("id", "") == "stone") and inv.count_of("stone") < STONES_ENOUGH \
		and not in_car \
		and _window.is_empty() and _world().can_bury(position)


func _gather_stones() -> void:
	if inv.add("stone", STONES_AT_ONCE) > 0:
		Sfx.play("craft", position)
		show_emote("search")
		toast("Picked up stones")


func weapon_stats() -> Dictionary:
	return Combat.attached(Combat.stats(ItemDB.info(str(inv.equipped.get("id", "")))),
		ItemDB.mods_of(int(inv.equipped.get("dur", 0))))


## True with a stone in hand and a standing zombie near enough that this is a close fight, not a throw.
func _holds_stone_back() -> bool:
	if not ItemDB.info(str(inv.equipped.get("id", ""))).get("throwable", false):
		return false
	for t in _targets():
		if t.is_in_group("zombies") and t.visible and not _is_down(t) and _flat_to(t.position).length() <= Combat.STONE_HOLD \
				and _line_clear(t.position):
			return true
	return false


## Fits an attachment from the bag to the gun in hand.
func attach_stack(s: Dictionary, info: Dictionary) -> void:
	var gun: Dictionary = inv.equipped
	var on: Dictionary = ItemDB.info(str(gun.get("id", "")))
	if on.get("type", "") != "firearm" or not (info["fits"] as Array).has(on["class"]):
		toast("Hold a gun it fits first: %s" % ", ".join(info["fits"]))
		return
	var bit: int = Combat.ATTACHMENT_BITS[s["id"]]
	var mods: int = ItemDB.mods_of(int(gun["dur"]))
	if mods & bit:
		toast("The %s already has one" % on["name"])
		return
	gun["dur"] = ItemDB.with_mods(int(gun["dur"]), mods | bit)
	toast("Fitted the %s to the %s" % [str(info["name"]).to_lower(), on["name"]])
	Sfx.play("craft")
	show_emote("craft")
	inv.remove_ref(s, 1)


## Half-angle of the cone a shot would land in right now (also what the crosshair draws).
func current_spread() -> float:
	return Combat.spread_now(weapon_stats(), _moving, _recoil, crouching, settled())


func _move_speed() -> float:
	var s: float = SPEED * (1.0 + 0.06 * skills.lvl("fitness")) * _mod("run_speed")
	if readying:
		s *= Combat.STANCE_SPEED  # slower than a crouch too
	elif sprinting:
		s *= SPRINT_MULT
	elif crouching:
		s *= CROUCH_MULT
	if exhausted:
		s *= Combat.TIRED_SPEED
	if fatigue <= 0.0:
		s *= 0.6
	if heavy:
		s *= HEAVY_SPEED
	for w in wounds:
		if w["type"] == "fracture":
			s *= 0.8 if w["treated"] else 0.6
			break
	return s


## An admin moved this player: leave any vehicle and appear at pos.
func teleport(pos: Vector3) -> void:
	if driving or riding:
		exit_vehicle()
	_resting = 0.0
	velocity = Vector3.ZERO
	position = Vector3(pos.x, 0.0, pos.z)


# ---------------------------------------------------------------- vehicles

func enter_vehicle(car: Node3D, seat: int = 0) -> void:
	if _task_car != null:  # moving stops it: it starts from zero next time
		_task_car = null
		if hud:
			hud.set_vehicle_text("")
	stop_use()
	seat_idx = seat
	in_car = true
	seated_open = bool(car.stats.get("open", false))
	_resting = 0.0
	if seat == 0:
		driving = car
		if not Settings.desktop:  # a PC shows no key hints
			toast(Settings.words("Up is gas, down brakes, then reverses. Left and right steer.", "%s is gas, %s brakes, then reverses. %s and %s steer." % [Settings.key_name("up"), Settings.key_name("down"), Settings.key_name("left"), Settings.key_name("right")]))
	else:
		riding = car
		toast("You are riding." if Settings.desktop else Settings.words("You are riding. USE to get out.", "You are riding. Press %s to get out." % Settings.key_name("use")))


func _drive(input: Vector2, delta: float, interact: bool) -> void:
	var impact: float = driving.drive(input, delta)
	if driving == null:  # the car flipped and threw its driver out before drive() returned
		if impact > 0.0:
			take_crash(impact)
		return
	var h_down := _key("horn") and not _typing()
	if (h_down and not _h_was) or (controls and controls.take_horn()):
		_world().request_horn.rpc_id(1, driving.id)
	_h_was = h_down
	var l_down := _key("lights") and not _typing()
	if (l_down and not _l_was) or (controls and controls.take_lights()):
		driving.toggle_lights()
	_l_was = l_down
	if controls:
		controls.vehicle_mode = true
		controls.lights_on = driving.lights
	position = driving.seat_world_pos(0)
	rotation.y = driving.rotation.y
	if impact > 0.0:
		take_crash(impact)
		if driving == null:  # thrown off
			return
	near_prompt = "Exit car"
	near_verb = "EXIT"
	var cond: String = driving.condition()
	hud.set_vehicle_text("Fuel %d   Speed %d%s" % [int(driving.fuel), int(absf(driving.speed) * 3.6), ("   " + cond.to_upper()) if cond != "" else ""])
	if interact:
		exit_vehicle()


## A passenger moves with the vehicle: the driver peer moves it, this peer only follows its seat.
func _ride(_delta: float, interact: bool) -> void:
	position = riding.seat_world_pos(seat_idx)
	rotation.y = riding.rotation.y
	near_prompt = "Get out"
	near_verb = "EXIT"
	hud.set_vehicle_text("Riding   Fuel %d   Speed %d" % [int(riding.fuel), int(riding._est_speed * 3.6)])
	if interact:
		exit_vehicle()


func exit_vehicle() -> void:
	var car: Node3D = driving if driving else riding
	if car == null:
		return
	var seat := seat_idx
	var was_driver := driving != null
	var sx: float = signf((car.stats["seat_pos"][seat] as Vector3).x)
	if sx == 0.0:
		sx = -1.0
	position = _exit_spot(car, sx)
	driving = null
	riding = null
	seat_idx = -1
	in_car = false
	seated_open = false
	if controls:
		controls.vehicle_mode = false
	hud.set_vehicle_text("")
	_world().request_exit.rpc_id(1, car.id, seat, car.position, car.rotation.y, car.fuel if was_driver else -1.0, car.hp)


## Where someone steps out of `car`: beside their seat, else the first other place around it that no wall, water or post
## stands in or before. On a footbridge that is behind or ahead.
func _exit_spot(car: Node3D, sx: float) -> Vector3:
	var size: Vector3 = car.stats["size"]
	var right: Vector3 = car.global_transform.basis.x * sx
	var ahead: Vector3 = car.global_transform.basis.z
	var spots: Array = [right * (size.x * 0.5 + 1.2), -right * (size.x * 0.5 + 1.2), right * (size.x * 0.5 + 0.5),
		-right * (size.x * 0.5 + 0.5), -ahead * (size.z * 0.5 + 0.8), ahead * (size.z * 0.5 + 0.8)]
	var space := get_world_3d().direct_space_state
	var body := SphereShape3D.new()
	body.radius = 0.35
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.exclude = [get_rid(), car.get_rid()]
	for spot: Vector3 in spots:
		var at := car.position + Vector3(spot.x, 0.0, spot.z)
		query.transform.origin = at + Vector3(0, 0.8, 0)
		var way := PhysicsRayQueryParameters3D.create(car.position + Vector3(0, 0.8, 0), query.transform.origin)
		way.exclude = query.exclude
		if space.intersect_ray(way).is_empty() and space.intersect_shape(query, 1).is_empty():
			return at
	return car.position  # boxed in: stay where the vehicle is, never past a wall


## The vehicle rolled over: thrown out onto the road, hurt. The host frees the seat on its own.
func eject_from_vehicle() -> void:
	var car: Node3D = driving if driving else riding
	if car == null:
		return
	# out on their own side, as on getting out: never through a wall the vehicle rolled against
	position = _exit_spot(car, -1.0 if (car.stats["seat_pos"][seat_idx] as Vector3).x <= 0.0 else 1.0)
	driving = null
	riding = null
	seat_idx = -1
	in_car = false
	seated_open = false
	if controls:
		controls.vehicle_mode = false
	hud.set_vehicle_text("")
	toast("The vehicle rolled over!")
	if invulnerable:
		return
	fall()
	health -= 22.0
	Sfx.play("hit", position)
	if randf() < 0.3:
		_add_wound("legs", "fracture")


## Starts a timed job on a vehicle: "repair" (uses a repair kit) or "right" (see vehicle.can_right).
func start_task(car: Node3D, kind: String) -> void:
	if _task_car != null:
		return
	var lvl: int = skills.lvl("crafting")
	if kind == "repair":
		_task_total = VehicleSim.repair_seconds(lvl)
	elif kind == "hotwire":
		_task_total = VehicleSim.hotwire_seconds(lvl)
		_world().request_hotwire_noise.rpc_id(1, car.id)
	else:
		_task_total = VehicleSim.right_seconds(lvl)
	_task_car = car
	_task_kind = kind
	_task_t = 0.0


func _tick_task(delta: float, input: Vector2) -> void:
	if _task_car == null:
		return
	var far: bool = not is_instance_valid(_task_car) or position.distance_to(_task_car.position) > 7.0
	if far or input.length() > 0.3 or driving or riding:
		_task_car = null
		hud.set_vehicle_text("")
		toast("You stopped")
		return
	_task_t += delta
	hud.set_action({"repair": "Repairing", "hotwire": "Hotwiring"}.get(_task_kind, "Righting"), _done_percent(_task_t, _task_total))
	if _task_t < _task_total:
		return
	var car := _task_car
	_task_car = null
	hud.set_vehicle_text("")
	var lvl: int = skills.lvl("crafting")
	if _task_kind == "repair":
		if inv.remove("repair_kit", 1):
			_world().request_repair.rpc_id(1, car.id, VehicleSim.repair_amount(lvl))
			skills.add_xp("crafting", 8.0)
			toast("Repaired")
	elif _task_kind == "hotwire":
		_world().request_hotwire.rpc_id(1, car.id)
		skills.add_xp("crafting", 12.0)
		toast("The engine catches. Anyone can drive it now.")
	else:
		_world().request_right.rpc_id(1, car.id)
		skills.add_xp("crafting", 6.0)
		toast("The vehicle is back on its wheels")


## Test hook: headless tests set this so random zombies or crashes cannot end a run.
var invulnerable := false


func take_crash(impact: float) -> void:
	if invulnerable or _world().loading:
		return
	stop_use("You stopped")
	health -= impact * 2.5
	Sfx.play("hit", position)
	toast("Crash!")
	if impact > 9.0 and randf() < 0.5:
		_add_wound("legs", "fracture")
	var mount: Node3D = driving if driving else riding
	if mount != null and impact > THROWN_IMPACT and mount.type in ["motorcycle", "quad"]:
		exit_vehicle()
		fall()


# ---------------------------------------------------------------- body: heat

## True out in the open (not under a roof, not in a vehicle): where the heat and the rain reach you.
func _outdoors() -> bool:
	return not _world().is_indoors(position) and not in_car


func _tick_body(_delta: float) -> void:
	heat = GameState.heat_mult() if _outdoors() else 1.0
	var now_heavy: bool = inv.weight() > inv.max_weight * HEAVY_FRACTION
	if now_heavy != heavy:
		heavy = now_heavy
		toast("You are carrying a lot: you move slower and tire faster" if heavy else "Your load is lighter")


## Everything that is wrong with the character right now, for the HUD: id, name, icon letter, colour, cause and cure.
func status_effects() -> Array:
	var out: Array = []
	if bleeding:
		out.append({"id": "bleeding", "name": "Bleeding", "icon": "B", "color": UI.HEALTH,
			"cause": "An open wound.", "cure": "Bandage the wound."})
	for wd in wounds:
		if wd["type"] == "fracture":
			out.append({"id": "fracture", "name": "Broken bone" if not wd["treated"] else "Splinted", "icon": "F", "color": UI.ORANGE,
				"cause": "A hard fall or crash.", "cure": "Splint it and let it heal." if not wd["treated"] else "Wait for it to heal."})
			break
	if infected:
		var stage := "early"
		var cure := "One dose of antibiotics cures it. Left alone it turns serious."
		if infection_doses > 0:
			stage = "half cured"
			cure = "Take one more dose of antibiotics."
		elif infection_serious():
			stage = "serious"
			cure = "Take two doses of antibiotics."
		out.append({"id": "infected", "name": "Infected (%s)" % stage, "icon": "I", "color": UI.GOOD,
			"cause": "A zombie %s on your %s." % [infected_from, infected_part], "cure": cure})
	if sick > 0.0:
		out.append({"id": "sick", "name": "Sick", "icon": "S", "color": UI.GOOD,
			"cause": "Rotten or raw food, tap or dirty water, or staying by dead bodies.", "cure": "Rehydration salts, stomach pills, antibiotics or penicillin, or wait %d s." % int(ceil(sick))})
	if heavy:
		out.append({"id": "heavy", "name": "Heavy load", "icon": "H", "color": UI.LINE,
			"cause": "The bag is more than three quarters full.", "cure": "Drop or store some items."})
	if hunger < 30.0:
		out.append({"id": "hungry", "name": "Hungry", "icon": "F", "color": UI.FOOD,
			"cause": "You have not eaten.", "cure": "Eat. Cooked food feeds more."})
	if thirst < 30.0:
		out.append({"id": "thirsty", "name": "Thirsty", "icon": "W", "color": UI.WATER,
			"cause": "You have not drunk. Heat makes it worse.", "cure": "Drink clean water."})
	if fatigue < 30.0:
		out.append({"id": "tired", "name": "Tired", "icon": "Z", "color": UI.REST,
			"cause": "You have been awake a long time.", "cure": "Rest on a bed."})
	return out


func _update_look() -> void:
	look_gender = look_base["gender"]
	look_hair = look_base["hair_style"]
	look_hair_color = look_base["hair_color"]
	look_skin = look_base["skin"]
	look_beard = look_base["beard"]
	look_beard_color = look_base["beard_color"]
	# Worn clothing covers what was chosen in the creator.
	var tops: Array = ItemDB.TOP_LAYERS.filter(func(s): return inv.worn.has(s)).map(_worn_info)
	var torso: Dictionary = {} if tops.is_empty() else tops[-1]  # the outermost shows
	var under: Dictionary = tops[-2] if tops.size() > 1 else {}
	var legs := _worn_info("legs")
	var feet := _worn_info("feet")
	look_top = str(torso.get("color", look_base["top"]))
	look_top_style = str(torso.get("style", look_base["top_style"]))
	look_legs = str(legs.get("color", look_base["legs"]))
	look_legs_style = str(legs.get("style", look_base["legs_style"]))
	look_shoe_color = str(feet.get("color", look_base["shoe_color"]))
	look_shoes = str(feet.get("style", look_base["shoes"]))
	var extra: Dictionary = look_base.duplicate()
	extra["hat"] = str(_worn_info("head").get("style", look_base["hat"]))
	if inv.worn.has("head"):
		extra["hat_color"] = ""  # a worn hat has its own colour, not the one chosen for the creator's
	extra["belt"] = str(_worn_info("belt").get("style", "none"))
	extra["back"] = str(_worn_info("back").get("style", "none"))
	extra["under"] = str(under.get("color", ""))
	extra["under_style"] = str(under.get("style", ""))
	extra["slung"] = "none"
	for s in inv.stacks:  # the first long weapon carried but not in hand
		if CharData.SLUNGS.has(str(s["id"])) and not inv.is_equipped(s):
			extra["slung"] = str(s["id"])
			break
	look_extra = CharData.extra_of(extra)
	_update_carry()  # a belt or a bag may have been put on or taken off


## Base 45 kg, more with fitness, times the profession's share, plus the worn belt and bag.
func _update_carry() -> void:
	inv.max_weight = (45.0 + 3.0 * skills.lvl("fitness")) * _mod("carry") \
		+ float(_worn_info("belt").get("carry", 0.0)) + float(_worn_info("back").get("carry", 0.0))


func _worn_info(slot: String) -> Dictionary:
	return ItemDB.info(inv.worn[slot]["id"]) if inv.worn.has(slot) else {}


func _protection(part: String) -> float:
	var best := 0.0
	var through := 1.0  # the share of bites that gets past every layer
	for slot in PART_SLOTS[part]:
		var p := float(_worn_info(slot).get("protect", 0.0))
		best = maxf(best, p)
		through *= 1.0 - p
	if part in ["torso", "arms"]:  # tops add up, to a limit; trousers and shoes do not overlap
		best = maxf(best, minf(1.0 - through, LAYER_PROTECT_CAP))
	return minf(best, 0.9)


## How warm the tops worn are together.
func layer_warmth() -> float:
	var w := 0.0
	for slot in ItemDB.TOP_LAYERS:
		w += float(_worn_info(slot).get("warmth", 0.0))
	return w


## The heat's thirst multiplier, more of it for one wrapped in layers.
func _heat_felt() -> float:
	if heat <= 1.0:
		return heat
	return heat * (1.0 + clampf(layer_warmth() - WARM_ENOUGH, 0.0, WARM_MOST) * WARM_THIRST)


# ---------------------------------------------------------------- survival and wounds

## Staying by dead bodies makes you sick, sooner by rotting ones. The time wears off away from them.
func _tick_corpses(delta: float) -> void:
	var near := false
	var rate := 1.0
	for c in get_tree().get_nodes_in_group("corpses"):
		var rotten: bool = c.is_rotten()
		var reach: float = CORPSE.NEAR_ROTTEN if rotten else CORPSE.NEAR
		if GEOM.same_level(c.position.y, position.y) and Vector2(c.position.x - position.x, c.position.z - position.z).length() <= reach:
			near = true
			if rotten:
				rate = CORPSE.SICK_AFTER / CORPSE.SICK_AFTER_ROTTEN
	_corpse_t = _corpse_t + delta * rate if near else maxf(0.0, _corpse_t - delta)
	if _corpse_t >= CORPSE.SICK_AFTER:
		_corpse_t = 0.0
		if sick <= 0.0:
			toast("The stench of the bodies makes you sick. Get away from them.")
		sick = maxf(sick, SICK_CORPSE)


func _tick_wounds_and_survival(delta: float) -> void:
	hunger = maxf(0.0, hunger - HUNGER_RATE * _hunger_mult() * delta)
	thirst = maxf(0.0, thirst - THIRST_RATE * _thirst_mult() * delta)
	if _resting <= 0.0 and not asleep:
		fatigue = maxf(0.0, fatigue - FATIGUE_RATE * _fatigue_mult() * delta)

	var bleed := 0.0
	var heal_mult: float = 1.0 + 0.2 * skills.lvl("survival")
	for wd in wounds.duplicate():
		var was := float(wd["age"])
		wd["age"] = was + delta
		var t: String = wd["type"]
		if wd["treated"]:
			wd["heal"] = float(wd["heal"]) + delta * heal_mult
			if float(wd["heal"]) >= float(WOUND_HEAL[t]):
				wounds.erase(wd)
		else:
			if t == "scratch" and was < SCRATCH_FESTERS_AT and float(wd["age"]) >= SCRATCH_FESTERS_AT \
					and wound_luck and not infected and randf() < SCRATCH_INFECT_CHANCE:
				infect(wd["part"], "scratch")
			if t == "scratch" and float(wd["age"]) > 120.0:
				wounds.erase(wd)
				continue
			bleed += wound_bleed(wd)
	bleeding = bleed > 0.0
	_recover_t += delta
	if _recover_t >= RECOVER_EVERY:
		_recover_t = 0.0
		if wound_luck:
			_recover()

	var drain := bleed
	if hunger <= 0.0:
		drain += STARVE_DRAIN
	if thirst <= 0.0:
		drain += PARCHED_DRAIN
	if fatigue <= 0.0:
		drain += SPENT_DRAIN
	if infected:
		var was_serious := infection_serious()
		infection_t += delta
		if infection_serious() and not was_serious:
			toast("The infection has turned serious! You need two doses of antibiotics.")
		drain += INFECTION_DRAIN_SERIOUS if infection_serious() and infection_doses == 0 else INFECTION_DRAIN_EARLY
	if sick > 0.0:
		sick = maxf(0.0, sick - delta)
		drain += SICK_DRAIN
		if sick == 0.0:
			toast("You feel better")
	if drain > 0.0:
		health -= drain * delta
	var idle := _idle_t >= IDLE_AFTER
	var still := position.distance_squared_to(_idle_at) < 0.0001 and _attack_cd <= 0.0 and not in_car
	_idle_t = _idle_t + delta if still else 0.0
	_idle_at = position
	if health > 0.0 and health < max_health and hunger > 0.0 and thirst > 0.0 and fatigue > 0.0 and not bleeding and not infected and sick <= 0.0:
		var rate := REGEN_FED_RATE if hunger >= REGEN_FED else REGEN_RATE
		health = minf(max_health, health + rate * (IDLE_REGEN_MULT if idle else 1.0) * delta)


## The body's own chances: bleeding that stops, a scratch that heals, an early infection that it fights off.
func _recover() -> void:
	for wd in wounds.duplicate():
		if wd["type"] == "scratch" and randf() < SCRATCH_HEAL_CHANCE:
			wounds.erase(wd)
			toast("The scratch on your %s has healed" % wd["part"])
		elif wd["type"] in ["scratch", "laceration"] and wound_bleed(wd) > 0.0 and randf() < BLEED_STOP_CHANCE:
			wd["stopped"] = true
			toast("The bleeding on your %s stopped" % wd["part"])
		elif wd["type"] == "fracture" and randf() < (SPLINT_MEND_CHANCE if wd["treated"] else BONE_MEND_CHANCE):
			wounds.erase(wd)
			toast("The broken bone in your %s has mended" % wd["part"])
	if sick > 0.0 and randf() < SICK_CLEAR_CHANCE:
		sick = 0.0
		toast("You feel better")
	if infected and not infection_serious() and infection_doses == 0 and randf() < INFECTION_CLEAR_CHANCE:
		clear_infection()
		toast("Your body fought off the infection")


func infection_serious() -> bool:
	return infected and infection_t >= INFECTION_SERIOUS_AFTER


## The wound on `part` infects the whole body.
func infect(part: String, from: String = "bite") -> void:
	clear_infection()
	infected = true
	infected_part = part
	infected_from = from
	toast("The %s on your %s is infected! Use antibiotics." % [from, part])


## Cured, dead or respawned: nothing of the infection stays.
func clear_infection() -> void:
	infected = false
	infected_part = ""
	infected_from = "bite"
	infection_t = 0.0
	infection_doses = 0


## Health per second this wound takes now.
func wound_bleed(wd: Dictionary) -> float:
	if wd["treated"] or wd.get("stopped", false) or float(wd["age"]) > float(WOUND_CLOTS.get(wd["type"], INF)):
		return 0.0
	return WOUND_BLEED[wd["type"]]


func _hunger_mult() -> float:
	return (1.5 if sick > 0.0 else 1.0) * _mod("hunger_drain")


func _thirst_mult() -> float:
	return _heat_felt() * (SICK_THIRST if sick > 0.0 else 1.0) * _mod("thirst_drain")


func _fatigue_mult() -> float:
	var m: float = (1.0 - 0.1 * skills.lvl("fitness")) * _mod("rest_drain")
	return m


func _add_wound(part: String, type: String) -> void:
	if type == "fracture":
		for wd in wounds:
			if wd["type"] == "fracture":
				return
	wounds.append({"part": part, "type": type, "treated": false, "age": 0.0, "heal": 0.0, "need": _bandages_for(type)})
	toast("%s on your %s" % [type.capitalize(), part])


## How many bandages it takes to close a new wound.
func _bandages_for(type: String) -> int:
	if not bandage_luck or type not in ["laceration", "bite"]:
		return 1
	var r := randf()
	return 3 if r < BANDAGES_THREE else (2 if r < BANDAGES_THREE + BANDAGES_TWO else 1)


func rest() -> void:
	_resting = REST_SECONDS
	toast("Resting... move to stop")


## Called on everyone by the owner: the cry of pain, in the voice of the character's gender.
@rpc("authority", "call_local", "unreliable")
func hurt_cry() -> void:
	Sfx.play("hurt_female" if look_gender == "female" else "hurt", position)


@rpc("any_peer", "call_local", "reliable")
func take_damage(amount: float, bite: bool, where: String = "", by: String = "") -> void:
	if multiplayer.get_remote_sender_id() > 1:  # only the host deals damage
		return
	if not is_multiplayer_authority() or dead or not created or invulnerable or _world().loading or _world().guard.safe > 0.0:
		return
	var r0 := randf()
	var part := "head" if r0 < 0.1 else ("torso" if r0 < 0.45 else ("arms" if r0 < 0.7 else "legs"))
	if PART_SLOTS.has(where):  # one on the ground reaches only the legs
		part = where
	var prot := _protection(part)
	var guard := FIST_GUARD if bite and _guards.has(by) and _bare_handed() else 1.0
	amount *= guard
	health -= amount * (1.0 - prot * 0.5)
	_resting = 0.0
	_idle_t = 0.0
	stop_sleeping("Something woke you!")
	stop_window_task("You stopped")
	stop_use("You stopped")
	hurt_cry.rpc()
	if bite:
		show_emote("grab")
		if randf() < prot:
			toast("Your clothes stopped the bite")
		elif guard >= 1.0 or randf() < guard:
			var r := randf()
			var t := "scratch" if r < 0.65 else ("laceration" if r < 0.8 else "bite")
			if where != "":  # from the ground: a scratch or a bite
				t = "scratch" if r < 0.7 else "bite"
			_add_wound(part, t)
			if t == "bite" and not infected and randf() < INFECT_CHANCE:
				infect(part)
	if health <= 0.0:
		_die()
	elif _floored_by(amount):
		fall()


## `supplied`: the splint or bandage came out of a storage, so none is taken from the bag.
func treat_wound(wd: Dictionary, supplied: bool = false) -> void:
	if wd["treated"]:
		return
	if wd["type"] == "fracture":
		if not supplied and not inv.remove("splint", 1):
			toast("You need a splint")
			return
	else:
		if not supplied and not inv.remove("bandage", 1):
			toast("You need a bandage")
			return
		wd["need"] = int(wd.get("need", 1)) - 1
		if wd["need"] > 0:
			toast("It still bleeds through. %d more bandage%s." % [wd["need"], "" if wd["need"] == 1 else "s"])
			show_emote("bandage")
			inv.changed.emit()
			return
	wd["treated"] = true
	show_emote("bandage")
	skills.add_xp("survival", 6.0)
	inv.changed.emit()


## Bandages a wound once the percentage is full; the bandage is taken only then, so stopping loses nothing.
func start_bandage(wd: Dictionary) -> void:
	if wd["treated"]:
		return
	if inv.count_of("bandage") <= 0:
		toast("You need a bandage")
		return
	_start_use("craft", BANDAGE_SECONDS, {"wound": wd})


## Splints a broken bone once the percentage is full, like start_bandage.
func start_splint(wd: Dictionary) -> void:
	if wd["treated"]:
		return
	if inv.count_of("splint") <= 0:
		toast("You need a splint")
		return
	_start_use("craft", float(ItemDB.info("splint")["seconds"]), {"wound": wd})


func _die() -> void:
	if driving or riding:
		exit_vehicle()
	dead = true
	Sfx.stop_ambience()
	_fall_t = 0.0
	_fall_immune = 0.0
	_stop_break()
	stop_sleeping()
	stop_window_task()
	stop_use()
	_stop_dispose()
	_stand_down()
	health = 0.0
	if Net.solo and not Net.rules["respawn"]:  # hardcore: the world ends with its character, nothing to drop or report
		_world().end_world()
		hud.show_death()
		return
	var had_items: bool = not inv.stacks.is_empty()
	var state := to_save()  # before the bag is emptied
	inv.clear()
	wounds.clear()
	bleeding = false
	clear_infection()
	sick = 0.0
	_resting = 0.0
	hud.show_death(had_items)
	_world().request_death.rpc_id(1, position, state)  # last: on the host the answer comes back at once


## The host's answer to a death. With keep inventory on, `result["bag"]` is what the character still has.
func apply_death(result: Dictionary, kept: bool) -> void:
	if kept:
		inv.load_save(result["bag"])  # worn clothes and the weapon in hand stay in place
		_update_look()
	hud.show_death_result(result, kept)
	_world().remember_world()


## The respawn button: ask the host where this character wakes up (their bed or a random start).
func respawn() -> void:
	if respawning:
		return
	respawning = true
	_world().request_respawn.rpc_id(1)


var _footing_due := false  # look again that the spot stood on is not in a wall
var _footing_start := Vector3.INF  # where to go if there is no open cell by it


func finish_respawn(pos: Vector3, at_bed: bool, start: Vector3 = Vector3.INF) -> void:
	respawning = false
	position = pos
	_footing_due = true
	_footing_start = start
	wake_up()
	report_state()
	hud.hide_death()
	toast("You wake up beside your bed" if at_bed else "You wake up where you first started")


## On your feet again as the same survivor: skills, look and profession stay, the body is healthy. An empty bag
## stays empty: nothing is handed out again.
func wake_up() -> void:
	_stand_down()
	hunger = 100.0
	thirst = 100.0
	fatigue = 100.0
	exhausted = false
	bleeding = false
	clear_infection()
	sick = 0.0
	_corpse_t = 0.0
	wounds.clear()
	_resting = 0.0
	dead = false
	created = true
	_apply_modifiers()
	health = max_health
	stamina = max_stamina
	_update_look()


## Called by the HUD when the player confirms their character. `choice` is a character_data dictionary
## (look and profession); anything missing or invalid falls back to defaults.
func create_character(choice: Dictionary) -> void:
	var c := CharData.sanitize(choice)
	look_base = c
	profession = c["profession"]
	skills.reset()
	inv.clear()
	_melee_last = {}
	_stones_away = {}
	_own_choice = false
	var data: Dictionary = CharData.PROFESSIONS[profession]
	skills.grant_level(CharData.starting_skill(c), 1)  # "" (Unemployed) grants nothing
	_apply_modifiers()  # before the items: the profession sets how much the bag holds
	health = max_health
	stamina = max_stamina
	for it in data["items"]:
		var dur := -1
		if it.size() > 2:  # a gun that starts loaded
			dur = ItemDB.with_loaded(int(ItemDB.info(it[0])["durability"]), it[2])
		inv.add(it[0], it[1], dur)
	for s in inv.stacks:
		var info: Dictionary = ItemDB.info(s["id"])
		if info.get("type", "") == "clothing" and not inv.worn.has(ItemDB.wear_slot(s["id"])):
			inv.worn[ItemDB.wear_slot(s["id"])] = s
	for type in ["firearm", "melee"]:  # starts with the weapon in hand
		var found: Array = inv.stacks.filter(func(s): return ItemDB.info(s["id"]).get("type", "") == type)
		if inv.equipped.is_empty() and not found.is_empty():
			inv.equipped = found[0]
	_update_look()
	created = true
	hud.hide_creation()
	report_state()


func _apply_modifiers() -> void:
	_update_carry()
	stealth_level = skills.lvl("stealth")
	skills.xp_mult = _mod("xp")
	max_health = 100.0 * _mod("max_health")
	max_stamina = 100.0 * _mod("max_stamina")
	health = minf(health, max_health)
	stamina = minf(stamina, max_stamina)


func _mod(key: String) -> float:
	return CharData.mod(profession, key)


func _on_level_up(skill: String, level: int) -> void:
	toast("%s is now level %d" % [SkillsScript.LABELS[skill], level])
	_apply_modifiers()


# ---------------------------------------------------------------- interaction

## `dark` is 0 by day, 1 at night.
func set_night_glow(dark: float) -> void:
	if _glow != null:
		_glow.light_energy = 1.1 * dark
		_glow.visible = dark > 0.0


## How far USE reaches `n`. Small fixtures and doors are used from close by, so that they are not used by accident.
func _reach_of(n: Node3D) -> float:
	if n.is_in_group("vehicles"):
		return VEHICLE_RANGE
	if n.get("kind") == "sink":
		return SINK_RANGE
	return INTERACT_RANGE


## The things to use within a few metres. All of them, in every loaded chunk, are too many to go through every tick.
func _things_near() -> Array:
	var count := get_tree().get_node_count_in_group("interactables")
	if count != _things_count or global_position.distance_squared_to(_things_at) > 1.0 or Time.get_ticks_msec() > _things_until \
			or not _things.all(is_instance_valid):  # one was swapped for another
		_things_count = count
		_things_at = global_position
		_things_until = Time.get_ticks_msec() + 250  # vehicles and bodies move
		_things = get_tree().get_nodes_in_group("interactables").filter(func(n):
			return n.global_position.distance_squared_to(_things_at) < THINGS_REACH * THINGS_REACH)
	return _things


func _update_near() -> void:
	_near = null
	_window = {}
	var best := INF
	var facing := Vector2(sin(rotation.y), cos(rotation.y))
	for n in _things_near():
		if n.has_method("wants") and not n.wants(self):
			continue
		var d: float = n.global_position.distance_to(global_position)
		if d >= _reach_of(n) or not GEOM.same_level(n.global_position.y, global_position.y):
			continue
		var to := Vector2(n.global_position.x - global_position.x, n.global_position.z - global_position.z)
		var ahead := facing.dot(to.normalized())
		if d > ANY_WAY_RANGE and ahead < USE_CONE:
			continue  # not at arm's length and not in front
		var score := d * (2.0 - ahead)  # of two in reach, the one faced
		if score < best and _line_clear(n.global_position, n):
			best = score
			_near = n
	# Looking straight at a window nearer than the thing found means the window: a bed or shelf under it would
	# otherwise take USE for good.
	var faced: Dictionary = {}
	if _near != null and not _near.is_in_group("doors") and not _near.is_in_group("vehicles"):
		faced = _world().window_near(self)
		if not faced.is_empty():
			var to := Vector2(faced["at"].x - global_position.x, faced["at"].z - global_position.z)
			if facing.dot(to.normalized()) > 0.9 and to.length() < _near.global_position.distance_to(global_position):
				_near = null
	near_prompt = _near.prompt() if _near else ""
	if _near and _near.is_in_group("doors") and _near.can_lock(self):
		near_prompt = "Locked. Open it (hold: unlock)" if _near.locked else near_prompt + " (hold: lock)"
	near_verb = _near.verb(self) if _near else ""
	if not _lock_hinted and _near and _near.is_in_group("doors") and _near.can_lock(self):
		_lock_hinted = true  # the prompt is not drawn on a touch screen, so say it once
		if not Settings.desktop:  # a PC shows no key hints
			toast(Settings.words("Hold USE at a shut door to lock or unlock it", "Hold %s at a shut door to lock or unlock it" % Settings.key_name("use")))
	if _near == null:  # nothing else in reach: a window will do
		_window = _world().window_near(self)
		if not _window.is_empty():
			var words := _window_words(_window)
			near_verb = words[0]
			near_prompt = words[1]
		elif _can_gather():
			near_verb = "STONES"
			near_prompt = "Pick up stones off the ground"


## USE on what is in reach. A door whose lock can be turned waits: letting go opens it, holding turns the lock.
func _tick_door_use(delta: float, pressed: bool, held: bool) -> void:
	if is_instance_valid(_door_press):
		if _near != _door_press:
			_door_press = null
		elif not held:
			_door_press = null
			_near.interact(self)
		else:
			_door_hold += delta
			if _door_hold >= Windows.HOLD:
				_door_press = null
				_near.toggle_lock(self)
		return
	if not pressed or _near == null:
		return
	if _near.is_in_group("doors") and _near.can_lock(self):
		_door_press = _near
		_door_hold = 0.0
	else:
		_near.interact(self)


# ---------------------------------------------------------------- windows

func _has_pry_tool() -> bool:
	return inv.count_of("hammer") > 0 or inv.count_of("crowbar") > 0


## [USE button word, prompt] for a window.
func _window_words(w: Dictionary) -> Array:
	var info: Dictionary = _world().window_info(w["id"])
	if info["barricade"] > 0:
		if _has_pry_tool():
			return ["PLANKS", "Pull the boards off the window"]
		return ["BASH", "Bash the boards off the window"] if has_melee() else ["PLANKS", "Pull the boards off by hand"]
	return ["CLIMB", "Climb through the window"] if info["broken"] else ["BREAK", "Break the window"]


## Breaks a whole window, climbs through a broken one, or pulls the boards off.
func window_force(w: Dictionary) -> void:
	if not _window_task.is_empty():
		return  # already at it
	var info: Dictionary = _world().window_info(w["id"])
	if info["barricade"] > 0:
		var how := "planks" if _has_pry_tool() or not has_melee() else "bash"
		_window_task = {"how": how, "window": w, "t": 0.0, "from": position,
			"of": maxi(BreakIn.BOARD_HP, int(info["barricade"]))}
	elif not info["broken"]:
		_window_task = {"how": "break", "window": w, "t": 0.0, "from": position}
	else:
		var to := _climb_to(w)
		if not to.is_finite():
			toast("Something is in the way on the other side")
			return
		_window_task = {"how": "climb", "window": w, "t": 0.0, "from": position, "to": to}
		sprinting = false


## Where the climber lands on the other side of the window, or Vector3.INF if there is no room.
func _climb_to(w: Dictionary) -> Vector3:
	var out := Vector3(w["out"].x, 0.0, w["out"].y)
	return _world().climb_spot(w["at"], -out if w["outside"] else out, [get_rid()])


func stop_window_task(said: String = "") -> void:
	if _window_task.is_empty():
		return
	_window_task = {}
	if hud:
		hud.set_vehicle_text("")
	if said != "":
		toast(said)


func _tick_window_task(delta: float, input: Vector2) -> void:
	var how: String = _window_task["how"]
	var w: Dictionary = _window_task["window"]
	var info: Dictionary = _world().window_info(w["id"])
	if input.length() > 0.3 or position.distance_to(_window_task["from"]) > 0.5:
		stop_window_task("You stopped")
		return
	if (info["barricade"] > 0) != (how in ["planks", "bash"]) or how == "break" and info["broken"]:
		stop_window_task()  # the boards gave, or someone else got there first
		return
	rotation.y = atan2(w["at"].x - position.x, w["at"].z - position.z)
	if how == "bash":
		hud.set_action("Bashing", _done_percent(_window_task["of"] - info["barricade"], _window_task["of"]))
		_window_task["t"] -= delta
		if _window_task["t"] > 0.0:
			return
		if not has_melee() or exhausted:
			stop_window_task("You stopped")
			return
		_window_task["t"] = BreakIn.BASH_PERIOD
		_spend_stamina(BreakIn.BASH_STAMINA)
		_show_bash()
		_world().play_fx.rpc("swing", position)
		_world().request_window.rpc_id(1, w["id"], "bash")
		return
	_window_task["t"] += delta
	var total: float = Windows.CLIMB_SECONDS
	if how == "planks":
		total = BreakIn.SECONDS["planks"] if _has_pry_tool() else BreakIn.BARE_PLANK_SECONDS
	elif how == "break":
		total = BreakIn.SECONDS["break"]
	var t: float = _window_task["t"]
	var doing: String = {"climb": "Climbing", "break": "Breaking", "planks": "Pulling planks"}[how]
	hud.set_action(doing, _done_percent(t, total))
	if t < total:
		return
	if how == "climb":
		position = _window_task["to"]
		position.y = _world().height_at(position)
		report_state()
		stop_window_task()
		if exhausted or heavy or wounds.any(func(x): return x["type"] == "fracture") or randf() < CLIMB_FALL:
			fall()
		return
	elif how == "break":
		_show_move(0)
		_world().request_window.rpc_id(1, w["id"], "break")
	else:
		_world().request_window.rpc_id(1, w["id"], "planks" + _pry_slip())
	stop_window_task()


## One break in ten leaves a cut.
func cut_on_glass() -> void:
	if invulnerable or dead:
		return
	hurt_cry.rpc()
	_add_wound("arms", "scratch")


# ---------------------------------------------------------------- sleep

## In bed: lie down and sleep. It gives back rest only: no food or water paid, and no time skipped.
func sleep() -> void:
	if fatigue >= FULL:
		toast("You are not tired")
		return
	stop_use()
	asleep = true
	_sleep_t = SLEEP_SECONDS
	toast("Zombies can still break in")
	_resting = 0.0


func stop_sleeping(said: String = "") -> void:
	if not asleep:
		return
	asleep = false
	if hud:
		hud.set_vehicle_text("")
	if said != "":
		toast(said)


func toast(text: String) -> void:
	if hud:
		hud.toast(text)


# ---------------------------------------------------------------- combat

## Everything weapons can hit on this floor: zombies and, with PvP on, the other players on foot.
func _targets() -> Array:
	var out := get_tree().get_nodes_in_group("zombies")
	if Net.rules["pvp"]:
		out.append_array(get_tree().get_nodes_in_group("players").filter(func(p): return p != self and not p.dead and not p.in_car))
	return out.filter(func(t): return GEOM.same_level(t.position.y, position.y))


var headshots := true  # tests turn these two chances off
var _leg_hit := false  # the last hit rolled was a head shot gone down to a leg
var sure_wear := false
var wound_luck := true  # tests turn it off: nothing gets better or worse by chance
var bandage_luck := true  # tests turn it off: every wound then takes one bandage


## `amount`, or more if this hit on a zombie takes it in the head.
func _headed(target: Node3D, amount: float, chance: float, stray: float = 0.0) -> float:
	if headshots and target.is_in_group("zombies") and randf() < chance:
		if randf() < stray:  # it lands lower: on the body, or half the time on a leg
			_leg_hit = randf() < 0.5
			return amount * (Combat.LEG_HIT_MULT if _leg_hit else 1.0)
		_headshot = true
		return amount * Combat.HEADSHOT_MULT
	return amount


## One weapon hit on a target.
func _hit(target: Node3D, amount: int, chance: float) -> void:
	var low: bool = _leg_hit or _is_down(target) or target.get("crawler") == true
	var away := _flat_to(target.position)
	_world().fx_hit.rpc(target.position, 0.25 if low else (1.6 if _headshot else 1.22),
		away.normalized() if away.length() > 0.01 else Vector3(sin(rotation.y), 0.0, cos(rotation.y)), _headshot)
	_headshot = false
	_leg_hit = false
	if target.is_in_group("players"):  # no knockdown for players
		_world().request_player_hit.rpc_id(1, str(target.name).to_int(), float(amount))
		return
	target.strike.rpc_id(1, amount, chance)


func _is_down(target: Node3D) -> bool:
	return target.get("downed") == true


func _flat_to(at: Vector3) -> Vector3:
	return Vector3(at.x - position.x, 0.0, at.z - position.z)


var _outline_t := 0.0


## Marks the zombies the weapon in hand reaches with nothing in the way, whichever way the player faces. A gun reaches
## most of the screen, so it marks them only while it is raised.
func _tick_outlines(delta: float) -> void:
	_outline_t -= delta
	if _outline_t > 0.0:
		return
	_outline_t = 0.1
	var st := weapon_stats()
	var reach := float(st["range"])
	var gun := Combat.is_ranged(st["class"])
	if gun:
		reach *= 1.0 + 0.06 * skills.lvl("combat")
	for z in get_tree().get_nodes_in_group("zombies"):
		z._model.set_outline((readying or not gun) and not dead and z.visible and z.get("lurking") != true
			and GEOM.same_level(z.position.y, position.y) and _flat_to(z.position).length() <= reach
			and _line_clear(z.position))


## The nearest standing target the weapon would hit along `dir`, else null.
func _weapon_target(dir: Vector3) -> Node3D:
	var st := weapon_stats()
	var melee := not Combat.is_ranged(st["class"])
	var limit := INF if melee else _wall_dist(dir)
	var best: Node3D = null
	var best_d := INF
	for t in _targets():
		if _is_down(t) or not t.visible:
			continue
		var d: float = _flat_to(t.position).length()
		if d >= best_d:
			continue
		if melee:
			if not (Combat.in_melee_arc(dir, _flat_to(t.position), st) and _line_clear(t.position)):
				continue
		else:
			var along := Combat.ray_circle(position, dir, t.position, Combat.ZOMBIE_RADIUS)
			if along < 0.0 or along > float(st["range"]) or along >= limit:
				continue
		best = t
		best_d = d
	return best


## The nearest downed zombie a boot reaches towards `dir`, else null.
func _stomp_target() -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for t in _targets():
		if not _is_down(t) or not t.visible:
			continue
		var to := _flat_to(t.position)
		var d := to.length()
		if d >= best_d or d > Combat.STOMP_RANGE:
			continue
		if _line_clear(t.position):
			best = t
			best_d = d
	return best


## What an attack along `dir` does now: "shove", "weapon", "stomp", or "" with nothing to hit.
func _next_action(dir: Vector3) -> String:
	if _shove_cd <= 0.0 and not exhausted:
		for z in _targets():
			if z.is_in_group("zombies") and z.visible and not _is_down(z) and _flat_to(z.position).length() <= Combat.PRESSED_RANGE \
					and _line_clear(z.position):
				return "shove"
	if _weapon_target(dir) != null:
		return "weapon"
	if _stomp_target() != null:
		return "stomp"
	return ""


## Cooldowns of swings, stomps and shoves stretch while out of breath.
func _tired() -> float:
	return Combat.TIRED_COOLDOWN if exhausted else 1.0


## Shows a fighting move on every peer: 0 swing, 1 shot, 2 stomp, 3 shove.
func _show_move(kind: int) -> void:
	@warning_ignore("integer_division")
	action = (action / 8 + 1) * 8 + kind


## Breaking in is done with the body: a kick.
func _show_bash() -> void:
	_show_move(4)


## Pushes every standing zombie around the player away, without harm.
func _shove() -> void:
	stop_use("You stopped")
	_shove_cd = Combat.SHOVE_COOLDOWN
	_spend_stamina(Combat.SHOVE_STAMINA)
	_attack_cd = Combat.SHOVE_RECOVER * _tired()
	var w := _world()
	for z in _targets():
		if not z.is_in_group("zombies") or _is_down(z):
			continue
		var away := _flat_to(z.position)
		if away.length() > Combat.SHOVE_RANGE or not _line_clear(z.position):
			continue
		var push := away.normalized() if away.length() > 0.01 else Vector3(sin(rotation.y), 0.0, cos(rotation.y))
		z.shove.rpc_id(1, push * Combat.SHOVE_PUSH, Combat.SHOVE_KNOCK)
		_guard(z)
	_show_move(3)
	w.play_fx.rpc("swing", position)
	w.noise.rpc_id(1, position, Combat.SHOVE_NOISE * (1.0 - 0.06 * skills.lvl("combat")))


func _stomp(z: Node3D) -> void:
	var to := _flat_to(z.position)
	if to.length() > 0.05:
		rotation.y = atan2(to.x, to.z)
	var combat: int = skills.lvl("combat")
	_spend_stamina(Combat.STOMP_STAMINA)
	_attack_cd = Combat.STOMP_COOLDOWN * _tired()
	_hit(z, int(Combat.STOMP_DAMAGE * (1.0 + 0.12 * combat) * _mod("melee_damage")), 0.0)
	_guard(z)
	var w := _world()
	_show_move(2)
	w.play_fx.rpc("hit", z.position)
	skills.add_xp("combat", 4.0)
	w.noise.rpc_id(1, position, Combat.STOMP_NOISE * (1.0 - 0.06 * combat))


func _bare_handed() -> bool:
	return not ItemDB.is_weapon(str(inv.equipped.get("id", "")))


func _guard(z: Node3D) -> void:
	if _bare_handed() and z.is_in_group("zombies"):
		_guards[String(z.name)] = FIST_GUARD_SECONDS


## Stones are no use up close: a standing zombie swaps them for the last melee weapon, or fists, until none is near.
func _tick_stone_swap() -> void:
	var held: Dictionary = inv.equipped
	if ItemDB.info(str(held.get("id", ""))).get("type", "") == "melee":
		_melee_last = held
	if dead or in_car or _attack_cd > 0.0:  # a throw or a swing finishes first
		return
	var stones: bool = held.get("id", "") == "stone"
	if not (stones or _own_choice or not _stones_away.is_empty()):
		return
	var standing_near := false
	var any_near := false
	for t in _targets():
		if not t.is_in_group("zombies") or not t.visible or not _line_clear(t.position):
			continue
		var d := _flat_to(t.position).length()
		any_near = any_near or d <= STONE_SWAP_CLEAR
		standing_near = standing_near or (d <= STONE_SWAP_NEAR and not _is_down(t))
	if not any_near:
		_own_choice = false
		if not _stones_away.is_empty():
			var back: Array = inv.stacks.filter(func(s): return is_same(s, _stones_away))
			if back.is_empty():
				back = inv.stacks.filter(func(s): return s["id"] == "stone")
			_stones_away = {}
			if not back.is_empty():
				inv.equipped = back[0]
				inv.changed.emit()
	elif stones and standing_near and not _own_choice:
		_stones_away = held
		var melee: Array = inv.stacks.filter(func(s): return is_same(s, _melee_last))
		inv.equipped = {} if melee.is_empty() else melee[0]
		inv.changed.emit()


## The player picked what is in the hand: while the stones are swapped out, that choice holds.
func choose_weapon() -> void:
	if not _stones_away.is_empty():
		_stones_away = {}
		_own_choice = true


## Shoves a pressing zombie, stomps a downed one, else fires or swings the equipped weapon (fists when none),
## along aim_dir while aiming, else the facing. A gun that cannot fire does not hold up a stomp.
func _attack() -> void:
	var dir := aim_dir if aiming else Vector3(sin(rotation.y), 0.0, cos(rotation.y))
	match _next_action(dir):
		"shove":
			_shove()
		"stomp":
			_stomp(_stomp_target())
		_:
			var down: Node3D = _stomp_target() if _gun_dry() else null
			if down != null:
				_stomp(down)
			else:
				_use_weapon(dir)


func _use_weapon(dir: Vector3) -> void:
	var weapon: Dictionary = inv.equipped
	var winfo: Dictionary = ItemDB.info(str(weapon.get("id", "")))
	var st := weapon_stats()
	var melee := not Combat.is_ranged(st["class"])
	var combat: int = skills.lvl("combat")
	var dmg: float = st["damage"]
	var noise_r: float = st["noise"] * (1.0 - 0.06 * combat)
	var chance := maxf(Combat.knock_chance(st["class"], combat), float(st.get("knockdown", 0.0)))
	var w := _world()
	var landed := false

	if melee:
		_spend_stamina(float(st["stamina"]))
		_attack_cd = float(st["cooldown"]) * (1.0 - 0.06 * combat) * _tired()
		dmg *= (1.0 + 0.12 * combat) * _mod("melee_damage")
		var victims: Array = []
		for z in _targets():
			if _is_down(z):
				continue
			var to := _flat_to(z.position)
			if Combat.in_melee_arc(dir, to, st) and _line_clear(z.position):
				victims.append([to.length(), z])
		victims.sort_custom(func(a, b): return a[0] < b[0])
		for i in mini(victims.size(), int(st["targets"])):
			var z: Node3D = victims[i][1]
			var near: float = st.get("close_damage", 1.0) if victims[i][0] < float(st.get("close", 0.0)) else 1.0
			_hit(z, int(_headed(z, dmg * near, Combat.headshot_chance(false, combat))), chance)
			w.play_fx.rpc("hit", z.position)
			landed = landed or z.is_in_group("zombies")  # hitting players teaches nothing
			_guard(z)
		_show_move(0)
		w.play_fx.rpc("swing", position)
		if landed:
			skills.add_xp("combat", 6.0)
	else:
		if reloading:
			return
		var fed := Combat.bag_fed(st)
		var rounds: int = inv.count_of(st["ammo"]) if fed else ItemDB.loaded(int(weapon["dur"]))
		if rounds <= 0:
			if not fed and inv.count_of(st["ammo"]) > 0:
				return  # a reload is about to start
			_attack_cd = 0.5
			var by_lock: bool = locked != null and controls != null and controls.aiming
			if not (by_lock and _dry_told):
				toast("Out of ammo")
				_dry_told = by_lock
			return
		_attack_cd = float(st["cooldown"])
		if randf() < float(st["jam"]):
			_attack_cd = JAM_SECONDS
			toast("Jammed! Clearing it...")
			w.play_fx.rpc("reload", position)
			return
		if fed:
			if st["class"] != "throw":  # the one thrown leaves the hand below, once the throw is worked out
				inv.remove(st["ammo"], 1)
		else:
			weapon["dur"] = ItemDB.with_loaded(int(weapon["dur"]), rounds - 1)
		var fitted: int = ItemDB.mods_of(int(weapon["dur"]))
		if fitted & Combat.SUPPRESSOR and not sure_wear and randf() < Combat.SUPPRESSOR_WEAR:
			weapon["dur"] = ItemDB.with_mods(int(weapon["dur"]), fitted & ~Combat.SUPPRESSOR)
			toast("Your suppressor gave out")
		dmg *= (1.0 + 0.06 * combat) * _mod("ranged_damage")
		var reach: float = float(st["range"]) * (1.0 + 0.06 * combat)
		var spread := current_spread()
		var head := Combat.headshot_chance(true, combat, settled(), _moving)
		var stray := Combat.stray_chance(combat, settled())
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var dirs := Combat.shot_dirs(dir, st, spread, rng)
		var zs: Array = _targets()
		var spots: Array = []
		for z in zs:
			spots.append(z.position)
		var hits := Combat.resolve_shots(position, dirs, spots, reach, _wall_dist)
		for i in hits:
			var z: Node3D = zs[i]
			_hit(z, int(_headed(z, int(dmg * Combat.falloff(st, _flat_to(z.position).length())) * int(hits[i]), head, stray)), chance)
			w.play_fx.rpc("hit", z.position)
			landed = landed or z.is_in_group("zombies")
		if hits.is_empty() and not dirs.is_empty():
			var far := _wall_dist(dirs[0])
			if far <= reach:
				w.fx_impact.rpc(position + Vector3(0, 1.25, 0) + (dirs[0] as Vector3) * far, dirs[0])
		_show_move(0 if st["class"] == "throw" else 1)
		var bang: String = {"crossbow": "bow", "blowgun": "blow", "throw": "swing"}.get(st["class"], "sling")
		if float(st["noise"]) >= 10.0:
			bang = "shot_big" if st["class"] in ["rifle", "shotgun", "mg"] else "shot_small"
		w.play_fx.rpc(bang, position)
		if float(st["lure"]) > 0.0:  # the stone clatters where it lands, and draws them there
			var far := minf(reach, _wall_dist(dir))
			for i in hits:
				far = minf(far, _flat_to(zs[i].position).length())
			w.noise.rpc_id(1, position + dir.normalized() * maxf(0.0, far - 0.3), float(st["lure"]))
		if landed:
			skills.add_xp("combat", 7.0)
		_recoil = minf(RECOIL_MAX, _recoil + float(st["recoil"]) * (1.0 - 0.06 * combat))
		_settle_t = maxf(0.0, _settle_t - float(st["settle"]) * RECOIL_UNSETTLE)
		if st["class"] == "throw":
			_lose_thrown()
	w.noise.rpc_id(1, position, noise_r)

	_wear_weapon(weapon, winfo)


## The one in hand is gone; another of the stack, or of another, takes its place.
func _lose_thrown() -> void:
	var thrown: String = inv.equipped["id"]
	inv.remove_ref(inv.equipped, 1)
	if inv.equipped.is_empty():
		for s in inv.stacks:
			if s["id"] == thrown:
				inv.equipped = s
				inv.changed.emit()
				return


## One use of the weapon in hand, which costs a point of condition 1 time in its "wear"; true if that broke it.
func _wear_weapon(weapon: Dictionary, winfo: Dictionary) -> bool:
	if winfo.is_empty() or not winfo.has("durability"):
		return false
	if not sure_wear and randi() % int(winfo.get("wear", 1)) != 0:
		return false
	weapon["dur"] = int(weapon["dur"]) - 1
	if ItemDB.dur_now(int(weapon["dur"])) > 0:
		return false
	toast("Your %s broke" % winfo["name"])
	inv.remove_ref(weapon, 1)
	var left: int = ItemDB.loaded(int(weapon["dur"]))
	if left > 0:  # the rounds in it are not lost
		var ammo: String = Combat.stats(winfo)["ammo"]
		var kept: int = inv.add(ammo, left)
		if kept < left:
			_world().request_drop.rpc_id(1, ammo, left - kept, 0, position)
	return true


func has_melee() -> bool:
	return ItemDB.info(str(inv.equipped.get("id", ""))).get("type", "") == "melee"


## Starts getting rid of a body: "burn" or "bury", standing still.
func start_dispose(body: Node3D, how: String) -> void:
	if _body != null or _break_door != null or _task_car != null:
		return
	if how == "bury" and not _world().can_bury(body.position):
		toast("You can only bury a body outdoors, on the ground")
		return
	if how == "bury" and exhausted:
		toast("Out of breath")
		return
	_body = body
	_body_how = how
	_body_t = 0.0


func _stop_dispose(said: String = "") -> void:
	if _body_how == "":
		return
	_body = null
	_body_how = ""
	if hud:
		hud.set_vehicle_text("")
	if said != "":
		toast(said)


func _tick_dispose(delta: float, input: Vector2) -> void:
	if _body_how == "":
		return
	if not is_instance_valid(_body) or _body.is_queued_for_deletion():
		_stop_dispose()  # it rotted away, or someone else got there first
		return
	var tool := "matches" if _body_how == "burn" else "shovel"
	if input.length() > 0.3 or driving or riding or inv.count_of(tool) <= 0 \
			or position.distance_to(_body.position) > CORPSE.REACH:
		_stop_dispose("You stopped")
		return
	_body_t += delta
	var total: float = CORPSE.SECONDS[_body_how]
	hud.set_action("Burning" if _body_how == "burn" else "Burying", _done_percent(_body_t, total))
	if _body_t < total:
		return
	report_state()  # the host checks the tool against this, before it is used up
	_world().request_dispose.rpc_id(1, _body.cid, _body_how)
	if _body_how == "burn":
		inv.remove("matches", 1)
	else:
		_spend_stamina(CORPSE.BURY_STAMINA)
		var shovel: Dictionary = inv.equipped if str(inv.equipped.get("id", "")) == "shovel" \
			else inv.stacks.filter(func(s): return s["id"] == "shovel")[0]
		for i in CORPSE.BURY_WEAR:
			if _wear_weapon(shovel, ItemDB.info("shovel")):
				break
	_stop_dispose()


static func _done_percent(done: float, total: float) -> int:
	return clampi(int(done / total * 100.0), 0, 99 if done < total else 100)


## Starts breaking in: "pry" and "planks" take a while standing still, "bash" hits until the door gives. "trunk" is
## the jammed lid of a wreck (wreck_trunk.gd), `door` being that point.
func start_break(door: Node3D, how: String) -> void:
	if _break_door != null or _task_car != null:
		return
	_break_door = door
	_break_how = how
	_break_t = 0.0
	if how == "bash":
		_break_from = maxi(BreakIn.BOARD_HP, int(_world().door_info(door.id)["barricade"]))


func _stop_break(said: String = "") -> void:
	if _break_door == null:
		return
	_break_door = null
	if hud:
		hud.set_vehicle_text("")
	if said != "":
		toast(said)


func _tick_break(delta: float, input: Vector2) -> void:
	if _break_door == null:
		return
	if not is_instance_valid(_break_door) or input.length() > 0.3 or driving or riding \
			or position.distance_to(_break_door.global_position) > BreakIn.REACH:
		_stop_break("You stopped")
		return
	var w := _world()
	if _break_how == "trunk":
		_break_t += delta
		hud.set_action("Prying", _done_percent(_break_t, BreakIn.SECONDS["pry"]))
		if _break_t >= BreakIn.SECONDS["pry"]:
			_break_door.open_lid(self)
			_stop_break()
		return
	var info: Dictionary = w.door_info(_break_door.id)
	var boarded: bool = info["barricade"] > 0
	if info["open"] or not {"pry": info["locked"], "pick": info["locked"], "planks": boarded,
			"bash": info["locked"] or boarded}[_break_how]:
		_bashed.erase(_break_door.id)
		_stop_break()  # it gave, or someone else got there first
		return
	if _break_how == "bash":
		# Boards say what is left of them; a lock only the host knows, so its blows are counted here.
		var blows: int = _break_from - info["barricade"] if boarded else _bashed.get(_break_door.id, 0)
		hud.set_action("Bashing", _done_percent(blows, _break_from if boarded else BreakIn.LOCKED_HP))
		_break_t -= delta
		if _break_t > 0.0:
			return
		if exhausted:
			_stop_break("You stopped")
			return
		var bare := not has_melee()  # a shoulder and a boot
		_break_t = BreakIn.BARE_BASH_PERIOD if bare else BreakIn.BASH_PERIOD
		_spend_stamina(BreakIn.BARE_BASH_STAMINA if bare else BreakIn.BASH_STAMINA)
		_show_bash()
		w.play_fx.rpc("swing", position)
		if not boarded:
			_bashed[_break_door.id] = _bashed.get(_break_door.id, 0) + 1
		w.request_break.rpc_id(1, _break_door.id, "bash")
		if bare and randf() < BreakIn.BARE_BASH_HURT:  # a kick wears no weapon
			_hurt_prying()
		return
	_break_t += delta
	var total: float = BreakIn.SECONDS[_break_how]
	if _break_how == "planks" and not _has_pry_tool():
		total = BreakIn.BARE_PLANK_SECONDS
	var doing: String = {"pry": "Prying", "pick": "Picking", "planks": "Pulling planks"}[_break_how]
	hud.set_action(doing, _done_percent(_break_t, total))
	if _break_t < total:
		return
	if _break_how == "pick":
		if inv.count_of("lockpick") <= 0:
			_stop_break("You stopped")
		elif randf() < BreakIn.pick_break:
			inv.remove("lockpick", 1)
			_stop_break("The lock pick snapped")
		else:
			w.request_break.rpc_id(1, _break_door.id, "pick")
			_stop_break("The lock gave")
		return
	w.request_break.rpc_id(1, _break_door.id, _break_how + _pry_slip())
	_stop_break()


## What prying or pulling planks with what is in the bag adds to the request, and the hurt it may do now: a crowbar
## is safe, a hammer is rough, bare hands are worse.
func _pry_slip() -> String:
	if inv.count_of("crowbar") > 0:
		return ""
	var bare: bool = inv.count_of("hammer") <= 0
	if randf() < (BreakIn.BARE_HURT if bare else BreakIn.ROUGH_HURT):
		_hurt_prying()
	return BreakIn.BARE if bare else BreakIn.ROUGH


## The hammer slipped, or a splinter or a shoulder paid.
func _hurt_prying() -> void:
	if invulnerable:
		return
	health -= BreakIn.ROUGH_DAMAGE
	hurt_cry.rpc()
	_add_wound("arms", "scratch")


## Distance from `from` to the first wall or shut door on the way to `to`, INF if there is none. Furniture,
## vehicles, people and `target` (the door being used) are not in the way.
func _barrier_dist(from: Vector3, to: Vector3, target: Object = null) -> float:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to)
	var skip: Array[RID] = [get_rid()]
	for i in 16:
		q.exclude = skip
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			break
		var col: CollisionObject3D = hit["collider"]
		if col != target and col.is_in_group("barriers"):
			return from.distance_to(hit["position"])
		skip.append(col.get_rid())
	return INF


## True if no wall or shut door is between this player and the spot `to` on a floor.
func _line_clear(to: Vector3, target: Object = null) -> bool:
	return _barrier_dist(global_position + CHEST, to + CHEST, target) == INF


## How far along `dir`, up to `reach`, before a wall or shut door: where the attack wedge ends.
func wall_reach(dir: Vector3, reach: float) -> float:
	var from := global_position + CHEST
	return minf(reach, _barrier_dist(from, from + dir * reach))


## Distance a shot along `dir` travels before it hits a wall or other solid, INF if clear.
func _wall_dist(dir: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0, 1.0, 0)
	var skip: Array = [get_rid()]
	for i in 6:
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 40.0)
		q.exclude = skip
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return INF
		var col: Object = hit["collider"]
		if col is CollisionObject3D and (col.is_in_group("zombies") or col.is_in_group("players")):
			skip.append(col.get_rid())
			continue
		return from.distance_to(hit["position"])
	return INF


# ---------------------------------------------------------------- inventory actions (called by HUD)

func _is_cooked(id: String) -> bool:
	for r in ItemDB.COOK:
		if r["out"] == id:
			return true
	return false


func use_stack(s: Dictionary) -> void:
	var info: Dictionary = ItemDB.info(s["id"])
	match str(info.get("type", "")):
		"food", "drink":
			if _is_full(info):
				return
			var kind := "drink" if info["type"] == "drink" else "eat"
			_start_use(kind, Anim.seconds(kind), {"stack": s})
		"medical":
			if not info.has("seconds"):
				_use_medical(s, info)
				return
			var why := _no_use_for(info)
			if why != "":
				toast(why)
				return
			_start_use("craft", float(info["seconds"]), {"stack": s, "medicine": true})
		"kit":
			_use_kit(s, info)
		"seed":
			_plant(s)
		"clothing":
			wear_stack(s)
		"attachment":
			attach_stack(s, info)
		"fuel":
			toast("Use it on a car or a generator")
		"key":
			toast("Walk up to its vehicle" if Settings.desktop else Settings.words("Walk up to its vehicle and press USE", "Walk up to its vehicle and press %s" % Settings.key_name("use")))


## Says so, and true, when what food or drink gives is already full.
func _is_full(info: Dictionary) -> bool:
	if info["type"] == "drink":
		if thirst < FULL:
			return false
		toast("You are not thirsty")
	else:
		if hunger < FULL:
			return false
		toast("You are not hungry")
	return true


## Eat, drink or take `s` out of the open storage `cid` without carrying it. The host takes it out of the storage once
## it is used: eating, drinking and medicine that takes time when the percentage is full, other medicine at once.
## Weapons are never used this way.
func use_from_storage(cid: String, s: Dictionary) -> void:
	var info: Dictionary = ItemDB.info(s["id"])
	match str(info.get("type", "")):
		"food", "drink":
			if _is_full(info):
				return
			var kind := "drink" if info["type"] == "drink" else "eat"
			_start_use(kind, Anim.seconds(kind), {"stack": s.duplicate(), "cont": cid})
		"medical":
			var why := _no_use_for(info)
			if why != "":
				toast(why)
				return
			if info.get("treat", "") == "wound":  # the host takes it out only once it is on
				_start_use("craft", BANDAGE_SECONDS, {"stack": s.duplicate(), "cont": cid, "wound": true})
				return
			if info.has("seconds"):
				_start_use("craft", float(info["seconds"]), {"stack": s.duplicate(), "cont": cid, "medicine": true})
				return
			_world().use_from_container.rpc_id(1, cid, str(s["id"]), float(s.get("t", 0.0)))


## The host has taken one out of the storage for this player.
func used_from_storage(id: String, dur: int, t: float) -> void:
	if dead:
		return
	var s := {"id": id, "count": 1, "dur": dur, "t": t}
	var info: Dictionary = ItemDB.info(id)
	if str(info.get("type", "")) == "medical":
		_use_medical(s, info)
	else:
		_eat(s, info, true)
	report_state()


## Why this medicine would do nothing now, "" when it would help.
func _no_use_for(info: Dictionary) -> String:
	if info.get("treat_all", false):
		return "" if wounds.any(func(w): return not w["treated"]) else "No wounds to treat"
	if info.get("cure_sick", false):
		return "" if sick > 0.0 or (float(info.get("thirst", 0.0)) > 0.0 and thirst < 100.0) else "You are not sick"
	if info.get("cure_infection", false):
		return "" if infected or (info.get("cure_sick_too", false) and sick > 0.0) else "You are not infected"
	match str(info.get("treat", "")):
		"fracture":
			return "" if wounds.any(func(w): return w["type"] == "fracture" and not w["treated"]) else "No broken bones to splint"
		"wound":
			return "" if wounds.any(func(w): return w["type"] != "fracture" and not w["treated"]) else "No wounds to bandage"
	return "You cannot use that from here"


func _eat(s: Dictionary, info: Dictionary, from_storage := false) -> void:
	var fresh := ItemDB.freshness(s)
	var bonus: float = 1.0 + 0.16 * skills.lvl("survival") if _is_cooked(s["id"]) else 1.0
	var h := float(info.get("hunger", 0.0)) * bonus
	var t := float(info.get("thirst", 0.0))
	if fresh == "rotten":
		toast("It is rotten! You feel sick.")
		health -= 4.0
		sick = maxf(sick, SICK_ROTTEN)
		h *= 0.2
	elif info.get("raw", false):
		if randf() < RAW_SICK:
			toast("Raw food... you feel sick.")
			sick = maxf(sick, SICK_RISKY)
		else:
			toast("Raw food. You got away with it.")
	elif info.get("dirty", false):
		if randf() < float(info.get("sick", DIRTY_SICK)):
			toast("Dirty water... you feel sick. Boil it first.")
			sick = maxf(sick, SICK_RISKY)
		else:
			toast("Dirty water. You got away with it. Boil it first.")
	hunger = minf(100.0, hunger + h)
	thirst = minf(100.0, thirst + t)
	inv.remove_ref(s, 1)
	if s["id"] in ["water_bottle", "dirty_water", "dirty_tap_water"] and not from_storage:  # only water comes in a bottle worth keeping
		inv.add("water_bottle_empty", 1)  # from a storage, the host leaves the empty there


## The tap runs: they drink from their hands first, and only when not thirsty fill an empty bottle, if they carry one.
## After TAP_SAFE uses in a game day it gives nothing until the next.
func use_tap() -> void:
	if tap_day != GameState.day:
		tap_day = GameState.day
		tap_uses = 0
	if tap_uses >= TAP_SAFE:
		toast("The tap is dry. Try again tomorrow.")
		return
	if thirst < TAP_FULL:
		_start_use("drink", Anim.seconds("drink"), {"tap": true})
		return
	if inv.count_of("water_bottle_empty") <= 0:
		toast("You are not thirsty")
		return
	tap_uses += 1
	inv.remove("water_bottle_empty", 1)
	inv.add("dirty_tap_water", 1)
	toast("You fill a bottle with dirty water. Boil it first.")
	if tap_uses == TAP_SAFE:
		toast("That is all the tap gives today.")
	Sfx.play("pickup")


func _drink_from_tap() -> void:
	tap_uses += 1
	thirst = minf(100.0, thirst + float(ItemDB.info("water_bottle")["thirst"]))
	toast("You drink from the tap")
	_tap_sickness()
	if tap_uses == TAP_SAFE:
		toast("That is all the tap gives today.")
	Sfx.play("pickup")


func _tap_sickness() -> void:
	if randf() < TAP_SICK:
		toast("The tap water was bad. You feel sick.")
		sick = maxf(sick, SICK_RISKY)


# ---------------------------------------------------------------- falls

## Knocks them off their feet: down, then up again. Nothing happens to one already down, or only just up.
func fall() -> bool:
	if dead or invulnerable or in_car or _fall_t > 0.0 or _fall_immune > 0.0:
		return false
	stop_use()
	stop_sleeping()
	stop_window_task()
	_stop_break()
	_stop_dispose()
	_cancel_reload()
	_task_car = null
	_resting = 0.0
	_door_press = null
	sprinting = false
	velocity = Vector3.ZERO
	_stand_down()
	hud.set_vehicle_text("")
	_fall_t = FALL_SECONDS + Anim.seconds("getup")
	Sfx.play("fall", position)
	hurt_cry.rpc()
	toast("You fall down")
	if wound_luck and randf() < FALL_HURT_CHANCE:
		health -= randf_range(FALL_HURT_MIN, FALL_HURT_MAX)  # the next tick sees to a death
		_add_wound("legs", "scratch")
	return true


## True while they are down: nothing else can be done then.
func _tick_fall(delta: float) -> bool:
	if _fall_t <= 0.0:
		_fall_immune = maxf(0.0, _fall_immune - delta)
		return false
	_fall_t -= delta
	if _fall_t <= 0.0:
		_fall_immune = FALL_IMMUNE
	velocity = Vector3.ZERO
	_moving = false
	_tick_stance(delta)  # breath comes back on the ground too
	_stand_down()
	return true


## A blow floors them if it is a heavy one, or now and then from a crowd or a heavily built zombie.
func _floored_by(amount: float) -> bool:
	if amount >= HEAVY_HIT:
		return true
	var near := 0
	var big := false
	for z in get_tree().get_nodes_in_group("zombies"):
		if z.downed or z.lurking or not GEOM.same_level(z.position.y, position.y) \
				or _flat_to(z.position).length() > CROWD_REACH:
			continue
		near += 1
		big = big or ModelScript.ZOMBIE_LOOKS[String(z.name).hash() % ModelScript.ZOMBIE_LOOKS.size()].get("build", "") == "heavy"
	return (near >= CROWD or big) and randf() < CROWD_FALL


## Someone else's moving vehicle is on them.
func _car_hits() -> bool:
	if in_car:
		return false
	for v in get_tree().get_nodes_in_group("vehicles"):
		if v.driver == 0 or absf(v._est_speed) < RUN_OVER_SPEED or not GEOM.same_level(v.position.y, position.y):
			continue
		var at: Vector3 = v.to_local(global_position)
		var size: Vector3 = v.stats["size"]
		if absf(at.x) < size.x * 0.5 + 0.5 and absf(at.z) < size.z * 0.5 + 0.5:
			return true
	return false


# ---------------------------------------------------------------- eating, drinking, cooking

func _start_use(kind: String, total: float, what: Dictionary) -> void:
	if dead or _fall_t > 0.0 or not _use.is_empty():
		return
	_use = {"kind": kind, "t": 0.0, "total": total, "from": position}
	_use.merge(what)
	if kind in ["eat", "drink"]:
		_world().play_fx.rpc(kind, position)
	if hud:
		hud.toggle_panel(false)  # the percentage shows in the world, and walking off stops it


func stop_use(said: String = "") -> void:
	if _use.is_empty():
		return
	_use = {}
	if hud:
		hud.set_vehicle_text("")
	if said != "":
		toast(said)


func _tick_use(delta: float, input: Vector2) -> void:
	if _use.is_empty():
		return
	# A passenger is carried along: only their own stick stops them.
	if input.length() > 0.3 or not in_car and position.distance_to(_use["from"]) > 0.5:
		stop_use("You stopped")
		return
	_use["t"] += delta
	var doing: String = "Repairing" if _use.has("mend") else "Barricading" if _use.has("board") else "Treating" if _use.has("medicine") or _use.get("wound") is Dictionary and _use["wound"]["type"] == "fracture" else "Bandaging" if _use.has("wound") else {"eat": "Eating", "drink": "Drinking", "craft": "Crafting", "cook": "Cooking"}[_use["kind"]]
	if doing == "Cooking":
		var nth := int(_use.get("nth", 1))
		var of := nth + int(_use.get("more", 0))
		if of > 1:
			doing = "Cooking %d/%d" % [nth, of]
	hud.set_action(doing, _done_percent(_use["t"], _use["total"]))
	if _use["t"] >= _use["total"]:
		finish_use()


## The ring is full: what was being eaten, drunk or cooked takes effect, if it is still in the bag.
func finish_use() -> void:
	if _use.is_empty():
		return
	var done := _use
	stop_use()
	if done.has("tap"):
		_drink_from_tap()
	elif done.has("make"):
		craft(done["make"])
		if int(done.get("more", 0)) > 0 and can_craft(done["make"]):
			_start_use("craft", done["total"], {"make": done["make"], "more": int(done["more"]) - 1})
	elif done.has("board"):
		_barricade(done["stack"])
	elif done.has("mend"):
		if inv.stacks.any(func(s): return is_same(s, done["mend"])):
			repair_stack(done["mend"])
	elif done.has("cont"):
		_world().use_from_container.rpc_id(1, done["cont"], str(done["stack"]["id"]), float(done["stack"].get("t", 0.0)))
	elif done.has("wound"):
		if wounds.any(func(w): return is_same(w, done["wound"])):  # it may have healed meanwhile
			treat_wound(done["wound"])
	elif done.has("medicine"):
		if _carried(done["stack"]):
			_use_medical(done["stack"], ItemDB.info(done["stack"]["id"]))
	elif done.has("recipe"):
		_cooked(done["recipe"])
		if int(done.get("more", 0)) > 0 and cook_count(done["recipe"]) > 0:
			_start_use("cook", COOK_SECONDS, {"recipe": done["recipe"], "more": int(done["more"]) - 1,
				"nth": int(done.get("nth", 1)) + 1})
	elif inv.stacks.any(func(s): return is_same(s, done["stack"])):
		_eat(done["stack"], ItemDB.info(done["stack"]["id"]))


func _carried(s: Dictionary) -> bool:
	return inv.stacks.any(func(o): return is_same(o, s))


func _use_medical(s: Dictionary, info: Dictionary) -> void:
	if info.get("treat_all", false):
		var any := false
		for wd in wounds:
			if not wd["treated"]:
				wd["treated"] = true
				any = true
		if not any:
			toast("No wounds to treat")
			return
		skills.add_xp("survival", 10.0)
		show_emote("bandage")
		inv.remove_ref(s, 1)
		toast("You treat your wounds")
		return
	if info.get("cure_sick", false):
		var drink := float(info.get("thirst", 0.0))  # rehydration salts also help one who is only thirsty
		if sick <= 0.0 and (drink <= 0.0 or thirst >= 100.0):
			toast("You are not sick")
			return
		toast("Your stomach settles" if sick > 0.0 else "You feel less thirsty")
		sick = 0.0
		thirst = minf(100.0, thirst + drink)
		show_emote("eat")
		inv.remove_ref(s, 1)
		return
	if info.get("cure_infection", false):
		var settles: bool = info.get("cure_sick_too", false) and sick > 0.0
		if not infected and not settles:
			toast("You are not infected")
			return
		show_emote("eat")
		inv.remove_ref(s, 1)
		if settles:
			sick = 0.0
			if not infected:
				toast("Your stomach settles")
				return
		if infection_serious():
			infection_doses += 1
			if infection_doses < INFECTION_SERIOUS_DOSES:
				toast("The infection eases. One more dose is needed.")
				return
		clear_infection()
		toast("The infection clears up")
		return
	var kind: String = info.get("treat", "")
	if kind == "fracture":
		for wd in wounds:
			if wd["type"] == "fracture" and not wd["treated"]:
				treat_wound(wd, not _carried(s))
				return
		toast("No broken bones to splint")
	elif kind == "wound":
		for wd in wounds:
			if wd["type"] != "fracture" and not wd["treated"]:
				if _carried(s):
					start_bandage(wd)
				else:  # out of a storage: the time has passed already
					treat_wound(wd, true)
				return
		toast("No wounds to bandage")


func wear_stack(s: Dictionary) -> void:
	var slot: String = ItemDB.wear_slot(s["id"])
	if slot.is_empty():
		return
	if inv.worn.has(slot) and is_same(inv.worn[slot], s):
		inv.worn.erase(slot)
	else:
		inv.worn[slot] = s
	inv.changed.emit()


func take_off(slot: String) -> void:
	inv.worn.erase(slot)
	inv.changed.emit()


func _facing_spot() -> Vector3:
	var forward := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
	var spot := position + forward * 2.0
	return Vector3(floorf(spot.x) + 0.5, 0.0, floorf(spot.z) + 0.5)


## Nothing is built past a wall or on top of something; says so, and the kit stays in the bag.
func _refuse_no_room(type: String, rot: float) -> bool:
	var spot := _facing_spot()
	if _line_clear(spot) and not _world().place_blocked(type, spot, rot):
		return false
	toast("No room there")
	return true


## Building and planting are ground floor only, and not in a wet paddy; says so when the player is there.
func _refuse_upstairs() -> bool:
	if position.y > 0.1:
		toast("Only on the ground floor")
		return true
	if _world().ground_at(_facing_spot()) == "paddy":
		toast("Not in a wet paddy")
		return true
	return false


func _plant(s: Dictionary) -> void:
	if _refuse_upstairs() or _refuse_no_room("crop", 0.0):
		return
	_world().request_place.rpc_id(1, "crop", _facing_spot(), 0.0, 0,
		{"kind": str(ItemDB.info(s["id"]).get("crop", "potato")), "g0": GameState.abs_hours()})
	inv.remove_ref(s, 1)
	skills.add_xp("survival", 8.0)
	toast("Planted. It takes about 2 days to ripen.")
	hud.toggle_panel(false)


func _use_kit(s: Dictionary, info: Dictionary) -> void:
	var action: String = info.get("action", "")
	if (action == "barricade" or action == "wall" or action == "barrel") and inv.count_of("hammer") <= 0:
		toast("You need a hammer")
		return
	if action != "barricade" and _refuse_upstairs():  # room doors can be barricaded
		return
	var w := _world()
	var carp: int = skills.lvl("crafting")
	match action:
		"barricade":
			var at := _barricade_target()
			if at.is_empty():
				toast("Stand next to a door or a window")
			else:
				_start_use("craft", BARRICADE_SECONDS, {"board": at, "stack": s})
			return
		"wall":
			var forward := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
			var rot := PI * 0.5 if absf(forward.x) > absf(forward.z) else 0.0
			if _refuse_no_room("wall", rot):
				return
			w.request_place.rpc_id(1, "wall", _facing_spot(), rot, 10 * carp, {})
			skills.add_xp("crafting", 12.0)
			toast("Wall built")
		"barrel", "campfire", "generator", "crate", "locker", "workbench":
			if _refuse_no_room(action, 0.0):
				return
			var extra := {}
			if action == "generator":
				extra = {"fuel": 0.0, "on": false}
			elif action == "barrel":
				extra = {"water": 0.0}
			w.request_place.rpc_id(1, action, _facing_spot(), 0.0, 0, extra)
			toast("Placed")
	inv.remove_ref(s, 1)
	hud.toggle_panel(false)


## What a barricade kit would board from here: {"window": id} or {"door": id}, the nearer one; empty when neither is in reach.
func _barricade_target() -> Dictionary:
	var w := _world()
	var door: Node3D = null
	var best := 3.0
	for d in get_tree().get_nodes_in_group("doors"):
		var dist: float = d.global_position.distance_to(global_position)
		if dist < best and d.barricade == 0 and not w.door_gone.has(d.id) and (not d.locked or w.is_indoors(position)) and GEOM.same_level(d.global_position.y, global_position.y) \
				and _line_clear(d.global_position, d):  # no reaching through a wall
			best = dist
			door = d
	var window: Dictionary = w.window_near(self, 2.0)
	if not window.is_empty() and w.window_info(window["id"])["barricade"] == 0 and not w.window_gone.has(window["id"]) \
			and (door == null or position.distance_to(window["at"]) < best):
		return {"window": window["id"]}
	return {"door": door.id} if door != null else {}


## The ring is full: the boards go up, if the hammer, the kit and something to board are all still there.
func _barricade(s: Dictionary) -> void:
	if inv.count_of("hammer") <= 0 or not inv.stacks.any(func(o): return is_same(o, s)):
		return
	var at := _barricade_target()  # someone else may have got there first
	var hp: int = BARRICADE_HP + 8 * skills.lvl("crafting")
	if at.has("window"):
		_world().request_board_window.rpc_id(1, at["window"], hp)
		toast("Window boarded up")
	elif at.has("door"):
		_world().request_barricade.rpc_id(1, at["door"], hp)
		toast("Door barricaded")
	else:
		toast("Stand next to a door or a window")
		return
	skills.add_xp("crafting", 12.0)
	inv.remove_ref(s, 1)


func equip_stack(s: Dictionary) -> void:
	choose_weapon()
	inv.equipped = {} if inv.is_equipped(s) else s
	var st := weapon_stats()  # a long gun takes a moment to bring up, less on a sling
	if st["class"] in Combat.LONG_GUNS:
		var slung: bool = ItemDB.mods_of(int(inv.equipped["dur"])) & Combat.SLING
		_attack_cd = maxf(_attack_cd, Combat.SLING_SECONDS if slung else Combat.DRAW_SECONDS)
	inv.changed.emit()


func drop_stack(s: Dictionary) -> void:
	var forward := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
	var at := position + forward * 0.9
	if not _line_clear(at):
		at = position  # not through the wall, where it could not be picked up again
	var id: String = str(s["id"])
	var count := int(s["count"])
	var dur := int(s["dur"])
	var t := float(s.get("t", 0.0))
	inv.remove_ref(s, count)
	report_state()  # first, on the same channel: an app killed now cannot leave the item in both places
	_world().request_drop.rpc_id(1, id, count, dur, at, t)


## True if a station ("workbench") is within reach. "" (no station needed) is always true.
func has_station(station: String) -> bool:
	if station.is_empty():
		return true
	for n in get_tree().get_nodes_in_group("station_" + station):
		if n.global_position.distance_to(global_position) <= ItemDB.STATION_RANGE \
				and GEOM.same_level(n.global_position.y, global_position.y):
			return true
	return false


## What this character needs of each material for a recipe: the profession's saving, to the nearest
## whole number and never below one.
func recipe_ins(r: Dictionary) -> Dictionary:
	var out := {}
	for id in r["ins"]:
		out[id] = maxi(1, roundi(int(r["ins"][id]) * _mod("material_cost")))
	return out


func can_craft(r: Dictionary) -> bool:
	if not has_station(str(r.get("station", ""))):
		return false
	var ins := recipe_ins(r)
	for id in ins:
		if inv.count_of(id) < int(ins[id]):
			return false
	for sk in r.get("skill", {}):
		if skills.lvl(sk) < int(r["skill"][sk]):
			return false
	var tool: String = r["tool"]
	return tool.is_empty() or inv.count_of(tool) > 0


func craft(r: Dictionary) -> void:
	if not can_craft(r):
		return
	var ins := recipe_ins(r)
	for id in ins:
		inv.remove(id, int(ins[id]))
	var added: int = inv.add(r["out"], int(r["count"]))
	if added < int(r["count"]):
		_world().request_drop.rpc_id(1, r["out"], int(r["count"]) - added, 0, position)
	if r.has("xp"):
		skills.add_xp(r["xp"], 8.0)
	Sfx.play("craft")
	toast("Crafted " + ItemDB.item_name(r["out"]))


## Makes one once the percentage is full, as eating does. Asked again meanwhile, one more follows it.
func start_craft(r: Dictionary) -> void:
	if not can_craft(r):
		return
	if _use.get("make", {}) == r:
		_use["more"] = int(_use.get("more", 0)) + 1
		return
	_start_use("craft", float(r.get("seconds", Anim.seconds("craft"))), {"make": r})


## Repairs once the percentage is full, as crafting does.
func start_repair(s: Dictionary) -> void:
	if ItemDB.can_repair(str(s["id"]), int(s["dur"])) and inv.count_of("repair_kit") > 0:
		_start_use("craft", Anim.seconds("craft"), {"mend": s})


## Repairs a damaged weapon or piece of clothing with one repair kit. It gets a little less repairable each time.
func repair_stack(s: Dictionary) -> void:
	var id := str(s["id"])
	if not ItemDB.can_repair(id, int(s["dur"])):
		toast("Nothing more to repair on the %s" % ItemDB.item_name(id))
		return
	if inv.count_of("repair_kit") <= 0:
		toast("You need a repair kit")
		return
	inv.remove("repair_kit", 1)
	s["dur"] = ItemDB.repaired(id, int(s["dur"]), skills.lvl("crafting"))
	skills.add_xp("crafting", 6.0)
	Sfx.play("craft")
	toast("Repaired %s: %d / %d" % [ItemDB.item_name(id), ItemDB.dur_now(int(s["dur"])), ItemDB.dur_max(id, int(s["dur"]))])
	inv.changed.emit()


## How many times `r` could be cooked with what is in the bag.
func cook_count(r: Dictionary) -> int:
	return inv.count_of(r["in"])


## Cook one item at the campfire/stove the HUD opened. Asked again while it cooks, one more follows it, up to what
## is in the bag: they cook one after another until done, or until they move.
func cook(r: Dictionary) -> void:
	if cook_count(r) <= 0:
		return
	if _use.get("recipe", {}) == r:
		if 1 + int(_use.get("more", 0)) < cook_count(r):
			_use["more"] = int(_use.get("more", 0)) + 1
		return
	_start_use("cook", COOK_SECONDS, {"recipe": r})


func _cooked(r: Dictionary) -> void:
	if cook_count(r) <= 0:
		return
	inv.remove(r["in"], 1)
	var added: int = inv.add(r["out"], 1)
	if added < 1:
		_world().request_drop.rpc_id(1, r["out"], 1, 0, position)
	skills.add_xp("survival", 8.0)
	Sfx.play("craft")
	toast("Cooked " + ItemDB.item_name(r["out"]))


# ---------------------------------------------------------------- saving

func to_save() -> Dictionary:
	var wl: Array = []
	for wd in wounds:
		wl.append({"part": wd["part"], "type": wd["type"], "treated": wd["treated"],
			"age": wd["age"], "heal": wd["heal"], "stopped": wd.get("stopped", false), "need": wd.get("need", 1)})
	var at := position
	var car: Node3D = driving if driving else riding
	if car != null:  # saved standing beside it: on loading they are on foot
		at = _exit_spot(car, -1.0 if (car.stats["seat_pos"][seat_idx] as Vector3).x <= 0.0 else 1.0)
	return {
		"fall_t": _fall_t, "pos": [at.x, at.y, at.z], "health": health, "hunger": hunger,
		"thirst": thirst, "fatigue": fatigue, "infected": infected, "sick": sick, "tap_day": tap_day, "tap_uses": tap_uses,
		"infection_t": infection_t, "infection_doses": infection_doses, "infected_part": infected_part,
		"infected_from": infected_from,
		"dead": dead, "created": created, "profession": profession, "look": look_base,
		"skills": skills.to_save(), "wounds": wl, "inv": inv.to_save(),
	}


func load_save(d: Dictionary) -> void:
	var was_dead := bool(d.get("dead", false))  # then they stay at the spawn point the host chose
	if not was_dead:
		var p: Array = d.get("pos", [0, 0, 0])
		position = Vector3(float(p[0]), clampf(float(p[1]), 0.0, 2.0 * GEOM.STOREY), float(p[2]))
	var start: Array = d.get("start", [])  # where the host says this survivor first started
	_footing_start = Vector3(float(start[0]), float(start[1]), float(start[2])) if start.size() == 3 else Vector3.INF
	_footing_due = true  # the map may have changed since: never in a wall (_check_footing)
	health = float(d.get("health", 100.0))
	hunger = float(d.get("hunger", 100.0))
	thirst = float(d.get("thirst", 100.0))
	fatigue = float(d.get("fatigue", 100.0))
	infected = bool(d.get("infected", false))
	infection_t = float(d.get("infection_t", 0.0)) if infected else 0.0  # an older save: early stage
	infection_doses = int(d.get("infection_doses", 0)) if infected else 0
	sick = float(d.get("sick", 0.0))
	_fall_t = 0.0 if was_dead else float(d.get("fall_t", 0.0))
	tap_day = int(d.get("tap_day", 0))
	tap_uses = int(d.get("tap_uses", 0))
	profession = str(d.get("profession", ""))
	look_base = CharData.sanitize(d.get("look", {}))
	skills.load_save(d.get("skills", {}))
	wounds = []
	for wd in d.get("wounds", []):
		wounds.append({"part": str(wd["part"]), "type": str(wd["type"]), "treated": bool(wd["treated"]),
			"age": float(wd["age"]), "heal": float(wd["heal"]), "stopped": bool(wd.get("stopped", false)),
			"need": maxi(1, int(wd.get("need", 1)))})
	infected_part = _bitten_part(str(d.get("infected_part", ""))) if infected else ""
	infected_from = "scratch" if infected and str(d.get("infected_from", "")) == "scratch" else "bite"
	inv.load_save(d.get("inv", {}))
	created = bool(d.get("created", not profession.is_empty()))
	_apply_modifiers()
	_update_look()
	if was_dead and _world().starts_dead:  # permadeath: stay down
		dead = true
		health = 0.0
		hud.show_death()
	elif was_dead:
		wake_up()
		report_state()


## Once the chunk round a loaded or woken survivor stands: moved out of a wall or off a floor that is gone.
func _check_footing() -> void:
	if driving or riding or not _world().chunk_ready(_world().MAP.chunk_of(position)):
		return
	var at: Vector3 = Settle.footing(_world(), position, _footing_start)
	_footing_due = at != position and at == _footing_start  # moved to the start point: look again there
	if _footing_due:
		_footing_start = Vector3.INF
	if at != position:
		position = at
		report_state()


## The infected part of a save. One made before parts were remembered: the part of a bite still there, else torso.
func _bitten_part(saved: String) -> String:
	if PART_SLOTS.has(saved):
		return saved
	for wd in wounds:
		if wd["type"] == "bite" and PART_SLOTS.has(wd["part"]):
			return wd["part"]
	return "torso"


## Never while dead: the host keeps what request_death stored.
func report_state() -> void:
	if is_multiplayer_authority() and not dead:
		_world().report_state.rpc_id(1, to_save())
		_world().remember_world()


## The bag changed: tell the host soon, so that a connection that just drops loses next to nothing.
func _report_soon() -> void:
	_report_t = minf(_report_t, 1.0)
