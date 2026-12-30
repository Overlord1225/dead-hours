extends RefCounted
## The one place for how the interface looks: colours, fonts, shapes, icons, item pictures, the theme and the
## small widgets. To restyle the game, change this file. Flat fills only: no gradients, glows or decoration.
## Sizes are the game's own pixels at 1600x720 (docs/design/ui-remake/index.html).

const INK := Color("#141312")
const PAN := Color("#26231f")
const LINE := Color("#3b3733")
const BONE := Color("#ece5d6")
const TEXT := Color("#f4eee2")
const DIM := Color("#b8afa0")
const RED := Color("#b9141f")
const HOT := Color("#ff8a86")
const HEALTH := Color("#d8323a")
const SURFACE := Color("#3a3530")  # a button
const SURFACE_HI := Color("#4a443d")  # hovered or selected
const SLOT := Color("#2b2825")  # an empty square of the bag
const GLASS := Color(0.078, 0.075, 0.071, 0.72)  # over the moving picture or the game
const DISC := Color(0.078, 0.075, 0.071, 0.65)  # a round touch button
const RIM := Color(0.925, 0.898, 0.84, 0.5)
const SHADE := Color(0.06, 0.05, 0.047, 0.8)  # dims what is behind a screen
const SCREEN := Color(0.09, 0.082, 0.074, 0.96)  # a full screen of the game's panels
const DEATH := Color(0.29, 0.024, 0.04, 0.72)
const RADIUS := 4
const MAPS := {"town": ["Town", "Small. A quick start."], "city": ["Bayanihan Bay", "City, 1.5 km"],
	"suburb": ["Villa Sampaguita", "Suburb, 6 km"]}
const CREDIT := "© OpenStreetMap contributors"
const CREDIT_MAP := "suburb"  # the map made from OpenStreetMap data

## 24 px line icons.
const ICONS := {
	"bag": "M6 9a6 6 0 0 1 12 0v11H6zM9 5V3h6v2M6 14h12M10 14v3h4v-3", "chat": "M4 5h16v11H10l-5 4v-4H4z", "pause": "M8 5v14M16 5v14",
	"sneak": "M15 4.5a1.8 1.8 0 1 0 .1 0M13 9l-5 3 1 4 5 1v4M9 12l-3-2-3 2M9 16l-4 4", "run": "M15 3.5a1.8 1.8 0 1 0 .1 0M13 8l-4 5 4 3v5M13 8l3 4h4M9 13l-2 4H3M13 8L8 7 6 10",
	"reload": "M19 8a8 8 0 1 0 1 5M20 3v5h-5", "door": "M6 21V3h12v18M3 21h18M14.5 12v.5", "water": "M12 3c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11z",
	"food": "M7 3v7a2 2 0 0 0 4 0V3M9 3v18M17 21v-7h-3c0-6 1-10 3-11z", "moon": "M19 14A8 8 0 1 1 10 4a7 7 0 0 0 9 10z",
	"heart": "M12 20C5 15 3 12 3 8.5a4.5 4.5 0 0 1 9-1 4.5 4.5 0 0 1 9 1c0 3.5-2 6.5-9 11.5z",
	"blood": "M12 3c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11zM9 15a3 3 0 0 0 3 3",
	"sun": "M12 8a4 4 0 1 0 .1 0M12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.5 1.5M17.5 17.5L19 19M19 5l-1.5 1.5M6.5 17.5L5 19",
	"cloud": "M7 18a4 4 0 0 1 0-8 5.5 5.5 0 0 1 10.5 1.5A3.3 3.3 0 0 1 17 18z", "rain": "M7 14a4 4 0 0 1 0-8 5.5 5.5 0 0 1 10.5 1.5A3.3 3.3 0 0 1 17 14zM8 17l-1 3M13 17l-1 3M18 17l-1 3",
	"storm": "M7 14a4 4 0 0 1 0-8 5.5 5.5 0 0 1 10.5 1.5A3.3 3.3 0 0 1 17 14zM12 14l-3 5h4l-2 4",
	"gear": "M12 9a3 3 0 1 0 .1 0M12 2v4M12 18v4M2 12h4M18 12h4M5 5l3 3M16 16l3 3M19 5l-3 3M8 16l-3 3", "user": "M12 4a4 4 0 1 0 .1 0M4 21c0-5 3-7 8-7s8 2 8 7", "play": "M7 4l12 8-12 8z",
	"people": "M8 5a3.5 3.5 0 1 0 .1 0M2 20c0-4 2-6 6-6s6 2 6 6M17 7a2.5 2.5 0 1 0 .1 0M16 14c4 0 6 2 6 5", "back": "M15 4l-8 8 8 8", "next": "M9 4l8 8-8 8", "x": "M5 5l14 14M19 5L5 19",
	"lock": "M6 11h12v10H6zM8 11V7a4 4 0 0 1 8 0v4", "horn": "M4 10v4h4l7 5V5L8 10zM18 9a4 4 0 0 1 0 6", "light": "M10 5c-8 0-8 14 0 14zM14 7h7M14 12h7M14 17h7",
	"exit": "M14 4H5v16h9M10 12h11M17 8l4 4-4 4", "fuel": "M5 21V4h9v17M4 21h11M7 8h5M14 10h3v7a1.5 1.5 0 0 0 3 0V8l-3-3",
	"craft": "M14 5l5 5-3 3-5-5zM12.5 9.5L4 18l2 2 8.5-8.5M14 5l-3-2", "skill": "M5 20v-6M12 20V9M19 20V4", "hp": "M9 3h6v6h6v6h-6v6H9v-6H3V9h6z",
	"sound": "M4 10v4h4l6 5V5L8 10zM18 8a6 6 0 0 1 0 8", "screen": "M3 5h18v12H3zM8 21h8",
	"pad": "M7 8h10a5 5 0 0 1 0 10c-2 0-2-2-5-2s-3 2-5 2A5 5 0 0 1 7 8zM8 11v4M6 13h4M16 12v.1M18 14v.1",
	"drop": "M12 4v12M7 11l5 5 5-5M5 20h14", "bed": "M3 19V6M3 15h18v4M21 15v-3a3 3 0 0 0-3-3H9v6M6 11v.1",
	"hand": "M8 13V5a1.5 1.5 0 0 1 3 0v6V4a1.5 1.5 0 0 1 3 0v7V6a1.5 1.5 0 0 1 3 0v9c0 4-2 6-6 6-3 0-4-2-7-7 0-2 2-2 4 1z",
	"fist": "M6 11V8a2 2 0 0 1 4 0V6a2 2 0 0 1 4 0v1a2 2 0 0 1 4 0v7c0 4-3 6-6 6s-6-2-6-6zM10 8v4M14 7v5M6 12h6",
}

## Item pictures, 64 px. COL stands for the item's colour in item_db.gd.
const PICTURES := {
	"tin": '<rect x="16" y="12" width="32" height="42" rx="3" fill="#8f8a82"/><rect x="16" y="20" width="32" height="26" fill="COL"/><path d="M24 33c4-6 12-4 14 2-3 5-13 4-14-2z" fill="#6e2a16"/>',
	"box": '<rect x="14" y="14" width="36" height="40" fill="COL"/><path d="M14 14h36v12H14z" fill="#b9141f"/><circle cx="32" cy="40" r="8" fill="#f1dca9"/>',
	"food": '<path d="M10 40c0-14 10-22 24-22s20 9 20 20-10 16-24 16-20-4-20-14z" fill="COL"/><path d="M22 28l6 6M34 26l6 6" stroke="#2c2623" stroke-width="3"/>',
	"bottle": '<path d="M27 8h10v8c5 4 7 6 7 12v26H20V28c0-6 2-8 7-12z" fill="COL"/><rect x="26" y="5" width="12" height="7" fill="#e9f2f8"/><rect x="20" y="32" width="24" height="11" fill="#e9f2f8"/>',
	"can": '<rect x="20" y="10" width="24" height="46" rx="4" fill="COL"/><path d="M20 40l24-16v8L20 48z" fill="#f0e6da"/>',
	"band": '<circle cx="29" cy="34" r="19" fill="#eeeeee"/><circle cx="29" cy="34" r="8" fill="#b7b2a8"/><path d="M29 53h27V43H45z" fill="#d5d0c6"/><path d="M42 20h8M46 16v8" stroke="#b9141f" stroke-width="4"/>',
	"pills": '<rect x="18" y="20" width="28" height="36" rx="4" fill="COL"/><rect x="20" y="10" width="24" height="10" fill="#e9f2f8"/><path d="M32 30v16M24 38h16" stroke="#b9141f" stroke-width="5"/>',
	"aid": '<rect x="8" y="18" width="48" height="36" rx="4" fill="COL"/><path d="M24 18v-6h16v6" fill="none" stroke="#a83a36" stroke-width="4"/><path d="M32 26v20M22 36h20" stroke="#ffffff" stroke-width="7"/>',
	"cloth": '<path d="M10 22l22-10 22 10-22 10zM10 22v18l22 12V32zM54 22v18L32 52V32z" fill="#9aa0a6"/><path d="M10 22v18l22 12V32z" fill="#747a80"/>',
	"plank": '<path d="M6 44L46 8l12 8-40 38z" fill="#a47148"/><path d="M6 44l12 10v4L6 49z" fill="#6f4629"/><path d="M16 42l30-27M24 45l26-24" stroke="#7f5433" stroke-width="2"/>',
	"nails": '<path d="M16 12h12M22 12v38l-1 6M34 16h12M40 16v36l1 5" stroke="#a9a9a9" stroke-width="5" fill="none"/>',
	"hammer": '<path d="M28 22h8v36h-8z" fill="#8b5a2b"/><path d="M14 10h28l8 6v8H14z" fill="#8b8b8b"/>',
	"matches": '<rect x="12" y="24" width="40" height="28" rx="2" fill="COL"/><path d="M22 24V12M32 24V10M42 24V14" stroke="#c8a06a" stroke-width="4"/><path d="M22 12v-2M32 10V8M42 14v-2" stroke="#b9141f" stroke-width="7"/>',
	"jerry": '<path d="M16 18h22l10 10v28H16z" fill="COL"/><path d="M20 18v-8h14v8" fill="none" stroke="#8a2f2f" stroke-width="5"/><path d="M22 30l20 20M42 30L22 50" stroke="#5a1f1f" stroke-width="3"/>',
	"seed": '<path d="M18 10h28v46H18z" fill="#d8c59a"/><ellipse cx="32" cy="36" rx="9" ry="13" fill="COL"/>',
	"pipe": '<path d="M12 56l-4-4 40-44 8 8z" fill="COL"/><path d="M44 4l16 16" stroke="#54585f" stroke-width="5"/>',
	"bat": '<path d="M10 54l4 2 40-38c4-5-3-13-9-9L9 50z" fill="#b5834a"/><path d="M10 54l4 2 9-9-5-5-9 8z" fill="#2c2623"/>',
	"bar": '<path d="M16 58L42 18c4-8 12-8 14-2" fill="none" stroke="COL" stroke-width="7"/><path d="M12 56l8 6" stroke="#54585f" stroke-width="4"/>',
	"shovel": '<path d="M14 54l28-32" stroke="#8b5a2b" stroke-width="6"/><path d="M36 14l14-8 10 10-8 14-10 2-8-8z" fill="#8b8b8b"/>',
	"blade": '<path d="M22 42L52 8l6-2-2 8-28 34z" fill="COL"/><path d="M14 40l14 14M22 48L10 60" stroke="#2c2623" stroke-width="6"/>',
	"pistol": '<path d="M8 18h46v11H34c0 6-3 8-8 8l-4 17H10l5-24H8z" fill="#6d6d80"/><path d="M8 18h46v5H8z" fill="#9a9ab0"/>',
	"long": '<path d="M4 40l14-12h14l28-10 2 6-28 12-6 2-6-4-8 16H6z" fill="COL"/><path d="M30 28l30-10" stroke="#8b8b8b" stroke-width="3"/>',
	"ammo": '<path d="M12 54V28c0-6 3-10 5-12 2 2 5 6 5 12v26zM27 54V28c0-6 3-10 5-12 2 2 5 6 5 12v26zM42 54V28c0-6 3-10 5-12 2 2 5 6 5 12v26z" fill="COL"/><path d="M12 28h10M27 28h10M42 28h10" stroke="#8a4f22" stroke-width="3"/>',
	"kit": '<path d="M10 22h44v32H10z" fill="COL"/><path d="M10 22l8-10h44l-8 10z" fill="#c8a06a"/><path d="M54 22l8-10v32l-8 10z" fill="#5f3d1c"/><path d="M10 38h44M32 22v32" stroke="#4a3019" stroke-width="3"/>',
	"torso": '<path d="M22 10l10 6 10-6 14 10-6 14-6-3v25H20V31l-6 3-6-14z" fill="COL"/><path d="M32 16v40" stroke="#2c2623" stroke-width="3"/>',
	"legs": '<path d="M18 8h28l4 48H36l-4-30-4 30H14z" fill="COL"/><path d="M18 15h28" stroke="#2c2623" stroke-width="3"/>',
	"feet": '<path d="M18 8h20v26l18 8v12H18z" fill="COL"/><path d="M18 50h38v6H18z" fill="#2c2018"/>',
	"head": '<path d="M10 42c0-30 44-30 44 0z" fill="COL"/><path d="M8 42h48v8H8z" fill="#2c2623"/><path d="M10 42h44v7H10z" fill="COL"/>',
	"key": '<circle cx="20" cy="32" r="12" fill="none" stroke="#d4af37" stroke-width="6"/><path d="M32 32h26M48 32v12M57 32v9" stroke="#d4af37" stroke-width="6"/>',
}
const PICTURE_OF := {"canned_beans": "tin", "warm_beans": "tin", "crackers": "box", "soda": "can", "bandage": "band", "splint": "plank",
	"antibiotics": "pills", "rehydration_salts": "pills", "first_aid_kit": "aid", "repair_kit": "aid", "cloth": "cloth", "plank": "plank",
	"nails": "nails", "hammer": "hammer", "matches": "matches", "pipe": "pipe", "bat": "bat", "crowbar": "bar", "shovel": "shovel",
	"knife": "blade", "machete": "blade", "sword": "blade", "pistol": "pistol", "rifle": "long", "shotgun": "long"}
const PICTURE_BY_TYPE := {"food": "food", "drink": "bottle", "medical": "pills", "material": "cloth", "tool": "hammer", "fuel": "jerry",
	"seed": "seed", "ammo": "ammo", "kit": "kit", "key": "key", "melee": "pipe", "firearm": "pistol"}

static var _cache := {}
static var _theme: Theme


static func font(bold := false) -> Font:
	return load("res://assets/ui/BarlowSemiCondensed-%s.ttf" % ("Bold" if bold else "SemiBold"))


static func _svg(key: String, body: String, box_size: int, px: int) -> Texture2D:
	if not _cache.has(key):
		var img := Image.new()
		img.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">%s</svg>' % [box_size, box_size, box_size, box_size, body], float(px) / box_size)
		_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


## A white line icon, to be tinted by whoever draws it.
static func icon(icon_name: String, px := 44) -> Texture2D:
	return _svg("%s:%d" % [icon_name, px], '<path d="%s" fill="none" stroke="#ffffff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>' % ICONS.get(icon_name, ""), 24, px)


static func item_icon(id: String, px := 72) -> Texture2D:
	var info: Dictionary = ItemDB.info(id)
	var pic: String = PICTURE_OF.get(id, "")
	if pic == "":
		pic = str(info.get("slot", "")) if info.get("type", "") == "clothing" else str(PICTURE_BY_TYPE.get(info.get("type", ""), "kit"))
	return _svg("item:%s:%d" % [id, px], str(PICTURES.get(pic, PICTURES["kit"])).replace("COL", str(info.get("color", "#9aa0a6"))), 64, px)


static func box(color: Color, radius := RADIUS, pad := 0, border := 0, border_color := Color.TRANSPARENT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	s.set_border_width_all(border)
	s.border_color = border_color
	return s


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	_theme = t
	t.default_font = font()
	t.default_font_size = 28
	t.set_color("font_color", "Label", TEXT)
	_button_styles(t, "Button", SURFACE, SURFACE_HI, BONE, TEXT, INK)
	t.set_type_variation("Primary", "Button")
	_button_styles(t, "Primary", BONE, Color.WHITE, DIM, INK, INK)
	t.set_type_variation("Glass", "Button")
	_button_styles(t, "Glass", GLASS, SURFACE_HI, BONE, TEXT, INK)
	t.set_type_variation("Flat", "Button")
	_button_styles(t, "Flat", Color.TRANSPARENT, SURFACE, BONE, TEXT, INK)
	t.set_stylebox("normal", "LineEdit", box(GLASS, RADIUS, 20, 2, LINE))
	t.set_stylebox("focus", "LineEdit", box(Color.TRANSPARENT, RADIUS, 20, 3, BONE))
	t.set_color("font_color", "LineEdit", BONE)
	t.set_color("font_placeholder_color", "LineEdit", DIM)
	t.set_stylebox("panel", "PanelContainer", box(SCREEN, RADIUS, 16))
	for style in [["slider", SURFACE_HI], ["grabber_area", BONE], ["grabber_area_highlight", BONE]]:
		var bar := box(style[1], 5)
		bar.content_margin_top = 5
		bar.content_margin_bottom = 5
		t.set_stylebox(style[0], "HSlider", bar)
	var knob := _svg("knob", '<circle cx="20" cy="20" r="20" fill="#ece5d6"/>', 40, 40)
	for n in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(n, "HSlider", knob)
	t.set_stylebox("background", "ProgressBar", box(GLASS, 3))
	t.set_stylebox("fill", "ProgressBar", box(BONE, 3))
	for n in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(n, "VScrollBar", box(RIM, 3, 4))
	t.set_stylebox("scroll", "VScrollBar", StyleBoxEmpty.new())
	return t


static func _button_styles(t: Theme, type: String, normal: Color, hover: Color, down: Color, color: Color, down_color: Color) -> void:
	t.set_stylebox("normal", type, box(normal, RADIUS, 16))
	t.set_stylebox("hover", type, box(hover, RADIUS, 16))
	t.set_stylebox("pressed", type, box(down, RADIUS, 16))
	t.set_stylebox("hover_pressed", type, box(down, RADIUS, 16))
	t.set_stylebox("disabled", type, box(GLASS, RADIUS, 16))
	t.set_stylebox("focus", type, box(Color.TRANSPARENT, RADIUS, 0, 3, HOT))
	for n in ["font_color", "font_focus_color", "font_hover_color", "icon_normal_color", "icon_focus_color", "icon_hover_color"]:
		t.set_color(n, type, color)
	for n in ["font_pressed_color", "font_hover_pressed_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		t.set_color(n, type, down_color)
	t.set_color("font_disabled_color", type, Color(1, 1, 1, 0.35))
	t.set_constant("h_separation", type, 14)


static func label(text: String, size := 28, color := TEXT, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if bold:
		l.add_theme_font_override("font", font(true))
	return l


static func wrapped(text: String, size := 26, color := DIM) -> Label:
	var l := label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## kind: "" (solid), "Primary", "Glass" or "Flat".
static func button(text: String, w := 0.0, h := 84.0, kind := "", icon_name := "", size := 32) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, h)
	b.theme_type_variation = kind
	b.add_theme_font_size_override("font_size", size)
	if icon_name != "":
		b.icon = icon(icon_name, 44)
		if text == "":
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return b


static func card(color := PAN, pad := 16) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(color, RADIUS, pad))
	return p


static func shade(color := SHADE) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return r


static func icon_rect(tex: Texture2D, color := Color.WHITE) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.modulate = color
	r.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func hbox(gap := 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	return h


static func vbox(gap := 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	return v


## A square of the bag grid. id "" is an empty place; share (0..1) draws the wear bar.
static func slot(id: String, count := 0, share := -1.0, selected := false, side := 112.0) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(side, side)
	b.focus_mode = Control.FOCUS_NONE
	var normal := box(SURFACE_HI if selected else SLOT, RADIUS, 0, 3, BONE if selected else Color.TRANSPARENT)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(state, normal)
	if id == "":
		b.disabled = true
		return b
	b.tooltip_text = ItemDB.item_name(id)
	var pic := icon_rect(item_icon(id, int(side * 0.64)))
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(pic)
	if count > 1:
		var n := label(str(count), 25)
		n.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 6)
		n.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		n.grow_vertical = Control.GROW_DIRECTION_BEGIN
		b.add_child(n)
	if share >= 0.0:
		for part in [[1.0, INK], [share, BONE]]:
			var r := ColorRect.new()
			r.color = part[1]
			r.position = Vector2(8, side - 12)
			r.size = Vector2((side - 16.0) * float(part[0]), 6)
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(r)
	return b


## Back button and screen title, top left.
static func title_bar(text: String, back: Callable) -> HBoxContainer:
	var h := hbox(20)
	h.position = Vector2(48, 32)
	var b := button("", 96, 96, "Glass", "back")
	b.pressed.connect(back)
	h.add_child(b)
	h.add_child(label(text, 44, TEXT, true))
	return h


## One choice out of a row of buttons.
class Segmented extends HBoxContainer:
	signal picked(i: int)

	var selected := 0:
		set(v):
			selected = v
			for i in get_child_count():
				(get_child(i) as Button).set_pressed_no_signal(i == v)

	func setup(options: Array, at: int, h := 88.0) -> void:
		add_theme_constant_override("separation", 0)
		for i in options.size():
			var b := Button.new()
			b.text = str(options[i])
			b.theme_type_variation = "Glass"
			b.toggle_mode = true
			b.custom_minimum_size = Vector2(0, h)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.pressed.connect(func():
				selected = i
				picked.emit(i))
			add_child(b)
		selected = at


## An on/off switch without words.
class Switch extends Button:
	const Look := preload("res://scripts/ui.gd")

	func _init(on := false) -> void:
		toggle_mode = true
		button_pressed = on
		custom_minimum_size = Vector2(100, 52)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())
		toggled.connect(func(_on): queue_redraw())

	func _draw() -> void:
		draw_style_box(Look.box(Look.BONE if button_pressed else Look.SURFACE_HI, 26), Rect2(0, 0, 100, 52))
		draw_circle(Vector2(74 if button_pressed else 26, 26), 20, Look.RED if button_pressed else Look.DIM)
