extends SceneTree
## Headless unit test for weapon math and weapon data.
## Run: godot --headless --path <project> --script res://tests/combat_unit.gd

const Combat := preload("res://scripts/combat.gd")
var fails := 0
var ItemData


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _process(_delta: float) -> bool:
	ItemData = root.get_node("/root/ItemDB")
	# Weapon data: every weapon has what its class needs; every ammo type exists.
	var classes := {}
	for id in ItemData.ITEMS:
		var info: Dictionary = ItemData.ITEMS[id]
		if info["type"] != "melee" and info["type"] != "firearm":
			continue
		var st := Combat.stats(info)
		classes[st["class"]] = true
		var ok: bool = st["damage"] > 0 and st["range"] > 0 and st["cooldown"] > 0 and st["noise"] > 0 and info.has("durability")
		if Combat.is_ranged(st["class"]):
			ok = ok and ItemData.ITEMS.has(st["ammo"]) and ItemData.ITEMS[st["ammo"]]["type"] == "ammo" and st["recoil"] > 0
		else:
			ok = ok and st["arc"] > 0
		check("weapon data ok: " + id, ok)
	for c in ["blunt", "blade", "sword", "pistol", "rifle", "shotgun"]:
		check("class present: " + c, classes.has(c))
	var named := ["bat", "pipe", "knife", "machete", "sword", "pistol", "rifle", "shotgun", "crowbar"]
	for id in named:
		check("item exists: " + id, ItemData.ITEMS.has(id))
	for id in ["arnis", "balisong", "bolo", "sibat", "kampilan", "tirador", "sumpit", "paltik"]:
		check("item exists: " + id, ItemData.ITEMS.has(id))
	var bar := Combat.stats(ItemData.ITEMS.get("crowbar", {}))
	check("the crowbar is a blunt weapon about as strong as the pipe", bar["class"] == "blunt"
		and absf(float(bar["damage"]) - float(ItemData.ITEMS["pipe"]["damage"])) <= 3.0)
	var bat := Combat.stats(ItemData.ITEMS["bat"])
	var machete := Combat.stats(ItemData.ITEMS["machete"])
	check("blunt arc wider and range shorter than blade", bat["arc"] > machete["arc"] and bat["range"] < machete["range"])
	check("no weapon gives fists", Combat.stats({})["class"] == "fist" and Combat.stats(ItemData.ITEMS["bandage"])["class"] == "fist")

	# The view that keeps the crosshair and the character on screen.
	var v := Combat.aim_view(8.1, 12.0)
	check("aim view shifts the camera", is_equal_approx(v.x, 3.5) and v.y == 1.0, str(v))
	v = Combat.aim_view(1.62 * 12.0, 12.0)
	check("aim view reaches its furthest shift before zooming", is_equal_approx(v.x, 0.7 * 12.0) and is_equal_approx(v.y, 1.0), str(v))
	check("aim view zooms past that", is_equal_approx(Combat.aim_view(3.24 * 12.0, 12.0).y, 2.0))

	# Melee arc.
	var fwd := Vector3(1, 0, 0)
	check("target ahead inside range is hit", Combat.in_melee_arc(fwd, Vector3(1.5, 0, 0), machete))
	check("target ahead beyond range is missed", not Combat.in_melee_arc(fwd, Vector3(3, 0, 0), machete))
	check("target beside the narrow arc is missed", not Combat.in_melee_arc(fwd, Vector3(0.2, 0, 1.6), machete))
	check("target beside the wide arc is hit", Combat.in_melee_arc(fwd, Vector3(1.0, 0, 1.0), bat))
	check("target behind is missed", not Combat.in_melee_arc(fwd, Vector3(-1.2, 0, 0), bat))
	check("target touching you is always hit", Combat.in_melee_arc(fwd, Vector3(-0.3, 0, 0), machete))

	# Spread.
	var pistol := Combat.stats(ItemData.ITEMS["pistol"])
	var shotgun := Combat.stats(ItemData.ITEMS["shotgun"])
	var still := Combat.spread_now(pistol, false, 0.0, false)
	var moving := Combat.spread_now(pistol, true, 0.0, false)
	check("moving widens the pistol circle", moving > still * 2.0)
	check("recoil widens spread", Combat.spread_now(pistol, false, 0.1, false) > still)
	check("crouched and still tightens spread", Combat.spread_now(pistol, false, 0.0, true) < still)
	check("spread is capped", Combat.spread_now(pistol, true, 5.0, false) <= Combat.MAX_SPREAD)
	check("shotgun cone is much wider than a rifle's", shotgun["spread"] > Combat.stats(ItemData.ITEMS["rifle"])["spread"] * 5.0)

	# Shots.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var o := Vector3.ZERO
	var dirs := Combat.shot_dirs(Vector3(1, 0, 0), pistol, 0.1, rng)
	check("pistol fires one shot", dirs.size() == 1)
	check("shotgun fires pellets", Combat.shot_dirs(Vector3(1, 0, 0), shotgun, 0.3, rng).size() == 6)
	var inside := true
	for i in 200:
		var d: Vector3 = Combat.shot_dirs(Vector3(1, 0, 0), pistol, 0.1, rng)[0]
		if absf(atan2(d.z, d.x)) > 0.1001:
			inside = false
	check("shots stay inside the spread cone", inside)
	var open := func(_d): return INF
	var straight := [Vector3(1, 0, 0)]
	var h := Combat.resolve_shots(o, straight, [Vector3(5, 0, 0.2), Vector3(9, 0, 0)], 20.0, open)
	check("nearest target on the line is hit", h.size() == 1 and h.has(0))
	h = Combat.resolve_shots(o, straight, [Vector3(5, 0, 2.0)], 20.0, open)
	check("shot passing wide misses", h.is_empty())
	h = Combat.resolve_shots(o, straight, [Vector3(30, 0, 0)], 20.0, open)
	check("target beyond range is missed", h.is_empty())
	h = Combat.resolve_shots(o, straight, [Vector3(-5, 0, 0)], 20.0, open)
	check("target behind the shooter is missed", h.is_empty())
	var wall := func(_d): return 3.0
	h = Combat.resolve_shots(o, straight, [Vector3(5, 0, 0)], 20.0, wall)
	check("wall blocks the shot", h.is_empty())
	h = Combat.resolve_shots(o, [Vector3(1, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 0)], [Vector3(4, 0, 0)], 20.0, open)
	check("pellets stack on one target", h.get(0, 0) == 3)

	# Crosshair geometry.
	var fan := Combat.fan_points(o, Vector3(1, 0, 0), 0.5, 2.0, 10)
	check("fan has origin plus arc points", fan.size() == 12 and fan[0] == o)
	check("fan edge points sit at the range", is_equal_approx(fan[1].length(), 2.0) and is_equal_approx(fan[11].length(), 2.0))
	var circ := Combat.circle_points(Vector3(3, 0, 0), 1.0, 8)
	check("circle closes", circ.size() == 9 and circ[0].is_equal_approx(circ[8]))

	# Stamina, knockdown and lock numbers.
	for id in ItemData.ITEMS:
		var info: Dictionary = ItemData.ITEMS[id]
		if info["type"] == "melee":
			var st := Combat.stats(info)
			check("melee stamina and targets: " + id, st.get("stamina", 0.0) >= 5.0 and st.get("stamina", 0.0) <= (16.0 if id == "kampilan" else 10.0) and st["targets"] in [1, 2])
		elif info["type"] == "firearm":
			check("a firearm costs no stamina: " + id, Combat.stats(info).get("stamina", -1.0) == 0.0)
			var gun := Combat.stats(info)
			check("a magazine and a reload time: " + id, Combat.bag_fed(gun) == (id in ["tirador", "sumpit"]) and (Combat.bag_fed(gun) or gun["mag"] > 0 and gun["reload"] > 0.0))
		if info["type"] == "melee":
			var blade := Combat.stats(info)
			check("no magazine: " + id, blade.get("mag", -1) == 0 and blade.get("reload", -1.0) == 0.0)
	for c in classes:
		check("knockdown chance for " + c, Combat.KNOCKDOWN.has(c))
	check("knockdown chance for fist", Combat.KNOCKDOWN.has("fist"))
	check("a fist costs 5 stamina", Combat.stats({}).get("stamina", 0.0) == 5.0)
	check("blunt at level 0", is_equal_approx(Combat.knock_chance("blunt", 0), 0.3))
	check("blunt at level 5", is_equal_approx(Combat.knock_chance("blunt", 5), 0.45))
	check("shotgun at level 5", is_equal_approx(Combat.knock_chance("shotgun", 5), 0.65))
	check("unknown class never knocks down", Combat.knock_chance("nonsense", 5) == 0.0)
	var spot := Vector3(6, 0, 0)
	check("the target nearest the crosshair wins", Combat.pick_target(spot, [Vector3(4.5, 0, 0), Vector3(6.5, 0, 0)], 14.0) == 1)
	check("a target 2 m from the crosshair is ignored", Combat.pick_target(spot, [Vector3(4, 0, 0)], 14.0) == -1)
	check("a target past the reach is ignored", Combat.pick_target(spot, [Vector3(7, 0, 0)], 6.5) == -1)
	check("no targets, no lock", Combat.pick_target(spot, [], 14.0) == -1)
	var half := Vector2(12, 7)
	check("screen reach sideways", is_equal_approx(Combat.screen_reach(1.0, 0.0, half), 12.0))
	check("screen reach upwards", is_equal_approx(Combat.screen_reach(0.0, 0.5, half), 14.0))
	check("screen reach diagonal", is_equal_approx(Combat.screen_reach(0.8, 0.6, half), 7.0 / 0.6))

	# Damage over distance.
	var rifle := Combat.stats(ItemData.ITEMS["rifle"])
	for c in [[0.0, 1.0], [5.0, 1.0], [9.5, 0.75], [14.0, 0.5], [20.0, 0.5]]:
		check("pistol falloff at %s m" % c[0], is_equal_approx(Combat.falloff(pistol, c[0]), c[1]), str(Combat.falloff(pistol, c[0])))
	check("rifle falloff at 24 m", is_equal_approx(Combat.falloff(rifle, 24.0), 0.7))
	check("a pipe has no falloff", Combat.falloff(Combat.stats(ItemData.ITEMS["pipe"]), 30.0) == 1.0)
	check("headshots: none under half settled or moving, 5 to 30% shooting, 0 to 25% swinging", Combat.headshot_chance(true, 0, 0.4) == 0.0 and Combat.headshot_chance(true, 5, 1.0, true) == 0.0
		and is_equal_approx(Combat.headshot_chance(true, 0), 0.05) and is_equal_approx(Combat.headshot_chance(true, 5), 0.3)
		and Combat.headshot_chance(false, 0) == 0.0 and is_equal_approx(Combat.headshot_chance(false, 5), 0.25))
	check("a far rifle hit still takes nearly half a zombie", int(float(rifle["damage"]) * Combat.falloff(rifle, 24.0)) >= 49)
	check("head shots stray less with skill and a settled aim", is_equal_approx(Combat.stray_chance(0, 1.0), 0.35)
		and is_equal_approx(Combat.stray_chance(5, 1.0), 0.1) and is_equal_approx(Combat.stray_chance(0, 0.5), 0.6))
	# Aim settling.
	for c in [[1.0, 0.07], [0.0, 0.17], [0.5, 0.12]]:
		var got := Combat.spread_now(pistol, false, 0.0, false, c[0])
		check("still pistol spread settled %s" % c[0], is_equal_approx(got, c[1]), str(got))
	check("spread without settling is the settled one",
		Combat.spread_now(pistol, false, 0.0, false) == Combat.spread_now(pistol, false, 0.0, false, 1.0))
	check("unsettled spread is capped", Combat.spread_now(pistol, true, 5.0, false, 0.0) <= Combat.MAX_SPREAD)

	var pvp := [50.0, 168.0, 10000.0, -5.0].map(func(a): return Combat.pvp_damage(a))
	check("a player takes half, never more than 85 or less than 0", pvp == [25.0, 84.0, 85.0, 0.0], str(pvp))

	print("combat done: ", fails, " failure(s)")
	quit(fails)
	return true
