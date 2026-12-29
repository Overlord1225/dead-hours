import io
import json
import os
import sys
import tempfile
import unittest
import urllib.error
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

    def test_wall_crossed_by_a_road_has_a_gap(self):
        for points in ([(0, -60), (0, 60)], [(-40, -60), (40, 60)]):  # straight and slanted
            t = O.terrain([way(1, [(-60, 10), (60, 10)], barrier="wall"), way(2, points, highway="residential")], SIZE)
            have = {x for h, x, z in units(t["walls"]) if h and z == 10}
            gap = [x for x in range(-60, 60) if x not in have]
            self.assertGreaterEqual(len(gap), 5)
            self.assertTrue(have)

    def test_walls_are_cut_to_chunks(self):
        t = O.terrain([way(1, [(-60, 10), (60, 10)], barrier="wall")], SIZE)
        self.assertEqual(len(t["walls"]), 4)
        for x0, z0, x1, z1 in t["walls"]:
            self.assertEqual(x0 // 32, (x1 - 1) // 32)

    def test_walls_are_never_one_meter_apart(self):
        elements = [way(1, [(-60, 10), (60, 10)], barrier="wall"), way(2, [(-60, 11), (60, 11)], barrier="wall"),
                    way(3, [(-50, 30), (0, 30)], barrier="wall"), way(4, [(1, 30), (50, 30)], barrier="wall"),
                    way(5, [(-50, -50), (37, 44)], barrier="wall"), way(6, [(-48, -50), (39, 44)], barrier="wall"),
                    way(7, ring(5, -40, 1, 20), barrier="wall")]
        walls = O.terrain(elements, SIZE)["walls"]
        self.assertTrue(walls)
        self.assertEqual(narrow(walls), [])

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
            O.write_map(out, chunks, [{"template": "hall", "x": 500, "z": 0}], meta, templates)
            self.assertEqual(sorted(os.listdir(os.path.join(out, "regions"))), ["-1_0.json", "0_0.json", "1_0.json"])

            def raw(*name):
                with open(os.path.join(out, *name), "rb") as f:
                    return f.read()

            data = raw("regions", "-1_0.json")
            self.assertEqual(data, b'{"chunks":{"-1_0":{"roads":[[-32,0,32,5]]}},"large":[]}\n')
            entry = [{"id": 0, "template": "hall", "x": 500, "z": 0}]
            self.assertEqual(json.loads(raw("regions", "0_0.json"))["large"], entry)
            self.assertEqual(json.loads(raw("regions", "1_0.json"))["large"], entry)
            got = json.loads(raw("map.json"))
            self.assertEqual((got["format"], got["region"]), (1, 16))
            self.assertEqual(raw("map.json").count(b"\n"), 1)
            self.assertEqual(json.loads(raw("buildings.json")), templates)


if __name__ == "__main__":
    unittest.main()
