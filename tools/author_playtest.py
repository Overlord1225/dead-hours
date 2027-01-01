"""Writes maps/playtest/: a small map where every change can be tried without walking far. Buildings come from
tools/suburb_templates.py, as in its showroom. Re-run to regenerate; the output is committed.
Usage: python tools/author_playtest.py   (from the project root), then draw its menu picture:
  godot --headless --path . --script res://tools/render_minimaps.gd -- playtest
  godot --headless --path . --import"""
import json
import os
import shutil

from suburb_templates import TEMPLATES

OUT = "maps/playtest"
CHUNK = 32
LO, HI = -2, 1
ROADS = [[-64, -3, 128, 6], [-3, -64, 6, 128]]
SPAWN = [9, 9]

# (template, x, z). The front doors face south. Houses at least 26 m from the start can have a zombie inside
# (world._haunt), so most homes stand farther off.
BUILDINGS = [
    ("convenience_store", 8, -19), ("health_station", 24, -20), ("warehouse", 42, -21),
    ("house_two", -18, -19), ("bungalow", -34, -17), ("townhouse", -50, -19),
    ("single_econ", -32, 10), ("nipa_hut", -44, 10), ("rowhouse_econ", -57, 10), ("farmhouse", -34, 30),
    ("granary", 16, 14),
]

# Unlocked, so no key is needed, and fuelled.
VEHICLES = [{"x": 15.0, "z": 1.5, "rot": 1.5708, "fuel": 40.0, "type": "sedan", "locked": False},
            {"x": 21.0, "z": 1.5, "rot": 1.5708, "fuel": 15.0, "type": "motorcycle", "locked": False}]

# The crate beside the start, filled when a new world begins (world._stock_crates).
CRATE = {"x": 12.5, "z": 9.5, "items": [
    ["canned_beans", 12], ["crackers", 8], ["bread", 4], ["water_bottle", 12],
    ["bat", 1], ["bolo", 1], ["knife", 1], ["pistol", 1], ["shotgun", 1], ["rifle", 1],
    ["ammo_9mm", 60], ["ammo_shell", 24], ["ammo_rifle", 30],
    ["bandage", 10], ["antibiotics", 4], ["splint", 3], ["rehydration_salts", 4],
    ["hammer", 1], ["crowbar", 1], ["shovel", 1], ["flashlight", 1], ["lockpick", 3], ["nails", 60], ["plank", 12],
    ["matches", 8], ["fuel_can", 1],
    ["tshirt", 1], ["jacket", 1], ["jeans", 1], ["boots", 1], ["hiking_pack", 1], ["tool_belt", 1],
]}

used = sorted({name for name, _, _ in BUILDINGS})
shutil.rmtree(OUT, ignore_errors=True)
os.makedirs(OUT + "/chunks")
with open(OUT + "/map.json", "w") as f:
    json.dump({"name": "playtest", "format": 1, "chunk_min": [LO, LO], "chunk_max": [HI, HI], "spawn_points": [SPAWN],
               "large": [{"template": name, "x": x, "z": z} for name, x, z in BUILDINGS],
               "zones": [{"id": "corner", "rects": [[44, 44, 20, 20]], "density": 1.0}],  # a few zombies, far off
               "crates": [CRATE]}, f, indent=1)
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
print("ok", len(BUILDINGS), "buildings in", OUT)
