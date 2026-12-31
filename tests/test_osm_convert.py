import hashlib
import io
import json
import os
import sys
import tempfile
import unittest
import urllib.error
import urllib.parse
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "tools"))

import osm_convert as O

SIZE = 256  # -128..128
O.print = lambda *a, **k: None  # no progress lines in the test output


def geo(points):
    """World (x, z) meters as OpenStreetMap geometry."""
    lat0, lon0 = O.CENTRE
    per_lat, per_lon = O.meters_per_degree(lat0)
    return [{"lat": lat0 - z / per_lat, "lon": lon0 + x / per_lon} for x, z in points]


def way(id, points, **tags):
    return {"type": "way", "id": id, "tags": tags, "geometry": geo(points)}


def ring(x, z, w, d):
    return [(x, z), (x + w, z), (x + w, z + d), (x, z + d), (x, z)]


def cells(rects):
    return {(x, z) for rx, rz, w, d in rects for x in range(rx, rx + w) for z in range(rz, rz + d)}


def units(walls):
    """The 1 m pieces of walls, as (along x, x, z)."""
    out = set()
    for x0, z0, x1, z1 in walls:
        if z0 == z1:
            out |= {(True, x, z0) for x in range(x0, x1)}
        else:
            out |= {(False, x0, z) for z in range(z0, z1)}
    return out


def narrow(walls):
    """Unit pieces that GEOM.too_close would reject."""
    have = units(walls)
    bad = []
    for h, x, z in have:
        beside = (h, x, z + 1) if h else (h, x + 1, z)
        gap = (h, x + 1, z) if h else (h, x, z + 1)
        beyond = (h, x + 2, z) if h else (h, x, z + 2)
        if beside in have or (gap not in have and beyond in have):
            bad.append((h, x, z))
    return bad


def connected(rects):
    left = cells(rects)
    todo = [left.pop()]
    while todo:
        x, z = todo.pop()
        for p in ((x + 1, z), (x - 1, z), (x, z + 1), (x, z - 1)):
            if p in left:
                left.remove(p)
                todo.append(p)
    return not left


class Projection(unittest.TestCase):
    def test_centre_is_origin_and_north_is_minus_z(self):
        x, z = O.project(14.417, 120.940)
        self.assertAlmostEqual(x, 0.0)
        self.assertAlmostEqual(z, 0.0)
        x, z = O.project(14.418, 120.940)
        self.assertAlmostEqual(x, 0.0)
        self.assertAlmostEqual(z, -111, delta=1)


class Rasterize(unittest.TestCase):
    def test_diagonal_stays_connected(self):
        rects = O.rasterize([(0, 0), (60, 60)], 5)
        self.assertGreater(len(rects), 1)
        self.assertTrue(all(isinstance(v, int) for r in rects for v in r))
        self.assertTrue(connected(rects))
        self.assertIn((30, 30), cells(rects))
        self.assertNotIn((45, 15), cells(rects))

    def test_straight_has_its_width(self):
        got = cells(O.rasterize([(0, 0), (50, 0)], 8))
        self.assertEqual({z for x, z in got if x == 25}, set(range(-4, 4)))


class Terrain(unittest.TestCase):
    def test_road_is_clipped_to_the_map_and_cut_per_chunk(self):
        t = O.terrain([way(1, [(-500, 0), (500, 0)], highway="residential")], SIZE)
        got = cells(t["roads"])
        self.assertEqual((min(x for x, _ in got), max(x for x, _ in got) + 1), (-128, 128))
        for x, z, w, d in t["roads"]:
            self.assertEqual((x // 32, z // 32), ((x + w - 1) // 32, (z + d - 1) // 32))

    def test_full_size_edge(self):
        t = O.terrain([way(1, [(2900, 0), (3200, 0)], highway="primary")], 6016)
        self.assertEqual(max(x + w for x, z, w, d in t["roads"]), 3008)

    def test_other_highways_are_skipped(self):
        t = O.terrain([way(1, [(0, 0), (50, 0)], highway="footway")], SIZE)
        self.assertEqual(t["roads"], [])

    def test_road_over_river_leaves_no_water_under_it(self):
        t = O.terrain([way(1, [(-60, 0), (60, 0)], highway="secondary"),
                       way(2, [(0, -60), (7, 60)], waterway="river")], SIZE)
        self.assertTrue(cells(t["water"]))
        self.assertFalse(cells(t["water"]) & cells(t["roads"]))

    def test_water_relation_keeps_its_island(self):
        outer = ring(-40, -40, 80, 80)
        rel = {"type": "relation", "id": 3, "tags": {"natural": "water", "type": "multipolygon"}, "members": [
            {"type": "way", "role": "outer", "geometry": geo(outer[:3])},
            {"type": "way", "role": "outer", "geometry": geo(outer[2:])},
            {"type": "way", "role": "inner", "geometry": geo(ring(-10, -10, 20, 20))}]}
        got = cells(O.terrain([rel], SIZE)["water"])
        self.assertIn((-30, -30), got)
        self.assertNotIn((0, 0), got)
        self.assertNotIn((50, 0), got)
        self.assertEqual(len(got), 80 * 80 - 20 * 20)

    def test_broken_relation_is_skipped(self):
        rel = {"type": "relation", "id": 3, "tags": {"natural": "water"}, "members": [
            {"type": "way", "role": "outer", "geometry": geo(ring(-40, -40, 80, 80)[:3])}]}
        self.assertEqual(O.terrain([rel], SIZE)["water"], [])

    def test_wall_lines_of_openstreetmap_add_no_wall(self):
        slanted = way(1, [(-60, -50), (37, 44)], barrier="wall")
        self.assertEqual(O.terrain([slanted], SIZE)["walls"], [])

    def test_farm_is_soil_but_not_on_roads_or_water(self):
        t = O.terrain([way(1, ring(-50, -50, 100, 100), landuse="farmland"),
                       way(2, [(-60, 0), (60, 0)], highway="residential"),
                       way(3, [(0, -60), (0, 60)], waterway="canal")], SIZE)
        soil = cells(t["soil"])
        self.assertIn((-30, -30), soil)
        self.assertFalse(soil & cells(t["roads"]))
        self.assertFalse(soil & cells(t["water"]))

    def test_trees(self):
        t = O.terrain([way(1, ring(0, 0, 64, 64), landuse="orchard"),
                       way(2, [(-128, -16), (128, -16)], highway="primary")], SIZE)
        per_chunk = {}
        for x, z in t["trees"]:
            per_chunk.setdefault((int(x // 32), int(z // 32)), []).append((x, z))
            self.assertNotIn((int(x // 1), int(z // 1)), cells(t["roads"]))
        for c, trees in per_chunk.items():
            if c[0] in (0, 1) and c[1] in (0, 1):
                self.assertEqual(len(trees), 6, c)
            else:
                self.assertEqual(len(trees), 1, c)
        self.assertGreater(len(per_chunk), 8)

    def test_name_tags_change_nothing(self):
        plain = [way(1, [(0, 0), (60, 40)], highway="tertiary"), way(2, ring(-60, -60, 40, 40), landuse="farmyard")]
        named = json.loads(json.dumps(plain))
        for e in named:
            e["tags"].update(name="Somewhere", brand="Someone", operator="Somebody")
        self.assertEqual(O.terrain(plain, SIZE), O.terrain(named, SIZE))


def building(id, x, z, w, d, **tags):
    tags.setdefault("building", "yes")
    return way(id, ring(x, z, w, d), **tags)


def placed(elements, size=SIZE):
    """What place() does with these elements: [(template id, (x0, z0, x1, z1))] and the stats."""
    land = O.terrain(elements, size)
    spots, stats = O.place(O.footprints(elements, size), land, size)
    catalog = O.Catalog()
    out = []
    for name, x, z in spots:
        w, d = catalog.template(name)["size"]
        out.append((name, (x, z, x + w, z + d)))
    return out, stats


def gap(a, b):
    """The wider of the gaps along x and z between two rects; negative if they overlap."""
    return max(a[0] - b[2], b[0] - a[2], a[1] - b[3], b[1] - a[3])


class Place(unittest.TestCase):
    def test_two_footprints_a_meter_apart(self):
        got, stats = placed([building(1, 0, 0, 6, 8), building(2, 6.5, 0, 6, 8)])
        self.assertEqual(stats["total"], 2)
        self.assertEqual(len(got), stats["kept"])
        if stats["kept"] == 2:
            self.assertGreaterEqual(gap(got[0][1], got[1][1]), 3, got)
        else:
            self.assertEqual(stats["kept"], 1, got)

    def test_two_buildings_keep_their_lots_apart(self):
        catalog = O.Catalog()
        for name in ("rowhouse_social@s", "shophouse@s", "nipa_hut@s"):
            shape = catalog.shape(name)
            ground = O._Ground({"roads": [], "water": []}, SIZE)
            ground.add(shape, 0, 0)
            near = ground.around(-60, -60, 90, 90)
            w, apart = shape["size"][0], 2 * O.LOT_TOWN
            for gap_x in (0, apart - 1):
                self.assertIsNotNone(ground.fits(shape, w + gap_x, 0, near), (name, gap_x))
            self.assertIsNone(ground.fits(shape, w + apart, 0, near), name)

    def test_similar_lots_get_different_houses(self):
        catalog = O.Catalog()
        firsts = set()
        for n in range(200):
            fp = {"id": n, "x": 0, "z": 0, "w": 8.0, "d": 10.0, "kind": None, "levels": 1.0}
            names = O._candidates(catalog, fp, "s")
            self.assertEqual(O._candidates(catalog, fp, "s"), names)
            self.assertTrue(all(name.endswith("@s") for name in names), names)
            firsts.add(names[0])
        self.assertGreaterEqual(len(firsts), 6, firsts)

    def test_a_footprint_on_a_road_moves_or_is_dropped(self):
        road = way(9, [(-60, 0), (60, 0)], highway="residential")
        elements = [road, building(1, 0, -1, 6, 8)]
        got, stats = placed(elements)
        roads = cells(O.terrain(elements, SIZE)["roads"])
        for _, (x0, z0, x1, z1) in got:
            self.assertFalse(roads & {(x, z) for x in range(x0, x1 + 1) for z in range(z0, z1 + 1)})
        self.assertEqual(stats["kept"] + sum(stats["dropped_by_reason"].values()), 1)

    def test_front_door_faces_the_road(self):
        got, _ = placed([way(9, [(-60, -20), (60, -20)], highway="residential"), building(1, 0, -10, 6, 8)])
        self.assertTrue(got[0][0].endswith("@n"), got)

    def test_a_fuel_station_moves_far_enough_for_its_forecourt(self):
        road = way(9, [(-60, 0), (60, 0)], highway="residential")
        got, _ = placed([road, building(1, -6, 3, 12, 8, amenity="fuel")])
        self.assertTrue(got[0][0].startswith("gas_station"), got)
        self.assertTrue(3 < got[0][1][1] - 3 <= 16, got)

    def test_other_buildings_move_at_most_3_meters(self):
        road = way(9, [(-60, 0), (60, 0)], highway="primary")
        got, stats = placed([road, building(1, -3, -4, 6, 8)])
        self.assertEqual((got, stats["kept"]), ([], 0))

    def test_a_building_keeps_to_one_chunk_when_it_can(self):
        spots, _ = placed([building(1, 27, 6, 6, 8)])  # 1 m over x = 32
        (_, (x0, z0, x1, z1)), = spots
        self.assertEqual((x0 // O.CHUNK, z0 // O.CHUNK), ((x1 - 1) // O.CHUNK, (z1 - 1) // O.CHUNK))

    def test_shops_and_services_get_their_templates(self):
        for tags, kind in (({"amenity": "pharmacy"}, "pharmacy"), ({"shop": "chemist"}, "pharmacy"),
                           ({"amenity": "police"}, "police"), ({"amenity": "restaurant"}, "eatery"),
                           ({"amenity": "fast_food"}, "eatery"), ({"shop": "convenience"}, "sari"),
                           ({"shop": "supermarket"}, "supermarket"), ({"shop": "hardware"}, "hardware"),
                           ({"shop": "clothes"}, "shop")):
            # police_station2 is the police station's second look
            wanted = O.KIND_TYPES[kind] + (("police_station2",) if kind == "police" else ())
            got, _ = placed([building(1, 0, 0, 12, 10, **tags)])
            self.assertIn(got[0][0].split("@")[0], wanted, tags)

    def test_a_shop_node_marks_the_building_around_it(self):
        node = {"type": "node", "id": 5, "tags": {"shop": "convenience"}}
        node.update(geo([(3, 3)])[0])
        got, _ = placed([building(1, 0, 0, 7, 6), node])
        self.assertIn(got[0][0].split("@")[0], O.KIND_TYPES["sari"])

    def test_a_fuel_station_with_a_shop_stays_a_fuel_station(self):
        node = {"type": "node", "id": 5, "tags": {"shop": "convenience"}}
        node.update(geo([(6, 4)])[0])
        grounds = way(2, ring(-10, -10, 40, 30), amenity="fuel")
        for elements in ([building(1, 0, 0, 12, 8), node, grounds],
                         [building(1, 0, 0, 12, 8, shop="convenience"), grounds]):
            self.assertEqual([f["kind"] for f in O.footprints(elements, SIZE)], ["fuel"])

    def test_no_building_touches_a_pump(self):
        catalog = O.Catalog()
        ground = O._Ground({"roads": [], "water": []}, SIZE)
        station, house = catalog.shape("gas_station@s"), catalog.shape("nipa_hut@s")
        ground.add(station, 0, 0)
        px, pz = station["pumps"][0]
        w, d = house["size"]
        near = ground.around(-40, -40, 60, 60)
        for x, z in ((px - w, pz), (px + 1, pz), (px, pz + 1)):  # beside the pump, its wall on the pump cell or next
            self.assertIsNotNone(ground.fits(house, x, z, near), (x, z))
        other = O._Ground({"roads": [], "water": []}, SIZE)
        other.add(house, px - w, pz)
        self.assertIsNotNone(other.fits(station, 0, 0, other.around(-40, -40, 60, 60)))

    def test_a_bank_or_an_empty_shop_stays_a_house(self):
        for tags in ({"amenity": "bank"}, {"shop": "vacant"}):
            self.assertIsNone(O.footprints([building(1, 0, 0, 8, 8, **tags)], SIZE)[0]["kind"], tags)

    def test_a_school_gets_a_school(self):
        got, _ = placed([building(1, 0, 0, 24, 14, amenity="school")])
        self.assertEqual(got[0][0].split("@")[0], "school_2f")

    def test_school_grounds_make_a_school(self):
        grounds = way(2, ring(-20, -20, 70, 60), amenity="school")
        got, _ = placed([building(1, 0, 0, 24, 14), grounds])
        self.assertEqual(got[0][0].split("@")[0], "school_2f")

    def test_a_big_footprint_with_no_match_is_a_hall(self):
        got, _ = placed([building(1, -20, -20, 40, 30)])
        self.assertTrue(got[0][0].startswith("hall_"), got)

    def test_hall_sides_go_in_steps(self):
        """Every hall size is a template of its own that the game reads at load, so there are only a few."""
        for n, (w, d) in enumerate([(40, 30), (47, 39), (90, 70), (200, 9)]):
            got, _ = placed([building(n + 1, -w / 2, -d / 2, w, d)])
            names = [c for c in O._candidates(O.Catalog(), {"id": n, "w": w, "d": d, "kind": None, "levels": 1.0}, "s")
                     if c.startswith("hall_")]
            self.assertTrue(names, (w, d))
            for name in names:
                for side in (int(v) for v in name.split("@")[0][5:].split("x")):
                    self.assertTrue(side == 6 or side % O.HALL_STEP == 0, name)


def land_of(roads=(), water=(), trees=()):
    return {"roads": [list(r) for r in roads], "water": [list(r) for r in water], "soil": [], "walls": [],
            "trees": [list(t) for t in trees]}


ROAD_SOUTH = [-64, 20, 128, 5]  # in front of a nipa_hut at (0, 0), whose front wall is on z = 6


class Yards(unittest.TestCase):
    def test_a_lone_house_gets_three_fences_and_a_gate(self):
        walls, posts = O.yards(land_of([ROAD_SOUTH]), [("nipa_hut@s", 0, 0)], SIZE)
        want = {(False, x, z) for x in (0, 6) for z in range(6, 9)}  # the sides, 3 m out
        want |= {(True, x, 9) for x in (0, 1, 4, 5)}  # the front, open in front of the door at x = 3
        self.assertEqual(walls, want)
        self.assertEqual(sorted(posts), [[2, 9], [4, 9]])

    def test_the_yard_faces_the_front_door_on_every_side(self):
        for side in "nsew":
            walls, posts = O.yards(land_of(), [("nipa_hut@" + side, 0, 0)], SIZE)
            mx = sum(x for x, _ in posts) / 2
            mz = sum(z for _, z in posts) / 2
            self.assertEqual({"s": (3, 9), "n": (3, -3), "e": (9, 3), "w": (-3, 3)}[side], (mx, mz))
            self.assertEqual(O._segments(walls) != [], True)

    def test_a_road_nearby_makes_it_shallower_then_takes_it_away(self):
        def depth(road_z):
            _, posts = O.yards(land_of([[-64, road_z, 128, 5]]), [("nipa_hut@s", 0, 0)], SIZE)
            return posts[0][1] - 6 if posts else 0

        self.assertEqual([depth(z) for z in (11, 10, 9, 8)], [3, 3, 2, 0])

    def test_no_yard_where_a_rule_is_broken(self):
        house = [("nipa_hut@s", 0, 0)]
        self.assertEqual(O.yards(land_of([[-64, 8, 128, 5]]), house, SIZE), (set(), []))  # road too near
        self.assertEqual(O.yards(land_of([[-2, -10, 3, 40]]), house, SIZE), (set(), []))  # road across it
        self.assertEqual(O.yards(land_of(water=[[-10, 7, 20, 8]]), house, SIZE), (set(), []))  # water at the gate
        # A house 1 m beside it leaves neither room: the fences would stand 1 m from the other's wall.
        walls, posts = O.yards(land_of(), [("nipa_hut@s", 0, 0), ("nipa_hut@s", 7, 0)], SIZE)
        self.assertEqual(posts, [])
        # Two houses apart get one each, but not where a gate would open onto the other's wall.
        self.assertEqual(len(O.yards(land_of(), [("nipa_hut@s", 0, 0), ("nipa_hut@s", 20, 0)], SIZE)[1]), 4)
        self.assertEqual(O.yards(land_of(), [("nipa_hut@s", 0, 0), ("nipa_hut@n", 0, 7)], SIZE)[1], [])

    def test_open_up_removes_trees_at_the_fences_and_adds_posts(self):
        land = land_of([ROAD_SOUTH], trees=[[-0.5, 8.5], [3.5, 10.5], [30.5, 30.5]])
        stats = {"dropped_by_reason": {}, "kept": 1}
        land, spots = O.open_up(land, [("nipa_hut@s", 0, 0)], stats, SIZE)
        self.assertEqual(land["trees"], [[30.5, 30.5]])
        self.assertEqual((stats["yards"], stats["closed"]), (1, 0))
        self.assertEqual(sorted(land["posts"]), [[2, 9], [4, 9]])

    def test_houses_ringing_a_court_lose_one(self):
        # Eight houses side by side round a court, their doors facing outwards, so nothing gets into it.
        spots = [("nipa_hut@n", x, 0) for x in (0, 6, 12)] + [("nipa_hut@s", x, 13) for x in (0, 6, 12)]
        spots += [("nipa_hut@w", 0, 7), ("nipa_hut@e", 12, 7)]
        stats = {"dropped_by_reason": {}, "kept": len(spots)}
        _, kept = O.open_up(land_of(), spots, stats, SIZE)
        self.assertEqual(len(kept), len(spots) - 1, stats)
        self.assertEqual(stats["closed"], 0)
        self.assertEqual(stats["dropped_by_reason"], {"closed_ground": 1})

    def test_every_kept_building_and_gate_is_reachable(self):
        elements = [way(9, [(-120, 20), (120, 20)], highway="residential")]
        elements += [building(10 + i, -100 + 9 * i, 0, 8, 9) for i in range(20)]
        land = O.terrain(elements, SIZE)
        spots, stats = O.place(O.footprints(elements, SIZE), land, SIZE)
        land, spots = O.open_up(land, spots, stats, SIZE)
        self.assertGreater(stats["yards"], 0)
        catalog = O.Catalog()
        areas = O._Areas(O._solid_rows(land, O._wall_set(land["walls"]), catalog, spots, SIZE), SIZE)
        self.assertEqual([s for s in spots if O._shut(areas, catalog, s)], [])
        for yard in O._yards(land, spots, SIZE, catalog):
            self.assertEqual({areas.at(*c) for c in yard.gate}, {areas.main})


def map_hash(files):
    """The hash of a written map from its files {relative path: bytes}, as tools/check_map.gd works it out."""
    regions = sorted((os.path.basename(k), k) for k in files if k.startswith("regions"))
    digest = hashlib.sha256()
    for name, key in [("buildings.json", "buildings.json")] + regions:
        digest.update(name.encode() + files[key])
    stored = json.loads(files["map.json"])["hash"]
    digest.update(files["map.json"].replace(('"hash":"%s",' % stored).encode(), b""))
    return digest.hexdigest()


class Build(unittest.TestCase):
    def test_same_input_same_bytes_and_large_entries(self):
        elements = [way(9, [(-120, 0), (120, 0)], highway="residential"),
                    building(1, 24, 6, 16, 12), building(2, -20, 6, 6, 8),  # the first too wide to leave x = 32
                    way(3, ring(40, 40, 60, 60), landuse="orchard")]

        def files(out):
            found = {}
            for folder, _, names in os.walk(out):
                for name in names:
                    with open(os.path.join(folder, name), "rb") as f:
                        found[os.path.relpath(os.path.join(folder, name), out)] = f.read()
            return found

        with tempfile.TemporaryDirectory() as one, tempfile.TemporaryDirectory() as two:
            a, b = os.path.join(one, "suburb"), os.path.join(two, "suburb")  # map.json holds the folder name
            stats = O.build(elements, SIZE, a)
            O.build(elements, SIZE, b)
            first, second = files(a), files(b)
            self.assertGreaterEqual(stats["kept"], 2)  # the two footprints, and what is filled in beside the road
            self.assertGreaterEqual(stats["large"], 1)  # the footprint across x = 32
            self.assertEqual({k.replace(os.sep, "/") for k in first}, {k.replace(os.sep, "/") for k in second})
            for name in first:
                self.assertEqual(first[name], second[name], name)
            meta = json.loads(first["map.json"])
            self.assertEqual((meta["rev"], meta["region"]), (O.REV, 16))
            self.assertEqual(meta["hash"], map_hash(first))
            self.assertTrue(meta["zones"] and all(set(z) == {"id", "density", "day", "night"} for z in meta["zones"]))
            grids = [json.loads(v)["zones"] for k, v in first.items() if k.startswith("regions")]
            self.assertEqual(len(grids), 4)  # every region of the -4..3 map
            self.assertTrue(all(len(g) == 16 and all(len(row) == 16 for row in g) for g in grids))
            marked = sum(c != "." for g in grids for row in g for c in row)
            self.assertEqual(marked, (SIZE // 32) ** 2)
            large = [e for k, v in first.items() if k.startswith("regions") for e in json.loads(v)["large"]]
            self.assertGreaterEqual(len({e["id"] for e in large}), 1)
            self.assertIn(b"OpenStreetMap", first["LICENSE.txt"])


class PlaceNames(unittest.TestCase):
    """The owner's rule: no real place, street, school or business name is shipped or shown."""

    def test_a_whole_build_keeps_no_name_from_the_data(self):
        elements = [way(9, [(-120, 0), (120, 0)], highway="residential", name="Real Street"),
                    building(1, 24, 6, 16, 12, amenity="school", name="Real School", operator="Real Operator"),
                    building(2, -20, 6, 10, 10, shop="convenience", brand="Real Brand"),
                    way(3, ring(40, 40, 60, 60), landuse="orchard", name="Real Barangay")]
        with tempfile.TemporaryDirectory() as out:
            O.build(elements, SIZE, os.path.join(out, "suburb"))
            for folder, _, names in os.walk(out):
                for name in names:
                    with open(os.path.join(folder, name), "rb") as f:
                        data = f.read()
                    self.assertNotIn(b"Real ", data, name)
            with open(os.path.join(out, "suburb", "LICENSE.txt"), "rb") as f:
                self.assertIn(b"OpenStreetMap", f.read())


class FuelAndPlaces(unittest.TestCase):
    ROADS = [way(i, [(-400, z), (400, z)], highway="residential") for i, z in enumerate((-300, 0, 300))]

    def test_the_count_is_a_setting_and_they_are_spread(self):
        land = O.terrain(self.ROADS, 1024)
        for count in (2, 6):
            spots = O.fuel_stations(self.ROADS, land, [("gas_station@s", -500, -500)], 1024, count)
            self.assertEqual(len(spots), count)
            self.assertTrue(all(name.startswith("gas_station@") for name, _, _ in spots))
            apart = min(((a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2) ** 0.5 for a in spots for b in spots if a != b)
            self.assertGreater(apart, 100)

    def test_a_cluster_gets_a_made_up_name(self):
        spots = [("nipa_hut@s", 1000 + 8 * (i % 10), 8 * (i // 10)) for i in range(100)]
        spots += [("nipa_hut@s", 8 * (i % 10), 8 * (i // 10)) for i in range(70)]
        spots += [("nipa_hut@s", -1500 + 8 * i, 0) for i in range(5)]
        places = O.place_names(spots, 6016)
        self.assertEqual([p["name"] for p in places], list(O.PLACE_NAMES[:2]))
        self.assertLess(abs(places[0]["x"] - 36), 10)  # the most central first
        self.assertLess(abs(places[1]["x"] - 1036), 10)


class Suburb(unittest.TestCase):
    """The committed map, maps/suburb."""

    @classmethod
    def setUpClass(cls):
        root = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "maps", "suburb")

        def read(*name):
            with open(os.path.join(root, *name), encoding="utf-8") as f:
                return json.load(f)

        templates = read("buildings.json")
        entries, large = [], {}
        for name in os.listdir(os.path.join(root, "regions")):
            region = read("regions", name)
            for chunk in region["chunks"].values():
                entries += chunk.get("buildings", [])
            large.update((e["id"], e) for e in region["large"])
        cls.names = [e["template"].split("@")[0] for e in entries + list(large.values())]
        cls.kinds = {name.split("@")[0]: t["kind"] for name, t in templates.items()}
        cls.meta = read("map.json")
        cls.rects = []  # (x0, z0, x1, z1)
        for e in entries + list(large.values()):
            w, d = templates[e["template"]]["size"]
            cls.rects.append((e["x"], e["z"], e["x"] + w, e["z"] + d))

    def test_fuel_stations_and_names(self):
        self.assertEqual(sum(self.kinds[n] == "gas" for n in self.names), O.FUEL_STATIONS)
        places = self.meta["places"]
        self.assertGreaterEqual(len(places), 8)
        self.assertTrue(all(p["name"] in O.PLACE_NAMES for p in places))

    def test_buildings_stand_apart(self):
        apart = 2 * O.LOT_MAIN  # the smallest lots, along the main roads
        buckets, close = {}, []
        for r in self.rects:
            keys = O._buckets_of(r[0] - apart, r[1] - apart, r[2] + apart, r[3] + apart)
            for other in {o for key in keys for o in buckets.get(key, ())}:
                if gap(r, other) < 2:  # houses filled in along streets and camp shelters stand closer than lots
                    close.append((other, r))
            for key in keys:
                buckets.setdefault(key, []).append(r)
        self.assertEqual(close[:5], [], len(close))

    def test_many_house_templates_are_used(self):
        houses = {n for n in self.names if self.kinds[n] in O.HOUSE_KINDS}
        self.assertGreaterEqual(len(houses), 14, sorted(houses))  # the small checked set and its mirrors


BBOX = (14.40, 120.93, 14.41, 120.94)  # about 1.1 km: one tile
WIDE = (14.40, 120.93, 14.42, 120.94)  # two tiles


def reply(*ids, **extra):
    body = {"elements": [{"type": "way", "id": i} for i in ids]}
    body.update(extra)
    return io.BytesIO(json.dumps(body).encode())


@mock.patch.object(O.time, "sleep")
class Fetch(unittest.TestCase):
    def test_caches_and_drops_duplicates(self, sleep):
        asked = []

        def get(request, timeout=None):
            asked.append(request)
            return reply(2, 1)

        with tempfile.TemporaryDirectory() as cache:
            self.assertEqual([e["id"] for e in O.fetch(WIDE, cache, get)], [1, 2])
            self.assertEqual(len(asked), 2)
            self.assertEqual(asked[0].get_header("User-agent"), "dead-hours-map-tool")
            sleep.assert_called_once_with(2)
            O.fetch(WIDE, cache, get)
            self.assertEqual(len(asked), 2)

    def test_shops_are_a_download_of_their_own(self, sleep):
        asked = []

        def get(request, timeout=None):
            asked.append(urllib.parse.unquote_plus(request.data.decode()))
            return reply(1)

        with tempfile.TemporaryDirectory() as cache:
            O.fetch(BBOX, cache, get)
            O.fetch(BBOX, cache, get, O.SHOP_QUERY)
            O.fetch(BBOX, cache, get, O.SHOP_QUERY)
        self.assertEqual(len(asked), 2)
        self.assertIn('nwr["shop"]', asked[1])

    def test_failed_download_is_not_cached(self, sleep):
        class Half(io.BytesIO):
            def read(self, *a):
                raise ConnectionResetError("half way")

        for bad in (lambda *a, **k: Half(), lambda *a, **k: io.BytesIO(b'{"elements": [')):
            with tempfile.TemporaryDirectory() as cache:
                with self.assertRaises((OSError, ValueError)):
                    O.fetch(BBOX, cache, bad)
                self.assertEqual(os.listdir(cache), [])
                self.assertEqual(len(O.fetch(BBOX, cache, lambda *a, **k: reply(1))), 1)

    def test_backs_off_when_the_server_is_busy(self, sleep):
        replies = [urllib.error.HTTPError("u", 429, "busy", {}, None), reply(9, remark="runtime error: timed out"),
                   reply(1)]

        def get(request, timeout=None):
            r = replies.pop(0)
            if isinstance(r, Exception):
                raise r
            return r

        with tempfile.TemporaryDirectory() as cache:
            self.assertEqual([e["id"] for e in O.fetch(BBOX, cache, get)], [1])
        self.assertEqual([c.args[0] for c in sleep.call_args_list], [10, 20])


class Write(unittest.TestCase):
    def test_regions_and_single_line_json(self):
        templates = {"hall": {"size": [40, 8]}}
        meta = {"name": "t", "chunk_min": [-32, -32], "chunk_max": [31, 31], "spawn_points": [[0, 0]]}
        chunks = {(-1, 0): {"roads": [[-32, 0, 32, 5]], "trees": []}, (16, 0): {"trees": [[512.5, 1.5]]},
                  (1, 1): {"roads": []}}
        with tempfile.TemporaryDirectory() as out:
            os.makedirs(os.path.join(out, "regions"))
            open(os.path.join(out, "regions", "9_9.json"), "w").close()  # from an earlier run
            meta["zones"] = [{"id": "a"}, {"id": "b"}]
            districts = {(-1, 0): "a", (17, 2): "b"}
            O.write_map(out, chunks, [{"template": "hall", "x": 500, "z": 0}], meta, templates, districts)
            self.assertEqual(sorted(os.listdir(os.path.join(out, "regions"))),
                             sorted("%d_%d.json" % (x, z) for x in range(-2, 2) for z in range(-2, 2)))

            def raw(*name):
                with open(os.path.join(out, *name), "rb") as f:
                    return f.read()

            data = raw("regions", "-1_0.json")
            empty = ["." * 16] * 16
            self.assertEqual(json.loads(data), {"chunks": {"-1_0": {"roads": [[-32, 0, 32, 5]]}}, "large": [],
                                                "zones": ["." * 15 + "0"] + empty[1:]})
            self.assertEqual(data.count(b"\n"), 1)
            self.assertEqual(json.loads(raw("regions", "1_0.json"))["zones"][2], ".1" + "." * 14)
            entry = [{"id": 0, "template": "hall", "x": 500, "z": 0}]
            self.assertEqual(json.loads(raw("regions", "0_0.json"))["large"], entry)
            self.assertEqual(json.loads(raw("regions", "1_0.json"))["large"], entry)
            got = json.loads(raw("map.json"))
            self.assertEqual((got["format"], got["region"]), (1, 16))
            self.assertEqual(raw("map.json").count(b"\n"), 1)
            self.assertEqual(json.loads(raw("buildings.json")), templates)


if __name__ == "__main__":
    unittest.main()
