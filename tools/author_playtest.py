"""Writes maps/playtest/: the playtest world, a small flat map in labelled sections where everything can be tried
without walking far: weapons, a melee yard and a shooting range with target dummies, one house to break into, items
and vehicles. No zombies, debris or wrecks (map.json "playground", see scripts/playground.gd). The house comes from
tools/suburb_templates.py, as in its showroom. Re-run to regenerate; the output is committed.
Usage: python tools/author_playtest.py   (from the project root), then draw its menu picture:
  godot --headless --path . --script res://tools/render_minimaps.gd -- playtest
  godot --headless --path . --import"""
import json
import math
import os
import shutil

from suburb_templates import TEMPLATES

OUT = "maps/playtest"
CHUNK = 32
LO, HI = -2, 1
REV = 2  # raise when the layout changes: saves of the old one are not loaded
SPAWN = [0, 2]
ROADS = [[8, 2, 34, 14]]  # the vehicle park
BUILDINGS = [("house_two", -28, 6)]  # exactly one

# Every type, unlocked and fuelled, side by side.
VEHICLES = [{"x": 11.0 + 4.0 * i, "z": 9.0, "rot": 0.0, "fuel": fuel, "type": kind, "locked": False}
            for i, (kind, fuel) in enumerate([("sedan", 50.0), ("pickup", 70.0), ("jeepney", 80.0), ("van", 65.0),
                                              ("jeep", 60.0), ("tricycle", 20.0), ("motorcycle", 15.0), ("quad", 18.0)])]


def crate(x, z, *items):
    """["type:<item type>", n] is n full stacks of every item of that type (playground.gd), so new items appear."""
    return {"x": x, "z": z, "items": [list(i) for i in items]}


signs, lines, dummies, crates = [], [], [], []


def sign(text, x, z, size=96, y=2.4):
    signs.append({"text": text, "x": x, "z": z, "size": size, "y": y})


# Weapons, north of the start.
sign("WEAPONS", -4, -6)
for x, label, items in [(-7, "Melee", [("type:melee", 1)]), (-4, "Guns", [("type:firearm", 1)]),
                        (-1, "Ammo", [("type:ammo", 4), ("type:attachment", 2)])]:
    crates.append(crate(x, -5, *items))
    sign(label, x, -5, 56, 1.4)

# Items, south of the start.
sign("ITEMS", -2.5, 12)
for x, label, items in [(-7, "Food", [("type:food", 1), ("type:drink", 1)]), (-4, "Medical", [("type:medical", 2)]),
                        (-1, "Tools", [("type:tool", 1), ("type:material", 2), ("type:fuel", 2), ("type:seed", 1),
                                       ("type:kit", 2)]),
                        (2, "Clothes", [("type:clothing", 1)])]:
    crates.append(crate(x, 10, *items))
    sign(label, x, 10, 56, 1.4)

# Shooting range, east along +x: a dummy in its own lane at each marked distance from the firing line.
FIRE_X = 6.0
sign("SHOOTING RANGE", FIRE_X, -6)
lines.append([FIRE_X - 0.1, -27.0, 0.2, 19.0])
for i, dist in enumerate([5, 10, 15, 20, 30, 40]):
    x = FIRE_X + dist
    lines.append([x - 0.05, -27.0, 0.1, 19.0])
    sign("%d m" % dist, x, -8, 64, 0.5)
    dummies.append([x, -10.5 - 3.0 * i])

# Melee yard, north-west: one dummy inside rings 1, 2 and 3 m out, and three close together.
sign("MELEE", -14, -10)
ONE = (-18.0, -16.0)
dummies.append(list(ONE))
for r in (1, 2, 3):
    for k in range(8 * r + 8):
        a = math.tau * k / (8 * r + 8)
        lines.append([round(ONE[0] + r * math.cos(a) - 0.07, 2), round(ONE[1] + r * math.sin(a) - 0.07, 2), 0.14, 0.14])
    sign("%d m" % r, ONE[0] + r, ONE[1], 40, 0.2)
dummies += [[-9.0, -17.0], [-8.1, -15.9], [-9.9, -15.9]]
sign("Group of three", -9, -18.5, 56, 0.5)

sign("HOUSE", -22, 20)
sign("front door locked, back door boarded", -22, 20, 48, 1.7)
sign("VEHICLES", 25, 3)

used = sorted({name for name, _, _ in BUILDINGS})
shutil.rmtree(OUT, ignore_errors=True)
os.makedirs(OUT + "/chunks")
with open(OUT + "/map.json", "w") as f:
    json.dump({"name": "playtest", "format": 1, "rev": REV, "chunk_min": [LO, LO], "chunk_max": [HI, HI],
               "spawn_points": [SPAWN], "large": [{"template": name, "x": x, "z": z} for name, x, z in BUILDINGS],
               "zones": [], "crates": crates,
               "playground": {"signs": signs, "lines": lines, "dummies": dummies}}, f, indent=1)
with open(OUT + "/buildings.json", "w") as f:
    json.dump({name: TEMPLATES[name] for name in used}, f, indent=1)

for cx in range(LO, HI + 1):
    for cz in range(LO, HI + 1):
        x0, z0 = cx * CHUNK, cz * CHUNK
        roads = []
        for x, z, w, d in ROADS:
            left, top = max(x, x0), max(z, z0)
            right, bottom = min(x + w, x0 + CHUNK), min(z + d, z0 + CHUNK)
            if right > left and bottom > top:
                roads.append([left, top, right - left, bottom - top])
        here = [v for v in VEHICLES if int(v["x"] // CHUNK) == cx and int(v["z"] // CHUNK) == cz]
        with open("%s/chunks/%d_%d.json" % (OUT, cx, cz), "w") as f:
            json.dump({"roads": roads, "buildings": [], "trees": [], "vehicles": here}, f, indent=1)
print("ok", len(dummies), "dummies,", len(crates), "crates in", OUT)
