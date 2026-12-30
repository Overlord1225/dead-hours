extends RefCounted
## A list of players, device id -> name, kept in a file of its own: the ban list (bans.json) or the whitelist.

var warning := ""  # set when the file could not be read
var _path := ""
var _players := {}


func _init(dir: String, file := "bans.json", title := "ban list") -> void:
	_path = dir.path_join(file)
	if not FileAccess.file_exists(_path):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(_path)) == OK and json.data is Dictionary:
		_players = json.data
	else:
		DirAccess.copy_absolute(_path, _path + ".bad")
		warning = "%s is damaged; the %s starts empty. A copy is in %s.bad" % [_path, title, _path]


func has(uid: String) -> bool:
	return _players.has(uid)


func add(uid: String, name: String) -> void:
	_players[uid] = name
	_write()


## By device id, or by name ignoring case. False when nothing matched.
func remove(who: String) -> bool:
	var found := false
	for uid in _players.keys():
		if uid == who or str(_players[uid]).to_lower() == who.to_lower():
			_players.erase(uid)
			found = true
	if found:
		_write()
	return found


func _write() -> void:
	DirAccess.make_dir_recursive_absolute(_path.get_base_dir())
	var f := FileAccess.open(_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_players))
