extends PanelContainer
## Chat lines, text box and emoji picker. It sits in the top half so a phone keyboard cannot cover it.

signal closed
signal line_added(text: String)

const EMOJI := ["😀", "😂", "😊", "😍", "😎", "😢", "😭", "😡", "😱", "🤔", "👍", "👎",
	"👋", "🙏", "💪", "👀", "❤", "💀", "🧟", "🔫", "🔪", "🍞", "💧", "🚗"]
const HISTORY := 50

var chat: Node  # World/Chat
var input: LineEdit
var emoji_grid: GridContainer
var _scroll: ScrollContainer
var _lines: VBoxContainer


func setup(chat_node: Node) -> void:
	chat = chat_node
	visible = false
	anchor_left = 0.15
	anchor_right = 0.85
	offset_top = 96
	offset_bottom = 356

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
	input.placeholder_text = "Say something, or /help"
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

	chat.message.connect(func(speaker, _peer, text): add_line("%s: %s" % [speaker, text]))
	chat.notice.connect(add_line)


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


## Shown with Label, never RichTextLabel: what players type is text, not markup.
func add_line(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 20)
	_lines.add_child(l)
	while _lines.get_child_count() > HISTORY:
		var oldest := _lines.get_child(0)
		_lines.remove_child(oldest)
		oldest.queue_free()
	line_added.emit(text)
	_to_bottom()


## Every listed line, newest last.
func text() -> String:
	return "\n".join(PackedStringArray(_lines.get_children().map(func(l): return l.text)))


func open() -> void:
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
