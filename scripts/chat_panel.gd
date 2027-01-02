extends PanelContainer
## Chat lines, text box and emoji picker. It sits in the top half so a phone keyboard cannot cover it. On a touch
## screen it opens beside the health bars, where the layout editor puts it.

signal closed
signal line_added(text: String)

const EMOJI := ["😀", "😂", "😊", "😍", "😎", "😢", "😭", "😡", "😱", "🤔", "👍", "👎",
	"👋", "🙏", "💪", "👀", "❤", "💀", "🧟", "🔫", "🔪", "🍞", "💧", "🚗"]
const HISTORY := 50
const PlayerBadge := preload("res://scripts/player_badge.gd")
const LayoutEditor := preload("res://scripts/layout_editor.gd")
const BADGE_PX := 24

var chat: Node  # World/Chat
var input: LineEdit
var emoji_grid: GridContainer
var _scroll: ScrollContainer
var _lines: VBoxContainer


func setup(chat_node: Node) -> void:
	chat = chat_node
	visible = false

	var box := VBoxContainer.new()
	add_child(box)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(_scroll)
	_lines = VBoxContainer.new()
	_lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_lines)

	emoji_grid = GridContainer.new()
	emoji_grid.columns = 12
	emoji_grid.visible = false
	box.add_child(emoji_grid)
	for e in EMOJI:
		var b := _button(e, 56)
		b.pressed.connect(func():
			input.insert_text_at_caret(e)
			input.grab_focus())
		emoji_grid.add_child(b)

	var row := HBoxContainer.new()
	box.add_child(row)
	input = LineEdit.new()
	input.max_length = 200  # room for commands; the server cuts chat to 120
	input.placeholder_text = "Chat or /help"
	input.keep_editing_on_text_submit = true
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.add_theme_font_size_override("font_size", 22)
	input.text_submitted.connect(func(_t): submit())
	row.add_child(input)
	var emoji := _button(EMOJI[0], 64)
	emoji.pressed.connect(func(): emoji_grid.visible = not emoji_grid.visible)
	row.add_child(emoji)
	var send := _button("Send", 100)
	send.pressed.connect(submit)
	row.add_child(send)
	var close_btn := _button("X", 56)
	close_btn.pressed.connect(func(): closed.emit())
	row.add_child(close_btn)

	chat.message.connect(func(speaker, peer, text): add_line(text, speaker, chat.world.color_of(peer)))
	chat.notice.connect(add_line)
	Settings.changed.connect(_place)
	Settings.device_changed.connect(_place)
	_place()


func _place() -> void:
	if Settings.touch:
		var r := LayoutEditor.chat_at(get_viewport_rect().size)
		emoji_grid.columns = int((r.size.x - 40.0) / (emoji_grid.get_child(0).get_combined_minimum_size().x + 4.0))  # the emoji must not widen it
		anchor_left = 0.0
		anchor_right = 0.0
		offset_left = r.position.x
		offset_right = r.end.x
		offset_top = r.position.y
		offset_bottom = r.end.y
	else:
		emoji_grid.columns = 12
		anchor_left = 0.15
		anchor_right = 0.85
		offset_left = 0
		offset_right = 0
		offset_top = 96
		offset_bottom = 356


func _button(text: String, w: float) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE  # keeps the phone keyboard up while picking and sending
	b.custom_minimum_size = Vector2(w, 50)
	b.add_theme_font_size_override("font_size", 22)
	return b


func submit() -> void:
	chat.send(input.text)
	input.clear()
	emoji_grid.visible = false


## What players type is text, not markup: it only ever goes in with add_text, never as BBCode. A line said by
## `who` starts with their badge and their name in `color`.
func add_line(text: String, who := "", color := Color.WHITE) -> void:
	var runs: Array = [[text, null]] if who.is_empty() else [[who, color], [": " + text, null]]
	var l := RichTextLabel.new()
	l.bbcode_enabled = false
	l.fit_content = true
	l.scroll_active = false
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_PASS  # a drag on a line scrolls the list
	l.add_theme_font_size_override("normal_font_size", 20)
	if not who.is_empty():
		_add_badge(l, who, color)
	for run in runs:
		if run[1] != null:
			l.push_color(run[1])
		l.add_text(run[0])
		if run[1] != null:
			l.pop()
	l.set_meta("runs", runs)
	_lines.add_child(l)
	while _lines.get_child_count() > HISTORY:
		var oldest := _lines.get_child(0)
		_lines.remove_child(oldest)
		oldest.queue_free()
	line_added.emit(text if who.is_empty() else "%s: %s" % [who, text])
	_to_bottom()


## The badge in a line of text: the circle, and its letter drawn over it.
func _add_badge(l: RichTextLabel, who: String, color: Color) -> void:
	var img := PlayerBadge.texture(color)
	l.add_image(img, BADGE_PX, BADGE_PX, Color.WHITE, INLINE_ALIGNMENT_CENTER)
	l.add_text(" ")
	var letter := Label.new()
	letter.text = PlayerBadge.initial(who)
	letter.size = Vector2(BADGE_PX, BADGE_PX)
	letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	letter.add_theme_font_size_override("font_size", 16)
	letter.add_theme_color_override("font_color", PlayerBadge.letter_color(color))
	letter.add_theme_constant_override("outline_size", 0)
	letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_child(letter)


## Every listed line, newest last.
func text() -> String:
	return "\n".join(PackedStringArray(_lines.get_children().map(func(l): return l.get_parsed_text())))


func open() -> void:
	_place()
	visible = true
	input.grab_focus()
	_to_bottom()


func shut() -> void:
	input.release_focus()
	emoji_grid.visible = false
	visible = false


func _to_bottom() -> void:
	if not is_inside_tree():
		return
	await get_tree().process_frame  # the new line has no height until the next layout
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)
