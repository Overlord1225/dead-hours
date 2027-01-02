"""The building types of the suburb map: floor plans as 1 m text grids, parsed into rooms, walls, doors, stairs and
furniture. TEMPLATES, rotate() and hall() are what the converter uses. Run directly to write the showroom map
`build/showroom_suburb/` (every template in all four facings, and one hall), then check it:
  python tools/suburb_templates.py
  godot --headless --path . --script res://tools/check_map.gd -- showroom_suburb res://build
The template format is at the top of scripts/map_data.gd.

A plan is a list of rows, north first; "xxxx*3" stands for three rows. One character is 1 m, each letter is one
rectangular room (its use and furniture: ROOMS), and "S" is a 3 x 5 flight of stairs climbing north inside the room
left of or right of it. Walls stand where the letters change. `links` names the pairs of rooms that get a 2 m opening,
in the middle of their shared wall, or at its west or north end ("LB<") or its east or south end ("LB>"). `doors` lists
the outer doors as side + letter, the front one (on the south) first.

Each room is furnished from its list in `rooms` ({letter: "tokens"}, `up_rooms` for the upper floor). A token is a
LEGEND symbol, "*8" after it for up to eight of them and "=" for rows standing free in the room. Where each goes is
decided by its kind (STYLE): beds and storage into corners, a kitchen in one run, a sofa mid-wall with the TV across
from it, chairs at the table or desk before them, counters by the way in. Nothing stands in front of a doorway, in the
swing of a door or across a path. A searchable piece that finds no place stops the build (loot must not change); any
other is left out. A home's table is a dining set where one fits.

A room can instead be drawn piece by piece, a list of P() and W(): each stands where drawn, or as near as it can
without cutting anything off (MOVED and DROPPED list those).

The engine's wall grid is one-sided, so a container's cell must not touch any wall. A piece against a wall keeps one
cell between and is only drawn and collides against the wall ("back", see scripts/container.gd)."""
import copy
import json
import math
import os

OUT = "build/showroom_suburb"
CHUNK = 32
PLOT = 96  # showroom spacing: the biggest building and the pumps in front of it fit

SIDES = ["s", "e", "n", "w"]  # each is one quarter turn on from the one before
STEP = {"n": (0, -1), "s": (0, 1), "w": (-1, 0), "e": (1, 0)}


def v(x, z0, z1, gaps=()):
    """Wall units along z at x with 2 m gaps, as segments."""
    return [[x, a, x, b] for a, b in _runs([z for z in range(z0, z1) if not any(g <= z < g + 2 for g in gaps)])]


def _runs(units):
    out = []
    for u in sorted(units):
        if out and out[-1][1] == u:
            out[-1][1] = u + 1
        else:
            out.append([u, u + 1])
    return out


def row(kind, table, xs, z):
    return [{"pos": [x, z], "kind": kind, "table": table} for x in xs]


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
    for key in ("back", "face"):  # the side a piece stands against or looks away from
        if key in out:
            out[key] = SIDES[(SIDES.index(out[key]) + 1) % 4]
    if "slide" in out and ct["back"] in "ns":  # +x becomes -z; +z becomes +x
        out["slide"] = -out["slide"]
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
        out["room_doors"] = [dict({"at": [rd["at"][1], w - rd["at"][0]], "axis": "v" if rd["axis"] == "h" else "h"},
                                  **{k: SIDES[(SIDES.index(rd[k]) + 1) % 4] for k in ("swing", "hinge") if k in rd})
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
        out["containers"] = [dict(ct, pos=[_flip(ct["pos"][0], w), ct["pos"][1]],
                                  **{k: {"e": "w", "w": "e"}.get(ct[k], ct[k]) for k in ("back", "face") if k in ct})
                             for ct in part["containers"]]
        for ct in out["containers"]:
            if "slide" in ct and ct["back"] in "ns":
                ct["slide"] = -ct["slide"]
    if "room_doors" in part:
        out["room_doors"] = [dict(rd, at=[w - rd["at"][0], rd["at"][1]],
                                  **{k: {"e": "w", "w": "e"}.get(rd[k], rd[k]) for k in ("swing", "hinge") if k in rd})
                             for rd in part["room_doors"]]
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


# --- furniture ---------------------------------------------------------------------------------

# The footprint (width, depth) of each kind, its back at -z: SIZES in scripts/container.gd.
SIZES = {"dining": (1.6, 1.4), "fridge": (0.9, 0.8), "cupboard": (1.0, 0.65), "wardrobe": (1.0, 0.7), "cabinet": (0.8, 0.5),
         "toolbox": (0.9, 0.5), "shelf": (1.2, 0.5), "bed": (1.2, 2.0), "stove": (0.9, 0.65), "sink": (0.9, 0.65),
         "pump": (0.7, 0.6), "table": (1.4, 0.8), "sofa": (1.8, 0.8), "chair": (0.5, 0.5), "toilet": (0.5, 0.7),
         "tv": (1.2, 0.4), "counter": (1.6, 0.6), "desk": (1.0, 0.6), "bench": (1.8, 0.5), "box": (0.8, 0.6),
         "board": (1.8, 0.12), "drum": (0.6, 0.6), "altar": (1.4, 0.6), "sack": (0.6, 0.45), "monobloc": (0.5, 0.5),
         "gondola": (2.4, 0.9), "counter_plain": (1.6, 0.6), "rack": (2.4, 1.0), "pallet": (1.1, 1.1), "retablo": (3.6, 0.5), "lectern": (0.6, 0.5),
         "locker": (0.9, 0.5), "armoury": (1.0, 0.55)}
SEARCHABLE = ("fridge", "cupboard", "wardrobe", "cabinet", "toolbox", "shelf", "gondola", "rack", "locker", "armoury")
MAX_SEARCHABLE = 6  # in a home, so that bigger houses do not mean much more loot

# letter: room type.
ROOMS = {}


def _rooms(letters, kind):
    for letter in letters:
        ROOMS[letter] = kind


for _letters_, _kind in (("LXEz y", "living"), ("K", "kitchen"), ("Bbdm", "bedroom"), ("Tt", "bathroom"),
                         ("HIDAQ", "hall"), ("GV", "garage"), ("FfP", "store"), ("M", "stall"), ("RrZ", "storage"),
                         ("Ooq", "office"), ("Cce", "classroom"), ("N", "nave"), ("Ww", "ward"), ("J", "cell")):
    _rooms(_letters_.replace(" ", ""), _kind)

# symbol: furniture kind. S, E and T are a sofa, a bed and a table with a rug.
LEGEND = {"f": "fridge", "v": "stove", "k": "sink", "u": "cupboard", "w": "wardrobe", "c": "cabinet", "x": "toolbox",
          "r": "shelf", "B": "bed", "E": "bed", "t": "table", "T": "table", "h": "chair", "l": "toilet", "s": "sofa",
          "S": "sofa", "V": "tv", "C": "counter", "d": "desk", "n": "bench", "o": "box", "b": "board", "q": "drum",
          "a": "altar", "D": "dining", "p": "sack", "m": "monobloc"}
RUGGED = "SET"
# Kinds that have their back to a wall, always. In a home beds and shelves do too: elsewhere they stand in rows.
WALL_KINDS = ("fridge", "cupboard", "wardrobe", "cabinet", "toolbox", "stove", "sink", "toilet", "tv", "sofa", "board",
              "altar")
HOME_WALL_KINDS = WALL_KINDS + ("bed", "shelf")
SLIDE = 0.51  # how far a piece marked in a corner moves towards it, off the middle of its cell
FLUSH = 0.17  # from a corner's wall line to the side of the piece drawn against it
BAD = []  # (plan, room, cell, kind, what is wrong)
DROPPED, MOVED = [], []  # drawn pieces left out or put a little aside, for whoever draws them
# what every such room needs: a piece that found no place must not be dropped in silence
ESSENTIAL = {"bathroom": ("toilet", "sink"), "kitchen": ("fridge",), "bedroom": ("bed",)}


def _table(kind, letter, stock):
    """The loot table of a searchable piece, by the room it stands in."""
    room = ROOMS[letter]
    if kind in ("fridge", "wardrobe", "toolbox"):
        return {"fridge": "kitchen", "wardrobe": "bedroom", "toolbox": "garage"}[kind]
    if kind not in SEARCHABLE:
        return "bed" if kind == "bed" else ""
    if letter == "Z":
        return "police"
    if letter in "Aa" or room == "nave":
        return "church"
    by_room = {"store": stock, "stall": stock, "kitchen": "kitchen", "classroom": "classroom", "office": "office",
               "storage": "warehouse", "garage": "garage", "ward": "pharmacy" if kind == "shelf" else "ward",
               "bathroom": "bathroom", "bedroom": "bedroom", "cell": "police"}
    return by_room.get(room, "living")


def _grid(rows):
    out = []
    for text in rows:
        text, _, times = text.partition("*")
        out += [text] * int(times or 1)
    if len({len(r) for r in out}) != 1:
        raise ValueError("uneven plan %s" % rows)
    return out


def _letters(grid):
    """{letter: [x, z, w, d]} of the rooms, "S" the flight. A flight belongs to the room beside it."""
    cells = {}
    for z, line in enumerate(grid):
        for x, ch in enumerate(line):
            cells.setdefault(ch, []).append((x, z))
    stair = cells.pop("S", None)
    owner = None
    if stair:
        x, z = stair[0]
        w = len(grid[0])
        owner = grid[z][x - 1] if x > 0 else grid[z][x + 3]
        if x + 3 < w and x > 0 and grid[z][x + 3] == owner:
            pass
        cells[owner] += stair
    rects = {}
    for ch, spots in cells.items():
        xs, zs = [p[0] for p in spots], [p[1] for p in spots]
        rect = [min(xs), min(zs), max(xs) - min(xs) + 1, max(zs) - min(zs) + 1]
        if rect[2] * rect[3] != len(spots) or min(rect[2:]) < 3:
            raise ValueError("room %s is not a rectangle of at least 3 x 3 in %s" % (ch, grid))
        rects[ch] = rect
    return rects, (list(stair[0]) if stair else None), owner


def _walls(grid, links, owner, flight):
    """(wall segments, [(axis, line, at)] of the openings; axis 0 runs along x)."""
    d, w = len(grid), len(grid[0])
    room = lambda x, z: owner if grid[z][x] == "S" else grid[z][x]
    edges = {}  # (a, b) -> [(axis, line, unit)]
    for z in range(d):
        for x in range(w):
            if x and room(x - 1, z) != room(x, z):
                edges.setdefault(frozenset((room(x - 1, z), room(x, z))), []).append((1, x, z))
            if z and room(x, z - 1) != room(x, z):
                edges.setdefault(frozenset((room(x, z - 1), room(x, z))), []).append((0, z, x))
    openings = []
    for link in links.split():
        pair, end = link[:2], link[2:]
        units = edges.get(frozenset(pair))
        if not units:
            raise ValueError("rooms %s do not touch in %s" % (pair, grid))
        for fx, fz in flight:  # not where the side of a flight stands
            units = [e for e in units if not (e[0] == 1 and e[1] in (fx, fx + 3) and fz <= e[2] < fz + 5)]
        lines = {}
        for axis, line, u in units:
            lines.setdefault((axis, line), []).append(u)
        axis, line, a, b = max(((axis, line, a, b) for (axis, line), us in lines.items() for a, b in _runs(us)),
                               key=lambda r: r[3] - r[2])
        if end == "=":  # an open arch: only a metre of wall is left at each end
            openings += [(axis, line, u) for u in range(a + 1 + (b - a) % 2, b - 2, 2)]
            continue
        openings.append((axis, line, {"<": a, ">": b - 2}.get(end, (a + b) // 2 - 1)))
    gone = {(axis, line, at + i) for axis, line, at in openings for i in (0, 1)}
    lines = {}
    for units in edges.values():
        for axis, line, u in units:
            if (axis, line, u) not in gone:
                lines.setdefault((axis, line), []).append(u)
    out = []
    for (axis, line), units in sorted(lines.items()):
        out += [[a, line, b, line] if axis == 0 else [line, a, line, b] for a, b in _runs(units)]
    return out, openings


def _legal(walls, cell):
    """True if no wall touches the cell."""
    for axis in (0, 1):
        for wl in walls:
            if wl[axis] == wl[axis + 2] and wl[axis] in (cell[axis], cell[axis] + 1) \
                    and wl[1 - axis] <= cell[1 - axis] < wl[3 - axis]:
                return False
    return True


def _wall_at(walls, cell, side):
    """True if a wall runs along the `side` edge of `cell`."""
    axis = 0 if side in "we" else 1
    line = cell[axis] + (side in "es")
    return any(wl[axis] == wl[axis + 2] == line and wl[1 - axis] <= cell[1 - axis] < wl[3 - axis] for wl in walls)


def _box(kind, pos, back=None, face=None, slide=0.0):
    """The ground rect a piece at `pos` really covers, as scripts/container.gd places it."""
    w, d = SIZES[kind]
    side = back or face
    if side is None and kind == "bed":
        w, d = d, w
    if side in ("e", "w"):
        w, d = d, w
    x, z = pos
    if back:
        push = 1.3 - SIZES[kind][1] / 2
        x, z = x + STEP[back][0] * push, z + STEP[back][1] * push
        x, z = (x + slide, z) if back in "ns" else (x, z + slide)
    return (x - w / 2, z - d / 2, x + w / 2, z + d / 2)


class _Room:
    """Furnishes one room of one floor."""

    def __init__(self, rect, walls, blocked, out, entries, flights):
        self.rect, self.walls, self.blocked, self.out = rect, walls, blocked, out
        self.keepout = []  # where the door leaves swing
        self.veto = lambda out, doors=True: False  # True if the pieces on this floor cut something off, in the whole building
        self.entries, self.flights = entries, flights
        x0, z0, w, d = rect
        self.cells = [(x, z) for x in range(x0, x0 + w) for z in range(z0, z0 + d)
                      if _legal(walls, (x, z)) and (x, z) not in blocked]
        self.taken = []  # boxes
        self.used = set()  # cells
        self.stored = []  # the cells of the pieces one can search
        self.used_cells = set()  # the cell of every piece
        self.steps = []  # the cells beside the openings, on this side
        x0, z0, w, d = rect
        for axis, line, at in entries:
            for u in (at, at + 1):
                for across in (line - 1, line):
                    c_ = (u, across) if axis == 0 else (across, u)
                    if x0 <= c_[0] < x0 + w and z0 <= c_[1] < z0 + d and not _wall_at(walls, c_, "w") \
                            and not _wall_at(walls, c_, "n"):
                        self.steps.append(c_)
        self._walk_grid(entries, flights)
        if not self.steps:  # one reaches this room by its flight alone
            self.steps = [c_ for x, z in flights for c_ in ((x + 1, z - 1), (x + 1, z + 5))]

    def _walk_grid(self, entries, flights):
        """Points 0.25 m apart that a body fits on, and where one comes in: the walk test of scripts/map_checker.gd."""
        x0, z0, w, d = self.rect
        self.floor = {(i, k) for i in range(2, w * 4 - 1) for k in range(2, d * 4 - 1)}
        for x, z in flights:
            self.floor -= self._points((x, z, x + 3, z + 5), 0.3)
        ways = [(at + 1, line + off) if axis == 0 else (line + off, at + 1) for axis, line, at in entries
                for off in (-0.5, 0.5)]
        for x, z in flights:
            ways += [(x + 1.5, z - 0.5), (x + 1.5, z + 5.5)]
        self.ways = [p_ for p_ in ((round((x - x0) * 4), round((z - z0) * 4)) for x, z in ways) if p_ in self.floor]

    def _points(self, box, near):
        x0, z0 = self.rect[:2]
        return {(i, k) for i in range(math.ceil((box[0] - near - x0) * 4), math.floor((box[2] + near - x0) * 4) + 1)
                for k in range(math.ceil((box[1] - near - z0) * 4), math.floor((box[3] + near - z0) * 4) + 1)}

    def walkable(self, box, cell, searchable):
        """True if, with this piece too, most of the room can still be walked and everything searched can be reached."""
        free = self.floor - self._points(box, 0.34)
        for b in self.taken:
            free -= self._points(b, 0.34)
        if any(p_ not in free for p_ in self.ways):
            return False
        seen = set(self.ways[:1])
        todo = list(seen)
        while todo:
            i, k = todo.pop()
            for p_ in ((i + 1, k), (i - 1, k), (i, k + 1), (i, k - 1)):
                if p_ in free and p_ not in seen:
                    seen.add(p_)
                    todo.append(p_)
        if len(seen) < 0.7 * len(free) or any(p_ not in seen for p_ in self.ways) or not self._cells_ok(cell, searchable):
            return False
        x0, z0 = self.rect[:2]
        return all(any((i / 4 + x0 - a - 0.5) ** 2 + (k / 4 + z0 - b - 0.5) ** 2 <= 2.6 for i, k in seen)
                   for a, b in self.stored + ([cell] if searchable else []))

    def _cells_ok(self, cell, searchable):
        """The same on the 1 m grid of the map checker, where a wall takes the whole cell after it."""
        x0, z0, w, d = self.rect
        open_ = {(x, z) for x in range(x0, x0 + w) for z in range(z0, z0 + d)
                 if not _wall_at(self.walls, (x, z), "w") and not _wall_at(self.walls, (x, z), "n")}
        open_ -= self.used_cells | {cell}
        if any(c_ not in open_ for c_ in self.steps):
            return False
        seen = set(self.steps[:1])
        todo = list(seen)
        while todo:
            x, z = todo.pop()
            for c_ in ((x + 1, z), (x - 1, z), (x, z + 1), (x, z - 1)):
                if c_ in open_ and c_ not in seen:
                    seen.add(c_)
                    todo.append(c_)
        return len(seen) >= 0.8 * len(open_) and all(c_ in seen for c_ in self.steps) and all(
            any((a + i, b + k) in seen for i, k in STEP.values())
            for a, b in self.stored + ([cell] if searchable else []))

    def free(self, box, cells, gap=0.1):
        return not any(c_ in self.used or c_ in self.blocked for c_ in cells) and \
            not any(box[0] < b[2] + gap and b[0] < box[2] + gap and box[1] < b[3] + gap and b[1] < box[3] + gap
                    for b in self.taken)

    def add(self, kind, table, pos, back=None, face=None, gap_cell=None, slide=0.0):
        cell = (math.floor(pos[0]), math.floor(pos[1]))
        ct = {"pos": [round(pos[0], 3), round(pos[1], 3)], "kind": kind, "table": table}
        if back:
            ct["back"] = back
        if face:
            ct["face"] = face
        if slide:
            ct["slide"] = round(slide, 3)
        self.out.append(ct)
        self.taken.append(_box(kind, pos, back, face, slide))
        self.used.add(cell)
        self.used_cells.add(cell)
        if kind in SEARCHABLE:
            self.stored.append(cell)
        if gap_cell:
            self.used.add(gap_cell)

    def inside(self, box):
        x0, z0, w, d = self.rect
        return box[0] >= x0 + 0.15 and box[1] >= z0 + 0.15 and box[2] <= x0 + w and box[3] <= z0 + d

    def _slide(self, kind, spot, side, marks):
        """Of the piece marked on `spot`: how far along the `side` wall its cell moves, towards the corner its run ends
        in, and how much further it is drawn so that the run is flush with that corner."""
        axis = 0 if side in "ns" else 1
        for end, sign in zip(("we" if axis == 0 else "ns"), (1, -1)):
            at = spot
            while True:
                if _wall_at(self.walls, at, end):
                    far = SIZES[kind][0] / 2 - 0.3 if at == spot else 0.0  # a wide piece has to stay off the side wall
                    half = SIZES[kind if at == spot else marks[at]][0] / 2  # of the piece in the corner
                    moved = max(SLIDE, round(half - 0.3 + 0.005, 3))
                    return sign * max(SLIDE, round(far + 0.005, 3)), sign * (FLUSH + half - 0.5 - moved)
                at = (at[0] - sign * (axis == 0), at[1] - sign * (axis == 1))
                if at not in marks or not _wall_at(self.walls, at, side):
                    break
        return 0.0, 0.0

    def place(self, kind, table, spot, wall_kinds, face=None, marks={}):
        """A piece on the cell its symbol marks, against the wall there if any. Returns (its entry, "") or
        (None, why it cannot stand there)."""
        sides = [s_ for s_ in "nswe" if _wall_at(self.walls, spot, s_)]
        if not sides and kind in wall_kinds:
            return None, "no wall beside it"
        # In a corner, the wall that a run of pieces lies along comes first.
        along = lambda s_: any((spot[0] + i, spot[1] + k) in marks
                               for i, k in ((1, 0), (-1, 0)) if s_ in "ns") or any(
            (spot[0] + i, spot[1] + k) in marks for i, k in ((0, 1), (0, -1)) if s_ in "we")
        why = ""
        for side in sorted(sides, key=lambda s_: not along(s_)) or [None]:
            pos = [spot[0] + 0.5, spot[1] + 0.5]
            slid, flush, at = 0.0, 0.0, None
            if side:
                slid, flush = self._slide(kind, spot, side, marks)
                axis = 0 if side in "ns" else 1
                pos = [pos[0] - STEP[side][0], pos[1] - STEP[side][1]]
                pos[axis] += slid
                at = spot
            cell = (math.floor(pos[0]), math.floor(pos[1]))
            box = _box(kind, pos, back=side, face=None if side else face, slide=flush)
            if flush and not (self.inside(box) and self.free(box, [], 0.0) and self.walkable(box, cell, kind in SEARCHABLE)):
                flush = 0.0  # two runs meet in this corner: this piece stays a step out
                box = _box(kind, pos, back=side)
            cells = [cell]
            if at:
                cells.append(at)
                if slid:
                    cells.append((at[0] + (side in "ns") * (1 if slid > 0 else -1),
                                  at[1] + (side in "we") * (1 if slid > 0 else -1)))
            if cell not in self.cells:
                why = "its cell touches a wall, an opening or the stairs"
            elif not self.inside(box):
                why = "it does not fit inside the room"
            elif any(c_ in self.blocked for c_ in cells):
                why = "it stands in front of an opening or beside the stairs"
            elif any(_overlap((box[0] - 0.05, box[1] - 0.05, box[2] + 0.05, box[3] + 0.05), leaf) for leaf in self.keepout):
                why = "a door swings there"
            elif not self.free(box, cells[:2], 0.0):
                why = "another piece is there"
            elif not self.walkable(box, cell, kind in SEARCHABLE):
                why = "it blocks a path or cannot be reached"
            else:
                was = set(self.used), set(self.used_cells), len(self.stored)
                self.add(kind, table, pos, back=side, face=None if side else face, gap_cell=at, slide=flush)
                if not self.veto(self.out):
                    return self.out[-1], ""
                self.used, self.used_cells = was[0], was[1]
                del self.stored[was[2]:]
                self.out.pop()
                self.taken.pop()
                why = "it cuts off part of the building"
        return None, why


# How each kind picks its place (see _spots). Kinds with one group stand together.
STYLE = {"bed": "corner", "wardrobe": "corner", "cabinet": "run", "fridge": "run", "cupboard": "run", "stove": "run",
         "sink": "run", "toolbox": "corner", "shelf": "spread", "toilet": "corner", "drum": "corner", "box": "corner",
         "sofa": "middle", "tv": "across", "table": "centre", "chair": "seat", "counter": "door", "desk": "spread",
         "bench": "spread", "board": "north", "altar": "north", "dining": "centre", "sack": "run",
         "monobloc": "seat"}
# The walls a second and third furniture arrangement try first; empty for the first arrangement.
PREFER = []
GROUP = {"sack": "kitchen", "fridge": "kitchen", "cupboard": "kitchen", "stove": "kitchen", "sink": "kitchen", "cabinet": "sleep",
         "bed": "sleep", "wardrobe": "sleep"}


def _spots(room, style, anchor, placed):
    """The cells to try for a piece, the best first. `anchor` is what it goes with, `placed` the cells taken so far."""
    x0, z0, w, d = room.rect
    cells = [(x, z) for z in range(z0, z0 + d) for x in range(x0, x0 + w)]
    sides = {c: [s_ for s_ in "nswe" if _wall_at(room.walls, c, s_)] for c in cells}
    walled = [c for c in cells if sides[c]]
    middle = (x0 + (w - 1) / 2, z0 + (d - 1) / 2)
    off = lambda c, p: abs(c[0] - p[0]) + abs(c[1] - p[1])
    corner = lambda c: any(a in sides[c] for a in "ns") and any(a in sides[c] for a in "we")
    if PREFER and style in ("corner", "middle", "spread", "run", "across"):
        rank = lambda c: min(PREFER.index(a) for a in sides[c])
        if style == "middle":
            return sorted(walled, key=lambda c: (corner(c), rank(c), off(c, middle), c[1], c[0]))
        if style == "run" and anchor:
            return sorted(walled, key=lambda c: (off(c, anchor), rank(c), not corner(c)))
        if style == "across" and anchor:
            return sorted(walled, key=lambda c: (off(c, (2 * middle[0] - anchor[0], 2 * middle[1] - anchor[1])), rank(c)))
        return sorted(walled, key=lambda c: (not corner(c), rank(c), c[1], c[0]))
    if style == "rows":  # every other row, with a way between the columns
        inner = [c for c in cells if (c[0] - x0) % 2 == 1 and (c[1] - z0) % 2 == 1 and not sides[c]]
        return sorted(inner, key=lambda c: (c[1], c[0]))
    if style == "seat":
        if anchor is None:
            return []
        return sorted((c for c in cells if 0.4 <= off(c, anchor) <= 2.6),
                      key=lambda c: (round(off(c, anchor)), -c[1], abs(c[0] - anchor[0])))
    if style == "centre":
        return sorted(cells, key=lambda c: (bool(sides[c]), off(c, middle), c[1], c[0]))
    if style == "middle":
        return sorted(walled, key=lambda c: (corner(c), off(c, middle), c[1], c[0]))
    if style == "across":
        at = (2 * middle[0] - anchor[0], 2 * middle[1] - anchor[1]) if anchor else middle
        return sorted(walled, key=lambda c: (off(c, at), c[1], c[0]))
    if style == "door":
        ways = [(at + 1, line) if axis == 0 else (line, at + 1) for axis, line, at in room.entries] or [middle]
        return sorted(cells, key=lambda c: (min(off(c, p) for p in ways), bool(sides[c]), c[1], c[0]))
    if style == "north":
        return sorted((c for c in walled if "n" in sides[c]), key=lambda c: abs(c[0] - middle[0]))
    if style == "run" and anchor:
        return sorted(walled, key=lambda c: (off(c, anchor), not corner(c), c[1], c[0]))
    if style == "spread" and placed:
        return sorted(walled, key=lambda c: (-min(off(c, p) for p in placed), not corner(c), c[1], c[0]))
    return sorted(walled, key=lambda c: (not corner(c), c[1], c[0]))


def P(kind, x, z, face=None, **more):
    """A piece drawn at (x, z), looking away from side `face`."""
    return dict(more, kind=kind, at=(x, z), face=face)


def W(kind, side, along, cell=None, **more):
    """A piece with its back against the `side` wall of its room, `along` it. `cell`: where its cell is, along too."""
    return dict(more, kind=kind, back=side, along=along, cell=cell)


CLEAR = 0.8  # m kept free on both sides of an opening


def _off_line(q):
    """A position on a grid line does not turn cleanly: a hair past it does."""
    return round(q + 0.05, 3) if abs(q - round(q)) < 0.001 else round(q, 3)


def _try(room, p):
    """(why it cannot stand there, cell, pos, back, face, slide)."""
    x0, z0, w, d = room.rect
    kind, back, face = p["kind"], p.get("back"), p.get("face")
    slide = 0.0
    if back:
        lo, hi = (x0, x0 + w) if back in "ns" else (z0, z0 + d)
        want = p["along"]
        along = p["cell"] or _off_line(min(max(want, lo + 1.1), hi - 1.1))
        slide = round(want - along, 3)
        depth = {"n": z0 + 1.5, "s": z0 + d - 1.5, "w": x0 + 1.5, "e": x0 + w - 1.5}[back]
        pos = [along, depth] if back in "ns" else [depth, along]
    else:
        pos = [_off_line(q) for q in p["at"]]
    cell = (math.floor(pos[0]), math.floor(pos[1]))
    box = _box(kind, pos, back, face, slide)
    why = ""
    if not (box[0] >= x0 + 0.15 and box[1] >= z0 + 0.15 and box[2] <= x0 + w - 0.15 and box[3] <= z0 + d - 0.15):
        why = "it does not fit inside the room"
    elif not _legal(room.walls, cell):
        why = "its cell touches a wall"
    elif cell in room.used_cells:
        why = "another piece has its cell"
    elif any(_overlap(box, b) for b in room.taken):
        why = "another piece is there"
    elif any(_overlap(box, b) for b in room.keepout):
        why = "a door swings there"
    for axis, line, at in room.entries:
        way = (at, line - CLEAR, at + 2, line + CLEAR) if axis == 0 else (line - CLEAR, at, line + CLEAR, at + 2)
        if _overlap(box, way):
            why = why or "it stands in a doorway"
    if any(_overlap(box, (x, z - 1, x + 3, z + 6)) for x, z in room.flights):
        why = why or "it stands on or before the stairs"
    return why, cell, pos, back, face, slide


# how far a drawn piece may give way, nearest first
NUDGES = sorted(((i / 4, k / 4) for i in range(-8, 9) for k in range(-8, 9)), key=lambda o: (o[0] ** 2 + o[1] ** 2, o))


def _places(room, p):
    """Where to try a drawn piece: as drawn, then a little aside, then, if it has its back to a wall, anywhere along
    the walls (its own wall first)."""
    if not p.get("back"):
        for dx, dz in NUDGES:
            yield dict(p, at=(p["at"][0] + dx, p["at"][1] + dz))
        return
    for dx, dz in NUDGES:
        if not dz:
            yield dict(p, along=p["along"] + dx)
    x0, z0, w, d = room.rect
    for side in [p["back"]] + [s for s in "nswe" if s != p["back"]]:
        lo, hi = (x0, x0 + w) if side in "ns" else (z0, z0 + d)
        for i in range(4 * (hi - lo) + 1):
            yield dict(p, back=side, along=lo + i / 4, cell=None)


def _draw(room, pieces, letter, stock, left, name):
    """Stands every drawn piece where it is drawn, or as near as it can without cutting anything off in any facing.
    A searchable piece, a toilet, a sink or a bed that finds no place stops the build; anything else is left out."""
    for p in pieces:
        kind = p["kind"]
        first = ""
        for q in _places(room, p):
            why, cell, pos, back, face, slide = _try(room, q)
            if not why:
                was = set(room.used_cells), set(room.used), len(room.stored)
                room.add(kind, p.get("table", _table(kind, letter, stock)), pos, back, face, slide=slide)
                if not room.veto(room.out, doors=False):
                    break
                why = "it cuts off part of the building"
                room.used_cells, room.used = was[0], was[1]
                del room.stored[was[2]:]
                room.out.pop()
                room.taken.pop()
            first = first or why
        else:
            note = (name, letter, "%s at %s" % (kind, p.get("at") or p["along"]), first)
            if kind in SEARCHABLE + ("toilet", "sink", "bed"):
                BAD.append(note[:2] + (room.rect[:2],) + note[2:])
            else:
                DROPPED.append(note)
            continue
        if first:
            MOVED.append((name, letter, kind, p.get("at") or p["along"], room.out[-1]["pos"], first))
        if kind in SEARCHABLE:
            left[0] -= 1
            if left[0] < 0:
                BAD.append((name, letter, room.rect[:2], kind, "more searchable pieces than the building may have"))
        if p.get("rug"):
            room.out[-1]["rug"] = 1


def _furnish(room, wants, letter, stock, home, left, name):
    if not isinstance(wants, str):  # drawn piece by piece
        return _draw(room, wants, letter, stock, left, name)
    x0, z0 = room.rect[:2]
    placed, groups, seats, sofa = [], {}, [], None
    walls = HOME_WALL_KINDS if home else WALL_KINDS
    for token in wants.split():
        symbol, _, count = token.partition("*")
        rows = symbol.endswith("=")
        symbol = symbol.rstrip("=")
        kind = LEGEND[symbol]
        for _ in range(int(count or 1)):
            required = kind in SEARCHABLE
            if required and left[0] <= 0:
                if home:
                    BAD.append((name, letter, (x0, z0), kind, "more searchable pieces than the home may have"))
                    continue
                kind, required = "box", False
            style = "rows" if rows else STYLE[kind]
            seat = seats[0] if kind in ("chair", "monobloc") and seats else None
            anchor = seat if kind in ("chair", "monobloc") else sofa if kind == "tv" else groups.get(GROUP.get(kind))
            made = None
            tried = _spots(room, style, anchor, placed)
            if required and style in ("rows", "door", "north"):
                tried += _spots(room, "spread", None, placed)
            for spot in tried:
                face = None
                if seat:  # its back away from the table
                    i, k = spot[0] - seat[0], spot[1] - seat[1]
                    face = ("e" if i > 0 else "w") if abs(i) > abs(k) else ("s" if k > 0 else "n")
                flat = kind in WALL_KINDS or (kind in walls + ("bed",) and not rows)
                if kind == "table" and home:
                    made = room.place("dining", "", spot, walls if flat else (), face)[0]
                if made is None:
                    made = room.place(kind, _table(kind, letter, stock), spot, walls if flat else (), face)[0]
                if made is not None:
                    break
            if made is None:
                if required:
                    BAD.append((name, letter, (x0, z0), kind, "no place for it in the room"))
                break
            if symbol in RUGGED:
                made["rug"] = 1
            if kind in SEARCHABLE:
                left[0] -= 1
            placed.append(spot)
            if kind in GROUP:
                groups[GROUP[kind]] = spot
            if kind in ("table", "desk"):
                at = tuple(math.floor(p) for p in made["pos"])
                if made["kind"] != "dining":
                    seats.append(at)
            if kind == "sofa":
                sofa = spot
            if kind in ("chair", "monobloc") and seats:
                seats.append(seats.pop(0))  # the next chair goes to the next table


def _storey(grid, wants, links, doors, stair_at, stock, stock_left, home, name, leaves=(),
            veto=None):
    """(floor dict, outer doors, stair position). `stock_left` is [searchable pieces still allowed]."""
    w, d = len(grid[0]), len(grid)
    rects, stair, owner = _letters(grid)
    flights = [f for f in (stair, stair_at) if f]
    walls, openings = _walls(grid, links, owner, flights)
    outer = []
    for text in doors.split():
        side, letter = text[0], text[1]
        x, z, rw, rd = rects[letter]
        if not {"n": z == 0, "s": z + rd == d, "w": x == 0, "e": x + rw == w}[side]:
            raise ValueError("room %s does not reach the %s wall of %s" % (letter, side, grid))
        at = x + rw // 2 if side in "ns" else z + rd // 2
        if stair and side in "ns" and letter == owner:  # beside the flight, not into it
            at = x + rw - 2 if stair[0] == x else x + 2
        outer.append((side, at))
        openings.append((0 if side in "ns" else 1, {"n": 0, "s": d, "w": 0, "e": w}[side], at - 1))
    blocked = set()
    for axis, line, at in openings:
        for u in (at, at + 1):
            for across in range(line - 1, line + 2):
                blocked.add((u, across) if axis == 0 else (across, u))
    for x, z in flights:
        blocked.update((i, k) for i in range(x - 1, x + 4) for k in range(z - 2, z + 7))
    all_walls = walls + [[0, 0, w, 0], [0, d, w, d], [0, 0, 0, d], [w, 0, w, d]]
    for x, z in flights:  # their sides
        all_walls += [[x, z, x, z + 5], [x + 3, z, x + 3, z + 5]]
    containers = []
    def kitchens_first(r):  # so that the loot limit never takes the fridge
        x0, z0, rw, rd = r[1]
        return "f" not in (wants.get(r[0], "").split() if isinstance(wants.get(r[0], ""), str) else ()), z0, x0

    for letter, rect in sorted(rects.items(), key=kitchens_first):
        mine = [o for o in openings
                if (rect[o[0]] <= o[2] and o[2] + 2 <= rect[o[0]] + rect[o[0] + 2]
                    and o[1] in (rect[1 - o[0]], rect[1 - o[0]] + rect[3 - o[0]]))]
        inside = [(x, z) for x, z in flights if rect[0] <= x + 1 < rect[0] + rect[2] and rect[1] <= z < rect[1] + rect[3]]
        room = _Room(rect, all_walls, blocked, containers, mine, inside)
        room.keepout = [b for b in leaves if _overlap(b, (rect[0], rect[1], rect[0] + rect[2], rect[1] + rect[3]))]
        room.veto = veto or room.veto
        _furnish(room, wants.get(letter, ""), letter, stock, home, stock_left, name)
    part = {"rooms": [{"rect": rects[k], "type": ROOMS[k]} for k in sorted(rects)], "walls": walls,
            "containers": containers}
    return part, outer, stair


def _cut_off(t):
    """What cannot be reached on the 1 m grid of the map checker (a wall takes the cells after it), furniture and all:
    (failures, cells reached)."""
    w, d = t["size"]
    doors = ([("s", t["door_x"])] if t["door_x"] >= 0 else []) + [(o["side"], o["at"]) for o in t.get("doors", [])]
    failed, total, climbed = [], 0, None
    for n, floor in enumerate([t] + t.get("floors", [])):
        walls = list(floor["walls"])
        for side, line, length in (("n", 0, w), ("s", d, w), ("w", 0, d), ("e", w, d)):
            gaps = {u for s_, at in doors if s_ == side and n == 0 for u in (at - 1, at)}
            walls += [[a, line, b, line] if side in "ns" else [line, a, line, b]
                      for a, b in _runs([u for u in range(length) if u not in gaps])]
        below, above = None, None  # where one steps off the flight from below, and on to the next
        for st in t.get("stairs", []):
            if n not in (st["floor"], st["floor"] + 1):
                continue
            x, z = st["at"]
            sw, sd = (3, 5) if st["dir"] in "ns" else (5, 3)
            edge = {"n": [x, z, x + sw, z], "s": [x, z + sd, x + sw, z + sd], "w": [x, z, x, z + sd],
                    "e": [x + sw, z, x + sw, z + sd]}
            walls += [edge[k] for k in ("ew" if st["dir"] in "ns" else "ns")]
            walls.append(edge[st["dir"] if n == st["floor"] else {"n": "s", "s": "n", "e": "w", "w": "e"}[st["dir"]]])
            ux, uz = STEP[st["dir"]]
            mid = (x + sw // 2, z + sd // 2)
            reach = 3  # from the middle of the flight to the cell past an end
            if n == st["floor"]:
                above = (mid[0] - ux * reach, mid[1] - uz * reach)
            else:
                below = (mid[0] + ux * reach, mid[1] + uz * reach)
        solid = {(x, z0) if z0 == z1 else (x0, x) for x0, z0, x1, z1 in walls
                 for x in (range(x0, x1) if z0 == z1 else range(z0, z1))}
        cells = [tuple(math.floor(p) for p in ct["pos"]) for ct in floor["containers"]]
        solid |= set(cells)
        if n == 0:
            todo = [(x, z) for x in range(-1, w + 2) for z in (-1, d + 1)] \
                + [(x, z) for z in range(-1, d + 2) for x in (-1, w + 1)]
        else:
            todo = [below] if climbed else []
        seen = set(todo)
        while todo:
            x, z = todo.pop()
            for c_ in ((x + 1, z), (x - 1, z), (x, z + 1), (x, z - 1)):
                if -1 <= c_[0] <= w + 1 and -1 <= c_[1] <= d + 1 and c_ not in seen and c_ not in solid:
                    seen.add(c_)
                    todo.append(c_)
        if n == 0:
            for side, at in doors:
                inside = {"n": (at, 1), "s": (at, d - 1), "w": (1, at), "e": (w - 1, at)}[side]
                if inside not in seen:
                    failed.append("door")
        climbed = above in seen
        failed += ["container %d.%d %s" % (n, i, floor["containers"][i]["kind"]) for i, (x, z) in enumerate(cells) if not {(x + 1, z), (x - 1, z), (x, z + 1), (x, z - 1)} & seen]
        for rd_ in floor.get("room_doors", []):  # both sides of every door between rooms
            (x, z), (i, k) = rd_["at"], (0, 1) if rd_["axis"] == "h" else (1, 0)
            failed += ["room door %d,%d" % (x, z) for c_ in ((x - i, z - k), (x + i, z + k)) if c_ not in seen]
        for r in floor["rooms"]:
            x0, z0, rw, rd = r["rect"]
            inner = [(x, z) for x in range(x0, x0 + rw) for z in range(z0, z0 + rd) if (x, z) not in solid]
            if 2 * sum(c_ in seen for c_ in inner) < len(inner) or not inner:
                failed.append("room")
        total += len(seen)
    return failed, total


def _check_reach(name, t):
    """Lists what the map checker would not reach, whichever way the building is turned."""
    for side in SIDES:
        failed = _cut_off(rotate(t, side))[0]
        if failed:
            culprits = []
            for n, floor in enumerate([t] + t.get("floors", [])):
                for i, ct in enumerate(floor["containers"]):
                    trial = copy.deepcopy(t)
                    del (trial if n == 0 else trial["floors"][n - 1])["containers"][i]
                    if not any(_cut_off(rotate(trial, s_))[0] for s_ in SIDES):
                        culprits.append("%s at %s floor %d" % (ct["kind"], ct["pos"], n))
            BAD.append((name, "?", (0, 0), "/".join(sorted(set(failed))),
                        "cannot be reached turned %s; in the way: %s" % (side, ", ".join(culprits) or "several")))
            return


# --- doors between rooms -----------------------------------------------------------------------
# Every 2 m opening between two rooms gets a door (scripts/door.gd). "swing" is the side the leaf opens to and "hinge"
# the end of the opening it hangs on, both as compass sides, so that they turn and mirror with the building.
LEAF_AT, LEAF_LONG, LEAF_HALF = 0.7, 1.6, 0.1  # the open leaf: off the middle of the gap, out from the wall, half thick


def _piece_box(ct):
    """What a container covers, also one that is only turned ("turn": 1 lays its long side along z)."""
    if ct.get("turn") and not ct.get("back") and not ct.get("face") and ct["kind"] != "bed":
        x, z = ct["pos"]
        d, w = SIZES[ct["kind"]]
        return (x - w / 2, z - d / 2, x + w / 2, z + d / 2)
    if ct.get("turn") and not ct.get("back") and not ct.get("face"):  # a free bed turned once lies along z again
        x, z = ct["pos"]
        w, d = SIZES[ct["kind"]]
        return (x - w / 2, z - d / 2, x + w / 2, z + d / 2)
    return _box(ct["kind"], ct["pos"], ct.get("back"), ct.get("face"), ct.get("slide", 0.0))


def _leaf(x, z, axis, swing, hinge):
    """The floor the open leaf of a door at (x, z) covers."""
    along = (x if axis == "h" else z) + (LEAF_AT if hinge in "es" else -LEAF_AT)
    line = z if axis == "h" else x
    out = (line, line + LEAF_LONG) if swing in "se" else (line - LEAF_LONG, line)
    if axis == "h":
        return (along - LEAF_HALF, out[0], along + LEAF_HALF, out[1])
    return (out[0], along - LEAF_HALF, out[1], along + LEAF_HALF)


def _overlap(a, b):
    return a[0] < b[2] - 0.01 and b[0] < a[2] - 0.01 and a[1] < b[3] - 0.01 and b[1] < a[3] - 0.01


def add_room_doors(t):
    """Gives every floor of `t` its "room_doors": one in each 2 m gap between two rooms that a wall ends on both
    sides, on its own line or across it, swinging where no furniture, stairs or other leaf stands (and along a wall when it can). A gap where every way is
    in something's way stays open. Returns the openings left open, as (floor, x, z)."""
    w, d = t["size"]
    left_open = []
    for n, floor in enumerate([t] + t.get("floors", [])):
        walls = list(floor.get("walls", []))
        if n == 0 and t.get("partition"):
            walls += v(t["partition"]["x"], 0, d, [t["partition"]["gap_z"]])
        flights = []
        for st in t.get("stairs", []):
            if n in (st["floor"], st["floor"] + 1):
                (x, z), (sw, sd) = st["at"], (3, 5) if st["dir"] in "ns" else (5, 3)
                flights.append((x, z, x + sw, z + sd))
                edge = {"n": [x, z, x + sw, z], "s": [x, z + sd, x + sw, z + sd], "w": [x, z, x, z + sd],
                        "e": [x + sw, z, x + sw, z + sd]}
                walls += [edge[k] for k in ("ew" if st["dir"] in "ns" else "ns")]
                walls.append(edge[st["dir"] if n == st["floor"] else {"n": "s", "s": "n", "e": "w", "w": "e"}[st["dir"]]])
        covered = {"h": {}, "v": {}}  # axis -> line -> the metres of it a wall takes
        for x0, z0, x1, z1 in walls:
            if z0 == z1:
                covered["h"].setdefault(z0, set()).update(range(x0, x1))
            else:
                covered["v"].setdefault(x0, set()).update(range(z0, z1))

        def room_of(cx, cz):
            for i, r in enumerate(floor["rooms"]):
                x, z, rw, rd = r["rect"]
                if x <= cx < x + rw and z <= cz < z + rd:
                    return i
            return None

        def crossed(axis, line, p):
            """True if a wall across `line` (or the outer wall) ends the gap at p."""
            if p in (0, w if axis == "h" else d):
                return True
            other = covered["v" if axis == "h" else "h"].get(p, ())
            return line in other or line - 1 in other

        boxes = [_piece_box(ct) for ct in floor.get("containers", [])]
        doors, leaves = [], []
        taken_cells = set()  # of the gaps with a door: two may not share one, at a corner
        for axis in "hv":
            for line, taken in sorted(covered[axis].items()):
                if not 0 < line < (d if axis == "h" else w):
                    continue
                for u in range(0, (w if axis == "h" else d) - 1):
                    if u in taken or u + 1 in taken or not (u - 1 in taken or crossed(axis, line, u)) \
                            or not (u + 2 in taken or crossed(axis, line, u + 2)):
                        continue
                    pairs = [(room_of(a, line - 1), room_of(a, line)) if axis == "h"
                             else (room_of(line - 1, a), room_of(line, a)) for a in (u, u + 1)]
                    if pairs[0] != pairs[1] or None in pairs[0] or pairs[0][0] == pairs[0][1]:
                        continue
                    x, z = (u + 1, line) if axis == "h" else (line, u + 1)
                    sides = "ns" if axis == "h" else "we"  # before and after the line
                    ends = "we" if axis == "h" else "ns"
                    size = [floor["rooms"][i]["rect"][2] * floor["rooms"][i]["rect"][3] for i in pairs[0]]
                    ways = []
                    for swing in sides:
                        for hinge in ends:
                            at = u - 1 if hinge in "wn" else u + 2  # the metre of wall the door hangs on
                            beside = at if hinge in "wn" else at - 0  # the line across it
                            across = u if hinge in "wn" else u + 2
                            other = "v" if axis == "h" else "h"
                            out = line if swing in "se" else line - 1
                            flat = out in covered[other].get(across, ()) or across in (0, w if axis == "h" else d)
                            ways.append((not flat, size[sides.index(swing)] > size[1 - sides.index(swing)], swing, hinge))
                    gap = {(u, line), (u + 1, line)} if axis == "h" else {(line, u), (line, u + 1)}
                    if gap & taken_cells:
                        ways = []
                    for _, _, swing, hinge in sorted(ways):
                        leaf = _leaf(x, z, axis, swing, hinge)
                        if not any(_overlap(leaf, b) for b in boxes + flights + leaves) \
                                and leaf[0] >= 0 and leaf[1] >= 0 and leaf[2] <= w and leaf[3] <= d:
                            doors.append({"at": [x, z], "axis": axis, "swing": swing, "hinge": hinge})
                            leaves.append(leaf)
                            taken_cells |= gap
                            break
                    else:
                        left_open.append((n, x, z))
        if doors:
            floor["room_doors"] = doors
    return left_open


TEMPLATES = {}
RECIPES = {}  # name -> what add() was given
NO_DOOR = {}  # template -> the openings no leaf could swing from without hitting something
HOME_KINDS = ("house", "shack", "rowhouse", "apartment", "farm")


def add(name, kind, plan, links="", doors="", upper=None, up_links="", stock="store", tags=(), pumps=(), most=None,
        look=None, rooms=None, up_rooms=None, upper2=None, up2_links="", up2_rooms=None):
    RECIPES[name] = dict(name=name, kind=kind, plan=plan, links=links, doors=doors, upper=upper, up_links=up_links,
                         stock=stock, tags=tags, pumps=pumps, most=most, look=look, rooms=rooms, up_rooms=up_rooms,
                         upper2=upper2, up2_links=up2_links, up2_rooms=up2_rooms)
    grid = _grid(plan)
    up = _grid(upper) if upper else None
    up2 = _grid(upper2) if upper2 else None
    home = kind in HOME_KINDS

    left = most or (MAX_SEARCHABLE if home else 14)
    # The doors between rooms are hung first, in the bare building, so that the furniture leaves them room to swing.
    bare, outer, at = _storey(grid, {}, links, doors, None, stock, [0], home, name)
    shell = dict(bare, kind=kind, size=[len(grid[0]), len(grid)], partition=None, door_x=outer[0][1],
                 doors=[{"side": side, "at": where} for side, where in outer[1:]])
    if up:
        first, _, at2 = _storey(up, {}, up_links, "", at, stock, [0], home, name)
        shell["floors"] = [first]
        shell["stairs"] = [{"at": at, "dir": "n", "floor": 0}]
        if up2:
            shell["floors"].append(_storey(up2, {}, up2_links, "", at2, stock, [0], home, name)[0])
            shell["stairs"].append({"at": at2, "dir": "n", "floor": 1})

    def veto(n):
        def cuts(pieces, doors=True):  # a drawn piece answers for its own clearance at a door
            floor = shell if n == 0 else shell["floors"][n - 1]
            floor["containers"] = pieces
            seen, part = shell, floor
            if not doors:
                bare = lambda p_: {k: v_ for k, v_ in p_.items() if k != "room_doors"}
                seen = dict(bare(shell), floors=[bare(f) for f in shell.get("floors", [])])
                part = seen if n == 0 else seen["floors"][n - 1]

            def lost(some):
                part["containers"] = some
                return [len(_cut_off(rotate(seen, side))[0]) for side in SIDES]
            now = lost(pieces)
            if not any(now):
                return False
            before = lost(pieces[:-1])  # only what the last piece adds counts against it
            part["containers"] = pieces
            return any(a > b for a, b in zip(now, before))
        return cuts

    add_room_doors(shell)
    swings = [[_leaf(r["at"][0], r["at"][1], r["axis"], r["swing"], r["hinge"]) for r in f.get("room_doors", [])]
              for f in [shell] + shell.get("floors", [])]
    if up:
        ground_left = [left * 2 // 3 if home else left]
        kept = left - ground_left[0]
        part, outer, stair = _storey(grid, rooms, links, doors, None, stock, ground_left, home, name, swings[0], veto(0))
        shell["containers"] = part["containers"]
        rest = [kept + ground_left[0] if home else kept or left]
        top, _, stair2 = _storey(up, up_rooms, up_links, "", stair, stock, list(rest), home, name + " up", swings[1], veto(1))
        if up2:
            shell["floors"][0] = top
            third, _, _ = _storey(up2, up2_rooms, up2_links, "", stair2, stock, list(rest), home, name + " top", swings[2],
                                  veto(2))
    else:
        part, outer, stair = _storey(grid, rooms, links, doors, None, stock, [left], home, name, swings[0], veto(0))
    if outer[0][0] != "s":
        raise ValueError("%s: the first door is on the south" % name)
    t = dict(part, kind=kind, size=[len(grid[0]), len(grid)], door_x=outer[0][1], partition=None,
             look=look or name.rstrip("0123456789").rstrip("_"))
    if len(outer) > 1:
        t["doors"] = [{"side": side, "at": at} for side, at in outer[1:]]
    if tags:
        t["tags"] = list(tags)
    if pumps:
        t["pumps"] = [list(p) for p in pumps]
    if up:
        t["floors"] = [top]
        t["stairs"] = [{"at": stair, "dir": "n", "floor": 0}]
        if up2:
            t["floors"].append(third)
            t["stairs"].append({"at": stair2, "dir": "n", "floor": 1})
    _check_reach(name, t)
    for floor, grid_ in zip([t] + t.get("floors", []), [grid, up, up2]):  # what every such room needs
        for letter, rect in _letters(grid_)[0].items():
            x0, z0, rw, rd = rect
            for need in ESSENTIAL.get(ROOMS[letter], ()):
                if not any(ct["kind"] == need and x0 <= ct["pos"][0] < x0 + rw and z0 <= ct["pos"][1] < z0 + rd
                           for ct in floor["containers"]):
                    BAD.append((name, letter, (x0, z0), need, "the room has none"))
    left_open = add_room_doors(t)
    if left_open:
        NO_DOOR[name] = left_open
    TEMPLATES[name] = t
    if home:
        HOMES.append(name)


HOMES = []


# --- drawn layouts: coordinates in metres of the building, x east, z south, front door south ---
def toilet_room(x0, w):
    """Toilet in the back corner, sink on the side wall by it, nothing before the door. For a room at z 0."""
    return [W("toilet", "n", x0 + 0.65), W("sink", "n", x0 + w - 0.75)]

def one_front_room(x0, mirrored=False):
    """The front room of a narrow home, 7 m wide from x0: kitchen at one end with the sink standing out from it, the
    sofa's back to that, and across from it the TV between the wardrobe and the cupboard."""
    near, far = ("e", "w") if mirrored else ("w", "e")
    at = lambda x: x0 + (7 - x if mirrored else x)
    return [W("fridge", near, 7.5), W("stove", near, 6.5), P("sink", at(2.5), 6.5, "n"), P("sofa", at(3.5), 6.5, near, rug=1),
            W("tv", far, 6.5), W("wardrobe", far, 5.35), W("cupboard", far, 7.7)]

def workplace(x, z, side="n"):
    """A free desk and its chair, the sitter on `side`."""
    s = -1 if side == "n" else 1
    return [P("desk", x, z, side), P("chair", x, z + s * 0.8, side)]

def block(xs, zs):
    return [P("pallet", x, z) for z in zs for x in xs]


# --- homes -------------------------------------------------------------------------------------
# The whole map is built from a small checked set: 8 homes and a hut (each also mirrored), 5 shops and a fuel station,
# 7 public buildings, 3 camp shelters and the hall. Exterior colours vary by building.
# Socialized and economic rowhouses, duplex, single detached (BP 220), townhouse, bungalow, two-storey house.
FLAT = "f v k u S V q t h*2 o n p"  # the one front room of a small home: kitchen at one end, sofa and TV at the other
# The toilet rooms cannot be narrower than 4 m: at 3 m the map checker's 1 m grid shuts off the toilet or the sink.
# Nor do these front rooms take a table as well: the doors are where they are so that the TV and the rest all fit.
add("rowhouse_social", "rowhouse", ["BBBTTTT*4", "XXXXXXX*5"], "XB< XT<", "sX",
    # a room this narrow holds only the bed: the wardrobe stands in the front room
    rooms={"B": [W("bed", "n", 1.1)], "T": toilet_room(3, 4), "X": one_front_room(0)})
add("rowhouse_econ", "rowhouse", ["BBBBTTTT*4", "XXXXXXXX*5"], "XB XT", "sX",
    rooms={"B": "E w d o*2", "T": toilet_room(4, 4), "X": FLAT})
add("duplex", "rowhouse", ["BBBTTTTttttbbb*4", "XXXXXXXyyyyyyy*5"], "XB< XT< yt> yb>", "sX sy",
    rooms={"B": [W("bed", "n", 1.1)], "T": toilet_room(3, 4), "X": one_front_room(0),
           "b": [W("bed", "n", 12.9)], "t": toilet_room(7, 4), "y": one_front_room(7, mirrored=True)})
add("single_econ", "house", ["BBBBBTTTTbbbb*4", "LLLLLLLKKKKKK*5"], "LB> LT Kb< LK>", "sL eK",
    rooms={"B": "E w c o", "T": toilet_room(5, 4), "b": "E w o*2", "K": "f v k u t h*2 q p", "L": "S V t h n o"})
add("townhouse", "house", ["LLLLLLKKKKK*2", "SSSLLLKKKKK*5", "LLLLLLKKKKK", "LLLLLLTTTTT*4"], "LK> KT", "sL",
    upper=["HHHHHHBBBBB*4", "HHHHHHTTTTT*3", "HHHHHHbbbbb*2", "ddddddbbbbb*3"], up_links="HB> HT Hb Hd",
    rooms={"K": "f v k u t h*4 q", "L": "S V n o p", "T": "l k q"},
    up_rooms={"B": "E w d h o", "b": "E w c o", "d": "E w d h o", "T": "l k q"})
add("bungalow", "house", ["KKKKKKTTTTT*3", "KKKKKKbbbbb*2", "LLLLLLbbbbb*2", "LLLLLLBBBBB*3"], "LK KT Lb LB", "sL",
    rooms={"K": "f v k u t h*4 q o p", "T": "k l q", "b": "E w d h o", "B": "E w d h o", "L": "S V t h*2 n o*2"})
add("nipa_hut", "house", ["EEEEEE*6"], "", "sE",
    rooms={"E": "E w u v k t h*2 n q p"})
add("house_two", "house", ["LLLLLLLKKKKK*2", "SSSLLLLKKKKK*5", "LLLLLLLKKKKK", "LLLLLLLTTTTT*4"], "LK LT", "sL nK",
    upper=["HHHHHHHBBBBB*4", "HHHHHHHTTTTT*3", "HHHHHHHbbbbb*2", "dddddddbbbbb*3"], up_links="HB HT Hb Hd",
    rooms={"K": "f v k u t h*4 q o p", "L": "S V s n o", "T": "l k q"},
    up_rooms={"B": "E w d h o", "b": "E w o*2", "d": "E w d h o", "T": "l k q"})
add("farmhouse", "farm", ["BBBBBRRRRRR*4", "LLLLLLKKKKK*5"], "LB> LK< KR", "sL eR", tags=["farm"],
    rooms={"B": "E w c o*2", "R": "r x o*5 q*3", "L": "S V t h*2 n", "K": "f v k u t h*4 q p"})
# The bahay kubo stands on stilts: an open silong below (no walls, no doors; see "open" in scripts/building_geometry.gd)
# and the one room with its kitchen corner a storey up. The plan's door only tells which way it faces.
KUBO = ["GGGGGGGGG*2", "SSSGGGGGG*5", "GGGGGGGGG*2"]
add("bahay_kubo", "house", KUBO, "", "sG", upper=[r.replace("G", "E") for r in KUBO], most=2, rooms={},
    up_rooms={"E": "E w u v k t m*2 n q p"})
# The ancestral house: a zaguan and storeroom below; sala, dining, bedroom and toilet above.
add("ancestral_house", "house", ["GGGGGGGGRRRRR*2", "SSSGGGGGRRRRR*5", "GGGGGGGGRRRRR*2", "GGGGGGGGRRRRR*5"], "GR>",
    "sG eR", upper=["LLLLLLLLBBBBB*2", "SSSLLLLLBBBBB*5", "LLLLLLLLBBBBB*2", "KKKKKKKKTTTTT*5"], up_links="LB LK KT>",
    rooms={"G": "n q o", "R": "r o*3 p*2 q"},
    up_rooms={"L": "a S V n h*2", "K": "f v k u D p q", "B": "E w w c o", "T": toilet_room(8, 5)})
# --- shops and food ----------------------------------------------------------------------------
# 2. The shop is the front room: counter across it, stock behind. The sala has its doors at one end.
add("sari_sari_house", "store", ["BBBBTTTT*4", "LLLLLLLL*4", "RRRFFFFF*5"], "LB> LT> LF> FR", "sF eL", tags=["food"], most=8, rooms={
    "B": [W("bed", "n", 0.85), W("wardrobe", "n", 2.1)],
    "T": toilet_room(4, 4),
    # the kitchen is the west end of the sala: a run of fridge, stove and sink, the table by it
    "L": [W("fridge", "w", 5.1), W("stove", "w", 6.9), W("sink", "s", 2.4), P("table", 4.6, 6.4), W("sofa", "s", 5.2, rug=1),
          W("tv", "n", 4.6)],
    "R": [W("shelf", "s", 1.5), W("cabinet", "w", 10.6, table="living")],
    "F": [P("counter_plain", 5.25, 10.75, "n"), P("counter", 6.85, 10.75, "n"), W("shelf", "n", 3.85), W("shelf", "n", 5.05)]})
add("carinderia", "store", ["KKKKKKTTT*5", "DDDDDDDDD*6"], "DK KT", "sD eD", stock="restaurant", tags=["food"],
    rooms={"K": "f v k u r q t o", "T": [W("toilet", "n", 7.5), W("sink", "e", 3.6)],
           "D": [P("counter", 5.9, 9.3, "w"), P("chair", 6.9, 9.3, "e"), P("dining", 2.5, 7.4), P("dining", 2.5, 9.4),
                 P("dining", 6.5, 7.2), W("bench", "w", 7.4), W("drum", "s", 7.9)]})
def stalls(z, z2):
    """A row of stalls each side of the centre aisle: goods on gondolas at z, the counters at z2."""
    xs = (2.4, 5.1, 7.8, 14.2, 16.9, 19.6)
    return [P("gondola", x, z, "n") for x in xs] + [P("counter", x, z2, "n") for x in xs]

add("public_market", "market", ["OOOOORRRRRRRRRRRRTTTTT*5", "IIIIIIIIIIIIIIIIIIIIII*3", "MMMMMMMMMMMMMMMMMMMMMM*11"],
    "IO IR IT IM", "sM nO nR eM wM eI wI", stock="supermarket", tags=["food"], most=22, rooms={
    "O": [W("shelf", "e", 1.2), W("shelf", "w", 3.6), W("cabinet", "w", 2.5)] + workplace(3.5, 3.4),
    "R": [W("rack", "n", 7.05), W("rack", "n", 14.9), W("rack", "s", 7.05), W("rack", "s", 14.9), W("rack", "w", 2.5),
          W("cabinet", "e", 2.5), P("pallet", 8.9, 1.2), P("pallet", 12.9, 1.2), P("pallet", 8.9, 3.8),
          P("pallet", 12.9, 3.8)],
    "T": "l*3 k*2 q", "I": "n*4 q*2",
    "M": stalls(9.6, 11.7) + stalls(17.4, 15.2) + [W("drum", "w", 9.5), W("drum", "e", 9.5), W("drum", "w", 17.5),
                                                 W("drum", "e", 17.5)]})
# 1b. Over the counter: a counter right across, medicine behind it, a few open shelves and a bench before it.
add("pharmacy", "store", ["RRRRTTTT*4", "PPPPPPPP*7"], "PR PT", "sP", stock="pharmacy", tags=["medical"], most=7, rooms={
    "R": [W("shelf", "n", 0.85), W("shelf", "n", 2.05)],
    "T": toilet_room(4, 4),
    "P": [P("counter_plain", 1.15, 7.15, "n"), P("counter", 2.75, 7.15, "n"), P("counter_plain", 4.35, 7.15, "n"), P("counter_plain", 5.45, 6.65, "w"),
          W("shelf", "n", 4.05), W("shelf", "w", 5.65), 
          W("shelf", "w", 8.45), W("shelf", "w", 9.65), W("shelf", "e", 9.75), W("bench", "e", 8.1)]})
add("hardware_store", "store", ["RRRRRRRRRRRR*5", "FFFFFFFOOOOO*6"], "FR FO", "sF eR", stock="hardware",
    tags=["hardware"], rooms={
    "R": [W("rack", "n", 1.45), W("rack", "n", 3.95), W("rack", "n", 6.45), W("rack", "n", 8.95), W("rack", "s", 6.45),
          W("rack", "s", 8.95), W("toolbox", "e", 3.9), P("pallet", 1.6, 3.5)],
    "F": [W("shelf", "w", 6.1), W("shelf", "w", 7.3), W("shelf", "w", 8.5), W("shelf", "w", 9.7), W("shelf", "n", 5.3),
          P("gondola", 2.9, 8.05, "e"), P("counter", 4.7, 9.2, "w"), P("chair", 5.6, 9.2, "e")],
    "O": workplace(9.5, 7.4) + [W("cabinet", "e", 9.7), W("bench", "s", 9.5)]})
# 5. Till between the door and the stairs up to the home, one gondola, goods along the free wall; stock at the back.
SHOP_R = [W("shelf", "n", x, c) for x, c in ((1.0, 1.1), (2.2, 2.2), (3.4, 3.4), (4.6, 4.6), (5.8, 5.8), (7.0, 6.9))] \
    + block((1.15,), (3.25, 4.45)) + block((6.55,), (3.25, 4.45))
SHOP_F = [P("counter", 5.0, 14.15, "w"), P("gondola", 5.25, 10.4, "e"), W("shelf", "e", 9.25), W("shelf", "e", 10.45),
          W("bench", "e", 12.4), P("box", 6.45, 7.25)]
def shop_home(x=()):
    """The bedroom over a shop: two beds, the wardrobes and cabinets along the walls, a desk."""
    return [W("bed", "w", 1.2), W("bed", "e", 1.2), W("wardrobe", "n", 2.9)] + list(x) \
        + [W("cabinet", "s", 1.2), W("desk", "n", 4.05)]

add("shophouse", "store", ["RRRRRRRR*6", "FFFFFFFF*2", "SSSFFFFF*5", "FFFFFFFF*3"], "FR", "sF", tags=["food"],
    upper=["BBBBBBBB*5", "LLLLLLLL*11"], up_links="LB", rooms={"R": SHOP_R, "F": SHOP_F},
    up_rooms={"B": shop_home([W("wardrobe", "n", 5.1), W("cabinet", "s", 6.8)]),
              "L": [W("fridge", "e", 6.1), W("cupboard", "e", 7.2), W("stove", "e", 8.3), W("sink", "e", 9.3),
                    P("dining", 4.6, 8.5), W("sofa", "e", 13.6), W("tv", "w", 14.8), W("bench", "n", 1.5)]})
add("gas_station", "gas", ["FFFFFRRRR*5", "FFFFFTTTT*4"], "FR FT", "sF", stock="store", pumps=((2.5, 14.5), (6.5, 14.5)),
    most=8, rooms={
    "F": [P("counter", 2.5, 6.9, "e"), P("chair", 3.5, 6.9, "e"), W("shelf", "w", 1.4), W("shelf", "w", 2.65),
          W("shelf", "n", 3.5), W("bench", "w", 4.7)],
    "R": [W("shelf", "n", 6.2), P("pallet", 7.6, 2.6)],
    "T": [W("toilet", "e", 7.9), W("sink", "e", 6.1)]})

# --- schools and public buildings --------------------------------------------------------------
CLASS = "b u r d t= d=*9 h*10 n o"
def classroom(x, z):
    """A 7 x 7 classroom with its door in the south wall: board and teacher's desk north, two rows of desks."""
    out = [W("board", "n", x + 3.5), P("desk", x + 1.7, z + 1.4, "n"), W("cupboard", "w", z + 3.5), W("shelf", "e", z + 1.5)]
    for dz in (2.6, 4.4):
        for dx in (2.5, 4.5):
            out += [P("desk", x + dx, z + dz, "s"), P("chair", x + dx, z + dz + 0.8, "s")]
    return out

study = [c for x in (5.5, 7.5, 9.5, 11.5) for z in (10.4, 13.4) for c in workplace(x, z)]

add("school_2f", "school", ["CCCCCCCccccccc*7", "IIIIIIIIIIIIII*2", "SSSIIIIIIIIIII*5", "IIIIIIIIIIIIII*2",
    "OOOOOOOTTTTTTT*4"], "IC Ic IO IT", "sO eI",
    upper=["CCCCCCCccccccc*7", "IIIIIIIIIIIIII*9", "OOOOOOOTTTTTTT*4"], up_links="IC Ic IO IT", most=10,
    rooms={"C": classroom(0, 0), "c": classroom(7, 0), "I": "n=*6 n*10 o*2 q",
           "O": workplace(5.5, 18.4) + [W("cabinet", "w", 17.5), W("shelf", "w", 18.8)], "T": "l*3 k*2 q"},
    up_rooms={"C": classroom(0, 0), "c": classroom(7, 0), "I": study + [W("bench", "e", z) for z in (8.5, 14.5)],
              "O": workplace(2.5, 18.4) + workplace(5.5, 18.4) + [W("shelf", "w", 17.5)], "T": "l*3 k*2 q"})
add("health_station", "clinic", ["OOOOOPPPPPTTT*5", "IIIIIIIIIIIII*3", "qqqqqqWWWWWWW*5"], "IO IP IT Iq IW", "sq eI",
    stock="pharmacy", tags=["medical"], most=8,
    rooms={"O": workplace(3.5, 2.6) + [W("shelf", "w", 1.3), W("box", "w", 3.6)], "P": "r*2 c C o", "T": "l k q",
           "I": "n*6 q", "W": "c r E*3 h*2 o",
           "q": workplace(4.4, 10.4) + [W("cabinet", "w", 9.3), W("bench", "w", 11.4), W("bench", "e", 11.4)]})
add("barangay_hall", "civic", ["OOOOOJJJJTTTT*5", "IIIIIIIIIIIII*3", "qqqqqQQQQQQQQ*6"], "IO IJ IT Iq IQ qQ", "sq eQ",
    most=7, rooms={
    "O": workplace(3.5, 2.6) + [W("shelf", "w", 1.3), W("bench", "w", 3.6)], "J": "E l n",
    "T": toilet_room(9, 4), "I": "n*5 o*2",
    "q": [P("counter", 2.9, 10.9, "w"), P("chair", 3.6, 10.9, "e"), W("bench", "w", 12.45)],
    "Q": [W("cupboard", "n", 6.1), W("shelf", "n", 11.9), W("board", "s", 9.05), P("table", 7.5, 12.5)]
         + [P("bench", x, z, "n") for x in (7.5, 10.5) for z in (9.6, 11.05)]})
add("covered_court", "civic", ["TTTTAAAAAAAAAAARRRR*4", "QQQQQQQQQQQQQQQQQQQ*16"], "QT QA QR", "sQ wQ eQ", most=4,
    rooms={"T": "l k q", "A": "u C h*3 o", "R": "r o*3 q", "Q": "u n*18 o*2 q*2"})
add("police_station", "police", ["JJJJTTTTZZZZOOO*5", "IIIIIIIIIIIIIII*3", "qqqqqqqoooooooo*5"], "IJ IT IZ IO Iq Io",
    "sq eI", tags=["police"], most=8, rooms={
    "J": "E l", "T": toilet_room(4, 4), "Z": "r c o*3", "O": "c*2 d o", "I": "n*5 q",
    "q": [P("counter", 4.9, 10.9, "w"), P("chair", 5.6, 10.9, "e"), W("cabinet", "n", 5.5), W("bench", "w", 11.05)],
    "o": workplace(11.4, 11.4) + workplace(13.4, 11.4) + [W("cabinet", "n", 8.2), W("bench", "n", 13.3)]})
add("chapel", "church", ["AAAAAAA*4", "NNNNNNN*9"], "NA=", "sN", most=3, rooms={
    "A": [W("cupboard", "n", 1.1), P("altar", 3.5, 1.9, "n", rug=1), W("cabinet", "n", 5.9), P("lectern", 5.5, 2.6, "n")],
    "N": [P("bench", x, z, "s") for z in (5.6, 7.1, 8.6, 10.1, 11.4) for x in (1.5, 5.5)]})


# --- the City's own ----------------------------------------------------------------------------
# Homes of the river banks and rooms to rent.
add("shack", "shack", ["EEEEE*5"], "", "sE", rooms={"E": "E v k w t h"})
add("boarding_house", "apartment", ["KKKKKKKBBBB*5", "HHHHHHHmmmm*2", "SSSHHHHmmmm*5", "HHHHHHHmmmm", "HHHHHHHTTTT*4"],
    "HK Hm KB> HT", "sH", upper=["bbbbbbbdddd*4", "HHHHHHHdddd*2", "HHHHHHHmmmm*7", "HHHHHHHtttt*4"],
    up_links="Hb Hd Hm Ht", most=10,
    rooms={"K": "f v k u D q o", "B": "E w d", "m": "E w d o", "T": [W("toilet", "e", 15.5), W("sink", "n", 8.5)]},
    up_rooms={"b": "E w d o", "d": "E w o", "m": "E*2 w*2 d o*2", "t": [W("toilet", "e", 15.5), W("sink", "n", 8.5)]})

# Small shops.
# 1. Self-service: till by the street door, gondolas from the door to the back, goods on the back wall.
add("convenience_store", "store", ["RRRRRRTTTT*4", "FFFFFFFFFF*8"], "FR FT", "sF", tags=["food"], most=9, rooms={
    "R": [W("shelf", "n", 0.85), W("shelf", "n", 2.05), W("shelf", "n", 3.25), P("pallet", 4.55, 1.15)],
    "T": toilet_room(6, 4),
    "F": [P("counter_plain", 7.4, 9.15, "e"), P("counter", 7.4, 10.75, "e"), P("chair", 8.6, 9.9, "e"),
          P("gondola", 1.95, 7.15, "e"), P("gondola", 1.95, 9.55, "e"), P("gondola", 4.75, 7.15, "e"), P("gondola", 4.75, 9.55, "e"),
          W("shelf", "n", 4.85), W("shelf", "n", 6.05)]})
add("bakery", "store", ["KKKKKRRR*5", "FFFFFFFF*5"], "FK KR", "sF", stock="restaurant", tags=["food"], most=7,
    rooms={"K": "f v k D q", "R": "r o*4",
           "F": [P("counter_plain", 3.0, 7.5, "n"), P("counter", 5.0, 7.5, "n"), P("chair", 5.0, 6.6, "n"),
                 W("shelf", "w", 8.5), W("shelf", "e", 8.5), W("bench", "e", 6.9)]})
add("water_station", "store", ["KKKKKTTT*5", "FFFFFFFF*5"], "FK FT", "sF", stock="store", most=5,
    rooms={"K": "f k u q*4", "T": "l k q",
           "F": [P("counter", 5.5, 8.3, "w"), P("chair", 6.5, 8.3, "e"), W("shelf", "w", 7.4), W("drum", "s", 1.3),
                 W("drum", "s", 2.3), W("drum", "e", 6.4)]})
# Three floors.
add("shophouse_3f", "store", ["RRRRRRRR*6", "FFFFFFFF*2", "SSSFFFFF*5", "FFFFFFFF*3"], "FR", "sF", tags=["food"],
    upper=["BBBBBBBB*5", "LLLLLLLL*3", "LLLLLSSS*5", "LLLLLLLL*3"], up_links="LB",
    upper2=["bbbbbbbb*5", "XXXXXXXX*11"], up2_links="Xb", rooms={"R": SHOP_R, "F": SHOP_F},
    up_rooms={"B": shop_home(), "L": [P("dining", 6.3, 6.6), W("bench", "n", 1.5), W("bench", "s", 4.05)]},
    up2_rooms={"b": shop_home([W("wardrobe", "n", 5.1)]),
               "X": [W("fridge", "w", 6.1), W("cupboard", "w", 7.2), W("stove", "w", 8.3), W("sink", "w", 9.3),
                     P("dining", 2.9, 11.5), W("sofa", "w", 14.05), W("tv", "e", 14.8), W("bench", "n", 6.3)]})
# 6. Public hall: an information desk facing the door, seats in rows before it, the way to the stairs and lifts clear.
def office_rooms(first, second, first_desks=2):
    """Two offices and the toilets behind the hall: `first` and `second` are their searchable pieces."""
    return {"O": workplace(1.75, 3.4) + workplace(4.25, 3.4) + [W(k, "n", x) for k, x in zip(first, (3.25, 1.5))],
            "o": workplace(8.2, 3.4) + [W(k, s_, x) for (k, s_, x) in zip(second, "nw", (7.05, 3.5))],
            "T": [W("toilet", "n", 10.7), W("toilet", "n", 12.05), W("sink", "e", 3.4)]}
hall_seats = [P("bench", x, z, "s") for z in (11.4, 12.8, 14.2) for x in (5.1, 6.9, 8.7)]
team = [P("desk", x, 10.7, "n") for x in (5.15, 6.15, 8.15)] + [P("desk", x, 11.3, "s") for x in (5.15, 6.15, 8.15)] \
    + [P("chair", x, 9.95, "n") for x in (5.15, 6.15, 8.15)] + [P("chair", x, 12.05, "s") for x in (5.15, 6.15, 8.15)] \
    + [P("dining", 5.4, 14.25), P("dining", 7.9, 14.25)]
add("office_3f", "store", ["OOOOOOooooTTTT*6", "IIIIIIIIIIIIII*2", "SSSIIIIIIIIIII*5", "IIIIIIIIIIIIII*3"], "IO Io IT",
    "sI eI", upper=["OOOOOOooooTTTT*6", "IIIIIIIIIIIIII*2", "IIIIIIIIIIISSS*5", "IIIIIIIIIIIIII*3"],
    up_links="IO Io IT", upper2=["OOOOOOooooTTTT*6", "IIIIIIIIIIIIII*10"], up2_links="IO Io IT", stock="office", most=10,
    rooms=dict(office_rooms(["shelf"], ["shelf"]), I=[P("counter_plain", 6.1, 9.15, "n"), P("counter_plain", 7.7, 9.15, "n"),
               P("chair", 6.1, 8.35, "n"), P("chair", 7.7, 8.35, "n"), W("board", "e", 8.35)] + hall_seats),
    up_rooms=dict(office_rooms(["cabinet", "shelf"], ["cabinet"]), I=team),
    up2_rooms=dict(office_rooms(["shelf"], ["shelf", "shelf"]), I=team))
# Warehouses.
# 4. Steel racks back to back in one row, floor stacks in two blocks, and a clear bay from the gate to the back.
add("warehouse", "warehouse", ["OOOOORRRRRRRRRRRRRRR*5", "rrrrrrrrrrrrrrrrrrrr*9"], "rO rR", "sr eR", most=8, rooms={
    "O": [W("cabinet", "n", 0.75), P("desk", 3.3, 2.35, "n"), P("chair", 3.3, 1.6, "n"), P("box", 1.3, 3.8)],
    "R": [W("rack", "n", 6.95), W("rack", "n", 9.35), W("rack", "n", 11.75)] + block((14.85, 16.05, 17.25), (1.15,)),
    "r": [P("rack", 3.5, 8.45, "e"), P("rack", 4.5, 8.45, "w"), P("rack", 3.5, 10.85, "e"), P("rack", 4.5, 10.85, "w")]
         + block((14.85, 16.05, 17.25), (7.15, 8.35)) + block((14.85, 16.05, 17.25), (11.25, 12.45)) + block((7.45,), (12.4,))
         + [P("drum", 18.8, z) for z in (7.3, 8.1)]})
add("warehouse2", "warehouse", ["OOOOOOORRRRRRRRRRRRRRRRRRRRR*7", "rrrrrrrrrrrrrrrrrrrrrrrrrrrr*13"], "rO rR", "sr eR wr",
    most=12, rooms={
    "O": [W("cabinet", "n", 1.1), W("cabinet", "n", 2.4)] + workplace(2.5, 3.6) + [W("bench", "w", 5.5)],
    "R": [W("rack", "n", x) for x in (8.6, 11.1, 13.6, 16.1)] + block((20.5, 21.7, 22.9, 24.1, 25.3), (1.15,))
         + block((8.5, 9.7, 10.9), (5.4,)) + block((20.5, 21.7, 22.9), (5.4,)),
    "r": [P("rack", 3.5, 10.4, "e"), P("rack", 4.5, 10.4, "w"), P("rack", 3.5, 12.9, "e"), P("rack", 4.5, 12.9, "w"),
          P("rack", 8.5, 10.4, "e"), P("rack", 9.5, 10.4, "w")]
         + block((20.5, 21.7, 22.9, 24.1), (9.15, 10.35)) + block((20.5, 21.7, 22.9, 24.1), (13.6, 14.8))
         + block((3.5, 4.7), (17.5,)) + block((8.5, 9.7), (17.5,)) + block((8.5, 9.7), (14.6, 15.8)) + [W("drum", "e", z) for z in (11.5, 12.5, 16.5)]})

# Public buildings.
def desks(x):
    """Two desks side by side in a 6 x 6 office whose door is south."""
    return workplace(x + 1.7, 2.4) + workplace(x + 4.3, 2.4) + [W("shelf", "w", 4.05), W("cabinet", "e", 4.05)]

add("city_hall", "civic", ["OOOOOOoooooorrrrrrTTTT*6", "IIIIIIIIIIIIIIIIIIIIII*4", "qqqqqqqqQQQQQQQQQQQQQQ*9"],
    "IO Io Ir IT Iq IQ", "sq sQ wI eI", most=12, rooms={
    "O": desks(0), "o": desks(6), "r": "r*4 c o*6", "T": "l*3 k*2 q", "I": "n*10 o*3 q",
    "q": [P("counter", 5.9, 16.4, "w"), P("chair", 6.6, 16.4, "e")] + workplace(2.1, 13.4) + workplace(5.7, 13.4)
         + [W("bench", "w", 16.4), W("bench", "n", 1.3)],
    "Q": [W("board", "w", 14.5), W("cupboard", "n", 9.3), W("shelf", "n", 20.8), P("table", 11.5, 14.5),
          P("chair", 10.5, 14.5, "w")]
         + [P("bench", x, z, "e") for x in (13.5, 17.5, 19.05, 20.5) for z in (12.2, 14.5, 16.8)]})
add("hospital", "hospital", ["WWWWWWWwwwwwwwPPPPPOOOOO*7", "IIIIIIIIIIIIIIIIIIIIIIII*4", "qqqqqqqqKKKKKKTTTToooooo*7"],
    "IW Iw IP IO Iq IK IT Io", "sq wI eI", stock="pharmacy", tags=["medical"], most=18, rooms={
    "W": "E*5 c*2 r h*3 o", "w": "E*5 c*2 r h*3 o", "P": "r*4 c*2 o*2",
    "O": workplace(20.6, 2.4) + workplace(22.4, 4.4) + [W("shelf", "w", 4.4), W("bench", "e", 1.6)],
    "I": "n*14 o*3 q",
    "q": [P("counter", 5.9, 15.4, "w"), P("chair", 6.6, 15.4, "e")] + workplace(2.1, 14.4) + workplace(4.4, 14.4)
         + [W("bench", "w", 16.4), W("bench", "n", 1.3)],
    "K": "f v k u D q o", "T": "l*3 k*2 q",
    "o": workplace(20.1, 14.4) + [W("cabinet", "w", 13.05), W("shelf", "w", 16.6), W("bed", "e", 16.2)]})
# 3. Nave with a centre aisle, pews in two blocks towards an open sanctuary; sacristy and store at its sides.
pews = [P("bench", x, z, "s") for z in (8.6, 10.1, 11.6, 13.1, 18.1, 19.6, 21.1, 22.6, 24.1)
        for x in (2.5, 4.3, 6.1, 9.9, 11.7, 13.5)]
add("parish_church", "church", ["OOOOAAAAAAAARRRR*5", "NNNNNNNNNNNNNNNN*22"], "NA= AO AR NO NR", "sN wN eN", most=7, rooms={
    "O": [W("cabinet", "n", 0.75), W("cupboard", "n", 2.1, table="church"), W("cabinet", "w", 3.4, table="church")],
    "R": [W("shelf", "n", 14.75), W("bench", "e", 2.6)],
    "A": [W("retablo", "n", 8.05), P("altar", 8.05, 2.9, "n", rug=1), P("lectern", 5.6, 3.8, "n"), W("chair", "n", 5.5), W("chair", "n", 10.6)],
    "N": pews})
add("fire_station", "civic", ["BBBBBKKKKKTTTT*5", "IIIIIIIIIIIIII*3", "VVVVVVVVVqqqqq*9"], "IB IK IT IV Iq", "sV sq wV",
    most=8, rooms={"B": "E E w c o", "K": "f v k u D q", "T": toilet_room(10, 4), "I": "n*5 o*3",
    "V": [W("toolbox", "n", 1.2), W("toolbox", "n", 7.8), W("shelf", "n", 6.5), W("drum", "e", 13.5), W("drum", "e", 14.5),
          P("pallet", 1.6, 15.5), P("pallet", 7.4, 15.5)],
    "q": workplace(11.5, 11.6) + workplace(11.5, 14.2) + [W("cabinet", "n", 12.9), W("bench", "e", 15.3)]})
add("jeepney_terminal", "civic", ["TTTTAAAAAAAAAAAAOOOO*4", "QQQQQQQQQQQQQQQQQQQQ*8"], "QT QA QO", "sQ wQ eQ", most=5,
    rooms={"T": toilet_room(0, 4), "A": "C r u h*3 n*3 o*2 q", "O": "c d h*2 o n",
           "Q": "n=*16 n*8 o*4 q*2 t h*2"})


# --- Hagdang Ulap, the mountain map ------------------------------------------------------------
# The native house (bale) and its granary (alang): one wooden room under a tall pyramid roof, posts at the corners.
add("bale", "house", ["EEEEEE*6"], "", "sE", most=2, rooms={"E": "E u v q t p*2 m"})
add("granary", "shed", ["EEEEE*5"], "", "sE", look="granary", most=1, rooms={
    "E": [W("cupboard", "n", 1.6, table="kitchen")]})
# A lodge: dining room, kitchen and store below, three rooms to let and a toilet above.
add("lodge", "apartment", ["LLLLLLLKKKKKK*2", "SSSLLLLKKKKKK*5", "LLLLLLLKKKKKK", "LLLLLLLTTTTTT*4", "LLLLLLLRRRRRR*3"],
    "LK LT LR", "sL eR", upper=["HHHHHHHBBBBBB*4", "HHHHHHHmmmmmm*4", "HHHHHHHbbbbbb*4", "HHHHHHHtttttt*3"],
    up_links="HB Hm Hb Ht", most=10, rooms={
    "L": "C D=*3 n*2 V", "K": "f v k u q o", "T": "l k q", "R": "r o*2 p*2"},
    up_rooms={"H": "n*2", "B": "E E w d", "m": "E w d h", "b": "E E w", "t": "l k q"})
# Open pavilions (see OPEN_GROUND in scripts/building_geometry.gd): posts for walls, the rails and the rest are drawn
# by scripts/open_decor.gd. The door only tells which way they face.
add("view_deck", "store", ["MMMMMMMMMMMM*9"], "", "sM", stock="store", most=3, rooms={
    "M": [P("bench", 2.5, 2.4, "s"), P("bench", 5.0, 2.4, "s"), P("bench", 2.5, 4.4, "s"),
          P("counter", 8.6, 6.0, "w"), P("chair", 9.6, 6.0, "e"), W("shelf", "e", 4.4), W("shelf", "e", 5.65),
          W("shelf", "e", 6.9), P("box", 10.4, 7.8)]})
add("trail_shed", "shed", ["EEEEEE*4"], "", "sE", most=1, rooms={
    "E": [P("bench", 2.0, 1.4, "s"), W("toolbox", "n", 4.6, table="cart"), P("drum", 4.6, 2.6)]})
add("town_hall", "civic", ["OOOOOOooooooTTTTTT*5", "IIIIIIIIIIIIIIIIII*2", "SSSIIIIIIIIIIIIIII*5",
    "IIIIIIIIIIIIIIIIII*3"], "IO Io IT", "sI eI", upper=["QQQQQQQQQQQQrrrrrr*5", "IIIIIIIIIIIIIIIIII*10"],
    up_links="IQ Ir", stock="office", most=10,
    rooms={"O": workplace(1.75, 2.4) + workplace(4.25, 2.4) + [W("shelf", "n", 3.25), W("cabinet", "w", 3.4)],
           "o": workplace(7.75, 2.4) + workplace(10.25, 2.4) + [W("shelf", "n", 9.25)], "T": "l*3 k*2 q",
           "I": [P("counter", 9.0, 10.5, "n"), P("counter_plain", 10.6, 10.5, "n"), P("chair", 9.0, 9.7, "n")]
                + [P("bench", x, z, "s") for z in (12.4,) for x in (4.6, 12.5, 14.6)]},
    up_rooms={"Q": [P("table", 6.0, 2.4), P("chair", 4.9, 2.4, "w"), P("chair", 7.1, 2.4, "e"), W("board", "n", 6.0),
                    W("cupboard", "w", 2.5)],
              "r": "r*3 c o*3",
              "I": [P("bench", x, z, "n") for z in (8.4, 10.0, 11.6) for x in (6.5, 9.0, 11.5)]})
add("ranger_station", "civic", ["BBBBBTTTTRRRR*4", "OOOOOOOOOOOOO*5"], "OB OT OR", "sO eO", stock="office", most=6,
    rooms={"B": "E E w", "T": "l k q", "R": "r x o*2 q",
           "O": workplace(2.4, 6.0) + [W("cabinet", "w", 7.5), W("board", "w", 5.6), W("shelf", "e", 5.6),
                                       P("table", 9.5, 6.4), P("chair", 10.7, 6.4, "e"), W("bench", "e", 8.0)]})
add("carving_workshop", "store", ["MMMMMMMMMMM*8"], "", "sM", stock="hardware", most=3, rooms={
    "M": [W("shelf", "w", 1.5, table="living"), W("toolbox", "w", 2.9, table="hardware"), P("table", 3.4, 2.4),
          P("chair", 3.4, 3.4, "s"), P("table", 6.6, 2.4), P("chair", 6.6, 3.4, "s"), W("shelf", "e", 1.5, table="living"),
          P("pallet", 9.4, 4.0), P("counter_plain", 7.6, 6.2, "n")]})
add("sawmill_shed", "warehouse", ["RRRRRRRRRRRRRRRR*10"], "", "sR", most=3, rooms={
    "R": [W("rack", "n", 3.0), W("toolbox", "w", 4.2, table="hardware"),
          P("table", 6.4, 5.0), P("table", 7.8, 5.0), P("pallet", 12.4, 2.0), P("pallet", 13.8, 2.0),
          P("pallet", 12.4, 3.4), P("pallet", 13.8, 3.4), P("drum", 14.5, 7.5), P("drum", 14.5, 8.5)]})
# The walls of the two workshops that have some, on the template facing south: [x0, z0, x1, z1].
TEMPLATES["carving_workshop"]["walls"] = [[0, 0, 11, 0], [0, 0, 0, 8], [11, 0, 11, 8]]
TEMPLATES["sawmill_shed"]["walls"] = [[0, 0, 16, 0], [0, 0, 0, 6]]

# --- camps -------------------------------------------------------------------------------------
# Survivor shelters on open land, placed by the converter's camps(). Kind "shed": no yard fence, no windows.
add("camp_hut", "shed", ["EEEEE*5"], "", "sE", look="camp_hut", most=1, rooms={"E": "E c o q t h"})
add("tarp_tent", "shed", ["EEEE*4"], "", "sE", look="tarp_tent", most=1, rooms={"E": "E x o"})
add("tarp_tent2", "shed", ["EEEEE*4"], "", "sE", look="tarp_tent", most=1, rooms={"E": "E*2 o q"})
# The forest of the mountain map (tools/banaue_extras.py): a camper's tent, a hunter's hut and two log cabins.
add("camp_tent", "shed", ["EEEE*4"], "", "sE", look="tarp_tent", most=1, rooms={
    "E": [W("bed", "w", 2.0, rug=1), W("toolbox", "e", 1.6, table="trunk")]})
add("hunter_hut", "shed", ["EEEEEE*5"], "", "sE", look="camp_hut", tags=["farm"], most=2, rooms={
    "E": [W("bed", "w", 2.0, rug=1), W("cupboard", "n", 3.6, table="kitchen"), W("toolbox", "e", 2.0, table="cart"),
          P("drum", 4.5, 3.6), P("box", 2.6, 3.6), P("chair", 3.4, 2.6, "s")]})
add("cabin", "house", ["BBBBEEEEE*6"], "BE", "sE", look="cabin", tags=["farm"], most=4, rooms={
    "B": "E w", "E": [W("stove", "n", 7.4), W("cupboard", "n", 5.6, table="kitchen"), W("shelf", "e", 2.4, table="living"),
                      P("table", 6.2, 3.6)]})
add("cabin_long", "house", ["BBBBBEEEEEE*7"], "BE", "sE", look="cabin", tags=["farm"], most=5, rooms={
    "B": "E w c", "E": "v k u t h*2 n x q"})


def hall(w, d):
    """A w x d warehouse (at least 6 x 6): one room and a front door. Racks in rows each side of a clear aisle from
    the door, pallet stacks in the places the racks leave, so the floor is not bare in the middle."""
    if w < 6 or d < 6:
        raise ValueError("a hall is at least 6 x 6, not %d x %d" % (w, d))
    across = len(range(2, w - 2, 4))
    want = sum(across for _ in range(2, d - 3, 6))  # as many searchable pieces as the rows of shelves it used to have
    want = min(want, 16)
    lo, hi = w // 2 - 1.3, w // 2 + 1.3  # the aisle
    xs = []
    x = 1.7
    while x + 1.2 <= lo:
        xs.append(x)
        x += 2.6
    x = w - 1.7
    while x - 1.2 >= hi:
        xs.append(x)
        x -= 2.6
    spots = [(x, z + 0.5) for z in range(1, d - 3, 3) for x in sorted(xs)]
    pieces = [{"pos": [round(x, 2), z], "kind": "rack", "table": "warehouse", "face": "n"} for x, z in spots[:want]]
    for x, z in spots[want:]:
        pieces += [{"pos": [round(x + i, 2), z], "kind": "pallet", "table": ""} for i in (-0.6, 0.6)]
    for i in range(want - len(spots)):  # too narrow for enough racks: shelves along the side walls
        side = "we"[i % 2]
        pieces.append({"pos": [1.5 if side == "w" else w - 1.5, 1.5 + i // 2 * 1.5], "kind": "shelf",
                       "table": "warehouse", "back": side})
    return {"kind": "warehouse", "look": "warehouse", "size": [w, d], "door_x": w // 2, "partition": None,
            "rooms": [{"rect": [0, 0, w, d], "type": "storage"}], "walls": [], "containers": pieces}


# --- passages ----------------------------------------------------------------------------------
# The map checker works on a 1 m grid and a body can be steered through a slot by a script. A thumb on a joystick
# needs more, so the passages are measured in metres against what really collides (scripts/container.gd).
PASS_WIDTH = 1.1  # m, the narrowest way to any door, stair, room or thing one uses (the player is 0.7 m wide)
WALL_HALF = 0.15  # walls are 0.3 m thick, centred on their line (scripts/chunk_builder.gd)
USED = SEARCHABLE + ("bed", "sink", "stove")
USE_REACH, SINK_REACH = 2.0, 1.5  # m from the body to the middle of a piece one uses, inside scripts/player.gd's
STEP_M = 0.1


def _solids(t, n):
    """The boxes that stop a body on storey n."""
    w, d = t["size"]
    floor = storeys_of(t)[n]
    doors = ([("s", t["door_x"])] if t["door_x"] >= 0 else []) + [(o["side"], o["at"]) for o in t.get("doors", [])]
    walls = list(floor.get("walls", []))
    if n == 0 and t.get("partition"):
        walls += v(t["partition"]["x"], 0, d, [t["partition"]["gap_z"]])
    for side, line, length in (("n", 0, w), ("s", d, w), ("w", 0, d), ("e", w, d)):
        gaps = {u for s_, at in doors if s_ == side and n == 0 for u in (at - 1, at)}
        walls += [[a, line, b, line] if side in "ns" else [line, a, line, b]
                  for a, b in _runs([u for u in range(length) if u not in gaps])]
    for st in t.get("stairs", []):
        if n not in (st["floor"], st["floor"] + 1):
            continue
        (x, z), (sw, sd) = st["at"], (3, 5) if st["dir"] in "ns" else (5, 3)
        edge = {"n": [x, z, x + sw, z], "s": [x, z + sd, x + sw, z + sd], "w": [x, z, x, z + sd],
                "e": [x + sw, z, x + sw, z + sd]}
        walls += [edge[k] for k in ("ew" if st["dir"] in "ns" else "ns")]
        walls.append(edge[st["dir"] if n == st["floor"] else {"n": "s", "s": "n", "e": "w", "w": "e"}[st["dir"]]])
    out = [(x0 - WALL_HALF, z0 - WALL_HALF, x1 + WALL_HALF, z1 + WALL_HALF) for x0, z0, x1, z1 in walls]
    return out + [_piece_box(ct) for ct in floor["containers"]]


def storeys_of(t):
    return [t] + t.get("floors", [])


def blocked_ways(t, width=PASS_WIDTH):
    """What a body `width` metres wide cannot get to from the front door: doors, stair ends, rooms and used pieces.
    Each entry is (storey, what)."""
    w, d = t["size"]
    r = width / 2
    i_ = lambda q: int(round((q + 1) / STEP_M))  # a metre of ground round the building
    nx, nz = i_(w + 1) + 1, i_(d + 1) + 1
    doors = ([("s", t["door_x"])] if t["door_x"] >= 0 else []) + [(o["side"], o["at"]) for o in t.get("doors", [])]
    out, climbed = [], True
    for n, floor in enumerate(storeys_of(t)):
        shut = bytearray(nx * nz)
        for x0, z0, x1, z1 in _solids(t, n):
            for i in range(max(0, i_(x0 - r)), min(nx, i_(x1 + r) + 1)):
                x = i * STEP_M - 1
                gx = max(x0 - x, 0.0, x - x1)
                if gx >= r - 1e-6:
                    continue
                gz = math.sqrt(r * r - gx * gx)
                lo, hi = math.floor((z0 - gz + 1) / STEP_M + 1e-6) + 1, math.ceil((z1 + gz + 1) / STEP_M - 1e-6)
                for k in range(max(0, lo), min(nz, hi)):
                    shut[i * nz + k] = 1
        starts = []
        ends = []  # (what, x, z): where one steps off each flight on this storey
        for st in t.get("stairs", []):
            if n not in (st["floor"], st["floor"] + 1):
                continue
            (x, z), (sw, sd) = st["at"], (3, 5) if st["dir"] in "ns" else (5, 3)
            ux, uz = STEP[st["dir"]]
            sign = -1 if n == st["floor"] else 1  # the foot below, the head above
            at = (x + sw / 2 + sign * ux * 3.1, z + sd / 2 + sign * uz * 3.1)
            (starts if n and n == st["floor"] + 1 else ends).append(at if n and n == st["floor"] + 1 else ("stairs", at))
        if n == 0:
            side, at = doors[0]
            starts = [{"n": (at, -0.8), "s": (at, d + 0.8), "w": (-0.8, at), "e": (w + 0.8, at)}[side]]
        seen = bytearray(nx * nz)
        todo = [i_(x) * nz + i_(z) for x, z in starts if climbed and not shut[i_(x) * nz + i_(z)]]
        for p_ in todo:
            seen[p_] = 1
        while todo:
            p_ = todo.pop()
            for q in (p_ + 1, p_ - 1, p_ + nz, p_ - nz):
                if 0 <= q < nx * nz and not seen[q] and not shut[q] and abs(q % nz - p_ % nz) <= 1:
                    seen[q] = 1
                    todo.append(q)

        walls_ = _solids(t, n)[:-len(floor["containers"]) or None]

        def sight(px, pz, x, z):
            """Inside the building, with no wall between: USE does not reach through one."""
            if not (0 < px < w and 0 < pz < d):
                return False
            return not any(a < px + (x - px) * s / 20 < c and b < pz + (z - pz) * s / 20 < e
                           for a, b, c, e in walls_ for s in range(21))

        def near(x, z, reach, used=False):
            return any(seen[i * nz + k] and (not used or sight(i * STEP_M - 1, k * STEP_M - 1, x, z))
                       for i in range(max(0, i_(x - reach)), min(nx, i_(x + reach) + 1))
                       for k in range(max(0, i_(z - reach)), min(nz, i_(z + reach) + 1))
                       if (i * STEP_M - 1 - x) ** 2 + (k * STEP_M - 1 - z) ** 2 <= reach * reach)

        if n and not (starts and any(seen)):
            out.append((n, "stairs"))
        for what, (x, z) in ends:
            if not near(x, z, 0.25):
                out.append((n, "stairs"))
        climbed = not any(e[0] == n for e in out) and climbed
        ways = [rd["at"] + [rd["axis"]] for rd in floor.get("room_doors", [])]
        if n == 0:
            ways += [[at, 0 if s_ == "n" else d, "h"] if s_ in "ns" else [0 if s_ == "w" else w, at, "v"]
                     for s_, at in doors]
        for x, z, axis in ways:
            i, k = (0, 0.6) if axis == "h" else (0.6, 0)
            if not (near(x - i, z - k, 0.45) and near(x + i, z + k, 0.45)):
                out.append((n, "door %d,%d" % (x, z)))
        for room in floor["rooms"]:
            x0, z0, rw, rd = room["rect"]
            if not any(seen[i * nz + k] for i in range(i_(x0 + 0.3), i_(x0 + rw - 0.3))
                       for k in range(i_(z0 + 0.3), i_(z0 + rd - 0.3))):
                out.append((n, "room %s %s" % (room["type"], room["rect"])))
        for ct in floor["containers"]:
            if ct["kind"] in USED:
                x0, z0, x1, z1 = _piece_box(ct)
                if not near((x0 + x1) / 2, (z0 + z1) / 2, SINK_REACH if ct["kind"] == "sink" else USE_REACH, True):
                    out.append((n, "%s %s" % (ct["kind"], ct["pos"])))
    return out


# --- finishing ---------------------------------------------------------------------------------
# Two more furniture arrangements of every home: the same pieces to search, stood along other walls, and plastic chairs
# in the second. One that would lose a needed piece or narrow a way is left out.
NO_ARRANGEMENT = []
# The narrow homes are drawn piece by piece, so their other arrangements are written out.
_FRONT = "f v k w u S V m p"  # the same three to search as one_front_room
OTHER_ROOMS = {("rowhouse_social", 2): {"X": "f v k w u S V m o"}, ("rowhouse_social", 3): {"X": _FRONT},
               ("duplex", 2): {"X": "f v k w u S V m o", "y": "f v k w u S V m o"}, ("duplex", 3): {"X": _FRONT, "y": _FRONT}}


def _arrangement(name, n, walls_first):
    """Adds "<name>_<n>", furnished along `walls_first`; True if it can be used."""
    recipe = dict(RECIPES[name], name="%s_%d" % (name, n), look=TEMPLATES[name]["look"])
    if (name, n) in OTHER_ROOMS:
        recipe["rooms"] = dict(recipe["rooms"], **OTHER_ROOMS[name, n])
    if n == 2:  # plastic chairs
        chairs = lambda rooms: rooms and {k: v if not isinstance(v, str) else " ".join(
            "m" + t[1:] if t == "h" or t.startswith("h*") else t for t in v.split()) for k, v in rooms.items()}
        recipe.update(rooms=chairs(recipe["rooms"]), up_rooms=chairs(recipe["up_rooms"]))
    marks = len(BAD), len(DROPPED), len(MOVED)
    PREFER[:] = walls_first
    add(**recipe)
    PREFER[:] = []
    made = recipe["name"]
    pieces = lambda t: [t["containers"]] + [f["containers"] for f in t.get("floors", [])]
    why = BAD[marks[0]:] or blocked_ways(TEMPLATES[made])
    if not why and any(pieces(TEMPLATES[made]) == pieces(t) for k, t in TEMPLATES.items()
                       if k != made and t["look"] == recipe["look"] and t["size"] == TEMPLATES[made]["size"]):
        why = "the same as another"
    if not why:
        return True
    del BAD[marks[0]:], DROPPED[marks[1]:], MOVED[marks[2]:]
    del TEMPLATES[made], RECIPES[made]
    NO_DOOR.pop(made, None)
    HOMES.remove(made)
    return False


for name in [h for h in HOMES if h in RECIPES]:
    for n, orders in ((2, ("esnw", "senw", "enws", "wsen")), (3, ("swen", "wnes", "nesw", "senw", "esnw"))):
        if not any(_arrangement(name, n, order) for order in orders):
            NO_ARRANGEMENT.append("%s_%d" % (name, n))

# Every home again with west and east swapped.
for name in HOMES:
    TEMPLATES[name + "_m"] = mirror(TEMPLATES[name])
if BAD:
    raise SystemExit("\n".join("%s: room %s cell %s: %s: %s" % b for b in BAD))


# --- showroom ----------------------------------------------------------------------------------

def write_showroom():
    shown = {"%s_%s" % (name, side): rotate(t, side) for name, t in TEMPLATES.items() for side in SIDES}
    shown["hall_20x16"] = hall(20, 16)
    columns = math.ceil(math.sqrt(len(shown)))
    large = [{"template": name, "x": (i % columns) * PLOT + 4, "z": (i // columns) * PLOT + 4}  # inside one chunk, so whole
             for i, name in enumerate(sorted(shown))]
    chunks = columns * PLOT // CHUNK + 1
    os.makedirs(OUT, exist_ok=True)
    with open(OUT + "/map.json", "w") as f:
        json.dump({"name": "showroom_suburb", "format": 1, "chunk_min": [0, 0], "chunk_max": [chunks - 1, chunks - 1],
                   "spawn_points": [[2, 2]], "large": large}, f, indent=1)
    with open(OUT + "/buildings.json", "w") as f:
        json.dump(shown, f, indent=1)
    print("ok", len(shown), "buildings in", OUT, "from", len({t["look"] for t in TEMPLATES.values()}), "types")


if __name__ == "__main__":
    write_showroom()

