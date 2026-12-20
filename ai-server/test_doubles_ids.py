import unittest
from doubles_ids import assign_slots


def point(x, y=3):
    return dict(court_x=x, court_y=y)


class DoublesIds(unittest.TestCase):
    def test_reappear_and_exclude_neighbor(self):
        tracks = {3: {i: point(2) for i in range(50)}, 4: {0: point(4)},
                  11: {42: point(4.5)}, 12: {1: point(12)}}
        result = assign_slots(tracks, dict.fromkeys(tracks, 'far'), 30)
        self.assertEqual(set(result), {3, 4})
        self.assertEqual(set(result[4]), {0, 42})
        self.assertEqual(result[4][42]['trackerId'], 11)

    def test_crossing_and_new_ids(self):
        tracks = {5: {i: point(2+i*.2, 9) for i in range(12)},
                  6: {i: point(4-i*.2, 9) for i in range(12)},
                  8: {13: point(1.4, 9)}, 9: {13: point(4.6, 9)}}
        result = assign_slots(tracks, dict.fromkeys(tracks, 'near'), 30)
        self.assertEqual(result[1][13]['trackerId'], 9)
        self.assertEqual(result[2][13]['trackerId'], 8)

    def test_jump_does_not_change_raw_position(self):
        tracks = {20: {0: point(2, 1), 1: point(2, -4), 2: point(2, 1)}}
        result = assign_slots(tracks, {20: 'far'}, 30)
        self.assertEqual(result[3][1]['court_y'], -4)
        self.assertEqual(len(result[3]), 3)
