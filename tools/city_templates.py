"""Building templates for the City (Phase 5.5). Imported by the City author script (5.6) and run directly
to write the showroom map `maps/templates/` (one building per chunk) used to review and test them.
Usage: python tools/city_templates.py   (from the project root)

Constraints of the engine: every door is 2 m wide. A template has one in the +z wall (door_x - 1 .. door_x + 1)
and optionally more in `doors` ({side: n/s/w/e, at: offset of the gap middle along that wall}); interior walls
are axis-aligned lines in `walls`; a doorway is a 2 m gap. An ordinary building stays inside one 32 m chunk; one
that crosses chunks is listed in map.json `large` ([{template, x, z}], see scripts/map_data.gd).
Container tables are the keys of ItemDB.LOOT (or ""
for stoves and sinks, "bed" for beds); template tags are keys of ItemDB.TAG_LOOT."""
import json, os

from suburb_templates import add_room_doors

OUT = "maps/templates"
CHUNK, ROAD = 32, 6


def room(x, z, w, d, t):
    return {"rect": [x, z, w, d], "type": t}


def h(z, x0, x1, gaps=()):
    """Interior wall along z from x0 to x1 with 2 m doorways starting at each x in gaps."""
    pts = [x0]
    for g in sorted(gaps):
        pts += [g, g + 2]
    pts.append(x1)
    return [[pts[i], z, pts[i + 1], z] for i in range(0, len(pts), 2) if pts[i + 1] > pts[i]]


def v(x, z0, z1, gaps=()):
    pts = [z0]
    for g in sorted(gaps):
        pts += [g, g + 2]
    pts.append(z1)
    return [[x, pts[i], x, pts[i + 1]] for i in range(0, len(pts), 2) if pts[i + 1] > pts[i]]


def c(kind, table, x, z):
    return {"pos": [x, z], "kind": kind, "table": table}


def row(kind, table, xs, z):
    return [c(kind, table, x, z) for x in xs]


def tpl(kind, w, d, door_x, rooms, walls=(), containers=(), tags=(), pumps=()):
    t = {"kind": kind, "size": [w, d], "door_x": door_x, "partition": None,
         "rooms": rooms, "walls": [list(s) for s in walls], "containers": list(containers)}
    if pumps:
        t["pumps"] = [list(p) for p in pumps]  # fuel pumps on the forecourt, in front of the door (z beyond the building depth)
    if tags:
        t["tags"] = list(tags)  # loot tags (ItemDB.TAG_LOOT): extra items for every container in the building
    return t


T = {}

# --- informal housing -------------------------------------------------------------------------
T["shack_a"] = tpl("shack", 5, 5, 2, [room(0, 0, 5, 5, "living")],
                   containers=[c("cupboard", "living", 1.5, 1.0), c("bed", "bed", 3.5, 1.0)])
T["shack_b"] = tpl("shack", 6, 4, 3, [room(0, 0, 6, 4, "kitchen")],
                   containers=[c("fridge", "kitchen", 1.5, 1.0), c("stove", "", 3.5, 1.0)])

# --- houses -----------------------------------------------------------------------------------
T["house_concrete"] = tpl(
    "house", 10, 8, 5,
    [room(0, 0, 5, 4, "bedroom"), room(5, 0, 5, 4, "kitchen"), room(0, 4, 10, 4, "living")],
    h(4, 0, 10, [2, 6]) + v(5, 0, 4),
    [c("wardrobe", "bedroom", 1.5, 1.0), c("bed", "bed", 3.5, 2.5),
     c("fridge", "kitchen", 6.5, 1.0), c("stove", "", 8.5, 1.0), c("cupboard", "living", 1.5, 5.0)])

T["rowhouse"] = tpl(
    "rowhouse", 5, 12, 2,
    [room(0, 0, 5, 4, "bedroom"), room(0, 4, 5, 4, "kitchen"), room(0, 8, 5, 4, "living")],
    h(4, 0, 5, [1]) + h(8, 0, 5, [1]),
    [c("wardrobe", "bedroom", 1.5, 1.0), c("bed", "bed", 3.5, 3.0),
     c("fridge", "kitchen", 1.5, 5.0), c("sink", "", 3.5, 5.0), c("cupboard", "living", 1.5, 9.0)])

# --- shops and market -------------------------------------------------------------------------
T["sari_sari"] = tpl(
    "store", 7, 6, 3, [room(0, 0, 7, 2, "storage"), room(0, 2, 7, 4, "store")],
    h(2, 0, 7, [3]),
    [c("shelf", "store", 1.5, 3.0), c("shelf", "store", 5.5, 3.0), c("cabinet", "store", 1.0, 1.0),
     c("fridge", "store", 5.5, 1.0)], tags=["food"])

T["market_stalls"] = tpl(
    "market", 24, 9, 12, [room(0, 0, 6, 5, "stall"), room(6, 0, 6, 5, "stall"), room(12, 0, 6, 5, "stall"),
                          room(18, 0, 6, 5, "stall"), room(0, 5, 24, 4, "hall")],
    v(6, 0, 5) + v(12, 0, 5) + v(18, 0, 5),
    row("shelf", "store", [2.0, 4.0, 8.0, 10.0, 14.0, 16.0, 20.0, 22.0], 1.0), tags=["food"])

T["grocery"] = tpl(
    "store", 20, 14, 10, [room(0, 0, 20, 4, "storage"), room(0, 4, 20, 10, "store")],
    h(4, 0, 20, [9]),
    row("shelf", "store", [2.0, 4.0, 6.0, 14.0, 16.0, 18.0], 1.0) +
    row("shelf", "store", [3.5, 5.5, 7.5, 12.5, 14.5, 16.5], 7.0) +
    [c("fridge", "kitchen", 18.5, 5.5), c("fridge", "kitchen", 1.5, 5.5)], tags=["food"])

T["shop_generic"] = tpl(
    "store", 12, 10, 6, [room(0, 0, 12, 3, "storage"), room(0, 3, 12, 7, "store")],
    h(3, 0, 12, [5]),
    row("shelf", "store", [2.0, 4.0, 8.0, 10.0], 1.0) + row("shelf", "store", [2.5, 4.5, 8.5], 6.0))

T["gas_station"] = tpl(
    "gas", 12, 8, 6, [room(0, 0, 12, 3, "garage"), room(0, 3, 12, 5, "store")],
    h(3, 0, 12, [5]),
    [c("toolbox", "garage", 2.0, 1.0), c("shelf", "garage", 4.0, 1.0), c("shelf", "garage", 9.0, 1.0),
     c("shelf", "store", 2.0, 4.0), c("shelf", "store", 4.0, 4.0), c("fridge", "kitchen", 10.5, 4.5)],
    pumps=[[2.5, 12.5], [9.5, 12.5]])

# --- apartment --------------------------------------------------------------------------------
T["apartment_block"] = tpl(
    "apartment", 16, 14, 8,
    [room(0, 0, 4, 5, "kitchen"), room(4, 0, 4, 5, "bedroom"), room(8, 0, 4, 5, "living"),
     room(12, 0, 4, 5, "bedroom"), room(0, 5, 16, 9, "hall")],
    h(5, 0, 16, [1, 5, 9, 13]) + v(4, 0, 5) + v(8, 0, 5) + v(12, 0, 5),
    [c("fridge", "kitchen", 1.0, 1.0), c("stove", "", 2.5, 1.0),
     c("wardrobe", "bedroom", 5.0, 1.0), c("bed", "bed", 6.5, 3.5),
     c("cupboard", "living", 9.5, 1.0), c("cupboard", "living", 11.0, 3.5),
     c("wardrobe", "bedroom", 13.0, 1.0), c("bed", "bed", 14.5, 3.5),
     c("cabinet", "living", 1.5, 7.0), c("cabinet", "living", 14.5, 7.0)])

# --- civic and large buildings ----------------------------------------------------------------
T["church"] = tpl(
    "church", 14, 22, 7, [room(0, 0, 4, 5, "storage"), room(4, 0, 10, 5, "office"), room(0, 5, 14, 17, "nave")],
    h(5, 0, 14, [6]) + v(4, 0, 5, [2]),
    [c("cabinet", "church", 1.5, 1.0), c("wardrobe", "church", 6.0, 1.0), c("cupboard", "church", 11.0, 1.0),
     c("cupboard", "church", 1.5, 7.0), c("cupboard", "church", 12.5, 7.0)])

T["school"] = tpl(
    "school", 28, 12, 14,
    [room(0, 0, 7, 6, "classroom"), room(7, 0, 7, 6, "classroom"), room(14, 0, 7, 6, "classroom"),
     room(21, 0, 7, 6, "classroom"), room(0, 6, 28, 6, "hall")],
    h(6, 0, 28, [2, 9, 16, 23]) + v(7, 0, 6) + v(14, 0, 6) + v(21, 0, 6),
    row("cupboard", "classroom", [1.5, 8.5, 15.5, 22.5], 1.0) + row("shelf", "classroom", [5.0, 12.0, 19.0, 26.0], 1.0) +
    row("cabinet", "office", [2.0, 25.0], 8.0))

T["hospital"] = tpl(
    "hospital", 28, 20, 14,
    [room(0, 0, 7, 8, "ward"), room(7, 0, 7, 8, "ward"), room(14, 0, 7, 8, "ward"), room(21, 0, 7, 8, "ward"),
     room(0, 8, 28, 4, "hall"), room(0, 12, 9, 8, "storage"), room(9, 12, 10, 8, "hall"), room(19, 12, 9, 8, "storage")],
    h(8, 0, 28, [2, 9, 16, 23]) + v(7, 0, 8) + v(14, 0, 8) + v(21, 0, 8) +
    h(12, 0, 9, [3]) + h(12, 19, 28, [22]) + v(9, 12, 20) + v(19, 12, 20),
    [c("cabinet", "ward", 1.5, 1.0), c("bed", "bed", 4.0, 5.0),
     c("cabinet", "ward", 8.5, 1.0), c("bed", "bed", 11.0, 5.0),
     c("cabinet", "ward", 15.5, 1.0), c("bed", "bed", 18.0, 5.0),
     c("cabinet", "ward", 22.5, 1.0), c("bed", "bed", 25.0, 5.0)] +
    row("cabinet", "ward", [1.5, 3.5, 5.5, 7.5], 13.0) + row("fridge", "ward", [1.5], 18.5) +
    # The middle shelf stands further in: at 13.0 it closed the doorway.
    [c("shelf", "ward", 21.0, 13.0), c("shelf", "ward", 23.0, 15.0), c("shelf", "ward", 25.0, 13.0),
     c("toolbox", "garage", 26.0, 18.0)], tags=["medical"])

T["police_station"] = tpl(
    "police", 18, 14, 9,
    [room(0, 0, 6, 5, "cell"), room(6, 0, 6, 5, "storage"), room(12, 0, 6, 5, "cell"), room(0, 5, 18, 9, "office")],
    h(5, 0, 18, [2, 8, 14]) + v(6, 0, 5) + v(12, 0, 5),
    [c("bed", "bed", 3.0, 1.5), c("sink", "", 4.5, 3.5),
     c("wardrobe", "police", 7.0, 1.0), c("toolbox", "police", 9.0, 1.0), c("shelf", "police", 10.5, 3.5),
     c("bed", "bed", 15.0, 1.5), c("sink", "", 13.5, 3.5),
     c("cupboard", "office", 2.0, 7.0), c("cupboard", "office", 5.0, 7.0), c("fridge", "kitchen", 16.0, 7.0)], tags=["police"])

T["barangay_hall"] = tpl(
    "civic", 16, 12, 8,
    [room(0, 0, 8, 5, "office"), room(8, 0, 8, 5, "kitchen"), room(0, 5, 16, 7, "hall")],
    h(5, 0, 16, [3, 11]) + v(8, 0, 5),
    [c("cupboard", "office", 2.0, 1.0), c("cabinet", "office", 5.5, 1.0),
     c("fridge", "kitchen", 9.5, 1.0), c("stove", "", 11.5, 1.0), c("sink", "", 13.5, 1.0),
     c("cupboard", "office", 2.0, 7.0), c("cupboard", "office", 14.0, 7.0)])

T["port_warehouse"] = tpl(
    "warehouse", 28, 20, 10,
    [room(0, 0, 20, 20, "storage"), room(20, 0, 8, 6, "office"), room(20, 6, 8, 14, "storage")],
    h(6, 20, 28, [22]) + v(20, 0, 20, [8, 14]),
    row("shelf", "warehouse", [2.0, 4.0, 6.0, 8.0, 10.0, 12.0, 14.0, 16.0], 1.0) +
    row("shelf", "warehouse", [3.0, 6.0, 9.0, 12.0, 15.0], 9.0) +
    [c("toolbox", "warehouse", 24.0, 1.0), c("cupboard", "office", 26.5, 3.0),
     c("shelf", "warehouse", 25.0, 9.0), c("shelf", "warehouse", 25.0, 15.0)], tags=["hardware"])


# --- Phase 6.4: shops, restaurant, more houses, a second gas station --------------------------------
T["pharmacy"] = tpl(
    "store", 10, 9, 5, [room(0, 0, 10, 3, "storage"), room(0, 3, 10, 6, "store")],
    h(3, 0, 10, [4]),
    [c("cabinet", "pharmacy", 1.5, 1.0), c("fridge", "pharmacy", 5.5, 1.0), c("cabinet", "pharmacy", 8.5, 1.0)] +
    row("shelf", "pharmacy", [1.5, 3.5, 6.5, 8.5], 5.5), tags=["medical"])

T["hardware_store"] = tpl(
    "store", 14, 10, 7, [room(0, 0, 14, 3, "storage"), room(0, 3, 14, 7, "store")],
    h(3, 0, 14, [6]),
    [c("toolbox", "hardware", 1.0, 1.0), c("toolbox", "hardware", 12.5, 1.0)] +
    row("shelf", "hardware", [3.0, 5.0, 9.0, 11.0], 1.0) +
    row("shelf", "hardware", [2.0, 4.0, 10.0, 12.0], 4.5) + row("shelf", "hardware", [2.5, 4.5, 9.5, 11.5], 7.0),
    tags=["hardware"])

T["supermarket"] = tpl(
    "store", 24, 16, 12, [room(0, 0, 24, 4, "storage"), room(0, 4, 24, 12, "store")],
    h(4, 0, 24, [11]),
    row("shelf", "warehouse", [2.0, 4.0, 6.0, 8.0, 15.0, 17.0, 19.0, 21.0], 1.0) +
    row("shelf", "supermarket", [3.0, 5.0, 7.0, 9.0, 15.0, 17.0, 19.0, 21.0], 6.5) +
    row("shelf", "supermarket", [3.0, 5.0, 7.0, 9.0, 15.0, 17.0, 19.0, 21.0], 10.5) +
    [c("fridge", "supermarket", 1.5, 13.0), c("fridge", "supermarket", 22.5, 13.0)], tags=["food"])

T["restaurant"] = tpl(
    "store", 14, 10, 7, [room(0, 0, 14, 4, "kitchen"), room(0, 4, 14, 6, "living")],
    h(4, 0, 14, [6]),
    [c("fridge", "restaurant", 1.5, 1.0), c("fridge", "restaurant", 3.5, 1.0), c("stove", "", 8.5, 1.0),
     c("sink", "", 10.5, 1.0), c("cupboard", "restaurant", 12.5, 1.0),
     c("cabinet", "restaurant", 1.5, 5.5), c("shelf", "restaurant", 12.5, 6.0)], tags=["food"])

T["house_bungalow"] = tpl(
    "house", 12, 9, 6,
    [room(0, 0, 4, 5, "bedroom"), room(4, 0, 3, 5, "bathroom"), room(7, 0, 5, 5, "kitchen"), room(0, 5, 12, 4, "living")],
    h(5, 0, 12, [1, 4, 9]) + v(4, 0, 5) + v(7, 0, 5),
    [c("wardrobe", "bedroom", 1.0, 1.0), c("bed", "bed", 2.5, 3.5), c("cabinet", "bathroom", 5.5, 1.0),
     c("fridge", "kitchen", 8.5, 1.0), c("stove", "", 10.5, 1.0), c("cupboard", "living", 1.5, 7.0),
     c("cupboard", "living", 10.5, 7.0)])

T["house_duplex"] = tpl(
    "house", 10, 12, 5,
    [room(0, 0, 5, 4, "bedroom"), room(5, 0, 5, 4, "bedroom"), room(0, 4, 10, 4, "kitchen"), room(0, 8, 10, 4, "living")],
    h(4, 0, 10, [3, 5]) + v(5, 0, 4) + h(8, 0, 10, [3]),
    [c("wardrobe", "bedroom", 1.5, 1.0), c("bed", "bed", 3.5, 2.5), c("wardrobe", "bedroom", 6.5, 1.0),
     c("bed", "bed", 8.5, 2.5), c("fridge", "kitchen", 1.5, 5.0), c("stove", "", 3.5, 5.0), c("sink", "", 6.5, 5.0),
     c("cupboard", "kitchen", 8.5, 5.0), c("cupboard", "living", 1.5, 9.5), c("cabinet", "living", 8.5, 9.5)])

T["house_garage"] = tpl(
    "house", 13, 9, 4,
    [room(0, 0, 7, 3, "bedroom"), room(0, 3, 7, 6, "living"), room(7, 0, 6, 9, "garage")],
    h(3, 0, 7, [2]) + v(7, 0, 9, [5]),
    [c("wardrobe", "bedroom", 1.5, 1.0), c("bed", "bed", 4.5, 1.5), c("fridge", "kitchen", 5.5, 4.5),
     c("stove", "", 3.5, 4.5), c("cupboard", "living", 1.5, 4.5),
     c("toolbox", "garage", 11.5, 1.0), c("shelf", "garage", 8.5, 1.0), c("shelf", "garage", 12.0, 4.0),
     c("cabinet", "garage", 8.5, 7.5)])

T["gas_station_b"] = tpl(
    "gas", 16, 9, 8, [room(0, 0, 16, 3, "garage"), room(0, 3, 16, 6, "store")],
    h(3, 0, 16, [7]),
    [c("toolbox", "garage", 2.0, 1.0), c("shelf", "garage", 5.0, 1.0), c("shelf", "garage", 11.0, 1.0),
     c("shelf", "garage", 14.0, 1.0)] + row("shelf", "store", [3.0, 5.0, 11.0, 13.0], 5.0) +
    [c("fridge", "kitchen", 14.5, 4.0)], pumps=[[3.5, 13.5], [12.5, 13.5], [8.0, 16.5]])



def write_showroom():
    ids = sorted(T)
    os.makedirs(OUT + "/chunks", exist_ok=True)
    for f in os.listdir(OUT + "/chunks"):
        os.remove(os.path.join(OUT + "/chunks", f))
    n = len(ids)
    json.dump({"name": "templates", "format": 1, "chunk_min": [0, 0], "chunk_max": [n - 1, 0],
               "spawn_points": [[2, 28.5]]}, open(OUT + "/map.json", "w"), indent=1)
    json.dump(T, open(OUT + "/buildings.json", "w"), indent=1)
    for i, tid in enumerate(ids):
        ox = i * CHUNK
        w, d = T[tid]["size"]
        bx, bz = ox + (CHUNK - w) // 2, 1  # door faces the road along the south edge
        ch = {"roads": [[ox, CHUNK - ROAD, CHUNK, ROAD]],
              "buildings": [{"template": tid, "x": bx, "z": bz}], "trees": [], "vehicles": []}
        json.dump(ch, open("%s/chunks/%d_0.json" % (OUT, i), "w"), indent=1)
    print("ok", n, "templates")


# A door in every opening between two rooms (scripts/door.gd).
for _t in T.values():
    add_room_doors(_t)


if __name__ == "__main__":
    write_showroom()
