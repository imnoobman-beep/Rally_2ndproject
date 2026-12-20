import unittest
from unittest.mock import patch
from flight_hits import frozen_returns


class FrozenReturnTests(unittest.TestCase):
    def setUp(self):
        self.hits = [dict(hitter="far", frameIndex=i) for i in (0,30)]
        self.frames = [dict(visible=True, x=x, y=100, timeMs=i*33)
                       for i,x in enumerate([500-i*20 for i in range(10)]
                                            + [320]*7 + [100+i*20 for i in range(14)])]

    def count(self, motion=.4):
        with patch("flight_hits.owner", return_value=dict(side="near",playerId=1,
                   contested=False,armMotion=motion,wristDistanceRatio=.4)):
            return frozen_returns(self.hits,self.frames,None,30,1000)

    def test_reversal(self):
        hits = self.count()
        self.assertEqual(len(hits),3)
        self.assertTrue(hits[1]["estimatedContact"] and hits[1]["inferred"])

    def test_no_swing(self):
        self.assertEqual(self.count(.05),self.hits)

    def test_no_stall(self):
        for i in range(10,17):
            self.frames[i]["x"] -= (i-9)*15
        self.assertEqual(self.count(),self.hits)

    def test_already_alternating(self):
        self.hits[1]["hitter"] = "near"
        self.assertEqual(self.count(),self.hits)
