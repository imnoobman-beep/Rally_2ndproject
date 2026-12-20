import unittest
import numpy as np
from far_recovery import duplicate, merge, region


def player(x):
    return dict(box=np.array([x-15, 100, x+15, 200]), foot_x=x, foot_y=200)


class RecoveryTests(unittest.TestCase):
    def test_duplicate(self):
        self.assertTrue(duplicate(player(100), player(104)))
        self.assertFalse(duplicate(player(100), player(155)))

    def test_missing_only(self):
        existing = player(400)
        slots = {3: {0: existing, 1: player(405)}, 4: {2: player(100)}}
        self.assertEqual(merge(slots, {0:[player(98)], 1:[player(100)]}, 30), 2)
        self.assertIs(slots[3][0], existing)
        self.assertEqual(slots[4][0]["foot_x"], 98)

    def test_isolated_or_impossible(self):
        slots = {k:{0:player(k*100)} for k in (3,4)}
        self.assertEqual(merge(slots, {1:[player(100)], 2:[player(105)], 4:[player(305)]}, 30), 0)

    def test_reversed_order(self):
        slots = {}
        merge(slots, {0:[player(100), player(300)], 1:[player(295), player(110)]}, 30)
        self.assertEqual(slots[3][1]["foot_x"], 110)
        self.assertEqual(slots[4][1]["foot_x"], 295)

    def test_color_breaks_tie_when_paths_cross(self):
        dark = dict(player(100), shirt=np.zeros(3))
        light = dict(player(100), shirt=np.full(3, 180.))
        slots = {3: {0: dark}, 4: {0: light}}
        merge(slots, {i:[light.copy(), dark.copy()] for i in [1, 2]}, 30)
        np.testing.assert_equal(slots[3][1]["shirt"], dark["shirt"])

    def test_projection(self):
        inverse = np.linalg.inv([[100,0,400],[0,30,420],[0,0,1]])
        x,y,r,b = region(inverse, 1920,1080)
        self.assertTrue(x < 400 and y < 420 and r > 1010 and b > 621)

    def test_backfill_before_first_anchor(self):
        slots = {3:{20:player(300)}}
        merge(slots, {i:[player(100), player(300)] for i in range(20)}, 30)
        self.assertEqual(slots[3][0]["foot_x"], 300)


if __name__ == "__main__":
    unittest.main()
