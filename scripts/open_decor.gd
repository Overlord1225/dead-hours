extends RefCounted
## What is drawn on the mountain buildings besides walls, roof and furniture: the posts of the native house, its granary
## and the open pavilions, their rails, and the things of the trade that stand about in them. Coordinates are meters on
## the template facing south (tools/suburb_templates.py) and turn with the building.

const Exterior := preload("res://scripts/exterior.gd")

const LOOKS := ["bale", "granary", "view_deck", "trail_shed", "carving_workshop", "sawmill_shed", "cabin"]
const POST_H := 2.5
const TIMBER := Color("#5e3a22")
const PALE := Color("#a8814e")  # fresh cut wood
const DUST := Color("#b79b6a")
const STONE := Color("#77736a")


## The drawing and what is solid, for the part of `b` whose middle lies in the chunk `area`:
## {shape: Exterior.Shape, boxes: [AABB], cells: [Vector2i]}.
static func build(b: Dictionary, area: Rect2) -> Dictionary:
	var out := {"shape": Exterior.Shape.new(), "boxes": [], "cells": []}
	out["shape"].edges = true  # worn and stained, as the furniture is
	var look: String = b.get("look", "")
	var full := Rect2(b["full"])
	var turns: int = ["s", "e", "n", "w"].find(b.get("front", "s"))
	var size := full.size if turns % 2 == 0 else Vector2(full.size.y, full.size.x)  # as drawn, facing south
	var at := {"out": out, "area": area, "full": full, "size": size, "turns": maxi(turns, 0)}
	var w := size.x
	var d := size.y
	var id: String = b["id"]
	match look:
		"bale", "granary":
			for x: float in [0.0, w]:
				for z: float in [0.0, d]:
					_box(at, Rect2(x - 0.17, z - 0.17, 0.34, 0.34), 0.0, POST_H, TIMBER)
					_box(at, Rect2(x - 0.24, z - 0.24, 0.48, 0.48), 0.0, 0.18, STONE)  # the footing stone
					if look == "granary":  # the wooden discs that keep rats out
						_box(at, Rect2(x - 0.34, z - 0.34, 0.68, 0.68), 1.75, 1.87, PALE.darkened(0.25))
		"cabin":  # the ends of the wall logs, crossed at every corner
			for x: float in [0.0, w]:
				for z: float in [0.0, d]:
					for i in 8:
						var log := Rect2(x - 0.32, z - 0.14, 0.64, 0.28) if i % 2 == 0 else Rect2(x - 0.14, z - 0.32, 0.28, 0.64)
						_box(at, log, i * 0.31, i * 0.31 + 0.27, TIMBER.lightened(0.06 * (i % 3)))
		"view_deck":
			_posts(at, [0.15, w * 0.5, w - 0.15], [0.15, d - 0.15])
			_rail(at, Vector2(0, 0), Vector2(w, 0))
			_rail(at, Vector2(0, 0), Vector2(0, d))
			_rail(at, Vector2(w, 0), Vector2(w, d))
			# souvenirs on the counter: woven baskets, folded cloth, wooden spoons
			var goods := [Color("#9c6b30"), Color("#8c2a22"), Color("#c19a55"), Color("#2f4f6f"), Color("#7a4a26")]
			for i in 5:
				_box(at, Rect2(8.44, 5.35 + i * 0.29, 0.3, 0.22), 0.95, 1.06 + Exterior.pick(id, i, 3) * 0.05, goods[i])
			for i in 3:  # baskets on the floor beside the counter
				_box(at, Rect2(8.2 + i * 0.55, 7.75, 0.4, 0.4), 0.0, 0.34 + Exterior.pick(id, 9 + i, 3) * 0.06, goods[i * 2])
		"trail_shed":
			_posts(at, [0.15, w - 0.15], [0.15, d - 0.15])
			_rail(at, Vector2(0, 0), Vector2(w, 0))
			_box(at, Rect2(0.2, 0.08, w - 0.4, 0.08), 0.15, 0.95, TIMBER.lightened(0.08))  # planks behind the bench
			_box(at, Rect2(3.5, 3.1, 0.9, 0.5), 0.0, 0.06, STONE.darkened(0.4))  # an old fire's ash
		"carving_workshop":
			_posts(at, [0.15, w * 0.35, w * 0.65, w - 0.15], [d - 0.15])
			# half finished bowls and animals on the benches, shavings under them, blocks waiting by the wall
			for x: float in [3.4, 6.6]:
				_box(at, Rect2(x - 0.55, 2.2, 0.35, 0.35), 0.8, 0.93, PALE)
				_box(at, Rect2(x + 0.05, 2.35, 0.45, 0.18), 0.8, 1.0, PALE.darkened(0.2))
				_box(at, Rect2(x + 0.38, 2.35, 0.14, 0.18), 1.0, 1.12, PALE.darkened(0.2))
			for i in 26:
				var p := Vector2(2.2 + Exterior.pick(id, 40 + i, 60) * 0.1, 1.6 + Exterior.pick(id, 80 + i, 30) * 0.1)
				_box(at, Rect2(p, Vector2(0.14, 0.07)), 0.0, 0.03 + i * 0.001, DUST if i % 3 else PALE)
			_logs(at, Rect2(0.5, 5.2, 0.9, 2.2), false)
		"sawmill_shed":
			_posts(at, [0.15, w * 0.25, w * 0.5 - 1.5, w * 0.5 + 1.5, w * 0.75, w - 0.15], [d - 0.15])
			_posts(at, [w - 0.15], [0.15, d * 0.5])
			# the saw: a bed on the two work tables, the blade between them, the drive belt to an old engine
			_box(at, Rect2(5.6, 4.9, 3.0, 0.22), 0.8, 0.9, Color("#4a4f52"))
			for i in 5:
				var half: float = [0.12, 0.27, 0.33, 0.27, 0.12][i]
				_box(at, Rect2(7.1 - half, 4.97, half * 2.0, 0.06), 0.9 + i * 0.12, 1.02 + i * 0.12, Color("#b9bdbd"))
			_solid(at, Rect2(4.2, 4.6, 0.8, 0.8), 0.7, Color("#5b3b2a"))  # the engine
			_box(at, Rect2(4.4, 4.75, 0.3, 0.3), 0.7, 1.05, Color("#2e2c2b"))
			_box(at, Rect2(4.9, 5.0, 1.4, 0.07), 0.55, 0.6, Color("#1d1b1a"))
			_logs(at, Rect2(1.2, 6.9, 4.6, 1.8), true)
			_solid(at, Rect2(9.6, 7.4, 2.4, 1.2), 0.35, PALE.darkened(0.15))  # sawn boards, stacked to dry
			for i in 3:
				_box(at, Rect2(9.65, 7.45 + i * 0.4, 2.3, 0.3), 0.35, 0.45, PALE)
			for i in 40:
				var p := Vector2(4.5 + Exterior.pick(id, 140 + i, 60) * 0.1, 3.4 + Exterior.pick(id, 190 + i, 36) * 0.1)
				_box(at, Rect2(p, Vector2(0.22, 0.14)), 0.0, 0.025 + i * 0.0006, DUST if i % 4 else PALE)
	return out


## A rect on the south facing template, on the map.
static func _turned(at: Dictionary, r: Rect2) -> Rect2:
	var a := r.position
	var b := r.end
	var w: float = at["size"].x
	var d: float = at["size"].y
	for i in at["turns"]:
		a = Vector2(a.y, w - a.x)
		b = Vector2(b.y, w - b.x)
		var old_w := w
		w = d
		d = old_w
	return Rect2(at["full"].position + a, b - a).abs()


## Draws one box, if its middle belongs to this chunk; returns where it went, an empty rect if it did not.
static func _box(at: Dictionary, r: Rect2, y0: float, y1: float, color: Color) -> Rect2:
	var on_map := _turned(at, r)
	var full: Rect2 = at["full"]
	var mid := on_map.get_center().clamp(full.position + Vector2(0.1, 0.1), full.end - Vector2(0.1, 0.1))
	if not at["area"].has_point(mid):
		return Rect2()
	at["out"]["shape"].box(on_map, y0, y1, color)
	return on_map


## A box that stops people: drawn, with a body and its grid cells.
static func _solid(at: Dictionary, r: Rect2, high: float, color: Color, body: float = 0.0) -> void:
	var on_map := _box(at, r, 0.0, high, color)
	if not on_map.has_area():
		return
	at["out"]["boxes"].append(AABB(Vector3(on_map.position.x, 0.0, on_map.position.y),
		Vector3(on_map.size.x, maxf(high, body), on_map.size.y)))
	for x in range(floori(on_map.position.x + 0.2), ceili(on_map.end.x - 0.2)):
		for z in range(floori(on_map.position.y + 0.2), ceili(on_map.end.y - 0.2)):
			if at["area"].has_point(Vector2(x + 0.5, z + 0.5)):
				at["out"]["cells"].append(Vector2i(x, z))


## Posts that hold the roof of an open building up.
static func _posts(at: Dictionary, xs: Array, zs: Array) -> void:
	for x: float in xs:
		for z: float in zs:
			var on_map := _box(at, Rect2(x - 0.11, z - 0.11, 0.22, 0.22), 0.0, POST_H, TIMBER)
			if on_map.has_area():
				at["out"]["boxes"].append(AABB(Vector3(on_map.position.x, 0.0, on_map.position.y), Vector3(0.22, POST_H, 0.22)))
				# Its cell too: a path cut diagonally through a post leaves a walker pushing against its corner.
				var cell := Vector2i(on_map.get_center().floor())
				if at["area"].has_point(Vector2(cell) + Vector2(0.5, 0.5)):
					at["out"]["cells"].append(cell)


## A waist high wooden rail along an edge of the template, `a` the end with the smaller numbers.
static func _rail(at: Dictionary, a: Vector2, b: Vector2) -> void:
	var length := a.distance_to(b)
	var along := a.direction_to(b)
	var across := Vector2(along.y, along.x) * 0.05
	var n := ceili(length / 1.5)
	for i in n + 1:
		var p := a + along * (length * i / n)
		_box(at, Rect2(p - Vector2(0.07, 0.07), Vector2(0.14, 0.14)), 0.0, 1.05, TIMBER)
	for i in ceili(length):  # a meter at a time, so that each chunk draws its own part
		var part := minf(1.0, length - i)
		var r := Rect2(a + along * i - across, along * part + across * 2.0)
		_box(at, r, 0.92, 1.02, TIMBER.lightened(0.12))
		_box(at, r, 0.5, 0.58, TIMBER)
		var on_map := _turned(at, r)
		if at["area"].has_point(on_map.get_center()):
			at["out"]["boxes"].append(AABB(Vector3(on_map.position.x, 0.0, on_map.position.y),
				Vector3(on_map.size.x, 1.05, on_map.size.y)))
	# The grid: a wall on a line takes the cells after it, as the checker counts them.
	var line := _turned(at, Rect2(a, b - a))
	var flat := line.size.x > line.size.y
	var from := Vector2i(line.position.round())
	for i in roundi(maxf(line.size.x, line.size.y)):
		var cell := from + (Vector2i(i, 0) if flat else Vector2i(0, i))
		if at["area"].has_point(Vector2(cell) + Vector2(0.5, 0.5)):
			at["out"]["cells"].append(cell)


## Logs lying in `r`, along its longer side, with their pale cut ends; `high` stacks a second row.
static func _logs(at: Dictionary, r: Rect2, high: bool) -> void:
	var along_x := r.size.x >= r.size.y
	var wide := r.size.y if along_x else r.size.x
	var rows := [3, 2] if high else [2]
	_solid(at, r, 0.05, DUST.darkened(0.4), 0.8 if high else 0.45)
	for level in rows.size():
		var n: int = rows[level]
		for i in n:
			var off: float = (i + level * 0.5) * wide / rows[0]
			var piece := Rect2(r.position + (Vector2(0, off) if along_x else Vector2(off, 0)),
				Vector2(r.size.x, wide / rows[0] - 0.06) if along_x else Vector2(wide / rows[0] - 0.06, r.size.y))
			var y := 0.05 + level * 0.36
			_box(at, piece, y, y + 0.38, TIMBER.darkened(0.1 + 0.08 * (i % 2)))
			for end in [0.0, 1.0]:
				var cap := Rect2(piece.position, Vector2(0.06, piece.size.y) if along_x else Vector2(piece.size.x, 0.06))
				if end > 0.0:
					cap.position += Vector2(piece.size.x - 0.04, 0) if along_x else Vector2(0, piece.size.y - 0.04)
				else:
					cap.position -= Vector2(0.02, 0) if along_x else Vector2(0, 0.02)
				_box(at, cap, y + 0.06, y + 0.32, PALE)
