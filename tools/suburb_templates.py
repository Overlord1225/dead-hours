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

def _cell_pos(p, w):
    """A container or pump. Its cell turns with the building (the cell, not the grid line), so it stays in a room."""
    x, z = p
    return [z, w - 1 - 2 * math.floor(x) + x]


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


TEMPLATES = {name: _off_walls(t) for name, t in CITY.items()}
T = TEMPLATES
# The sari-sari storeroom is 2 m deep, so no cell of it is off the wall in every facing: its two move into the store.
for ct, pos in zip([ct for ct in T["sari_sari"]["containers"] if ct["kind"] in ("cabinet", "fridge")],
                   ([3.5, 3.5], [5.5, 4.5])):
    ct["pos"] = pos
# Turned around, the wall between the duplex bedrooms takes one cell of a doorway and this bed stood in the other.
next(ct for ct in T["house_duplex"]["containers"] if ct["pos"] == [3.5, 2.5])["pos"] = [3.5, 1.5]
# A wardrobe on a whole meter turns to 1 m off its true place (see _cell_pos), which in the west facing closed the
# way past the bed. Half a meter along, it turns exactly.
for name in ("apartment_block", "house_bungalow"):
    for ct in T[name]["containers"]:
        if ct["kind"] == "wardrobe":
            ct["pos"][0] += 0.5


# --- new templates ----------------------------------------------------------------------------
def storey(rooms, walls=(), containers=()):
    return {"rooms": rooms, "walls": [list(s) for s in walls], "containers": list(containers)}


def with_floor(t, upper, stair_at, stair_dir="n"):
    t["floors"] = [upper]
    t["stairs"] = [{"at": stair_at, "dir": stair_dir, "floor": 0}]
    return t


T["house_s"] = tpl(
    "house", 6, 6, 3, [room(0, 0, 6, 3, "bedroom"), room(0, 3, 6, 3, "living")],
    h(3, 0, 6, [2]),
    [c("wardrobe", "bedroom", 1.5, 1.5), c("bed", "bed", 4.5, 1.5),
     c("fridge", "kitchen", 1.5, 4.5), c("cupboard", "living", 4.5, 4.5)])

T["house_m"] = tpl(
    "house", 6, 8, 3, [room(0, 0, 6, 4, "bedroom"), room(0, 4, 6, 4, "living")],
    h(4, 0, 6, [2]),
    [c("wardrobe", "bedroom", 1.5, 1.5), c("bed", "bed", 4.5, 1.5), c("fridge", "kitchen", 1.5, 5.5),
     c("stove", "", 4.5, 5.5), c("cupboard", "living", 1.5, 6.5)])

T["house_l"] = tpl(
    "house", 8, 10, 4,
    [room(0, 0, 4, 4, "bedroom"), room(4, 0, 4, 4, "bathroom"), room(0, 4, 8, 3, "kitchen"), room(0, 7, 8, 3, "living")],
    h(4, 0, 8, [1, 5]) + v(4, 0, 4) + h(7, 0, 8, [3]),
    [c("wardrobe", "bedroom", 1.5, 1.5), c("bed", "bed", 2.5, 2.5), c("cabinet", "bathroom", 6.5, 1.5),
     c("fridge", "kitchen", 1.5, 5.5), c("stove", "", 6.5, 5.5),
     c("cupboard", "living", 1.5, 8.5), c("cabinet", "living", 6.5, 8.5)])

# 9 m deep, the least that holds a flight.
T["house2_a"] = with_floor(
    tpl("house", 8, 9, 5, [room(0, 0, 8, 9, "living")],
        containers=[c("fridge", "kitchen", 6.5, 1.5), c("stove", "", 6.5, 3.5), c("cupboard", "living", 6.5, 5.5)]),
    storey([room(0, 0, 8, 9, "bedroom")],
           containers=[c("wardrobe", "bedroom", 6.5, 1.5), c("bed", "bed", 6.5, 5.5)]),
    [2, 2])

T["house2_b"] = with_floor(
    tpl("house", 10, 10, 7, [room(0, 0, 10, 10, "living")],
        containers=[c("fridge", "kitchen", 7.5, 1.5), c("stove", "", 8.5, 1.5), c("sink", "", 7.5, 4.5),
                    c("cupboard", "living", 8.5, 4.5)]),
    storey([room(0, 0, 7, 10, "bedroom"), room(7, 0, 3, 10, "bathroom")], v(7, 0, 10, [4]),
           [c("wardrobe", "bedroom", 1.5, 1.5), c("bed", "bed", 1.5, 8.5), c("cabinet", "bathroom", 8.5, 1.5),
            c("cabinet", "bathroom", 8.5, 8.5)]),
    [2, 2])

T["shophouse"] = with_floor(
    tpl("store", 8, 12, 4, [room(0, 0, 8, 12, "store")],
        containers=[c("shelf", "store", 6.5, 1.5), c("shelf", "store", 6.5, 3.5), c("shelf", "store", 6.5, 5.5),
                    c("shelf", "store", 6.5, 8.5), c("shelf", "store", 1.5, 8.5), c("fridge", "store", 1.5, 10.5)],
        tags=["food"]),
    storey([room(0, 0, 8, 9, "bedroom"), room(0, 9, 8, 3, "kitchen")], h(9, 0, 8, [3]),
           [c("wardrobe", "bedroom", 6.5, 1.5), c("bed", "bed", 6.5, 5.5), c("cupboard", "living", 1.5, 10.5),
            c("fridge", "kitchen", 6.5, 10.5)]),
    [2, 2])

T["clinic"] = with_floor(
    tpl("clinic", 14, 12, 4,
        [room(0, 0, 7, 12, "living"), room(7, 0, 7, 6, "ward"), room(7, 6, 7, 6, "storage")],
        v(7, 0, 12, [2, 8]) + h(6, 7, 14),
        [c("cabinet", "ward", 8.5, 1.5), c("cabinet", "pharmacy", 11.5, 1.5), c("bed", "bed", 11.5, 4.5),
         c("cabinet", "pharmacy", 11.5, 8.5), c("fridge", "pharmacy", 11.5, 10.5)], tags=["medical"]),
    storey([room(0, 0, 14, 9, "ward"), room(0, 9, 14, 3, "storage")], h(9, 0, 14, [7]),
           [c("bed", "bed", 8.5, 1.5), c("cabinet", "ward", 11.5, 1.5), c("bed", "bed", 8.5, 5.5),
            c("cabinet", "ward", 11.5, 5.5), c("shelf", "pharmacy", 1.5, 10.5), c("shelf", "ward", 11.5, 10.5)]),
    [2, 2])


def _classrooms(gaps):
    return ([room(0, 0, 12, 6, "classroom"), room(12, 0, 12, 6, "classroom"), room(0, 6, 24, 8, "hall")],
            h(6, 0, 24, gaps) + v(12, 0, 6),
            row("cupboard", "classroom", [1.5, 14.5], 1.5) + row("shelf", "classroom", [9.5, 21.5], 1.5) +
            [c("cabinet", "office", 21.5, 9.5)])


T["school2"] = with_floor(tpl("school", 24, 14, 14, *_classrooms([4, 18])), storey(*_classrooms([4, 18])),
                          [2, 9], "e")

T["waiting_shed"] = tpl("shed", 5, 3, 2, [room(0, 0, 5, 3, "hall")], containers=[c("shelf", "trunk", 3.5, 1.5)])

T["farmhouse"] = tpl(
    "farm", 12, 9, 6,
    [room(0, 0, 6, 4, "bedroom"), room(6, 0, 6, 4, "storage"), room(0, 4, 12, 5, "living")],
    h(4, 0, 12, [2, 8]) + v(6, 0, 4),
    [c("wardrobe", "bedroom", 1.5, 1.5), c("bed", "bed", 4.5, 1.5), c("shelf", "warehouse", 7.5, 1.5),
     c("toolbox", "garage", 10.5, 1.5), c("fridge", "kitchen", 1.5, 5.5), c("stove", "", 3.5, 5.5),
     c("cupboard", "living", 10.5, 5.5)], tags=["farm"])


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
