extends RefCounted
## What a save holds that no longer fits the map it is loaded on. Ids come from map positions (map_data.gd), so what
## did not move keeps its state; the rest is moved: the contents and hidden keys of removed furniture into a crate on
## the same spot, and anything now in a wall or on a floor that is gone to the nearest open cell. Static functions,
## each given the world. On an unchanged map nothing here moves anything.

const GEOM := preload("res://scripts/building_geometry.gd")
const VehicleDB := preload("res://scripts/vehicle_db.gd")

const ITEM_REACH := 12  # cells searched for an open one
const CAR_REACH := 16
const PLAYER_REACH := 4
const LIE := Vector3(0.1, 0.1, 0.1)  # a thing on the floor is in a wall only if its middle is


## The place a map container's, wreck's or cart's id stands for, null for any other id.
static func spot_of(cid: String) -> Variant:
	var p := cid.split("_")
	if p.size() == 4 and p[0] == "c":
		return Vector3(int(p[1]) * 0.1, int(p[3]) * GEOM.STOREY, int(p[2]) * 0.1)
	if p.size() == 3 and p[0] == "wreck":
		return Vector3(int(p[1]) * 0.1, 0.0, int(p[2]) * 0.1)
	if p.size() == 3 and p[0] == "cart":
		return Vector3(int(p[1]) + 0.5, 0.0, int(p[2]) + 0.5)
	return null


## Host: settles chunk `c`, whose bodies stand.
static func chunk(w: Node, c: Vector2i) -> void:
	_removed(w, c)
	_ground(w, c)
	_built(w, c)
	_corpses(w, c)
	_vehicles(w, c)


## Whether a box of `size` standing at `at` (its middle) is in something fixed. Doors do not count: one can be shut
## on a thing. `skip_built` leaves out what players built.
static func blocked(w: Node, at: Vector3, size: Vector3, yaw: float = 0.0, skip_built: bool = false) -> bool:
	var shape := BoxShape3D.new()
	shape.size = size
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	return w.get_world_3d().direct_space_state.intersect_shape(query, 16).any(func(h: Dictionary) -> bool:
		var col: Object = h["collider"]
		return col is StaticBody3D and not col.is_queued_for_deletion() and col.get_script() != w.DOOR_SCRIPT \
				and not (skip_built and col.get_script() == w.BUILT_SCRIPT))


## Whether there is a floor under `pos`: the ground, a flight, or the floor of a building upstairs.
static func has_floor(w: Node, pos: Vector3) -> bool:
	var f := GEOM.floor_of(pos.y)
	if f == 0 or not w.flight_at(pos).is_empty():
		return true
	var node: Node3D = w._chunks.get(w.MAP.chunk_of(pos))
	return node != null and node.get_meta("upper").get(f, {}).get("open", []).any(
			func(r): return Rect2(r).has_point(Vector2(pos.x, pos.z)))


## The middle of the open cell of floor `f` nearest to `from` with room for a box of `size`, INF if none within
## `reach` cells. `taken` holds ground already given away in this pass.
static func open_spot(w: Node, from: Vector3, f: int, size: Vector3, reach: int, yaw: float = 0.0,
		taken: Array = []) -> Vector3:
	var base := Vector2i(floori(from.x), floori(from.z))
	var at := Vector2(from.x, from.z)
	var cells: Array = []
	for x in range(-reach, reach + 1):
		for z in range(-reach, reach + 1):
			cells.append(base + Vector2i(x, z))
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return at.distance_squared_to(Vector2(a) + Vector2(0.5, 0.5)) < at.distance_squared_to(Vector2(b) + Vector2(0.5, 0.5)))
	for cell: Vector2i in cells:
		var mid := Vector2(cell) + Vector2(0.5, 0.5)
		var pos := Vector3(mid.x, f * GEOM.STOREY, mid.y)
		var node: Node3D = w._chunks.get(w.MAP.chunk_of(pos))
		if node == null:
			continue
		if f == 0:
			if node.get_meta("solid").has(cell):
				continue
		else:
			var up: Dictionary = node.get_meta("upper").get(f, {})
			if up.is_empty() or up["solid"].has(cell) or not up["open"].any(func(r): return Rect2(r).has_point(mid)):
				continue
		if taken.any(func(r: Rect2) -> bool: return r.has_point(mid)):
			continue
		if not blocked(w, pos + Vector3(0, 0.9, 0), size, yaw):
			return pos
	return Vector3.INF


## Where a thing lying at `pos` should lie: where it is, unless in a wall or over a floor that is gone.
static func _resting(w: Node, pos: Vector3, box: Vector3 = LIE, lift: float = 0.3) -> Vector3:
	if not w.flight_at(pos).is_empty():
		return pos
	var floored := has_floor(w, pos)
	if floored and not blocked(w, pos + Vector3(0, lift, 0), box, 0.0, true):
		return pos
	var f := GEOM.floor_of(pos.y)
	var to := Vector3.INF
	if floored:
		to = open_spot(w, pos, f, Vector3(0.6, 1.0, 0.6), ITEM_REACH)
	if to == Vector3.INF:
		to = open_spot(w, pos, 0, Vector3(0.6, 1.0, 0.6), ITEM_REACH)
	return pos if to == Vector3.INF else to


static func _here(w: Node, c: Vector2i, pos: Vector3) -> bool:
	return w.MAP.chunk_of(pos) == c


## Containers of this chunk that the map no longer has: what they held and the keys waiting in them go into a crate.
static func _removed(w: Node, c: Vector2i) -> void:
	var there := {}
	for ct in w.map.plan(c)["containers"]:
		there[ct["id"]] = true
	for cid in w._chunks[c].get_meta("container_ids", []):
		there[cid] = true
	for trunk in w.get_tree().get_nodes_in_group("wreck_trunks"):
		there[trunk.cid] = true
	var known: Dictionary = w.container_state.duplicate()
	known.merge(w.key_slots)
	var crates := {}  # spot -> stacks
	for cid: String in known:
		var spot: Variant = spot_of(cid)
		if spot == null or there.has(cid) or not _here(w, c, spot):
			continue
		var items: Array = w.container_state.get(cid, {}).get("items", []).duplicate()
		for kid in w.key_slots.get(cid, []):
			items.append(ItemDB.make_stack(str(kid), 1))
		w.container_state.erase(cid)
		w.key_slots.erase(cid)
		if not items.is_empty():
			if not crates.has(spot):
				crates[spot] = []
			crates[spot].append_array(items)
	for spot: Vector3 in crates:
		var bid: int = w._next_id
		w._next_id += 1
		w.container_state["s_%d" % bid] = {"items": crates[spot],
			"cap": maxf(ItemDB.STORAGE_CAP["crate"], ItemDB.stacks_weight(crates[spot]) * 2.0)}
		w._apply_built.rpc(bid, "crate", spot, 0.0, w.BARREL_HP, {})


static func _ground(w: Node, c: Vector2i) -> void:
	for gid in w.ground.keys():
		var g: Dictionary = w.ground[gid]
		if not _here(w, c, g["pos"]):
			continue
		var to := _resting(w, g["pos"])
		if to != g["pos"]:
			w._remove_ground.rpc(gid)
			w._apply_ground.rpc(gid, g["id"], g["count"], g["dur"], to, float(g.get("t", 0.0)))


static func _built(w: Node, c: Vector2i) -> void:
	for bid in w.built.keys():
		var b: Dictionary = w.built[bid]
		if not _here(w, c, b["pos"]):
			continue
		var box := LIE
		var lift := 0.3
		if b["type"] == "wall":  # long: any part of it in a new wall counts
			var area: Rect2 = w._place_area(b["type"], b["pos"], b["rot"]).grow(-0.35)
			box = Vector3(area.size.x, 1.2, area.size.y)
			lift = 0.9
		var to := _resting(w, b["pos"], box, lift)
		if to == b["pos"]:
			continue
		var owner: Variant = w.bag_owners.get(bid)
		w._remove_built.rpc(bid)
		w._apply_built.rpc(bid, b["type"], to, b["rot"], b["hp"], b["extra"])
		if owner != null:
			w.bag_owners[bid] = owner


static func _corpses(w: Node, c: Vector2i) -> void:
	for cid in w.corpses.keys():
		var body: Dictionary = w.corpses[cid]
		if not _here(w, c, body["pos"]):
			continue
		var to := _resting(w, body["pos"])
		if to == body["pos"]:
			continue
		var pockets := "body_%d" % cid
		var held: Variant = w.container_state.get(pockets)
		w._remove_corpse.rpc(cid)
		w._add_corpse.rpc(cid, body.merged({"pos": to}, true))
		if held != null:
			w.container_state[pockets] = held


## Vehicles somebody used, which stay where they were left: one now in a wall moves to room enough for it.
static func _vehicles(w: Node, c: Vector2i) -> void:
	var taken: Array = []
	for vid in w.vehicle_state:
		var st: Dictionary = w.vehicle_state[vid]
		var pos: Vector3 = w._vehicle_pos(vid)
		if not st.get("touched", false) or not _here(w, c, pos) or st["seats"].any(func(s): return int(s) != 0):
			continue
		var size: Vector3 = VehicleDB.stats(str(st["type"]))["size"]
		var box := Vector3(size.x - 0.4, 1.0, size.z - 0.4)
		var yaw := float(st["rot"])
		if not blocked(w, pos + Vector3(0, 0.9, 0), box, yaw, true):
			continue
		for turn: float in [yaw, yaw + PI * 0.5]:
			var to := open_spot(w, pos, 0, Vector3(size.x, 1.0, size.z), CAR_REACH, turn, taken)
			if to != Vector3.INF:
				w._apply_park.rpc(vid, to, turn, st["fuel"], st["hp"])
				var half := maxf(size.x, size.z) * 0.5
				taken.append(Rect2(to.x - half, to.z - half, half * 2.0, half * 2.0))
				break


## Where a survivor loaded or woken at `pos` should stand, on the peer that owns them: there, else the nearest open
## cell, else one of the ground floor, else `start`, else a spawn point.
static func footing(w: Node, pos: Vector3, start: Vector3) -> Vector3:
	if not w.flight_at(pos).is_empty():
		return pos
	var body := Vector3(0.3, 1.0, 0.3)
	var floored := has_floor(w, pos)
	if floored and not blocked(w, pos + Vector3(0, 0.9, 0), body):
		return pos
	var f := GEOM.floor_of(pos.y)
	var room := Vector3(0.6, 1.0, 0.6)
	var to := Vector3.INF
	if floored or f > 0:
		to = open_spot(w, pos, f, room, PLAYER_REACH)
	if to == Vector3.INF and f > 0:
		to = open_spot(w, pos, 0, room, PLAYER_REACH)
	if to != Vector3.INF:
		return to
	return start if start != Vector3.INF else w.map.random_spawn()
