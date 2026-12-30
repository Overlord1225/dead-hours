"""The building types of the suburb map: floor plans as 1 m text grids, parsed into rooms, walls, doors, stairs and
furniture. TEMPLATES, rotate() and hall() are what the converter uses. Run directly to write the showroom map
`build/showroom_suburb/` (every template in all four facings, and one hall), then check it:
  python tools/suburb_templates.py
  godot --headless --path . --script res://tools/check_map.gd -- showroom_suburb res://build
The template format is at the top of scripts/map_data.gd.

A plan is a list of rows, north first; "xxxx*3" stands for three rows. One character is 1 m, each letter is one
rectangular room (its use and furniture: ROOMS), and "S" is a 3 x 5 flight of stairs climbing north inside the room
left of or right of it. Walls stand where the letters change. `links` names the pairs of rooms that get a 2 m opening,
`doors` the outer doors as side + letter, the front one (on the south) first.

The engine's wall grid is one-sided, so a container's cell must not touch any wall. A piece against a wall keeps one
cell between and is only drawn and collides against the wall ("back", see scripts/container.gd)."""
import copy
import json
import math
import os

OUT = "build/showroom_suburb"
CHUNK = 32
PLOT = 80  # showroom spacing: the biggest building and the pumps in front of it fit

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
        out["containers"] = [dict(ct, pos=[_flip(ct["pos"][0], w), ct["pos"][1]],
                                  **{k: {"e": "w", "w": "e"}.get(ct[k], ct[k]) for k in ("back", "face") if k in ct})
                             for ct in part["containers"]]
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


# --- furniture ---------------------------------------------------------------------------------

# The footprint (width, depth) of each kind, its back at -z: SIZES in scripts/container.gd.
SIZES = {"fridge": (0.9, 0.8), "cupboard": (1.0, 0.6), "wardrobe": (1.0, 0.7), "cabinet": (0.8, 0.5),
         "toolbox": (0.9, 0.5), "shelf": (1.2, 0.5), "bed": (1.2, 2.0), "stove": (0.9, 0.7), "sink": (0.9, 0.5),
         "pump": (0.7, 0.6), "table": (1.4, 0.8), "sofa": (1.8, 0.8), "chair": (0.5, 0.5), "toilet": (0.5, 0.7),
         "tv": (1.2, 0.4), "counter": (1.6, 0.6), "desk": (1.0, 0.6), "bench": (1.8, 0.5)}
SEARCHABLE = ("fridge", "cupboard", "wardrobe", "cabinet", "toolbox", "shelf")
MAX_SEARCHABLE = 6  # in a home, so that bigger houses do not mean much more loot

# letter: (room type, furniture). "kind:table" against a wall, "@table" a table with two chairs, "*kind:table" rows
# over the middle of the room, "=kind:table" one in the middle.
ROOMS = {}


def _rooms(letters, kind, pieces):
    for letter in letters:
        ROOMS[letter] = (kind, pieces.split())


_rooms("L", "living", "sofa tv cupboard:living @ cabinet:living")
_rooms("K", "kitchen", "fridge:kitchen stove sink cupboard:kitchen @")
_rooms("X", "living", "fridge:kitchen stove sink sofa @ cupboard:living tv")  # sala and kitchen in one
_rooms("E", "living", "bed:bed cupboard:living stove @ sink")  # everything in one
_rooms("Bbdm", "bedroom", "bed:bed wardrobe:bedroom cabinet:bedroom chair")
_rooms("Tt", "bathroom", "toilet sink cabinet:bathroom")
_rooms("H", "hall", "sofa tv bench")
_rooms("I", "hall", "bench cabinet:office")  # a corridor or waiting room
_rooms("G", "garage", "toolbox:garage shelf:garage")
_rooms("Ff", "store", "counter fridge:* *shelf:*")
_rooms("P", "store", "counter shelf:* shelf:* cabinet:*")
_rooms("M", "stall", "*counter shelf:* shelf:*")
_rooms("D", "hall", "@ @ @ @ @ @")
_rooms("Rr", "storage", "shelf:warehouse toolbox:garage shelf:warehouse shelf:warehouse")
_rooms("Oo", "office", "desk chair cabinet:office shelf:office bench")
_rooms("q", "office", "counter chair cabinet:office bench")  # a front desk
_rooms("Cce", "classroom", "=desk:* cupboard:classroom shelf:classroom *desk")
_rooms("N", "nave", "*bench cupboard:church")
_rooms("A", "hall", "=counter cabinet:church chair chair")
_rooms("Ww", "ward", "bed:bed bed:bed bed:bed cabinet:ward cabinet:pharmacy chair")
_rooms("J", "cell", "bed:bed toilet sink")
_rooms("Z", "storage", "cabinet:police shelf:police cabinet:police")
_rooms("Q", "hall", "bench bench bench bench bench bench cabinet:classroom shelf:classroom")
_rooms("V", "garage", "shelf:garage toolbox:garage cabinet:office")  # a truck bay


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
    for pair in links.split():
        units = edges.get(frozenset(pair))
        if not units:
            raise ValueError("rooms %s do not touch in %s" % (pair, grid))
        if flight:  # not where the side of the flight stands
            fx, fz = flight
            units = [e for e in units if not (e[0] == 1 and e[1] in (fx, fx + 3) and fz <= e[2] < fz + 5)]
        lines = {}
        for axis, line, u in units:
            lines.setdefault((axis, line), []).append(u)
        axis, line, a, b = max(((axis, line, a, b) for (axis, line), us in lines.items() for a, b in _runs(us)),
                               key=lambda r: r[3] - r[2])
        openings.append((axis, line, (a + b) // 2 - 1))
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


def _box(kind, cell, back=None, face=None):
    """The ground rect the piece really covers, as scripts/container.gd places it."""
    w, d = SIZES[kind]
    side = back or face
    if side is None and kind == "bed":
        w, d = d, w
    if side in ("e", "w"):
        w, d = d, w
    x, z = cell[0] + 0.5, cell[1] + 0.5
    if back:
        push = 1.3 - SIZES[kind][1] / 2
        x, z = x + STEP[back][0] * push, z + STEP[back][1] * push
    return (x - w / 2, z - d / 2, x + w / 2, z + d / 2)


class _Room:
    """Furnishes one room of one floor."""

    def __init__(self, rect, walls, blocked, out, entries, flight):
        self.rect, self.walls, self.blocked, self.out = rect, walls, blocked, out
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
        self._walk_grid(entries, flight)

    def _walk_grid(self, entries, flight):
        """Points 0.25 m apart that a body fits on, and where one comes in: the walk test of scripts/map_checker.gd."""
        x0, z0, w, d = self.rect
        self.floor = {(i, k) for i in range(2, w * 4 - 1) for k in range(2, d * 4 - 1)}
        if flight:
            x, z = flight
            self.floor -= self._points((x, z, x + 3, z + 5), 0.3)
        ways = [(at + 1, line + off) if axis == 0 else (line + off, at + 1) for axis, line, at in entries
                for off in (-0.5, 0.5)]
        if flight:
            ways += [(flight[0] + 1.5, flight[1] - 0.5), (flight[0] + 1.5, flight[1] + 5.5)]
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

    def add(self, kind, table, cell, back=None, face=None, gap_cell=None):
        ct = {"pos": [cell[0] + 0.5, cell[1] + 0.5], "kind": kind, "table": table}
        if back:
            ct["back"] = back
        if face:
            ct["face"] = face
        self.out.append(ct)
        self.taken.append(_box(kind, cell, back, face))
        self.used.add(cell)
        self.used_cells.add(cell)
        if kind in SEARCHABLE:
            self.stored.append(cell)
        if gap_cell:
            self.used.add(gap_cell)

    def apart(self, cell):
        return min((abs(cell[0] - a) + abs(cell[1] - b) for a, b in self.used), default=99)

    def against_wall(self, kind, table):
        found = []
        x0, z0, w, d = self.rect
        for cell in self.cells:
            for order, side in enumerate("nwes"):
                beside = (cell[0] + STEP[side][0], cell[1] + STEP[side][1])
                if not (x0 <= beside[0] < x0 + w and z0 <= beside[1] < z0 + d) or not _wall_at(self.walls, beside, side):
                    continue
                if not self.free(_box(kind, cell, back=side), (cell, beside)):
                    continue
                found.append(((-min(self.apart(cell), 3), order, cell[1], cell[0]), cell, side, beside))
        for _, cell, side, beside in sorted(found):
            if self.walkable(_box(kind, cell, back=side), cell, kind in SEARCHABLE):
                self.add(kind, table, cell, back=side, gap_cell=beside)
                return True
        return False

    def middle(self, kind, table):
        x0, z0, w, d = self.rect
        for cell in sorted(self.cells, key=lambda c_: (abs(c_[0] + 0.5 - x0 - w / 2) + abs(c_[1] + 0.5 - z0 - d / 2), c_)):
            if self.free(_box(kind, cell), (cell,)) and self.walkable(_box(kind, cell), cell, kind in SEARCHABLE):
                self.add(kind, table, cell)
                return cell
        return None

    def table(self):
        cell = self.middle("table", "")
        if cell:
            for side, face in (((-1, 0), "w"), ((1, 0), "e")):
                seat = (cell[0] + side[0], cell[1] + side[1])
                if seat in self.cells and self.free(_box("chair", seat, face=face), (seat,), 0.0) \
                        and self.walkable(_box("chair", seat, face=face), seat, False):
                    self.add("chair", "", seat, face=face)

    def rows(self, kind, table, most):
        """Rows with an aisle down the middle and between rows."""
        x0, z0, w, d = self.rect
        step = {"bench": (3, 2), "desk": (2, 2), "shelf": (2, 3), "counter": (3, 3)}[kind]
        placed = 0
        for z in range(z0 + 1, z0 + d - 1, step[1]):
            for x in range(x0 + 1, x0 + w - 1, step[0]):
                if placed < most and (x, z) in self.cells and self.free(_box(kind, (x, z)), ((x, z),)) \
                        and self.walkable(_box(kind, (x, z)), (x, z), kind in SEARCHABLE):
                    self.add(kind, table, (x, z))
                    placed += 1
        return placed


def _storey(grid, links, doors, stair_at, stock, home, stock_left):
    """(floor dict, outer doors, stair position). `stock_left` is [searchable pieces still allowed]."""
    w, d = len(grid[0]), len(grid)
    rects, stair, owner = _letters(grid)
    walls, openings = _walls(grid, links, owner, stair or stair_at)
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
    flight = stair or stair_at
    if flight:
        x, z = flight
        blocked.update((i, k) for i in range(x - 1, x + 4) for k in range(z - 2, z + 7))
    all_walls = walls + [[0, 0, w, 0], [0, d, w, d], [0, 0, 0, d], [w, 0, w, d]]
    if flight:  # its sides
        x, z = flight
        all_walls += [[x, z, x, z + 5], [x + 3, z, x + 3, z + 5]]
    owner_of = owner
    if flight and owner_of is None:  # an upper floor: the room the flight comes up in
        owner_of = next(k for k, r in rects.items() if r[0] <= flight[0] + 1 < r[0] + r[2] and r[1] <= flight[1] < r[1] + r[3])
    containers = []
    for letter, rect in sorted(rects.items(), key=lambda r: (r[1][1], r[1][0])):
        mine = [o for o in openings
                if (rect[o[0]] <= o[2] and o[2] + 2 <= rect[o[0]] + rect[o[0] + 2]
                    and o[1] in (rect[1 - o[0]], rect[1 - o[0]] + rect[3 - o[0]]))]
        room = _Room(rect, all_walls, blocked, containers, mine, flight if flight and letter == owner_of else None)
        for piece in ROOMS[letter][1]:
            middle, many = piece[0] == "=", piece[0] == "*"
            kind, _, table = piece.lstrip("=*").partition(":")
            if kind == "@":
                room.table()
                continue
            table = stock if table == "*" else table
            searchable = kind in SEARCHABLE
            most = stock_left[0] if searchable else 99
            if most <= 0:
                continue
            if many:
                placed = room.rows(kind, table, most)
            elif middle:
                placed = int(room.middle(kind, table) is not None)
            else:
                placed = int(room.against_wall(kind, table))
                if not placed and searchable and home:
                    placed = int(room.middle(kind, table) is not None)
            if searchable:
                stock_left[0] -= placed
    part = {"rooms": [{"rect": rects[k], "type": ROOMS[k][0]} for k in sorted(rects)], "walls": walls,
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
        ends = []
        for st in t.get("stairs", []):
            x, z = st["at"]
            sw, sd = (3, 5) if st["dir"] in "ns" else (5, 3)
            edge = {"n": [x, z, x + sw, z], "s": [x, z + sd, x + sw, z + sd], "w": [x, z, x, z + sd],
                    "e": [x + sw, z, x + sw, z + sd]}
            walls += [edge[k] for k in ("ew" if st["dir"] in "ns" else "ns")]
            walls.append(edge[st["dir"] if n == 0 else {"n": "s", "s": "n", "e": "w", "w": "e"}[st["dir"]]])
            ux, uz = STEP[st["dir"]]
            mid = (x + sw // 2, z + sd // 2)
            reach = 3  # from the middle of the flight to the cell past an end
            ends.append(((mid[0] - ux * reach, mid[1] - uz * reach), (mid[0] + ux * reach, mid[1] + uz * reach)))
        solid = {(x, z0) if z0 == z1 else (x0, x) for x0, z0, x1, z1 in walls
                 for x in (range(x0, x1) if z0 == z1 else range(z0, z1))}
        cells = [tuple(math.floor(p) for p in ct["pos"]) for ct in floor["containers"]]
        solid |= set(cells)
        if n == 0:
            todo = [(x, z) for x in range(-1, w + 2) for z in (-1, d + 1)] \
                + [(x, z) for z in range(-1, d + 2) for x in (-1, w + 1)]
        else:
            todo = [ends[0][1]] if climbed else []
        seen = set(todo)
        while todo:
            x, z = todo.pop()
            for c_ in ((x + 1, z), (x - 1, z), (x, z + 1), (x, z - 1)):
                if -1 <= c_[0] <= w + 1 and -1 <= c_[1] <= d + 1 and c_ not in seen and c_ not in solid:
                    seen.add(c_)
                    todo.append(c_)
        if n == 0:
            climbed = bool(ends) and ends[0][0] in seen
            for side, at in doors:
                inside = {"n": (at, 1), "s": (at, d - 1), "w": (1, at), "e": (w - 1, at)}[side]
                if inside not in seen:
                    failed.append("door")
        failed += ["container" for x, z in cells if not {(x + 1, z), (x - 1, z), (x, z + 1), (x, z - 1)} & seen]
        for r in floor["rooms"]:
            x0, z0, rw, rd = r["rect"]
            inner = [(x, z) for x in range(x0, x0 + rw) for z in range(z0, z0 + rd) if (x, z) not in solid]
            if 2 * sum(c_ in seen for c_ in inner) < len(inner) or not inner:
                failed.append("room")
        total += len(seen)
    return failed, total


def _open_up(name, t):
    """Takes pieces out until everything can be reached whichever way the building is turned."""
    def score(t_):
        results = [_cut_off(rotate(t_, side)) for side in SIDES]
        return sum(len(f) for f, _ in results), -sum(n for _, n in results)

    best = score(t)
    while best[0]:
        trials = []
        for n, floor in enumerate([t] + t.get("floors", [])):
            for i in range(len(floor["containers"])):
                trial = copy.deepcopy(t)
                del (trial if n == 0 else trial["floors"][n - 1])["containers"][i]
                trials.append((score(trial), n, i, trial))
        if not trials or min(trials)[0] >= best:
            print("cannot open up", name, _cut_off(t)[0][:4])
            break
        best, _, _, t = min(trials)
    return t


TEMPLATES = {}
HOME_KINDS = ("house", "shack", "rowhouse", "apartment", "farm")


def add(name, kind, plan, links="", doors="", upper=None, up_links="", stock="store", tags=(), pumps=(), most=None,
        look=None):
    grid = _grid(plan)
    home = kind in HOME_KINDS
    left = [most or (MAX_SEARCHABLE if home else 14)]
    up = _grid(upper) if upper else None
    if up:
        _, stair, _ = _letters(grid)
        ground_left = [left[0] * 2 // 3 if home else left[0]]
        kept = left[0] - ground_left[0]
        part, outer, stair = _storey(grid, links, doors, None, stock, home, ground_left)
        top, _, _ = _storey(up, up_links, "", stair, stock, home, [kept + ground_left[0] if home else kept or left[0]])
    else:
        part, outer, stair = _storey(grid, links, doors, None, stock, home, left)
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
    TEMPLATES[name] = _open_up(name, t)


# --- homes -------------------------------------------------------------------------------------
# Socialized and economic rowhouses, duplex, single detached (BP 220), townhouse, bungalow, open market house.
add("rowhouse_social", "rowhouse", ["TTTBBBB*4", "XXXXXXX*6"], "XT XB", "sX")
add("rowhouse_social2", "rowhouse", ["BBBBBB*4", "XXXXXX*5", "TTTRRR*3"], "XB XT XR", "sR nB")
add("rowhouse_econ", "rowhouse", ["BBBBBTTT*5", "XXXXXXXX*7"], "XB XT", "sX")
add("rowhouse_econ2", "rowhouse", ["TTTKKKKK*4", "BBBBBBBB*4", "LLLLLLLL*5"], "LB BK KT", "sL nK")
_rooms("y", "living", "fridge:kitchen stove sink sofa @ cupboard:living tv")
add("duplex", "rowhouse", ["TTTBBBBbbbbttt*5", "XXXXXXXyyyyyyy*6"], "XT XB yb yt", "sX sy")
add("single_econ", "house", ["BBBBBTTTbbbbb*5", "LLLLLLLKKKKKK*6"], "LB LT Kb LK", "sL nB")
add("single_econ2", "house", ["BBBBBKKKKKK*5", "TTTLLLLLLLL*3", "bbbLLLLLLLL", "bbbLLLLLLLL*4"], "LB LK Lb LT", "sL")
add("single_econ3", "house", ["BBBBKKKKK*5", "LLLLLLTTT*3", "LLLLLLbbb*5"], "LB LK LT Lb", "sL")
add("townhouse", "house", ["LLLLLLKKKKK*2", "SSSLLLKKKKK*5", "LLLLLLTTTTT*4"], "LT LK", "sL",
    upper=["HHHHHHBBBBB*4", "HHHHHHTTTTT*3", "HHHHHHbbbbb*4"], up_links="HB HT Hb")
add("townhouse2", "house", ["LLLLLLKKKK*2", "SSSLLLKKKK*5", "LLLLLLKKKK", "LLLLLLTTTT*4"], "LK LT", "sL",
    upper=["HHHHHHBBBB*4", "HHHHHHbbbb*4", "HHHHHHTTTT*4"], up_links="HB Hb HT", look="townhouse")
add("bungalow", "house", ["BBBBBTTTbbbbbb*5", "HHHHHHHHHHHHHH*3", "LLLLLLKKKKdddd*6"], "HB HT Hb HL HK Hd LK", "sL eH")
add("bungalow2", "house", ["BBBBBKKKKKKK*5", "TTTTTLLLLLLL*4", "bbbbbLLLLLLL*5"], "LK KB LT Lb", "sL nK")
add("openmarket", "house", ["GGGGGBBBBBTTTbbbbb*6", "GGGGGHHHHHHHHHHHHH*3", "GGGGGLLLLLLKKKKmmm*7"],
    "HB HT Hb HL HK Km GH LK", "sL sG wG")
add("openmarket2", "house",
    ["GGGGGLLLLLLKKKKK*2", "GGGGGLLLSSSKKKKK*5", "GGGGGLLLLLLKKKKK", "TTTTTLLLLLLmmmmm*5"], "LG LK Lm LT", "sL wG",
    upper=["HHHHHHHHHHHBBBBB*5", "HHHHHHHHHHHbbbbb*4", "HHHHHHHHHHHttttt*4"], up_links="HB Hb Ht", look="openmarket")
add("nipa_hut", "house", ["EEEEEE*6"], "", "sE")
add("nipa_hut2", "house", ["EEEEEEEE*5", "EEEEEEEE"], "", "sE eE")
add("shack", "shack", ["EEEEE*5"], "", "sE")
add("shack2", "shack", ["EEEEEBBBB*6"], "EB", "sE")
add("house_two", "house", ["LLLLLLLKKKKK*2", "SSSLLLLKKKKK*5", "LLLLLLLKKKKK", "LLLLLLLTTTTT*4"], "LK LT", "sL nK",
    upper=["HHHHHHHBBBBB*4", "HHHHHHHbbbbb*4", "HHHHHHHTTTTT*4"], up_links="HB Hb HT")
add("farmhouse", "farm", ["BBBBBRRRRR*5", "LLLLLLLLLL*6"], "LB LR", "sL eR", tags=["farm"])
_rooms("z", "living", "fridge:kitchen stove sofa @ tv")
add("apartment_row", "apartment", ["BBBBBbbbbbddddd*5", "XXXXXyyyyyzzzzz*8"], "XB yb zd", "sX sy sz nB nb nd", most=9)
add("boarding_house", "apartment", ["BBBBbbbbdddd*5", "HHHHHHHHHHHH*3", "mmmmTTTTKKKK*5"], "HB Hb Hd Hm HT HK",
    "sK eH", most=8)
add("boarding_house2", "apartment",
    ["KKKKKKKBBBB*5", "HHHHHHHmmmm*2", "SSSHHHHmmmm*5", "HHHHHHHmmmm*2", "HHHHHHHTTTT*3"], "HK Hm mB HT", "sH",
    upper=["bbbbbbbdddd*5", "HHHHHHHmmmm*9", "HHHHHHHtttt*3"], up_links="Hb Hm md Ht", most=10,
    look="boarding_house")
# --- shops and food ----------------------------------------------------------------------------
add("sari_sari_house", "store", ["BBBBBTTT*4", "LLLLLLLL*5", "RRRFFFFF*5"], "LB LT LF FR", "sF wL", tags=["food"],
    most=8)
add("sari_sari", "store", ["RRRRR*3", "FFFFF*5"], "FR", "sF", tags=["food"], most=4)
add("carinderia", "store", ["KKKKKKTTT*5", "DDDDDDDDD*7"], "DK KT", "sD eD", stock="restaurant", tags=["food"])
add("market_stall", "market", ["MMMMMMM*5"], "", "sM nM", stock="supermarket", tags=["food"], most=4)
add("public_market", "market", ["OOOOORRRRRRRRRRRRTTTTT*5", "IIIIIIIIIIIIIIIIIIIIII*4", "MMMMMMMMMMMMMMMMMMMMMM*13"],
    "IO IR IT IM", "sM nO nR eM wM eI wI", stock="supermarket", tags=["food"], most=22)
add("convenience_store", "store", ["RRRRRRRTTT*4", "FFFFFFFFFF*8"], "FR FT", "sF", tags=["food"])
add("fast_food", "store", ["KKKKKKKRRRRTTTT*6", "DDDDDDDDDDDDDDD*9"], "DK KR DT", "sD eD wD", stock="restaurant",
    tags=["food"])
add("bakery", "store", ["KKKKKRRR*5", "FFFFFFFF*5"], "FK KR", "sF", stock="restaurant", tags=["food"], most=7)
add("water_station", "store", ["KKKKKTTT*5", "FFFFFFFF*5"], "FK FT", "sF", stock="store", most=5)
add("pharmacy", "store", ["RRRRRTTT*4", "PPPPPPPP*7"], "PR PT", "sP", stock="pharmacy", tags=["medical"], most=7)
add("hardware_store", "store", ["RRRRRRRRRRRR*6", "FFFFFFFOOOOO*7"], "FR FO", "sF eR", stock="hardware",
    tags=["hardware"])
add("shophouse", "store", ["RRRRRRRR*6", "FFFFFFFF*2", "SSSFFFFF*5", "FFFFFFFF*3"], "FR", "sF", tags=["food"],
    upper=["BBBBbbbb*5", "LLLLLLLL*11"], up_links="LB Lb")
add("gas_station", "gas", ["FFFFFRRRR*6", "FFFFFTTTT*3"], "FR FT", "sF", stock="store", pumps=((2.5, 14.5), (6.5, 14.5)),
    most=8)
add("gas_station_big", "gas", ["OOOOORRRRRTTTT*5", "FFFFFFFFFFFFFF*8"], "FO FR FT", "sF", stock="store",
    pumps=((2.5, 18.5), (6.5, 18.5), (10.5, 18.5)))
add("mall", "mall", ["FFFFFFFPPPPPPPfffffffMMMMMMM*9", "IIIIIIIIIIIIIIIIIIIIIIIIIIII*5", "DDDDDDDDDDKKKKKRRRRRRRRRTTTT*8"],
    "IF IP If IM ID DK IT IR", "sD sR nF nf nM wI eI", stock="supermarket", tags=["food"], most=30)

# --- schools and public buildings --------------------------------------------------------------
add("classroom_block", "school", ["CCCCCCCccccccceeeeeeeTTT*7", "IIIIIIIIIIIIIIIIIIIIIIII*3"], "IC Ic Ie IT",
    "sI wI eI", most=8)
add("school_2f", "school", ["CCCCCCCccccccc*7", "IIIIIIIIIIIIII*2", "SSSIIIIIIIIIII*5", "IIIIIIIIIIIIII*2",
    "OOOOOOOTTTTTTT*4"], "IC Ic IO IT", "sO eI",
    upper=["CCCCCCCccccccc*7", "IIIIIIIIIIIIII*9", "OOOOOOOTTTTTTT*4"], up_links="IC Ic IO IT", most=10)
add("day_care", "school", ["CCCCCCCCTTT*5", "CCCCCCCCOOO*4"], "CT CO", "sC", most=4)
add("health_station", "clinic", ["OOOOOPPPPPTTT*5", "IIIIIIIIIIIII*3", "qqqqqqWWWWWWW*6"], "IO IP IT Iq IW", "sq eI",
    stock="pharmacy", tags=["medical"], most=8)
add("hospital", "hospital", ["WWWWWWWwwwwwwwPPPPPOOOOO*7", "IIIIIIIIIIIIIIIIIIIIIIII*4", "qqqqqqqqKKKKKKTTTToooooo*7"],
    "IW Iw IP IO Iq IK IT Io", "sq wI eI", stock="pharmacy", tags=["medical"], most=18)
add("barangay_hall", "civic", ["OOOOOJJJJTTTT*5", "IIIIIIIIIIIII*3", "qqqqqQQQQQQQQ*7"], "IO IJ IT Iq IQ qQ", "sq eQ",
    most=7)
add("covered_court", "civic", ["TTTTAAAAAAAAAAARRRR*4", "QQQQQQQQQQQQQQQQQQQ*16"], "QT QA QR", "sQ wQ eQ", most=4)
add("police_station", "police", ["JJJJTTTTZZZZOOO*5", "IIIIIIIIIIIIIII*3", "qqqqqqqoooooooo*6"], "IJ IT IZ IO Iq Io", "sq eI", tags=["police"],
    most=8)
add("police_station2", "police",
    ["JJJJTTTTZZZZ*5", "IIIIIIIIIIII*2", "SSSIIIIIIIII*5", "IIIIIIIIIIII*2", "qqqqqqqqqqqq*5"], "IJ IT IZ Iq", "sq",
    upper=["OOOOOOoooooo*5", "IIIIIIIIIIII*9", "BBBBBBbbbbbb*5"], up_links="IO Io IB Ib", tags=["police"], most=10,
    look="police_station")
add("evacuation_center", "civic",
    ["KKKKKKTTTTTTOOOO*5", "IIIIIIIIIIIIIIII*2", "SSSIIIIIIIIIIIII*5", "IIIIIIIIIIIIIIII*2", "QQQQQQQQQQQQQQQQ*8"],
    "IK IT IO IQ", "sQ eQ wQ",
    upper=["WWWWWWWWwwwwwwww*5", "IIIIIIIIIIIIIIII*9", "BBBBBBBBbbbbbbbb*8"], up_links="IW Iw IB Ib", most=10)
add("chapel", "church", ["AAAAAAA*4", "NNNNNNN*9"], "NA", "sN", most=3)
add("parish_church", "church", ["OOOOAAAAAAAARRRR*5", "NNNNNNNNNNNNNNNN*22"],
    "NA AO AR NO NR", "sN wN eN", most=7)
add("grain_warehouse", "warehouse", ["OOOOORRRRRRRRRRRRRR*5", "rrrrrrrrrrrrrrrrrrr*9"], "rO rR", "sr eR", most=8)
add("municipal_hall", "civic", ["OOOOOOoooooorrrrrrTTTT*6",
                                "IIIIIIIIIIIIIIIIIIIIII*4", "qqqqqqqqQQQQQQQQQQQQQQ*9"],
    "IO Io Ir IT Iq IQ", "sq sQ wI eI",
    most=12)
add("fire_station", "civic", ["BBBBBKKKKKTTTT*5", "IIIIIIIIIIIIII*3", "VVVVVVVVVqqqqq*9"], "IB IK IT IV Iq", "sV sq wV",
    most=8)


# --- finishing ---------------------------------------------------------------------------------
# Every home again with west and east swapped.
for name in list(TEMPLATES):
    if TEMPLATES[name]["kind"] in HOME_KINDS:
        TEMPLATES[name + "_m"] = mirror(TEMPLATES[name])


def hall(w, d):
    """A w x d warehouse (at least 6 x 6): one room, a front door, shelves in rows."""
    if w < 6 or d < 6:
        raise ValueError("a hall is at least 6 x 6, not %d x %d" % (w, d))
    shelves = []
    for z in range(2, d - 3, 6):  # the rows stop short of the front door
        shelves += row("shelf", "warehouse", [x + 0.5 for x in range(2, w - 2, 4)], z + 0.5)
    return {"kind": "warehouse", "look": "warehouse", "size": [w, d], "door_x": w // 2, "partition": None,
            "rooms": [{"rect": [0, 0, w, d], "type": "storage"}], "walls": [], "containers": shelves[:16]}


# --- showroom ----------------------------------------------------------------------------------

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
    print("ok", len(shown), "buildings in", OUT, "from", len({t["look"] for t in TEMPLATES.values()}), "types")


if __name__ == "__main__":
    write_showroom()

