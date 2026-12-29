import copy
import math
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "tools"))

import city_templates
import suburb_templates as S

# id: (w, d, storeys). house2_a is 9 m deep: a 5 m flight needs 2 m at each end.
NEW = {"house_s": (6, 6, 1), "house_m": (6, 8, 1), "house_l": (8, 10, 1), "house2_a": (8, 9, 2), "house2_b": (10, 10, 2),
       "shophouse": (8, 12, 2), "clinic": (14, 12, 2), "school2": (24, 14, 2), "waiting_shed": (5, 3, 1),
       "farmhouse": (12, 9, 1), "mall_hall": (64, 48, 2)}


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

    def test_hall(self):
        t = S.hall(20, 16)
        self.assertEqual(t["size"], [20, 16])
        self.assertEqual(t["kind"], "warehouse")
        self.assertGreaterEqual(t["door_x"], 1)
        self.assertTrue(any(c["kind"] == "shelf" for c in t["containers"]))


if __name__ == "__main__":
    unittest.main()
