"""Writes maps/banaue_test/: a small piece of Hagdang Ulap for looking at the mountain engine (6 x 6 chunks): a terrace
hillside with a hamlet, a deep forest trail, a hanging footbridge, a log bridge and the three new vehicles. Not in the
menu. Re-run to regenerate; the output is committed. The map data is in docs/superpowers/specs/banaue-map-format.md.
Usage: python tools/author_banaue_test.py   (from the project root)"""
import json, math, os, random

OUT = "maps/banaue_test"
CHUNK, LO, HI = 32, -3, 2
MIN, MAX = LO * CHUNK, (HI + 1) * CHUNK
ROAD_Z = (54, 59)
HAMLET = (-66, -58, -13, -31)  # x0, z0, x1, z1: flat, no walls or paddies
rng = random.Random(2031)
chunks = {}


def chunk(x, z):
    key = (math.floor(x / CHUNK), math.floor(z / CHUNK))
    assert LO <= key[0] <= HI and LO <= key[1] <= HI, (x, z)
    return chunks.setdefault(key, {})


def add(key, x, z, value):
    chunk(x, z).setdefault(key, []).append(value)


def rects(key, cells, extra=()):
    """Cells {(x, z)} as runs along x, cut at chunk borders."""
    for z in range(MIN, MAX):
        x = MIN
        while x < MAX:
            if (x, z) not in cells:
                x += 1
                continue
            end = x + 1
            while end < MAX and end % CHUNK and (end, z) in cells:
                end += 1
            add(key, x, z, [x, z, end - x, 1, *extra])
            x = end


def brush(points, width):
    """Cells within width / 2 of a polyline."""
    cells = set()
    half = width / 2.0
    for (ax, az), (bx, bz) in zip(points, points[1:]):
        dx, dz = bx - ax, bz - az
        long2 = dx * dx + dz * dz
        for x in range(math.floor(min(ax, bx) - half), math.ceil(max(ax, bx) + half)):
            for z in range(math.floor(min(az, bz) - half), math.ceil(max(az, bz) + half)):
                t = max(0.0, min(1.0, ((x + 0.5 - ax) * dx + (z + 0.5 - az) * dz) / long2))
                if math.hypot(x + 0.5 - ax - dx * t, z + 0.5 - az - dz * t) < half and MIN <= x < MAX and MIN <= z < MAX:
                    cells.add((x, z))
    return cells


def near(cells, x, z, r):
    return any((i, j) in cells for i in range(math.floor(x - r), math.floor(x + r) + 1)
               for j in range(math.floor(z - r), math.floor(z + r) + 1))


def in_hamlet(x, z, pad=0.0):
    return HAMLET[0] - pad <= x < HAMLET[2] + pad and HAMLET[1] - pad <= z < HAMLET[3] + pad


# ---------------------------------------------------------------- water, bridges, ways

def river_x(z):
    return 22 + 4 * math.sin(z / 25.0)


def stream_x(z):
    return 63 + 5 * math.sin(z / 17.0)


water = {(x, z) for z in range(MIN, MAX) for x in range(MIN, MAX) if abs(x + 0.5 - river_x(z)) < 4.0}
water |= {(x, z) for z in range(MIN, ROAD_Z[0] - 8) for x in range(MIN, MAX) if abs(x + 0.5 - stream_x(z)) < 1.6}

BRIDGES = [  # kind, z, x of the water, half length, width
    ("hanging", -40, river_x(-40), 5.5, 3),
    ("log", -20, stream_x(-20), 3.0, 3),
    ("concrete", 56.5, river_x(56.5), 5.5, 5),
]
for kind, z, x, half, w in BRIDGES:
    a, b = [round(x - half, 2), z], [round(x + half, 2), z]
    add("bridges", x, z, {"a": a, "b": b, "w": w, "kind": kind})
    water -= {(i, j) for i in range(math.floor(a[0]), math.ceil(b[0]))
              for j in range(math.floor(z - w / 2.0), math.ceil(z + w / 2.0))}

road = {(x, z) for x in range(MIN, MAX) for z in range(*ROAD_Z)}
footway = brush([(-40, 55), (-40, -38), (-38, -60), (-44, -74), (-40, -95)], 3)
footway |= brush([(-40, -37), (-14, -40), (river_x(-40) - 5, -40), (river_x(-40) + 5, -40), (40, -40), (48, -28),
                  (stream_x(-20) - 3, -20), (stream_x(-20) + 3, -20), (74, -16), (82, -34), (95, -40)], 3)
track = brush([(-6, 55), (-9, 20), (-16, -8), (-14, -33)], 4)
rects("water", water)
rects("roads", road)
rects("trails", footway - road)
rects("tracks", track - road)

# ---------------------------------------------------------------- terraces


def line_z(k, x):
    return -90 + 8.5 * k + 6 * math.sin(x / 19.0 + k * 0.35) + x * 0.14


def west_of_river(x, z):
    return x < river_x(z) - 7


LINES = 12
walls = set()
for k in range(LINES):
    x, run = float(MIN), rng.uniform(4, 14)
    while x < 16:
        step = 3.4
        gap = None
        if run <= step:  # a flight of steps
            step, gap = max(run, 1.0), True
        # A trail crossing always gets steps.
        for cross in (-40.0, -40.5):
            if x < cross + 0.75 < x + step + 1.5 and x < cross - 0.75:
                step, gap = cross - 0.75 - x, "then"
        x1 = x + step
        p, q = (x, line_z(k, x)), (x1, line_z(k, x1))
        mid = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
        keep = west_of_river(*mid) and not in_hamlet(*mid, 1.0) and mid[1] < ROAD_Z[0] - 4 and mid[1] > MIN + 2 \
            and not near(track, *mid, 1) and step > 0.3
        if keep:
            add("terraces", *mid, [round(p[0], 2), round(p[1], 2), round(q[0], 2), round(q[1], 2)])
            walls |= brush([p, q], 1.0)
        x = x1
        run -= step
        if gap:
            end = x + 1.5
            sx, sz = x + 0.75, (line_z(k, x) + line_z(k, end)) / 2
            slope = (line_z(k, end) - line_z(k, x)) / 1.5
            n = (slope, -1.0)
            clear = all(2.0 < v % CHUNK < CHUNK - 2.0 for v in (sx, sz))  # so the walls beside it are in the same chunk
            if clear and west_of_river(sx, sz) and not in_hamlet(sx, sz, 1.0) and MIN + 2 < sz < ROAD_Z[0] - 4:
                add("steps", sx, sz, [round(sx, 2), round(sz, 2), round(n[0] / math.hypot(*n), 3),
                                      round(n[1] / math.hypot(*n), 3)])
            x = end
            run = 17.0

paddies = {}  # tone -> cells
busy = road | footway | track | water | walls
for x in range(MIN, 16):
    for k in range(LINES - 1):
        z0, z1 = line_z(k, x + 0.5), line_z(k + 1, x + 0.5)
        tone = 3 if x < -76 else [1, 2, 1, 0, 1, 2, 2, 0][(k * 3 + (x + 200) // 23) % 8]
        for z in range(max(MIN, math.ceil(z0)), min(ROAD_Z[0] - 5, math.floor(z1))):
            if (x, z) not in busy and west_of_river(x, z) and not in_hamlet(x, z):
                paddies.setdefault(tone, set()).add((x, z))
    # dikes between neighbouring paddies of different tones
for tone, cells in paddies.items():
    rects("paddy", {c for c in cells if (c[0] + 200) % 23}, (tone,))

# ---------------------------------------------------------------- hamlet

suburb = json.load(open("maps/suburb/buildings.json"))
HOUSES = [("bahay_kubo@s", -62, -54), ("bahay_kubo_2@s", -51, -55), ("bungalow_2@s", -29, -54),
          ("bahay_kubo_3@s", -62, -43), ("camp_hut@s", -51, -37)]
templates = {name: suburb[name] for name, _, _ in HOUSES}
built = set()
for name, x, z in HOUSES:
    add("buildings", x, z, {"template": name, "x": x, "z": z})
    w, d = templates[name]["size"]
    built |= {(i, j) for i in range(x, x + w) for j in range(z, z + d)}
assert not built & (footway | track), "a house stands on a way"
for p in [(-44, -33), (-33, -56)]:
    add("trees", *p, list(p))

# ---------------------------------------------------------------- forest


def floor_of(cx, cz):
    if cx >= 1:
        return 2 if cz <= 0 else 1
    if cx == 0 or cz == HI:
        return 1
    return 0


for cx in range(LO, HI + 1):
    for cz in range(LO, HI + 1):
        if floor_of(cx, cz):
            chunks.setdefault((cx, cz), {})["forest"] = floor_of(cx, cz)

taken = road | footway | track | water | walls | built
for cells in paddies.values():
    taken |= cells
for cx in range(LO, HI + 1):
    for cz in range(LO, HI + 1):
        forest = floor_of(cx, cz)
        spacing = {2: 5.3, 1: 7.5, 0: 13.0}[forest]
        n = int(CHUNK / spacing)
        for i in range(n):
            for j in range(n):
                x = cx * CHUNK + (i + 0.5) * CHUNK / n + rng.uniform(-1.4, 1.4)
                z = cz * CHUNK + (j + 0.5) * CHUNK / n + rng.uniform(-1.4, 1.4)
                if (forest == 0 and rng.random() < 0.6) or near(taken, x, z, 1.2) or in_hamlet(x, z, 1.0):
                    continue
                if not (MIN + 1 < x < MAX - 1 and MIN + 1 < z < MAX - 1):
                    continue
                add("trees", x, z, [round(x, 1), round(z, 1)])

# Height lines across the forest slope, the high ground to the north.
for k in range(14):
    x = 30.0
    while x < MAX:
        x1 = min(MAX, x + 4.0)
        p = (x, MIN + 6 + 12 * k + 6 * math.sin(x / 15.0 + k))
        q = (x1, MIN + 6 + 12 * k + 6 * math.sin(x1 / 15.0 + k))
        mid = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
        if MIN < mid[1] < ROAD_Z[0] - 4 and mid[0] > river_x(mid[1]) + 6 and abs(mid[0] - stream_x(mid[1])) > 5 \
                and not near(footway, *mid, 2):
            add("contours", *mid, [round(p[0], 2), round(p[1], 2), round(q[0], 2), round(q[1], 2), int(k % 3 == 0)])
        x = x1

# ---------------------------------------------------------------- vehicles, files

VEHICLES = [("motorcycle", -36, 52, 1.57), ("quad", -31, 52, 1.57), ("jeep", -25, 51.5, 1.57),
            ("motorcycle", -44, -36, 0.4), ("pickup", -17, 51.5, 1.57), ("sedan", 2, 56, 1.57)]
for kind, x, z, rot in VEHICLES:
    add("vehicles", x, z, {"type": kind, "x": x, "z": z, "rot": rot, "fuel": 15.0, "locked": False})

os.makedirs(OUT + "/chunks", exist_ok=True)
for f in os.listdir(OUT + "/chunks"):
    os.remove(os.path.join(OUT + "/chunks", f))
json.dump({"name": "banaue_test", "format": 1, "theme": "mountain", "chunk_min": [LO, LO], "chunk_max": [HI, HI],
           "spawn_points": [[-31, 48]]}, open(OUT + "/map.json", "w"), indent=1)
json.dump(templates, open(OUT + "/buildings.json", "w"), separators=(",", ":"))
for (cx, cz), data in chunks.items():
    json.dump(data, open(f"{OUT}/chunks/{cx}_{cz}.json", "w"), separators=(",", ":"))
print(len(chunks), "chunks,", sum(len(c.get("trees", [])) for c in chunks.values()), "trees,",
      sum(len(c.get("terraces", [])) for c in chunks.values()), "wall pieces")
