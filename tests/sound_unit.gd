extends SceneTree
## Headless test of the recorded sounds, the ambience, the menu music and the credits.
## Run: godot --headless --path <project> --script res://tests/sound_unit.gd

const EVENTS := ["step", "hit", "swing", "shot", "reload", "door", "locked", "glass", "pickup", "craft", "open",
	"eat", "drink", "fall", "hurt", "hurt_female", "groan", "engine", "horn", "thunder",
	"car_door", "engine_start", "engine_stop"]
const LOOPS := ["wind", "rain", "day", "night", "menu"]

var fails := 0


func check(name: String, cond: bool, detail: String = "") -> void:
	if cond:
		print("PASS  ", name)
	else:
		fails += 1
		print("FAIL  ", name, "  ", detail)


func _initialize() -> void:
	_run()


func _files(dir: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() in ["ogg", "wav", "mp3"]:
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_files(dir.path_join(d)))
	return out


func _run() -> void:
	await process_frame
	var sfx: Node = root.get_node("Sfx")
	for e in EVENTS:
		var s: AudioStream = sfx.stream(e)
		check("%s is recorded" % e, s != null and not s is AudioStreamWAV, str(s))
	for e in LOOPS:
		var s: AudioStream = sfx.stream(e)
		check("%s loops" % e, s is AudioStreamOggVorbis and s.loop, str(s))
	check("engine loops", sfx.stream("engine") is AudioStreamOggVorbis and sfx.stream("engine").loop)
	var step: AudioStream = sfx.stream("step")
	check("steps vary", step is AudioStreamRandomizer and step.streams_count >= 4)

	var player_script: GDScript = load("res://scripts/player.gd")
	var cry: Node = player_script.new()
	for g in ["female", "male"]:
		cry.look_gender = g
		cry.hurt_cry()
		var played: AudioStreamPlayer = sfx._pool[(sfx._pool_i + sfx.POOL - 1) % sfx.POOL]
		var want := "hurt_female" if g == "female" else "hurt"
		check("a %s character cries in their own voice" % g, played.stream == sfx.stream(want))
	cry.free()
	var rpc: Dictionary = player_script.get_rpc_config().get(&"hurt_cry", {})
	check("the other players hear the cry", rpc.get("call_local", false)
			and rpc.get("rpc_mode") == MultiplayerAPI.RPC_MODE_AUTHORITY, str(rpc))

	sfx.menu_music(true)
	check("menu music plays on the Music bus", sfx._music.playing and sfx._music.bus == "Music")
	for i in 40:
		sfx.set_ambience(false, 1.0)
	check("the world has no menu music", not sfx._music.playing)
	check("birds by day", sfx._day.volume_db > -30.0 and sfx._night.volume_db < -50.0)
	for i in 40:
		sfx.set_ambience(false, 0.0)
	check("crickets by night", sfx._night.volume_db > -30.0 and sfx._day.volume_db < -50.0)
	for i in 40:
		sfx.set_ambience(true, 1.0)
	check("rain hushes both", sfx._rain.volume_db > -30.0 and sfx._day.volume_db < -50.0 and sfx._night.volume_db < -50.0)
	sfx.stop_ambience()
	check("ambience stops", [sfx._rain, sfx._wind, sfx._day, sfx._night].all(func(p): return p.volume_db <= -60.0))

	var credits := FileAccess.get_file_as_string("res://assets/audio/credits.txt")
	var files := _files("res://assets/audio")
	check("audio files present", files.size() > 20, str(files.size()))
	var bytes := 0
	var missing: Array = []
	for f: String in files:
		bytes += FileAccess.get_file_as_bytes(f).size()
		var found := false
		for line in credits.split("\n"):
			var cols := line.split(" | ")
			if cols.size() == 4 and cols[0] == f.trim_prefix("res://assets/audio/") and cols[1].begins_with("https://") \
					and (cols[3].strip_edges() == "CC0" or cols[3].begins_with("CC-BY ")):
				found = true
		if not found:
			missing.append(f)
	check("every file is credited with source, author and licence", missing.is_empty(), str(missing))
	check("audio stays small", bytes < 15 * 1024 * 1024, str(bytes))

	var menu: Control = load("res://scripts/menu.gd").new()
	var screen: Control = menu._build_credits()
	var words := " ".join(screen.find_children("*", "Label", true, false).map(func(l): return l.text))
	var unnamed: Array = []
	for line in credits.split("\n"):
		var cols := line.split(" | ")
		if cols.size() == 4 and cols[1].begins_with("https://") and not words.contains(cols[2]):
			unnamed.append(cols[2])
	check("the game shows every sound author", words.contains("Sounds") and unnamed.is_empty(), str(unnamed))
	screen.free()
	menu.free()

	print("sound unit done: %d failure(s)" % fails)
	quit(mini(fails, 1))
