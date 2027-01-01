extends "res://tools/template_sheet.gd"
## The nine buildings of the mountain map in all four facings, outside and with the roof off.
## Usage: python tools/suburb_templates.py   (writes build/showroom_suburb)
##        godot --path . --script res://tools/banaue_bld_shots.gd   (needs a window)
##        python tools/banaue_bld_shots.py   (one page per building: build/screenshots/banaue_bld_<id>.png)

const IDS := ["bale", "granary", "lodge", "view_deck", "trail_shed", "town_hall", "ranger_station", "carving_workshop",
	"sawmill_shed"]


func _boot() -> void:
	super()
	var dir := "res://build/showroom_suburb"
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/map.json"))
	var templates: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir + "/buildings.json"))
	var only := OS.get_cmdline_user_args()
	shots = []
	for b in layout["large"]:
		var name: String = b["template"]
		var id: String = name.left(-2)
		if not id in IDS or (not only.is_empty() and not id in only):
			continue
		var size: Array = templates[name]["size"]
		for open in [false, true]:
			shots.append({"name": name, "rect": Rect2(b["x"], b["z"], size[0], size[1]), "open": open})
