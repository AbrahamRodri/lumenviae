#!/usr/bin/env python3
"""The aligner's rules that need no recording: `python3 scripts/test_narration_lines.py`.

Each test hands `lines_for` a text, the phrases found in a recording (their
start and end in seconds) and what was heard in each, as the aligner gets
them from the loudness and from Whisper.
"""

import sys, unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import narration_lines as nl  # noqa: E402


def timed(text, heard_phrases):
    """`lines_for` over phrases given as (start, end, heard)."""
    spans = [(a, b) for a, b, _ in heard_phrases]
    return nl.lines_for(text, spans, [h for _, _, h in heard_phrases], spans[-1][1])


class SameWordTwoSpellings(unittest.TestCase):
    def test_o_is_heard_as_oh(self):
        lines, why = timed("Earth rises to heaven. O memorable day!",
                           [(0.0, 2.0, "Earth rises to heaven."), (3.0, 5.0, "Oh memorable day.")])
        self.assertIsNone(why)
        self.assertEqual([l["text"] for l in lines], ["Earth rises to heaven.", "O memorable day!"])

    def test_for_ever_is_heard_as_forever(self):
        lines, why = timed("Thou art the Son of David and our Redeemer. Reign for ever over our hearts!",
                           [(0.0, 4.0, "Thou art the Son of David and our Redeemer."),
                            (5.0, 8.0, "Rain forever over our hearts.")])
        self.assertIsNone(why)
        self.assertEqual(len(lines), 2)

    def test_another_word_is_still_unheard(self):
        lines, why = timed("Earth rises to heaven. O memorable day!",
                           [(0.0, 2.0, "Earth rises to heaven."), (3.0, 5.0, "A terrible way.")])
        self.assertIsNone(lines)
        self.assertIn("heard", why)


class ASentenceTooLongForALine(unittest.TestCase):
    CLAUSES = ["The Word trembled in the tone of her voice and the Babe heard it and leaped;",
               "and he was raised to a dazzling height of sanctity which is a wonder to this day;",
               "and the Holy Ghost thrilled through his mother and she was filled full of God;",
               "and all these miracles were accomplished before the accents of her voice had died away."]

    def phrases(self, seconds):
        return [(i * (seconds + 1.0), i * (seconds + 1.0) + seconds, c) for i, c in enumerate(self.CLAUSES)]

    def test_it_is_cut_at_the_semicolons_the_narrator_paused_at(self):
        lines, why = timed(" ".join(self.CLAUSES), self.phrases(12.0))
        self.assertIsNone(why)
        self.assertEqual([l["text"] for l in lines], self.CLAUSES)
        for before, after in zip(lines, lines[1:]):
            self.assertLessEqual(before["end"], after["start"])

    def test_clauses_said_in_one_breath_stay_one_line(self):
        text = " ".join(self.CLAUSES)
        said = [(0.0, 24.0, " ".join(self.CLAUSES[:2])), (25.0, 37.0, self.CLAUSES[2]), (38.0, 50.0, self.CLAUSES[3])]
        lines, why = timed(text, said)
        self.assertIsNone(why)
        self.assertEqual([l["text"] for l in lines], [" ".join(self.CLAUSES[:2])] + self.CLAUSES[2:])

    def test_a_sentence_that_fits_a_line_is_not_cut(self):
        lines, why = timed(" ".join(self.CLAUSES), self.phrases(6.0))
        self.assertIsNone(why)
        self.assertEqual([l["text"] for l in lines], [" ".join(self.CLAUSES)])


class MarksWithNoWord(unittest.TestCase):
    def test_an_ellipsis_stays_whole_with_the_line_before_it(self):
        text = "And Joseph also went up . . . to be enrolled with Mary."
        lines, why = timed(text, [(0.0, 2.5, "And Joseph also went up"), (3.5, 6.0, "to be enrolled with Mary.")])
        self.assertIsNone(why)
        self.assertEqual([l["text"] for l in lines], ["And Joseph also went up . . .", "to be enrolled with Mary."])
        self.assertEqual(" ".join(l["text"] for l in lines), text)


class ALineNotHeardOnItsOwn(unittest.TestCase):
    LINES = [{"text": "Receive, dearest King!", "start": 0.0, "end": 2.0},
             {"text": "our homage and submission!", "start": 2.5, "end": 4.5}]

    def settle(self, lines, heard):
        """`settle` with Whisper replaced by what `heard` says of a window."""
        listen = nl.hear
        nl.hear = lambda name, wav, spans, cache: [heard[s] for s in spans]
        try:
            return nl.settle("name", None, lines, None)
        finally:
            nl.hear = listen

    def test_a_few_words_join_the_line_before_and_are_heard_with_it(self):
        lines, why = self.settle(self.LINES, {
            (0.0, 2.0): "Receive, dearest King.", (2.5, 4.5): "are Amit and submission.",
            (0.0, 4.5): "Receive, dearest King, are homage and submission."})
        self.assertIsNone(why)
        self.assertEqual(lines, [{"text": "Receive, dearest King! our homage and submission!",
                                  "start": 0.0, "end": 4.5}])

    def test_they_fail_when_the_two_are_not_heard_together_either(self):
        lines, why = self.settle(self.LINES, {
            (0.0, 2.0): "Receive, dearest King.", (2.5, 4.5): "are Amit and submission.",
            (0.0, 4.5): "Something else altogether was said here."})
        self.assertIsNone(lines)
        self.assertIn("heard on its own", why)

    def test_a_longer_line_is_never_joined(self):
        long = [self.LINES[0], {"text": "our homage and our whole submission!", "start": 2.5, "end": 4.5}]
        lines, why = self.settle(long, {(0.0, 2.0): "Receive, dearest King.", (2.5, 4.5): "nothing like it"})
        self.assertIsNone(lines)

    def test_the_first_line_has_none_before_it(self):
        lines, why = self.settle(self.LINES[1:], {(2.5, 4.5): "are Amit and submission."})
        self.assertIsNone(lines)


if __name__ == "__main__":
    unittest.main()
