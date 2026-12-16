import unittest
from types import SimpleNamespace
from overhead_return import overhead_returns


class OverheadTests(unittest.TestCase):
    def setUp(self):
        self.hits = [dict(frameIndex=i,timeMs=i*33,hitter="far") for i in (0,50)]
        self.frames = [dict(visible=i<=10 or i>=40,x=800+abs(i-25)*10,
                            y=10+max(0,abs(i-25)-15)*20,timeMs=i*33) for i in range(51)]
        self.contact = SimpleNamespace(raw=[],filtered=[])
        for i in range(51):
            joints = {"right"+name:dict(x=800,y=y,confidence=.9) for name,y in
                      [("Shoulder",330),("Elbow",240),("Wrist",140 if i==25 else 320)]}
            self.contact.raw.append(dict(players=[dict(side="near",playerId=1,
                                                       boxHeight=500,joints=joints)]))
            self.contact.filtered.append(dict(players=[dict(originalId=1)]))

    def detect(self):
        return overhead_returns(self.hits,self.frames,self.contact,30,1920,1080)

    def test_return(self):
        hit = self.detect()[1]
        self.assertEqual(hit["frameIndex"],25)
        self.assertTrue(hit["inferred"])
        self.assertIsNone(hit["x"])

    def test_wrist_alone(self):
        for frame in self.frames:
            frame["visible"]=True
        self.assertEqual(self.detect(),self.hits)

    def test_lob(self):
        for i,f in enumerate(self.frames):
            f["x"]=1000-i*10
        self.assertEqual(self.detect(),self.hits)

    def test_no_swing(self):
        self.contact.raw[25]["players"]=[]
        self.assertEqual(self.detect(),self.hits)

    def test_different_teams(self):
        self.hits[0]["hitter"]="near"
        self.assertEqual(self.detect(),self.hits)
