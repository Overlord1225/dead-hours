extends RefCounted
## The profile badge a player is known by: a circle in their colour with the first letter of their name. Used over
## the head (player.gd), on the map (minimap.gd) and in the chat (chat_panel.gd).

const INK := Color("#171411")
const SIZE := 128  # px of the texture
const RIM := 9.0  # px of dark edge, so that it stands out on anything

static var _textures := {}  # fill -> texture


static func initial(name: String) -> String:
	var s := name.strip_edges()
	return "?" if s.is_empty() else s.left(1).to_upper()


## Dark on light fills and white on dark ones.
static func letter_color(fill: Color) -> Color:
	return INK if fill.get_luminance() > 0.51 else Color.WHITE


## A filled circle with a dark rim.
static func texture(fill: Color) -> Texture2D:
	if not _textures.has(fill):
		var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		var mid := Vector2.ONE * SIZE * 0.5
		var r := SIZE * 0.5 - 1.0
		for y in SIZE:
			for x in SIZE:
				var d := Vector2(x + 0.5, y + 0.5).distance_to(mid)
				var c := fill.lerp(INK, clampf(d - (r - RIM), 0.0, 1.0))
				c.a = clampf(r - d + 0.5, 0.0, 1.0)
				img.set_pixel(x, y, c)
		img.generate_mipmaps()
		_textures[fill] = ImageTexture.create_from_image(img)
	return _textures[fill]
