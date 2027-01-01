"""What is added to Hagdang Ulap after it is built (tools/banaue_settle.py): market streets that turn four villages into
town centres, and tents, huts and log cabins scattered in the forest beside trails and water.

It only adds. The buildings and vehicles that were there keep their places in the lists of their chunks, which is what
their ids in a save come from, so a save made before still loads."""
import math
import random
import zlib

import numpy as np

import banaue_patches as patches

SIZE, HALF = patches.SIZE, patches.HALF
CENTRES = ("Gitna Daan", "Kuna Palay", "Sibol Araw", "Dulo Ilog")  # the villages that become town centres
# What each gets, the shops and services first, nearest the middle of the street.
SHOPS = ("public_market", "convenience_store", "jeepney_terminal", "police_station", "health_station", "fire_station",
         "pharmacy", "hardware_store", "bakery", "water_station", "carinderia", "sari_sari_house", "lodge",
         "carinderia", "sari_sari_house", "shophouse", "shophouse", "barangay_hall")
HOUSES = (("townhouse", 30), ("house_two", 25), ("shophouse", 20), ("bungalow", 15), ("sari_sari_house", 10))
HOUSES_EACH = 16
FOREST = ("woodlot", "deep forest")
SITES = (("cabin", 55), ("hut", 75), ("tents", 60))  # how many of each
LOOKS = {"cabin": ("cabin", "cabin_long", "cabin"), "hut": ("hunter_hut", "camp_hut"),
         "tents": ("camp_tent", "tarp_tent", "tarp_tent2")}
# The templates only this file places: the rest of the map must not pick them by their look.
OWN = ("camp_tent", "hunter_hut", "cabin", "cabin_long")
APART = 120.0  # m between two forest sites
AWAY = 60.0  # m from a forest site to any other building
STEEP = 0.28  # the most a forest site's ground climbs, metres per metre


def _put_named(t, base, side, x, z):
    """Puts template `base` with its front to `side` at (x, z) if it is free there and inside one chunk."""
    name = base + "@" + side
    shape = t.catalog.shape(name)
    w, d = shape["size"]
    if not t.osm._one_chunk(shape, x, z) or not t.fits(x, z, x + w, z + d, 1, 2):
        return False
    t.put(name, x, z)
    return True


def _stand_base(t, base, point, roll):
    """_Town.stand for one template rather than any of a look."""
    px, pz, tx, tz, half = point[:5]
    for sign in (1, -1) if roll & 1 else (-1, 1):
        nx, nz = tz * sign, -tx * sign
        side = t.osm._facing(-nx, -nz)
        w, d = t.catalog.shape(base + "@" + side)["size"]
        deep = d if abs(nz) >= abs(nx) else w
        for extra in (1, 5, 10, 18, 28):
            reach = half + 1 + deep / 2 + extra + abs(nx * nz) * min(w, d)
            x, z = math.floor(px + nx * reach - w / 2 + 0.5), math.floor(pz + nz * reach - d / 2 + 0.5)
            for dx, dz in ((0, 0), (2, 0), (-2, 0), (0, 2), (0, -2), (4, 4), (-4, -4), (4, -4), (-4, 4)):
                if _put_named(t, base, side, x + dx, z + dz):
                    return side
    return ""


# ---------------------------------------------------------------- town centres

def _sound(t, name):
    """False for a building that shuts one of its own doors or pumps off, even on open ground."""
    shape = t.catalog.shape(name)
    ground = np.zeros((64, 64), bool)  # the building at (-16, -16) of a 64 m square
    for x0, z0, x1, z1 in shape["walls"]:
        ground[z0 + 16:max(z1, z0 + 1) + 16, x0 + 16:max(x1, x0 + 1) + 16] = True
    for x, z in shape["containers"]:
        ground[z + 16, x + 16] = True
    areas = t.osm._Areas((row.tobytes() for row in ground.view(np.uint8)), 64)
    return not t.osm._shut(areas, t.catalog, (name, -16, -16))


def _keep_sound(t, put):
    """Calls `put`, which may place one building. Takes it back if it is not _sound. True if one stays."""
    built, before = t.built.copy(), len(t.spots)
    if not put():
        return False
    if _sound(t, t.spots[before][0]):
        return True
    del t.spots[before:]
    t.built[:] = built
    return False


def _street(t, x, z, paddy, steep, length):
    """The best straight new street of `length` m from a way near (x, z): flat, dry, with room for lots both sides."""
    starts = [q for q in t.around(x, z, 260) if q[5] != "trails"][::6] or t.around(x, z, 400)[::6]
    road = t.masks["roads"] | t.masks["tracks"]
    hard = t.masks["water"] | (paddy >= 0)
    taken = hard | t.ways | t.built
    best, found = None, None
    for q in starts[:80]:
        for turn in range(12):
            ux, uz = math.cos(turn * math.pi / 6), math.sin(turn * math.pi / 6)
            end = (q[0] + ux * length, q[1] + uz * length)
            if not patches.inside(*end, 60):
                continue
            score, on_road, ok = 0.0, 0, True
            for i in range(0, length + 1, 4):
                px, pz = q[0] + ux * i, q[1] + uz * i
                strip = patches.clip(int(px) - 3, int(pz) - 3, int(px) + 4, int(pz) + 4)
                if hard[strip].any() or t.built[strip].any():
                    ok = False
                    break
                on_road += i > 20 and bool(road[int(pz) + HALF, int(px) + HALF])
                score -= 8.0 * float(steep[int(pz) + HALF, int(px) + HALF])
                for s in (-1, 1):  # a lot each side
                    lx, lz = int(px - uz * s * 11), int(pz + ux * s * 11)
                    lot = patches.clip(lx - 5, lz - 5, lx + 6, lz + 6)
                    score += 1.0 - float(taken[lot].mean())
            if not ok or on_road > length // 16:
                continue
            score -= math.hypot(q[0] + ux * length / 2 - x, q[1] + uz * length / 2 - z) / 25.0
            if best is None or score > best:
                best, found = score, [(q[0], q[1]), end]
    return found


def _centres(t, osm, p, paddy, steep):
    villages = {name: (x, z) for name, x, z in p["first"] + p["added"]}
    streets = []
    for name in CENTRES:
        x, z = villages[name]
        points = []
        for length in (180, 130):
            line = _street(t, x, z, paddy, steep, length)
            if line is None:
                continue
            patches.paint(t.masks["roads"], osm, line, 5)
            patches.paint(t.ways, osm, line, 5)
            streets.append((name, line))
            walked = list(patches.walk(line, 4.0))
            middle = len(walked) / 2
            points += [(a, b, ux, uz, 2.5, "side", "town")
                       for a, b, ux, uz in (walked[i] for i in sorted(range(len(walked)), key=lambda i: abs(i - middle)))]
        before = len(t.spots)
        for n, look in enumerate(SHOPS):
            roll = zlib.crc32(("centre %s %d %s" % (name, n, look)).encode())
            if not any(_keep_sound(t, lambda: t.stand(look, q, roll + i * 7919, 2, extras=(0, 2, 5), whole=True))
                       for i, q in enumerate(points + t.around(x, z, 320))):
                print("no room for a %s at %s town" % (look, name))
        if name in ("Gitna Daan", "Sibol Araw"):
            roll = zlib.crc32(("centre fuel %s" % name).encode())
            any(_keep_sound(t, lambda: t.stand("gas_station", q, roll + i * 7919, 2, whole=True))
                for i, q in enumerate(t.around(x, z, 400)) if q[5] in ("main", "side"))
        houses = 0
        for n, q in enumerate(points + t.around(x, z, 300)):
            if houses >= HOUSES_EACH:
                break
            if q[5] != "trails":
                roll = zlib.crc32(("centre house %s %d" % (name, n)).encode())
                look = _pick(HOUSES, roll >> 8)
                houses += _keep_sound(t, lambda: t.stand(look, q, roll, 2, whole=True))
        print("%s town: %d buildings" % (name, len(t.spots) - before))
    return streets


def _pick(table, roll):
    left = roll % sum(n for _, n in table)
    for name, parts in table:
        left -= parts
        if left < 0:
            return name
    return table[-1][0]


# ---------------------------------------------------------------- the forest

def _forest_points(t, p):
    """[(point, "trail" or "water")] in the forest, shuffled."""
    out = [(q, "trail") for q in t.along[::5] if q[5] in ("trails", "tracks") and q[6] in FOREST]
    for lines, width in ((p["rivers"], patches.RIVER), (p["streams"], patches.STREAM)):
        for line in lines:
            for x, z, tx, tz in patches.walk(line, 25.0):
                if patches.inside(x, z, 60) and any(patches.use_at(p, x + dx, z + dz) in FOREST
                                                    for dx, dz in ((24, 0), (-24, 0), (0, 24), (0, -24))):
                    out.append(((x, z, tx, tz, width / 2 + 2, "water", patches.use_at(p, x, z)), "water"))
    random.Random("forest sites").shuffle(out)
    return out


def _forest(t, p):
    rng = random.Random("forest kinds")
    wanted = [kind for kind, n in SITES for _ in range(n)]
    rng.shuffle(wanted)
    built = np.array([(x, z) for _, x, z in t.spots], float)
    sites, placed = [], []
    for q, beside in _forest_points(t, p):
        if len(placed) >= len(wanted):
            break
        x, z = q[0], q[1]
        if not patches.inside(x, z, 60) or any(math.hypot(x - a, z - b) < APART for a, b in sites) \
                or np.hypot(built[:, 0] - x, built[:, 1] - z).min() < AWAY:
            continue
        kind = wanted[len(placed)]
        bases = LOOKS[kind]
        roll = zlib.crc32(b"forest %d %d" % (int(x), int(z)))
        before = len(t.spots)
        side = _stand_base(t, bases[roll % len(bases)], q, roll >> 4)
        if not side:
            continue
        name, sx, sz = t.spots[before]
        cx, cz = sx + t.catalog.shape(name)["size"][0] // 2, sz + t.catalog.shape(name)["size"][1] // 2
        if patches.use_at(p, cx, cz) not in FOREST + ("river and rock",):
            w, d = t.catalog.shape(name)["size"]
            t.spots.pop()
            t.built[patches.clip(sx, sz, sx + w + 1, sz + d + 1)] = False  # it stood on free ground
            continue
        if kind == "tents":  # a camp: one or two more round the same fire
            more = roll % 3
            for dx, dz in ((9, 2), (-9, -2), (2, 9), (-2, -9), (10, 10), (-10, 10)):
                if not more:
                    break
                more -= _put_named(t, bases[(roll >> (3 + more)) % len(bases)], side, sx + dx, sz + dz)
        sites.append((x, z))
        placed.append((kind, beside, before, len(t.spots)))
    return placed


# ---------------------------------------------------------------- vehicles

def _park(vehicles, osm, t, streets, taken):
    """Jeepneys, tricycles and motorcycles along the new streets, after the vehicles already there."""
    _, type_hp = osm._vehicle_table()
    rng = random.Random("centre vehicles")
    for name, line in streets:
        kinds = ["jeepney", "tricycle", "motorcycle", "tricycle", "sedan"]
        points = list(patches.walk(line, 13.0))
        rng.shuffle(points)
        for x, z, tx, tz in points:
            if not kinds:
                break
            px, pz = math.floor(x + tz * 1.5), math.floor(z - tx * 1.5)
            where = patches.clip(px - 3, pz - 3, px + 4, pz + 4)
            if not t.masks["roads"][pz + HALF, px + HALF] or t.built[where].any() or taken[where].any():
                continue
            kind = kinds.pop(0)
            vehicles.append({"x": px + 0.5, "z": pz + 0.5, "rot": round(math.atan2(tx, tz), 3), "type": kind,
                             "fuel": round(rng.uniform(0, 5), 1),
                             "hp": round(type_hp.get(kind, 100.0) * rng.uniform(0.5, 1.0), 1)})
            taken[where] = True


def add(osm, t, p, h, pieces, steps, walls, soil, paddy, vehicles, wall_mask, solid, grown, as_bytes):
    """Adds to the built map. Returns (the new buildings, the wall mask). `t.spots`, `pieces`, `steps`, `vehicles`
    and the masks change in place; the new buildings are not left in t.spots."""
    gz, gx = np.gradient(h, patches.GRID)
    each = SIZE // (h.shape[0] - 1)  # metres per height node
    steep = np.repeat(np.repeat(np.hypot(gx, gz)[:-1, :-1].astype(np.float32), each, 0), each, 1)
    old = t.spots
    t.spots = list(old)
    old_built = t.built.copy()
    parked = np.zeros((SIZE, SIZE), bool)
    for v in vehicles:
        parked[patches.clip(int(v["x"]) - 3, int(v["z"]) - 3, int(v["x"]) + 4, int(v["z"]) + 4)] = True
    t.ways = t.ways | soil | (paddy >= 0) | parked
    roads_before = t.masks["roads"].copy()

    streets = _centres(t, osm, p, paddy, steep)
    centre_end = len(t.spots)
    # In the forest the terrace walls stay, and so does steep ground; the centres may level what is in their way.
    t.ways |= grown(walls, 2) | (steep > STEEP)
    placed = _forest(t, p)
    new = t.spots[len(old):]

    # Walls give way to the new streets and the new houses.
    clear = grown(t.masks["roads"] & ~roads_before, 1) | grown(t.built & ~old_built, 2)
    at = lambda x, z: clear[int(math.floor(z)) + HALF, int(math.floor(x)) + HALF]
    for some in (pieces, steps):
        for key, found in list(some.items()):
            if some is pieces:
                kept = [w for w in found if not any(at(w[0] + (w[2] - w[0]) * i / 20, w[1] + (w[3] - w[1]) * i / 20)
                                                    for i in range(21))]
            else:
                kept = [s for s in found if not at(s[0], s[1])]
            some[key] = kept
    walls = wall_mask(pieces, steps)

    t.spots = old + new
    areas = osm._Areas(as_bytes(solid(t, walls, t.spots).view(np.uint8)), SIZE)
    shut = {s for s in new if osm._shut(areas, t.catalog, s)}
    if shut:
        print("dropped %d new buildings that cannot be reached: %s" % (len(shut), sorted(shut)))
    kinds = {}
    for kind, beside, a, b in placed:
        if any(s not in shut for s in t.spots[a:b]):
            kinds[kind, beside] = kinds.get((kind, beside), 0) + 1
    town = sum(s not in shut for s in t.spots[len(old):centre_end])
    new = [s for s in new if s not in shut]
    t.spots = old
    _park(vehicles, osm, t, streets, parked)
    print("forest sites %s; %d buildings in the forest, %d in the town centres"
          % (dict(sorted(kinds.items())), len(new) - town, town))
    return new, walls
