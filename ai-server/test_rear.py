import unittest
from unittest.mock import patch
import numpy as np
from flight_hits import resolve_overlap
from shuttle_motion import recover


class RearTests(unittest.TestCase):
    def simulate(self, moving):
        frames = []
        images = []
        for i in range(14):
            x = 30 + 6*i
            frames.append(dict(visible=i not in (6,7,8),x=x,y=60))
            img = np.zeros((120,640,3),np.uint8)
            if moving:
                img[58:63,x-2:x+3] = 255
            img[20:23,20:23] = 255
            images.append((True,img))
        with patch("shuttle_motion.cv2.VideoCapture") as cap:
            cap.return_value.read.side_effect=images
            n=recover(dict(frames=frames,fps=30,width=640,height=120),"clip")
        self.assertEqual(frames[5]['x'],60)
        return n

    def test_moving(self):
        self.assertEqual(self.simulate(True),3)

    def test_static(self):
        self.assertEqual(self.simulate(False),0)

    def test_ambiguous(self):
        hits=[dict(hitter='near',side='near',armMotion=m,angle=130,timeMs=i*400)
              for i,m in enumerate((.4,.2,.35))]
        resolve_overlap(hits)
        self.assertEqual(hits[1]['hitter'],'near')
        hits[1]['contested']=True
        resolve_overlap(hits)
        self.assertEqual(len(hits),3)
        self.assertEqual(hits[1]['hitter'],'far')
        self.assertIsNone(hits[1]['playerId'])

