extends CanvasLayer
## Covers the screen while a world is built, so that the slow first frames are not seen.

var _bar: ProgressBar


func _init() -> void:
	layer = 10  # above the HUD
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.09, 0.1)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)  # it also stops taps from reaching what is under it
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 16)
	bg.add_child(box)
	var text := Label.new()
	text.text = "Loading..."
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.add_theme_font_size_override("font_size", 40)
	box.add_child(text)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(420, 18)
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.show_percentage = false
	box.add_child(_bar)


func set_progress(share: float) -> void:
	_bar.value = share


func finish() -> void:
	queue_free()
