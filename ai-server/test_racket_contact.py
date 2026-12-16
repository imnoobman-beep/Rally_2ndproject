"""Synthetic contact checks. Run with python -m unittest test_racket_contact."""
import json
import tempfile
import unittest
from pathlib import Path

from racket_contact import RacketContact


class TestContact(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.folder = Path(temp.name)
        def track(**fields):
            return dict(videoName="clip", width=640, height=480, fps=30, mode="doubles",
                        startFrame=300, totalFrames=5,
                        frames=[dict(frameIndex=i, **fields) for i in range(5)])
        self.raw = track(players=[dict(playerId=9, boxHeight=100)])
        filtered = track(players=[dict(playerId=2, originalId=9, side="near")])
        self.shuttle = track(visible=True, x=110, y=110)
        self.rackets = track(detections=[])
        self.box = dict(playerId=2, reason="matched", static=False,
                        xyxy=[100,100,120,120], confidence=.6)
        self.rackets["frames"][2]["detections"] = [self.box]
        (self.folder/"tracking_filtered.json").write_text(json.dumps(filtered))

    def find(self):
        (self.folder/"racket_players.json").write_text(json.dumps(self.rackets))
        contact = RacketContact(self.folder, self.raw, self.shuttle)
        return contact.find(2, self.shuttle["frames"])

    def test_match_uses_filtered_id(self):
        self.assertEqual(self.find()["playerId"], 2)

    def test_static_or_unassigned(self):
        self.box["static"] = True
        self.assertIsNone(self.find())
        self.box.update(static=False, reason="ambiguous")
        self.assertIsNone(self.find())

    def test_same_frame_only(self):
        self.shuttle["frames"][2]["x"] = 170
        self.assertIsNone(self.find())
        self.shuttle["frames"][2].update(x=110, visible=False)
        self.assertIsNone(self.find())

    def test_mismatched_start(self):
        self.rackets["startFrame"] = 0
        with self.assertRaises(ValueError):
            self.find()
