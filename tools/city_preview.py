"""Plan of the City map (Bayanihan Bay, on the real land of Iloilo City), for approval before the map is made
(docs/superpowers/specs/2026-12-31-city-design.md). The patches and tables are here; the placing is done by the real
converter (tools/osm_convert.py, tools/villa_settle.py), so what the pictures show is what it can build today.
Buildings that do not exist yet (NEW) are plain boxes of their planned size.
Run: python tools/city_preview.py          draws from the trial map, making it first if it is missing (some minutes)
     python tools/city_preview.py --build  makes the trial map again
     python tools/city_preview.py --map    makes the game's map, maps/city
Writes build/screenshots/city_plan.png, city_plan_zoom1.png and city_plan_zoom2.png. Needs Pillow and numpy.
Downloads and the trial map stay in build/osm_city/; only --map touches maps/.

Map data (c) OpenStreetMap contributors, ODbL. Real names are never shown."""
import functools
import glob
import json
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import osm_convert as osm  # noqa: E402
import villa_settle as settle  # noqa: E402
from suburb_templates import hall  # noqa: E402

ROOT = osm.ROOT
CACHE = os.path.join(ROOT, "build", "osm_city")
TRIAL = os.path.join(CACHE, "trial_map")
SHOTS = os.path.join(ROOT, "build", "screenshots")

SIZE = 8000  # m
CENTRE = (10.716, 122.560)  # lat, lon of world (0, 0)
TILES = 2700.0  # m, side of one download
EXTRA_QUERY = """[out:json][timeout:120][bbox:%s];
(way["natural"="coastline"];way["leisure"];way["man_made"~"^(pier|breakwater)$"];node["place"];way["natural"~"^(wetland|beach|sand)$"];relation["natural"="wetland"];way["landuse"="harbour"];);
out geom;"""

CELL = 300  # m, about the width of a patch
MAJOR = ("trunk", "primary", "secondary")
SHOP_HALF = 45  # m each side of a major road
ALLEY_STEP, ALLEY_LONG = 110, 110  # m, off the main roads
BACK_STEP, BACK_LONG = 100, 48  # m, back lanes off the small streets, into the packed blocks
BACK_IN = ("downtown", "town", "barangay", "riverside")
APART = {"school": 140, "hospital": 220, "worship": 90}  # m: a real campus is many buildings, we keep one
BRIDGE_GAP = 700  # m, the farthest a place on the river may be from a crossing
GRID = 20  # m, the cells the real land use is measured in

# The geometry is real, the names are made up. (name, kind, x, z, radius); each stands on a real plaza or the port.
CENTRES = (("Lumang Bayan", "downtown", 1100, 2480, 450), ("Kampanaryo", "town", -379, -967, 330),
           ("Tore Rosas", "town", -1620, 2130, 300), ("Asinan", "town", -2550, -90, 330),
           ("Pamantasan", "town", 1160, 420, 300), ("Daungan", "port", 3000, 1750, 380))
VILLAGE_NAMES = ("Balanghai", "Sampan", "Kandila", "Bakawan Norte", "Tulay Lata", "Pugad Tagak", "Lambat", "Tabing Asin",
                 "Payaw", "Bangkero Uno", "Silong Mangga", "Dulo Kalye", "Tambuli", "Alimasag", "Kawayan Kwatro",
                 "Silip Araw", "Pandan Dos", "Kampit", "Bagong Pondo", "Talaba", "Gulod Tubig", "Banig", "Sagwan",
                 "Pakpak Lawin", "Lusong Asin", "Anahaw Tres", "Kalan Bato", "Sulok Dagat", "Mananahi", "Batingaw",
                 "Duyan Bata", "Tala Norte", "Kopra", "Bisagra", "Lamparilya", "Saranggola")

# How a patch without real ponds, trees or industry gets its use, in parts of a hundred.
BUILT_SHARES = (("barangay", 50), ("subdivision", 33), ("lot", 11), ("grove", 6))
# The same for land with few real houses today: with streets already on it, and without.
LAID_OUT_SHARES = (("lot", 22), ("farm", 9), ("grove", 4), ("subdivision", 38), ("barangay", 27))
EMPTY_SHARES = (("lot", 30), ("farm", 42), ("grove", 28))
RIVERS = ((-760, 1560, "Ilog Marilag"), (1890, -1470, "Ilog Tagak"), (-3300, 3330, "Ilog Sampan"), (1500, -3680, "Bagong Kanal"))
ROADS = ((-2100, 620, "Daang Asin"), (480, -2700, "Daang Amihan"), (-1700, -1500, "Daang Habagat"),
         (-900, 1790, "Abenida Marilag"), (2110, -900, "Daang Baybay"), (-2900, 2640, "Kalye Rosas"))
OPEN = ("lot", "farm", "grove", "pond")

# Buildings to be made: look -> (kind, width, depth). Until then each is a box.
NEW = {"shack": ("shack", 5, 5), "shophouse_3f": ("store", 8, 16), "boarding_house": ("apartment", 11, 17),
       "office_3f": ("store", 14, 16), "warehouse": ("warehouse", 20, 14), "city_hall": ("civic", 22, 19),
       "hospital": ("hospital", 24, 18), "parish_church": ("church", 16, 27), "fire_station": ("civic", 14, 17),
       "bakery": ("store", 8, 10), "water_station": ("store", 8, 10), "convenience_store": ("store", 10, 12),
       "jeepney_terminal": ("civic", 20, 12)}

ONCE = {
    "downtown": ("city_hall", "park", "parish_church", "public_market", "hospital", "police_station", "fire_station",
                 "school_2f", "covered_court", "jeepney_terminal", "park", "barangay_hall", "health_station", "gas_station")
    + ("ancestral_house",) * 8,  # the old downtown and the district centres have the ancestral houses
    "town": ("parish_church", "park", "public_market", "police_station", "school_2f", "covered_court", "barangay_hall",
             "health_station", "fire_station", "jeepney_terminal", "pharmacy", "hardware_store") + ("ancestral_house",) * 3,
    "port": ("fire_station", "police_station", "jeepney_terminal", "chapel", "gas_station"),
    "civic": ("school_2f", "covered_court", "park", "barangay_hall", "health_station", "chapel", "sari_sari_house"),
}
# What stands along the streets, in parts of a hundred; what is left over is one of HOMES.
HOMES = (("rowhouse_social", 6), ("rowhouse_econ", 14), ("duplex", 14), ("single_econ", 18), ("townhouse", 14),
         ("bungalow", 18), ("house_two", 16))
ALONG = {
    "downtown": (("shophouse", 46), ("shophouse_3f", 20), ("boarding_house", 7), ("office_3f", 6), ("carinderia", 6),
                 ("bakery", 4), ("convenience_store", 4), ("pharmacy", 3), ("hardware_store", 4)),
    "town": (("shophouse", 26), ("shophouse_3f", 5), ("sari_sari_house", 9), ("carinderia", 8), ("bakery", 4),
             ("pharmacy", 3), ("hardware_store", 3), ("boarding_house", 5), ("convenience_store", 3)),
    "highway": (("shophouse", 20), ("sari_sari_house", 12), ("carinderia", 10), ("hardware_store", 5), ("pharmacy", 3),
                ("gas_station", 2), ("bakery", 4), ("water_station", 4), ("convenience_store", 4),
                ("boarding_house", 5), ("office_3f", 3)),
    "port": (("warehouse", 52), ("hardware_store", 7), ("carinderia", 8), ("shack", 18), ("sari_sari_house", 6),
             ("office_3f", 3), ("shophouse", 6)),
    "barangay": (("rowhouse_social", 14), ("rowhouse_econ", 14), ("duplex", 6), ("single_econ", 14), ("bungalow", 8),
                 ("townhouse", 13), ("house_two", 11), ("sari_sari_house", 8), ("boarding_house", 4), ("shophouse", 3),
                 ("water_station", 1), ("carinderia", 2), ("bakery", 1), ("nipa_hut", 1), ("bahay_kubo", 1)),
    "riverside": (("shack", 60), ("rowhouse_social", 30), ("sari_sari_house", 8), ("carinderia", 2)),
    "subdivision": (("sari_sari_house", 4),),
    "civic": (("sari_sari_house", 4), ("water_station", 1)),
    "pond": (("nipa_hut", 50), ("bahay_kubo", 50)),
    "lot": (("single_econ", 60), ("nipa_hut", 20), ("bahay_kubo", 20)),
}
FILLED = {"downtown": 1.0, "town": 1.0, "port": 0.9, "highway": 0.9, "civic": 0.85, "barangay": 0.95, "riverside": 1.0,
          "subdivision": 0.85, "lot": 0.04, "farm": 0.012, "pond": 0.02, "grove": 0.0}

COLORS = {"downtown": (214, 52, 56), "town": (240, 104, 92), "highway": (255, 164, 48), "civic": (186, 92, 230),
          "barangay": (244, 214, 92), "subdivision": (116, 176, 250), "riverside": (196, 132, 88), "port": (142, 146, 160),
          "lot": (206, 190, 150), "farm": (150, 206, 92), "pond": (110, 200, 196), "grove": (44, 128, 70)}
LABEL = {"downtown": "Old downtown", "town": "District centre", "highway": "Shop street, on the main roads",
         "civic": "Barangay centre: school, court, hall", "barangay": "Barangay homes, packed", "subdivision": "Subdivision",
         "riverside": "Riverside homes", "port": "Port and warehouses", "lot": "Empty lots: farm and build",
         "farm": "Farm plots", "pond": "Fishponds and dikes", "grove": "Mangrove, park and trees"}
SEA = (38, 84, 140)
WATER = (52, 116, 180)


# ---------------------------------------------------------------- real data

def fetch():
    """Every OpenStreetMap element, plus the sea and the bridges we add, as elements the converter understands."""
    osm.CENTRE = CENTRE
    box = osm.bbox_of(SIZE)
    found = {}
    for side, ask in ((20000.0, EXTRA_QUERY), (TILES, osm.QUERY), (20000.0, osm.SHOP_QUERY)):
        osm.TILE = side
        for e in osm.fetch(box, CACHE, ask=ask):
            found[(e["type"], e["id"])] = e
    return list(found.values())


def lat_lon(x, z):
    per_lat, per_lon = osm.meters_per_degree(CENTRE[0])
    return {"lat": CENTRE[0] - z / per_lat, "lon": CENTRE[1] + x / per_lon}


def sea(elements):
    """The sea as one closed area. A coastline has its land on the left; here the sea lies south and east, so the
    longest chain is closed around the far south-east corner."""
    parts = [osm._line(e["geometry"]) for e in elements if e.get("tags", {}).get("natural") == "coastline" and e.get("geometry")]
    chains = []
    while parts:
        chain = parts.pop()
        grown = True
        while grown:
            grown = False
            for p in parts:
                if math.dist(p[0], chain[-1]) < 0.5:
                    chain = chain + p[1:]
                elif math.dist(p[-1], chain[0]) < 0.5:
                    chain = p[:-1] + chain
                else:
                    continue
                parts.remove(p)
                grown = True
                break
        chains.append(chain)
    rings = [c for c in chains if math.dist(c[0], c[-1]) < 0.5]
    main = max((c for c in chains if c not in rings), key=len)
    far = 60000
    ends = [(far, main[-1][1]), (far, far), (main[0][0], far)]
    if main[0][0] > main[-1][0]:  # it runs from the east to the west
        ends = [(main[-1][0], far), (far, far), (far, main[0][1])]
    rings.append(main + ends + [main[0]])
    return {"type": "relation", "id": -1, "tags": {"natural": "water", "water": "sea"},
            "members": [{"type": "way", "role": "outer", "geometry": [lat_lon(*p) for p in r]} for r in rings]}


def _cross(lines, others):
    """Where `lines` cross `others`: [(x, z)]."""
    cells, out = {}, []

    def keys(a, b):
        return ((i, k) for i in range(int(min(a[0], b[0]) // 100), int(max(a[0], b[0]) // 100) + 1)
                for k in range(int(min(a[1], b[1]) // 100), int(max(a[1], b[1]) // 100) + 1))
    for l in others:
        for a, b in zip(l, l[1:]):
            for key in keys(a, b):
                cells.setdefault(key, []).append((a, b))
    for l in lines:
        for a, b in zip(l, l[1:]):
            for key in keys(a, b):
                for c, d in cells.get(key, ()):
                    q = (b[0] - a[0]) * (d[1] - c[1]) - (b[1] - a[1]) * (d[0] - c[0])
                    if q:
                        t = ((c[0] - a[0]) * (d[1] - c[1]) - (c[1] - a[1]) * (d[0] - c[0])) / q
                        u = ((c[0] - a[0]) * (b[1] - a[1]) - (c[1] - a[1]) * (b[0] - a[0])) / q
                        if 0 <= t <= 1 and 0 <= u <= 1:
                            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return out


def _ways(elements, key, values):
    return [osm._line(e["geometry"]) for e in elements if e["type"] == "way" and e.get("geometry")
            and e.get("tags", {}).get(key) in values and e["tags"].get("tunnel", "no") == "no"]


def on_map(x, z, margin=0):
    return max(abs(x), abs(z)) < SIZE / 2 - margin


def bridges(elements, land):
    """(real, added, ways): [(x, z)] where a road crosses a river and where we add a crossing, and the added roads."""
    rivers = _ways(elements, "waterway", ("river",))
    streets = _ways(elements, "highway", osm.ROADS)
    real = []
    for p in _cross(streets, rivers):
        if on_map(*p) and all(math.dist(p, q) > 40 for q in real):
            real.append(p)
    ends = {}  # 100 m cell -> street points
    for x, z, _, width in osm._road_points([e for e in elements if e["type"] == "way"], 15, lambda tag: True):
        ends.setdefault((int(x // 100), int(z // 100)), []).append((x, z))
    added, ways = [], []
    for l in rivers:
        for a, b in zip(l, l[1:]):
            long = math.dist(a, b)
            if long < 1 or not on_map(*a, 150) or land["sea"].has(int(a[0]), int(a[1])):
                continue
            if any(math.dist(a, q) < BRIDGE_GAP for q in real + added):
                continue
            nx, nz = -(b[1] - a[1]) / long, (b[0] - a[0]) / long
            sides = [], []
            for i in range(-4, 5):
                for k in range(-4, 5):
                    for p in ends.get((int(a[0] // 100) + i, int(a[1] // 100) + k), ()):
                        off = (p[0] - a[0]) * nx + (p[1] - a[1]) * nz
                        along = abs((p[0] - a[0]) * nz - (p[1] - a[1]) * nx)
                        if 15 < abs(off) < 380 and along < abs(off) * 0.6:
                            sides[off > 0].append((math.dist(p, a), p))
            if all(sides):
                p, q = min(sides[0])[1], min(sides[1])[1]
                added.append(a)
                ways.append({"type": "way", "id": -10 - len(ways), "tags": {"highway": "service", "bridge": "yes"},
                             "geometry": [lat_lon(*p), lat_lon(*a), lat_lon(*q)]})
    return real, added, ways


def masks(elements):
    """{name: osm._Cells} of the sea, the ponds, the wetland and the industry, and the real houses per GRID cell."""
    out = {k: osm._Cells(SIZE // 2) for k in ("sea", "pond", "wet", "industry", "water")}
    for e in elements:
        t = e.get("tags", {})
        kinds = []
        if t.get("water") == "sea":
            kinds = ["sea"]
        elif t.get("landuse") in ("aquaculture", "salt_pond") or t.get("water") in ("pond", "basin", "reservoir"):
            kinds = ["pond"]
        elif t.get("natural") == "wetland":
            kinds = ["wet"]
        elif t.get("landuse") in ("industrial", "harbour"):
            kinds = ["industry"]
        elif t.get("natural") == "water":
            kinds = ["water"]
        for k in kinds:
            if e["type"] in ("way", "relation"):
                out[k].fill(osm._area(e))
    for l in _ways(elements, "waterway", ("river",)):
        for rect in osm.rasterize(l, 16):
            out["water"].paint(*rect)
    n = SIZE // GRID
    houses = np.zeros((n, n), int)
    for f in osm.footprints(elements, SIZE):
        houses[int((f["z"] + SIZE / 2) // GRID), int((f["x"] + SIZE / 2) // GRID)] += 1
    out["houses"] = houses
    streets = np.zeros((n, n))
    for x, z, _, _ in osm._road_points(elements, 5, lambda tag: True):
        if on_map(x, z):
            streets[int((z + SIZE / 2) // GRID), int((x + SIZE / 2) // GRID)] += 5
    out["streets"] = streets
    return out


# ---------------------------------------------------------------- patches (what tools/villa_patches.py is for Villa)

SEEDS = {}  # (i, k) -> (x, z, use)
TOWN_AT = []  # (x, z, radius, use, name)


def _rng(*key):
    return random.Random("city " + " ".join(map(str, key)))


def _draw(table, roll):
    for use, n in table:
        roll -= n
        if roll <= 0:
            return use
    return table[-1][0]


def plan_patches(land, halls):
    """Fills SEEDS: the real land use first, then the shares, then one barangay centre and one open patch in every
    3 x 3 patches. `halls` are the real barangay halls and schools, which the centres stand on."""
    TOWN_AT[:] = [(x, z, r, use, name) for name, use, x, z, r in CENTRES]
    houses = land["houses"]
    reach = range(-140, 141, 40)
    lo, hi = -SIZE // 2 // CELL - 1, SIZE // 2 // CELL + 1
    spots, count = {}, {}
    for i in range(lo, hi + 1):
        for k in range(lo, hi + 1):
            r = _rng(i, k)
            x, z = (i + r.uniform(0.15, 0.85)) * CELL, (k + r.uniform(0.15, 0.85)) * CELL
            around = [(int(x + a), int(z + b)) for a in reach for b in reach if a * a + b * b < 150 * 150]
            share = {name: sum(land[name].has(*p) for p in around) / len(around) for name in ("sea", "pond", "wet", "industry", "water")}
            u, v = int((x + SIZE / 2) // GRID), int((z + SIZE / 2) // GRID)
            near = houses[max(v - 7, 0):max(v + 8, 0), max(u - 7, 0):max(u + 8, 0)]
            per_ha = near.sum() / 9.0  # the square is 300 m wide
            laid_out = land["streets"][max(v - 7, 0):max(v + 8, 0), max(u - 7, 0):max(u + 8, 0)].sum() > 450  # m
            by_port = math.hypot(x - TOWN_AT[-1][0], z - TOWN_AT[-1][1]) < 900 and share["sea"] + share["water"] > 0.04
            if share["sea"] > 0.75:
                use = "sea"
            elif share["pond"] > 0.3:
                use = "pond"
            elif share["wet"] > 0.3:
                use = "grove"
            elif share["industry"] > 0.35 or by_port:
                use = "port"
            elif per_ha < 4:
                use = _draw(LAID_OUT_SHARES if laid_out else EMPTY_SHARES, r.uniform(0, 100))
            elif share["water"] + share["sea"] > 0.03 and r.random() < 0.7:
                use = "riverside"
            else:
                use = _draw(BUILT_SHARES, r.uniform(0, 100))
            if use == "grove" and laid_out and share["wet"] <= 0.3 and any(
                    spots.get(c, (0, 0, ""))[2] == "grove" for c in ((i - 1, k - 1), (i - 1, k), (i - 1, k + 1), (i, k - 1))):
                use = "subdivision"  # among streets a park stays small
            spots[(i, k)] = [x, z, use]
            count[(i, k)] = per_ha
    for bi in range(lo // 3, hi // 3 + 1):
        for bk in range(lo // 3, hi // 3 + 1):
            block = [c for c in spots if c[0] // 3 == bi and c[1] // 3 == bk and on_map(*spots[c][:2], 60)
                     and spots[c][2] not in ("sea", "port")
                     and all(math.hypot(spots[c][0] - t[0], spots[c][1] - t[1]) > t[2] + 60 for t in TOWN_AT)]
            if len(block) < 3:
                continue
            real = {c: min((math.dist(h, spots[c][:2]) for h in halls), default=1e9) for c in block}
            homes = [c for c in block if spots[c][2] not in OPEN and count[c] >= 1] or [c for c in block if spots[c][2] != "pond"] or block
            best = min(homes, key=lambda c: (real[c] > 170, -count[c], c))
            spots[best][2] = "civic"
            if not any(spots[c][2] in OPEN for c in block):
                left = [c for c in block if c != best]
                spots[min(left, key=lambda c: (count[c], c))][2] = "lot"
    SEEDS.clear()
    SEEDS.update({c: tuple(s) for c, s in spots.items()})


def _cells(lines):
    out = {}
    for line in lines:
        for (ax, az), (bx, bz) in zip(line, line[1:]):
            for i in range(int((min(ax, bx) - 100) // 200), int((max(ax, bx) + 100) // 200) + 1):
                for k in range(int((min(az, bz) - 100) // 200), int((max(az, bz) + 100) // 200) + 1):
                    out.setdefault((i, k), []).append((ax, az, bx, bz))
    return out


def _off_highway(x, z, cells):
    best = 1e9
    for ax, az, bx, bz in cells.get((int(x // 200), int(z // 200)), ()):
        dx, dz = bx - ax, bz - az
        t = max(0.0, min(1.0, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz or 1.0)))
        best = min(best, math.hypot(x - ax - dx * t, z - az - dz * t))
    return best


def patch_at(x, z, cells):
    """(use, id) of the patch at a place, like villa_patches.patch_at."""
    wx = x + 45 * math.sin(z / 107) + 20 * math.sin(z / 37)  # ragged edges
    wz = z + 45 * math.sin(x / 121) + 20 * math.sin(x / 43)
    for tx, tz, r, use, name in TOWN_AT:
        if math.hypot(wx - tx, wz - tz) < r:
            return use, name
    if _off_highway(x, z, cells) < SHOP_HALF:
        return "highway", 0
    i, k = math.floor(wx / CELL), math.floor(wz / CELL)
    seed = min((SEEDS[c] for c in ((i + a, k + b) for a in (-1, 0, 1) for b in (-1, 0, 1)) if c in SEEDS),
               key=lambda s: (s[0] - wx) ** 2 + (s[1] - wz) ** 2, default=(0, 0, "lot"))
    return ("lot" if seed[2] == "sea" else seed[2]), seed[:2]  # what land there is off the coast


def use_at(x, z, cells):
    return patch_at(x, z, cells)[0]


def alleys(lines, cells):
    """Narrow lanes that leave the main roads, left and right in turn, into the homes beside them, and shorter ones off
    the small streets into the packed blocks."""
    out = []
    for streets, step, far_, uses in ((lines, ALLEY_STEP, ALLEY_LONG, ("subdivision", "barangay", "riverside", "civic")),
                                      (LAND["minor"], BACK_STEP, BACK_LONG, BACK_IN)):
        side, left = 1, step / 2
        for line in streets:
            for (ax, az), (bx, bz) in zip(line, line[1:]):
                length = math.hypot(bx - ax, bz - az)
                while left < length:
                    px, pz = ax + (bx - ax) * left / length, az + (bz - az) * left / length
                    nx, nz = -(bz - az) / length * side, (bx - ax) / length * side
                    end = (px + nx * far_, pz + nz * far_)
                    wet = any(LAND[m].has(int(px + nx * s), int(pz + nz * s)) for m in ("sea", "pond", "water")
                              for s in range(12, far_ + 1, 12))
                    if not wet and on_map(*end, 10) and use_at(*end, cells) in uses:
                        out.append(((px, pz), end))
                    side = -side
                    left += step
                left -= length
    return out


def thinned(elements, size):
    """The real buildings with a use, without the many buildings of one campus."""
    kept = []
    for f in _all_footprints(elements, size):
        gap = APART.get(f["kind"])
        if gap and any(k["kind"] == f["kind"] and math.hypot(k["x"] - f["x"], k["z"] - f["z"]) < gap for k in kept):
            continue
        kept.append(f)
    return kept


_all_footprints = osm.footprints
LAND = {}


# ---------------------------------------------------------------- the trial map

def prepare():
    """The elements with the sea and the added bridges, the bridges, and the patches ready."""
    elements = fetch()
    elements.append(sea(elements))
    LAND.update(masks(elements))
    real, added, ways = bridges(elements, LAND)
    elements += ways
    LAND["minor"] = _ways(elements, "highway", ("tertiary", "residential", "living_street", "unclassified"))
    halls = []
    for e in elements:
        if e.get("tags", {}).get("amenity") in ("townhall", "school"):
            g = [(e["lat"], e["lon"])] if e["type"] == "node" else [(p["lat"], p["lon"]) for p in e.get("geometry") or []]
            if g:
                halls.append(osm.project(sum(p[0] for p in g) / len(g), sum(p[1] for p in g) / len(g)))
    plan_patches(LAND, halls)
    return elements, real, added


def build(elements, out=TRIAL, fuel=None):
    """The real converter with the City's patches and tables, into `out`."""
    here = sys.modules[__name__]
    osm.villa_patches = settle.patches = here
    osm.footprints = thinned
    settle.ONCE, settle.SHOPS, settle.BUILT, settle.HOMES = ONCE, ALONG, FILLED, HOMES
    osm.KIND_TYPES = dict(osm.KIND_TYPES, hospital=("hospital",), worship=("chapel",))
    print(osm.build(elements, SIZE, out, *([] if fuel is None else [fuel])))


# ---------------------------------------------------------------- the game's map

FUEL = 30  # stations (the owner's number)
REV = 20  # map.json "rev": saves made on the older layouts start a new world
ZONES = {"cbd": 1.6, "port": 1.0}  # zombies per chunk, on top of what the converter gives by buildings
NAMED_APART = 700  # m, the least between two barangay names
# Yard fences that leave a slot too narrow to walk beside a house (tools/check_map.gd), taken out after the build.
NARROW = ([2252, 2873, 2252, 2876],)


def places(spots, size):
    """map.json "places": the centres, the rivers, the main roads and the barangays. All the names are made up."""
    out = [(name, x, z) for name, _, x, z, _ in CENTRES] + [(name, x, z) for x, z, name in RIVERS + ROADS]
    names = iter(VILLAGE_NAMES)
    for x, z in sorted(((s[0], s[1]) for s in SEEDS.values() if s[2] == "civic"), key=lambda p: math.hypot(*p)):
        if on_map(x, z, 200) and all(math.dist((x, z), p[1:]) >= NAMED_APART for p in out):
            name = next(names, None)
            if name is None:
                break
            out.append((name, x, z))
    return [{"name": name, "x": round(x), "z": round(z)} for name, x, z in out]


def make_map(elements):
    """Writes maps/city."""
    cells = _cells([osm._line(e["geometry"]) for e in elements if e["type"] == "way" and e.get("geometry")
                    and e.get("tags", {}).get("highway") in MAJOR])
    by_buildings, write = osm.chunk_districts, osm.write_map

    def written(folder, chunks, *rest):
        for c in chunks.values():
            if "walls" in c:
                c["walls"] = [w for w in c["walls"] if list(w) not in NARROW]
        write(folder, chunks, *rest)


    def districts(spots, soil, size):
        found = by_buildings(spots, soil, size)
        for cx, cz in found:
            use = use_at((cx + 0.5) * osm.CHUNK, (cz + 0.5) * osm.CHUNK, cells)
            if use in ("downtown", "port"):
                found[(cx, cz)] = "cbd" if use == "downtown" else "port"
        return found

    # No fuel but the FUEL stations spread by the converter.
    for table in (ONCE, ALONG):
        for use in table:
            table[use] = tuple(e for e in table[use] if "gas_station" not in (e, e[0]))
    osm.chunk_districts, osm.place_names, osm.REV, osm.write_map = districts, places, REV, written
    osm.ZONES = dict(osm.ZONES, **ZONES)
    osm.DISTRICT = dict(osm.DISTRICT, cbd="cbd", port="port")
    build(elements, os.path.join(ROOT, "maps", "city"), FUEL)


def trial():
    """The trial map read back: the lists of everything on it, in world metres."""
    with open(os.path.join(TRIAL, "buildings.json"), encoding="utf-8") as f:
        templates = json.load(f)
    out = {k: [] for k in ("roads", "water", "soil", "trees", "walls", "vehicles", "buildings")}
    large, per_chunk = {}, []
    for path in sorted(glob.glob(os.path.join(TRIAL, "regions", "*.json"))):
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        for c in data["chunks"].values():
            for k in out:
                out[k] += c.get(k, [])
            per_chunk.append((len(c.get("buildings", [])), len(c.get("trees", [])), sum(w * d for _, _, w, d in c.get("water", []))))
        for b in data["large"]:
            large[b["id"]] = b
    out["buildings"] += large.values()
    for b in out["buildings"]:
        t = templates[b["template"]]
        b["w"], b["d"] = t["size"]
        b["look"], b["side"] = t["look"], b["template"].split("@")[1]
        b["door"] = t["door_x"] if t["door_x"] >= 0 else t["doors"][0]["at"]
    touching = {}
    for b in out["buildings"]:
        for cx in range(b["x"] // 32, (b["x"] + b["w"]) // 32 + 1):
            for cz in range(b["z"] // 32, (b["z"] + b["d"]) // 32 + 1):
                touching[(cx, cz)] = touching.get((cx, cz), 0) + 1
    out["touching"] = touching
    size = sum(os.path.getsize(p) for p in glob.glob(os.path.join(TRIAL, "**", "*.json"), recursive=True))
    print("trial map %.1f MB, %d buildings, %d vehicles, %d trees; most buildings touching a chunk %d; fullest 5x5 chunks %d"
          % (size / 1e6, len(out["buildings"]), len(out["vehicles"]), len(out["trees"]), max(touching.values()),
             max(sum(touching.get((x + i, z + k), 0) for i in range(-2, 3) for k in range(-2, 3)) for x, z in touching)))
    looks = {}
    for b in out["buildings"]:
        looks[b["look"]] = looks.get(b["look"], 0) + 1
    print(sorted(looks.items(), key=lambda p: -p[1]))
    return out


# ---------------------------------------------------------------- drawing

@functools.lru_cache(maxsize=None)
def font(size, bold=True):
    return ImageFont.truetype("arialbd.ttf" if bold else "arial.ttf", size)


GROUPS = {"Homes": ((226, 214, 186), ("rowhouse_social", "rowhouse_econ", "duplex", "single_econ", "townhouse", "bungalow",
                                     "house_two", "farmhouse", "nipa_hut", "bahay_kubo", "ancestral_house")),
          "Riverside homes, shelters": ((168, 116, 78), ("shack", "camp_hut", "tarp_tent")),
          "Shophouses, rooms, offices": ((206, 96, 78), ("shophouse", "shophouse_3f", "boarding_house", "office_3f")),
          "Small shops, eateries, fuel": ((255, 170, 60), ("sari_sari_house", "carinderia", "hardware_store", "pharmacy", "bakery",
                                                 "water_station", "convenience_store", "gas_station", "public_market")),
          "Public buildings": ((176, 84, 224), ("school_2f", "health_station", "barangay_hall", "covered_court",
                                                "police_station", "chapel", "city_hall", "hospital", "parish_church",
                                                "fire_station", "jeepney_terminal")),
          "Warehouses": ((128, 134, 150), ("warehouse",))}
LOOK_COLOR = {look: color for color, looks in GROUPS.values() for look in looks}
SHOWN = {"school_2f": "School", "health_station": "Health station", "barangay_hall": "Barangay hall",
         "covered_court": "Covered court", "police_station": "Police", "chapel": "Chapel", "city_hall": "City hall",
         "hospital": "Hospital", "parish_church": "Church", "fire_station": "Fire station",
         "jeepney_terminal": "Jeepney terminal", "public_market": "Market", "gas_station": "Fuel"}


def text(d, p, words, size, fill="white", edge=4):
    d.text(p, words, font=font(size), fill=fill, stroke_width=edge, stroke_fill="black")


def frame(img, title, sub, rows, note=""):
    """`img` with a panel on the right: rows are ("box"|"line"|"mark"|"text", color, words)."""
    side = img.size[1]
    out = Image.new("RGB", (side + 760, side), (28, 30, 32))
    out.paste(img, (0, 0))
    d = ImageDraw.Draw(out)
    x, y = side + 34, 26
    d.text((x, y), title, font=font(46), fill="white")
    d.text((x, y + 58), sub, font=font(24), fill=(200, 200, 200))
    y += 112
    for kind, color, words in rows:
        if kind == "head":
            y += 12
            d.text((x, y), words, font=font(28), fill="white")
            y += 42
            continue
        if kind == "box":
            d.rectangle((x, y, x + 36, y + 30), fill=color, outline="black")
        elif kind == "line":
            d.line((x, y + 15, x + 36, y + 15), fill=color[0], width=color[1])
        elif kind == "mark":
            d.rectangle((x + 9, y + 6, x + 27, y + 24), fill=color, outline="black", width=2)
        elif kind == "dot":
            d.ellipse((x + 8, y + 5, x + 28, y + 25), fill=color, outline="black", width=3)
        d.text((x + (0 if kind == "text" else 50), y + 1), words, font=font(24, kind != "text"), fill="white" if kind != "text" else (205, 205, 205))
        y += 40 if kind != "text" else 32
    d.text((x, side - 30), note or "Map data (c) OpenStreetMap contributors, ODbL", font=font(16), fill=(150, 150, 150))
    return out


def far(d, p, words, size, side, r, fill):
    d.ellipse((p[0] - r, p[1] - r, p[0] + r, p[1] + r), fill=fill, outline="black", width=3)
    wide = d.textlength(words, font=font(size))
    text(d, (p[0] + r + 6 if p[0] + r + 8 + wide < side else p[0] - r - 8 - wide, p[1] - size * 0.6), words, size)


def overview(elements, real, added, t):
    side = 1900
    k = side / SIZE
    at = lambda p: ((p[0] + SIZE / 2) * k, (p[1] + SIZE / 2) * k)
    lines = _ways(elements, "highway", MAJOR)
    cells = _cells(lines)
    n = 950
    names = list(COLORS)
    index = {u: i for i, u in enumerate(names)}
    use = np.array([[index[use_at((u + 0.5) / n * SIZE - SIZE / 2, (v + 0.5) / n * SIZE - SIZE / 2, cells)]
                     for u in range(n)] for v in range(n)])
    img = Image.fromarray(np.array([COLORS[u] for u in names], np.uint8)[use]).resize((side, side), Image.NEAREST)
    d = ImageDraw.Draw(img)
    for x, z, w, h in t["water"]:
        a, b = at((x, z)), at((x + w, z + h))
        d.rectangle((a[0], a[1], b[0], b[1]), fill=WATER)
    dry = np.ones((n, n), bool)
    salt = np.zeros((n, n), bool)
    for v in range(n):
        for u in range(n):
            x, z = int((u + 0.5) / n * SIZE - SIZE / 2), int((v + 0.5) / n * SIZE - SIZE / 2)
            if LAND["sea"].has(x, z):
                salt[v, u] = True
            dry[v, u] = not (salt[v, u] or LAND["water"].has(x, z))
    shade = np.asarray(img).copy()
    shade[np.repeat(np.repeat(salt, 2, 0), 2, 1)] = SEA
    img = Image.fromarray(shade)
    d = ImageDraw.Draw(img)
    for b in t["buildings"]:
        u, v = at((b["x"], b["z"]))
        c = COLORS[names[use[min(int(v / 2), n - 1), min(int(u / 2), n - 1)]]]
        d.rectangle((u, v, u + max(b["w"] * k, 2) - 0.6, v + max(b["d"] * k, 2) - 0.6), fill=tuple(int(q * 0.55) for q in c))
    minor = _ways(elements, "highway", [h for h in osm.ROADS if h not in MAJOR])
    for l in minor:
        d.line([at(p) for p in l], fill=(250, 250, 250), width=2)
    for wide, color in ((9, (30, 30, 30)), (6, (255, 214, 70))):
        for l in lines:
            d.line([at(p) for p in l], fill=color, width=wide, joint="curve")
    for m in range(1, SIZE // 1000):
        d.line((m * 1000 * k, 0, m * 1000 * k, side), fill=(0, 0, 0))
        d.line((0, m * 1000 * k, side, m * 1000 * k), fill=(0, 0, 0))
    for spots, color in ((real, (255, 60, 170)), (added, (120, 255, 190))):
        for p in spots:
            u, v = at(p)
            d.rectangle((u - 8, v - 8, u + 8, v + 8), fill=color, outline="black", width=2)
    villages = [s for s in sorted(SEEDS.values()) if s[2] == "civic" and on_map(s[0], s[1], 60)]
    named = [t0[:2] for t0 in TOWN_AT]
    words = iter(VILLAGE_NAMES)
    for x, z, _ in villages:
        u, v = at((x, z))
        d.ellipse((u - 7, v - 7, u + 7, v + 7), fill=(235, 190, 255), outline="black", width=2)
        if all(math.hypot(x - a, z - b) > 1050 for a, b in named):
            word = next(words, None)
            if word:
                named.append((x, z))
                far(d, (u, v), word, 21, side, 8, (225, 160, 255))
    for x, z, _, kind, name in TOWN_AT:
        far(d, at((x, z)), name, 34, side, 13, (255, 90, 80) if kind != "port" else (170, 176, 190))
    text(d, at((2500, 3560)), "Bayanihan Bay", 40, (190, 222, 255))
    for x, z, words_ in RIVERS:
        text(d, at((x, z)), words_, 22, (170, 214, 255))
    for x, z, words_ in ROADS:
        text(d, at((x, z)), words_, 22, (255, 226, 120))
    for box in (ZOOM1, ZOOM2):
        (a, b), (c, e) = at((box[0] - box[2] / 2, box[1] - box[2] / 2)), at((box[0] + box[2] / 2, box[1] + box[2] / 2))
        d.rectangle((a, b, c, e), outline="white", width=4)

    land = dry.sum()
    share = {u: 100 * ((use == i) & dry).sum() / land for u, i in index.items()}
    print("land %.1f%% of the square; shares %s" % (100 * land / n / n, {u: round(float(s), 1) for u, s in share.items()}))
    cell = SIZE / n

    def within(mask, m):
        out = mask.copy()
        r = int(m / cell)
        pad = np.pad(mask, r)
        for a in range(-r, r + 1, 2):
            w = int(math.sqrt(r * r - a * a))
            for b in range(-w, w + 1, 2):
                out |= pad[r + a:r + a + n, r + b:r + b + n]
        return 100 * (out & dry).sum() / land
    spots = np.zeros((n, n), bool)
    for b in t["buildings"]:
        spots[min(int((b["z"] + SIZE / 2) / cell), n - 1), min(int((b["x"] + SIZE / 2) / cell), n - 1)] = True
    ground = np.isin(use, [index["lot"], index["farm"]]) & dry
    print("within 100 / 200 m of a building or open ground %.1f / %.1f%%" % (within(spots | ground, 100), within(spots | ground, 200)))
    civic = np.isin(use, [index["civic"], index["town"], index["downtown"]])
    print("within 100/200 m of a building %.1f / %.1f%%; within 300/500 m of open ground %.1f / %.1f%%; within 500 / 800 m of a centre %.1f / %.1f%%"
          % (within(spots, 100), within(spots, 200), within(ground, 300), within(ground, 500), within(civic, 500), within(civic, 800)))
    long = lambda ls: sum(math.dist(a, b) for l in ls for a, b in zip(l, l[1:]) if on_map(*a) and on_map(*b)) / 1000
    print("km of main road %.0f, street %.0f, river %.0f; bridges real %d, added %d; barangay centres %d"
          % (long(lines), long(minor), long(_ways(elements, "waterway", ("river",))), len(real), len(added), len(villages)))
    rows = [("box", COLORS[u], "%s  %d%%" % (LABEL[u], round(share[u]))) for u in names]
    rows += [("box", SEA, "Sea"), ("box", WATER, "River, creek and pond"), ("head", None, "Roads"),
             ("line", ((255, 214, 70), 9), "Main road (real)"), ("line", ((250, 250, 250), 4), "Street (real)"),
             ("mark", (255, 60, 170), "Bridge, where a road crosses a river (%d)" % len(real)),
             ("mark", (120, 255, 190), "Bridge we add (%d)" % len(added)), ("head", None, "Places"),
             ("dot", (255, 90, 80), "Downtown or district centre (%d)" % (len(TOWN_AT) - 1)),
             ("dot", (170, 176, 190), "Port (1)"),
             ("dot", (225, 160, 255), "Barangay centre (%d)" % len(villages)), ("head", None, "How to read it"),
             ("text", None, "Shares are of the land, without sea and rivers."),
             ("text", None, "Dark specks are the %s buildings that the map" % format(len(t["buildings"]), ",")),
             ("text", None, "converter placed in a trial run."),
             ("text", None, "White squares: the two close-up pictures."),
             ("text", None, "Every place name is made up.")]
    out = frame(img, "Bayanihan Bay, 8 x 8 km", "North is up. One square is 1 km.", rows)
    out.save(os.path.join(SHOTS, "city_plan.png"))


def zoom(elements, t, box, path, title, grid):
    cx, cz, span = box
    side = 1900
    k = side / span
    x0, z0 = cx - span / 2, cz - span / 2
    at = lambda p: ((p[0] - x0) * k, (p[1] - z0) * k)
    seen = lambda x, z, m=60: x0 - m < x < x0 + span + m and z0 - m < z < z0 + span + m
    close = span <= 600
    cells = _cells(_ways(elements, "highway", MAJOR))
    n = 475
    grass = np.array((118, 128, 84), float)
    ground = np.array([[COLORS[use_at(x0 + (u + 0.5) / n * span, z0 + (v + 0.5) / n * span, cells)] for u in range(n)] for v in range(n)], float)
    img = Image.fromarray((ground * (0.13 if close else 0.42) + grass * (0.87 if close else 0.58)).astype(np.uint8)).resize((side, side), Image.NEAREST)
    d = ImageDraw.Draw(img)

    def rect(x, z, w, h, **how):
        a, b = at((x, z)), at((x + w, z + h))
        d.rectangle((a[0], a[1], b[0], b[1]), **how)
    for x, z, w, h in t["soil"]:
        if seen(x, z):
            rect(x, z, w, h, fill=(120, 86, 56))
    for x, z, w, h in t["water"]:
        if seen(x, z):
            rect(x, z, w, h, fill=SEA if LAND["sea"].has(x, z) else WATER)
    road = (176, 172, 162)
    for a, b in alleys(_ways(elements, "highway", MAJOR), cells):
        if seen(*a, 150):
            d.line((at(a), at(b)), fill=road, width=max(2, round(osm.ALLEY_WIDE * k)))
    for e in elements:  # smooth lines, as the game draws them; the map file has steps of 1 m
        wide = osm.ROADS.get(e.get("tags", {}).get("highway")) if e["type"] == "way" else None
        if wide and e.get("geometry"):
            l = osm._line(e["geometry"])
            if any(seen(*p, 400) for p in l):
                d.line([at(p) for p in l], fill=road, width=max(2, round(wide * k)), joint="curve")
    if close:
        for ax, az, bx, bz in t["walls"]:
            if seen(ax, az):
                d.line((at((ax, az)), at((bx, bz))), fill=(84, 82, 78), width=2)
    for b in t["buildings"]:
        if not seen(b["x"], b["z"]):
            continue
        color = LOOK_COLOR.get(b["look"], (226, 214, 186))
        rect(b["x"], b["z"], b["w"], b["d"], fill=color, outline=(40, 34, 30), width=2 if close else 1)
        if close:
            x, z, w, h, side_, door = b["x"], b["z"], b["w"], b["d"], b["side"], b["door"]
            dark = tuple(int(c * 0.72) for c in color)
            if w > h:
                d.line((at((x + 1, z + h / 2)), at((x + w - 1, z + h / 2))), fill=dark, width=3)
            else:
                d.line((at((x + w / 2, z + 1)), at((x + w / 2, z + h - 1))), fill=dark, width=3)
            u, v = {"s": (x + door, z + h), "n": (x + door, z), "e": (x + w, z + door), "w": (x, z + door)}[side_]
            p = at((u, v))
            d.rectangle((p[0] - 4, p[1] - 4, p[0] + 4, p[1] + 4), fill=(255, 255, 255), outline="black")
    r = 2.0 * k if close else 2.5
    for x, z in t["trees"]:
        if seen(x, z):
            u, v = at((x, z))
            d.ellipse((u - r, v - r, u + r, v + r), fill=(40, 98, 48), outline=(24, 62, 30))
    for c in t["vehicles"]:
        if seen(c["x"], c["z"]):
            u, v = at((c["x"], c["z"]))
            s, q = math.sin(c["rot"]), math.cos(c["rot"])
            a, b = max(2.2 * k, 3.5), max(1.0 * k, 2)
            d.polygon([(u + s * a * i + q * b * j, v + q * a * i - s * b * j) for i, j in ((1, 1), (1, -1), (-1, -1), (-1, 1))],
                      fill=(70, 220, 255), outline="black")
    for m in range(math.ceil(x0 / grid) * grid, int(x0 + span), grid):
        d.line((at((m, z0)), at((m, z0 + span))), fill=(0, 0, 0))
    for m in range(math.ceil(z0 / grid) * grid, int(z0 + span), grid):
        d.line((at((x0, m)), at((x0 + span, m))), fill=(0, 0, 0))
    put = []
    for b in sorted(t["buildings"], key=lambda b: -b["w"] * b["d"]):
        word = SHOWN.get(b["look"])
        x, z = b["x"] + b["w"] / 2, b["z"] + b["d"] / 2
        if not word or not seen(x, z, -15):
            continue
        size = 24 if close else 19
        wide = d.textlength(word, font=font(size))
        u, v = at((x, z))
        u, v = min(max(u - wide / 2, 6), side - wide - 6), v - size / 2
        if all(u > a + w + 6 or u + wide + 6 < a or abs(v - c) > size + 6 for a, c, w in put):
            put.append((u, v, wide))
            text(d, (u, v), word, size, edge=3)
    inside = [b for b in t["buildings"] if seen(b["x"], b["z"], 0)]
    rows = [("box", color, name) for name, (color, _) in GROUPS.items()]
    rows += [("box", road, "Street"), ("box", WATER, "River or pond"), ("box", SEA, "Sea"), ("box", (120, 86, 56), "Farm plot"),
             ("dot", (40, 98, 48), "Tree"), ("mark", (70, 220, 255), "Vehicle")]
    if close:
        rows += [("mark", (255, 255, 255), "Front door"), ("line", ((84, 82, 78), 3), "Yard fence")]
    rows += [("head", None, "On this picture"), ("text", None, "%s buildings." % format(len(inside), ",")),
             ("text", None, "Placed by the map converter in a trial run."),
             ("text", None, "The ground is tinted with the patch colour"), ("text", None, "of the 8 km plan."),
             ("text", None, "New buildings are boxes of their planned size.")]
    frame(img, title, "North is up. One square is %d m." % grid, rows).save(path)
    print("%s: %d buildings" % (os.path.basename(path), len(inside)))


ZOOM1 = (1250, 1950, 2000)
ZOOM2 = (1300, 2690, 500)


def main():
    elements, real, added = prepare()
    if "--map" in sys.argv:
        make_map(elements)
        return
    if "--build" in sys.argv or not os.path.exists(os.path.join(TRIAL, "map.json")):
        build(elements)
    t = trial()
    os.makedirs(SHOTS, exist_ok=True)
    overview(elements, real, added, t)
    zoom(elements, t, ZOOM1, os.path.join(SHOTS, "city_plan_zoom1.png"), "Lumang Bayan, 2 x 2 km", 500)
    zoom(elements, t, ZOOM2, os.path.join(SHOTS, "city_plan_zoom2.png"), "Lumang Bayan, 500 x 500 m", 100)


if __name__ == "__main__":
    main()
