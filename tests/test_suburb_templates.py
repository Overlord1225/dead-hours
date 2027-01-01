import copy
import math
import os
import re
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "tools"))

import suburb_templates as S

# id: (w, d, storeys)
# The whole set the map is built from. id: (w, d, storeys)
NEW = {"nipa_hut": (6, 6, 1), "bahay_kubo": (9, 9, 2), "ancestral_house": (13, 14, 2), "bungalow": (11, 10, 1), "townhouse": (11, 12, 2), "shophouse": (8, 16, 2), "health_station": (13, 13, 1), "school_2f": (14, 20, 2), "farmhouse": (11, 9, 1),
       "bale": (6, 6, 1), "granary": (5, 5, 1), "lodge": (13, 15, 2), "view_deck": (12, 9, 1), "trail_shed": (6, 4, 1),
       "town_hall": (18, 15, 2), "ranger_station": (13, 9, 1), "carving_workshop": (11, 8, 1), "sawmill_shed": (16, 10, 1)}
SET = {"rowhouse_social", "rowhouse_econ", "duplex", "single_econ", "bungalow", "townhouse", "house_two", "farmhouse",
       "nipa_hut", "bahay_kubo", "ancestral_house", "sari_sari_house", "carinderia", "pharmacy", "hardware_store", "shophouse", "gas_station",
       "school_2f", "health_station", "police_station", "barangay_hall", "chapel", "public_market", "covered_court",
       "camp_hut", "tarp_tent", "tarp_tent2", "camp_tent", "hunter_hut", "cabin", "cabin_long",
       "shack", "boarding_house", "bakery", "water_station", "convenience_store", "fire_station", "city_hall", "hospital",
       "bale", "granary", "lodge", "view_deck", "trail_shed", "town_hall", "ranger_station", "carving_workshop",
       "sawmill_shed", "parish_church", "warehouse", "warehouse2", "shophouse_3f", "office_3f", "jeepney_terminal"}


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
        names = {name for name in S.TEMPLATES if not name.endswith("_m")}
        self.assertEqual({re.sub(r"_[23]$", "", n) if re.sub(r"_[23]$", "", n) in SET else n for n in names}, SET)
        for name in S.HOMES:  # three furniture arrangements of a house type, the same things to search in each
            if re.search(r"_[23]$", name) and not name.endswith("_m"):
                base = S.TEMPLATES[name[:-2]]
                kinds = lambda t: sorted(c["kind"] for f in S.storeys_of(t) for c in f["containers"] if c["kind"] in S.SEARCHABLE)
                self.assertEqual(kinds(S.TEMPLATES[name]), kinds(base), name)

    def test_four_quarter_turns_give_the_original(self):
        for name, t in S.TEMPLATES.items():
            u = copy.deepcopy(t)
            for _ in range(4):
                u = S.rotate(u, "e")
            self.assertEqual(u, t, name)

    def test_rotate_does_not_change_its_input(self):
        before = copy.deepcopy(S.TEMPLATES["school_2f"])
        S.rotate(S.TEMPLATES["school_2f"], "w")
        self.assertEqual(S.TEMPLATES["school_2f"], before)

    def test_rotate_east(self):
        for name, t in S.TEMPLATES.items():
            u = S.rotate(t, "e")
            self.assertEqual(u["size"], [t["size"][1], t["size"][0]], name)
            self.assertEqual(front(u), "e", name)
            self.assertEqual(u["door_x"], -1, name)

    def test_rotate_to_each_side(self):
        t = S.TEMPLATES["nipa_hut"]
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
        t = S.TEMPLATES["nipa_hut"]
        for side, turned in (("s", 0), ("e", 1), ("n", 0), ("w", 1)):
            u = S.rotate(t, side)
            self.assertEqual([ct.get("turn", 0) for ct in u["containers"]], [turned] * len(t["containers"]), side)

    def test_mirroring_twice_gives_the_original(self):
        for name, t in S.TEMPLATES.items():
            self.assertEqual(S.mirror(S.mirror(t)), t, name)

    def test_mirror_moves_containers_doors_and_flights(self):
        t = S.TEMPLATES["townhouse"]
        u = S.mirror(t)
        w = t["size"][0]
        for n in (0, 1):
            self.assertEqual({(int(c["pos"][0] // 1), int(c["pos"][1] // 1)) for c in storeys(u)[n]["containers"]},
                             {(w - 1 - int(c["pos"][0] // 1), int(c["pos"][1] // 1)) for c in storeys(t)[n]["containers"]})
            self.assertEqual(flight_cells(u, n), {(w - 1 - x, z) for x, z in flight_cells(t, n)})
        self.assertEqual(u["door_x"], w - t["door_x"])
        for a, b in zip(t["stairs"], u["stairs"]):
            self.assertEqual(b["at"], [w - a["at"][0] - (3 if a["dir"] in "ns" else 5), a["at"][1]])

    def test_every_home_has_a_mirrored_one(self):
        self.assertGreaterEqual(len(S.HOMES), 9)
        for name in S.HOMES:
            self.assertEqual(S.TEMPLATES[name + "_m"], S.mirror(S.TEMPLATES[name]), name)

    def test_sizes_are_those_of_the_containers(self):
        path = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "scripts", "container.gd")
        with open(path, encoding="utf-8") as f:
            block = f.read().split("const SIZES := {")[1].split("}")[0]
        found = {k: (float(x), float(z)) for k, x, z in
                 re.findall(r'"(\w+)": Vector3\(([\d.]+), [\d.]+, ([\d.]+)\)', block)}
        found.pop("cart")  # the fishball cart stands in the street (scripts/street.gd), never in a plan
        self.assertEqual(S.SIZES, found)

    def test_furniture_stands_inside_the_building(self):
        for name, t in S.TEMPLATES.items():
            for side in S.SIDES:
                u = S.rotate(t, side)
                w, d = u["size"]
                for floor in storeys(u):
                    for ct in floor["containers"]:
                        x0, z0, x1, z1 = S._box(ct["kind"], ct["pos"], ct.get("back"), ct.get("face"),
                                                ct.get("slide", 0.0))
                        if "turn" in ct and not ct.get("back") and not ct.get("face") and ct["kind"] != "bed":
                            x, z = ct["pos"]
                            depth, width = S.SIZES[ct["kind"]]
                            x0, z0, x1, z1 = x - width / 2, z - depth / 2, x + width / 2, z + depth / 2
                        self.assertTrue(x0 >= 0 and z0 >= 0 and x1 <= w and z1 <= d, (name, side, ct))

    def test_rooms_are_large_enough(self):
        for name, t in S.TEMPLATES.items():
            if t["kind"] not in ("house", "rowhouse", "apartment"):
                continue
            for floor in storeys(t):
                for r in floor["rooms"]:
                    least = 2 if r["type"] == "hall" else 3
                    self.assertGreaterEqual(short_side(r), least, (name, r))

    def test_every_storey_has_a_free_square(self):
        for name, t in S.TEMPLATES.items():
            if t["kind"] not in ("house", "rowhouse", "apartment"):
                continue
            w, d = t["size"]
            for n, floor in enumerate(storeys(t)):
                taken = wall_cells(t, n) | flight_cells(t, n) | {(int(c["pos"][0] // 1), int(c["pos"][1] // 1))
                                                                  for c in floor["containers"]}
                self.assertTrue(any(all((x + i, z + j) not in taken for i in range(2) for j in range(2))
                                    for x in range(w - 1) for z in range(d - 1)), (name, n))

    def test_two_storey_houses(self):
        upstairs = [name for name, t in S.TEMPLATES.items() if t["kind"] == "house" and t.get("floors")]
        self.assertGreaterEqual(len(upstairs), 3)
        for name in upstairs:
            self.assertEqual(len(S.TEMPLATES[name]["stairs"]), 1, name)

    def test_every_opening_between_rooms_has_a_door(self):
        self.assertEqual(S.NO_DOOR, {})
        for name, t in S.TEMPLATES.items():
            again = copy.deepcopy(t)
            self.assertEqual(S.add_room_doors(again), [], name)
            count = lambda u: [len(f.get("room_doors", [])) for f in storeys(u)]
            self.assertEqual(count(again), count(t), name)
        self.assertEqual(len(S.TEMPLATES["school_2f"]["room_doors"]), 4)
        self.assertEqual(len(S.TEMPLATES["single_econ"]["room_doors"]), 4)

    def test_no_door_swings_into_furniture_or_stairs(self):
        for name, t in S.TEMPLATES.items():
            for side in S.SIDES:
                u = S.rotate(t, side)
                for n, floor in enumerate(storeys(u)):
                    flights = []
                    for st in u.get("stairs", []):
                        if n in (st["floor"], st["floor"] + 1):
                            (x, z), (w, d) = st["at"], (3, 5) if st["dir"] in "ns" else (5, 3)
                            flights.append((x, z, x + w, z + d))
                    for door in floor.get("room_doors", []):
                        self.assertIn(door["swing"], "ns" if door["axis"] == "h" else "we", (name, side, door))
                        self.assertIn(door["hinge"], "we" if door["axis"] == "h" else "ns", (name, side, door))
                        leaf = S._leaf(door["at"][0], door["at"][1], door["axis"], door["swing"], door["hinge"])
                        for box in [S._piece_box(c) for c in floor["containers"]] + flights:
                            self.assertFalse(S._overlap(leaf, box), (name, side, door, box))

    def test_every_way_is_wide_enough_for_a_joystick(self):
        for name, t in S.TEMPLATES.items():
            for side in S.SIDES:
                self.assertEqual(S.blocked_ways(S.rotate(t, side)), [], (name, side))

    def test_the_passage_check_sees_a_narrow_way(self):
        t = copy.deepcopy(S.TEMPLATES["nipa_hut"])
        t["containers"] += [{"pos": [x + 0.5, 3.5], "kind": "dining", "table": ""} for x in (0, 2, 4)]
        t["containers"].append({"pos": [1.0, 1.0], "kind": "shelf", "table": "living"})
        self.assertTrue(S.blocked_ways(t))

    def test_no_table_stands_in_a_home_hallway(self):
        for name, t in S.TEMPLATES.items():
            if t["kind"] not in S.HOME_KINDS:
                continue
            for floor in storeys(t):
                for r in floor["rooms"]:
                    if r["type"] != "hall":
                        continue
                    x, z, w, d = r["rect"]
                    inside = [c["kind"] for c in floor["containers"]
                              if x <= c["pos"][0] < x + w and z <= c["pos"][1] < z + d]
                    self.assertFalse(set(inside) & {"table", "dining", "chair"}, (name, inside))

    def test_an_open_door_stands_clear_of_the_walls(self):
        for name, t in S.TEMPLATES.items():
            for n, floor in enumerate(storeys(t)):
                walls = [(x0 - S.WALL_HALF, z0 - S.WALL_HALF, x1 + S.WALL_HALF, z1 + S.WALL_HALF)
                         for x0, z0, x1, z1 in floor.get("walls", [])]
                for door in floor.get("room_doors", []):
                    leaf = S._leaf(door["at"][0], door["at"][1], door["axis"], door["swing"], door["hinge"])
                    for box in walls:
                        # the foot of the leaf stands in its own wall's line: only what is past that counts
                        line = door["at"][1] if door["axis"] == "h" else door["at"][0]
                        a, b = (1, 3) if door["axis"] == "h" else (0, 2)
                        out = list(leaf)
                        if door["swing"] in "se":
                            out[a] = line + 0.16
                        else:
                            out[b] = line - 0.16
                        self.assertFalse(S._overlap(out, box), (name, n, door, box))

    def test_hall(self):
        t = S.hall(20, 16)
        self.assertEqual(t["size"], [20, 16])
        self.assertEqual(t["kind"], "warehouse")
        self.assertGreaterEqual(t["door_x"], 1)
        self.assertTrue(any(c["kind"] == "rack" for c in t["containers"]))


if __name__ == "__main__":
    unittest.main()
