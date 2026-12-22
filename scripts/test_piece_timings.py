#!/usr/bin/env python3
"""How a piece's start and end are found, with no recording:
`python3 scripts/test_piece_timings.py`.

`timed` gets the text, the words heard with their times, the recording's
silences, its first and last sound and its length. (The module imports
nothing heavy until a recording is really heard.)
"""

import sys, unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import piece_timings as pt  # noqa: E402

TEXT = "Never was triumph like this. Earth rises to heaven."
HEARD = [("Never", 0.5, 0.8), ("was", 0.8, 1.0), ("triumph", 1.0, 1.5), ("like", 1.5, 1.7), ("this.", 1.7, 2.0),
         ("Earth", 3.0, 3.4), ("rises", 3.4, 3.8), ("to", 3.8, 3.9), ("heaven.", 3.9, 4.5)]


def run(text, heard, quiet, last=None):
    last = last or heard[-1][2]
    return pt.timed(text, heard, quiet, heard[0][1], last, last + 0.5)


class Timed(unittest.TestCase):
    def test_a_pause_between_two_pieces_is_their_boundary(self):
        lines, why = run(TEXT, HEARD, [(2.0, 3.0)])
        self.assertIsNone(why)
        self.assertEqual([l["text"] for l in lines], ["Never was triumph like this.", "Earth rises to heaven."])
        self.assertEqual((lines[0]["start"], lines[0]["end"]), (0.42, 2.12))
        self.assertEqual((lines[1]["start"], lines[1]["end"]), (2.92, 4.62))

    def test_with_no_pause_the_boundary_is_the_words_own_times(self):
        heard = HEARD[:5] + [(w, a - 1.0, b - 1.0) for w, a, b in HEARD[5:]]
        lines, why = run(TEXT, heard, [])
        self.assertIsNone(why)
        self.assertEqual((lines[0]["end"], lines[1]["start"]), (2.0, 2.0))

    def test_both_voices_get_the_same_pieces_whatever_their_pauses(self):
        paused, _ = run(TEXT, HEARD, [(2.0, 3.0)])
        unpaused, _ = run(TEXT, HEARD[:5] + [(w, a - 1.0, b - 1.0) for w, a, b in HEARD[5:]], [])
        self.assertEqual([l["text"] for l in paused], [l["text"] for l in unpaused])

    def test_an_unheard_word_at_an_edge_lies_between_its_neighbours(self):
        heard = [w for w in HEARD if w[0] != "this."]
        lines, why = run(TEXT, heard[:4] + [(w, a - 1.0, b - 1.0) for w, a, b in heard[4:]], [])
        self.assertIsNone(why)
        # "this." was not heard: the first piece ends where "Earth" begins.
        self.assertEqual((lines[0]["end"], lines[1]["start"]), (2.0, 2.0))

    def test_no_piece_ends_after_the_next_begins(self):
        lines, _ = run(TEXT, HEARD, [(2.0, 3.0)])
        for before, after in zip(lines, lines[1:]):
            self.assertLessEqual(before["end"], after["start"])
            self.assertLess(before["start"], before["end"])

    def test_a_text_mostly_unheard_is_refused(self):
        lines, why = run(TEXT, HEARD[:3], [])
        self.assertIsNone(lines)
        self.assertIn("words heard", why)

    def test_a_piece_with_two_words_unheard_is_refused(self):
        text = TEXT + " " + "I see Thee going up to heaven with all Thy saints and all Thy angels round Thee."
        more = [(w, 5.0 + i * 0.3, 5.3 + i * 0.3) for i, w in enumerate(
            "I see Thee going up to heaven with all Thy saints and all Thy angels round Thee.".split())]
        lines, why = run(text, HEARD[:5] + [HEARD[5], HEARD[8]] + more, [])
        self.assertIsNone(lines)
        self.assertIn("Earth rises", why)

    def test_an_old_spelling_heard_as_todays_is_that_word(self):
        text = "Neither shall they say: Lo here, or lo there. For lo the Kingdom of God is within you."
        heard = [(w, i * 0.3, i * 0.3 + 0.25) for i, w in enumerate(
            "Neither shall they say, Low here or Low there, for Low the kingdom of God is within you.".split())]
        _, times = pt.word_times(text, heard)
        self.assertTrue(all(times))

    def test_another_word_in_its_place_is_not_that_word(self):
        heard = [(w, i * 0.3, i * 0.3 + 0.25) for i, w in enumerate("Meal and make the sign of the cross".split())]
        _, times = pt.word_times("Kneel, and make the Sign of the Cross.", heard)
        self.assertIsNone(times[0])


if __name__ == "__main__":
    unittest.main()
