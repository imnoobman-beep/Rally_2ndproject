import unittest
from short_exchange import supported_pair


class PairTests(unittest.TestCase):
    def setUp(self):
        self.hits = [dict(hitter=side, frameIndex=t, playerId=pid, angle=120,
                          evidence="trajectory", armMotion=.32, wristDistanceRatio=.3)
                     for side,t,pid in [("near",0,1),("far",20,3)]]
        self.frames = [dict(visible=True,x=100+i*10,y=300-i*4) for i in range(21)]

    def valid(self):
        return supported_pair(self.hits,self.frames,1000,600,30)

    def test_exchange(self):
        self.assertTrue(self.valid())
        self.frames[5]["visible"] = False
        self.assertTrue(self.valid())

    def test_weak_contacts(self):
        for key,val in dict(estimatedContact=True,inferred=True,contested=True,
                            playerId=None,hitter="near",armMotion=.1,angle=45,
                            wristDistanceRatio=.7).items():
            with self.subTest(key=key):
                old = self.hits[1].copy()
                self.hits[1][key] = val
                self.assertFalse(self.valid())
                self.hits[1] = old

    def test_gap(self):
        for f in self.frames[3:10]:
            f["visible"] = False
        self.assertFalse(self.valid())

    def test_jump(self):
        self.frames[9]["x"] += 300
        self.assertFalse(self.valid())

    def test_stationary(self):
        self.frames = [self.frames[0]]*21
        self.assertFalse(self.valid())
