extends SceneTree
## Checks a map for layout mistakes. Exit code 1 if any are found.
## Usage: godot --headless --path . --script res://tools/check_map.gd -- <map name> [base folder] [section] [room share]
## section: the side of the squares the map is worked through in, in chunks (32); the report is the same for any.
## room share: the least share of a room's free floor that must be reached (0.5).
## Example: godot --headless --path . --script res://tools/check_map.gd -- town

const MapData := preload("res://scripts/map_data.gd")
const MapChecker := preload("res://scripts/map_checker.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var name: String = args[0] if args.size() > 0 else "town"
	var base: String = args[1] if args.size() > 1 else MapData.DEFAULT_BASE
	var section: int = int(args[2]) if args.size() > 2 else 32
	var room_share: float = float(args[3]) if args.size() > 3 else 0.5
	var started := Time.get_ticks_msec()
	var map = MapData.load_map(name, base)
	var problems := MapChecker.check(map, section, room_share)
	for p in problems:
		print("PROBLEM  ", p)
	print("map '%s': %d problem(s), checked in %d ms" % [name, problems.size(), Time.get_ticks_msec() - started])
	quit(1 if problems.size() > 0 else 0)
