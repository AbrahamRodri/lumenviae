#!/usr/bin/env python3
"""The one rule for cutting a spoken text: `python3 scripts/test_timed_pieces.py`."""

import re, sys, unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from timed_pieces import CAP, over_cap, texts  # noqa: E402

FABER = ('The Everlasting Word within trembled in the tone of Mary\'s voice, and the Babe heard it, and '
         '"leaped in his mother\'s womb," and the chains of original sin fell off from him, and he was '
         'justified by redeeming grace, and the full use of his majestic reason was given to him, and he '
         'made acts of adoring love such as never patriarch or prophet yet had made; and he was '
         'instantaneously raised to a dazzling height of sanctity, which is a memorial and a wonder in '
         'heaven to this day; and all these miracles were accomplished before yet the accents of Mary\'s '
         'voice had died away upon the air.')


class Pieces(unittest.TestCase):
    def test_a_sentence_is_a_piece(self):
        self.assertEqual(texts("Never was triumph like this. Earth rises to heaven."),
                         ["Never was triumph like this.", "Earth rises to heaven."])

    def test_an_abbreviation_does_not_end_one(self):
        self.assertEqual(texts("So St. Bernard teaches us to pray."), ["So St. Bernard teaches us to pray."])

    def test_a_line_of_a_prayer_is_a_piece(self):
        self.assertEqual(texts("Hail Mary, full of grace,\nthe Lord is with thee."),
                         ["Hail Mary, full of grace,", "the Lord is with thee."])

    def test_a_piece_never_crosses_a_paragraph(self):
        self.assertEqual(texts("It is of Thorns.\n\nAmen."), ["It is of Thorns.", "Amen."])

    def test_a_few_words_join_the_piece_before_them(self):
        self.assertEqual(texts("but in thy mercy hear and answer me. Amen."), ["but in thy mercy hear and answer me. Amen."])
        self.assertEqual(texts("but in thy mercy hear and answer me.\nAmen."), ["but in thy mercy hear and answer me. Amen."])

    def test_a_few_words_that_come_first_join_the_piece_after(self):
        self.assertEqual(texts("My Lord! I follow Thee up to heaven."), ["My Lord! I follow Thee up to heaven."])

    def test_an_ellipsis_stays_whole(self):
        self.assertEqual(texts("And Joseph also went up . . . to be enrolled with Mary."),
                         ["And Joseph also went up . . .", "to be enrolled with Mary."])

    def test_a_long_sentence_is_cut_at_its_strongest_marks_first(self):
        cut = texts(FABER)
        self.assertEqual(" ".join(cut), FABER)
        self.assertTrue(all(len(t) <= CAP for t in cut), cut)
        self.assertTrue(cut[0].endswith('womb,"') or cut[0].endswith(","), cut[0])
        self.assertIn("which is a memorial and a wonder in heaven to this day;", " | ".join(cut))
        self.assertTrue(any(t.endswith("yet had made;") for t in cut), cut)

    def test_a_sentence_under_the_cap_is_not_cut_at_its_commas(self):
        text = "Thou didst appear, a babe in human flesh, at Bethlehem."
        self.assertEqual(texts(text), [text])

    def test_a_cut_never_leaves_a_word_or_two_alone(self):
        text = "Yes, " + "and he made acts of adoring love such as never patriarch or prophet had made " * 2 + "to this day, amen."
        for t in texts(text):
            self.assertGreaterEqual(len(t.split()), 3, t)

    def test_a_long_piece_with_no_mark_stays_whole_and_is_listed(self):
        text = "and he made acts of adoring love such as never patriarch or prophet yet had made " * 3
        self.assertEqual(len(texts(text)), 1)
        self.assertEqual(len(over_cap(text)), 1)

    def test_the_pieces_are_the_whole_text_in_order(self):
        text = "At last, the soldiers are tired; they loosen their Victim.\n\n" + FABER + "\n\nAmen."
        self.assertEqual(" ".join(texts(text)), re.sub(r"\s+", " ", text))


if __name__ == "__main__":
    unittest.main()
