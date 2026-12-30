import copy
import math
import os
import re
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "tools"))

import city_templates
import suburb_templates as S

# id: (w, d, storeys)
NEW = {"house_s": (6, 6, 1), "house_m": (6, 8, 1), "house_l": (8, 10, 1), "house2_a": (9, 10, 2), "house2_b": (11, 10, 2),
       "shophouse": (8, 12, 2), "clinic": (14, 12, 2), "school2": (24, 14, 2), "waiting_shed": (5, 3, 1),
       "farmhouse": (12, 9, 1), "mall_hall": (64, 48, 2)}


# The houses added for Phase 10.
HOUSES = ("house_kanto", "house_sala", "house_hardin", "house_gitna", "house_hanay", "house_maluwang",
          "house_mahaba", "house_mansion", "house2_kusina", "house2_tanaw", "house2_bakuran")


def storeys(t):
    return [t] + t.get("floors", [])


def short_side(r):
    return min(r["rect"][2], r["rect"][3])


def wall_cells(t, n):
    """The cells the walls of storey n block, as scripts/building_geometry.gd does: a wall on line L blocks the
    cells after it, and a flight has walls on its sides and at one end."""
    w, d = t["size"]
    walls = [list(s) for s in storeys(t)[n]["walls"]] + [[0, 0, w, 0], [0, d, w, d], [0, 0, 0, d], [w, 0, w, d]]
    cells = set()
    for x0, z0, x1, z1 in walls:
        if z0 == z1:
            cells |= {(x, z0) for x in range(x0, x1)}
        else:
            cells |= {(x0, z) for z in range(z0, z1)}
    return cells


def flight_cells(t, n):
    cells = set()
    for s in t.get("stairs", []):
        if n in (s["floor"], s["floor"] + 1):
            (x, z), across = s["at"], (3, 5) if s["dir"] in "ns" else (5, 3)
            cells |= {(x + i, z + j) for i in range(across[0]) for j in range(across[1])}
    return cells


def front(t):
    """Side of the front door: the +z one, or the first listed."""
    return "s" if t["door_x"] >= 0 else t["doors"][0]["side"]


class SuburbTemplates(unittest.TestCase):
    def test_new_templates(self):
        for name, (w, d, storeys) in NEW.items():
            self.assertIn(name, S.TEMPLATES)
            t = S.TEMPLATES[name]
            self.assertEqual(t["size"], [w, d], name)
            self.assertEqual(1 + len(t.get("floors", [])), storeys, name)
        self.assertEqual(S.TEMPLATES["farmhouse"]["tags"], ["farm"])
        mall = S.TEMPLATES["mall_hall"]
        self.assertEqual(1 + len(mall["doors"]), 4)

    def test_has_every_city_template(self):
        self.assertTrue(set(city_templates.T) <= set(S.TEMPLATES))

    def test_four_quarter_turns_give_the_original(self):
        for name, t in S.TEMPLATES.items():
            u = copy.deepcopy(t)
            for _ in range(4):
                u = S.rotate(u, "e")
            self.assertEqual(u, t, name)

    def test_rotate_does_not_change_its_input(self):
        before = copy.deepcopy(S.TEMPLATES["school2"])
        S.rotate(S.TEMPLATES["school2"], "w")
        self.assertEqual(S.TEMPLATES["school2"], before)

    def test_rotate_east(self):
        for name, t in S.TEMPLATES.items():
            u = S.rotate(t, "e")
            self.assertEqual(u["size"], [t["size"][1], t["size"][0]], name)
            self.assertEqual(front(u), "e", name)
            self.assertEqual(u["door_x"], -1, name)

    def test_rotate_to_each_side(self):
        t = S.TEMPLATES["house_s"]
        self.assertEqual(S.rotate(t, "s"), t)
        for side in "nwe":
            self.assertEqual(front(S.rotate(t, side)), side)

    def test_containers_touch_no_wall(self):
        # A wall on line L blocks the cells on one side of it only, so turning moves a container that stands on
        # the other side onto the wall.
        for name, t in S.TEMPLATES.items():
            w, d = t["size"]
            for floor in [t] + t.get("floors", []):
                walls = floor["walls"] + [[0, 0, w, 0], [0, d, w, d], [0, 0, 0, d], [w, 0, w, d]]
                for ct in floor["containers"]:
                    x, z = (math.floor(p) for p in ct["pos"])
                    for x0, z0, x1, z1 in walls:
                        if z0 == z1:
                            self.assertFalse(z0 in (z, z + 1) and x0 <= x < x1, (name, ct))
                        else:
                            self.assertFalse(x0 in (x, x + 1) and z0 <= z < z1, (name, ct))

    def test_containers_turn_with_the_building(self):
        # "turn": 1 lays the long side of a container along z instead of x.
        t = S.TEMPLATES["house_s"]
        for side, turned in (("s", 0), ("e", 1), ("n", 0), ("w", 1)):
            u = S.rotate(t, side)
            self.assertEqual([ct.get("turn", 0) for ct in u["containers"]], [turned] * len(t["containers"]), side)

    def test_mirroring_twice_gives_the_original(self):
        for name, t in S.TEMPLATES.items():
            self.assertEqual(S.mirror(S.mirror(t)), t, name)

    def test_mirror_moves_containers_doors_and_flights(self):
        t = S.TEMPLATES["house2_bakuran"]
        u = S.mirror(t)
        w = t["size"][0]
        for n in (0, 1):
            self.assertEqual({(int(c["pos"][0] // 1), int(c["pos"][1] // 1)) for c in storeys(u)[n]["containers"]},
                             {(w - 1 - int(c["pos"][0] // 1), int(c["pos"][1] // 1)) for c in storeys(t)[n]["containers"]})
            self.assertEqual(flight_cells(u, n), {(w - 1 - x, z) for x, z in flight_cells(t, n)})
        self.assertEqual(u["door_x"], w - t["door_x"])
        self.assertEqual(u["stairs"][0]["dir"], "w")
        self.assertEqual(u["stairs"][0]["at"], [w - 7, 2])

    def test_every_house_has_a_mirrored_one(self):
        houses = {n for n, t in S.TEMPLATES.items() if t["kind"] in S.HOUSE_LIKE}
        self.assertGreaterEqual(len(houses), 46)
        for name in houses:
            if not name.endswith("_m"):
                self.assertEqual(S.TEMPLATES[name + "_m"], S.mirror(S.TEMPLATES[name]), name)

    def test_sizes_are_those_of_the_containers(self):
        path = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "scripts", "container.gd")
        with open(path, encoding="utf-8") as f:
            block = f.read().split("const SIZES := {")[1].split("}")[0]
        found = {k: (float(x), float(z)) for k, x, z in
                 re.findall(r'"(\w+)": Vector3\(([\d.]+), [\d.]+, ([\d.]+)\)', block)}
        self.assertEqual(S.SIZES, found)

    def test_snug_templates_turn_back(self):
        for name, t in S.TEMPLATES.items():
            u = S.snug(t)
            v = copy.deepcopy(u)
            for _ in range(4):
                v = S.rotate(v, "e")
            self.assertEqual(v, u, name)

    def test_furniture_stands_clear_of_the_wall_faces(self):
        for name, t in S.TEMPLATES.items():
            for side in S.SIDES:
                u = S.rotate(t, side)
                w, d = u["size"]
                for n, floor in enumerate(storeys(u)):
                    walls = floor["walls"] + [[0, 0, w, 0], [0, d, w, d], [0, 0, 0, d], [w, 0, w, d]]
                    if u.get("partition") and n == 0:
                        walls += S.v(u["partition"]["x"], 0, d, [u["partition"]["gap_z"]])
                    for ct in floor["containers"]:
                        (x, z), (hx, hz) = ct["pos"], S.half_size(ct)
                        for x0, z0, x1, z1 in walls:
                            self.assertFalse(x - hx < x1 + 0.149 and x + hx > x0 - 0.149 and
                                             z - hz < z1 + 0.149 and z + hz > z0 - 0.149,
                                             (name, side, n, ct, [x0, z0, x1, z1]))

    def test_rooms_are_large_enough(self):
        for name, t in S.TEMPLATES.items():
            if t["kind"] not in ("house", "rowhouse", "apartment"):
                continue
            for floor in storeys(t):
                for r in floor["rooms"]:
                    least = 3 if r["type"] in ("bathroom", "storage", "garage") else 4
                    self.assertGreaterEqual(short_side(r), least, (name, r))

    def test_every_storey_has_a_free_square(self):
        for name, t in S.TEMPLATES.items():
            if t["kind"] not in ("house", "rowhouse", "apartment"):
                continue
            w, d = t["size"]
            for n, floor in enumerate(storeys(t)):
                taken = wall_cells(t, n) | flight_cells(t, n) | {(int(c["pos"][0] // 1), int(c["pos"][1] // 1))
                                                                  for c in floor["containers"]}
                self.assertTrue(any(all((x + i, z + j) not in taken for i in range(3) for j in range(3))
                                    for x in range(w - 2) for z in range(d - 2)), (name, n))

    def test_two_storey_houses(self):
        for name, t in S.TEMPLATES.items():
            if t["kind"] != "house" or not t.get("floors"):
                continue
            w, d = t["size"]
            self.assertTrue(w >= 9 and d >= 10, name)
            for s in t["stairs"]:
                (x, z), (sw, sd) = s["at"], (3, 5) if s["dir"] in "ns" else (5, 3)
                self.assertGreaterEqual(max(x, z, w - x - sw, d - z - sd), 4, name)

    def test_more_houses(self):
        self.assertGreaterEqual(len(HOUSES), 10)
        layouts = set()
        for name in HOUSES:
            t = S.TEMPLATES[name]
            self.assertEqual(t["kind"], "house", name)
            w, d = t["size"]
            self.assertTrue(8 <= w <= 14 and 8 <= d <= 12, name)
            layouts.add(str((t["size"], t["walls"])))
        self.assertEqual(len(layouts), len(HOUSES))
        self.assertGreaterEqual(sum(bool(S.TEMPLATES[n].get("floors")) for n in HOUSES), 3)
        self.assertGreaterEqual(sum(any(short_side(r) >= 5 for f in storeys(S.TEMPLATES[n]) for r in f["rooms"])
                                    for n in HOUSES), 6)

    def test_hall(self):
        t = S.hall(20, 16)
        self.assertEqual(t["size"], [20, 16])
        self.assertEqual(t["kind"], "warehouse")
        self.assertGreaterEqual(t["door_x"], 1)
        self.assertTrue(any(c["kind"] == "shelf" for c in t["containers"]))


if __name__ == "__main__":
    unittest.main()
