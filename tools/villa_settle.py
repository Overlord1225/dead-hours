"""Villa Sampaguita by patch (tools/villa_patches.py): which buildings stand along which street, farm fields, parks and
groves. Houses stand 2 m apart with their front doors on a street."""
import math
import random
import zlib

import villa_patches as patches

LOT = 1  # m of open ground round a building, so two neighbours stand 2 m apart
STEP = 2  # m between the places tried along a street
FRONTS = ("residential", "living_street", "unclassified", "service", "tertiary", "secondary", "primary", "trunk")
HOMES = (("rowhouse_social", 14), ("rowhouse_econ", 24), ("duplex", 10), ("single_econ", 12), ("townhouse", 10),
         ("bungalow", 16), ("house_two", 14))
# What one patch of a kind gets, once each, before its houses.
ONCE = {
    "civic": ("school_2f", "covered_court", "park", "health_station", "barangay_hall", "police_station", "chapel",
              "day_care", "classroom_block", "sari_sari"),
    "town": ("parish_church", "park", "public_market", "police_station", "fire_station", "hospital",
             "school_2f", "classroom_block", "covered_court", "health_station", "pharmacy", "bakery", "hardware_store",
             "fast_food", "carinderia", "convenience_store", "water_station", "shophouse", "shophouse"),
}
# What stands along the street besides houses, in parts of a hundred.
SHOPS = {
    "highway": (("carinderia", 8), ("sari_sari", 8), ("shophouse", 8), ("hardware_store", 4), ("pharmacy", 4),
                ("convenience_store", 4), ("gas_station", 3), ("water_station", 3), ("bakery", 3), ("fast_food", 2),
                ("grain_warehouse", 2)),
    "town": (("shophouse", 14), ("sari_sari", 6), ("carinderia", 5), ("boarding_house", 4), ("apartment_row", 4)),
    "subdivision": (("sari_sari_house", 3), ("sari_sari", 2)),
    "civic": (("sari_sari_house", 3),),
}
# Share of the places along a street of a patch that get a building.
BUILT = {"town": 1.0, "highway": 0.85, "civic": 0.8, "subdivision": 0.85, "scattered": 0.07, "farm": 0.012, "grove": 0.0}
PARK = 26  # m, side of a park
FIELD = (14, 18)  # m, one field plot
FIELD_STEP = (FIELD[0] + 2, FIELD[1] + 2)


def _pick(table, roll):
    for name, parts in table:
        roll -= parts
        if roll < 0:
            return name
    return None


def settle(osm, elements, land, spots, size, lanes=()):
    """(new spots, trees, fields): buildings along the streets of `spots`' map, by patch. `osm` is tools/osm_convert."""
    catalog = osm.Catalog()
    ground = osm._Ground(land, size, lambda x, z: LOT)
    soil = osm._Cells(size // 2)
    for rect in land["soil"]:
        soil.paint(*rect)
        ground.taken.paint(*rect)
    for name, x, z in spots:
        ground.add(catalog.shape(name), x, z)
    lines = [osm._line(e["geometry"]) for e in elements if e["type"] == "way" and e.get("geometry")
             and e.get("tags", {}).get("highway") in patches.MAJOR]
    cells = patches._cells(lines)
    by_look = {}
    for name in sorted(osm.TEMPLATES):
        by_look.setdefault(osm.TEMPLATES[name]["look"], []).append(name)

    out, trees, fields, queues, parks = [], [], [], {}, []

    def stand(look, px, pz, nx, nz, width, roll):
        """True if a building of `look` could be put beside the street at (px, pz), its front towards it."""
        name = by_look[look][roll % len(by_look[look])] + "@" + osm._facing(-nx, -nz)
        shape = catalog.shape(name)
        w, d = shape["size"]
        deep = d if abs(nz) >= abs(nx) else w
        for extra in (0, 2, 4) if ground.verge > 1 else (0, 2, 4, 8, 14, 20, 28):  # public ones may stand back
            reach = width / 2 + ground.verge + deep / 2 + extra
            x, z = math.floor(px + nx * reach - w / 2 + 0.5), math.floor(pz + nz * reach - d / 2 + 0.5)
            if ground.fits(shape, x, z, ground.around(x - 40, z - 40, x + w + 40, z + d + 40)) is None:
                ground.add(shape, x, z)
                out.append((name, x, z))
                return True
        return False

    def plot(w, d, px, pz, nx, nz, width):
        """(x, z) of a free w x d rect beside the street, or None; the rect is taken."""
        reach = width / 2 + ground.verge + max(w, d) / 2
        x, z = math.floor(px + nx * reach - w / 2 + 0.5), math.floor(pz + nz * reach - d / 2 + 0.5)
        shape = {"size": (w, d), "pumps": []}
        if ground.fits(shape, x, z, ground.around(x - 40, z - 40, x + w + 40, z + d + 40)) is not None:
            return None
        ground.add(shape, x, z)
        return x, z

    wanted = lambda tag: tag in FRONTS
    spots_along = []  # (px, pz, nx, nz, width, use, patch, roll)
    def along():
        yield from osm._road_points(elements, STEP, wanted)
        for (ax, az), (bx, bz) in lanes:  # the alleys off the highways, from past their mouths
            length = math.hypot(bx - ax, bz - az)
            for at in range(20, int(length), STEP):
                yield ax + (bx - ax) * at / length, az + (bz - az) * at / length, \
                    math.atan2(bx - ax, bz - az), osm.ALLEY_WIDE

    for px, pz, heading, width in along():
        for sign in (1, -1):
            nx, nz = math.cos(heading) * sign, -math.sin(heading) * sign
            fx, fz = px + nx * 14, pz + nz * 14
            if abs(fx) < size / 2 and abs(fz) < size / 2:
                use, patch = patches.patch_at(fx, fz, cells)
                roll = zlib.crc32(("settle %d %d %d" % (px, pz, sign)).encode())
                spots_along.append((px, pz, nx, nz, width, use, patch, roll))

    # The public buildings of the civic and town patches go up first, while the streets are still empty.
    ground.verge = 1  # they may stand close to the street
    for px, pz, nx, nz, width, use, patch, roll in spots_along:
        if use not in ONCE:
            continue
        queue = queues.setdefault((use, patch), list(ONCE[use]))
        if not queue:
            continue
        for n, look in enumerate(queue):
            if look == "park":
                at = plot(PARK, PARK, px, pz, nx, nz, width)
                if at:
                    parks.append(at)
            else:
                at = stand(look, px, pz, nx, nz, width, roll >> 8)
            if at:
                del queue[n]
                break

    ground.verge = osm.VERGE

    # Farm patches: fields over all the open ground, before the few farmhouses take any of it.
    half = size // 2
    for gz in range(-half + 8, half - 8 - FIELD[1], FIELD_STEP[1]):
        for gx in range(-half + 8, half - 8 - FIELD[0], FIELD_STEP[0]):
            if patches.use_at(gx + FIELD[0] / 2, gz + FIELD[1] / 2, cells) != "farm":
                continue
            shape = {"size": FIELD, "pumps": []}
            if ground.fits(shape, gx, gz, ground.around(gx - 20, gz - 20, gx + 34, gz + 38)) is None:
                fields.append([gx, gz, FIELD[0], FIELD[1]])
    for x, z, w, d in fields:  # nothing is built on them
        ground.taken.paint(x, z, w, d)

    for px, pz, nx, nz, width, use, patch, roll in spots_along:
        if (roll >> 4) % 1000 >= BUILT[use] * 1000:
            continue
        look = _pick(SHOPS.get(use, ()), (roll >> 14) % 100)
        if look is None:
            look = "farmhouse" if use == "farm" else _pick(HOMES, (roll >> 20) % 100)
        stand(look, px, pz, nx, nz, width, roll >> 8)

    missed = sum(len(q) for q in queues.values())
    print("public buildings without room: %d in %d patches" % (missed, sum(bool(q) for q in queues.values())))
    for x, z in parks:  # trees round the rim, a few inside
        rng = random.Random("park %d %d" % (x, z))
        for i in range(2, PARK - 1, 5):
            trees.extend([[x + i + 0.5, z + 1.5], [x + i + 0.5, z + PARK - 1.5], [x + 1.5, z + i + 0.5],
                          [x + PARK - 1.5, z + i + 0.5]])
        trees.extend([[x + rng.randint(5, PARK - 5) + 0.5, z + rng.randint(5, PARK - 5) + 0.5] for _ in range(5)])
    for gz in range(-half + 8, half - 8, 8):  # groves
        for gx in range(-half + 8, half - 8, 8):
            rng = random.Random("grove %d %d" % (gx, gz))
            x, z = gx + rng.randrange(6), gz + rng.randrange(6)
            if patches.use_at(x, z, cells) == "grove" and ground.fits(
                    {"size": (1, 1), "pumps": []}, x, z, ground.around(x - 4, z - 4, x + 5, z + 5)) is None:
                trees.append([x + 0.5, z + 0.5])
    return out, trees, fields
