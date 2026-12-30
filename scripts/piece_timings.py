#!/usr/bin/env python3
"""When each piece of a spoken text is said in a recording.

The pieces are cut by the text alone (`scripts/timed_pieces.py`), the same
for every voice. This finds each piece's start and end in one recording:

1. Whisper hears the recording with a time for every word (`heard_words`;
   OpenAI's `whisper` package and its "small" model, local and free).
   Whisper sometimes lets a sentence drop. A recording that fails the
   checks below is heard again in shorter stretches, and then again with
   each gap of unheard words given to Whisper alone (`gaps_heard`).
2. The heard words are matched to the text's words in order (`word_times`);
   an old spelling heard as today's ("lo" as "low") is that word.
3. A piece starts where its first word starts and ends where its last word
   ends (`timed`). Where the narrator pauses between two pieces, the pause
   itself is the boundary (`silences`, from the recording's loudness),
   which is exact. Where there is no pause, the boundary is the two words'
   own times. A word Whisper did not hear at a piece's edge lies between
   its heard neighbours, so the edge is put at the neighbour's time, never
   at a guess.

A recording is timed only when at least HEARD_ALL of the text's words are
heard (all but two in a short text), every piece has at most one word unheard or at least HEARD_PIECE of
its words, the pieces are in order and none ends before it starts or after
the next begins. `scripts/narration_lines.py`'s second hearing (each piece's
own window, heard alone by another Whisper build) still decides whether the
result is kept. Anything else is reported as a failure, never guessed.

Needs ffmpeg, numpy, soundfile, torch and openai-whisper, with the model in
WHISPER_SMALL (a folder holding `small.pt`).
"""

import difflib, json, os, re
from pathlib import Path

import narration_lines as nl
import timed_pieces as tp

MODEL_DIR = os.environ.get("WHISPER_SMALL")
PAUSE = 0.15          # seconds of silence that count as a pause between pieces
NEAR = 0.35           # a pause this close to the words' own boundary is that boundary
LEAD, TAIL = 0.08, 0.12
STRETCH = 24.0        # seconds Whisper hears at once
CLOSE_STRETCH = 9.0   # and when it is made to listen closely
MIN_PIECE = 0.3       # seconds: a piece shorter than this was not found
HEARD_ALL, HEARD_PIECE = 0.90, 0.70
NEARLY = 0.65         # how alike two spellings of one spoken word are

_model = None


def heard_words(name, wav, cache, closely=False):
    """[(word, start, end)] for every word Whisper hears, in order.
    `closely` hears shorter stretches and keeps what Whisper itself doubts:
    for a recording where it let a sentence drop (often a quotation)."""
    path = Path(cache) / "words" / f"{name}{'.closely' if closely else ''}.json"
    if path.exists():
        return [tuple(w) for w in json.loads(path.read_text())]
    global _model
    import soundfile as sf
    import whisper
    if _model is None:
        _model = whisper.load_model("small", download_root=MODEL_DIR, device="cpu")
    audio, rate = sf.read(str(wav), dtype="float32")
    # Heard a stretch at a time, each cut at the narrator's pauses: Whisper
    # left to cross a long recording on its own can skip a passage.
    spans, _ = nl.phrases(wav)
    stretches = []
    for a, b in spans:
        if stretches and b - stretches[-1][0] <= (CLOSE_STRETCH if closely else STRETCH):
            stretches[-1] = (stretches[-1][0], b)
        else:
            stretches.append((a, b))
    out = []
    for a, b in stretches:
        begin = max(0.0, a - 0.2)
        result = _model.transcribe(audio[int(begin * rate):int((b + 0.2) * rate)], language="en",
                                   word_timestamps=True, fp16=False, condition_on_previous_text=False,
                                   **({"no_speech_threshold": None, "logprob_threshold": None,
                                       "compression_ratio_threshold": None, "temperature": 0.0} if closely else {}))
        out += [(w["word"].strip(), round(begin + float(w["start"]), 3), round(begin + float(w["end"]), 3))
                for segment in result["segments"] for w in segment.get("words", [])]
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(out, ensure_ascii=False))
    return out


def gaps_heard(name, wav, text, heard, cache):
    """`heard` with every gap heard again on its own: where two or more of
    the text's words in a row went unheard, the recording between their
    heard neighbours is given to Whisper alone, and what it hears there
    takes the place of what was heard there before."""
    path = Path(cache) / "words" / f"{name}.gaps.json"
    if path.exists():
        return [tuple(w) for w in json.loads(path.read_text())]
    global _model
    import soundfile as sf
    import whisper
    if _model is None:
        _model = whisper.load_model("small", download_root=MODEL_DIR, device="cpu")
    audio, rate = sf.read(str(wav), dtype="float32")
    _, times = word_times(text, heard)
    runs, i = [], 0
    while i < len(times):
        j = i
        while j < len(times) and times[j] is None:
            j += 1
        if j - i >= 2:
            before = [t for t in times[:i] if t]
            after = [t for t in times[j:] if t]
            runs.append((before[-1][1] if before else 0.0, after[0][0] if after else len(audio) / rate))
        i = max(j, i + 1)
    out = list(heard)
    for a, b in runs:
        if b - a < MIN_PIECE:
            continue
        result = _model.transcribe(audio[int(a * rate):int(b * rate)], language="en", word_timestamps=True,
                                   fp16=False, condition_on_previous_text=False, temperature=0.0,
                                   no_speech_threshold=None, logprob_threshold=None,
                                   compression_ratio_threshold=None)
        found = [(w["word"].strip(), round(a + float(w["start"]), 3), round(a + float(w["end"]), 3))
                 for segment in result["segments"] for w in segment.get("words", [])]
        out = [w for w in out if w[2] <= a or w[1] >= b] + found
    out.sort(key=lambda w: w[1])
    path.write_text(json.dumps(out, ensure_ascii=False))
    return out


def silences(wav, pause=PAUSE):
    """[(start, end)] of every silence of `pause` seconds or more, and the
    recording's first sound, last sound and length."""
    gap = nl.GAP
    nl.GAP = pause
    try:
        spans, total = nl.phrases(wav)
    finally:
        nl.GAP = gap
    return [(a[1], b[0]) for a, b in zip(spans, spans[1:])], spans[0][0], spans[-1][1], total


def word_times(text, heard):
    """The text's words as (word, offset), and for each its (start, end) in
    the recording, or None when it was not heard."""
    text_words = [(w, s) for w, s, _ in nl.words_of(text)]
    said = [(part, start, end) for word, start, end in heard for part, _, _ in nl.words_of(word)]
    matcher = difflib.SequenceMatcher(None, [w for w, _ in text_words], [w for w, _, _ in said], autojunk=False)
    times = [None] * len(text_words)
    for a, b, size in matcher.get_matching_blocks():
        for k in range(size):
            times[a + k] = (said[b + k][1], said[b + k][2])
    # An old spelling is heard as today's ("lo" as "low", "Sabboth" as
    # "Sabbath"): where as many words were heard as the text has between
    # two matches, each heard word that is nearly the text's is that word.
    for tag, a1, a2, b1, b2 in matcher.get_opcodes():
        if tag == "replace" and a2 - a1 == b2 - b1:
            for k in range(a2 - a1):
                if difflib.SequenceMatcher(None, text_words[a1 + k][0], said[b1 + k][0]).ratio() >= NEARLY:
                    times[a1 + k] = (said[b1 + k][1], said[b1 + k][2])
    return text_words, times


def timed(text, heard, quiet, first_sound, last_sound, total):
    """The text's pieces with their times, as ([{text, start, end}], None),
    or (None, why not)."""
    text_words, times = word_times(text, heard)
    if not text_words:
        return None, "no words"
    # A short text (an announcement of nine words) may have two words unheard.
    if len(text_words) - sum(t is not None for t in times) > max(2, (1 - HEARD_ALL) * len(text_words)):
        return None, f"only {sum(t is not None for t in times)} of {len(text_words)} words heard"
    pieces = []
    for begin, end in tp.pieces(text):
        inside = [i for i, (_, offset) in enumerate(text_words) if begin <= offset < end]
        shown = re.sub(r"\s+", " ", text[begin:end]).strip()
        got = [i for i in inside if times[i] is not None]
        if len(inside) - len(got) > max(1, int((1 - HEARD_PIECE) * len(inside))) or not got:
            return None, f"piece '{shown[:40]}' only {len(got)} of {len(inside)} words heard"
        pieces.append((shown, inside, got))
    # Between two pieces: the last heard word of one, the first of the next.
    starts, ends = [max(0.0, first_sound - LEAD)], []
    for (_, inside, got), (_, inside2, got2) in zip(pieces, pieces[1:]):
        left, right = times[got[-1]][1], times[got2[0]][0]
        if right < left:
            left = right = (left + right) / 2
        # An unheard word at an edge is said between its heard neighbours.
        if got[-1] != inside[-1]:
            left = right
        elif got2[0] != inside2[0]:
            right = left
        pauses = [(a, b) for a, b in quiet if b >= left - NEAR and a <= right + NEAR]
        if pauses:
            a, b = max(pauses, key=lambda p: p[1] - p[0])
            ends.append(min(a + TAIL, (a + b) / 2)); starts.append(max(b - LEAD, (a + b) / 2))
        else:
            ends.append(left); starts.append(right)
    ends.append(min(total, last_sound + TAIL))
    out = []
    for (shown, _, _), start, end in zip(pieces, starts, ends):
        if out and start < out[-1]["end"]:
            return None, f"piece '{shown[:40]}' starts before the one before it ends"
        if end - start < MIN_PIECE:
            return None, f"piece '{shown[:40]}' is {end - start:.2f}s"
        out.append({"text": shown, "start": round(start, 2), "end": round(end, 2)})
    return out, None


def time_recording(name, mp3, text, cache):
    """One recording's pieces, as (lines, None, seconds) or (None, why, seconds)."""
    cache = Path(cache)
    wav = nl.wav_of(Path(mp3), cache / name.split("-")[0])
    quiet, first_sound, last_sound, total = silences(wav)
    lines, why = timed(text, heard_words(name, wav, cache), quiet, first_sound, last_sound, total)
    if lines is None:
        lines, why = timed(text, heard_words(name, wav, cache, closely=True), quiet, first_sound, last_sound, total)
    for closely in (False, True):
        if lines is None:
            heard = gaps_heard(name + (".closely" if closely else ""), wav, text,
                               heard_words(name, wav, cache, closely), cache)
            lines, why = timed(text, heard, quiet, first_sound, last_sound, total)
    if lines is not None:
        why = unheard_alone(name, wav, lines, cache)
        if why:
            lines = None
    return lines, why, total


def unheard_alone(name, wav, lines, cache):
    """Hears each piece's own window again, alone, with the other Whisper
    build: all but one of its words, or HEARD_PIECE of them, must be there.
    A piece too short to be heard alone is heard again together with its
    neighbour, and the two must pass as one. None when every piece passes,
    else why not."""
    def missing(text, said):
        want = [w for w, _, _ in nl.words_of(text)]
        got = [w for w, _, _ in nl.words_of(said)]
        found = sum(b.size for b in difflib.SequenceMatcher(None, want, got, autojunk=False).get_matching_blocks())
        return len(want) - found > max(1, int((1 - HEARD_PIECE) * len(want)))

    heard = nl.hear(name + ".pieces", wav, [(l["start"], l["end"]) for l in lines], cache)
    for i, (line, h) in enumerate(zip(lines, heard)):
        if not missing(line["text"], h):
            continue
        if len(lines) == 1:
            return f"piece '{line['text'][:40]}' heard on its own as '{h[:40]}'"
        a, b = (lines[i - 1], line) if i else (line, lines[1])
        both = nl.hear(name + ".pairs", wav, [(a["start"], b["end"])], cache)[0]
        if missing(a["text"] + " " + b["text"], both):
            return f"piece '{line['text'][:40]}' heard on its own as '{h[:40]}'"
    return None
