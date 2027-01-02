extends SceneTree
## Headless profession test: every buff and debuff in the design table, measured where the game applies it.
## Run: godot --headless --path <project> --script res://tests/professions_unit.gd

const SPOT := Vector3(30, 0, 14)  # open ground on the lab map
const EAST := Vector3(1, 0, 0)
const NONE := ""  # no profession: no modifiers, the baseline

var fails := 0
var world
var p
var made := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _initialize() -> void:
	_run()


func frames(n: int) -> void:
	for i in n:
		await physics_frame


## The player as a fresh `prof` with every skill at 0, so only the profession's modifiers differ.
func become(prof: String) -> void:
	p.create_character({"profession": prof if prof != NONE else "unemployed"})
	p.profession = prof
	p.skills.reset()
	p.inv.clear()
	p._apply_modifiers()


func xp_gain(skill: String) -> float:
	p.skills.xp[skill] = 0.0
	p.skills.add_xp(skill, 10.0)
	return p.skills.xp[skill]


func sprint_drain() -> float:
	p.controls.sprint_held = true
	p._moving = true
	p.crouching = false
	p.exhausted = false
	p.stamina = 100.0
	p._tick_stance(1.0)
	p.controls.sprint_held = false
	p.sprinting = false
	return 100.0 - p.stamina


## {hunger, thirst, fatigue} lost over 100 seconds.
func survival_drain() -> Dictionary:
	p.hunger = 100.0
	p.thirst = 100.0
	p.fatigue = 100.0
	p.sick = 0.0
	p.heat = 1.0
	p._tick_wounds_and_survival(100.0)
	return {"hunger": 100.0 - p.hunger, "thirst": 100.0 - p.thirst, "fatigue": 100.0 - p.fatigue}


func walk_speed() -> float:
	p.sprinting = false
	p.crouching = false
	p.heavy = false
	p.fatigue = 100.0
	p.wounds.clear()
	return p._move_speed()


func zombie(at: Vector3) -> Node3D:
	var z = load("res://scripts/zombie.gd").new()
	made += 1
	z.name = "Prof%d" % made
	z.position = at
	world.entities.add_child(z)
	z.set_physics_process(false)
	z.add_to_group("zombies")
	return z


## Hp one punch takes off a zombie in front of the player.
func punch_damage() -> int:
	p.position = SPOT
	var z := zombie(SPOT + EAST * 1.2)
	await frames(3)
	p.aiming = true
	p.aim_dir = EAST
	p._attack()
	await frames(3)
	var lost: int = 100 - z.hp
	z.free()
	p.aiming = false
	return lost


## Stamina one punch into empty air costs.
func punch_cost() -> float:
	p.position = SPOT
	p.stamina = 100.0
	p.exhausted = false
	p.heavy = false
	p._attack_cd = 0.0
	p._attack()
	return 100.0 - p.stamina


## Hp one stomp takes off a downed zombie in front of the player.
func stomp_damage() -> int:
	p.position = SPOT
	var z := zombie(SPOT + EAST * 1.0)
	z.knock_down()
	await frames(3)
	p._attack_cd = 0.0
	p.stamina = 100.0
	p.aiming = true
	p.aim_dir = EAST
	p._attack()
	var lost: int = 100 - z.hp
	z.free()
	p.aiming = false
	return lost


## Hp one pistol shot takes off a zombie 3 m in front of the player, with no combat skill.
func shot_damage() -> int:
	p.position = SPOT
	p.skills.reset()
	p.inv.clear()
	p.inv.add("pistol", 1, root.get_node("/root/ItemDB").with_loaded(100, 12))
	p.inv.equipped = p.inv.stacks[0]
	p.crouching = false
	p._recoil = 0.0
	p._attack_cd = 0.0
	var z := zombie(SPOT + EAST * 3.0)
	z.hp = 500
	await frames(3)
	seed(5)
	p.aiming = true
	p.aim_dir = EAST
	var total := 0
	for i in 8:  # the spread may miss: the first shot that lands counts
		p._attack_cd = 0.0
		p._use_weapon(EAST)
		if z.hp < 500:
			total = 500 - z.hp
			break
	z.free()
	p.aiming = false
	p.inv.clear()
	return total


## Health comes back slowly by itself, faster well fed, even under damage; not with food, water or rest at 0.
func _check_regen() -> void:
	p.wounds.clear()
	p.bandage_luck = false
	p._add_wound("arms", "bite")
	check("a bite bleeds at half the old rate", near(p.wound_bleed(p.wounds[0]), 0.1))
	p.bandage_luck = true
	var needs := {}
	for i in 200:
		p._add_wound("arms", "laceration")
		needs[p.wounds[-1]["need"]] = true
		p._add_wound("arms", "scratch")
		check_quiet("a scratch takes one bandage", p.wounds[-1]["need"] == 1)
	check("a laceration takes one, two or three bandages", needs.keys().size() == 3, str(needs))
	p.wounds = [{"part": "arms", "type": "bite", "treated": false, "age": 0.0, "heal": 0.0, "need": 2}]
	p.inv.add("bandage", 2)
	p.treat_wound(p.wounds[0])
	check("one bandage of two leaves it bleeding", not p.wounds[0]["treated"] and p.wound_bleed(p.wounds[0]) > 0.0)
	p.treat_wound(p.wounds[0])
	check("the second closes it", p.wounds[0]["treated"] and p.inv.count_of("bandage") == 0)
	p.bandage_luck = false
	p.wounds.clear()
	var gained := regen({})
	check("health comes back by itself", near(gained, 100.0 * p.REGEN_RATE), str(gained))
	gained = regen({"hunger": 100.0})
	check("and faster well fed", near(gained, 100.0 * p.REGEN_FED_RATE), str(gained))
	gained = regen({"_idle_t": p.IDLE_AFTER})
	check("and faster when idle", near(gained, 100.0 * p.REGEN_RATE * p.IDLE_REGEN_MULT), str(gained))
	for hurt in [{"sick": 500.0}, {"infected": true}]:
		gained = regen(hurt)
		check("no healing under %s, so it hurts" % str(hurt), gained < 0.0, str(gained))
	for bad in [{"hunger": 0.0}, {"thirst": 0.0}, {"fatigue": 0.0}]:
		gained = regen(bad)
		check("no healing with %s" % str(bad), gained < 0.0, str(gained))
	p._add_wound("arms", "bite")
	gained = regen({})
	check("bleeding outruns healing", gained < 0.0, str(gained))
	p.wounds[0]["treated"] = true
	gained = regen({})
	check("a bandaged wound lets health come back", gained > 0.0, str(gained))
	p.wounds.clear()
	p.health = 100.0


func check_quiet(name: String, cond: bool) -> void:
	if not cond:
		check(name, cond)


## Health gained over 100 seconds from half health, fed 50 and well otherwise but for `state`.
func regen(state: Dictionary) -> float:
	p.health = 50.0
	p.hunger = 50.0
	p.thirst = 100.0
	p.fatigue = 100.0
	p.sick = 0.0
	p.infected = false
	p.heat = 1.0
	for k in state:
		p.set(k, state[k])
	p._idle_t = 0.0  # not idle unless asked for
	if state.has("_idle_t"):
		p._idle_t = state["_idle_t"]
		p._idle_at = p.position
		p._attack_cd = 0.0
	p._tick_wounds_and_survival(100.0)
	var gained: float = p.health - 50.0
	p.clear_infection()
	p.sick = 0.0
	return gained


## True when a zombie `dist` m away and looking at the player takes up the chase.
func seen_from(dist: float) -> bool:
	p.position = SPOT
	var z := zombie(SPOT + EAST * dist)
	z.rotation.y = -PI * 0.5
	z._physics_process(0.016)
	var seen: bool = z._chased == p
	z.free()
	return seen


## True when a zombie `dist` m away hears the player's sprinting feet.
func heard_from(dist: float) -> bool:
	p.position = SPOT
	var z := zombie(SPOT + EAST * dist)
	p._sprint_noise_t = 0.0
	sprint_drain()
	var heard: bool = z._investigate_t > 0.0
	z.free()
	return heard


func wall_hp() -> int:
	var bid: int = world._next_id
	world.request_place.rpc_id(1, "wall", SPOT + Vector3(0, 0, 5), 0.0, 20, {})
	var hp: int = world.built[bid]["hp"]
	world._remove_built(bid)
	return hp


func barricade_hp() -> int:
	made += 1
	var id := "prof_door_%d" % made
	world.request_barricade.rpc_id(1, id, 40)
	return world.door_barricade[id]


## The bag holds exactly what a carpenter needs for a barricade kit.
func kit_materials() -> void:
	p.inv.clear()
	p.inv.add("hammer", 1)
	p.inv.add("plank", 2)
	p.inv.add("nails", 5)


func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.001


func ratio(name: String, got: float, base: float, want: float) -> void:
	check(name, base > 0.0 and near(got / base, want), "got %f, baseline %f, want x%.2f" % [got, base, want])


func _run() -> void:
	await process_frame
	load("res://scripts/break_in.gd").forced = 0  # OPEN: no locked or boarded doors
	root.get_node("/root/SaveSystem").dir = "user://professions_test_saves"  # never touch real saves
	root.get_node("/root/GameState").map_name = "lab"
	var net = root.get_node("/root/Net")
	net.pending_load = {}
	net.host(18986, 1, true)
	change_scene_to_file("res://scenes/world.tscn")
	for i in 1200:
		await process_frame
		p = get_first_node_in_group("local_player")
		if p != null:
			p.headshots = false
			p.wound_luck = false
		if p != null and current_scene._world_ready:
			break
	check("lab world loads", p != null)
	if p == null:
		_end()
		return
	world = current_scene
	become(NONE)
	p.invulnerable = true
	world._spawn_timer = 1.0e9
	p.position = SPOT
	await frames(120)
	for z in get_nodes_in_group("zombies"):
		z.free()

	# The baseline.
	var xp := xp_gain("combat")
	var stamina := sprint_drain()
	var body := survival_drain()
	var speed := walk_speed()
	var carry: float = p.inv.max_weight
	var punch: int = await punch_damage()
	var effort := punch_cost()
	var wall := wall_hp()
	var bars := barricade_hp()
	check("no profession sees and is heard at the usual distances", seen_from(12.5) and heard_from(9.0))
	var kit: Dictionary = root.get_node("/root/ItemDB").RECIPES.filter(func(r): return r["out"] == "barricade_kit")[0]
	kit_materials()
	check("a barricade kit costs more than that without a saving", not p.can_craft(kit))

	become("unemployed")
	for s in p.skills.NAMES:
		ratio("unemployed: %s XP 25%% slower" % s, xp_gain(s), xp, 0.75)
	check("unemployed: 20% more health", near(p.max_health, 120.0))
	check("unemployed: stamina and punches as usual", near(sprint_drain(), stamina) and near(punch_cost(), effort))
	_check_regen()

	become("security_guard")
	check("security guard: melee hits are as usual", await punch_damage() == punch, "baseline %d" % punch)
	p.skills.reset()
	var guard_shot: int = await shot_damage()
	become(NONE)
	var plain_shot: int = await shot_damage()
	check("security guard: guns do 15% more", plain_shot > 0 and guard_shot == int(plain_shot * 1.15),
		"%d against %d" % [guard_shot, plain_shot])
	become("security_guard")
	ratio("security guard: rest drains 25% faster", survival_drain()["fatigue"], body["fatigue"], 1.25)
	check("security guard: zombies notice as usual", p.CharData.mod("security_guard", "notice") == 1.0)

	become("athlete")
	check("athlete: 20% more stamina, health as usual", near(p.max_stamina, 120.0) and near(p.max_health, 100.0))
	ratio("athlete: stamina drains 20% slower", sprint_drain(), stamina, 0.8)
	p.skills.reset()
	ratio("athlete: a punch costs 20% less stamina", punch_cost(), effort, 0.8)
	ratio("athlete: food drains 20% faster", survival_drain()["hunger"], body["hunger"], 1.2)

	become("burglar")
	check("burglar: noticed from 20% less far by sight", not seen_from(12.5) and seen_from(10.5))
	check("burglar: noticed from 20% less far by sound", not heard_from(9.0) and heard_from(7.5))
	ratio("burglar: carries 15% less", p.inv.max_weight, carry, 0.85)

	ratio("burglar: moves 15% faster", walk_speed(), speed, 1.15)
	check("burglar: the buff says so", p.CharData.PROFESSIONS["burglar"]["buff"] == "Moves 15% faster, and zombies must be 20% closer to notice you")

	become("park_ranger")
	var d := survival_drain()
	ratio("park ranger: food drains 15% slower", d["hunger"], body["hunger"], 0.85)
	ratio("park ranger: water drains 15% slower", d["thirst"], body["thirst"], 0.85)
	check("park ranger: walls 15% weaker", wall_hp() == roundi(wall * 0.85), "%d of %d" % [wall_hp(), wall])
	check("park ranger: barricades 15% weaker", barricade_hp() == roundi(bars * 0.85), str(bars))

	become("carpenter")
	check("carpenter: 15% more health", near(p.max_health, 115.0) and near(p.max_stamina, 100.0))
	p.create_character({"profession": "carpenter"})
	check("carpenter: starts full at 115", near(p.health, 115.0))
	p.health = 50.0
	p.wake_up()
	check("carpenter: wakes up at 115", near(p.health, 115.0))
	become("carpenter")
	ratio("carpenter: runs 10% slower", walk_speed(), speed, 0.9)
	kit_materials()
	check("carpenter: a barricade kit costs 2 planks and 5 nails", p.can_craft(kit))
	p.craft(kit)
	check("carpenter: crafting takes the reduced amounts", p.inv.count_of("barricade_kit") == 1
		and p.inv.count_of("plank") == 0 and p.inv.count_of("nails") == 0)
	check("carpenter: no recipe costs nothing of a material", root.get_node("/root/ItemDB").RECIPES.all(
		func(r): return r["ins"].keys().all(func(id): return p.recipe_ins(r)[id] >= 1)))
	check("carpenter: one of a material stays one", p.recipe_ins({"ins": {"plank": 1}})["plank"] == 1)

	# The modifiers come back with a save.
	become("burglar")
	var saved: Dictionary = p.to_save()
	become("unemployed")
	p.load_save(saved)
	ratio("a loaded burglar still carries less", p.inv.max_weight, carry, 0.85)
	check("a loaded burglar gains XP as usual", near(xp_gain("combat"), xp))

	_check_starting_items()
	_check_ailments()

	_check_looks()
	_check_wearing()

	# Shown on the character screen and the skills screen.
	var editor = load("res://scripts/character_editor.gd").new()
	root.add_child(editor)
	editor.setup({})
	p.hud._refresh_skills()
	for id in p.CharData.PROFESSIONS:
		var prof: Dictionary = p.CharData.PROFESSIONS[id]
		editor._choose("profession", id)  # one job is shown at a time
		var shown := _texts(editor)
		check("%s: buff and debuff on the character screen" % id,
			shown.contains(prof.get("buff", "?")) and shown.contains(prof.get("debuff", "?")))
		p.profession = id
		p.hud._refresh_skills()
		await process_frame
		var skills_text := _texts(p.hud._skills_box)
		check("%s: buff and debuff on the skills screen" % id,
			skills_text.contains(prof.get("buff", "?")) and skills_text.contains(prof.get("debuff", "?")))
	editor.free()
	_end()


## Health lost over 10 s with only what `setup` puts on the player.
func health_lost(setup: Callable) -> float:
	p.wounds.clear()
	p.sick = 0.0
	p.clear_infection()
	p.hunger = 100.0
	p.thirst = 100.0
	p.fatigue = 100.0
	p.health = 90.0
	p._idle_t = 0.0
	setup.call()
	var heals: bool = not p.infected and p.sick <= 0.0  # illness stops healing
	p._tick_wounds_and_survival(10.0)
	var lost: float = 90.0 - p.health + (p.REGEN_FED_RATE * 10.0 if heals else 0.0)  # well fed, it heals meanwhile
	p.wounds.clear()
	p.sick = 0.0
	p.clear_infection()
	p.health = 100.0
	return lost


func wound_lost(type: String, age: float) -> float:
	return health_lost(func(): p.wounds.append({"part": "legs", "type": type, "treated": false, "age": age, "heal": 0.0}))


## Bleeding, sickness and infection: how fast they hurt and how long they last.
func _check_ailments() -> void:
	become(NONE)
	var stopped := 0
	var healed := 0
	var cleared := 0
	for i in 400:
		p.wounds = [{"part": "arms", "type": "laceration", "treated": false, "age": 0.0, "heal": 0.0},
			{"part": "legs", "type": "scratch", "treated": false, "age": 0.0, "heal": 0.0},
			{"part": "torso", "type": "bite", "treated": false, "age": 0.0, "heal": 0.0}]
		p.infect("arms")
		p._recover()
		stopped += int(p.wounds[0].get("stopped", false))
		healed += int(not p.wounds.any(func(w): return w["type"] == "scratch"))
		cleared += int(not p.infected)
		check_quiet("a bite never gets better by itself", p.wounds.any(func(w): return w["type"] == "bite" and p.wound_bleed(w) > 0.0))
	check("bleeding, scratches and an early infection sometimes clear", stopped > 30 and stopped < 100 and healed > 15
		and healed < 75 and cleared > 0 and cleared < 30, "%d %d %d" % [stopped, healed, cleared])
	p.clear_infection()
	p.wound_luck = true
	var festered := 0
	for i in 500:
		p.wounds = [{"part": "legs", "type": "scratch", "treated": false, "age": 59.0, "heal": 0.0}]
		p.health = 100.0
		p._recover_t = 0.0
		p._tick_wounds_and_survival(2.0)
		if p.infected:
			festered += 1
			check_quiet("and says a scratch did it", p.infected_from == "scratch" and p.infected_part == "legs")
			p.clear_infection()
		p.wounds[0]["treated"] = true
		p.wounds[0]["age"] = 59.0
		p._tick_wounds_and_survival(2.0)
		check_quiet("a bandaged scratch never does", not p.infected)
	p.wound_luck = false
	check("an unbandaged scratch sometimes infects", festered > 15 and festered < 80, str(festered))
	p.infect("arms")
	p.infection_t = p.INFECTION_SERIOUS_AFTER
	for i in 400:
		p._recover()
	check("a serious infection never does", p.infected)
	p.clear_infection()
	p.wounds.clear()
	check("a scratch bleeds 0.02 a second for 30 s", near(wound_lost("scratch", 0.0), 0.2) and near(wound_lost("scratch", 30.0), 0.0))
	check("a laceration bleeds 0.06 a second", near(wound_lost("laceration", 0.0), 0.6) and near(wound_lost("laceration", 79.0), 0.6))
	check("a laceration stops bleeding by itself after 90 s", near(wound_lost("laceration", 90.0), 0.0))
	check("a bite wound bleeds 0.1 a second and does not stop", near(wound_lost("bite", 0.0), 1.0) and near(wound_lost("bite", 250.0), 1.0))
	check("sickness drains 0.05 a second", near(health_lost(func(): p.sick = 100.0), 0.5))
	check("sickness times and infection chance", p.SICK_ROTTEN == 60.0 and p.SICK_RISKY == 40.0 and p.INFECT_CHANCE == 0.07)
	p.sick = 1.0
	p.heat = 1.0
	check("sickness raises thirst by half", near(p._thirst_mult(), 1.5))
	p.sick = 0.0
	_check_infection()


func antibiotics() -> void:
	p.inv.add("antibiotics", 1)
	for s in p.inv.stacks:
		if s["id"] == "antibiotics":
			p.use_stack(s)
			return


func infection_chip() -> Dictionary:
	for e in p.status_effects():
		if e["id"] == "infected":
			return e
	return {}


## An infection turns serious after 600 s untreated, and then needs two doses.
func _check_infection() -> void:
	p.inv.clear()
	check("an early infection drains 0.02 a second", near(health_lost(func(): p.infected = true), 0.2))
	check("a serious one drains 0.1 a second", near(health_lost(func():
		p.infected = true
		p.infection_t = 600.0), 1.0))
	p.infected = true
	p._tick_wounds_and_survival(599.0)
	check("still early at 599 s", not p.infection_serious() and infection_chip()["name"] == "Infected (early)")
	antibiotics()
	check("one dose cures an early infection", not p.infected and p.infection_t == 0.0 and p.inv.count_of("antibiotics") == 0)
	p.infected = true
	p._tick_wounds_and_survival(600.0)
	check("serious after 600 s", infection_chip()["name"] == "Infected (serious)" and infection_chip()["cure"].contains("two doses"))
	antibiotics()
	check("the first dose only half cures a serious one", p.infected and p.infection_doses == 1 and p.infection_t == 600.0
		and infection_chip()["name"] == "Infected (half cured)")
	var saved: Dictionary = p.to_save()
	p.clear_infection()
	p.load_save(saved)
	check("stage and dose are saved", p.infected and p.infection_t == 600.0 and p.infection_doses == 1)
	antibiotics()
	check("the second dose cures it", not p.infected and p.infection_doses == 0 and p.infection_t == 0.0)
	saved["infected"] = true
	saved.erase("infection_t")
	saved.erase("infection_doses")
	p.load_save(saved)
	check("an older save loads as early stage", p.infected and not p.infection_serious() and p.infection_doses == 0)
	p.infection_t = 700.0
	p.infection_doses = 1
	p.wake_up()
	check("respawn resets the infection", not p.infected and p.infection_t == 0.0 and p.infection_doses == 0)
	p.health = 100.0


## Facial hair and its colour, the clothes the old outfits used, and a body that builds in every style.
func _check_looks() -> void:
	var data = p.CharData
	check("facial hair is kept and junk is not", data.sanitize({"beard": "goatee"})["beard"] == "goatee"
		and data.sanitize({"beard": "wig"})["beard"] == "none" and data.sanitize({})["beard"] == "none")
	check("facial hair colour is kept", data.sanitize({"hair_color": "#1b1410", "beard_color": "#a8321c"})["beard_color"] == "#a8321c")
	check("an old save's facial hair keeps the hair colour", data.sanitize({"hair_color": "#d8b45c"})["beard_color"] == "#d8b45c")
	# What the removed outfits wore: [style key, style, colour key, colour], each still an ordinary choice.
	var styles := {"top_style": data.TOP_STYLES, "legs_style": data.LEG_STYLES, "shoes": data.SHOE_STYLES}
	var colors := {"top": data.TOP_COLORS, "legs": data.LEG_COLORS, "shoe_color": data.SHOE_COLORS}
	var gone := ""
	for piece in [["top_style", "tank", "top", "#d6d6d6"], ["top_style", "uniform", "top", "#2a3f6b"], ["top_style", "polo", "top", "#c24a4a"],
			["top_style", "hoodie", "top", "#3a3a3a"], ["top_style", "uniform", "top", "#2e6f40"], ["top_style", "vest", "top", "#e07a2a"],
			["legs_style", "shorts", "legs", "#35384f"], ["legs_style", "trousers", "legs", "#1c1c24"], ["legs_style", "joggers", "legs", "#1c1c24"],
			["legs_style", "cargo", "legs", "#a89674"], ["legs_style", "work", "legs", "#2f4a7a"], ["shoes", "slippers", "shoe_color", "#2f4a7a"],
			["shoes", "boots", "shoe_color", "#211f1f"], ["shoes", "high_tops", "shoe_color", "#eeeeee"], ["shoes", "sneakers", "shoe_color", "#211f1f"],
			["shoes", "boots", "shoe_color", "#4a3320"], ["shoes", "boots", "shoe_color", "#8a6a48"]]:
		if not styles[piece[0]].has(piece[1]) or not colors[piece[2]].has(piece[3]):
			gone += str(piece)
	check("every piece of the old outfits can be chosen", gone == "", gone)
	var model = load("res://scripts/character_model.gd").new()
	root.add_child(model)
	model.setup(Color.RED, Color.BLUE)
	var empty := ""
	for pair in [["hair_style", data.HAIR_STYLES], ["beard", data.BEARDS], ["top_style", data.TOP_STYLES],
			["legs_style", data.LEG_STYLES], ["shoes", data.SHOE_STYLES], ["build", data.BUILDS], ["hat", data.HATS],
			["glasses", data.GLASSES], ["belt", data.BELTS], ["back", data.BACKS], ["slung", data.SLUNGS]]:
		for value in pair[1]:
			var look: Dictionary = data.defaults()
			look[pair[0]] = value
			model.dress(data.sanitize(look))
			if model._torso.mesh == null or model._head.mesh.get_surface_count() == 0:
				empty += value + " "
	check("every style builds a body", empty == "", empty)
	var old_look: Dictionary = data.sanitize({"glasses": "glasses", "hat": "cap", "top": "#c24a4a", "hair_color": "#123abc"})
	check("an old look loads unchanged, its hat in its own colour", old_look["glasses"] == "glasses" and old_look["hat_color"] == ""
		and old_look["top"] == "#c24a4a" and old_look["hair_color"] == "#123abc", str(old_look))
	check("any colour is kept and junk is not", data.sanitize({"hat_color": "#12AB9f"})["hat_color"] == "#12ab9f"
		and data.sanitize({"hat_color": "red"})["hat_color"] == "")
	var sent: Dictionary = data.defaults()
	sent.merge({"glasses": "aviator", "hat": "cap", "hat_color": "#12ab9f"}, true)
	var got: Dictionary = data.sanitize(data.extra_into(data.extra_of(sent), {}))
	check("glasses and hat colour reach the other players", got["glasses"] == "aviator" and got["hat_color"] == "#12ab9f", str(got))
	var seen := {}
	for value in data.GLASSES:
		var look: Dictionary = data.defaults()
		look["glasses"] = value
		model.dress(look)
		seen[model._head.mesh] = true
	var capped: Dictionary = data.defaults()
	capped["hat"] = "cap"
	model.dress(capped)
	var own: Mesh = model._head.mesh
	capped["hat_color"] = "#2a3f6b"
	model.dress(capped)
	var heads := {}
	var lost := ""
	for value in data.HATS:
		var look: Dictionary = data.defaults()
		look["hat"] = value
		model.dress(look)
		heads[model._head.mesh] = true
		if data.extra_into(data.extra_of(look), {})["hat"] != value or not data.HAT_LABELS.has(value) \
				or (value != "none" and not data.HAT_OWN.has(value)):
			lost += value + " "
	check("each hat has its own head, a name, a colour and reaches the others", heads.size() == data.HATS.size() and lost == "", lost)
	check("each glasses and each hat colour has its own head", seen.size() == data.GLASSES.size() and model._head.mesh != own)
	var through := ""
	var styles_seen := {}
	for hair in data.HAIR_STYLES:
		var look: Dictionary = data.defaults()
		look["hair_style"] = hair
		model.dress(look)
		styles_seen[model._head.mesh] = true
		look["hat"] = "cap"
		model.dress(look)
		if model._head.mesh.get_aabb().end.y > 0.17:  # the cap's crown is the highest thing
			through += hair + " "
	check("no hair stands through a cap", through == "", through)
	check("each hair style has its own head", styles_seen.size() == data.HAIR_STYLES.size() and data.HAIR_STYLES.all(
		func(h): return data.HAIR_STYLE_LABELS.has(h) and data.sanitize({"hair_style": h})["hair_style"] == h))
	var wheels := ""
	for pair in [[data.HAIR_WHEEL, data.HAIR_COLORS], [data.CLOTH_WHEEL, data.TOP_COLORS + data.LEG_COLORS + data.SHOE_COLORS]]:
		for color in pair[1]:
			if not pair[0].has(color):
				wheels += color + " "
	check("the wheels hold every colour there was before", wheels == "", wheels)
	model.free()


## Belts, bags, clothes worn over the creator's choices, and the string that carries them to the other players.
func _check_wearing() -> void:
	var data = p.CharData
	p.create_character({"profession": "park_ranger", "build": "heavy", "hat": "salakot"})
	var base: float = p.inv.max_weight
	var put := func(id: String) -> Dictionary:
		p.inv.add(id, 1)
		var s: Dictionary = p.inv.stacks[-1]
		p.wear_stack(s)
		return s
	check("a plain character carries 45 kg and its fitness", is_equal_approx(base, 45.0 + 3.0 * p.skills.lvl("fitness")), str(base))
	put.call("tool_belt")
	put.call("school_backpack")
	check("a belt and a bag add their kilos", is_equal_approx(p.inv.max_weight, base + 16.0), str(p.inv.max_weight))
	put.call("belt_bag")
	var pack: Dictionary = put.call("hiking_pack")
	check("one belt and one bag at a time", is_equal_approx(p.inv.max_weight, base + 21.0), str(p.inv.max_weight))
	p.inv.equipped = {}  # a new character starts with the axe in hand
	p._update_look()
	var look: Dictionary = data.sanitize(p.look_data())
	check("they show on the body, with what the creator chose", look["belt"] == "belt_bag" and look["back"] == "hiking"
		and look["build"] == "heavy" and look["hat"] == "salakot", str(look))
	check("the long weapon not in hand is on the back", look["slung"] == "axe", look["slung"])
	p.equip_stack(p.inv.stacks.filter(func(s): return s["id"] == "axe")[0])
	check("in hand it is not", data.sanitize(p.look_data())["slung"] == "none")
	put.call("cap")
	check("a worn cap goes over the chosen hat", data.sanitize(p.look_data())["hat"] == "cap")
	p.drop_stack(pack)
	check("a dropped bag takes its kilos along", is_equal_approx(p.inv.max_weight, base + 3.0), str(p.inv.max_weight))
	put.call("jeans")
	put.call("duster")
	check("a duster goes over the bottoms", p.inv.worn["legs"]["id"] == "jeans" and p.look_top_style == "duster" and p.look_legs_style == "jeans")
	put.call("jersey_shorts")
	check("and bottoms can be changed under it", p.inv.worn["torso"]["id"] == "duster" and p.look_legs_style == "jersey_shorts")
	for gender in data.GENDERS:
		var under: Dictionary = data.defaults()
		under.merge({"gender": gender, "top_style": "duster", "top": "#b05a78", "legs_style": "trousers", "legs": "#35384f"}, true)
		var m = load("res://scripts/character_model.gd").new()
		root.add_child(m)
		m.setup(Color.RED, Color.BLUE)
		m.dress(under)
		var drawn: Mesh = m._whole[m._leg_meshes[0]]
		under["legs"] = "#c59b34"
		m.dress(under)
		check("%s: the chosen bottom is drawn under the duster" % gender, m._whole[m._leg_meshes[0]] != drawn and m._look["legs_style"] == "trousers")
		m.free()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(p.to_save()))
	p.load_save(saved)
	check("belt and bag survive a save", is_equal_approx(p.inv.max_weight, base + 3.0) and p.inv.worn["belt"]["id"] == "belt_bag")
	var old: Dictionary = data.sanitize(data.extra_into("slim,cap,round,towel,belt,sling,none,#112233", {}))
	check("a look saved with the face towel loads without it, the rest in place", not old.has("towel") and old["belt"] == "belt"
		and old["back"] == "sling" and old["hat_color"] == "#112233" and data.extra_of(old).split(",")[3] == "none", str(old))
	check("junk from another device is dropped", data.sanitize(data.extra_into("giant,crown,,,x", {}))["build"] == "average"
		and data.sanitize(data.extra_into("giant,crown", {}))["hat"] == "none")
	var model_script = load("res://scripts/character_model.gd")
	var locals := {}
	for i in 200:
		var m = model_script.new()
		root.add_child(m)
		m.setup_dead("zombie%d" % i)
		var who := str(m._look.get("local", ""))
		if who != "":
			locals[who] = m._torso.mesh != null and m._head.mesh != null
		m.free()
	check("zombies dress as all five locals", locals.size() == 5 and not locals.values().has(false), str(locals))


## What a new character of each changed profession holds, the common items included.
func _check_starting_items() -> void:
	var wanted := {
		"unemployed": {"water_bottle": 1, "knife": 1, "bandage": 0, "canned_beans": 0, "crackers": 0},
		"security_guard": {"pistol": 1, "boots": 1, "bandage": 1, "bat": 0, "ammo_9mm": 0, "water_bottle": 0},
		"athlete": {"bat": 1, "water_bottle": 2, "bandage": 0, "crackers": 0},
		"burglar": {"crowbar": 1, "lockpick": 1, "cloth": 2, "beanie": 1, "knife": 0, "bandage": 0},
		"park_ranger": {"axe": 1, "first_aid_kit": 1, "bandage": 0, "knife": 0, "canned_beans": 0},
		"carpenter": {"hammer": 1, "nails": 25, "plank": 2, "water_bottle": 0},
	}
	var db = root.get_node("/root/ItemDB")
	for prof in wanted:
		p.create_character({"profession": prof})
		var bad := ""
		for id in wanted[prof]:
			if p.inv.count_of(id) != wanted[prof][id]:
				bad += "%s=%d " % [id, p.inv.count_of(id)]
		# Everything in the list got into the bag.
		for it in p.CharData.PROFESSIONS[prof]["items"]:
			if p.inv.count_of(it[0]) < it[1]:
				bad += "missing %s " % it[0]
		check("%s: starting items" % prof, bad == "", bad)
		if prof == "security_guard":
			var gun: Array = p.inv.stacks.filter(func(s): return s["id"] == "pistol")
			check("security guard: the pistol has 12 rounds and is new", gun.size() == 1
				and db.loaded(int(gun[0]["dur"])) == 12
				and db.dur_now(int(gun[0]["dur"])) == int(db.info("pistol")["durability"]))


func _texts(n: Node) -> String:
	var out := ""
	if (n is Label or n is Button) and not n.is_queued_for_deletion():
		out += n.text + "\n"
	for c in n.get_children():
		out += _texts(c)
	return out


func _end() -> void:
	print("---- professions unit done: ", fails, " failure(s) ----")
	quit(1 if fails > 0 else 0)
