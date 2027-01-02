"""Hagdang Ulap for tools/osm_convert.py (--map ulap): buildings, small places, vehicles, trees and the map files.
The land comes from tools/banaue_patches.py; docs/superpowers/specs/2026-12-31-banaue-design.md says what goes where.
Every name is made up (tools/banaue_preview.py); none is read from OpenStreetMap."""
import math
import os
import random
import time
import zlib

import numpy as np

import banaue_extras as extras
import banaue_patches as patches
import banaue_preview as preview

SIZE, HALF, CHUNK = patches.SIZE, patches.HALF, patches.CHUNK
REV = 1  # map.json "rev" of this map
# The mountain buildings, and what stands in for one that the templates do not have.
FALLBACK = {"bale": "nipa_hut", "granary": "shack", "lodge": "boarding_house", "view_deck": "carinderia",
            "trail_shed": "camp_hut", "town_hall": "city_hall", "ranger_station": "barangay_hall",
            "carving_workshop": "hardware_store", "sawmill_shed": "warehouse"}
HOUSES = (("bale", 40), ("single_econ", 16), ("bungalow", 14), ("house_two", 14), ("farmhouse", 10),
          ("sari_sari_house", 4), ("granary", 12))
ROAD_HOUSES = (("single_econ", 18), ("bungalow", 14), ("house_two", 16), ("townhouse", 8), ("bale", 8),
               ("sari_sari_house", 14), ("carinderia", 12), ("lodge", 5), ("hardware_store", 4), ("pharmacy", 2),
               ("view_deck", 2), ("carving_workshop", 2))
TOWN_ONCE = ("town_hall", "police_station", "fire_station", "public_market", "school_2f", "parish_church", "hospital",
             "covered_court", "barangay_hall", "jeepney_terminal", "pharmacy", "pharmacy", "hardware_store",
             "hardware_store", "bakery", "convenience_store", "water_station", "carving_workshop")
TOWN_HOUSES = (("house_two", 20), ("townhouse", 16), ("bungalow", 14), ("single_econ", 12), ("shophouse", 12),
               ("sari_sari_house", 10), ("carinderia", 7), ("lodge", 7), ("boarding_house", 2))
LARGE_VILLAGE = ("barangay_hall", "school_2f", "covered_court", "chapel", "health_station", "sari_sari_house",
                 "sari_sari_house", "sari_sari_house")
SMALL_VILLAGE = ("school_2f", "covered_court", "health_station")  # one or two in turn
# About how many buildings each part of the map gets.
TOWN, ROADSIDE, LONE = 250, 900, 450
HAMLET = (6, 14)
TREES = {"deep forest": 1.0, "woodlot": 0.5, "river and rock": 0.2, "hamlet": 0.1, "village": 0.08, "clearing": 0.1,
         "roadside": 0.09, "town": 0.04, "old terraces": 0.08, "terraces": 0.012}  # of the 36 places of a chunk
PLAIN_VEHICLES = ("sedan", "tricycle", "jeepney", "van")
SHIFTS = sorted(((dx, dz) for dx in range(-6, 7, 2) for dz in range(-6, 7, 2)), key=lambda o: (o[0] ** 2 + o[1] ** 2, o))


def _pick(table, roll):
    left = roll % sum(n for _, n in table)
    for name, parts in table:
        left -= parts
        if left < 0:
            return name
    return table[-1][0]


def _grown(mask, m):
    """`mask` grown by m cells each way (a square)."""
    for axis in (0, 1):
        out = mask.copy()
        for k in range(1, m + 1):
            a = [slice(None)] * 2
            b = [slice(None)] * 2
            a[axis], b[axis] = slice(k, None), slice(None, -k)
            out[tuple(a)] |= mask[tuple(b)]
            out[tuple(b)] |= mask[tuple(a)]
        mask = out
    return mask


def _rects(osm, mask):
    """[x, z, w, d] rects that cover a SIZE x SIZE bool mask, none across a chunk border."""
    cells = osm._Cells(HALF)
    rows = np.packbits(mask, axis=1, bitorder="little").view("<u4")
    side = SIZE // CHUNK
    full = rows.reshape(side, CHUNK, side)
    for k, i in zip(*np.nonzero(full.any(axis=1))):
        cells.chunks[(int(i) - side // 2, int(k) - side // 2)] = full[k, :, i].tolist()
    return cells.rects()


class _Town:
    """The ways, what is built on the ground, and the places along the ways where a building may stand."""

    def __init__(self, osm, p, masks, lines):
        self.osm, self.p, self.masks = osm, p, masks
        self.catalog = osm.Catalog()
        self.ways = masks["roads"] | masks["tracks"] | masks["trails"] | masks["water"]
        self.built = np.zeros((SIZE, SIZE), bool)
        self.spots = []  # (template name, x, z)
        self.missing = set()
        self.looks = {}
        for name in sorted(set(osm.TEMPLATES) - set(extras.OWN)):
            self.looks.setdefault(osm.TEMPLATES[name]["look"], []).append(name)
        self.along = []  # (x, z, tx, tz, half width, kind, land use)
        self.near = {}  # 64 m bucket -> indices into along
        for kind, some in lines.items():
            for line in some:
                for x, z, tx, tz in patches.walk(line, 4.0):
                    if patches.inside(x, z, 40):
                        self.near.setdefault((int(x // 64), int(z // 64)), []).append(len(self.along))
                        self.along.append((x, z, tx, tz, patches.WIDTH[kind] / 2, kind, patches.use_at(p, x, z)))

    def around(self, x, z, reach):
        """The places along the ways within `reach` of (x, z), the nearest first."""
        found = []
        for i in range(int((x - reach) // 64), int((x + reach) // 64) + 1):
            for k in range(int((z - reach) // 64), int((z + reach) // 64) + 1):
                for n in self.near.get((i, k), ()):
                    d = math.hypot(self.along[n][0] - x, self.along[n][1] - z)
                    if d <= reach:
                        found.append((d, n))
        return [self.along[n] for _, n in sorted(found)]

    def fits(self, x0, z0, x1, z1, verge, lot):
        if x0 < -HALF + 8 or z0 < -HALF + 8 or x1 > HALF - 8 or z1 > HALF - 8:
            return False
        return not self.ways[patches.clip(x0 - verge, z0 - verge, x1 + verge + 1, z1 + verge + 1)].any() \
            and not self.built[patches.clip(x0 - lot, z0 - lot, x1 + lot + 1, z1 + lot + 1)].any()

    def name(self, look, roll, side):
        if look not in self.looks:
            self.missing.add(look)
            look = FALLBACK[look]
        names = self.looks[look]
        return names[roll % len(names)] + "@" + side

    def put(self, name, x, z):
        shape = self.catalog.shape(name)
        w, d = shape["size"]
        self.built[patches.clip(x, z, x + w + 1, z + d + 1)] = True
        for px, pz in shape["pumps"]:
            self.built[patches.clip(x + px - 1, z + pz - 1, x + px + 2, z + pz + 2)] = True
        self.spots.append((name, x, z))

    def stand(self, look, point, roll, lot=2, signs=None, extras=(0, 2, 5), whole=False):
        """True if a building of `look` could be put beside a place along a way, its front towards it."""
        px, pz, tx, tz, half = point[:5]
        for sign in signs or ((1, -1) if roll & 1 else (-1, 1)):
            nx, nz = tz * sign, -tx * sign
            name = self.name(look, roll >> 3, self.osm._facing(-nx, -nz))
            shape = self.catalog.shape(name)
            w, d = shape["size"]
            deep = d if abs(nz) >= abs(nx) else w
            spots = []
            for extra in extras:
                reach = half + 1 + deep / 2 + extra + abs(nx * nz) * min(w, d)  # a slanted way needs more room
                spots.append((math.floor(px + nx * reach - w / 2 + 0.5), math.floor(pz + nz * reach - d / 2 + 0.5)))
            # One chunk only: the game draws a building that is cut by a chunk border with flat roofs.
            tries = [(x + dx, z + dz) for x, z in spots for dx, dz in SHIFTS
                     if self.osm._one_chunk(shape, x + dx, z + dz)]
            if max(w, d) > 12 and not whole:  # a big one may cross, if it has to
                tries += spots
            for x, z in tries:
                x1 = max([x + w] + [x + math.ceil(a) for a, _ in shape["pumps"]])
                z1 = max([z + d] + [z + math.ceil(b) for _, b in shape["pumps"]])
                if self.fits(x, z, x1, z1, 1, lot):
                    self.put(name, x, z)
                    return True
        return False

    def stand_near(self, look, x, z, reach, roll, lot=2, kinds=None, whole=False):
        """Puts a building of `look` on the nearest free place along a way within `reach` of (x, z)."""
        return any(self.stand(look, q, roll + n * 7919, lot, extras=(0, 3, 8, 14), whole=whole)
                   for n, q in enumerate(self.around(x, z, reach)) if not kinds or q[5] in kinds)

    def fill(self, points, table, wanted, tag, lot=2):
        """Houses of `table` on the places `points` until there are `wanted` more."""
        placed = 0
        for n, q in enumerate(points):
            if placed >= wanted:
                break
            roll = zlib.crc32(("%s %d %d %d" % (tag, q[0], q[1], n)).encode())
            placed += self.stand(_pick(table, roll >> 8), q, roll, lot)
        return placed


def _lanes(p):
    """{kind: [polyline]} of the short lanes that give the town, the villages and the hamlets room along a way."""
    out = {"side": [], "trails": []}

    def lane(kind, x, z, angle, reach):
        dx, dz = math.cos(angle) * reach, math.sin(angle) * reach
        out[kind].append([(x - dx, z - dz), (x, z), (x + dx, z + dz)])

    tx, tz = p["town_x"], p["town_z"]
    turn = random.Random("town lanes").uniform(0, math.pi / 2)
    for k in range(-3, 4):  # a loose grid
        off = k * 70.0
        half = math.sqrt(max(260.0 ** 2 - off ** 2, 0.0))
        lane("side", tx - math.sin(turn) * off, tz + math.cos(turn) * off, turn, half)
    lane("side", tx, tz, turn + math.pi / 2, 260.0)
    for name, x, z in p["first"] + p["added"]:
        if name == "Mangkok Palay":
            kind = "trails"
        else:
            kind = "side"
        rng = random.Random("village lanes " + name)
        angle = rng.uniform(0, math.pi)
        reach = 110.0 if (name, x, z) in p["first"] else 80.0
        lane(kind, x, z, angle, reach)
        lane(kind, x, z, angle + math.pi / 2, reach * 0.7)
    for n, use in sorted(p["use"].items()):
        x, z = p["seeds"][n][:2]
        if use == "hamlet" and patches.inside(x, z, 120) and patches.use_at(p, x, z) == "hamlet":
            rng = random.Random("hamlet lane %d %d" % p["seeds"][n][2:])
            angle = rng.uniform(0, math.pi)
            lane("trails", x, z, angle, 60.0)
            lane("trails", x, z, angle + math.pi / 2, 40.0)
    return out


def _settle(t):
    """Places every building. Returns what else the places need: pools, soil plots and where vehicles wait."""
    p = t.p
    pools, plots, waits = [], [], {"motorcycle": [], "quad": [], "jeep": [], "pickup": [], "other": []}
    named = {name: (x, z) for name, x, z in p["places"]}

    def near_last(kind, count):
        name, x, z = t.spots[-1]
        waits[kind] += [(name, x, z)] * count

    def once(look, x, z, reach, tag, kinds=None, lot=2):
        if t.stand_near(look, x, z, reach, zlib.crc32(("once %s %s" % (tag, look)).encode()), lot, kinds):
            return True
        print("no room for a %s at %s" % (look, tag))
        return False

    # The town: public buildings nearest the middle first.
    tx, tz = p["town_x"], p["town_z"]
    before = len(t.spots)
    for n, look in enumerate(TOWN_ONCE):
        if once(look, tx, tz, preview.TOWN[2], "town %d" % n) and look in ("town_hall", "fire_station"):
            near_last("jeep", 4)
    points = [q for q in t.around(tx, tz, preview.TOWN[2]) if q[5] != "trails"]
    t.fill(points, TOWN_HOUSES, TOWN - (len(t.spots) - before), "town")

    # Real places.
    x, z = named["Cloud View Deck"]
    for look, count in (("view_deck", 1), ("lodge", 2), ("sari_sari_house", 1), ("carving_workshop", 1)):
        for n in range(count):
            if once(look, x, z, 200, "deck %d" % n) and look in ("view_deck", "lodge"):
                near_last("quad", 4)
    x, z = named["Old Village Museum"]
    for n in range(8):
        once("bale" if n < 6 else "granary", x, z, 140, "museum %d" % n, lot=4)
    x, z = named["Fuel stop"]
    once("gas_station", x, z, 250, "fuel stop", ("main", "side"))
    x, z = named["Mangkok Trailhead"]
    for look in ("trail_shed", "sari_sari_house", "carinderia"):
        if once(look, x, z, 200, "trailhead"):
            near_last("motorcycle", 3)
    x, z = named["Fish hatchery"]
    once("trail_shed", x, z, 150, "hatchery")
    pools += [(x + dx, z + dz, 6) for dx in (-14, 0, 14) for dz in (20, 32)]
    x, z = named["Malamig Pool"]
    once("trail_shed", x, z, 120, "pool")
    pools.append((x, z, 13))
    x, z = named["Belo Falls"]
    once("trail_shed", x, z, 120, "falls")
    pools.append((x, z, 16))

    # Villages: the hall and the school first, then houses.
    for n, (name, x, z) in enumerate(p["first"] + p["added"]):
        large = n < len(p["first"])
        before = len(t.spots)
        turn = n - len(p["first"])
        if large:
            public = LARGE_VILLAGE
        else:
            public = (("barangay_hall", "chapel")[turn % 2], SMALL_VILLAGE[turn % 3], "sari_sari_house") \
                + ((SMALL_VILLAGE[(turn + 1) % 3],) if turn % 4 == 0 else ())
        reach = 220 if large else 170
        for i, look in enumerate(public):
            if once(look, x, z, reach, "%s %d" % (name, i)) and look == "health_station":
                near_last("jeep", 1)
        houses = 24 if large else random.Random("village " + name).randint(9, 13)
        t.fill(t.around(x, z, reach), HOUSES, houses, name, lot=3)
        mine = t.spots[before:]
        rng = random.Random("village vehicles " + name)
        waits["motorcycle"] += rng.sample(mine, min(len(mine), 3))
        waits["pickup"] += rng.sample(mine, min(len(mine), 1))

    # Along the national road.
    road = [q for q in t.along if q[5] == "main" and q[6] == "roadside"]
    random.Random("roadside").shuffle(road)
    placed = t.fill(road, ROAD_HOUSES, ROADSIDE, "road")
    print("%d buildings along the national road" % placed)
    waits["other"] += random.Random("road vehicles").sample(t.spots[-placed:], min(placed, 60))
    waits["pickup"] += random.Random("road pickups").sample(t.spots[-placed:], min(placed, 20))

    # Fuel stations along the road, beside the one at the Fuel stop.
    fuel = [named["Fuel stop"]]
    for q in sorted(road, key=lambda q: zlib.crc32(b"fuel %d %d" % (int(q[0]), int(q[1])))):
        if len(fuel) == 5:
            break
        if all(math.dist(q[:2], f) > 1500 for f in fuel) and t.stand("gas_station", q, len(fuel)):
            fuel.append((q[0], q[1]))

    # Army checkpoints and a stranded bus on the road, the ranger stations at the edge of the deep forest, sawmills.
    rng = random.Random("larger")
    spread = []

    def larger(look, uses, kinds, count, vehicles):
        places = [q for q in t.along if q[5] in kinds and q[6] in uses]
        rng.shuffle(places)
        done = 0
        for q in places:
            if done == count:
                break
            if all(math.hypot(q[0] - a, q[1] - b) > 900 for a, b in spread) and t.stand(look, q, rng.randrange(1 << 30)):
                spread.append((q[0], q[1]))
                done += 1
                for kind, n in vehicles:
                    near_last(kind, n)
        if done < count:
            print("only %d of %d %s" % (done, count, look))

    larger("ranger_station", ("deep forest",), ("tracks", "side", "trails"), 2, (("quad", 8), ("jeep", 6)))
    larger("sawmill_shed", ("woodlot", "deep forest"), ("tracks", "side"), 2, (("quad", 4), ("pickup", 3)))
    larger("carving_workshop", ("hamlet", "roadside"), ("main", "side"), 2, (("motorcycle", 1),))
    larger("tarp_tent", ("roadside",), ("main",), 2, (("jeep", 5), ("other", 1)))

    # Hamlets.
    hamlets = 0
    for n, use in sorted(p["use"].items()):
        x, z, i, k = p["seeds"][n]
        if use != "hamlet" or not patches.inside(x, z, 60):
            continue
        rng = random.Random("hamlet %d %d" % (i, k))
        points = [q for q in t.around(x, z, 200) if q[6] == "hamlet"]
        before = len(t.spots)
        t.fill(points, HOUSES, rng.randint(*HAMLET), "hamlet %d %d" % (i, k), lot=4)
        mine = t.spots[before:]
        if not mine:
            continue
        hamlets += 1
        t.fill(points, (("granary", 1),), 1, "granary %d %d" % (i, k), lot=4)
        if rng.random() < 0.9:
            waits["motorcycle"].append(rng.choice(mine))
        if rng.random() < 0.25:
            waits["jeep" if rng.random() < 0.4 else "pickup"].append(rng.choice(mine))
        for name, hx, hz in rng.sample(mine, min(len(mine), 4)):  # gardens
            w, d = t.catalog.shape(name)["size"]
            plots.append((hx + w + 2, hz, 6, 8))
    print("%d hamlets" % hamlets)

    # Terraces: a granary or two. Clearings and old terraces: farm plots.
    for n, use in sorted(p["use"].items()):
        x, z, i, k = p["seeds"][n]
        if not patches.inside(x, z, 60):
            continue
        rng = random.Random("open %d %d" % (i, k))
        if use == "terraces":
            t.fill([q for q in t.around(x, z, 150) if q[6] == "terraces"], (("granary", 3), ("bale", 1)),
                   rng.randint(1, 3), "terrace %d %d" % (i, k), lot=6)
        elif use == "clearing":
            for _ in range(rng.randint(1, 3)):
                plots.append((int(x) + rng.randint(-60, 60), int(z) + rng.randint(-60, 60), rng.randint(10, 18),
                              rng.randint(10, 18)))

    # Small places to find, one in a patch without houses.
    found = {}
    for n, (kind, x, z) in enumerate(p["small"]):
        before = len(t.spots)
        looks = {"trail shed": ("trail_shed",), "granaries": ("granary", "granary", "granary"),
                 "woodcutters' camp": ("camp_hut", "camp_hut", "tarp_tent"), "spring and weir": ("trail_shed",),
                 "evacuee camp": ("tarp_tent", "tarp_tent", "tarp_tent", "tarp_tent"), "hunters' hut": ("camp_hut",),
                 "landslide wreck": ("tarp_tent",), "lone farmhouse": ("farmhouse",)}[kind]
        for i, look in enumerate(looks):
            t.stand_near(look, x, z, 120, zlib.crc32(("small %d %d" % (n, i)).encode()))
        if len(t.spots) == before:
            continue
        found[kind] = found.get(kind, 0) + 1
        name, sx, sz = t.spots[before]
        if kind == "spring and weir":
            pools.append((sx - 7, sz - 7, 5))
        elif kind == "lone farmhouse":
            waits["motorcycle"].append(t.spots[before])
        elif kind == "landslide wreck":
            waits["other"].insert(0, t.spots[before])  # the buried jeepney
    print("small places: %s of %d" % (found, len(p["small"])))

    # Lone houses in the woods and clearings.
    woods = [q for q in t.along if q[5] in ("trails", "tracks") and q[6] in ("woodlot", "clearing", "old terraces")]
    random.Random("lone").shuffle(woods)
    apart, lone = [], []
    for q in woods:
        if len(apart) >= LONE - sum(found.values()) * 2:
            break
        if all(math.hypot(q[0] - a, q[1] - b) > 90 for a, b in apart):
            if t.stand(_pick(HOUSES, zlib.crc32(b"lone %d %d" % (int(q[0]), int(q[1])))), q, len(apart) * 31 + 7, 4):
                apart.append((q[0], q[1]))
                lone.append(t.spots[-1])
    print("%d lone houses" % len(lone))
    waits["motorcycle"] += random.Random("lone vehicles").sample(lone, min(len(lone), 40))
    return pools, plots, waits


def _solid(t, land_walls, spots):
    """The ground nobody walks: water, terrace walls, building walls and what stands indoors."""
    solid = t.masks["water"].copy()
    solid |= land_walls
    for name, x, z in spots:
        shape = t.catalog.shape(name)
        for x0, z0, x1, z1 in shape["walls"]:
            solid[patches.clip(x + x0, z + z0, x + max(x1, x0 + 1), z + max(z1, z0 + 1))] = True
        for cx, cz in shape["containers"]:
            solid[patches.clip(x + cx, z + cz, x + cx + 1, z + cz + 1)] = True
    return solid


class _Bytes:
    """The rows of a bool mask as the bytes that osm_convert._Areas reads, one at a time."""

    def __init__(self, mask):
        self.mask = mask

    def __iter__(self):
        return (row.tobytes() for row in self.mask)


def _wall_mask(pieces, steps):
    """The cells the terrace walls block, as map_data.terrace_cells works them out."""
    out = np.zeros((SIZE, SIZE), bool)
    for some in pieces.values():
        for x0, z0, x1, z1 in some:
            n = max(1, math.ceil(math.hypot(x1 - x0, z1 - z0) / 0.2))
            for i in range(n + 1):
                out[math.floor(z0 + (z1 - z0) * i / n) + HALF, math.floor(x0 + (x1 - x0) * i / n) + HALF] = True
    for some in steps.values():
        for x, z, nx, nz in some:
            for off in (-0.8, 0.0, 0.8):
                out[math.floor(z + nz * off) + HALF, math.floor(x + nx * off) + HALF] = False
    return out


def _vehicles(osm, t, areas, blocked, waits, spawns):
    """About 550 vehicles: beside the houses that `waits` names, the plain ones also along the road."""
    _, type_hp = osm._vehicle_table()
    rng = random.Random("mountain vehicles")
    taken = blocked.copy()
    out = []

    def add(kind, x, z, rot):
        fuel = rng.uniform(0, 1) if rng.random() < 0.7 else rng.uniform(2, 8)
        out.append({"x": round(x, 1), "z": round(z, 1), "rot": round(rot, 3), "type": kind, "fuel": round(fuel, 1),
                    "hp": round(type_hp.get(kind, 100.0) * rng.uniform(0.6, 1.0), 1)})
        taken[patches.clip(int(x) - 3, int(z) - 3, int(x) + 4, int(z) + 4)] = True

    def free(x, z, r):
        return patches.inside(x, z, 10) and not taken[patches.clip(x - r, z - r, x + r + 1, z + r + 1)].any() \
            and all(areas.at(x + a, z + b) == areas.main for a in (-r, 0, r) for b in (-r, 0, r))

    def beside(kind, spot):
        name, x, z = spot
        w, d = t.catalog.shape(name)["size"]
        places = [(x - 3, z + d // 2, 0.0), (x + w + 3, z + d // 2, 0.0), (x + w // 2, z - 3, math.pi / 2),
                  (x + w // 2, z + d + 3, math.pi / 2), (x - 3, z - 3, 0.0), (x + w + 3, z + d + 3, math.pi / 2),
                  (x - 5, z + d // 2, 0.0), (x + w + 5, z + d // 2, 0.0)]
        rng.shuffle(places)
        for px, pz, rot in places:
            if free(px, pz, 2):
                add(kind, px + 0.5, pz + 0.5, rot)
                return True
        return False

    # Every start has a fuelled motorcycle beside it.
    for x, z in spawns:
        for dx, dz in ((6, 0), (-6, 0), (0, 6), (0, -6), (8, 4), (-8, -4), (4, 8), (-4, -8), (10, 0), (0, 10),
                       (3, 0), (-3, 0), (0, 3), (0, -3), (12, 0), (-12, 0)):
            if free(x + dx, z + dz, 1):
                add("motorcycle", x + dx + 0.5, z + dz + 0.5, 0.0)
                out[-1]["fuel"] = 10.0
                break
    wanted = {"motorcycle": 220, "quad": 40, "jeep": 60, "pickup": 60, "other": 170}
    for kind, count in wanted.items():
        spots = list(waits[kind])
        if kind != "other":
            rng.shuffle(spots)
        done = sum(v["type"] == kind for v in out)
        extra = list(t.spots)
        rng.shuffle(extra)
        for n, spot in enumerate(spots + ([] if kind == "other" else extra)):
            if done >= count:
                break
            real = ("jeepney" if n == 0 else rng.choice(PLAIN_VEHICLES)) if kind == "other" else kind
            done += beside(real, spot)
    # The rest of the plain ones stand on the road, tricycles and jeepneys mostly in town.
    have = sum(v["type"] in PLAIN_VEHICLES for v in out)
    town = [q for q in t.around(t.p["town_x"], t.p["town_z"], preview.TOWN[2]) if q[5] != "trails"]
    road = [q for q in t.along if q[5] == "main"]
    rng.shuffle(town)
    rng.shuffle(road)
    for points, table, count in ((town, ("tricycle", "tricycle", "jeepney", "jeepney", "sedan", "van"), 70),
                                 (road, ("sedan", "sedan", "van", "jeepney", "tricycle"), wanted["other"] - have)):
        done = 0
        for px, pz, tx, tz, half in (q[:5] for q in points):
            if done >= count or have + done >= wanted["other"]:
                break
            x, z = math.floor(px + tz * half / 2), math.floor(pz - tx * half / 2)
            if t.masks["roads"][z + HALF, x + HALF] and free(x, z, 2):
                add(rng.choice(table), x + 0.5, z + 0.5, math.atan2(tx, tz))
                done += 1
        have += done
    return out, taken


def _spawns(t, areas, blocked):
    """A start on the road in each of eight villages far from each other, the town first."""
    places = [(t.p["town_x"], t.p["town_z"])] + [(x, z) for name, x, z in t.p["first"] + t.p["added"]
                                                 if name != "Mangkok Palay" and max(abs(x), abs(z)) < HALF * 0.75]
    chosen = []
    while places and len(chosen) < 8:
        best = places[0] if not chosen else max(places, key=lambda c: min(math.dist(c, s) for s in chosen))
        places.remove(best)
        for q in t.around(best[0], best[1], 120):
            x, z = math.floor(q[0]), math.floor(q[1])
            if q[5] != "trails" and areas.at(x, z) == areas.main and \
                    not blocked[patches.clip(x - 2, z - 2, x + 3, z + 3)].any():
                chosen.append((x, z))
                break
    return [list(c) for c in chosen]


def _trees(p, clear):
    """[[x, z]] of the trees, thick in the deep forest. `clear`: cells a tree may not touch."""
    step = CHUNK / 6
    n = int(SIZE / step)
    rng = np.random.default_rng(zlib.crc32(b"mountain trees"))
    base = (np.arange(n) * step) - HALF
    x = np.floor(base[None, :] + rng.uniform(0.5, step - 0.5, (n, n)))
    z = np.floor(base[:, None] + rng.uniform(0.5, step - 0.5, (n, n)))
    ix = np.clip(x.astype(int) + HALF, 2, SIZE - 3)
    iz = np.clip(z.astype(int) + HALF, 2, SIZE - 3)
    share = np.array([TREES[name] for name in p["names"]])[p["land"][iz // preview.GRID, ix // preview.GRID]]
    keep = (rng.random((n, n)) < share) & ~clear[iz, ix]
    return [[float(a) + 0.5 - HALF, float(b) + 0.5 - HALF] for a, b in zip(ix[keep], iz[keep])]


def build(osm, out_dir):
    """Writes Hagdang Ulap to out_dir. `osm` is tools/osm_convert."""
    started = time.time()

    def done(what):
        nonlocal started
        print("%s in %.0f s" % (what, time.time() - started), flush=True)
        started = time.time()

    p = patches.plan()
    done("plan")
    lanes = _lanes(p)
    masks, bridges = patches.ways(osm, p, lanes)
    done("ways, %d bridges %s" % (len(bridges), {k: sum(b["kind"] == k for b in bridges)
                                                 for k in ("concrete", "steel", "hanging", "log")}))
    lines = {"main": p["main"], "side": p["side"] + lanes["side"], "tracks": p["tracks"],
             "trails": p["trails"] + p["made"] + lanes["trails"]}
    t = _Town(osm, p, masks, lines)
    pools, plots, waits = _settle(t)
    patches.pools(masks, pools, _grown(t.built, 2))
    t.ways |= masks["water"]
    done("%d buildings" % len(t.spots))

    h = patches.heights(p)
    road = masks["roads"] | masks["tracks"]
    no_wall = _grown(road | masks["trails"], 1) | _grown(masks["water"], 1) | _grown(t.built, 2)
    pieces, steps = patches.walls(p, h, no_wall, _grown(masks["trails"], 1))
    walls = _wall_mask(pieces, steps)
    done("%d wall pieces, %d steps" % (sum(map(len, pieces.values())), sum(map(len, steps.values()))))

    areas = osm._Areas(_Bytes(_solid(t, walls, t.spots).view(np.uint8)), SIZE)
    kept = [s for s in t.spots if not osm._shut(areas, t.catalog, s)]
    if len(kept) < len(t.spots):
        print("dropped %d buildings that cannot be reached" % (len(t.spots) - len(kept)))
        gone = set(t.spots) - set(kept)
        t.spots = kept
        waits = {kind: [s for s in some if s not in gone] for kind, some in waits.items()}
        areas = osm._Areas(_Bytes(_solid(t, walls, t.spots).view(np.uint8)), SIZE)
    shut = sum(size for area, size in areas.sizes.items() if area != areas.main)
    done("reachability, %d m2 shut in" % shut)

    blocked = masks["water"] | walls | _grown(t.built, 1)
    spawns = _spawns(t, areas, blocked)
    vehicles, taken = _vehicles(osm, t, areas, blocked, waits, spawns)
    done("%d vehicles, %d spawns" % (len(vehicles), len(spawns)))

    soil = np.zeros((SIZE, SIZE), bool)
    for x, z, w, d in plots:
        if t.fits(x, z, x + w, z + d, 1, 1):
            soil[patches.clip(x, z, x + w, z + d)] = True
    paddy = patches.paddies(p, h, ~(_grown(road | masks["trails"] | masks["water"], 1) | _grown(t.built, 2) | soil))
    done("paddies")
    added, walls = extras.add(osm, t, p, h, pieces, steps, walls, soil, paddy, vehicles, _wall_mask, _solid, _grown,
                              _Bytes)
    done("%d tents, huts, cabins and town buildings added" % len(added))
    clear = _grown(road | masks["trails"] | masks["water"] | walls, 1) | _grown(t.built, 2) | soil | (paddy >= 0) \
        | (taken & ~blocked)
    trees = _trees(p, clear)
    done("%d trees" % len(trees))
    contours = patches.shading(p, h, road | masks["trails"] | masks["water"])
    done("height lines")

    chunks = {}

    def chunk(x, z):
        return chunks.setdefault((math.floor(x / CHUNK), math.floor(z / CHUNK)), {})

    for key, mask in (("roads", masks["roads"]), ("tracks", masks["tracks"]), ("trails", masks["trails"]),
                      ("water", masks["water"]), ("soil", soil)):
        for rect in _rects(osm, mask):
            chunk(rect[0], rect[1]).setdefault(key, []).append(rect)
    for tone in range(4):
        for rect in _rects(osm, paddy == tone):
            chunk(rect[0], rect[1]).setdefault("paddy", []).append(rect + [tone])
    for key, found in (("terraces", pieces), ("steps", steps), ("contours", contours)):
        for c, some in found.items():
            chunks.setdefault(c, {})[key] = some
    for br in bridges:
        chunk((br["a"][0] + br["b"][0]) / 2, (br["a"][1] + br["b"][1]) / 2).setdefault("bridges", []).append(br)
    for tree in trees:
        chunk(*tree).setdefault("trees", []).append(tree)
    for v in vehicles:
        chunk(v["x"], v["z"]).setdefault("vehicles", []).append(v)
    side = SIZE // CHUNK
    for cz in range(-side // 2, side // 2):
        for cx in range(-side // 2, side // 2):
            use = patches.use_at(p, cx * CHUNK + CHUNK / 2, cz * CHUNK + CHUNK / 2)
            if use in ("woodlot", "deep forest"):
                chunks.setdefault((cx, cz), {})["forest"] = 1 if use == "woodlot" else 2

    order = lambda s: (s[2], s[1], s[0])
    # The added ones last: a building's id in a save is its place in the list of its chunk.
    spots = sorted(t.spots, key=order) + sorted(added, key=order)
    large = []
    for name, x, z in spots:
        entry = {"template": name, "x": x, "z": z}
        if osm._one_chunk(t.catalog.shape(name), x, z):
            chunk(x, z).setdefault("buildings", []).append(entry)
        else:
            large.append(entry)

    districts = osm.chunk_districts(spots, [], SIZE)
    places = [{"name": name, "x": round(x), "z": round(z)} for name, x, z in
              [("Ulap town", p["town_x"], p["town_z"])] + p["first"] + p["places"] + p["added"]]
    for place in places:
        if place["name"] in extras.CENTRES:
            place["name"] += " town"
    meta = {"name": os.path.basename(os.path.normpath(out_dir)), "theme": "mountain",
            "chunk_min": [-side // 2] * 2, "chunk_max": [side // 2 - 1] * 2, "spawn_points": spawns,
            "zones": osm._zones(districts), "rev": REV, "places": places}
    os.makedirs(out_dir, exist_ok=True)
    templates = {name: t.catalog.template(name) for name, _, _ in spots}
    osm.write_map(out_dir, chunks, large, meta, templates, districts)
    import high_value  # noqa: E402  (it imports osm_convert)
    high_value.patch(out_dir)
    with open(os.path.join(out_dir, "LICENSE.txt"), "w", encoding="utf-8", newline="\n") as f:
        f.write(osm.LICENSE + "\nHeights: Terrain Tiles (AWS Open Data: SRTM and others).\n"
                              "https://registry.opendata.aws/terrain-tiles/\n")
    done("wrote " + out_dir)
    if t.missing:
        print("buildings that stood in for missing ones: %s" % ", ".join(sorted(t.missing)))
    looks = {}
    for name, _, _ in spots:
        look = t.catalog.template(name)["kind"]
        looks[look] = looks.get(look, 0) + 1
    size = sum(os.path.getsize(os.path.join(root, f)) for root, _, files in os.walk(out_dir) for f in files)
    print("buildings %d (%d large) %s" % (len(spots), len(large), looks))
    print("vehicles %s" % {k: sum(v["type"] == k for v in vehicles) for k in sorted({v["type"] for v in vehicles})})
    print("map %.1f MB, most trees in a chunk %d, most wall pieces in a chunk %d"
          % (size / 1e6, max(len(c.get("trees", [])) for c in chunks.values()),
             max(len(c.get("terraces", [])) for c in chunks.values())))
