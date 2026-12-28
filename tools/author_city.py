"""Writes maps/city/ (Bayanihan Bay, 47 x 47 chunks = 1504 m square). Re-run to regenerate; output is committed.
Usage: python tools/author_city.py   (from the project root)

Layout (u east, v south, in meters from the north-west corner; world = u - 736, v - 736):
  river: north-south, meandering around u = 720, mouth at the sea; sea along the south edge
  highways: east-west along chunk row 23 (with a highway bridge), north-south along chunk column 32
  west bank: outskirts, civic (hospital, police, barangay hall), CBD, market + church, informal housing + school,
             housing, port; east bank: housing, gas stations, port, fields
Every chunk gets a north road strip and a west road strip (a 26 m lot), except highway, campus and river chunks."""
import json, math, os, random, re, sys

sys.path.insert(0, os.path.dirname(__file__))
from city_templates import T, CHUNK

OUT = "maps/city"
N = 47
LO = -23
OFF = LO * CHUNK  # world = index * 32 + OFF
ROAD = 6
SEA_ROW = 45  # chunk rows 45 and 46 are sea
HWY_ROW, HWY_COL = 23, 32
RIVER_COLS = (21, 22, 23)
BRIDGE_ROWS = (7, 12, 17, 23, 29, 36)  # 23 is the highway bridge
rng = random.Random(5150)


def river_cx(v):
    return 720 + 26 * math.sin(v / 170.0)


def water_rects(ci, cj):
    """Water rectangles (world meters) of one chunk: river rows of 8 m (skipping bridge rows) and the sea."""
    ox, oz = ci * CHUNK + OFF, cj * CHUNK + OFF
    out = []
    if cj >= SEA_ROW:
        return [[ox, oz, CHUNK, CHUNK]]
    if ci in RIVER_COLS:
        skip = set()
        if cj in BRIDGE_ROWS:
            skip.add(0)
            if cj == HWY_ROW:
                skip.update((1, 2))
        for r in range(4):
            if r in skip:
                continue
            v = cj * CHUNK + r * 8
            cx = river_cx(v + 4)
            x0 = max(int(cx - 18), ci * CHUNK)
            x1 = min(int(cx + 18), (ci + 1) * CHUNK)
            if x1 > x0:
                out.append([x0 + OFF, v + OFF, x1 - x0, 8])
    return out


def inter(a, b):
    return a[0] < b[0] + b[2] and b[0] < a[0] + a[2] and a[1] < b[1] + b[3] and b[1] < a[1] + a[3]


def district(ci, cj):
    if cj >= SEA_ROW:
        return "sea"
    if cj == HWY_ROW or ci == HWY_COL:
        return "highway"
    if ci in RIVER_COLS:
        return "river"
    west = ci < 21
    if cj <= 3 or ci <= 3 or ci >= 41 or cj >= 44 and False:
        return "outskirts"
    if cj >= 38:
        return "port"
    if west:
        if 10 <= ci <= 19 and 4 <= cj <= 9:
            return "civic"
        if 10 <= ci <= 19 and 10 <= cj <= 22:
            return "cbd"
        if 10 <= ci <= 19 and 24 <= cj <= 31:
            return "market"
        if 4 <= ci <= 9 and 10 <= cj <= 31:
            return "informal"
        return "housing"
    if ci >= 37 and cj < 20:
        return "outskirts"
    return "housing" if ci < 37 else "outskirts"


# template pools per district: (template, weight)
POOLS = {
    "cbd": [("apartment_block", 4), ("grocery", 1.5), ("pharmacy", 0.4), ("restaurant", 1.5), ("hardware_store", 0.4),
            ("sari_sari", 2), ("house_concrete", 1)],
    "market": [("market_stalls", 4), ("sari_sari", 4), ("restaurant", 1.5), ("pharmacy", 0.4), ("rowhouse", 3)],
    "informal": [("shack_a", 6), ("shack_b", 6), ("rowhouse", 1)],
    "housing": [("house_concrete", 4), ("house_bungalow", 3), ("house_duplex", 2), ("house_garage", 2), ("rowhouse", 4),
                ("shack_a", 1), ("sari_sari", 1)],
    "outskirts": [("house_concrete", 2), ("house_bungalow", 1), ("house_garage", 1), ("shack_a", 2), ("shack_b", 1)],
    "port": [("hardware_store", 0.5), ("restaurant", 1)],
}
FILL = {"cbd": 0.95, "market": 0.9, "informal": 0.95, "housing": 0.6, "outskirts": 0.12, "port": 0.3}
GAP = {"cbd": (2, 3), "market": (2, 3), "informal": (2, 3), "housing": (3, 6), "outskirts": (4, 9), "port": (3, 4)}

# one-off buildings: chunk -> (template, campus: no west road)
SPECIAL = {
    (12, 6): ("hospital", True), (15, 6): ("police_station", False), (17, 6): ("barangay_hall", False),
    (13, 27): ("church", False), (6, 22): ("school", True),
    (28, 22): ("gas_station", False), (33, 22): ("gas_station_b", False), (31, 10): ("gas_station", False),
    (8, 22): ("gas_station_b", False),
    # supermarkets in the business district, big hardware stores near the market and the port road
    (12, 12): ("supermarket", False), (16, 17): ("supermarket", False), (11, 20): ("supermarket", False),
    (18, 27): ("hardware_store", False), (14, 25): ("pharmacy", False),
}


def pick(pool):
    total = sum(w for _, w in pool)
    r = rng.random() * total
    for t, w in pool:
        r -= w
        if r <= 0:
            return t
    return pool[-1][0]


def door_front(t, bx, bz):
    w, d = T[t]["size"]
    return [bx + T[t]["door_x"] - 2, bz + d, 4, 3]  # keep the strip in front of the door clear


def fits(rect, blockers):
    return not any(inter(rect, b) for b in blockers)


def make_chunk(ci, cj):
    ox, oz = ci * CHUNK + OFF, cj * CHUNK + OFF
    kind = district(ci, cj)
    water = water_rects(ci, cj)
    ch = {"roads": [], "water": water, "buildings": [], "trees": [], "vehicles": []}
    if kind == "sea":
        return ch, kind
    special = SPECIAL.get((ci, cj))
    if kind == "port" and (ci + cj) % 2 == 0 and cj <= 43 and 4 <= ci <= 36:
        special = ("port_warehouse", True)
    campus = bool(special and special[1])
    roads = []
    if kind == "highway":
        if cj == HWY_ROW:
            roads.append([ox, oz + 9, CHUNK, 14])
        if ci == HWY_COL:
            roads.append([ox + 9, oz, 14, CHUNK])
    elif kind != "outskirts" or (ci % 3 == 0 and cj % 3 == 0):
        roads.append([ox, oz, CHUNK, ROAD])
        if not campus:
            roads.append([ox, oz, ROAD, CHUNK])
    elif kind == "outskirts" and cj % 3 == 0:
        roads.append([ox, oz, CHUNK, ROAD])
    roads = [r for r in roads if fits(r, water)]
    ch["roads"] = roads
    blockers = water + roads
    lot_x = ox if campus or not any(r[2] == ROAD for r in roads) else ox + ROAD
    lot_z = oz + ROAD
    lot = (lot_x, lot_z, ox + CHUNK, oz + CHUNK - 1)  # x0, z0, x1, z1 (door row must stay inside)

    if special and kind not in ("highway", "river"):
        t = special[0]
        w, d = T[t]["size"]
        bx = lot_x + max(0, (lot[2] - lot_x - w) // 2)
        bz = lot_z + 2
        rect = [bx, bz, w, d]
        if bz + d + 1 <= lot[3] + 1 and fits(rect, blockers):
            ch["buildings"].append({"template": t, "x": bx, "z": bz})
            blockers.append(rect)
            blockers.append(door_front(t, bx, bz))
        return finish(ch, kind, ci, cj, ox, oz, blockers, lot)

    pool = POOLS.get(kind)
    if pool and rng.random() < FILL[kind] + (0.0):
        z = lot_z + 1
        while z < lot[3] - 3:
            x = lot_x + rng.randint(1, 2)
            row_depth = 0
            placed = []
            while True:
                t = None
                for _try in range(6):  # a template that fits the room that is left
                    cand = pick(pool)
                    cw, cd = T[cand]["size"]
                    if x + cw <= lot[2] - 1 and z + cd <= lot[3] - 1:
                        t = cand
                        break
                if t is None:
                    break
                w, d = T[t]["size"]
                rect = [x, z, w, d]
                if rng.random() < FILL[kind] and fits(rect, blockers):
                    placed.append((t, x, z, d))
                    blockers.append(rect)
                    blockers.append(door_front(t, x, z))
                    row_depth = max(row_depth, d)
                x += w + rng.randint(*GAP[kind])
            for t, bx, bz, d in placed:
                ch["buildings"].append({"template": t, "x": bx, "z": bz})
            z += max(row_depth, 4) + rng.randint(3, 4)
    return finish(ch, kind, ci, cj, ox, oz, blockers, lot)


def finish(ch, kind, ci, cj, ox, oz, blockers, lot):
    # trees on free ground (never on road or in front of a door), more in outskirts
    n = {"outskirts": 14, "housing": 3, "informal": 1, "port": 0, "cbd": 1, "market": 0, "civic": 3}.get(kind, 0)
    if kind == "outskirts" and ch["buildings"]:
        n = 8
    tries = 0
    while len(ch["trees"]) < n and tries < 60:
        tries += 1
        x = rng.uniform(ox + 1, ox + CHUNK - 1)
        z = rng.uniform(oz + 1, oz + CHUNK - 1)
        probe = [x - 1.5, z - 1.5, 3.0, 5.0]  # keep the cell below it (door fronts) clear too
        if fits(probe, blockers):
            ch["trees"].append([round(x, 1), round(z, 1)])
            blockers.append(probe)
    # vehicles: parked along north strips; wrecks and a roadblock on highways
    if kind == "highway":
        if cj == HWY_ROW and ci not in RIVER_COLS and rng.random() < 0.45:
            for _ in range(rng.randint(1, 2)):
                ch["vehicles"].append({"x": round(ox + rng.uniform(4, 28), 1), "z": round(oz + rng.choice((13.0, 19.0)), 1),
                                       "rot": round(rng.choice((0.0, math.pi / 2, 0.4, -0.3)), 3), "fuel": round(rng.uniform(0, 6), 1)})
        if ci == HWY_COL and rng.random() < 0.45:
            ch["vehicles"].append({"x": round(ox + rng.choice((13.0, 19.0)), 1), "z": round(oz + rng.uniform(4, 28), 1),
                                   "rot": round(rng.choice((math.pi / 2, 1.2, 2.0)), 3), "fuel": round(rng.uniform(0, 6), 1)})
    elif ch["roads"] and kind in ("cbd", "market", "housing", "civic") and rng.random() < 0.35:
        ch["vehicles"].append({"x": round(ox + rng.uniform(8, 26), 1), "z": oz + 3.0, "rot": round(math.pi / 2, 4),
                               "fuel": round(rng.uniform(6, 28), 1)})
    _vehicle_details(ch, kind, ci, cj)
    return ch, kind


def _spawn_weights():
    """SPAWN_WEIGHTS and the type hp values, read from scripts/vehicle_db.gd so the two never drift apart."""
    src = open(os.path.join(os.path.dirname(__file__), "..", "scripts", "vehicle_db.gd"), encoding="utf-8").read()
    block = src[src.index("const SPAWN_WEIGHTS"):]
    block = block[:block.index("\n}\n")]
    weights = {}
    for m in re.finditer(r'"(\w+)": \{([^}]*)\}', block):
        weights[m.group(1)] = [(k, float(v)) for k, v in re.findall(r'"(\w+)": ([0-9.]+)', m.group(2))]
    hp = {}
    for m in re.finditer(r'"(\w+)": \{\s*"name": "[^"]+",.*?"hp": ([0-9.]+)', src, re.S):
        hp[m.group(1)] = float(m.group(2))
    return weights, hp


SPAWN_WEIGHTS, TYPE_HP = _spawn_weights()


def _vehicle_details(ch, kind, ci, cj):
    """Type, hp and fuel of each vehicle. Uses its own generator so the positions above stay exactly as they were.
    Most cars are near empty (the City has about 1,600 L in all: pumps hold most of it, parked cars about 25%).
    Wrecks on the highways are in bad shape."""
    vr = random.Random(5150 * 100003 + ci * 1009 + cj)
    for v in ch["vehicles"]:
        weights = SPAWN_WEIGHTS[kind if kind in SPAWN_WEIGHTS else "housing"]
        total = sum(w for _, w in weights)
        r = vr.random() * total
        vtype = weights[-1][0]
        acc = 0.0
        for k, w in weights:
            acc += w
            if r < acc:
                vtype = k
                break
        wreck = kind == "highway"
        hp = TYPE_HP[vtype] * (vr.uniform(0.15, 0.4) if wreck else vr.uniform(0.6, 1.0))
        roll = vr.random()
        if wreck:
            fuel = vr.uniform(0.0, 0.5)
        elif roll < 0.70:
            fuel = vr.uniform(0.0, 1.0)
        elif roll < 0.94:
            fuel = vr.uniform(1.0, 3.0)
        else:
            fuel = vr.uniform(4.0, 9.0)
        v["type"] = vtype
        v["hp"] = round(hp, 1)
        v["fuel"] = round(fuel, 1)


# zombies per chunk (1024 m2) at full density, and the day / night multipliers
ZONE_DENSITY = {"cbd": (1.6, 0.7, 1.5), "market": (1.4, 0.8, 1.4), "informal": (1.2, 0.8, 1.4),
                "civic": (1.0, 0.7, 1.5), "housing": (0.6, 0.7, 1.5), "port": (0.5, 0.8, 1.3),
                "outskirts": (0.15, 0.8, 1.3), "highway": (0.3, 0.8, 1.3)}


def zones():
    """One zone per district; horizontal runs of chunks of the same district become one rect each."""
    out = []
    for kind, (density, day, night) in ZONE_DENSITY.items():
        rects = []
        for cj in range(N):
            ci = 0
            while ci < N:
                if district(ci, cj) == kind:
                    start = ci
                    while ci < N and district(ci, cj) == kind:
                        ci += 1
                    rects.append([start * CHUNK + OFF, cj * CHUNK + OFF, (ci - start) * CHUNK, CHUNK])
                else:
                    ci += 1
        out.append({"id": kind, "rects": rects, "density": density, "day": day, "night": night})
    return out


def main():
    os.makedirs(OUT + "/chunks", exist_ok=True)
    for f in os.listdir(OUT + "/chunks"):
        os.remove(os.path.join(OUT + "/chunks", f))
    used = set()
    spawns = []
    stats = {}
    for cj in range(N):
        for ci in range(N):
            ch, kind = make_chunk(ci, cj)
            stats[kind] = stats.get(kind, 0) + 1
            if ch["roads"] or ch["water"] or ch["buildings"] or ch["trees"] or ch["vehicles"]:
                json.dump(ch, open("%s/chunks/%d_%d.json" % (OUT, ci + LO, cj + LO), "w"), separators=(",", ":"))
                used.add((ci, cj))
            if kind in ("outskirts", "informal", "housing") and ch["roads"] and ch["roads"][0][3] == ROAD \
                    and not ch["vehicles"] and ch["roads"][0][2] == CHUNK:
                spawns.append((ci, cj, [ci * CHUNK + OFF + 16, cj * CHUNK + OFF + 3]))
    # spawn points: spread over the west bank (reachable by flood fill, away from vehicles)
    picks = [s for s in spawns if s[0] < 21]
    want = [(2, 8), (2, 24), (6, 3), (8, 36), (10, 2), (18, 2), (3, 30), (5, 12)]
    chosen = []
    for w in want:
        best = min(picks, key=lambda s: (s[0] - w[0]) ** 2 + (s[1] - w[1]) ** 2)
        if best[2] not in chosen:
            chosen.append(best[2])
    json.dump(T, open(OUT + "/buildings.json", "w"), separators=(",", ":"))
    json.dump({"name": "city", "format": 1, "chunk_min": [LO, LO], "chunk_max": [LO + N - 1, LO + N - 1],
               "spawn_points": chosen, "zones": zones()}, open(OUT + "/map.json", "w"), indent=1)
    print("ok: %d chunk files, %d spawns, districts %s" % (len(used), len(chosen), stats))


main()
