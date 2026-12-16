import unittest
from types import SimpleNamespace
from flight_hits import detect_turns


class FlightTests(unittest.TestCase):
    def detect(self, xs, racket=False, scale=1):
        frames = [dict(x=x and x*scale, y=100*scale, timeMs=round(i*1000/30),
                       visible=x is not None) for i,x in enumerate(xs)]
        players = [dict(playerId=i,originalId=i,side='near') for i in (1,2)]
        poses = [dict(playerId=i,boxHeight=200*scale,footY=250*scale,
                      joints={'rightWrist':dict(x=x*scale,y=100*scale,confidence=.99)})
                 for i,x in [(1,200),(2,800)]]
        contact = SimpleNamespace(filtered=[{'players':players}]*len(xs),
                                  raw=[{'players':poses}]*len(xs),
                                  find=lambda *_: dict(side='near',playerId=1,
                                      racketDistanceRatio=0.) if racket else None)
        return detect_turns(frames,contact,30,1920*scale,[])

    def test_no_racket(self):
        for scale in (.5,1,2):
            hits = self.detect([120,140,160,180,200,180,160,140],scale=scale)
            self.assertEqual([h['frameIndex'] for h in hits],[4])

    def test_gap(self):
        hits = self.detect([100,120,140,160,None,None,None,160,140,120])
        self.assertEqual(len(hits),1)
        self.assertTrue(hits[0]['estimatedContact'])

    def test_no_bend(self):
        for xs in ([200]*10,list(range(100,300,20)),[200,201,198,202]*4):
            self.assertEqual(self.detect(xs,racket=True),[])

    def test_long_gap(self):
        self.assertEqual(self.detect([120,140,160,180]+[None]*10+[180,160,140]),[])

    def test_soft_contact(self):
        xs=[176,182,188,194,200,194,188,182]
        self.assertFalse(self.detect(xs))
        self.assertEqual(self.detect(xs,True)[0]['evidence'],'racket')
