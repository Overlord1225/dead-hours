"""Building templates for the suburb map: the City ones plus new ones, each able to face any street.
TEMPLATES, rotate() and hall() are what the converter uses. Run directly to write the showroom map
`build/showroom_suburb/` (every template in all four facings, and one hall), then check it:
  python tools/suburb_templates.py
  godot --headless --path . --script res://tools/check_map.gd -- showroom_suburb res://build
The template format is at the top of scripts/map_data.gd.

The engine's wall grid is one-sided: a wall on line L blocks the cells after it, not those before. Turning a
building therefore changes which side of a wall is lost, so a container here must not stand against any wall."""
import copy
import json
import math
import os

from city_templates import T as CITY, c, h, room, row, tpl, v

OUT = "build/showroom_suburb"
CHUNK = 32
PLOT = 80  # showroom spacing: the biggest building and the pumps in front of it fit

SIDES = ["s", "e", "n", "w"]  # each is one quarter turn on from the one before


# --- turning ----------------------------------------------------------------------------------
# One quarter turn takes the south wall to the east. A point (x, z) goes to (z, w - x), w being the old width.
# Containers turn too: "turn": 1 lays the long side of one along z instead of x.

def _flip(x, w):
    """A container's x seen from the other side of a w wide building. A point inside a cell is mirrored exactly; one
    on a grid line stands for the cell after it and stays on a line."""
    return round(w - x, 3) if x != math.floor(x) else w - 1 - x


def _cell_pos(p, w):
    """A container or pump. Its cell turns with the building (the cell, not the grid line), so it stays in a room."""
    x, z = p
    return [z, _flip(x, w)]


def _turn_container(ct, w):
    out = dict(ct, pos=_cell_pos(ct["pos"], w))
    if not out.pop("turn", 0):
        out["turn"] = 1
    return out


def _turn_part(part, w):
    """The keys the ground floor and an upper floor share."""
    out = dict(part)
    if "rooms" in part:
        out["rooms"] = [dict(r, rect=[r["rect"][1], w - r["rect"][0] - r["rect"][2], r["rect"][3], r["rect"][2]])
                        for r in part["rooms"]]
    if "walls" in part:
        out["walls"] = [[z0, w - x1, z1, w - x0] for x0, z0, x1, z1 in part["walls"]]  # min end first
    if "containers" in part:
        out["containers"] = [_turn_container(ct, w) for ct in part["containers"]]
    if "room_doors" in part:
        out["room_doors"] = [{"at": [rd["at"][1], w - rd["at"][0]], "axis": "v" if rd["axis"] == "h" else "h"}
                             for rd in part["room_doors"]]
    return out


def _turn(t):
    w, d = t["size"]
    out = _turn_part(t, w)
    out["size"] = [d, w]
    if t.get("partition"):  # a partition can only run along z, so it becomes two walls
        out["walls"] = _turn_part({"walls": t["walls"] + v(t["partition"]["x"], 0, d, [t["partition"]["gap_z"]])},
                                  w)["walls"]
        out["partition"] = None
    if "pumps" in t:
        out["pumps"] = [_cell_pos(p, w) for p in t["pumps"]]
    # All doors, the front one first: it keeps the building's door_id whichever wall it ends up in.
    doors = ([{"side": "s", "at": t["door_x"]}] if t["door_x"] >= 0 else []) + t.get("doors", [])
    doors = [{"side": SIDES[(SIDES.index(dr["side"]) + 1) % 4],
              "at": w - dr["at"] if dr["side"] in "ns" else dr["at"]} for dr in doors]
    out["door_x"] = doors.pop(0)["at"] if doors[0]["side"] == "s" else -1
    out.pop("doors", None)
    if doors:
        out["doors"] = doors
    if "floors" in t:
        out["floors"] = [_turn_part(f, w) for f in t["floors"]]
    if "stairs" in t:
        stairs = []
        for st in t["stairs"]:
            x, z = st["at"]
            across_x = 3 if st["dir"] in "ns" else 5
            stairs.append(dict(st, at=[z, w - x - across_x], dir=SIDES[(SIDES.index(st["dir"]) + 1) % 4]))
        out["stairs"] = stairs
    return out


def rotate(t, side):
    """A copy of `t` turned so that a +z front door ends up on `side` ("n", "s", "w" or "e"; "s" turns nothing)."""
    out = copy.deepcopy(t)
    for _ in range(SIDES.index(side)):
        out = _turn(out)
    return out


# --- mirroring --------------------------------------------------------------------------------

def _mirror_part(part, w):
    """The keys the ground floor and an upper floor share, west and east swapped."""
    out = dict(part)
    if "rooms" in part:
        out["rooms"] = [dict(r, rect=[w - r["rect"][0] - r["rect"][2]] + r["rect"][1:]) for r in part["rooms"]]
    if "walls" in part:
        out["walls"] = [[w - x1, z0, w - x0, z1] for x0, z0, x1, z1 in part["walls"]]
    if "containers" in part:
        out["containers"] = [dict(ct, pos=[_flip(ct["pos"][0], w), ct["pos"][1]]) for ct in part["containers"]]
    if "room_doors" in part:
        out["room_doors"] = [dict(rd, at=[w - rd["at"][0], rd["at"][1]]) for rd in part["room_doors"]]
    return out


def mirror(t):
    """A copy of `t` with west and east swapped. The front door stays on +z."""
    t = copy.deepcopy(t)
    w = t["size"][0]
    out = _mirror_part(t, w)
    if t["door_x"] >= 0:
        out["door_x"] = w - t["door_x"]
    if t.get("partition"):
        out["partition"] = dict(t["partition"], x=w - t["partition"]["x"])
    if "pumps" in t:
        out["pumps"] = [[_flip(x, w), z] for x, z in t["pumps"]]
    if "doors" in t:
        out["doors"] = [{"side": d["side"], "at": w - d["at"]} if d["side"] in "ns"
                        else {"side": "e" if d["side"] == "w" else "w", "at": d["at"]} for d in t["doors"]]
    if "floors" in t:
        out["floors"] = [_mirror_part(f, w) for f in t["floors"]]
    if "stairs" in t:
        out["stairs"] = [dict(s, at=[w - s["at"][0] - (3 if s["dir"] in "ns" else 5), s["at"][1]],
                              dir={"w": "e", "e": "w"}.get(s["dir"], s["dir"])) for s in t["stairs"]]
    return out


# --- furniture against the walls --------------------------------------------------------------
# A container stays in a cell that touches no wall (see above). Where the next cell has one, it is moved within its
# own cell towards it, so that no narrow strip is left behind it.

# The footprint (x, z) of each container kind: SIZES in scripts/container.gd.
SIZES = {"fridge": (0.9, 0.8), "cupboard": (1.0, 0.6), "wardrobe": (1.0, 0.7), "cabinet": (0.8, 0.5),
         "toolbox": (0.9, 0.5), "shelf": (1.2, 0.5), "bed": (2.0, 1.0), "stove": (0.9, 0.7), "sink": (0.9, 0.5),
         "pump": (0.7, 0.6), "table": (1.4, 0.8), "sofa": (1.8, 0.8), "chair": (0.5, 0.5), "toilet": (0.5, 0.7),
         "tv": (1.2, 0.4)}


def half_size(ct):
    """Half the footprint of container `ct` along x and z, as it stands."""
    x, z = SIZES[ct["kind"]]
    if ct.get("turn", 0):
        x, z = z, x
    return x / 2, z / 2


def snug(t):
    """A copy of `t` with the furniture that has a wall one cell away moved towards it. Between two walls the west or
    north one wins."""
    out = copy.deepcopy(t)
    w, d = out["size"]
    for n, floor in enumerate([out] + out.get("floors", [])):
        walls = floor.get("walls", []) + [[0, 0, w, 0], [0, d, w, d], [0, 0, 0, d], [w, 0, w, d]]
        if n == 0 and out.get("partition"):
            walls += v(out["partition"]["x"], 0, d, [out["partition"]["gap_z"]])
        for ct in floor.get("containers", []):
            cell = [math.floor(p) for p in ct["pos"]]
            half = half_size(ct)
            for axis in (0, 1):
                lines = [wl[axis] for wl in walls
                         if wl[axis] == wl[axis + 2] and wl[1 - axis] <= cell[1 - axis] < wl[3 - axis]]
                if cell[axis] - 1 in lines:
                    line = cell[axis] - 1
                    ct["pos"][axis] = round(max(line + 1.1, line + 0.2 + half[axis]), 3)
                elif cell[axis] + 2 in lines:
                    line = cell[axis] + 2
                    ct["pos"][axis] = round(min(line - 1.1, line - 0.2 - half[axis]), 3)
    return out


# --- the City templates -----------------------------------------------------------------------

def _off_walls(t):
    """A copy of a City template with the containers that stand against the far side of a wall moved 1 m off it."""
    t = copy.deepcopy(t)
    w, d = t["size"]
    walls = t["walls"] + [[0, d, w, d], [w, 0, w, d]]
    for ct in t["containers"]:
        x, z = (math.floor(p) for p in ct["pos"])
        if any(z0 == z1 == z + 1 and x0 <= x < x1 for x0, z0, x1, z1 in walls):
            ct["pos"][1] -= 1
        if any(x0 == x1 == x + 1 and z0 <= z < z1 for x0, z0, x1, z1 in walls):
            ct["pos"][0] -= 1
    return t


HOUSE_LIKE = ("house", "shack", "rowhouse", "apartment")
# The houses are this map's own; of the City only the other buildings are used.
TEMPLATES = {name: _off_walls(t) for name, t in CITY.items() if t["kind"] not in HOUSE_LIKE}
T = TEMPLATES


# --- placing furniture ------------------------------------------------------------------------
def storey(rooms, walls=(), containers=()):
    return {"rooms": rooms, "walls": [list(s) for s in walls], "containers": list(containers)}


SEARCHABLE = ("fridge", "cupboard", "wardrobe", "cabinet", "toolbox", "shelf")
MAX_SEARCHABLE = 6  # in a house, so that bigger houses do not mean much more loot
TABLES = {"fridge": "kitchen", "cupboard": "living", "wardrobe": "bedroom", "cabinet": "living", "bed": "bed"}


def _gaps(walls, along):
    """{(line, unit)} of every 2 m opening in the walls running along axis `along` (0: x, 1: z)."""
    lines = {}
    for wl in walls:
        if wl[1 - along] == wl[3 - along]:
            lines.setdefault(wl[1 - along], set()).update(range(wl[along], wl[along + 2]))

    def closed(line, point):
        """True if a wall running the other way reaches `line` at `point`, which ends an opening there."""
        return any(wl[along] == wl[along + 2] == point and wl[1 - along] <= line <= wl[3 - along] for wl in walls)

    out = set()
    for line, units in lines.items():
        for u in range(max(min(units) - 2, 0), max(units) + 2):
            before, after = u - 1 in units, u + 2 in units
            if u not in units and u + 1 not in units and (before or after) \
                    and (before or closed(line, u)) and (after or closed(line, u + 2)):
                out.update([(line, u), (line, u + 1)])
    return out


def _doorways(t, floor, ground):
    """The cells to keep clear: two on each side of every opening."""
    w, d = t["size"]
    out = set()
    for along in (0, 1):
        openings = _gaps(_lines(t, floor), along)
        if ground:
            doors = ([("s", t["door_x"])] if t["door_x"] >= 0 else []) + [(o["side"], o["at"]) for o in t.get("doors", [])]
            for side, at in doors:
                if (side in "ns") == (along == 0):
                    line = {"n": 0, "s": d, "w": 0, "e": w}[side]
                    openings |= {(line, at - 1), (line, at)}
        for line, u in openings:
            for across in range(line - 2, line + 2):
                out.add((u, across) if along == 0 else (across, u))
    return out


def _lines(t, floor):
    w, d = t["size"]
    return floor["walls"] + [[0, 0, w, 0], [0, d, w, d], [0, 0, 0, d], [w, 0, w, d]]


def _legal(walls, cell):
    """True if no wall touches the cell (see the top of this file)."""
    for axis in (0, 1):
        for wl in walls:
            if wl[axis] == wl[axis + 2] and wl[axis] in (cell[axis], cell[axis] + 1) \
                    and wl[1 - axis] <= cell[1 - axis] < wl[3 - axis]:
                return False
    return True


def _blocked(t, floor, n):
    """The cells nothing may stand on: doorways, and the flights with the ground before both ends."""
    out = _doorways(t, floor, n == 0)
    for st in t.get("stairs", []):
        if st["floor"] in (n, n - 1):
            x, z = st["at"]
            a, b = (3, 5) if st["dir"] in "ns" else (5, 3)
            ex, ez = (1, 2) if st["dir"] in "ns" else (2, 1)
            out.update((i, k) for i in range(x - ex, x + a + ex) for k in range(z - ez, z + b + ez))
    return out


def furnish(t, n, room_index, kinds):
    """Puts `kinds` into a room of floor n, against its walls (tables: in the middle where there is one), with a
    free cell between two pieces except in a bathroom. Searchable pieces beyond MAX_SEARCHABLE are left out."""
    floor = t if n == 0 else t["floors"][n - 1]
    rm = floor["rooms"][room_index]
    x0, z0, rw, rd = rm["rect"]
    walls, blocked = _lines(t, floor), _blocked(t, floor, n)
    cells = [(x, z) for x in range(x0, x0 + rw) for z in range(z0, z0 + rd)
             if _legal(walls, (x, z)) and (x, z) not in blocked]
    ring = [c_ for c_ in cells if c_[0] in (x0 + 1, x0 + rw - 2) or c_[1] in (z0 + 1, z0 + rd - 2)]
    ring.sort(key=lambda c_: (not (c_[0] in (x0 + 1, x0 + rw - 2) and c_[1] in (z0 + 1, z0 + rd - 2)), c_[1], c_[0]))
    middle = sorted((c_ for c_ in cells if c_ not in ring),
                    key=lambda c_: abs(c_[0] + 0.5 - x0 - rw / 2) + abs(c_[1] + 0.5 - z0 - rd / 2))
    apart = 1 if rm["type"] == "bathroom" else 2
    taken = [tuple(math.floor(v_) for v_ in ct["pos"]) for ct in floor["containers"]]
    loot = sum(ct["kind"] in SEARCHABLE for f in [t] + t.get("floors", []) for ct in f["containers"])
    placed = 0
    for kind in kinds:
        if kind in SEARCHABLE:
            if loot >= MAX_SEARCHABLE:
                continue
        for cell in (middle + ring if kind == "table" else ring):
            if all(max(abs(cell[0] - a), abs(cell[1] - b)) >= apart for a, b in taken):
                ct = c(kind, TABLES.get(kind, ""), cell[0] + 0.5, cell[1] + 0.5)
                if cell in ring and cell[1] not in (z0 + 1, z0 + rd - 2):
                    ct["turn"] = 1
                floor["containers"].append(ct)
                taken.append(cell)
                loot += kind in SEARCHABLE
                placed += 1
                break
    if placed < (2 if rm["type"] == "bathroom" else 3):
        raise ValueError("room %s of a %s: only %d pieces fit" % (rm["rect"], t["size"], placed))


LIVING = ["sofa", "tv", "table", "chair", "cupboard", "cabinet"]
OPEN = ["fridge", "stove", "sofa", "table", "tv", "sink"]  # a living room with the kitchen in it
KITCHEN = ["fridge", "stove", "sink", "table", "chair", "cupboard"]
BEDROOM = ["bed", "wardrobe", "chair", "table"]
BATH = ["toilet", "sink"]
LANDING = ["sofa", "chair", "tv"]  # no table: it would stand in the way past the flight


def house(name, w, d, door_x, rooms, walls, fill, kind="house", upper=None, stair=None, doors=None):
    t = tpl(kind, w, d, door_x, [room(*r) for r in rooms], walls)
    if doors:
        t["doors"] = [{"side": side, "at": at} for side, at in doors]
    if upper:
        t["floors"] = [storey([room(*r) for r in upper[0]], upper[1])]
        t["stairs"] = [{"at": stair, "dir": "n", "floor": 0}]
    for n, floor in enumerate(fill):
        for i, kinds in enumerate(floor):
            furnish(t, n, i, kinds)
    T[name] = t


house("shack_a", 7, 7, 3, [(0, 0, 7, 7, "living")], [], [[["cupboard", "bed", "chair", "table"]]], "shack")
house("shack_b", 8, 6, 4, [(0, 0, 8, 6, "kitchen")], [], [[["fridge", "stove", "chair", "table"]]], "shack")

# Small, one storey: living room with kitchen, bedroom, bathroom.
house("house_s1", 10, 11, 5, [(0, 5, 10, 6, "living"), (0, 0, 6, 5, "bedroom"), (6, 0, 4, 5, "bathroom")],
      h(5, 0, 10, [2, 7]) + v(6, 0, 5), [[OPEN, BEDROOM, BATH]])
house("house_s2", 11, 11, 3, [(0, 0, 6, 11, "living"), (6, 0, 5, 6, "bedroom"), (6, 6, 5, 5, "bathroom")],
      v(6, 0, 11, [2, 7]) + h(6, 6, 11), [[OPEN, BEDROOM, BATH]])
house("house_s3", 12, 12, 6, [(0, 6, 12, 6, "living"), (0, 0, 7, 6, "bedroom"), (7, 0, 5, 6, "bathroom")],
      h(6, 0, 12, [3, 8]) + v(7, 0, 6), [[OPEN, BEDROOM, BATH]])

# Typical, one storey.
house("house_t1", 13, 13, 4,
      [(0, 6, 8, 7, "living"), (8, 6, 5, 7, "kitchen"), (0, 0, 5, 6, "bedroom"), (5, 0, 3, 6, "bathroom"),
       (8, 0, 5, 6, "bedroom")],
      h(6, 0, 13, [2, 5, 10]) + v(5, 0, 6) + v(8, 0, 6) + v(8, 6, 13, [8]),
      [[LIVING, KITCHEN, BEDROOM, BATH, BEDROOM]])
house("house_t2", 14, 13, 5,
      [(0, 6, 9, 7, "living"), (9, 6, 5, 7, "kitchen"), (0, 0, 6, 6, "bedroom"), (6, 0, 3, 6, "bathroom"),
       (9, 0, 5, 6, "bedroom")],
      h(6, 0, 14, [2, 6, 10]) + v(6, 0, 6) + v(9, 0, 6) + v(9, 6, 13, [9]),
      [[LIVING, KITCHEN, BEDROOM, BATH, BEDROOM]])
house("house_t3", 15, 14, 4,
      [(0, 0, 8, 14, "living"), (8, 0, 7, 5, "kitchen"), (8, 5, 7, 5, "bedroom"), (8, 10, 7, 4, "bathroom")],
      v(8, 0, 14, [2, 6, 11]) + h(5, 8, 15) + h(10, 8, 15), [[LIVING, KITCHEN, BEDROOM, BATH]])
house("house_t4", 14, 14, 7,
      [(0, 7, 14, 7, "living"), (0, 0, 6, 7, "kitchen"), (6, 0, 3, 7, "bathroom"), (9, 0, 5, 7, "bedroom")],
      h(7, 0, 14, [2, 6, 11]) + v(6, 0, 7) + v(9, 0, 7), [[LIVING, KITCHEN, BATH, BEDROOM]])

# Two storeys, the flight against the west wall.
house("house2_a", 14, 14, 5, [(0, 0, 8, 14, "living"), (8, 0, 6, 7, "kitchen"), (8, 7, 6, 7, "bathroom")],
      v(8, 0, 14, [3, 9]) + h(7, 8, 14), [[LIVING, KITCHEN, BATH], [LANDING, BEDROOM, BATH, BEDROOM]],
      upper=([(0, 0, 8, 14, "hall"), (8, 0, 6, 5, "bedroom"), (8, 5, 6, 4, "bathroom"), (8, 9, 6, 5, "bedroom")],
             v(8, 0, 14, [2, 6, 11]) + h(5, 8, 14) + h(9, 8, 14)), stair=[0, 5])
house("house2_b", 15, 14, 6, [(0, 0, 9, 14, "living"), (9, 0, 6, 8, "kitchen"), (9, 8, 6, 6, "bathroom")],
      v(9, 0, 14, [3, 10]) + h(8, 9, 15), [[LIVING, KITCHEN, BATH], [LANDING, BEDROOM, BATH, BEDROOM]],
      upper=([(0, 0, 9, 14, "hall"), (9, 0, 6, 5, "bedroom"), (9, 5, 6, 4, "bathroom"), (9, 9, 6, 5, "bedroom")],
             v(9, 0, 14, [2, 6, 11]) + h(5, 9, 15) + h(9, 9, 15)), stair=[0, 3])
house("house2_c", 16, 15, 7, [(0, 0, 10, 15, "living"), (10, 0, 6, 8, "kitchen"), (10, 8, 6, 7, "bathroom")],
      v(10, 0, 15, [3, 10]) + h(8, 10, 16), [[LIVING, KITCHEN, BATH], [LANDING, BATH, BEDROOM, BEDROOM]],
      upper=([(0, 0, 10, 15, "hall"), (5, 9, 5, 6, "bathroom"), (10, 0, 6, 7, "bedroom"), (10, 7, 6, 8, "bedroom")],
             v(5, 9, 15, [11]) + h(9, 5, 10) + v(10, 0, 15, [3, 7]) + h(7, 10, 16)), stair=[0, 5])

house("rowhouse", 10, 14, 5, [(0, 8, 10, 6, "living"), (0, 0, 6, 8, "bedroom"), (6, 0, 4, 8, "bathroom")],
      h(8, 0, 10, [2, 7]) + v(6, 0, 8), [[OPEN, BEDROOM, BATH]], "rowhouse")


def _apartments():
    """Four homes on one floor, each with its own front door. One is drawn, the others are mirrored."""
    rooms = [(0, 0, 5, 8, "living"), (5, 0, 5, 5, "bedroom"), (5, 5, 5, 3, "bathroom")]
    walls = v(5, 0, 8, [1, 5]) + h(5, 5, 10)
    out_rooms, out_walls = [], v(10, 0, 16) + h(8, 0, 20)
    for east in (False, True):
        for south in (False, True):
            flip_x, flip_z = (lambda x: 20 - x) if east else (lambda x: x), (lambda z: z) if not south else (lambda z: 16 - z)
            # The north homes open to the north: their front is at z = 0.
            for x, z, w_, d_, kind in rooms:
                z2 = 8 - z - d_ if not south else 8 + z
                out_rooms.append((20 - x - w_ if east else x, z2, w_, d_, kind))
            for x0, z0, x1, z1 in walls:
                za, zb = sorted((8 - z0, 8 - z1) if not south else (8 + z0, 8 + z1))
                xa, xb = sorted((flip_x(x0), flip_x(x1)))
                out_walls.append([xa, za, xb, zb])
    return out_rooms, out_walls


_rooms, _walls = _apartments()
# Living rooms share the four pieces of loot between them: one each.
house("apartment_block", 20, 16, 2, _rooms, _walls,
      [[["fridge", "stove", "table", "chair"], ["bed", "chair", "table", "tv"], BATH] * 4], "apartment",
      doors=[("s", 18), ("n", 2), ("n", 18)])


# --- other buildings, larger ------------------------------------------------------------------
T["farmhouse"] = tpl(
    "farm", 12, 9, 6,
    [room(0, 0, 6, 4, "bedroom"), room(6, 0, 6, 4, "storage"), room(0, 4, 12, 5, "living")],
    h(4, 0, 12, [2, 8]) + v(6, 0, 4),
    [c("wardrobe", "bedroom", 1.5, 1.5), c("bed", "bed", 4.5, 1.5), c("shelf", "warehouse", 7.5, 1.5),
     c("toolbox", "garage", 10.5, 1.5), c("fridge", "kitchen", 1.5, 5.5), c("stove", "", 3.5, 5.5),
     c("cupboard", "living", 10.5, 5.5)], tags=["farm"])

T["shophouse"] = tpl("store", 8, 12, 4, [room(0, 0, 8, 12, "store")],
                     containers=[c("shelf", "store", x, z) for x, z in ((6.5, 1.5), (6.5, 3.5), (6.5, 5.5), (6.5, 8.5),
                                                                        (1.5, 8.5))] + [c("fridge", "store", 1.5, 10.5)],
                     tags=["food"])
T["shophouse"]["floors"] = [storey(
    [room(0, 0, 8, 9, "bedroom"), room(0, 9, 8, 3, "kitchen")], h(9, 0, 8, [3]),
    [c("wardrobe", "bedroom", 6.5, 1.5), c("bed", "bed", 6.5, 5.5), c("cupboard", "living", 1.5, 10.5),
     c("fridge", "kitchen", 6.5, 10.5)])]
T["shophouse"]["stairs"] = [{"at": [2, 2], "dir": "n", "floor": 0}]

T["clinic"] = tpl(
    "clinic", 14, 12, 4,
    [room(0, 0, 7, 12, "living"), room(7, 0, 7, 6, "ward"), room(7, 6, 7, 6, "storage")],
    v(7, 0, 12, [2, 8]) + h(6, 7, 14),
    [c("cabinet", "ward", 8.5, 1.5), c("cabinet", "pharmacy", 11.5, 1.5), c("bed", "bed", 11.5, 4.5),
     c("cabinet", "pharmacy", 11.5, 8.5), c("fridge", "pharmacy", 11.5, 10.5)], tags=["medical"])
T["clinic"]["floors"] = [storey(
    [room(0, 0, 14, 9, "ward"), room(0, 9, 14, 3, "storage")], h(9, 0, 14, [7]),
    [c("bed", "bed", 8.5, 1.5), c("cabinet", "ward", 11.5, 1.5), c("bed", "bed", 8.5, 5.5),
     c("cabinet", "ward", 11.5, 5.5), c("shelf", "pharmacy", 1.5, 10.5), c("shelf", "ward", 11.5, 10.5)])]
T["clinic"]["stairs"] = [{"at": [2, 2], "dir": "n", "floor": 0}]


def _classrooms(gaps):
    return ([room(0, 0, 12, 6, "classroom"), room(12, 0, 12, 6, "classroom"), room(0, 6, 24, 8, "hall")],
            h(6, 0, 24, gaps) + v(12, 0, 6),
            row("cupboard", "classroom", [1.5, 14.5], 1.5) + row("shelf", "classroom", [9.5, 21.5], 1.5) +
            [c("cabinet", "office", 21.5, 9.5)])


T["school2"] = tpl("school", 24, 14, 14, *_classrooms([4, 18]))
T["school2"]["floors"] = [storey(*_classrooms([4, 18]))]
T["school2"]["stairs"] = [{"at": [2, 9], "dir": "e", "floor": 0}]

# Without a room under 5 m, storerooms and bathrooms 3 m.
GROWN = ("sari_sari", "shop_generic", "grocery", "pharmacy", "hardware_store", "supermarket", "restaurant",
         "police_station", "barangay_hall", "church", "school", "school2", "hospital", "clinic", "farmhouse",
         "shophouse")
SCALE = 1.3


def _stretch(length, keep, scale):
    """New place of every whole meter 0..length: `scale` times as far, but the meters in `keep` stay 1 m."""
    out, at = [0], 0.0
    for u in range(length):
        at += 1.0 if u in keep else scale
        out.append(round(at))
    return out


def _nearest(cells, taken, want):
    free = [c_ for c_ in cells if c_ not in taken]
    return min(free, key=lambda c_: (abs(c_[0] + 0.5 - want[0]) + abs(c_[1] + 0.5 - want[1]), c_))


def grow(t):
    """A copy of `t` about SCALE times as large each way. Openings stay 2 m and flights stay as they are."""
    w, d = t["size"]
    floors = [t] + t.get("floors", [])
    doors = ([("s", t["door_x"])] if t["door_x"] >= 0 else []) + [(o["side"], o["at"]) for o in t.get("doors", [])]
    axes = []
    for along, length in ((0, w), (1, d)):
        keep = {u for f in floors for _, u in _gaps(_lines(t, f), along)}
        keep |= {u for side, at in doors if (side in "ns") == (along == 0) for u in (at - 1, at)}
        scale = SCALE
        while True:
            m = _stretch(length, keep, scale)
            if all(m[r["rect"][along] + r["rect"][along + 2]] - m[r["rect"][along]]
                   >= (3 if r["type"] in ("storage", "bathroom") else 5) for f in floors for r in f["rooms"]):
                break
            scale += 0.1
            if scale > 3:
                raise ValueError("cannot grow a %s: %d x %d" % (t["kind"], w, d))
        axes.append(m)
    mx, mz = axes
    out = copy.deepcopy(t)
    out["size"] = [mx[w], mz[d]]
    if out["door_x"] >= 0:
        out["door_x"] = mx[t["door_x"] - 1] + 1
    for o in out.get("doors", []):
        o["at"] = (mx if o["side"] in "ns" else mz)[o["at"] - 1] + 1
    for st in out.get("stairs", []):
        st["at"] = [mx[st["at"][0]], mz[st["at"][1]]]
    for n, floor in enumerate([out] + out.get("floors", [])):
        floor["rooms"] = [dict(r, rect=[mx[r["rect"][0]], mz[r["rect"][1]],
                                        mx[r["rect"][0] + r["rect"][2]] - mx[r["rect"][0]],
                                        mz[r["rect"][1] + r["rect"][3]] - mz[r["rect"][1]]]) for r in floor["rooms"]]
        floor["walls"] = [[mx[x0], mz[z0], mx[x1], mz[z1]] for x0, z0, x1, z1 in floor["walls"]]
        walls, blocked = _lines(out, floor), _blocked(out, floor, n)
        cells = [(x, z) for x in range(out["size"][0]) for z in range(out["size"][1])
                 if _legal(walls, (x, z)) and (x, z) not in blocked]
        taken = set()
        for ct in floor["containers"]:
            x, z = ct["pos"]
            cell = _nearest(cells, taken, (x * out["size"][0] / w, z * out["size"][1] / d))
            taken.add(cell)
            ct["pos"] = [cell[0] + 0.5, cell[1] + 0.5]
    return out


for name in GROWN:
    T[name] = grow(T[name])

T["waiting_shed"] = tpl("shed", 5, 3, 2, [room(0, 0, 5, 3, "hall")], containers=[c("shelf", "trunk", 3.5, 1.5)])


def _mall_floor():
    """Four shops along the back and an open hall of shelves."""
    rooms = [room(x, 0, 16, 12, "store") for x in (0, 16, 32, 48)] + [room(0, 12, 64, 36, "hall")]
    walls = h(12, 0, 64, [6, 22, 38, 54]) + v(16, 0, 12) + v(32, 0, 12) + v(48, 0, 12)
    shelves = row("shelf", "supermarket", [s + x for s in (0, 16, 32, 48) for x in (3.5, 6.5, 12.5)], 2.5)
    for z in (18.5, 36.5):
        shelves += row("shelf", "supermarket", [4.5 + 6 * i for i in range(10)], z)
    return rooms, walls, shelves


T["mall_hall"] = tpl("mall", 64, 48, 32, *_mall_floor(), tags=["food"])
T["mall_hall"]["doors"] = [{"side": "n", "at": 24}, {"side": "w", "at": 30}, {"side": "e", "at": 30}]
T["mall_hall"]["floors"] = [storey(*_mall_floor())]
T["mall_hall"]["stairs"] = [{"at": [10, 24], "dir": "n", "floor": 0}, {"at": [50, 24], "dir": "n", "floor": 0}]


# Furniture to the walls, then every house again with west and east swapped.
for name in list(T):
    T[name] = snug(T[name])
for name in [n for n in T if T[n]["kind"] in HOUSE_LIKE]:
    T[name + "_m"] = mirror(T[name])


def hall(w, d):
    """A w x d warehouse (at least 6 x 6): one room, a front door, shelves in rows."""
    if w < 6 or d < 6:
        raise ValueError("a hall is at least 6 x 6, not %d x %d" % (w, d))
    shelves = []
    for z in range(2, d - 3, 6):  # the rows stop short of the front door
        shelves += row("shelf", "warehouse", [x + 0.5 for x in range(2, w - 2, 3)], z + 0.5)
    return tpl("warehouse", w, d, w // 2, [room(0, 0, w, d, "storage")], containers=shelves)


# --- showroom ---------------------------------------------------------------------------------

def write_showroom():
    shown = {"%s_%s" % (name, side): rotate(t, side) for name, t in TEMPLATES.items() for side in SIDES}
    shown["hall_20x16"] = hall(20, 16)
    columns = math.ceil(math.sqrt(len(shown)))
    large = [{"template": name, "x": (i % columns) * PLOT + 16, "z": (i // columns) * PLOT + 16}
             for i, name in enumerate(sorted(shown))]
    chunks = columns * PLOT // CHUNK + 1
    os.makedirs(OUT, exist_ok=True)
    with open(OUT + "/map.json", "w") as f:
        json.dump({"name": "showroom_suburb", "format": 1, "chunk_min": [0, 0], "chunk_max": [chunks - 1, chunks - 1],
                   "spawn_points": [[2, 2]], "large": large}, f, indent=1)
    with open(OUT + "/buildings.json", "w") as f:
        json.dump(shown, f, indent=1)
    print("ok", len(shown), "buildings in", OUT)


if __name__ == "__main__":
    write_showroom()
