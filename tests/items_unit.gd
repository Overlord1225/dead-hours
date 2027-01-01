extends SceneTree
## Headless unit test for batch 5: item descriptions and ground models, clothes that tear, stones, pockets of bodies
## and wreck trunks (data only; tools/item_shots.gd plays them in the game).
## Run: godot --headless --path <project> --script res://tests/items_unit.gd

var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _process(_delta: float) -> bool:
	var db = root.get_node("/root/ItemDB")
	var text = load("res://scripts/item_text.gd")
	var models = load("res://scripts/item_models.gd")
	var weapons = load("res://scripts/weapon_models.gd")
	var extras = load("res://scripts/loot_extras.gd")

	check("the tirador is now the Slingshot, under the same id", db.item_name("tirador") == "Slingshot")
	var names := {"arnis": "Fighting stick", "balisong": "Butterfly knife", "sibat": "Spear", "kampilan": "Greatsword",
		"sumpit": "Blowgun", "paltik": "Homemade pistol", "bolo": "Cleaver", "dart": "Blowgun dart"}
	for w in names:
		check("%s is called %s" % [w, names[w]], db.item_name(w) == names[w], db.item_name(w))
	var old: Array = db.ITEMS.keys().filter(func(id):
		var shown: String =(db.item_name(id) + " " + text.about(id)).to_lower()
		return ["arnis", "balisong", "sibat", "kampilan", "sumpit", "paltik", "bolo", "itak"].any(func(word): return RegEx.create_from_string("\\b%s\\b" % word).search(shown) != null))
	check("no item text uses the old words", old.is_empty(), str(old))
	var cleaver: AABB = weapons.mesh_of("bolo").get_aabb()
	var machete: AABB = weapons.mesh_of("machete").get_aabb()
	check("the cleaver is shorter and much broader than the machete", cleaver.end.y < machete.end.y - 0.15 and cleaver.size.x > machete.size.x * 2.0,
		"%s %s" % [cleaver, machete])
	var silent: Array =db.ITEMS.keys().filter(func(id): return text.about(id) == "")
	check("every item has a description", silent.is_empty(), str(silent))
	var long: Array = (db.ITEMS.keys() + ["key:sedan:v1"]).filter(func(id):
		var said: String = text.about(id)
		return said.length() > 70 or not said.ends_with(".") or RegEx.create_from_string("[.!?]").search_all(said).size() != 1)
	check("every description is one short sentence", long.is_empty(), str(long))
	var bare: Array = db.ITEMS.keys().filter(func(id): return (id == "stone" or not weapons.has(id)) and models.item_mesh(id).get_surface_count() == 0)
	check("every other item has a model on the ground", bare.is_empty(), str(bare))
	check("a key has one too", models.item_mesh("key:sedan:v1").get_surface_count() == 1)
	var flat := ""
	for id in db.ITEMS:
		if weapons.has(id):
			continue
		var box: AABB = models.item_mesh(id).get_aabb()
		if box.position.y < -0.03 or box.size.y > 0.6 or maxf(box.size.x, box.size.z) > 0.9:
			flat += "%s %s " % [id, box]
	check("models rest on the ground and stay small", flat == "", flat)

	var wrong: Array = db.ITEMS.keys().filter(func(id): return db.ITEMS[id].has("tear") and db.ITEMS[id]["type"] != "clothing")
	check("only clothes tear", wrong.is_empty() and int(db.ITEMS["jeans"]["tear"]) > 0 and not db.ITEMS["boots"].has("tear"))

	for t in ["garage", "trunk", "classroom", "warehouse", "hardware"]:
		check("stones can be found: " + t, db.LOOT[t].any(func(e): return e[0] == "stone"))
	# The shares of a garage before the stones: 9mm 2 and shells 2 of the weights then.
	var total := 0
	var nine := 0
	var shells := 0
	for e in db.LOOT["garage"]:
		total += int(e[1])
		nine += int(e[1]) if e[0] == "ammo_9mm" else 0
		shells += int(e[1]) if e[0] == "ammo_shell" else 0
	var old_total := total - 3 - 2
	check("a garage gives no less ammunition than before", float(nine) / total >= 2.0 / old_total and float(shells) / total >= 2.0 / old_total,
		"%d %d %d" % [nine, shells, total])

	var tables := {}
	for i in 3000:
		tables[extras.body_table("z%d" % i)] = true
	check("bodies differ by what they wore", tables.size() == 6, str(tables.keys()))
	var found := 0
	var ammo := 0
	for i in 4000:
		var items: Array = extras.body_items(db, "z%d" % i, 5, "c_%d" % i)
		if not items.is_empty():
			found += 1
		if items.any(func(s): return str(s["id"]).begins_with("ammo_")):
			ammo += 1
	check("about a third of bodies have something", found > 1200 and found < 1600, str(found))
	check("and ammunition is rare", ammo > 0 and ammo < 200, str(ammo))
	check("the same body holds the same", str(extras.body_items(db, "z1", 5, "c_1")) == str(extras.body_items(db, "z1", 5, "c_1")))

	var id: String = extras.wreck_id(Vector2(12.34, -56.78))
	check("a wreck's id holds its place", id == "wreck_123_-568" and extras.wreck_pos(id).distance_to(Vector3(12.3, 0.0, -56.8)) < 0.01, id)
	var stuck := 0
	for i in 1000:
		stuck += int(extras.stuck(5, "wreck_%d_1" % i))
	check("some trunks are jammed", stuck > 320 and stuck < 480, str(stuck))

	var roads: Array = [Rect2(0, 10, 32, 6)]
	var chunks := 0
	var off := true
	for x in 500:
		var s: Dictionary = extras.stones(5, Vector2i(x, 0), 32, [Rect2(x * 32, 10, 32, 6)], func(_p): return true)
		if s.is_empty():
			continue
		chunks += 1
		var at: Vector2 = s["at"]
		off = off and (at.y < 10.0 or at.y > 16.0) and absf(at.y - 13.0) < 5.0 and s["count"] >= 3 and s["count"] <= 8
	check("stones lie beside roads in some chunks", chunks > 200 and chunks < 300 and off, "%d %s" % [chunks, off])
	check("not where nothing may lie, nor without a road", extras.stones(5, Vector2i.ZERO, 32, roads, func(_p): return false).is_empty()
		and extras.stones(5, Vector2i.ZERO, 32, [], func(_p): return true).is_empty())
	_more_items(db, weapons)
	print("%d failed" % fails)
	quit(1 if fails > 0 else 0)
	return true


## The second batch of things: each is there, has a picture, a weight, a model and somewhere to be found.
const ADDED := {"food": ["canned_sardines", "canned_meat", "instant_noodles", "banana", "chocolate_bar", "raw_fish", "cooked_fish",
		"juice_box", "energy_drink"],
	"medical": ["penicillin", "stomach_pills", "trauma_kit"],
	"supplies": ["duct_tape", "rope", "scrap_metal", "wire", "saw", "screwdriver"],
	"clothing": ["hoodie", "long_sleeve", "work_vest", "work_pants", "shorts", "rubber_boots", "slippers", "duffel_bag"],
	"firearm": ["revolver", "carbine", "sawed_off"],
	"melee": ["hatchet", "frying_pan", "golf_club", "sledgehammer", "nightstick", "pitchfork"]}


func _more_items(db: Node, weapons) -> void:
	var ui = load("res://scripts/ui.gd")
	var chars = load("res://scripts/character_data.gd")
	var extras = load("res://scripts/character_extras.gd")
	var ids: Array = []
	for group in ADDED:
		ids.append_array(ADDED[group])
	var absent: Array = ids.filter(func(id): return not db.ITEMS.has(id))
	check("the new items exist", absent.is_empty(), str(absent))
	if not absent.is_empty():
		return
	var nowhere: Array = ids.filter(func(id):
		return not (db.LOOT.values() + db.TAG_LOOT.values()).any(func(t): return t.any(func(e): return e[0] == id)) \
			and not db.COOK.any(func(c): return c["out"] == id))
	check("each new item can be found or cooked", nowhere.is_empty(), str(nowhere))
	var weightless: Array = ids.filter(func(id): return float(db.ITEMS[id].get("weight", 0.0)) <= 0.0)
	check("each new item has a weight", weightless.is_empty(), str(weightless))
	var unmodelled: Array = (ADDED["firearm"] + ADDED["melee"]).filter(func(id):
		return not weapons.has(id) or weapons.mesh_of(id).get_surface_count() == 0)
	check("each new weapon has a model in the hand", unmodelled.is_empty(), str(unmodelled))
	var unpictured: Array = ids.filter(func(id):
		return ui.item_icon(id, 64).get_image().get_used_rect().size.x < 8)
	check("each new item has a picture", unpictured.is_empty(), str(unpictured))
	# Every item its own picture: no two alike, nor nearly so.
	var seen: Array = []
	var alike := ""
	var began := Time.get_ticks_msec()
	for id in db.ITEMS:
		var data: PackedByteArray = ui.item_icon(id, 48).get_image().get_data()
		for other in seen:
			var differ := 0
			for i in range(0, data.size(), 4):
				if absi(data[i] - other[1][i]) + absi(data[i + 1] - other[1][i + 1]) + absi(data[i + 2] - other[1][i + 2]) + absi(data[i + 3] - other[1][i + 3]) > 40:
					differ += 1
			if differ < 60:  # of 2304 pixels
				alike += "%s=%s(%d) " % [id, other[0], differ]
		seen.append([id, data])
	print("      %d pictures in %d ms" % [seen.size(), Time.get_ticks_msec() - began])
	check("every item has its own picture", alike == "", alike)
	var undrawn: Array = ADDED["clothing"].filter(func(id):
		var info: Dictionary = db.ITEMS[id]
		var styles: Array = {"torso": chars.TOP_STYLES, "legs": chars.LEG_STYLES, "feet": chars.SHOE_STYLES, "back": chars.BACKS}[info["slot"]]
		return not styles.has(info["style"]))
	check("new clothes are drawn in a style the body knows", undrawn.is_empty(), str(undrawn))
	var slung: Array = chars.SLUNGS.filter(func(id): return id != "none" and not extras.SLUNG.has(id))
	check("every weapon shown on the back can be drawn there", slung.is_empty() and chars.SLUNGS.has("carbine"), str(slung))
	var used: Array = ["duct_tape", "rope", "scrap_metal", "wire", "saw", "screwdriver"].filter(func(id):
		return not db.RECIPES.any(func(r): return r["ins"].has(id) or r["tool"] == id))
	check("each new tool or material is used in a recipe", used.is_empty(), str(used))
	check("a screwdriver hotwires a car", load("res://scripts/vehicle_db.gd").HOTWIRE_TOOLS.has("screwdriver"))
