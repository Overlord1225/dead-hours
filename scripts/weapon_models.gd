extends RefCounted
## Weapons and gun attachments as they are seen in a hand and on the ground. Each is one mesh with vertex
## colours, built once, under the same grime as the bodies. Blades and sticks run up y from the grip, guns,
## the sumpit and attachments point along z.

const Grit := preload("res://scripts/grit.gd")
const Combat := preload("res://scripts/combat.gd")

const SUPPRESSOR := Combat.SUPPRESSOR
const SCOPE := Combat.SCOPE
const EXT_MAG := Combat.EXT_MAG
const FLASHLIGHT := Combat.FLASHLIGHT
const SLING := Combat.SLING

const WOOD := Color("#7a5434")
const DARK := Color("#35261c")
const STEEL := Color("#949b9e")
const BLACK := Color("#27272a")
const IRON := Color("#5d6166")
const BAMBOO := Color("#a98a4a")
const BRASS := Color("#a3802c")
const RUST := Color("#74462d")
const TAPE := Color("#2f3b44")
const RAG := Color("#80302a")

## Which ids have a model here.
const IDS := ["pipe", "bat", "crowbar", "shovel", "axe", "knife", "machete", "sword", "arnis", "balisong", "bolo",
	"sibat", "kampilan", "tirador", "sumpit", "pistol", "paltik", "rifle", "shotgun", "stone", "dart",
	"suppressor", "scope", "ext_mag", "flashlight", "gun_sling",
	"revolver", "carbine", "sawed_off", "hatchet", "frying_pan", "golf_club", "sledgehammer", "nightstick", "pitchfork",
	"heavy_pistol", "compact_pistol", "compact_smg", "tactical_smg", "vintage_smg", "assault_rifle", "compact_rifle", "military_rifle", "improvised_rifle", "marksman_rifle", "bolt_rifle", "double_shotgun", "pump_shotgun", "light_mg", "improvised_mg", "crossbow", "flare_gun"]
## These point along z.
const FORWARD := ["pistol", "paltik", "rifle", "shotgun", "sumpit", "suppressor", "scope", "ext_mag", "flashlight", "gun_sling",
	"revolver", "carbine", "sawed_off",
	"heavy_pistol", "compact_pistol", "compact_smg", "tactical_smg", "vintage_smg", "assault_rifle", "compact_rifle", "military_rifle", "improvised_rifle", "marksman_rifle", "bolt_rifle", "double_shotgun", "pump_shotgun", "light_mg", "improvised_mg", "crossbow", "flare_gun"]
## Where the suppressor sits on a gun whose barrel does not end where the first ones do.
const MUZZLE := {"heavy_pistol": Vector3(0, 0.05, 0.29), "compact_pistol": Vector3(0, 0.04, 0.17),
	"compact_smg": Vector3(0, 0.035, 0.27), "tactical_smg": Vector3(0, 0.035, 0.44), "vintage_smg": Vector3(0, 0.035, 0.52),
	"assault_rifle": Vector3(0, 0.03, 0.75), "compact_rifle": Vector3(0, 0.03, 0.55), "military_rifle": Vector3(0, 0.03, 0.8),
	"improvised_rifle": Vector3(0, 0.03, 0.72), "marksman_rifle": Vector3(0, 0.03, 0.93), "bolt_rifle": Vector3(0, 0.03, 0.98)}

static var _meshes := {}
static var _material: StandardMaterial3D


static func has(id: String) -> bool:
	return IDS.has(id)


## A new node showing `id`, a gun with the attachments in `mods`.
static func build(id: String, mods: int = 0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh_of(id, mods)
	node.material_override = material()
	return node


static func material() -> StandardMaterial3D:
	if _material == null:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.albedo_texture = Grit.grime()
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 3.0
		m.roughness = 0.9
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_material = m
	return _material


static func mesh_of(id: String, mods: int = 0) -> ArrayMesh:
	var key := "%s:%d" % [id, mods]
	if not _meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_shape(st, id)
		var db_long := id in ["rifle", "shotgun", "carbine", "sawed_off", "assault_rifle", "compact_rifle", "military_rifle",
			"improvised_rifle", "marksman_rifle", "bolt_rifle", "double_shotgun", "pump_shotgun", "light_mg", "improvised_mg", "crossbow"]
		if db_long or id in ["pistol", "paltik", "revolver", "heavy_pistol", "compact_pistol", "compact_smg", "tactical_smg", "vintage_smg", "flare_gun"]:
			_attached(st, mods, db_long, MUZZLE.get(id, Vector3(0, 0.03, 0.85) if db_long else Vector3(0, 0.047, 0.235)))
		_meshes[key] = st.commit()
	return _meshes[key]


static func _shape(st: SurfaceTool, id: String) -> void:
	var along := Vector3(PI * 0.5, 0, 0)
	match id:
		"pipe":
			_cy(st, 0.021, 0.021, 0.72, Vector3(0, 0.25, 0), IRON)
			_cy(st, 0.028, 0.028, 0.06, Vector3(0, 0.6, 0), RUST)
			_cy(st, 0.024, 0.024, 0.13, Vector3(0, 0, 0), TAPE)
		"bat":
			_cy(st, 0.015, 0.034, 0.74, Vector3(0, 0.27, 0), WOOD.lightened(0.18))
			_cy(st, 0.024, 0.024, 0.025, Vector3(0, -0.11, 0), DARK)
			_cy(st, 0.019, 0.019, 0.12, Vector3(0, 0, 0), TAPE)
		"crowbar":
			_cy(st, 0.015, 0.015, 0.68, Vector3(0, 0.23, 0), RAG)
			_rod(st, Vector3(0, 0.57, 0), Vector3(0.05, 0.63, 0), 0.015, RAG)
			_rod(st, Vector3(0.05, 0.63, 0), Vector3(0.1, 0.59, 0), 0.012, IRON)
			_bx(st, Vector3(0.032, 0.07, 0.008), Vector3(0, -0.14, 0), IRON)
		"shovel":
			_cy(st, 0.017, 0.017, 0.8, Vector3(0, 0.23, 0), WOOD)
			_rod(st, Vector3(-0.05, -0.19, 0), Vector3(0.05, -0.19, 0), 0.013, DARK)
			_bx(st, Vector3(0.16, 0.19, 0.012), Vector3(0, 0.71, 0), IRON)
			_point(st, 0.16, 0.07, 0.012, Vector3(0, 0.84, 0), IRON, 0.5)
			_bx(st, Vector3(0.07, 0.05, 0.014), Vector3(0.025, 0.66, 0), RUST)
		"axe":
			_cy(st, 0.019, 0.017, 0.66, Vector3(0, 0.2, 0), WOOD)
			_bx(st, Vector3(0.11, 0.09, 0.028), Vector3(0.035, 0.49, 0), RAG)
			_bx(st, Vector3(0.05, 0.13, 0.012), Vector3(0.11, 0.49, 0), STEEL)
			_cy(st, 0.022, 0.022, 0.1, Vector3(0, -0.02, 0), DARK)
		"knife":
			_cy(st, 0.016, 0.014, 0.11, Vector3(0, 0, 0), DARK)
			_bx(st, Vector3(0.045, 0.012, 0.018), Vector3(0, 0.06, 0), IRON)
			_bx(st, Vector3(0.03, 0.13, 0.005), Vector3(0, 0.13, 0), STEEL)
			_point(st, 0.03, 0.05, 0.005, Vector3(0, 0.22, 0), STEEL)
		"machete":
			_cy(st, 0.018, 0.015, 0.13, Vector3(0, 0, 0), DARK)
			_bx(st, Vector3(0.045, 0.34, 0.006), Vector3(0.002, 0.235, 0), Color("#86918a"))
			_point(st, 0.045, 0.08, 0.006, Vector3(0.002, 0.445, 0), Color("#86918a"))
			_bx(st, Vector3(0.018, 0.09, 0.008), Vector3(-0.008, 0.16, 0), RUST)
		"sword":
			_cy(st, 0.017, 0.017, 0.16, Vector3(0, -0.01, 0), DARK)
			_cy(st, 0.024, 0.024, 0.03, Vector3(0, -0.105, 0), BRASS)
			_bx(st, Vector3(0.16, 0.022, 0.028), Vector3(0, 0.08, 0), BRASS)
			_bx(st, Vector3(0.042, 0.62, 0.007), Vector3(0, 0.4, 0), STEEL)
			_point(st, 0.042, 0.08, 0.007, Vector3(0, 0.75, 0), STEEL, 0.5)
		"arnis":
			_cy(st, 0.014, 0.014, 0.68, Vector3(0, 0.26, 0), BAMBOO)
			for y in [0.1, 0.25, 0.4, 0.55]:
				_cy(st, 0.0155, 0.0155, 0.012, Vector3(0, y, 0), DARK)
			_cy(st, 0.017, 0.017, 0.13, Vector3(0, 0, 0), RAG)
		"balisong":
			for x in [-0.011, 0.011]:
				_bx(st, Vector3(0.013, 0.13, 0.016), Vector3(x, 0, 0), BRASS)
				_bx(st, Vector3(0.015, 0.06, 0.018), Vector3(x, 0, 0), DARK)
			_bx(st, Vector3(0.026, 0.10, 0.005), Vector3(0, 0.115, 0), STEEL)
			_point(st, 0.026, 0.045, 0.005, Vector3(0, 0.1875, 0), STEEL)
		"bolo":  # a cleaver: a short broad slab with its spine in line with the wooden grip
			_cy(st, 0.019, 0.017, 0.13, Vector3(0, 0, 0), WOOD)
			_cy(st, 0.021, 0.021, 0.02, Vector3(0, 0.07, 0), BRASS)
			_bx(st, Vector3(0.115, 0.19, 0.008), Vector3(0.038, 0.175, 0), STEEL)
			_bx(st, Vector3(0.018, 0.19, 0.011), Vector3(-0.012, 0.175, 0), IRON)
			_bx(st, Vector3(0.012, 0.19, 0.005), Vector3(0.101, 0.175, 0), STEEL.lightened(0.25))
			_cy(st, 0.011, 0.011, 0.012, Vector3(0.066, 0.24, 0), DARK, along)
			_bx(st, Vector3(0.04, 0.05, 0.01), Vector3(0.02, 0.11, 0), RUST)
		"sibat":
			_cy(st, 0.015, 0.015, 1.6, Vector3(0, 0, 0), BAMBOO)
			for y in [-0.5, -0.2, 0.2, 0.5]:
				_cy(st, 0.0175, 0.0175, 0.015, Vector3(0, y, 0), DARK)
			_cy(st, 0.02, 0.02, 0.08, Vector3(0, 0.79, 0), Color("#ab9a75"))
			_bx(st, Vector3(0.05, 0.12, 0.008), Vector3(0, 0.88, 0), STEEL)
			_point(st, 0.05, 0.13, 0.008, Vector3(0, 1.005, 0), STEEL, 0.5)
		"kampilan":
			_cy(st, 0.018, 0.016, 0.2, Vector3(0, -0.03, 0), DARK)
			_bx(st, Vector3(0.075, 0.03, 0.02), Vector3(0.012, -0.15, 0), WOOD, Vector3(0, 0, 0.5))
			_bx(st, Vector3(0.14, 0.025, 0.03), Vector3(0, 0.08, 0), WOOD)
			_bx(st, Vector3(0.036, 0.35, 0.007), Vector3(0, 0.265, 0), STEEL)
			_bx(st, Vector3(0.05, 0.3, 0.007), Vector3(0.005, 0.59, 0), STEEL)
			_bx(st, Vector3(0.066, 0.12, 0.007), Vector3(0.011, 0.8, 0), STEEL)
			_point(st, 0.066, 0.07, 0.007, Vector3(0.011, 0.895, 0), STEEL)
			_cy(st, 0.02, 0.0, 0.1, Vector3(-0.02, -0.21, 0), RAG)
		"tirador":
			_cy(st, 0.012, 0.012, 0.13, Vector3(0, 0, 0), WOOD)
			for x in [-1.0, 1.0]:
				_rod(st, Vector3(0, 0.06, 0), Vector3(x * 0.045, 0.14, 0), 0.011, WOOD)
				_rod(st, Vector3(x * 0.045, 0.13, 0), Vector3(x * 0.012, 0.09, -0.15), 0.005, RAG)
			_bx(st, Vector3(0.04, 0.025, 0.012), Vector3(0, 0.09, -0.155), DARK)
			_ball(st, 0.014, Vector3(0, 0.09, -0.145), Color("#77736a"))
		"sumpit":
			_cy(st, 0.014, 0.014, 1.2, Vector3(0, 0, 0), BAMBOO, along)
			for z in [-0.4, -0.1, 0.2, 0.5]:
				_cy(st, 0.017, 0.017, 0.018, Vector3(0, 0, z), DARK, along)
			_cy(st, 0.022, 0.014, 0.05, Vector3(0, 0, -0.6), WOOD, along)
		"pistol", "paltik":
			var home := id == "paltik"
			var body := Color("#645b52") if home else BLACK
			_bx(st, Vector3(0.028, 0.034, 0.18), Vector3(0, 0.045, 0.05), body)
			_bx(st, Vector3(0.026, 0.02, 0.13), Vector3(0, 0.02, 0.03), body.darkened(0.2))
			_bx(st, Vector3(0.028, 0.11, 0.045), Vector3(0, -0.025, -0.02), WOOD if home else body.lightened(0.08), Vector3(0.2, 0, 0))
			_bx(st, Vector3(0.008, 0.008, 0.05), Vector3(0, -0.012, 0.04), body)
			_cy(st, 0.009, 0.009, 0.03, Vector3(0, 0.047, 0.15), body.darkened(0.3), along)
			if home:  # a pipe barrel, a drum, tape round the grip
				_cy(st, 0.013, 0.013, 0.12, Vector3(0, 0.047, 0.17), Color("#7f7060"), along)
				_cy(st, 0.024, 0.024, 0.045, Vector3(0, 0.035, 0.035), RUST, along)
				_bx(st, Vector3(0.031, 0.05, 0.049), Vector3(0, -0.035, -0.022), TAPE, Vector3(0.2, 0, 0))
		"rifle", "shotgun":
			var pump := id == "shotgun"
			_cy(st, 0.016 if pump else 0.011, 0.016 if pump else 0.011, 0.55, Vector3(0, 0.03, 0.5), BLACK, along)
			if pump:
				_cy(st, 0.012, 0.012, 0.4, Vector3(0, 0.0, 0.42), BLACK, along)
				_cy(st, 0.023, 0.023, 0.16, Vector3(0, 0.0, 0.44), DARK, along)
			_bx(st, Vector3(0.04, 0.05, 0.2 if pump else 0.42), Vector3(0, 0.005, 0.09 if pump else 0.2), WOOD)
			_bx(st, Vector3(0.036, 0.04, 0.2), Vector3(0, 0.035, 0.06), IRON if pump else BLACK)
			_bx(st, Vector3(0.04, 0.09, 0.26), Vector3(0, -0.035, -0.2), WOOD, Vector3(-0.2, 0, 0))
			_bx(st, Vector3(0.028, 0.07, 0.05), Vector3(0, -0.045, 0.09), BLACK)
			_bx(st, Vector3(0.034, 0.045, 0.12), Vector3(0, -0.008, -0.045), WOOD)  # the wrist of the stock
			if not pump:
				_rod(st, Vector3(0.02, 0.04, 0.02), Vector3(0.06, 0.03, 0.02), 0.006, STEEL)
		"revolver":
			_bx(st, Vector3(0.026, 0.028, 0.08), Vector3(0, 0.035, 0.03), IRON)
			_cy(st, 0.028, 0.028, 0.05, Vector3(0, 0.038, 0.035), BLACK, along)
			_cy(st, 0.011, 0.011, 0.14, Vector3(0, 0.05, 0.14), IRON, along)
			_bx(st, Vector3(0.03, 0.11, 0.042), Vector3(0, -0.028, -0.022), WOOD, Vector3(0.35, 0, 0))
			_bx(st, Vector3(0.008, 0.008, 0.05), Vector3(0, -0.012, 0.035), IRON)
		"carbine":
			_cy(st, 0.012, 0.012, 0.3, Vector3(0, 0.035, 0.44), BLACK, along)
			_bx(st, Vector3(0.044, 0.065, 0.36), Vector3(0, 0.022, 0.12), Color("#3a3f38"))
			_bx(st, Vector3(0.03, 0.15, 0.045), Vector3(0, -0.075, 0.13), BLACK, Vector3(-0.15, 0, 0))
			_bx(st, Vector3(0.032, 0.09, 0.045), Vector3(0, -0.045, -0.02), BLACK, Vector3(0.25, 0, 0))
			_rod(st, Vector3(0, 0.035, -0.06), Vector3(0, 0.03, -0.3), 0.01, IRON)
			_bx(st, Vector3(0.036, 0.1, 0.022), Vector3(0, -0.01, -0.31), IRON)
		"sawed_off":
			for x in [-0.014, 0.014]:
				_cy(st, 0.014, 0.014, 0.26, Vector3(x, 0.035, 0.24), BLACK, along)
			_bx(st, Vector3(0.05, 0.05, 0.14), Vector3(0, 0.02, 0.07), IRON)
			_bx(st, Vector3(0.044, 0.03, 0.12), Vector3(0, -0.012, 0.18), WOOD)
			_bx(st, Vector3(0.036, 0.11, 0.06), Vector3(0, -0.035, -0.04), WOOD, Vector3(0.6, 0, 0))
			_bx(st, Vector3(0.04, 0.052, 0.05), Vector3(0, -0.02, -0.035), TAPE, Vector3(0.6, 0, 0))
		"heavy_pistol":  # a deep slab slide, a long barrel, a wide grip
			_bx(st, Vector3(0.036, 0.052, 0.24), Vector3(0, 0.05, 0.07), IRON)
			_bx(st, Vector3(0.03, 0.022, 0.16), Vector3(0, 0.014, 0.04), BLACK)
			_cy(st, 0.013, 0.013, 0.05, Vector3(0, 0.05, 0.21), BLACK, along)
			_bx(st, Vector3(0.036, 0.13, 0.058), Vector3(0, -0.035, -0.025), DARK, Vector3(0.22, 0, 0))
			_bx(st, Vector3(0.01, 0.01, 0.06), Vector3(0, -0.015, 0.045), BLACK)
		"compact_pistol":
			_bx(st, Vector3(0.026, 0.032, 0.12), Vector3(0, 0.04, 0.03), BLACK.lightened(0.1))
			_bx(st, Vector3(0.026, 0.075, 0.038), Vector3(0, -0.012, -0.015), BLACK, Vector3(0.22, 0, 0))
			_cy(st, 0.008, 0.008, 0.015, Vector3(0, 0.042, 0.095), IRON, along)
		"compact_smg":  # a box with the magazine through the grip
			_bx(st, Vector3(0.044, 0.075, 0.22), Vector3(0, 0.032, 0.06), BLACK)
			_cy(st, 0.012, 0.012, 0.07, Vector3(0, 0.035, 0.2), IRON, along)
			_bx(st, Vector3(0.032, 0.09, 0.045), Vector3(0, -0.035, 0.01), DARK)
			_bx(st, Vector3(0.026, 0.11, 0.038), Vector3(0, -0.13, 0.01), IRON)
			_rod(st, Vector3(0, 0.07, -0.05), Vector3(0, 0.02, -0.16), 0.007, IRON)
		"tactical_smg":  # a ribbed fore end, a curved magazine, a sight rail
			_bx(st, Vector3(0.044, 0.06, 0.26), Vector3(0, 0.03, 0.08), Color("#4c5138"))
			_cy(st, 0.024, 0.024, 0.13, Vector3(0, 0.03, 0.27), BLACK, along)
			_cy(st, 0.011, 0.011, 0.06, Vector3(0, 0.035, 0.37), IRON, along)
			_bx(st, Vector3(0.016, 0.016, 0.18), Vector3(0, 0.07, 0.08), IRON)
			_bx(st, Vector3(0.026, 0.09, 0.042), Vector3(0, -0.045, 0.12), BLACK, Vector3(-0.15, 0, 0))
			_bx(st, Vector3(0.026, 0.08, 0.042), Vector3(0, -0.12, 0.14), BLACK, Vector3(-0.4, 0, 0))
			_bx(st, Vector3(0.03, 0.09, 0.044), Vector3(0, -0.04, -0.02), BLACK, Vector3(0.25, 0, 0))
			_rod(st, Vector3(0, 0.03, -0.05), Vector3(0, 0.02, -0.24), 0.012, BLACK)
			_bx(st, Vector3(0.032, 0.09, 0.02), Vector3(0, -0.005, -0.25), BLACK)
		"vintage_smg":  # a tube with bands, a drum, a wooden stock
			_cy(st, 0.027, 0.027, 0.28, Vector3(0, 0.035, 0.08), IRON, along)
			_cy(st, 0.019, 0.019, 0.2, Vector3(0, 0.035, 0.32), BLACK, along)
			for z in [0.26, 0.31, 0.36]:
				_cy(st, 0.021, 0.021, 0.015, Vector3(0, 0.035, z), RUST, along)
			_cy(st, 0.07, 0.07, 0.045, Vector3(0, -0.06, 0.1), IRON.darkened(0.2), Vector3(0, 0, PI * 0.5))
			_bx(st, Vector3(0.04, 0.045, 0.2), Vector3(0, -0.005, 0.0), WOOD)
			_bx(st, Vector3(0.04, 0.085, 0.24), Vector3(0, -0.035, -0.2), WOOD, Vector3(-0.22, 0, 0))
		"assault_rifle":  # wooden furniture and a long curved magazine
			_cy(st, 0.011, 0.011, 0.34, Vector3(0, 0.03, 0.57), BLACK, along)
			_cy(st, 0.008, 0.008, 0.2, Vector3(0, 0.058, 0.42), IRON, along)
			_bx(st, Vector3(0.046, 0.05, 0.18), Vector3(0, 0.022, 0.32), WOOD)
			_bx(st, Vector3(0.042, 0.065, 0.28), Vector3(0, 0.028, 0.09), BLACK)
			_bx(st, Vector3(0.028, 0.1, 0.055), Vector3(0, -0.055, 0.15), IRON.darkened(0.3), Vector3(-0.2, 0, 0))
			_bx(st, Vector3(0.028, 0.09, 0.055), Vector3(0, -0.135, 0.185), IRON.darkened(0.3), Vector3(-0.55, 0, 0))
			_bx(st, Vector3(0.03, 0.09, 0.045), Vector3(0, -0.04, -0.01), WOOD, Vector3(0.3, 0, 0))
			_bx(st, Vector3(0.04, 0.085, 0.26), Vector3(0, -0.02, -0.18), WOOD, Vector3(-0.15, 0, 0))
			_bx(st, Vector3(0.006, 0.05, 0.006), Vector3(0, 0.065, 0.62), BLACK)
		"compact_rifle":  # short barrel, folding wire stock
			_cy(st, 0.012, 0.012, 0.14, Vector3(0, 0.03, 0.46), BLACK, along)
			_cy(st, 0.019, 0.019, 0.05, Vector3(0, 0.03, 0.54), IRON, along)
			_bx(st, Vector3(0.048, 0.055, 0.14), Vector3(0, 0.022, 0.32), IRON)
			_bx(st, Vector3(0.042, 0.07, 0.28), Vector3(0, 0.03, 0.11), BLACK)
			_bx(st, Vector3(0.028, 0.13, 0.052), Vector3(0, -0.07, 0.17), BLACK, Vector3(-0.3, 0, 0))
			_bx(st, Vector3(0.03, 0.09, 0.045), Vector3(0, -0.04, 0.0), BLACK, Vector3(0.3, 0, 0))
			_rod(st, Vector3(0.018, 0.04, -0.03), Vector3(0.018, 0.03, -0.24), 0.007, IRON)
			_rod(st, Vector3(0.018, -0.03, -0.24), Vector3(0.018, 0.0, -0.03), 0.007, IRON)
			_bx(st, Vector3(0.012, 0.09, 0.016), Vector3(0.018, 0.0, -0.245), IRON)
		"military_rifle":  # a handle over the top and a solid stock, in drab green
			var green := Color("#4a5240")
			_cy(st, 0.011, 0.011, 0.28, Vector3(0, 0.03, 0.62), BLACK, along)
			_cy(st, 0.017, 0.017, 0.05, Vector3(0, 0.03, 0.77), BLACK, along)
			_cy(st, 0.03, 0.03, 0.22, Vector3(0, 0.026, 0.39), green, along)
			_bx(st, Vector3(0.044, 0.07, 0.3), Vector3(0, 0.028, 0.13), BLACK)
			for z in [0.05, 0.2]:
				_bx(st, Vector3(0.012, 0.045, 0.02), Vector3(0, 0.08, z), BLACK)
			_bx(st, Vector3(0.014, 0.014, 0.19), Vector3(0, 0.105, 0.125), BLACK)
			_bx(st, Vector3(0.026, 0.15, 0.052), Vector3(0, -0.08, 0.17), IRON, Vector3(-0.12, 0, 0))
			_bx(st, Vector3(0.03, 0.09, 0.042), Vector3(0, -0.04, 0.0), green, Vector3(0.3, 0, 0))
			_bx(st, Vector3(0.04, 0.095, 0.25), Vector3(0, 0.0, -0.17), green)
		"improvised_rifle":  # pipe barrel, plank stock, tape and wire
			_cy(st, 0.018, 0.018, 0.5, Vector3(0, 0.03, 0.47), RUST, along)
			_bx(st, Vector3(0.05, 0.06, 0.34), Vector3(0, 0.015, 0.14), IRON.darkened(0.15))
			for z in [0.06, 0.24, 0.38]:
				_bx(st, Vector3(0.056, 0.066, 0.03), Vector3(0, 0.018, z), TAPE)
			_bx(st, Vector3(0.036, 0.14, 0.06), Vector3(0, -0.08, 0.17), Color("#7f7060"), Vector3(-0.1, 0, 0))
			_bx(st, Vector3(0.032, 0.09, 0.045), Vector3(0, -0.045, -0.01), WOOD, Vector3(0.4, 0, 0))
			_bx(st, Vector3(0.035, 0.08, 0.28), Vector3(0, -0.025, -0.18), WOOD.lightened(0.15), Vector3(-0.15, 0, 0))
			_rod(st, Vector3(0.026, 0.05, 0.02), Vector3(0.026, 0.05, 0.3), 0.004, BRASS)
		"marksman_rifle":  # long barrel, its own glass, a cheek rest and a bipod
			_cy(st, 0.01, 0.01, 0.5, Vector3(0, 0.03, 0.66), BLACK, along)
			_bx(st, Vector3(0.044, 0.055, 0.24), Vector3(0, 0.015, 0.33), Color("#5a5340"))
			_bx(st, Vector3(0.042, 0.065, 0.26), Vector3(0, 0.028, 0.09), BLACK)
			_cy(st, 0.016, 0.016, 0.2, Vector3(0, 0.092, 0.11), IRON, along)
			_cy(st, 0.024, 0.024, 0.04, Vector3(0, 0.092, 0.22), BLACK, along)
			_bx(st, Vector3(0.026, 0.08, 0.06), Vector3(0, -0.04, 0.14), BLACK)
			_bx(st, Vector3(0.03, 0.09, 0.042), Vector3(0, -0.04, -0.01), BLACK, Vector3(0.3, 0, 0))
			_bx(st, Vector3(0.04, 0.1, 0.28), Vector3(0, -0.01, -0.2), Color("#5a5340"))
			_bx(st, Vector3(0.03, 0.03, 0.12), Vector3(0, 0.055, -0.17), DARK)
			for x in [-0.05, 0.05]:
				_rod(st, Vector3(0, 0.0, 0.46), Vector3(x, -0.07, 0.4), 0.006, IRON)
		"bolt_rifle":  # a heavy barrel with a brake, full wooden stock, a turned-down bolt
			_cy(st, 0.015, 0.015, 0.55, Vector3(0, 0.032, 0.65), IRON, along)
			_cy(st, 0.024, 0.024, 0.07, Vector3(0, 0.032, 0.93), BLACK, along)
			_bx(st, Vector3(0.044, 0.046, 0.56), Vector3(0, 0.0, 0.28), WOOD.darkened(0.15))
			_cy(st, 0.022, 0.022, 0.2, Vector3(0, 0.038, 0.06), BLACK, along)
			_rod(st, Vector3(0.02, 0.04, 0.0), Vector3(0.075, -0.005, -0.005), 0.007, STEEL)
			_ball(st, 0.018, Vector3(0.08, -0.01, -0.005), BLACK)
			_bx(st, Vector3(0.034, 0.05, 0.12), Vector3(0, -0.012, -0.05), WOOD)
			_bx(st, Vector3(0.044, 0.11, 0.28), Vector3(0, -0.04, -0.23), WOOD, Vector3(-0.2, 0, 0))
			_bx(st, Vector3(0.048, 0.115, 0.025), Vector3(0, -0.07, -0.37), BLACK, Vector3(-0.2, 0, 0))
		"double_shotgun":  # two long barrels side by side, two triggers
			for x in [-0.016, 0.016]:
				_cy(st, 0.015, 0.015, 0.62, Vector3(x, 0.035, 0.46), IRON, along)
			_bx(st, Vector3(0.056, 0.055, 0.13), Vector3(0, 0.022, 0.09), STEEL.darkened(0.3))
			_bx(st, Vector3(0.05, 0.035, 0.22), Vector3(0, -0.002, 0.27), WOOD)
			_bx(st, Vector3(0.036, 0.045, 0.13), Vector3(0, -0.008, -0.04), WOOD)
			_bx(st, Vector3(0.044, 0.1, 0.27), Vector3(0, -0.04, -0.21), WOOD, Vector3(-0.22, 0, 0))
			for z in [0.06, 0.09]:
				_bx(st, Vector3(0.006, 0.03, 0.006), Vector3(0, -0.02, z), BLACK)
		"pump_shotgun":  # black, a shell tube to the muzzle and a ribbed pump, a pistol grip
			_cy(st, 0.017, 0.017, 0.5, Vector3(0, 0.035, 0.48), BLACK, along)
			_cy(st, 0.016, 0.016, 0.48, Vector3(0, -0.002, 0.46), IRON, along)
			_cy(st, 0.027, 0.027, 0.17, Vector3(0, -0.002, 0.46), BLACK, along)
			for z in [0.41, 0.46, 0.51]:
				_cy(st, 0.029, 0.029, 0.014, Vector3(0, -0.002, z), IRON, along)
			_bx(st, Vector3(0.048, 0.068, 0.25), Vector3(0, 0.018, 0.1), BLACK.lightened(0.08))
			_bx(st, Vector3(0.032, 0.11, 0.045), Vector3(0, -0.055, 0.0), BLACK, Vector3(0.35, 0, 0))
			_bx(st, Vector3(0.038, 0.06, 0.28), Vector3(0, 0.01, -0.17), BLACK)
			_bx(st, Vector3(0.042, 0.1, 0.03), Vector3(0, -0.005, -0.31), DARK)
		"light_mg":  # a thick barrel, a box of rounds under it, a carrying handle and a bipod
			_cy(st, 0.017, 0.017, 0.42, Vector3(0, 0.035, 0.6), BLACK, along)
			_cy(st, 0.028, 0.028, 0.18, Vector3(0, 0.035, 0.44), IRON, along)
			_bx(st, Vector3(0.062, 0.085, 0.36), Vector3(0, 0.03, 0.14), Color("#3a3f38"))
			_bx(st, Vector3(0.11, 0.12, 0.13), Vector3(0.02, -0.07, 0.17), Color("#5a5340"))
			_rod(st, Vector3(0, 0.07, 0.22), Vector3(0, 0.125, 0.3), 0.008, IRON)
			_rod(st, Vector3(0, 0.125, 0.3), Vector3(0, 0.07, 0.38), 0.008, IRON)
			_bx(st, Vector3(0.032, 0.1, 0.045), Vector3(0, -0.055, -0.02), BLACK, Vector3(0.3, 0, 0))
			_bx(st, Vector3(0.044, 0.1, 0.24), Vector3(0, 0.005, -0.17), Color("#3a3f38"))
			for x in [-0.08, 0.08]:
				_rod(st, Vector3(0, 0.02, 0.66), Vector3(x, -0.11, 0.6), 0.008, IRON)
		"improvised_mg":  # two pipes, a can for a magazine, a frame of planks
			_cy(st, 0.017, 0.017, 0.46, Vector3(0, 0.02, 0.52), RUST, along)
			_cy(st, 0.017, 0.017, 0.46, Vector3(0, 0.065, 0.52), IRON, along)
			for z in [0.4, 0.66]:
				_bx(st, Vector3(0.05, 0.095, 0.025), Vector3(0, 0.042, z), TAPE)
			_bx(st, Vector3(0.07, 0.08, 0.34), Vector3(0, 0.025, 0.14), WOOD)
			_cy(st, 0.08, 0.08, 0.09, Vector3(0.075, 0.0, 0.16), Color("#86918a"), Vector3(0, 0, PI * 0.5))
			_bx(st, Vector3(0.032, 0.1, 0.045), Vector3(0, -0.06, -0.01), DARK, Vector3(0.4, 0, 0))
			_rod(st, Vector3(0, 0.05, -0.03), Vector3(0, 0.0, -0.3), 0.014, IRON)
			_bx(st, Vector3(0.05, 0.11, 0.025), Vector3(0, -0.005, -0.31), WOOD)
			_rod(st, Vector3(0, 0.06, 0.1), Vector3(0.09, 0.13, 0.1), 0.01, BLACK)
		"crossbow":  # a stock with a bow across its front, the string drawn, a bolt laid on it
			_bx(st, Vector3(0.036, 0.045, 0.5), Vector3(0, 0.01, 0.12), WOOD)
			_bx(st, Vector3(0.04, 0.09, 0.2), Vector3(0, -0.03, -0.2), WOOD, Vector3(-0.2, 0, 0))
			_bx(st, Vector3(0.028, 0.08, 0.04), Vector3(0, -0.045, 0.0), DARK, Vector3(0.25, 0, 0))
			for x in [-1.0, 1.0]:
				_rod(st, Vector3(0, 0.035, 0.38), Vector3(x * 0.16, 0.035, 0.34), 0.012, BLACK)
				_rod(st, Vector3(x * 0.16, 0.035, 0.34), Vector3(x * 0.27, 0.035, 0.25), 0.008, BLACK)
				_rod(st, Vector3(x * 0.27, 0.035, 0.25), Vector3(0, 0.038, 0.08), 0.0025, Color("#cbb98d"))
			_rod(st, Vector3(0, 0.042, 0.08), Vector3(0, 0.042, 0.42), 0.006, IRON)
			_point(st, 0.02, 0.01, 0.02, Vector3(0, 0.042, 0.425), STEEL, 0.5)
		"flare_gun":  # a fat short orange barrel
			var orange := Color("#b0502c")
			_cy(st, 0.028, 0.028, 0.14, Vector3(0, 0.045, 0.09), orange, along)
			_cy(st, 0.032, 0.032, 0.02, Vector3(0, 0.045, 0.165), BLACK, along)
			_bx(st, Vector3(0.036, 0.045, 0.07), Vector3(0, 0.032, 0.0), orange.darkened(0.25))
			_bx(st, Vector3(0.034, 0.1, 0.045), Vector3(0, -0.025, -0.02), orange.darkened(0.1), Vector3(0.3, 0, 0))
			_bx(st, Vector3(0.008, 0.008, 0.045), Vector3(0, -0.005, 0.035), BLACK)
		"hatchet":
			_cy(st, 0.017, 0.016, 0.34, Vector3(0, 0.08, 0), WOOD)
			_bx(st, Vector3(0.08, 0.07, 0.024), Vector3(0.025, 0.23, 0), IRON)
			_bx(st, Vector3(0.035, 0.1, 0.01), Vector3(0.08, 0.23, 0), STEEL)
			_cy(st, 0.019, 0.019, 0.09, Vector3(0, -0.04, 0), TAPE)
		"frying_pan":
			_cy(st, 0.016, 0.014, 0.24, Vector3(0, 0.03, 0), DARK)
			_cy(st, 0.13, 0.13, 0.03, Vector3(0, 0.27, 0), BLACK, along)
			_cy(st, 0.105, 0.105, 0.034, Vector3(0, 0.27, 0), IRON.darkened(0.2), along)
		"golf_club":
			_cy(st, 0.009, 0.007, 0.82, Vector3(0, 0.33, 0), STEEL)
			_cy(st, 0.015, 0.013, 0.2, Vector3(0, 0.02, 0), BLACK)
			_bx(st, Vector3(0.11, 0.045, 0.025), Vector3(0.045, 0.75, 0), IRON)
		"sledgehammer":
			_cy(st, 0.02, 0.019, 0.76, Vector3(0, 0.25, 0), WOOD)
			_bx(st, Vector3(0.2, 0.1, 0.1), Vector3(0, 0.66, 0), IRON)
			for x in [-0.105, 0.105]:
				_bx(st, Vector3(0.012, 0.085, 0.085), Vector3(x, 0.66, 0), STEEL)
			_cy(st, 0.024, 0.024, 0.12, Vector3(0, -0.06, 0), TAPE)
		"nightstick":
			_cy(st, 0.019, 0.021, 0.5, Vector3(0, 0.16, 0), BLACK)
			_rod(st, Vector3(0, 0.07, 0), Vector3(0.09, 0.07, 0), 0.015, BLACK)
			_cy(st, 0.023, 0.023, 0.02, Vector3(0, -0.09, 0), IRON)
		"pitchfork":
			_cy(st, 0.017, 0.017, 1.3, Vector3(0, 0.05, 0), WOOD)
			_bx(st, Vector3(0.18, 0.025, 0.02), Vector3(0, 0.71, 0), RUST)
			for x in [-0.08, 0.0, 0.08]:
				_rod(st, Vector3(x, 0.71, 0), Vector3(x, 0.93, 0), 0.008, IRON)
				_point(st, 0.018, 0.04, 0.012, Vector3(x, 0.95, 0), IRON, 0.5)
		"stone":
			_ball(st, 0.06, Vector3(0, 0, 0), Color("#77736a"))
			_ball(st, 0.04, Vector3(0.08, -0.015, 0.03), Color("#66625a"))
			_ball(st, 0.035, Vector3(-0.04, -0.02, 0.08), Color("#858077"))
		"dart":
			for x in [-0.03, 0.0, 0.03]:
				_cy(st, 0.004, 0.004, 0.24, Vector3(0, x + 0.04, 0), BAMBOO)
				_cy(st, 0.0, 0.016, 0.05, Vector3(0, x + 0.04, -0.12), RAG, along)
		"suppressor":
			_cy(st, 0.022, 0.022, 0.15, Vector3.ZERO, IRON, along)
			for z in [-0.05, 0.0, 0.05]:
				_cy(st, 0.0235, 0.0235, 0.012, Vector3(0, 0, z), TAPE, along)
		"scope":
			_scope(st, Vector3.ZERO)
		"ext_mag":
			# a curved magazine on its floor plate, a round showing at the top
			_bx(st, Vector3(0.026, 0.08, 0.038), Vector3(0, 0.035, 0), IRON, Vector3(0.1, 0, 0))
			_bx(st, Vector3(0.026, 0.08, 0.038), Vector3(0, -0.038, -0.012), IRON, Vector3(0.35, 0, 0))
			_bx(st, Vector3(0.034, 0.018, 0.052), Vector3(0, -0.082, -0.028), BLACK, Vector3(0.35, 0, 0))
			_rod(st, Vector3(0, 0.083, -0.012), Vector3(0, 0.086, 0.022), 0.009, BRASS)
		"flashlight":
			_torch(st, Vector3.ZERO)
		"gun_sling":
			_strap(st, Vector3(0, 0.1, 0), Vector3(0, 0.1, -0.5))


## The attachments, where they sit on a pistol or, with `long`, on a rifle or shotgun.
static func _attached(st: SurfaceTool, mods: int, long: bool, muzzle: Vector3) -> void:
	var along := Vector3(PI * 0.5, 0, 0)
	if mods & SUPPRESSOR:
		var at := muzzle
		_cy(st, 0.022, 0.022, 0.15, at, IRON, along)
		for z in [-0.055, 0.0, 0.055]:
			_cy(st, 0.0235, 0.0235, 0.012, at + Vector3(0, 0, z), TAPE, along)
	if mods & SCOPE:
		_scope(st, Vector3(0, 0.095, 0.08))
	if mods & EXT_MAG:
		if long:
			_bx(st, Vector3(0.024, 0.09, 0.045), Vector3(0, -0.11, 0.095), BLACK, Vector3(-0.15, 0, 0))
		else:
			_bx(st, Vector3(0.024, 0.09, 0.036), Vector3(0, -0.115, -0.04), BLACK, Vector3(0.2, 0, 0))
	if mods & FLASHLIGHT:
		_torch(st, Vector3(0, -0.01, 0.4) if long else Vector3(0, 0.0, 0.09))
	if mods & SLING:
		_strap(st, Vector3(0, -0.02, 0.36), Vector3(0, -0.07, -0.28))


static func _scope(st: SurfaceTool, at: Vector3) -> void:
	var along := Vector3(PI * 0.5, 0, 0)
	_cy(st, 0.018, 0.018, 0.2, at, BLACK, along)
	_cy(st, 0.026, 0.02, 0.05, at + Vector3(0, 0, 0.12), IRON, along)
	_cy(st, 0.022, 0.022, 0.03, at + Vector3(0, 0, -0.11), IRON, along)
	for z in [-0.05, 0.05]:
		_bx(st, Vector3(0.012, 0.03, 0.015), at + Vector3(0, -0.027, z), BLACK)


static func _torch(st: SurfaceTool, at: Vector3) -> void:
	var along := Vector3(PI * 0.5, 0, 0)
	_cy(st, 0.012, 0.012, 0.07, at, Color("#4c5138"), along)
	_cy(st, 0.013, 0.017, 0.02, at + Vector3(0, 0, 0.04), IRON, along)
	_cy(st, 0.014, 0.014, 0.004, at + Vector3(0, 0, 0.052), Color("#f4e6a8"), along)


## A canvas strap hanging from `front` to `back`.
static func _strap(st: SurfaceTool, front: Vector3, back: Vector3) -> void:
	var last := front
	for i in range(1, 9):
		var t := i / 8.0
		var p := front.lerp(back, t) + Vector3(0, -0.13 * sin(t * PI), 0)
		_rod(st, last, p, 0.009, Color("#8a7449"))
		last = p


static func _bx(st: SurfaceTool, size: Vector3, at: Vector3, color: Color, rot := Vector3.ZERO) -> void:
	var b := BoxMesh.new()
	b.size = size
	_add(st, b, Transform3D(Basis.from_euler(rot), at), color)


## A cylinder or cone along y: radius below, radius above, length.
static func _cy(st: SurfaceTool, r0: float, r1: float, long: float, at: Vector3, color: Color, rot := Vector3.ZERO) -> void:
	_add(st, _cylinder(r0, r1, long), Transform3D(Basis.from_euler(rot), at), color)


static func _cylinder(r0: float, r1: float, long: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = r0
	c.top_radius = r1
	c.height = long
	c.radial_segments = 8
	c.rings = 0
	return c


## A straight rod from a to b.
static func _rod(st: SurfaceTool, a: Vector3, b: Vector3, r: float, color: Color) -> void:
	_add(st, _cylinder(r, r, a.distance_to(b)), Transform3D(Basis(Quaternion(Vector3.UP, a.direction_to(b))), (a + b) * 0.5), color)


static func _ball(st: SurfaceTool, r: float, at: Vector3, color: Color) -> void:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 1.6
	s.radial_segments = 7
	s.rings = 3
	_add(st, s, Transform3D(Basis.IDENTITY, at), color)


## The tip of a blade: a flat triangle, its peak `lean` of the way across.
static func _point(st: SurfaceTool, wide: float, high: float, thick: float, at: Vector3, color: Color, lean := 0.8) -> void:
	var p := PrismMesh.new()
	p.size = Vector3(wide, high, thick)
	p.left_to_right = lean
	_add(st, p, Transform3D(Basis.IDENTITY, at), color)


static func _add(st: SurfaceTool, mesh: PrimitiveMesh, xf: Transform3D, color: Color) -> void:
	var arrays := mesh.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		st.set_color(color)
		st.set_normal(xf.basis * normals[i])
		st.add_vertex(xf * points[i])
