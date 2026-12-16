import unittest
from contact_scale import player_scales


class TestScale(unittest.TestCase):
    def scales(self, heights):
        return player_scales(dict(fps=30, frames=[
            dict(players=[dict(playerId=1,boxHeight=h),dict(playerId=2,boxHeight=400)])
            for h in heights]))

    def test_outlier_and_resolution(self):
        for factor in (.5,1,2):
            sample = self.scales([factor*h for h in [100,100,80,100,100]])[2]
            self.assertEqual(sample, {1:100*factor,2:400})

    def test_depth_change(self):
        h = [100,110,120,130,140,150]
        self.assertEqual([p[1] for p in self.scales(h)],h)

    def test_gap(self):
        result = self.scales([100,100,100,0,50,50])
        self.assertNotIn(1,result[3])
        self.assertEqual(result[4][1],50)

    def test_bounded(self):
        self.assertEqual(self.scales([100,100,40,100,100])[2][1],50)
