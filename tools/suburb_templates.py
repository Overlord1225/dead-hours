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
         "board": (1.8, 0.12), "drum": (0.6, 0.6), "altar": (1.4, 0.6)}
SEARCHABLE = ("fridge", "cupboard", "wardrobe", "cabinet", "toolbox", "shelf")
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
          "a": "altar"}
RUGGED = "SET"
# Kinds that have their back to a wall, always. In a home beds and shelves do too: elsewhere they stand in rows.
WALL_KINDS = ("fridge", "cupboard", "wardrobe", "cabinet", "toolbox", "stove", "sink", "toilet", "tv", "sofa", "board",
              "altar")
HOME_WALL_KINDS = WALL_KINDS + ("bed", "shelf")
SLIDE = 0.51  # how far a piece marked in a corner moves towards it, off the middle of its cell
FLUSH = 0.17  # from a corner's wall line to the side of the piece drawn against it
BAD = []  # (plan, room, cell, kind, what is wrong)
ESSENTIAL = {"bathroom": "toilet", "kitchen": "fridge", "bedroom": "bed"}  # every such room needs its mark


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
        self.veto = lambda out: False  # True if the pieces on this floor cut something off, in the whole building
        self.entries = entries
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
         "bench": "spread", "board": "north", "altar": "north"}
GROUP = {"fridge": "kitchen", "cupboard": "kitchen", "stove": "kitchen", "sink": "kitchen", "cabinet": "sleep",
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


def _furnish(room, wants, letter, stock, home, left, name):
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
            seat = seats[0] if kind == "chair" and seats else None
            anchor = seat if kind == "chair" else sofa if kind == "tv" else groups.get(GROUP.get(kind))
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
            if kind == "chair" and seats:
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
        return "f" not in wants.get(r[0], "").split(), z0, x0

    for letter, rect in sorted(rects.items(), key=kitchens_first):
        mine = [o for o in openings
                if (rect[o[0]] <= o[2] and o[2] + 2 <= rect[o[0]] + rect[o[0] + 2]
                    and o[1] in (rect[1 - o[0]], rect[1 - o[0]] + rect[3 - o[0]]))]
        inside = [(x, z) for x, z in flights if rect[0] <= x + 1 < rect[0] + rect[2] and rect[1] <= z < rect[1] + rect[3]]
        room = _Room(rect, all_walls, blocked, containers, mine, inside)
        room.keepout = leaves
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
        failed += ["container" for x, z in cells if not {(x + 1, z), (x - 1, z), (x, z + 1), (x, z - 1)} & seen]
        for rd_ in floor.get("room_doors", []):  # both sides of every door between rooms
            (x, z), (i, k) = rd_["at"], (0, 1) if rd_["axis"] == "h" else (1, 0)
            failed += ["room door" for c_ in ((x - i, z - k), (x + i, z + k)) if c_ not in seen]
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
LEAF_AT, LEAF_LONG, LEAF_HALF = 0.81, 1.7, 0.1  # the open leaf: off the middle of the gap, out from the wall, half thick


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
NO_DOOR = {}  # template -> the openings no leaf could swing from without hitting something
HOME_KINDS = ("house", "shack", "rowhouse", "apartment", "farm")


def add(name, kind, plan, links="", doors="", upper=None, up_links="", stock="store", tags=(), pumps=(), most=None,
        look=None, rooms=None, up_rooms=None, upper2=None, up2_links="", up2_rooms=None):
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
        def cuts(pieces):
            floor = shell if n == 0 else shell["floors"][n - 1]
            floor["containers"] = pieces
            return any(_cut_off(rotate(shell, side))[0] for side in SIDES)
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
            need = ESSENTIAL.get(ROOMS[letter])
            x0, z0, rw, rd = rect
            if need and not any(ct["kind"] == need and x0 <= ct["pos"][0] < x0 + rw and z0 <= ct["pos"][1] < z0 + rd
                                for ct in floor["containers"]):
                BAD.append((name, letter, (x0, z0), need, "the room has none"))
    left_open = add_room_doors(t)
    if left_open:
        NO_DOOR[name] = left_open
    TEMPLATES[name] = t
    if home:
        HOMES.append(name)


HOMES = []


# --- homes -------------------------------------------------------------------------------------
# The whole map is built from a small checked set: 8 homes and a hut (each also mirrored), 5 shops and a fuel station,
# 7 public buildings, 3 camp shelters and the hall. Exterior colours vary by building.
# Socialized and economic rowhouses, duplex, single detached (BP 220), townhouse, bungalow, two-storey house.
FLAT = "f v k u S V q t h*2 o n"  # the one front room of a small home: kitchen at one end, sofa and TV at the other
add("rowhouse_social", "rowhouse", ["BBBBTTT*4", "XXXXXXX*5"], "XB> XT>", "sX",
    rooms={"B": "E w o", "T": "l k q", "X": "f v k u S V t h*2 o"})
add("rowhouse_econ", "rowhouse", ["BBBBBTTT*4", "XXXXXXXX*5"], "XB XT", "sX",
    rooms={"B": "E w d h o*2", "T": "l k q", "X": FLAT})
add("duplex", "rowhouse", ["BBBBTTTtttbbbb*4", "XXXXXXXyyyyyyy*5"], "XB> XT> yt< yb<", "sX sy",
    rooms={"B": "E w o", "T": "l k q", "X": "f v k u t h*2 S V o", "b": "E w o", "t": "l k q",
           "y": "f v k u t h*2 S V o"})
add("single_econ", "house", ["BBBBBTTTbbbbb*4", "LLLLLLLKKKKKK*5"], "LB> LT Kb< LK>", "sL eK",
    rooms={"B": "E w c o", "T": "l k q", "b": "E w o*2", "K": "f v k u t h*2 q", "L": "S V t h n o"})
add("townhouse", "house", ["LLLLLLKKKKK*2", "SSSLLLKKKKK*5", "LLLLLLKKKKK", "LLLLLLTTTTT*4"], "LK> KT", "sL",
    upper=["HHHHHHBBBBB*4", "HHHHHHTTTTT*3", "HHHHHHbbbbb*2", "ddddddbbbbb*3"], up_links="HB> HT Hb Hd",
    rooms={"K": "f v k u t h*4 q o", "L": "S V t h n*2 o*2", "T": "l k q"},
    up_rooms={"B": "E w d h o", "b": "E w c o", "d": "E w d h o", "H": "n*2 o*3 t h*2", "T": "l k q"})
add("bungalow", "house", ["KKKKKKTTTTT*3", "KKKKKKbbbbb*2", "LLLLLLbbbbb*2", "LLLLLLBBBBB*3"], "LK KT Lb LB", "sL",
    rooms={"K": "f v k u t h*4 q o", "T": "k l q", "b": "E w d h o", "B": "E w d h o", "L": "S V t h*2 n o*2"})
add("nipa_hut", "house", ["EEEEEE*6"], "", "sE",
    rooms={"E": "E w u v k t h*2 n q"})
add("house_two", "house", ["LLLLLLLKKKKK*2", "SSSLLLLKKKKK*5", "LLLLLLLKKKKK", "LLLLLLLTTTTT*4"], "LK LT", "sL nK",
    upper=["HHHHHHHBBBBB*4", "HHHHHHHTTTTT*3", "HHHHHHHbbbbb*2", "dddddddbbbbb*3"], up_links="HB HT Hb Hd",
    rooms={"K": "f v k u t h*4 q o", "L": "S V t h*2 s n o*2", "T": "l k q"},
    up_rooms={"B": "E w d h o", "b": "E w o*2", "d": "E w d h o", "H": "n*2 o*3 t h*2", "T": "l k q"})
add("farmhouse", "farm", ["BBBBBRRRRRR*4", "LLLLLLKKKKK*5"], "LB> LK< KR", "sL eR", tags=["farm"],
    rooms={"B": "E w c o*2", "R": "r x o*5 q*3", "L": "S V t h*2 n", "K": "f v k u t h*4 q"})
# --- shops and food ----------------------------------------------------------------------------
add("sari_sari_house", "store", ["BBBBBTTT*4", "LLLLLLLL*4", "RRRFFFFF*5"], "LB LT LF FR", "sF eL",
    tags=["food"], most=8,
    rooms={"B": "E w d h o", "T": "l k q", "L": "c S V t h*2 o", "R": "r o*4 q", "F": "C r*2 h n o*3"})
add("carinderia", "store", ["KKKKKKTTT*5", "DDDDDDDDD*6"], "DK KT", "sD eD", stock="restaurant", tags=["food"],
    rooms={"K": "f v k u r q t o", "T": "l k q", "D": "C t= h*2 t= h*2 t= h*2 t= h*2 n*4 q"})
add("public_market", "market", ["OOOOORRRRRRRRRRRRTTTTT*5", "IIIIIIIIIIIIIIIIIIIIII*3", "MMMMMMMMMMMMMMMMMMMMMM*11"],
    "IO IR IT IM", "sM nO nR eM wM eI wI", stock="supermarket", tags=["food"], most=22,
    rooms={"O": "c r*2 d h o", "R": "r*5 c o*8 q*3", "T": "l*3 k*2 q", "I": "n*4 o*8 q*2",
           "M": "r=*12 C=*16 o=*10 o*10 n*6 q*3"})
add("pharmacy", "store", ["RRRRRTTT*4", "PPPPPPPP*7"], "PR PT", "sP", stock="pharmacy", tags=["medical"], most=7,
    rooms={"R": "r*2 o*4", "T": "l k q", "P": "C r=*2 r*3 h n*2 o*3"})
add("hardware_store", "store", ["RRRRRRRRRRRR*5", "FFFFFFFOOOOO*6"], "FR FO", "sF eR", stock="hardware",
    tags=["hardware"],
    rooms={"R": "r*6 x o=*6 o*6 q*3", "F": "C r*6 o=*4 o*4", "O": "c d h*2 o*2 n"})
add("shophouse", "store", ["RRRRRRRR*6", "FFFFFFFF*2", "SSSFFFFF*5", "FFFFFFFF*3"], "FR", "sF", tags=["food"],
    upper=["BBBBBBBB*5", "LLLLLLLL*11"], up_links="LB",
    rooms={"R": "r*6 o=*6 o*6 q*2", "F": "C r*3 o=*4 o*6 n*2 h"},
    up_rooms={"B": "w c w c E E o d h", "L": "f v k u t h*4 S V t h*2 n o*3 q"})
add("gas_station", "gas", ["FFFFFRRRR*6", "FFFFFTTTT*3"], "FR FT", "sF", stock="store", pumps=((2.5, 14.5), (6.5, 14.5)),
    most=8, rooms={"F": "C r*3 o*4 n h", "R": "r o*4 q*2", "T": "l k q"})

# --- schools and public buildings --------------------------------------------------------------
CLASS = "b u r d t= d=*9 h*10 n o"
add("school_2f", "school", ["CCCCCCCccccccc*7", "IIIIIIIIIIIIII*2", "SSSIIIIIIIIIII*5", "IIIIIIIIIIIIII*2",
    "OOOOOOOTTTTTTT*4"], "IC Ic IO IT", "sO eI",
    upper=["CCCCCCCccccccc*7", "IIIIIIIIIIIIII*9", "OOOOOOOTTTTTTT*4"], up_links="IC Ic IO IT", most=10,
    rooms={"C": CLASS, "c": CLASS, "I": "n=*6 n*10 o*2 q", "O": "c r d h*2 n o*2", "T": "l*3 k*2 q"},
    up_rooms={"C": CLASS, "c": CLASS, "I": "n*10 d*3 h*3 o*3", "O": "r d h*2 d h n o*2", "T": "l*3 k*2 q"})
add("health_station", "clinic", ["OOOOOPPPPPTTT*5", "IIIIIIIIIIIII*3", "qqqqqqWWWWWWW*5"], "IO IP IT Iq IW", "sq eI",
    stock="pharmacy", tags=["medical"], most=8,
    rooms={"O": "r d h*2 o", "P": "r*2 c C o", "T": "l k q", "I": "n*6 q", "q": "c d h*3 n*3", "W": "c r E*3 h*2 o"})
add("barangay_hall", "civic", ["OOOOOJJJJTTTT*5", "IIIIIIIIIIIII*3", "qqqqqQQQQQQQQ*6"], "IO IJ IT Iq IQ qQ", "sq eQ",
    most=7,
    rooms={"O": "r d h*2 o n", "J": "E l n", "T": "l*2 k q", "I": "n*5 o*2", "q": "C d h*2 n*2",
           "Q": "u r b t h*2 n=*8 n*6"})
add("covered_court", "civic", ["TTTTAAAAAAAAAAARRRR*4", "QQQQQQQQQQQQQQQQQQQ*16"], "QT QA QR", "sQ wQ eQ", most=4,
    rooms={"T": "l k q", "A": "u C h*3 o", "R": "r o*3 q", "Q": "u n*18 o*2 q*2"})
add("police_station", "police", ["JJJJTTTTZZZZOOO*5", "IIIIIIIIIIIIIII*3", "qqqqqqqoooooooo*5"], "IJ IT IZ IO Iq Io",
    "sq eI", tags=["police"], most=8,
    rooms={"J": "E l", "T": "l*2 k q", "Z": "r c o*3", "O": "c*2 d h o", "I": "n*5 q", "q": "c C d h*3 n*2",
           "o": "c d h*2 d h n o"})
add("chapel", "church", ["AAAAAAA*4", "NNNNNNN*9"], "NA", "sN", most=3,
    rooms={"A": "a u c h", "N": "n=*9 n*10 t"})


# --- the City's own ----------------------------------------------------------------------------
# Homes of the river banks and rooms to rent.
add("shack", "shack", ["EEEEE*5"], "", "sE", rooms={"E": "E v k w t h"})
add("boarding_house", "apartment", ["KKKKKKKBBBB*5", "HHHHHHHmmmm*2", "SSSHHHHmmmm*5", "HHHHHHHmmmm*2", "HHHHHHHTTTT*3"],
    "HK Hm KB> HT", "sH", upper=["bbbbbbbdddd*4", "HHHHHHHdddd*2", "HHHHHHHmmmm*8", "HHHHHHHtttt*3"],
    up_links="Hb Hd Hm Ht", most=10,
    rooms={"K": "f v k u t h*4 q o", "B": "E w d h", "m": "E w d h o", "T": "l k q", "H": "n*3 o*2"},
    up_rooms={"b": "E w d h o", "d": "E w o", "m": "E*2 w*2 d h o*2", "t": "l k q", "H": "n*4 o*3 t h*2"})

# Small shops.
add("convenience_store", "store", ["RRRRRRRTTT*4", "FFFFFFFFFF*8"], "FR FT", "sF", tags=["food"], most=9,
    rooms={"R": "r*3 o*4", "T": "l k q", "F": "C r=*8 c h o*2"})
add("bakery", "store", ["KKKKKRRR*5", "FFFFFFFF*5"], "FK KR", "sF", stock="restaurant", tags=["food"], most=7,
    rooms={"K": "f v k t h q", "R": "r o*4", "F": "C r*2 n h o"})
add("water_station", "store", ["KKKKKTTT*5", "FFFFFFFF*5"], "FK FT", "sF", stock="store", most=5,
    rooms={"K": "f k u q*4", "T": "l k q", "F": "C d h r n q*5 o*2"})
# Three floors.
add("shophouse_3f", "store", ["RRRRRRRR*6", "FFFFFFFF*2", "SSSFFFFF*5", "FFFFFFFF*3"], "FR", "sF", tags=["food"],
    upper=["BBBBBBBB*5", "LLLLLLLL*3", "LLLLLSSS*5", "LLLLLLLL*3"], up_links="LB",
    upper2=["bbbbbbbb*5", "XXXXXXXX*11"], up2_links="Xb",
    rooms={"R": "r*6 o=*6 o*6 q*2", "F": "C r*3 o=*4 o*6 n*2 h"},
    up_rooms={"B": "w c E E o d h", "L": "t h*2 n o*2"},
    up2_rooms={"b": "w c w E E o d h", "X": "f v k u t h*2 S V n o*3 q"})
add("office_3f", "store", ["OOOOOOooooTTTT*6", "IIIIIIIIIIIIII*2", "SSSIIIIIIIIIII*5", "IIIIIIIIIIIIII*3"], "IO Io IT",
    "sI eI", upper=["OOOOOOooooTTTT*6", "IIIIIIIIIIIIII*2", "IIIIIIIIIIISSS*5", "IIIIIIIIIIIIII*3"],
    up_links="IO Io IT", upper2=["OOOOOOooooTTTT*6", "IIIIIIIIIIIIII*10"], up2_links="IO Io IT", stock="office", most=10,
    rooms={"O": "r d h*2 d h o", "o": "r d h*2 o", "T": "l*2 k q", "I": "C h n*4 o*2 q"},
    up_rooms={"O": "d h d h d h c r", "o": "d h c o*2", "T": "l*2 k q", "I": "t h*4 n*2 o*2 q"},
    up2_rooms={"O": "d h d h r o", "o": "r*2 o*4", "T": "l*2 k q", "I": "d h d h t h*4 n*2 o*3 q"})
# Warehouses.
add("warehouse", "warehouse", ["OOOOORRRRRRRRRRRRRRR*5", "rrrrrrrrrrrrrrrrrrrr*9"], "rO rR", "sr eR", most=8,
    rooms={"O": "c d h o", "R": "r=*8 o=*10 o*8 q*3", "r": "r=*10 o=*24 o*14 q*4"})
add("warehouse2", "warehouse", ["OOOOOOORRRRRRRRRRRRRRRRRRRRR*7", "rrrrrrrrrrrrrrrrrrrrrrrrrrrr*13"], "rO rR", "sr eR wr",
    most=12, rooms={"O": "c c d h*2 o n", "R": "r=*14 o=*18 o*12 q*4", "r": "r=*24 o=*50 o*24 q*6"})

# Public buildings.
add("city_hall", "civic", ["OOOOOOoooooorrrrrrTTTT*6", "IIIIIIIIIIIIIIIIIIIIII*4", "qqqqqqqqQQQQQQQQQQQQQQ*9"],
    "IO Io Ir IT Iq IQ", "sq sQ wI eI", most=12,
    rooms={"O": "d h*2 d h c r n", "o": "d h d h c r o", "r": "r*4 c o*6", "T": "l*3 k*2 q", "I": "n*10 o*3 q",
           "q": "C d h d h n*4 o*2", "Q": "u r b t h*4 n=*16 n*8 o*2"})
add("hospital", "hospital", ["WWWWWWWwwwwwwwPPPPPOOOOO*7", "IIIIIIIIIIIIIIIIIIIIIIII*4", "qqqqqqqqKKKKKKTTTToooooo*7"],
    "IW Iw IP IO Iq IK IT Io", "sq wI eI", stock="pharmacy", tags=["medical"], most=18,
    rooms={"W": "E*5 c*2 r h*3 o", "w": "E*5 c*2 r h*3 o", "P": "r*4 c*2 C o*2", "O": "r d h*2 d h o n",
           "I": "n*14 o*3 q", "q": "C d h d h n*6 o", "K": "f v k u t h*4 q o", "T": "l*3 k*2 q",
           "o": "c d h*2 E r o"})
add("parish_church", "church", ["OOOOAAAAAAAARRRR*5", "NNNNNNNNNNNNNNNN*22"], "NA AO AR NO NR", "sN wN eN", most=7,
    rooms={"O": "c d h o", "A": "a u h*3 c", "R": "r o*4 q", "N": "n=*40 n*16 t*2 o*2"})
add("fire_station", "civic", ["BBBBBKKKKKTTTT*5", "IIIIIIIIIIIIII*3", "VVVVVVVVVqqqqq*9"], "IB IK IT IV Iq", "sV sq wV",
    most=8, rooms={"B": "E E w c o", "K": "f v k u t h*4 q", "T": "l*2 k q", "I": "n*5 o*3",
                   "V": "x x r o=*6 o*8 q*4", "q": "c d h*2 n o*2"})
add("jeepney_terminal", "civic", ["TTTTAAAAAAAAAAAAOOOO*4", "QQQQQQQQQQQQQQQQQQQQ*8"], "QT QA QO", "sQ wQ eQ", most=5,
    rooms={"T": "l*2 k q", "A": "C r u h*3 n*3 o*2 q", "O": "c d h*2 o n", "Q": "n=*16 n*8 o*4 q*2 t h*2"})


# --- camps -------------------------------------------------------------------------------------
# Survivor shelters on open land, placed by the converter's camps(). Kind "shed": no yard fence, no windows.
add("camp_hut", "shed", ["EEEEE*5"], "", "sE", look="camp_hut", most=1, rooms={"E": "E c o q t h"})
add("tarp_tent", "shed", ["EEEE*4"], "", "sE", look="tarp_tent", most=1, rooms={"E": "E x o"})
add("tarp_tent2", "shed", ["EEEEE*4"], "", "sE", look="tarp_tent", most=1, rooms={"E": "E*2 o q"})


# --- finishing ---------------------------------------------------------------------------------
# Every home again with west and east swapped.
for name in HOMES:
    TEMPLATES[name + "_m"] = mirror(TEMPLATES[name])
if BAD:
    raise SystemExit("\n".join("%s: room %s cell %s: %s: %s" % b for b in BAD))


def hall(w, d):
    """A w x d warehouse (at least 6 x 6): one room, a front door, shelves in rows."""
    if w < 6 or d < 6:
        raise ValueError("a hall is at least 6 x 6, not %d x %d" % (w, d))
    shelves = []
    for z in range(2, d - 3, 6):  # the rows stop short of the front door
        shelves += row("shelf", "warehouse", [x + 0.5 for x in range(2, w - 2, 4)], z + 0.5)
    for x in (2, w - 3):  # stacked boxes along the back wall
        shelves = shelves[:14] + [{"pos": [x + 0.5, 1.5], "kind": "box", "table": "", "back": "n"}] + shelves[14:]
    for z in range(4, d - 4, 3):  # crates along both side walls
        shelves.append({"pos": [1.5, z + 0.5], "kind": "box", "table": "", "back": "w"})
        shelves.append({"pos": [w - 2.5, z + 0.5], "kind": "box", "table": "", "back": "e"})
    stacks = [{"pos": [x + 0.5, z + 0.5], "kind": "box", "table": ""}  # crates between the rows, the middle left clear
              for z in range(5, d - 4, 3) if z % 6 != 2 for x in range(4, w - 4, 2) if abs(x - w // 2) > 1]
    return {"kind": "warehouse", "look": "warehouse", "size": [w, d], "door_x": w // 2, "partition": None,
            "rooms": [{"rect": [0, 0, w, d], "type": "storage"}], "walls": [], "containers": shelves[:18] + [c for c in shelves[18:] if c["kind"] == "box"] + stacks}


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

