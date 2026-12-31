extends "res://tools/mockup_today.gd"
## Mock-up 6: animations and effects (docs/superpowers/specs/2026-12-31-animations-design.md), on the game's own
## character, zombie and weapon models. Not used by the game. Needs a window.
## Watch:        godot --path . --script res://tools/mockup_animations.gd
##               (Space pauses, S slow motion, B blood off / reduced / full, Left and Right turn, Esc quits)
## Video: godot --path . --resolution 1280x480 --write-movie build/actions.avi --fixed-fps 30 --script res://tools/mockup_animations.gd -- --video
## Frame strips: godot --path . --script res://tools/mockup_animations.gd -- --strips

const FRAMES := 6
const HIP := 0.86
const ELBOW := 0.30  # m below the shoulder
const KNEE := 0.43  # m below the hip
const SIDE := 1.15  # turn from the camera that shows a move from the side
const WEAPONS := preload("res://scripts/weapon_models.gd")
const BLOOD_NAMES := ["off", "reduced", "full"]

var blood := 1  # reduced, as the spec proposes
var turned := 0.0

## [sheet, id, name, note, seconds, {who, weapon, turn, z, frames}]
var actions := [
	["a_movement", "idle", "Idle", "breathing, small sway", 3.0, {}],
	["a_movement", "walk_now", "Walk (today)", "stiff limbs, what the game does now", 1.2, {}],
	["a_movement", "walk", "Walk", "knees and elbows bend", 1.2, {}],
	["a_movement", "run", "Run", "lean, long stride", 0.7, {}],
	["a_movement", "sneak", "Sneak", "low crouch, slow", 1.8, {}],
	["a_movement", "limp", "Hurt limp", "bad leg stays straight, hand on it", 1.7, {}],
	["a_movement", "death", "Death", "knees give, falls back", 2.4, {"z": 0.55, "frames": [0.0, 0.15, 0.28, 0.4, 0.55, 0.9]}],
	["b_weapons", "blunt", "Melee swing, blunt", "bat: high wind-up, across the body", 1.1, {"weapon": "bat", "frames": [0.0, 0.25, 0.38, 0.47, 0.55, 0.85]}],
	["b_weapons", "blade", "Melee swing, blade", "bolo: short fast slash", 0.9, {"weapon": "bolo", "frames": [0.0, 0.22, 0.34, 0.44, 0.55, 0.85]}],
	["b_weapons", "thrust", "Spear thrust", "sibat: pull back, drive in", 1.2, {"weapon": "sibat", "frames": [0.0, 0.28, 0.45, 0.52, 0.65, 0.9]}],
	["b_weapons", "sling", "Slingshot draw", "tirador: aim, draw, loose", 1.8, {"weapon": "tirador", "frames": [0.0, 0.2, 0.45, 0.62, 0.72, 0.9]}],
	["b_weapons", "recoil", "Gun recoil", "pistol: kick, muzzle climbs", 0.9, {"weapon": "pistol", "frames": [0.0, 0.3, 0.34, 0.42, 0.55, 0.8]}],
	["b_weapons", "reload", "Reload", "old magazine drops, new from the belt", 2.2, {"weapon": "pistol"}],
	["b_weapons", "shove", "Shove", "both palms", 0.9, {}],
	["b_weapons", "stomp", "Stomp", "on a downed zombie", 1.0, {}],
	["c_actions", "eat", "Eat", "hand to mouth, no item, ring fills", 1.6, {"turn": 0.7}],
	["c_actions", "drink", "Drink", "hand to mouth, head back a little, ring fills", 2.2, {"turn": 0.7}],
	["c_actions", "craft", "Craft", "kneels, hands mould, ring fills", 1.6, {"turn": 0.7}],
	["c_actions", "bandage", "Bandage", "kneels, hands wrap, ring fills", 1.6, {"turn": 0.7}],
	["c_actions", "window", "Climb through window", "hands on sill, leg over", 2.6, {"turn": 1.0}],
	["c_actions", "pry", "Pry a door", "crowbar: heave, heave, it gives", 2.6, {"weapon": "crowbar", "turn": 2.1, "z": -0.2}],
	["d_zombies", "zwalk", "Zombie walk", "dragging, head loll", 1.8, {"who": "zombie"}],
	["d_zombies", "lunge", "Lunge and bite", "rears back, throws itself in", 1.4, {"who": "zombie", "frames": [0.0, 0.25, 0.42, 0.52, 0.65, 0.9]}],
	["d_zombies", "stagger", "Stagger", "hit: knocked back, catches itself", 1.2, {"who": "zombie", "frames": [0.0, 0.12, 0.25, 0.42, 0.65, 0.9]}],
	["d_zombies", "fall", "Fall", "goes down on its back", 1.8, {"who": "zombie", "z": 0.55, "frames": [0.0, 0.14, 0.28, 0.4, 0.5, 0.9]}],
	["d_zombies", "getup", "Get up", "sits, rolls to knees, stands", 2.8, {"who": "zombie", "z": 0.6}],
	["d_zombies", "crawl", "Crawl", "leg lost, drags itself", 1.8, {"who": "zombie", "z": 0.0}],
	["d_zombies", "grab", "Grabbed and bitten", "player struggles, zombie holds on", 1.2, {"turn": 1.25}],
	["e_effects", "flash", "Muzzle flash and tracer", "two frames of light, then smoke", 0.9, {"weapon": "pistol", "frames": [0.0, 0.31, 0.36, 0.45, 0.6, 0.85]}],
	["e_effects", "hit", "Blood hit and stain", "shown at the chosen blood level", 1.4, {"who": "zombie", "frames": [0.0, 0.3, 0.36, 0.46, 0.6, 0.9]}],
	["e_effects", "headshot", "Headshot burst", "full blood only; less when reduced", 1.6, {"who": "zombie", "z": 0.3, "frames": [0.0, 0.2, 0.26, 0.36, 0.55, 0.9]}],
	["e_effects", "dust", "Running dust", "grey-brown puffs at the feet", 0.7, {}],
	["e_effects", "impact", "Wall impact", "chips and plaster dust", 1.0, {"turn": 1.15, "z": -0.75, "weapon": "pistol"}],
	["e_effects", "rain", "Rain splashes", "streaks and rings", 1.0, {}],
]


func build() -> void:
	if "--strips" in OS.get_cmdline_user_args():
		await _strips()
	else:
		await _live()


# ---------------------------------------------------------------- the two views

func _live() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.title = "Dead Hours animation mock-up: Space pause, S slow, B blood, Left/Right turn, Esc quit"
	var video := "--video" in OS.get_cmdline_user_args()  # eat, drink, craft, bandage for 8 s, on a fixed clock
	if not video:
		root.mode = Window.MODE_MAXIMIZED
	else:
		root.size = Vector2i(1280, 720)
	var grid := GridContainer.new()
	grid.columns = 2 if video else 7
	grid.theme = UI.theme()
	grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 2)
	root.add_child(grid)
	var cells := []
	for a in actions:
		if video and a[1] not in ["eat", "drink", "craft", "bandage"]:
			continue
		var holder := SubViewportContainer.new()
		holder.stretch = true
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
		grid.add_child(holder)
		var vp := _floor_stage(Vector2i(640, 360) if video else Vector2i(260, 220), 2.3)
		vp.get_parent().remove_child(vp)
		holder.add_child(vp)
		cells.append(_cell(a, spot(vp, 0, 1)))
		var tag: Label = UI.label(a[2], 17, UI.YELLOW, true)
		tag.position = Vector2(4, 2)
		tag.add_theme_color_override("font_outline_color", Color.BLACK)
		tag.add_theme_constant_override("outline_size", 4)
		holder.add_child(tag)
	var clock := 0.0
	var last := Time.get_ticks_msec()
	var held := {}
	var frame := 0
	while not video or frame < 240:
		frame += 1
		await process_frame
		var now := Time.get_ticks_msec()
		var speed := 1.0
		for key in [KEY_SPACE, KEY_S, KEY_B, KEY_ESCAPE]:
			var down := Input.is_physical_key_pressed(key)
			if down and not held.get(key, false):
				if key == KEY_SPACE:
					held["pause"] = not held.get("pause", false)
				elif key == KEY_S:
					held["slow"] = not held.get("slow", false)
				elif key == KEY_B:
					blood = (blood + 1) % 3
					root.title = "Blood: " + BLOOD_NAMES[blood]
				else:
					return
			held[key] = down
		if held.get("slow", false):
			speed = 0.25
		if held.get("pause", false):
			speed = 0.0
		turned += (float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT))) * (now - last) * 0.002
		clock += 1.0 / 30.0 if video else (now - last) * 0.001 * speed
		last = now
		for c in cells:
			_show(c, fmod(clock / c.seconds, 1.0))


func _strips() -> void:
	var sheets := {
		"a_movement": "6A. MOVEMENT", "b_weapons": "6B. WEAPONS AND COMBAT", "c_actions": "6C. ACTIONS",
		"d_zombies": "6D. ZOMBIES", "e_effects": "6E. EFFECTS",
	}
	for sheet in sheets:
		begin(sheets[sheet], "Mock-up only. Frames run left to right. The game's own models; elbows and knees are cut in here for the mock-up.")
		for a in actions:
			if a[0] != sheet:
				continue
			_row(a, a[2], a[3], blood)
		if sheet == "e_effects":
			var hit: Array = actions.filter(func(x): return x[1] == "hit")[0]
			for level in 3:
				_row(hit, "Blood: " + BLOOD_NAMES[level], "same hit at each setting", level, 0.46 if level == 0 else -1.0)
		await finish("6_animations_%s.png" % sheet)
		page_vp.queue_free()
		for vp in stages:
			vp.queue_free()
		stages.clear()
		await process_frame


func _row(a: Array, title: String, note: String, level: int, _only := -1.0) -> void:
	var line: HBoxContainer = UI.hbox(10)
	page.add_child(line)
	var text: VBoxContainer = UI.vbox(4)
	text.custom_minimum_size.x = 320
	line.add_child(text)
	text.add_child(UI.wrapped(title, 34, UI.YELLOW))
	text.add_child(UI.wrapped(note, 24, UI.DIM))
	var vp := _floor_stage(Vector2i(2010, 390), 2.3)
	stages.append(vp)
	var pic := TextureRect.new()
	pic.texture = vp.get_texture()
	line.add_child(pic)
	var frames: Array = a[5].get("frames", [])
	var was := blood
	blood = level
	for i in FRAMES:
		var t: float = frames[i] if not frames.is_empty() else float(i) / FRAMES
		var h := spot(vp, i, FRAMES)
		_show(_cell(a, h), t)
		var n := Label3D.new()
		n.text = str(i + 1)
		n.font_size = 48
		n.pixel_size = 0.003
		n.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		n.no_depth_test = true
		n.modulate = Color("#cfc9b4")
		h.add_child(n)
		n.position = Vector3(-0.75, 1.95, 0).rotated(Vector3.UP, -h.rotation.y + YAW)
	blood = was


## A stage with stained, littered concrete underfoot.
func _floor_stage(size: Vector2i, cam: float) -> SubViewport:
	var vp := stage(size, cam, Vector3(0, 0.9, 0), false, false)
	var floor_mesh := bx(vp, Vector3(60, 0.02, 60), Vector3(0, -0.012, 0), Color("#57564f"))
	var mat: StandardMaterial3D = floor_mesh.material_override
	mat.albedo_texture = Grit.grime()
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * 0.7
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 90:
		var at := Vector3(rng.randf_range(-7, 7), 0.003, 0).rotated(Vector3.UP, YAW) + Vector3(rng.randf_range(-2, 2), 0, rng.randf_range(-2, 2))
		bx(vp, Vector3(rng.randf_range(0.02, 0.1), 0.004, rng.randf_range(0.02, 0.07)), at,
			[Color("#35332d"), Color("#6b665a"), Color("#4a3b2c")][i % 3], Vector3(0, rng.randf() * TAU, 0))
	return vp


# ---------------------------------------------------------------- a figure

class Cell:
	var id: String
	var seconds: float
	var turn: float
	var z: float
	var weapon: String
	var holder: Node3D
	var rig: Dictionary
	var other: Dictionary  # the second figure of a two body move
	var fx: Node3D
	var props: Node3D


func _cell(a: Array, at: Node3D) -> Cell:
	var c := Cell.new()
	var o: Dictionary = a[5]
	c.id = a[1]
	c.seconds = a[4]
	c.turn = o.get("turn", SIDE)
	c.z = o.get("z", 0.0)
	c.weapon = o.get("weapon", "")
	c.holder = at
	var dead: bool = o.get("who", "") == "zombie"
	c.rig = _figure(at, dead, c.id != "walk_now")
	if c.weapon != "":
		c.rig.m.hold(c.weapon)
		var grip: Node3D = c.rig.m._held_node
		var left := c.weapon == "tirador"
		var fore: Node3D = c.rig.el if left else c.rig.er
		grip.get_parent().remove_child(grip)
		fore.add_child(grip)
		grip.position.y += ELBOW
		c.rig.grip = grip
	if c.id == "grab":
		c.other = _figure(at, true, true)
	c.props = Node3D.new()
	at.add_child(c.props)
	c.fx = Node3D.new()
	at.add_child(c.fx)
	_props(c)
	return c


func _figure(at: Node3D, dead: bool, jointed: bool) -> Dictionary:
	var m: Node3D
	if dead:
		m = zombie(at, {}, "zombie3")
	else:
		m = person(at, {"top": "#5d6b52", "legs": "#35384f", "shoes": "boots", "top_style": "tshirt"})
	var rig := {"m": m, "base": {}, "dead": dead, "grip": null}
	for n in [m._torso, m._head, m._arm_l, m._arm_r, m._leg_l, m._leg_r]:
		rig.base[n] = n.transform
	if jointed:
		rig.el = _joint(m._arm_meshes[0], ELBOW)
		rig.er = _joint(m._arm_meshes[1], ELBOW)
		rig.kl = _joint(m._leg_meshes[0], KNEE)
		rig.kr = _joint(m._leg_meshes[1], KNEE)
	return rig


## Cuts a limb mesh across at `down` metres below its pivot and hangs the lower half from a new joint there.
func _joint(upper: MeshInstance3D, down: float) -> Node3D:
	var whole: ArrayMesh = upper.mesh
	var halves := [SurfaceTool.new(), SurfaceTool.new()]
	for st in halves:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := Color(0, 0, 0, 0)
	var rim_at := Vector3.ZERO
	var rim_n := 0
	var low := Vector3.ZERO
	var high := Vector3.ZERO
	for s in whole.get_surface_count():
		var arr := whole.surface_get_arrays(s)
		var pts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var col: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var idx = arr[Mesh.ARRAY_INDEX]
		var count: int = idx.size() if idx != null and idx.size() > 0 else pts.size()
		for i in range(0, count, 3):
			var tri := []
			for k in 3:
				var v: int = idx[i + k] if idx != null and idx.size() > 0 else i + k
				tri.append([pts[v], nrm[v], col[v]])
			for half in 2:
				var sign_ := 1.0 if half == 0 else -1.0
				var poly := []
				for k in 3:
					var p: Array = tri[k]
					var q: Array = tri[(k + 1) % 3]
					var dp: float = (p[0].y + down) * sign_
					var dq: float = (q[0].y + down) * sign_
					if dp >= 0.0:
						poly.append(p)
					if (dp >= 0.0) != (dq >= 0.0):
						var f := dp / (dp - dq)
						var cut := [p[0].lerp(q[0], f), p[1].lerp(q[1], f).normalized(), p[2].lerp(q[2], f)]
						poly.append(cut)
						if half == 0:
							rim += cut[2]
							rim_at += cut[0]
							low = low.min(cut[0] - Vector3(0, cut[0].y, 0)) if rim_n > 0 else cut[0]
							high = high.max(cut[0]) if rim_n > 0 else cut[0]
							rim_n += 1
				for k in range(1, poly.size() - 1):
					for p in [poly[0], poly[k], poly[k + 1]]:
						halves[half].set_color(p[2])
						halves[half].set_normal(p[1])
						halves[half].add_vertex(p[0])
	upper.mesh = halves[0].commit()
	var joint := Node3D.new()
	upper.get_parent().add_child(joint)
	joint.position = Vector3(0, -down, 0)
	var lower := MeshInstance3D.new()
	lower.mesh = halves[1].commit()
	lower.material_override = upper.material_override
	lower.position = Vector3(0, down, 0)
	joint.add_child(lower)
	if rim_n > 0:  # a knuckle that fills the gap when bent
		var mid := rim_at / rim_n
		var knob := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = clampf((high.x - low.x) * 0.44, 0.025, 0.08)
		sphere.height = sphere.radius * 2.0
		sphere.radial_segments = 6
		sphere.rings = 3
		knob.mesh = sphere
		var mat: StandardMaterial3D = upper.material_override.duplicate()
		mat.vertex_color_use_as_albedo = false
		mat.albedo_color = Color(rim / rim_n, 1.0)
		knob.material_override = mat
		knob.position = Vector3(mid.x, 0, mid.z)
		joint.add_child(knob)
	return joint


## Sets a figure to `p`. Angles in rad. al, ar: arm forward is negative. el, er: elbow, negative bends.
## ol, or: arm out to the side. hl, hr: leg forward is negative. kl, kr: knee, positive bends.
## lean: forward positive. twist: shoulders. head, roll: head nod and tilt. pitch, tip: whole body, forward
## positive and sideways. x, y, z: moved. wpn: the weapon's own angle (blade 0 up, 1.57 ahead; gun 0 level).
func _pose(rig: Dictionary, p: Dictionary, at := Vector3.ZERO) -> void:
	var m: Node3D = rig.m
	var jointed: bool = rig.has("el")
	var hl: float = p.get("hl", 0.0)
	var hr: float = p.get("hr", 0.0)
	var kl: float = p.get("kl", 0.0)
	var kr: float = p.get("kr", 0.0)
	var drop := 0.0
	if p.get("plant", true) and jointed:
		var low_l := KNEE * cos(hl) + (HIP - KNEE) * cos(hl + kl)
		var low_r := KNEE * cos(hr) + (HIP - KNEE) * cos(hr + kr)
		drop = HIP - maxf(low_l, low_r)
	m.position = at + Vector3(p.get("x", 0.0), p.get("y", 0.0), p.get("z", 0.0))
	m.rotation = Vector3(p.get("pitch", 0.0), p.get("face", 0.0), p.get("tip", 0.0))
	var up := Basis(Vector3.UP, p.get("twist", 0.0)) * Basis(Vector3.RIGHT, p.get("lean", 0.0))
	var pivot := Vector3(0, HIP, 0)
	var sink := Vector3(0, -drop, 0)
	for n in [m._torso, m._head, m._arm_l, m._arm_r]:
		var b: Transform3D = rig.base[n]
		var own := Basis.IDENTITY.scaled(b.basis.get_scale())
		if n == m._head:
			own = Basis.from_euler(Vector3(p.get("head", 0.0), p.get("look", 0.0), p.get("roll", 0.0))) * own
		elif n == m._arm_l:
			own = Basis.from_euler(Vector3(p.get("al", 0.0), 0.0, -float(p.get("ol", 0.04)))) * own
		elif n == m._arm_r:
			own = Basis.from_euler(Vector3(p.get("ar", 0.0), 0.0, p.get("or", 0.04))) * own
		n.transform = Transform3D(up * own, pivot + up * (b.origin - pivot) + sink)
	for pair in [[m._leg_l, hl], [m._leg_r, hr]]:
		var b: Transform3D = rig.base[pair[0]]
		pair[0].transform = Transform3D(Basis(Vector3.RIGHT, pair[1]) * Basis.IDENTITY.scaled(b.basis.get_scale()), b.origin + sink)
	if jointed:
		rig.el.rotation.x = p.get("el", -0.15)
		rig.er.rotation.x = p.get("er", -0.15)
		rig.er.rotation.z = p.get("erz", 0.0)  # negative brings the hand in toward the face
		rig.kl.rotation.x = kl
		rig.kr.rotation.x = kr
	if rig.grip != null:
		var left: bool = rig.grip.get_parent() == rig.el
		var arm: float = float(p.get("al" if left else "ar", 0.0)) + float(p.get("el" if left else "er", -0.15)) + float(p.get("lean", 0.0))
		rig.grip.rotation.x = float(p.get("wpn", 0.0)) - arm


## Blends between keys [time, pose]. A value missing from a key counts as its default.
func _keys(t: float, keys: Array) -> Dictionary:
	var i := 0
	while i < keys.size() - 2 and t >= keys[i + 1][0]:
		i += 1
	var a: Array = keys[i]
	var b: Array = keys[i + 1]
	var f := smoothstep(0.0, 1.0, clampf((t - a[0]) / (b[0] - a[0]), 0.0, 1.0))
	var out := {}
	for k in a[1].keys() + b[1].keys():
		var base: Variant = {"el": -0.15, "er": -0.15, "ol": 0.04, "or": 0.04, "plant": true}.get(k, 0.0)
		var from: Variant = a[1].get(k, base)
		var to: Variant = b[1].get(k, base)
		out[k] = from if from is bool else lerpf(from, to, f)
	return out


## A walk cycle: `reach` of the legs, `knee` bend of the leg coming forward, `arms` swing.
func _gait_pose(t: float, reach: float, knee: float, arms: float, lean: float, crouch: float, elbow: float) -> Dictionary:
	var s := sin(t * TAU)
	var co := cos(t * TAU)
	return {"hl": s * reach - crouch, "hr": -s * reach - crouch,
		"kl": crouch * 2.0 + maxf(0.0, -co) * knee, "kr": crouch * 2.0 + maxf(0.0, co) * knee,
		"al": -s * arms, "ar": s * arms, "el": elbow - maxf(0.0, s) * arms * 0.5, "er": elbow - maxf(0.0, -s) * arms * 0.5,
		"lean": lean, "twist": s * 0.08}


# ---------------------------------------------------------------- the moves

func _show(c: Cell, t: float) -> void:
	c.holder.rotation.y = YAW + c.turn + turned
	for n in c.fx.get_children():
		n.free()
	var at := Vector3(0, 0, c.z)
	var p := {}
	var wave := sin(t * TAU)
	match c.id:
		"idle":
			p = {"lean": 0.02 + wave * 0.015, "al": wave * 0.04, "ar": -wave * 0.04, "ol": 0.07 + wave * 0.02, "or": 0.07 + wave * 0.02, "head": wave * 0.04, "look": sin(t * TAU) * 0.2}
		"walk_now":
			p = {"hl": wave * 0.35, "hr": -wave * 0.35, "al": -wave * 0.28, "ar": wave * 0.28, "el": 0.0, "er": 0.0}
		"walk":
			p = _gait_pose(t, 0.42, 0.8, 0.4, 0.06, 0.03, -0.2)
		"run", "dust":
			p = _gait_pose(t, 0.8, 1.5, 0.9, 0.3, 0.12, -1.3)
			p["y"] = absf(cos(t * TAU)) * 0.05
		"sneak":
			p = _gait_pose(t, 0.3, 0.6, 0.15, 0.55, 0.6, -0.9)
			p["al"] -= 0.55
			p["ar"] -= 0.55
			p["head"] = -0.4
		"limp":
			p = _gait_pose(pow(t, 0.7), 0.3, 0.6, 0.2, 0.22, 0.04, -0.2)
			p["hr"] = float(p["hr"]) * 0.45 - 0.05
			p["kr"] = 0.05
			p["ar"] = -0.45
			p["er"] = -0.5
			p["tip"] = maxf(0.0, -wave) * 0.16
			p["roll"] = maxf(0.0, -wave) * -0.15
		"death":
			p = _keys(t, [[0.0, {}], [0.15, {"lean": -0.2, "head": -0.4, "al": -0.5, "ar": -0.3, "ol": 0.5, "or": 0.6}],
				[0.32, {"hl": -0.8, "kl": 1.6, "hr": -0.6, "kr": 1.3, "lean": 0.35, "head": 0.5, "ol": 0.3, "or": 0.3}],
				[0.55, {"pitch": -1.5, "y": 0.17, "z": -0.1, "hl": -0.15, "kl": 0.35, "hr": 0.0, "plant": false, "ol": 1.0, "or": 1.3, "al": -0.3, "roll": 0.5}],
				[1.0, {"pitch": -1.57, "y": 0.15, "z": -0.1, "hl": -0.1, "kl": 0.25, "plant": false, "ol": 0.9, "or": 1.35, "al": -0.2, "roll": 0.65}]])
		"blunt":
			var ready := {"ar": -0.5, "er": -1.2, "al": -0.3, "el": -1.0, "wpn": 0.5, "hl": -0.25, "kl": 0.25, "hr": 0.2, "kr": 0.15}
			p = _keys(t, [[0.0, ready],
				[0.34, {"ar": -2.5, "er": -1.1, "al": -2.1, "el": -1.2, "or": -0.2, "wpn": -1.3, "twist": 0.6, "lean": -0.15, "hl": -0.25, "kl": 0.3, "hr": 0.25, "kr": 0.3}],
				[0.5, {"ar": -0.8, "er": -0.1, "al": -0.9, "el": -0.5, "or": -0.35, "wpn": 2.3, "twist": -0.55, "lean": 0.4, "hl": -0.55, "kl": 0.6, "hr": 0.4, "kr": 0.1}],
				[0.66, {"ar": -0.3, "er": -0.4, "al": -0.4, "el": -0.7, "or": -0.45, "wpn": 2.8, "twist": -0.7, "lean": 0.35, "hl": -0.5, "kl": 0.55, "hr": 0.35, "kr": 0.1}],
				[1.0, ready]])
		"blade":
			var ready := {"ar": -0.6, "er": -1.1, "al": -0.4, "el": -1.3, "wpn": 0.9, "hl": -0.3, "kl": 0.35, "hr": 0.25, "kr": 0.2}
			p = _keys(t, [[0.0, ready],
				[0.3, {"ar": -1.9, "er": -1.7, "or": 0.5, "al": -0.8, "el": -1.3, "wpn": -0.6, "twist": 0.45, "hl": -0.3, "kl": 0.35, "hr": 0.25, "kr": 0.2}],
				[0.46, {"ar": -1.15, "er": -0.1, "or": -0.5, "al": -0.2, "el": -1.3, "wpn": 2.0, "twist": -0.5, "lean": 0.25, "hl": -0.45, "kl": 0.5, "hr": 0.35, "kr": 0.15}],
				[0.62, {"ar": -0.5, "er": -0.5, "or": -0.5, "al": -0.2, "el": -1.3, "wpn": 2.6, "twist": -0.55, "lean": 0.2, "hl": -0.4, "kl": 0.45, "hr": 0.3, "kr": 0.15}],
				[1.0, ready]])
		"thrust":
			var ready := {"ar": 0.25, "er": -1.5, "al": -1.25, "el": -0.45, "ol": -0.35, "wpn": 1.57, "hl": -0.4, "kl": 0.4, "hr": 0.3, "kr": 0.25, "twist": 0.4}
			p = _keys(t, [[0.0, ready],
				[0.34, {"ar": 0.8, "er": -1.7, "al": -0.9, "el": -1.1, "ol": -0.35, "wpn": 1.55, "twist": 0.7, "lean": -0.08, "hl": -0.2, "kl": 0.25, "hr": 0.25, "kr": 0.5}],
				[0.5, {"ar": -1.35, "er": -0.1, "al": -1.55, "el": -0.05, "ol": -0.3, "wpn": 1.62, "twist": -0.15, "lean": 0.45, "hl": -0.9, "kl": 0.9, "hr": 0.6, "kr": 0.05, "z": 0.12}],
				[0.66, {"ar": -1.35, "er": -0.1, "al": -1.55, "el": -0.05, "ol": -0.3, "wpn": 1.62, "twist": -0.15, "lean": 0.4, "hl": -0.85, "kl": 0.85, "hr": 0.6, "kr": 0.05, "z": 0.1}],
				[1.0, ready]])
		"sling":
			var aim := {"al": -1.57, "el": 0.0, "ol": 0.0, "ar": -1.45, "er": -0.2, "or": -0.3, "wpn": 0.0, "twist": 0.0, "hl": -0.2, "hr": 0.2, "kl": 0.15, "kr": 0.1}
			var drawn := {"al": -1.57, "el": 0.0, "ol": 0.0, "ar": -1.2, "er": -2.3, "or": 0.45, "wpn": 0.0, "twist": 0.45, "head": 0.08, "hl": -0.3, "hr": 0.25, "kl": 0.25, "kr": 0.15, "lean": -0.06}
			p = _keys(t, [[0.0, {"wpn": 0.9, "al": -0.3, "el": -0.5}], [0.2, aim], [0.5, drawn], [0.68, drawn],
				[0.73, {"al": -1.75, "el": -0.1, "ar": -0.9, "er": -2.3, "or": 0.6, "wpn": 0.5, "twist": 0.5}], [1.0, {"wpn": 0.9, "al": -0.3, "el": -0.5}]])
		"recoil", "flash", "impact":
			var aim := {"ar": -1.45, "er": -0.12, "or": -0.22, "al": -1.4, "el": -0.35, "ol": -0.4, "wpn": 0.0, "hl": -0.25, "kl": 0.2, "hr": 0.2, "kr": 0.15, "lean": 0.08, "head": 0.06}
			var kick := aim.duplicate()
			kick.merge({"ar": -1.75, "er": -0.55, "al": -1.65, "el": -0.7, "wpn": -0.55, "lean": -0.1, "head": -0.1, "z": -0.05}, true)
			p = _keys(t, [[0.0, aim], [0.3, aim], [0.37, kick], [0.62, aim], [1.0, aim]])
		"reload":
			var low := {"ar": -0.7, "er": -1.3, "or": -0.15, "wpn": -0.4, "head": 0.35, "lean": 0.1, "al": -0.55, "el": -1.45, "ol": -0.35}
			var belt := low.duplicate()
			belt.merge({"al": 0.15, "el": -0.9, "ol": 0.15}, true)
			var slap := low.duplicate()
			slap.merge({"al": -0.65, "el": -1.6, "wpn": -0.5}, true)
			p = _keys(t, [[0.0, {"ar": -1.45, "er": -0.12, "al": -1.4, "el": -0.35, "ol": -0.4, "or": -0.22}], [0.16, low], [0.38, belt], [0.6, low], [0.7, slap], [0.8, low],
				[1.0, {"ar": -1.45, "er": -0.12, "al": -1.4, "el": -0.35, "ol": -0.4, "or": -0.22}]])
		"shove":
			var ready := {"al": -0.8, "el": -2.0, "ar": -0.8, "er": -2.0, "hl": -0.2, "hr": 0.2, "kl": 0.2, "kr": 0.2}
			p = _keys(t, [[0.0, {}], [0.25, ready], [0.45, {"al": -1.55, "el": -0.05, "ar": -1.55, "er": -0.05, "lean": 0.35, "hl": -0.7, "kl": 0.7, "hr": 0.5, "z": 0.12}],
				[0.62, {"al": -1.45, "el": -0.2, "ar": -1.45, "er": -0.2, "lean": 0.28, "hl": -0.6, "kl": 0.6, "hr": 0.45, "z": 0.1}], [1.0, {}]])
		"stomp":
			p = _keys(t, [[0.0, {}], [0.34, {"hr": -1.5, "kr": 1.7, "lean": -0.12, "ol": 0.6, "or": 0.6, "al": -0.3, "ar": 0.3, "head": 0.35}],
				[0.48, {"hr": -0.35, "kr": 0.1, "lean": 0.3, "hl": 0.1, "kl": 0.3, "ol": 0.3, "or": 0.3, "head": 0.4}],
				[0.66, {"hr": -0.35, "kr": 0.15, "lean": 0.26, "kl": 0.3, "head": 0.4}], [1.0, {}]])
		"eat", "drink":  # no item: the right hand goes to the mouth
			var low := {"al": 0.0, "ar": -0.35, "er": -1.2, "or": -0.25}
			var mouth := {"al": 0.0, "ar": -1.55, "er": -2.2, "or": -0.15, "erz": -0.85, "head": 0.1}
			if c.id == "drink":
				mouth["head"] = -0.3
				p = _keys(t, [[0.0, low], [0.25, mouth], [0.75, mouth], [1.0, low]])
			else:
				p = _keys(t, [[0.0, low], [0.35, mouth], [0.6, mouth], [1.0, low]])
		"craft", "bandage":  # down on one knee, both hands working in front
			var a := t * TAU * 2.0
			p = {"hl": -1.5, "kl": 1.5, "hr": 0.05, "kr": 1.6, "lean": 0.2, "head": 0.35, "ol": -0.3, "or": -0.3,
				"al": -0.65 + sin(a) * 0.12, "el": -1.15 + cos(a) * 0.25, "ar": -0.65 - sin(a) * 0.12, "er": -1.15 - cos(a) * 0.25}
		"window":
			p = _keys(t, [[0.0, {"z": -0.65}],
				[0.16, {"z": -0.45, "al": -1.2, "el": -0.4, "ar": -1.2, "er": -0.4, "lean": 0.35, "kl": 0.4, "kr": 0.4, "hl": -0.2, "hr": -0.2}],
				[0.34, {"z": -0.3, "y": 0.25, "al": -0.9, "ar": -0.9, "lean": 0.75, "hl": -1.9, "kl": 1.6, "hr": 0.2, "kr": 0.4, "plant": false, "head": -0.4}],
				[0.54, {"z": 0.0, "y": 0.38, "al": -0.4, "ar": -0.5, "lean": 0.95, "hl": -1.7, "kl": 1.3, "hr": -1.3, "kr": 2.1, "plant": false, "head": -0.6}],
				[0.72, {"z": 0.32, "y": 0.18, "lean": 0.55, "hl": -0.3, "kl": 0.3, "hr": -1.6, "kr": 1.9, "al": 0.5, "ar": 0.3, "plant": false, "head": -0.2}],
				[0.86, {"z": 0.55, "hl": -0.9, "kl": 1.6, "hr": -0.8, "kr": 1.5, "lean": 0.4, "al": -0.6, "ar": -0.6}],
				[1.0, {"z": 0.65}]])
		"pry":
			var rest := {"ar": -0.95, "er": -0.7, "al": -1.0, "el": -0.75, "ol": -0.4, "or": -0.15, "wpn": 1.75, "hl": -0.45, "kl": 0.45, "hr": 0.4, "kr": 0.2, "lean": 0.2}
			var heave := rest.duplicate()
			heave.merge({"ar": -0.55, "er": -1.35, "al": -0.55, "el": -1.4, "wpn": 1.35, "lean": -0.25, "twist": 0.3, "hl": -0.6, "kl": 0.3, "hr": 0.35, "kr": 0.6, "z": -0.1}, true)
			var through := rest.duplicate()
			through.merge({"lean": -0.35, "ar": -0.3, "er": -1.2, "al": -0.4, "wpn": 0.9, "z": -0.25, "twist": 0.4}, true)
			p = _keys(t, [[0.0, rest], [0.2, heave], [0.34, rest], [0.56, heave], [0.66, through], [0.8, through], [1.0, rest]])
		"zwalk":
			p = _gait_pose(t, 0.28, 0.35, 0.0, 0.18, 0.08, -0.2)
			p["kr"] = 0.08
			p["al"] = -1.3 + wave * 0.12
			p["ar"] = -1.05 - wave * 0.15
			p["tip"] = wave * 0.09
			p["roll"] = 0.2 + wave * 0.12
			p["head"] = 0.15
		"lunge":
			var idle := {"al": -1.3, "ar": -1.2, "el": -0.25, "er": -0.25, "lean": 0.15, "roll": 0.15, "hl": -0.1, "kl": 0.2, "kr": 0.15, "hr": 0.05}
			p = _keys(t, [[0.0, idle],
				[0.3, {"z": -0.15, "al": -0.9, "ar": -0.8, "el": -1.3, "er": -1.3, "lean": -0.2, "head": -0.4, "hl": -0.2, "kl": 0.5, "hr": 0.2, "kr": 0.6}],
				[0.46, {"z": 0.3, "al": -1.85, "ar": -1.7, "ol": 0.3, "or": 0.3, "lean": 0.6, "head": -0.55, "hl": -0.9, "kl": 0.7, "hr": 0.65, "kr": 0.1}],
				[0.58, {"z": 0.32, "al": -1.2, "ar": -1.15, "el": -1.2, "er": -1.2, "ol": -0.25, "or": -0.25, "lean": 0.75, "head": 0.35, "hl": -0.8, "kl": 0.8, "hr": 0.6, "kr": 0.2}],
				[1.0, idle]])
		"stagger":
			var idle := {"al": -1.3, "ar": -1.2, "lean": 0.15, "roll": 0.15}
			p = _keys(t, [[0.0, idle],
				[0.14, {"z": -0.08, "lean": -0.45, "twist": 0.55, "head": -0.6, "al": -0.3, "ar": 0.4, "ol": 0.8, "or": 0.9, "hl": -0.5, "kl": 0.2, "kr": 0.2}],
				[0.34, {"z": -0.3, "lean": -0.3, "twist": 0.35, "al": -0.7, "ar": 0.1, "ol": 0.6, "or": 0.7, "hl": -0.35, "kl": 0.5, "hr": 0.55, "kr": 0.35}],
				[0.6, {"z": -0.38, "lean": 0.55, "head": 0.4, "al": -0.5, "ar": -0.4, "hl": -0.55, "kl": 0.9, "hr": 0.1, "kr": 0.7}],
				[1.0, idle]])
		"fall":
			p = _keys(t, [[0.0, {"al": -1.3, "ar": -1.2, "lean": 0.15}],
				[0.15, {"lean": -0.45, "head": -0.5, "al": -2.0, "ar": -1.6, "ol": 0.5, "or": 0.5, "hl": -0.4, "kl": 0.2}],
				[0.32, {"pitch": -0.7, "y": 0.05, "hl": -1.0, "kl": 0.9, "hr": -0.3, "kr": 0.4, "al": -2.3, "ar": -2.0, "ol": 0.6, "or": 0.6, "plant": false, "head": 0.3}],
				[0.45, {"pitch": -1.6, "y": 0.2, "hl": -0.6, "kl": 0.7, "hr": -0.15, "al": -2.7, "ar": -2.5, "ol": 0.6, "or": 0.7, "plant": false}],
				[0.55, {"pitch": -1.52, "y": 0.17, "hl": -0.2, "kl": 0.3, "al": -2.8, "ar": -0.3, "ol": 0.7, "or": 1.0, "plant": false, "roll": 0.4}],
				[1.0, {"pitch": -1.55, "y": 0.16, "hl": -0.15, "kl": 0.25, "al": -2.8, "ar": -0.2, "ol": 0.7, "or": 1.05, "plant": false, "roll": 0.45}]])
		"getup":
			var flat := {"pitch": -1.55, "y": 0.16, "al": -0.2, "ar": -0.3, "ol": 0.8, "or": 0.9, "plant": false}
			p = _keys(t, [[0.0, flat], [0.14, flat],
				[0.36, {"y": -0.68, "lean": -0.15, "hl": -1.5, "kl": 0.3, "hr": -1.7, "kr": 1.2, "al": 0.5, "ar": 0.6, "el": 0.0, "er": 0.0, "plant": false, "head": 0.3}],
				[0.6, {"y": -0.34, "lean": 0.9, "hl": -0.2, "kl": 1.8, "hr": -1.4, "kr": 1.5, "al": -1.0, "ar": -0.6, "plant": false, "head": -0.5}],
				[0.82, {"lean": 0.7, "hl": -0.7, "kl": 1.0, "hr": -0.2, "kr": 0.8, "al": -0.9, "ar": -0.8, "roll": 0.4}],
				[1.0, {"lean": 0.15, "al": -1.3, "ar": -1.2, "roll": 0.15}]])
		"crawl":
			var pull := 0.5 - 0.5 * cos(t * TAU)
			p = {"pitch": 1.44, "y": 0.2, "z": -0.85 + pull * 0.12, "plant": false, "head": -1.0, "roll": wave * 0.2,
				"al": -3.0 + pull * 1.1, "el": -0.2 - pull * 0.9, "ar": -2.0 - pull * 0.9, "er": -1.1 + pull * 0.9,
				"ol": 0.35, "or": 0.35, "lean": -0.12, "twist": wave * 0.18, "hl": 0.05, "kl": 0.15, "hr": -0.05 - pull * 0.25, "kr": 0.1 + pull * 0.5}
		"grab":
			var shake := sin(t * TAU * 2.0)
			p = {"z": -0.32 + shake * 0.03, "lean": -0.2 + shake * 0.1, "twist": shake * 0.2, "al": -1.3, "el": -1.2 + shake * 0.2, "ar": -1.2, "er": -1.1 - shake * 0.2,
				"head": -0.2, "roll": -0.35, "hl": -0.35, "kl": 0.4, "hr": 0.45, "kr": 0.3}
			_pose(c.other, {"face": PI, "z": -0.34 - shake * 0.02, "lean": 0.35 - shake * 0.08, "al": -1.6, "el": -0.5, "ar": -1.5, "er": -0.6, "ol": -0.2, "or": -0.2,
				"head": 0.2 + maxf(0.0, shake) * 0.45, "roll": 0.3, "hl": -0.45, "kl": 0.45, "hr": 0.4, "kr": 0.2}, Vector3(0, 0, 0.68))
		"hit":
			var idle := {"al": -1.3, "ar": -1.2, "lean": 0.15, "roll": 0.15}
			p = _keys(t, [[0.0, idle], [0.29, idle], [0.38, {"al": -1.0, "ar": -0.8, "lean": -0.25, "head": -0.3, "twist": 0.3, "z": -0.1}], [0.75, idle], [1.0, idle]])
		"headshot":
			var idle := {"al": -1.3, "ar": -1.2, "lean": 0.15}
			p = _keys(t, [[0.0, idle], [0.2, idle], [0.28, {"lean": -0.35, "head": -1.0, "al": -0.8, "ar": -0.6}],
				[0.45, {"hl": -0.9, "kl": 1.7, "hr": -0.6, "kr": 1.4, "lean": 0.1, "head": -0.5, "al": -0.2, "ar": -0.1}],
				[0.62, {"pitch": -1.55, "y": 0.17, "z": -0.1, "plant": false, "ol": 0.9, "or": 1.1, "kl": 0.3, "hl": -0.2}],
				[1.0, {"pitch": -1.55, "y": 0.17, "z": -0.1, "plant": false, "ol": 0.9, "or": 1.1, "kl": 0.3, "hl": -0.2}]])
		"rain":
			p = {"lean": 0.14, "head": 0.2, "al": 0.05 + wave * 0.02, "ar": 0.05, "el": -0.4, "er": -0.4}
	_pose(c.rig, p, at)
	_effects(c, t, p)


# ---------------------------------------------------------------- props and effects

func _props(c: Cell) -> void:
	var w := c.props
	match c.id:
		"window":
			var wall := Color("#8b8474")
			bx(w, Vector3(1.3, 0.8, 0.16), Vector3(0, 0.4, 0), wall)
			bx(w, Vector3(0.18, 1.2, 0.16), Vector3(-0.56, 1.4, 0), wall.darkened(0.08))
			bx(w, Vector3(0.18, 1.2, 0.16), Vector3(0.56, 1.4, 0), wall.darkened(0.08), Vector3.ZERO, 0.45)
			bx(w, Vector3(1.0, 0.05, 0.22), Vector3(0, 0.82, 0), Color("#4a3526"))
			for x in [-0.42, -0.34, 0.41]:
				_shard(w, Vector3(x, 0.89, 0), 0.05, 0.1)
		"pry":
			bx(w, Vector3(0.12, 2.1, 0.16), Vector3(-0.55, 1.05, 0.62), Color("#4a3a2a"))
			bx(w, Vector3(0.12, 2.1, 0.16), Vector3(0.55, 1.05, 0.62), Color("#4a3a2a"))
		"impact":
			bx(w, Vector3(1.0, 1.8, 0.14), Vector3(0, 0.9, 0.62), Color("#8b8474"))


func _shard(parent: Node3D, at: Vector3, wide: float, high: float) -> void:
	var s := PrismMesh.new()
	s.size = Vector3(wide, high, 0.01)
	_add(parent, s, at, Color("#b9d0d4"), Vector3.ZERO, 0.6)


func _glow(parent: Node3D, m: MeshInstance3D) -> void:
	var mat: StandardMaterial3D = m.material_override
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


## `n` bits thrown from `from` along `dir`, `age` seconds old.
func _spray(c: Cell, from: Vector3, dir: Vector3, spread: float, n: int, age: float, color: Color, size: float, fall := 4.0, life := 0.45) -> void:
	if age < 0.0 or age > life:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = n * 31 + int(spread * 100.0)
	for i in n:
		var v := dir + Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * spread
		var p := from + v * age + Vector3(0, -fall * age * age, 0)
		p.y = maxf(p.y, 0.01)
		var s := size * rng.randf_range(0.5, 1.4) * (1.0 - age / life * 0.5)
		bx(c.fx, Vector3(s, s, s), p, color.darkened(rng.randf() * 0.35), Vector3(rng.randf(), rng.randf(), 0) * 3.0)


func _stain(c: Cell, at: Vector3, r: float, n: int, color := Color("#3d0c0a")) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11 + n
	for i in n:
		var off := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * r * (0.3 if i == 0 else 1.6)
		var size := r * (1.0 if i == 0 else rng.randf_range(0.15, 0.45))
		cy(c.fx, size, size, 0.004, at + off + Vector3(0, 0.006 + i * 0.0002, 0), color.darkened(rng.randf() * 0.2), Vector3.ZERO, 9)


func _puff(c: Cell, at: Vector3, age: float, life: float, color: Color, size: float) -> void:
	if age < 0.0 or age > life:
		return
	var f := age / life
	var rng := RandomNumberGenerator.new()
	rng.seed = int(size * 1000.0)
	for i in 6:
		var off := Vector3(rng.randf_range(-1, 1), rng.randf_range(0, 1), rng.randf_range(-1, 1)) * size * (0.6 + f * 2.0)
		var m := ball(c.fx, Vector3.ONE * size * (0.6 + f), at + off + Vector3(0, f * size, 0), color)
		var mat: StandardMaterial3D = m.material_override
		mat.albedo_color.a = 0.65 * (1.0 - f)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


## The point `local` of a node, in the cell's own space.
func _in_cell(c: Cell, node: Node3D, local: Vector3) -> Vector3:
	return c.holder.to_local(node.to_global(local))


## The ring over the head that fills while a hands-only action runs, turned to face the camera.
func _progress(c: Cell, t: float, height: float) -> void:
	var side := c.holder.basis.inverse() * Vector3.RIGHT.rotated(Vector3.UP, YAW)
	for i in 16:
		var a := i * TAU / 16.0
		var at := Vector3(0, height, 0) + side * sin(a) * 0.11 + Vector3(0, cos(a) * 0.11, 0)
		_glow(c.fx, ball(c.fx, Vector3.ONE * 0.022, at, Color("#e8c547") if i <= t * 16.0 else Color("#2b2a26")))


func _effects(c: Cell, t: float, p: Dictionary) -> void:
	var rig := c.rig
	var secs := t * c.seconds
	if c.id in ["eat", "drink", "craft", "bandage"]:
		_progress(c, t, 1.58 if c.id in ["craft", "bandage"] else 1.98)
	match c.id:
		"sling":
			var fork := _in_cell(c, rig.grip, Vector3(0, 0.13, 0))
			var hand := _in_cell(c, rig.er, Vector3(0, -0.28, 0.04))
			if t >= 0.2 and t < 0.7:
				for x in [-0.04, 0.04]:
					rod(c.fx, fork + c.holder.basis.inverse() * (rig.grip.global_basis.x * x), hand, 0.006, Color("#a8483f"))
				ball(c.fx, Vector3.ONE * 0.025, hand, Color("#8d897d"))
			elif t >= 0.7 and t < 0.86:
				ball(c.fx, Vector3.ONE * 0.025, fork + Vector3(0, 0, (t - 0.7) * 5.0), Color("#8d897d"))
		"recoil", "flash", "impact":
			var muzzle := _in_cell(c, rig.grip, Vector3(0, 0.047, 0.19))
			var since := secs - 0.32 * c.seconds
			if since >= 0.0 and since < 0.07:
				for i in 5:
					var spin := i * TAU / 5.0
					var tip := muzzle + Vector3(cos(spin) * 0.08, sin(spin) * 0.08, 0.1)
					_glow(c.fx, rod(c.fx, muzzle, tip, 0.016, Color("#ffb53d")))
				_glow(c.fx, rod(c.fx, muzzle, muzzle + Vector3(0, 0, 0.3), 0.035, Color("#fff0a8")))
				var lamp := OmniLight3D.new()
				lamp.light_color = Color(1.0, 0.75, 0.35)
				lamp.light_energy = 3.0
				lamp.omni_range = 2.2
				lamp.position = muzzle + Vector3(0, 0, 0.1)
				c.fx.add_child(lamp)
				_glow(c.fx, rod(c.fx, muzzle + Vector3(0, 0, 0.35), muzzle + Vector3(0, 0, 1.2), 0.008, Color("#ffe08a")))
			_puff(c, muzzle + Vector3(0, 0.02, 0.05), since - 0.05, 0.4, Color("#8f8d86"), 0.035)
			_spray(c, muzzle + Vector3(0, 0, -0.14), Vector3(-0.8, 1.0, -0.3), 0.1, 1, since, Color("#c9a23c"), 0.035, 4.0, 0.5)
			if c.id == "impact":
				var hole := Vector3(muzzle.x, muzzle.y, 0.545)
				if since > 0.03:
					ball(c.fx, Vector3(0.035, 0.035, 0.008), hole, Color("#1d1b18"))
					for a in [0.4, 2.3, 4.1]:
						rod(c.fx, hole, hole + Vector3(cos(a) * 0.13, sin(a) * 0.13, 0), 0.006, Color("#3a372f"))
				_spray(c, hole, Vector3(0, 0.6, -1.3), 0.9, 14, since - 0.04, Color("#b3ab98"), 0.035)
				_puff(c, hole + Vector3(0, 0, -0.06), since - 0.04, 0.55, Color("#b8b09c"), 0.05)
		"reload":
			var hip := _in_cell(c, rig.el, Vector3(0, -0.29, 0.04))
			if t > 0.2 and t < 0.6:
				var age := secs - 0.2 * c.seconds
				var from := _in_cell(c, rig.grip, Vector3(0, -0.08, -0.02))
				bx(c.fx, Vector3(0.03, 0.11, 0.045), Vector3(from.x, maxf(0.03, from.y - 3.0 * age * age), from.z), Color("#1c1c20"))
			elif t >= 0.6:
				bx(c.fx, Vector3(0.03, 0.02, 0.045), Vector3(_in_cell(c, rig.grip, Vector3(0, -0.01, 0)).x, 0.012, 0.25), Color("#1c1c20"))
			if t > 0.36 and t < 0.7:
				bx(c.fx, Vector3(0.028, 0.11, 0.045), hip, Color("#3a3a40"))
		"pry":
			var swing := 0.0 if t < 0.6 else (smoothstep(0.6, 0.68, t) if t < 0.92 else 1.0 - smoothstep(0.92, 1.0, t))
			var door := Node3D.new()
			c.fx.add_child(door)
			door.position = Vector3(-0.49, 0, 0.62)
			door.rotation.y = -swing * 1.1
			bx(door, Vector3(0.98, 2.0, 0.07), Vector3(0.49, 1.0, 0), Color("#6d4d31"))
			for y in [0.5, 1.45]:
				bx(door, Vector3(0.74, 0.55, 0.01), Vector3(0.49, y, -0.04), Color("#5a3f29"))
			ball(door, Vector3.ONE * 0.035, Vector3(0.86, 1.0, -0.07), Color("#b8902f"))
			_spray(c, Vector3(0.36, 1.05, 0.56), Vector3(0, 0.8, -0.9), 0.7, 12, secs - 0.62 * c.seconds, Color("#a9835a"), 0.05)
		"dust":
			for i in 3:
				var age := fposmod(secs - i * c.seconds / 3.0, c.seconds)
				_puff(c, Vector3(0, 0.05, -0.15 - age * 1.3), age, c.seconds * 0.95, Color("#9a8c72"), 0.07 + i * 0.004)
		"stomp":
			_puff(c, Vector3(0.1, 0.04, 0.3), secs - 0.46 * c.seconds, 0.4, Color("#9a8c72"), 0.07)
		"fall", "death":
			var landed := secs - (0.45 if c.id == "fall" else 0.55) * c.seconds
			_puff(c, Vector3(0, 0.05, c.z - 0.9), landed, 0.6, Color("#9a8c72"), 0.1)
			if c.id == "death" and landed > 0.2 and blood > 0:
				_stain(c, Vector3(0, 0, c.z - 0.95), minf(0.28, (landed - 0.2) * 0.4) * (1.0 if blood == 2 else 0.5), 1 if blood == 1 else 6)
		"crawl":
			if blood > 0:
				for i in (4 if blood == 1 else 9):
					_stain(c, Vector3(0.1 * sin(i * 2.0), 0, -0.6 - i * (0.14 if blood == 2 else 0.28)), 0.09 if blood == 2 else 0.05, 2)
			c.rig.m._leg_l.scale.y = 0.5  # the lost leg ends at the knee
			c.rig.kl.visible = false
			ball(c.fx, Vector3(0.07, 0.05, 0.07), _in_cell(c, rig.kl, Vector3.ZERO), Color("#4a0d0b") if blood > 0 else Color("#2b2723"))
		"hit":
			var since := secs - 0.32 * c.seconds
			var chest := Vector3(0, 1.22, 0.1)
			if since >= 0.0 and since < 0.1:
				_spray(c, chest, Vector3(0, 0.3, 0.6), 0.8, 6, since + 0.04, Color("#e8dfc0") if blood == 0 else Color("#8a1a14"), 0.04)
			if blood == 0:
				_puff(c, chest, since, 0.35, Color("#8f8675"), 0.05)
			else:
				_spray(c, chest, Vector3(0, 0.9, -1.4), 0.6 if blood == 1 else 1.1, 8 if blood == 1 else 34, since, Color("#6e120e"), 0.035 if blood == 1 else 0.055, 5.0, 0.55)
				if since > 0.3:
					_stain(c, Vector3(0, 0, -0.55), 0.09 if blood == 1 else 0.24, 3 if blood == 1 else 12)
		"headshot":
			var since := secs - 0.22 * c.seconds
			var head := Vector3(0, 1.6, c.z + 0.08)
			if blood == 2:
				_spray(c, head, Vector3(0, 1.4, -1.2), 1.5, 50, since, Color("#6e120e"), 0.065, 5.0, 0.6)
				_spray(c, head, Vector3(0, 1.8, -0.6), 1.0, 8, since, Color("#9c8f7c"), 0.05, 5.0, 0.55)
				if since > 0.35:
					_stain(c, Vector3(0, 0, c.z - 0.95), 0.34, 16)
			elif blood == 1:
				_spray(c, head, Vector3(0, 0.8, -1.0), 0.7, 12, since, Color("#6e120e"), 0.04, 5.0, 0.5)
				if since > 0.6:
					_stain(c, Vector3(0, 0, c.z - 0.95), 0.14, 3)
			else:
				_puff(c, head, since, 0.35, Color("#8f8675"), 0.06)
		"grab":
			if blood > 0 and t > 0.4:
				_spray(c, Vector3(0.05, 1.42, -0.12), Vector3(0.3, 0.6, -0.2), 0.5 if blood == 1 else 1.0, 5 if blood == 1 else 18, fposmod(secs, 0.6) - 0.1, Color("#6e120e"), 0.035)
		"rain":
			var rng := RandomNumberGenerator.new()
			rng.seed = 5
			for i in 60:
				var at := Vector3(rng.randf_range(-0.9, 0.9), 0, rng.randf_range(-0.9, 0.9))
				var f := fposmod(t * 2.0 + rng.randf(), 1.0)
				if i < 40:
					var y := 2.1 * (1.0 - f)
					rod(c.fx, at + Vector3(0, y, 0), at + Vector3(0.015, y + 0.13, 0), 0.004, Color("#a9bcc6"))
				else:
					var ring := TorusMesh.new()
					ring.inner_radius = 0.02 + f * 0.08
					ring.outer_radius = ring.inner_radius + 0.012 * (1.0 - f)
					ring.rings = 10
					ring.ring_segments = 3
					_add(c.fx, ring, at + Vector3(0, 0.008, 0), Color("#b9cbd4"))
