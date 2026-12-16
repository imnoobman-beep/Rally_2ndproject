import unittest
import numpy as np
from portrait_motion import fuse, refine, static_points


class PortraitTests(unittest.TestCase):
    def test_camera_pan(self):
        offsets = np.array([[3*i, 0] for i in range(12)])
        light = {i:(25+3*i, 120) for i in range(12)}
        self.assertEqual(static_points(light, offsets, 360, 30), set(light))

    def test_screen_text(self):
        points = {i:(100,50) for i in range(12)}
        self.assertEqual(static_points(points, np.zeros((12,2)), 360, 30), set(points))

    def test_no_model_evidence(self):
        self.assertFalse(fuse({},np.zeros((10,2)),[[]]*10,360,30,{}))

    def test_extend_only_near_flight(self):
        raw = {i:dict(x=100+5*i,y=100) for i in range(5,12)}
        data = [[(100+5*i,100,15),(250+6*i,200,15)] for i in range(5)]+[[]]*7
        out = fuse(raw,np.zeros((12,2)),data,360,30,{})
        self.assertEqual(out[0],dict(x=100,y=100,source="motion"))
        self.assertEqual(out[5]["source"],"tracknet")

    def test_landscape_unchanged(self):
        raw = {0:dict(x=4,y=7)}
        self.assertIs(refine(raw,dict(mode="doubles"),dict(width=1920,height=1080,fps=30)), raw)

    def test_singles_unchanged(self):
        raw = {0:dict(x=4,y=7)}
        self.assertIs(refine(raw,dict(mode="singles"),dict(width=720,height=1280,fps=30)), raw)
