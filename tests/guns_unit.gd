extends SceneTree
## Headless unit test for the full gun set (data, models, pictures and loot; no scene).
## Run: godot --headless --path <project> --script res://tests/guns_unit.gd

const Combat := preload("res://scripts/combat.gd")
const NEW := ["heavy_pistol", "compact_pistol", "compact_smg", "tactical_smg", "vintage_smg", "assault_rifle",
	"compact_rifle", "military_rifle", "improvised_rifle", "marksman_rifle", "bolt_rifle", "double_shotgun",
	"pump_shotgun", "light_mg", "improvised_mg", "crossbow", "flare_gun"]
const MILITARY := ["assault_rifle", "compact_rifle", "military_rifle", "marksman_rifle", "light_mg"]
## Share (%) of a table's picks that were firearms before this change.
const OLD_SHARE := {"police": 20.4, "garage": 4.26, "store": 3.2}  # police leans to guns since, per pick still no more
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
	var weapons = load("res://scripts/weapon_models.gd")
	var ground = load("res://scripts/item_models.gd")
	var ui = load("res://scripts/ui.gd")
	var items: Dictionary = db.ITEMS
	var ranged: Array = items.keys().filter(func(id): return items[id]["type"] == "firearm")
	check("26 ranged weapons", ranged.size() == 26, str(ranged.size()))
	var absent: Array = NEW.filter(func(id): return not items.has(id))
	check("the 17 new guns exist", absent.is_empty(), str(absent))
	if not absent.is_empty():
		quit(1)
		return true
	var meshes := {}
	var pics := {}
	var said := {}
	var roles := {}
	var bad := ""
	for id in NEW:
		var info: Dictionary = items[id]
		var st := Combat.stats(info)
		if not weapons.has(id) or weapons.mesh_of(id).get_surface_count() == 0:
			bad += id + " has no model; "
		meshes[str(weapons.mesh_of(id).get_aabb())] = true
		var pic: Image = ui.item_icon(id, 64).get_image()
		if pic.get_used_rect().size.x < 8:
			bad += id + " has no picture; "
		pics[pic.get_data()] = true
		said[text.about(id)] = true
		roles["%s %s %s %s" % [st["damage"], st["cooldown"], st["mag"], st["reload"]]] = true
		if not Combat.KNOCKDOWN.has(st["class"]):
			bad += id + " class cannot knock down; "
		var found: bool = db.LOOT.values().any(func(t): return t.any(func(e): return e[0] == id))
		if not found and not db.RECIPES.any(func(r): return r["out"] == id):
			bad += id + " is nowhere; "
	check("each has a model, a picture and a place or recipe", bad == "", bad)
	check("each has its own model, picture, sentence and stats", meshes.size() == NEW.size() and pics.size() == NEW.size()
		and said.size() == NEW.size() and roles.size() == NEW.size(), "%d %d %d %d" % [meshes.size(), pics.size(), said.size(), roles.size()])
	var common := ""
	for table in db.LOOT:
		if table in ["police", "warehouse"]:
			continue
		for e in db.LOOT[table]:
			if e[0] in MILITARY:
				common += "%s in %s " % [e[0], table]
	check("military guns only in police and warehouse", common == "", common)
	for table in OLD_SHARE:
		var total := 0.0
		var guns := 0.0
		for e in db.LOOT[table]:
			total += e[1]
			if items[e[0]]["type"] == "firearm":
				guns += e[1]
		check("guns no more common in " + table, guns / total * 100.0 <= OLD_SHARE[table] + 0.2, "%.2f" % (guns / total * 100.0))
	for id in ["bolt", "flare"]:
		check("new ammunition: " + id, items.get(id, {}).get("type", "") == "ammo" and ground.item_mesh(id).get_surface_count() > 0
			and text.about(id) != "")
	check("bolts and a crossbow can be made", db.RECIPES.any(func(r): return r["out"] == "bolt") and db.RECIPES.any(func(r): return r["out"] == "crossbow"))
	check("crossbow and flare gun use their own ammunition", items["crossbow"]["ammo"] == "bolt" and items["flare_gun"]["ammo"] == "flare")
	var slow: Array = ["compact_smg", "tactical_smg", "vintage_smg", "assault_rifle", "compact_rifle", "military_rifle",
		"improvised_rifle", "light_mg", "improvised_mg"].filter(func(id): return items[id]["cooldown"] > 0.25)
	check("SMGs, assault rifles and machine guns repeat quickly", slow.is_empty(), str(slow))
	var fits := func(att: String, cls: String) -> bool: return items[att]["fits"].has(cls)
	check("attachments take the new classes", fits.call("suppressor", "smg") and fits.call("ext_mag", "smg")
		and fits.call("flashlight", "mg") and fits.call("scope", "crossbow") and fits.call("gun_sling", "mg"))
	check("long new guns take a moment to bring up", Combat.LONG_GUNS.has("mg") and Combat.LONG_GUNS.has("crossbow"))

	# A tag adds the same share to a table whose weights were made finer.
	var tables = load("res://scripts/loot_tables.gd")
	check("finer tables keep their tag shares", tables.SCALE["police"] == 10 and not tables.SCALE.has("kitchen"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var tagged := 0
	var all := 0
	for i in 20000:
		for s in db.roll_loot("police", rng, 0.0, ["food"]):
			all += 1
			tagged += int(s["id"] == "canned_beans")
	var base := 0
	for e in db.LOOT["police"]:
		base += e[1]
	var want := 60.0 / (base + 140.0)  # the food tag's 14 weights, ten times
	check("a food tag still shows in a police locker", absf(float(tagged) / all - want) < 0.01, "%.3f %.3f" % [float(tagged) / all, want])

	print("%d failed" % fails)
	quit(1 if fails > 0 else 0)
	return true
