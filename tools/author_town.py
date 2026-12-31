"""Writes maps/town/: the small starter map (6 x 6 chunks). Re-run to regenerate; the output is committed.
Usage: python tools/author_town.py   (from the project root)"""
import json, os, random, math

from suburb_templates import add_room_doors

OUT = "maps/town"
CHUNK, ROAD = 32, 6
LO, HI = -3, 2


def containers(rooms):
    specs = {
        "kitchen": [("fridge", "kitchen"), ("stove", ""), ("sink", ""), ("cupboard", "kitchen")],
        "bedroom": [("wardrobe", "bedroom"), ("bed", "bed")],
        "bathroom": [("cabinet", "bathroom"), ("sink", "")],
        "garage": [("toolbox", "garage"), ("shelf", "garage")],
        "store": [("shelf", "store")] * 4,
    }
    out = []
    for r in rooms:
        x, z, w, d = r["rect"]
        for i, (kind, table) in enumerate(specs.get(r["type"], [("cupboard", "living")])):
            cx = x + 1.5 + i * 2.0
            if cx > x + w - 1.0:
                break
            out.append({"pos": [cx, z + 1.0], "kind": kind, "table": table})
    return out


def tpl(kind, w, d, rooms, partition=None):
    return {"kind": kind, "size": [w, d], "door_x": w // 2, "partition": partition,
            "rooms": rooms, "containers": containers(rooms)}


def room(x, z, w, d, t):
    return {"rect": [x, z, w, d], "type": t}


templates = {
    "house_small_a": tpl("house", 8, 7, [room(0, 0, 8, 7, "kitchen")]),
    "house_small_b": tpl("house", 9, 6, [room(0, 0, 9, 6, "living")]),
    "house_small_c": tpl("house", 8, 8, [room(0, 0, 8, 8, "bedroom")]),
    "house_split_a": tpl("house", 11, 8, [room(0, 0, 6, 8, "kitchen"), room(6, 0, 5, 8, "bedroom")],
                         {"x": 6, "gap_z": 2}),
    "house_split_b": tpl("house", 12, 9, [room(0, 0, 7, 9, "living"), room(7, 0, 5, 9, "garage")],
                         {"x": 7, "gap_z": 4}),
    "store_a": tpl("store", 13, 11, [room(0, 0, 13, 11, "store")]),
    "store_b": tpl("store", 14, 10, [room(0, 0, 14, 10, "store")]),
}

for t in templates.values():
    add_room_doors(t)

rng = random.Random(1337)
os.makedirs(OUT + "/chunks", exist_ok=True)
for f in os.listdir(OUT + "/chunks"):
    os.remove(os.path.join(OUT + "/chunks", f))
json.dump({"name": "town", "format": 1, "chunk_min": [LO, LO], "chunk_max": [HI, HI],
           "spawn_points": [[3, 3], [-29, 3], [3, -29]],
           "zones": [{"id": "town", "rects": [[LO * CHUNK, LO * CHUNK, (HI - LO + 1) * CHUNK, (HI - LO + 1) * CHUNK]],
                      "density": 1.0}]},
          open(OUT + "/map.json", "w"), indent=1)
json.dump(templates, open(OUT + "/buildings.json", "w"), indent=1)

for cx in range(LO, HI + 1):
    for cz in range(LO, HI + 1):
        ox, oz = cx * CHUNK, cz * CHUNK
        ch = {"roads": [[ox, oz, CHUNK, ROAD], [ox, oz, ROAD, CHUNK]], "buildings": [], "trees": [], "vehicles": []}
        lx, lz, ls = ox + ROAD, oz + ROAD, CHUNK - ROAD  # 26 x 26 lot
        roll = rng.random()
        if roll < 0.2:
            for _ in range(6):
                ch["trees"].append([round(lx + rng.uniform(1, ls - 1), 1), round(lz + rng.uniform(1, ls - 1), 1)])
        else:
            ids = ["store_a", "store_b"] if roll > 0.8 else \
                ["house_small_a", "house_small_b", "house_small_c", "house_split_a", "house_split_b"]
            t = rng.choice(ids)
            w, d = templates[t]["size"]
            bx = lx + 1 + rng.randint(0, ls - 2 - w)
            bz = lz + 1 + rng.randint(0, ls - 4 - d)  # the door faces +z: keep its outside cell inside this chunk
            ch["buildings"].append({"template": t, "x": bx, "z": bz})
        if rng.random() < 0.4:
            ch["vehicles"].append({"x": round(ox + 8.0 + rng.random() * 14.0, 1), "z": oz + 3.0,
                                   "rot": round(math.pi / 2, 4), "fuel": round(8 + rng.random() * 22, 1)})
        json.dump(ch, open("%s/chunks/%d_%d.json" % (OUT, cx, cz), "w"), indent=1)
print("ok")
