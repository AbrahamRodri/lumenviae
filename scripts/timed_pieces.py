#!/usr/bin/env python3
"""Where a spoken text is cut into the pieces that are timed: one rule for
every meditation, prayer, verse and announcement, by the text alone, so
every voice's recording of a text has the same pieces.

    pieces(text) -> [(begin, end)]   offsets into text, in reading order

1. A paragraph (a blank line) always ends a piece. So does a line of the
   text (a prayer's own lines) and a sentence.
2. A piece longer than CAP characters is cut in two at the mark nearest its
   middle, taking the strongest kind of mark it has: a semicolon or colon,
   else a dash, else a comma; and again while a half is still too long. A
   cut never leaves fewer than FEW words on a side. A piece with no mark
   to cut at stays long (`over_cap` lists them).
3. A piece of fewer than FEW words ("Amen.") joins the piece before it in
   its paragraph, or the one after it when it comes first.

Never joined or cut by how a narrator read it: that is what made two voices
split one prayer differently. Sizes were agreed with the scroll design
(.claude/notes/ui-audio-sweep/scroll-research.md, section 5): about 40 to
90 characters, read in 3 to 6 seconds, and never over 150.
"""

import re

CAP = 150             # characters: about 12 seconds, four lines at the largest reading size
FEW = 3               # words: fewer are too little to find on the page or to hear alone
ABBREVIATIONS = {"st", "sts", "mt", "mr", "mrs", "dr", "ch", "cf", "viz", "vs", "ps", "lk", "jn"}
MARKS = [r"[;:]", r"\s[—–-]|[—–]", r","]      # strongest first
CLOSERS = "\"'”’)]"


def words(text):
    return re.findall(r"[A-Za-z0-9À-ɏ]+(?:['’][A-Za-z]+)*", text)


def sentence_ends(text, begin, end):
    """Offsets just past each sentence in text[begin:end], the last being end."""
    ends = []
    for m in re.finditer(r"[.?!](?:[" + re.escape(CLOSERS) + r"]*)(?=\s|$)", text[begin:end]):
        before = re.search(r"([A-Za-z]+)\.$", text[begin:begin + m.start() + 1])
        if before and before.group(1).lower() in ABBREVIATIONS:
            continue
        ends.append(begin + m.end())
    return [e for e in ends if e < end] + [end]


def halves(text, begin, end):
    """text[begin:end] cut at the mark nearest its middle, or None when it
    has no mark that leaves FEW words on both sides."""
    middle = (begin + end) / 2
    for mark in MARKS:
        cuts = []
        for m in re.finditer(mark + r"(?:[" + re.escape(CLOSERS) + r"]*)(?=\s)", text[begin:end]):
            cut = begin + m.end()
            if len(words(text[begin:cut])) >= FEW and len(words(text[cut:end])) >= FEW:
                cuts.append(cut)
        if cuts:
            return min(cuts, key=lambda cut: abs(cut - middle))
    return None


def within_cap(text, begin, end):
    if len(text[begin:end].strip()) <= CAP:
        return [(begin, end)]
    cut = halves(text, begin, end)
    if cut is None:
        return [(begin, end)]
    return within_cap(text, begin, cut) + within_cap(text, cut, end)


def pieces(text):
    out = []
    for paragraph in re.finditer(r"(?:[^\n]|\n(?![ \t]*\n))+", text):
        found = []
        for line in re.finditer(r"[^\n]+", paragraph.group(0)):
            begin, stop = paragraph.start() + line.start(), paragraph.start() + line.end()
            for end in sentence_ends(text, begin, stop):
                if words(text[begin:end]):
                    found += within_cap(text, begin, end)
                elif found:
                    # Marks with no word (the rest of ". . .") stay with the piece before.
                    found[-1] = (found[-1][0], end)
                begin = end
        joined = []
        for begin, end in found:
            if joined and len(words(text[begin:end])) < FEW:
                joined[-1] = (joined[-1][0], end)
            elif joined and len(words(text[joined[-1][0]:joined[-1][1]])) < FEW:
                joined[-1] = (joined[-1][0], end)
            else:
                joined.append((begin, end))
        out += joined
    return out


def texts(text):
    """The pieces as they are shown: whitespace collapsed."""
    return [re.sub(r"\s+", " ", text[b:e]).strip() for b, e in pieces(text)]


def over_cap(text):
    return [t for t in texts(text) if len(t) > CAP]
