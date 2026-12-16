import unittest
import numpy as np
from occlusion import bridge, repair_handoffs


class OcclusionTests(unittest.TestCase):
    def setUp(self):
        self.xy = np.full((25,2), np.nan)
        self.xy[0], self.xy[-1] = [2,3], [3,4]
        self.frames = [{"players":[dict(playerId=1,footX=110,footY=230,boxHeight=180)]}
                       for _ in self.xy]
        for t in (0,-1):
            self.frames[t]["players"].append(dict(playerId=3,footX=100,footY=170,boxHeight=90))

    def run_bridge(self):
        return bridge(self.xy,self.frames,3,30,10)

    def test_covered(self):
        self.assertEqual(self.run_bridge().sum(),23)
        np.testing.assert_allclose(self.xy[12],[2.5,3.5])

    def test_no_blocker(self):
        for f in self.frames:
            f["players"][0]["footX"] = 500
        self.assertFalse(self.run_bridge().any())

    def test_no_end(self):
        self.xy[-1] = np.nan
        self.assertFalse(self.run_bridge().any())

    def test_too_long(self):
        self.assertFalse(bridge(self.xy,self.frames,3,10,3).any())

    def test_jump(self):
        self.xy[-1] = [6,6]
        self.assertFalse(self.run_bridge().any())

    def test_fragment(self):
        def point(x):
            return dict(court_x=x,court_y=2,foot_x=x*40,foot_y=150,box=[0,0,30,130])
        slots = {3:{t:point(1) for t in range(7,10)},4:{0:point(5),5:point(1),6:point(1)}}
        repair_handoffs(slots,30)
        self.assertIn(5,slots[4])
        for t in (5,6):
            slots[4][t]["farCrop"] = True
        repair_handoffs(slots,30)
        self.assertEqual(set(slots[4]),{0})
        self.assertEqual(slots[3][5]["trackerId"],-3)
