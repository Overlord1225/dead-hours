extends Control
## Main menu built in code: Host, LAN game list, manual IP join.

var _list: VBoxContainer
var _status: Label
var _ip_edit: LineEdit


func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.09, 0.1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.custom_minimum_size = Vector2(620, 0)
	box.position = Vector2(-310, -280)
	box.add_theme_constant_override("separation", 14)
	add_child(box)

	var title := Label.new()
	title.text = "DEAD HOURS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 56)
	box.add_child(title)

	var name_edit := LineEdit.new()
	name_edit.text = Net.player_name
	name_edit.placeholder_text = "Your name"
	name_edit.max_length = 14
	name_edit.add_theme_font_size_override("font_size", 28)
	name_edit.text_changed.connect(func(t: String):
		Net.player_name = t.strip_edges() if not t.strip_edges().is_empty() else "Survivor"
		Net.save_identity())
	box.add_child(name_edit)

	var host_btn := _button("Host new game")
	host_btn.pressed.connect(_on_host)
	box.add_child(host_btn)

	var cont_btn := _button("Continue saved game")
	cont_btn.pressed.connect(_on_continue)
	box.add_child(cont_btn)

	if not Net.last_ip.is_empty():
		var rejoin_btn := _button("Rejoin " + Net.last_ip)
		rejoin_btn.pressed.connect(func(): _join(Net.last_ip))
		box.add_child(rejoin_btn)

	var lan_label := Label.new()
	lan_label.text = "Games on this Wi-Fi:"
	lan_label.add_theme_font_size_override("font_size", 24)
	box.add_child(lan_label)

	_list = VBoxContainer.new()
	_list.custom_minimum_size = Vector2(0, 120)
	box.add_child(_list)

	_ip_edit = LineEdit.new()
	_ip_edit.placeholder_text = "Or type host IP, e.g. 192.168.1.20"
	_ip_edit.add_theme_font_size_override("font_size", 28)
	box.add_child(_ip_edit)

	var join_btn := _button("Join by IP")
	join_btn.pressed.connect(func(): _join(_ip_edit.text.strip_edges()))
	box.add_child(join_btn)

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 22)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(_status)

	if not Net.notice.is_empty():
		_status.text = Net.notice
		Net.notice = ""

	Net.games_changed.connect(_refresh_list)
	Net.connected.connect(_on_connected)
	Net.connection_failed.connect(func(): _status.text = "Connection failed.")
	Net.start_listening()
	_refresh_list()


func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 76)
	b.add_theme_font_size_override("font_size", 32)
	return b


func _refresh_list() -> void:
	for c in _list.get_children():
		c.queue_free()
	if Net.games.is_empty():
		var l := Label.new()
		l.text = "(searching...)"
		l.add_theme_font_size_override("font_size", 22)
		_list.add_child(l)
		return
	for ip in Net.games:
		var b := _button("%s  (%s)" % [Net.games[ip]["name"], ip])
		b.pressed.connect(_join.bind(ip))
		_list.add_child(b)


func _on_continue() -> void:
	var data := SaveSystem.latest()
	if data.is_empty():
		_status.text = "No saved game found."
		return
	Net.pending_load = data
	if Net.host() != OK:
		_status.text = "Could not start host."
		return
	get_tree().change_scene_to_file("res://scenes/world.tscn")


func _on_host() -> void:
	Net.pending_load = {}
	if Net.host() != OK:
		_status.text = "Could not start host."
		return
	get_tree().change_scene_to_file("res://scenes/world.tscn")


func _join(ip: String) -> void:
	if ip.is_empty():
		_status.text = "Enter an IP first."
		return
	_status.text = "Connecting to %s ..." % ip
	if Net.join(ip) != OK:
		_status.text = "Could not start client."


func _on_connected() -> void:
	get_tree().change_scene_to_file("res://scenes/world.tscn")
