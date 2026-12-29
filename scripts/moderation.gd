extends RefCounted
## The server's ban list: device id -> name, kept in <dir>/bans.json.

var warning := ""  # set when the file could not be read
var _path := ""
var _bans := {}


func _init(dir: String) -> void:
	_path = dir.path_join("bans.json")
	if not FileAccess.file_exists(_path):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(_path)) == OK and json.data is Dictionary:
		_bans = json.data
	else:
		DirAccess.copy_absolute(_path, _path + ".bad")
		warning = "%s is damaged; the ban list starts empty. A copy is in %s.bad" % [_path, _path]


func is_banned(uid: String) -> bool:
	return _bans.has(uid)


func ban(uid: String, name: String) -> void:
	_bans[uid] = name
	_write()


## By device id, or by name ignoring case. False when nothing matched.
func unban(who: String) -> bool:
	var found := false
	for uid in _bans.keys():
		if uid == who or str(_bans[uid]).to_lower() == who.to_lower():
			_bans.erase(uid)
			found = true
	if found:
		_write()
	return found


func _write() -> void:
	DirAccess.make_dir_recursive_absolute(_path.get_base_dir())
	var f := FileAccess.open(_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_bans))
