#!/usr/bin/env python3
"""Line-by-line timings for meditation recordings, the way the Chant Library has them.

    python3 scripts/narration_lines.py --audio DIR [--ids 121,122] [--cache DIR]
        [--list CSV --voice VOICE --out JSON]
    python3 scripts/narration_lines.py --fetch --list CSV --voice VOICE --out JSON

For each meditation in the list (by default
priv/narration_scripts/female_v3_meditations.csv, the 75 Arabella recordings
re-recorded on 2 Nov 2026, voice female, into priv/narration_lines/female.json;
the list needs meditation_id, set_id and audio_file), reads the MP3 in DIR, finds
the phrases in it (silences, from its loudness), asks a local Whisper model
what is heard in each, aligns that with the meditation's stored text word by
word, and cuts the text into lines: a sentence, or several when the narrator
did not pause between them, each starting and ending where the recording falls
silent; a line under a second (a closing "Amen.") joins the one before it.
A sentence longer than a line may be (45 seconds) is cut at its semicolons
too, where the narrator paused. Writes the --out file.

With --fetch there is no DIR: each recording is downloaded through the app's
own signed link (`POST /api/v2/meditations/audio`) and kept only when its
bytes match the ETag it was served with. Use it for a meditation added since
the last timings: docs/CSV_IMPORT_GUIDE.md, "Timing a new recording".

A recording gets lines only when it passes every check: the MP3 is the one
live one (same MD5 as its ETag; skipped with --no-etag), at least 90% of the
text's words are heard ("O" and "Oh", "for ever" and "forever" are one word
said two ways), and every line has at least 70% of its words heard in
its own span (aligned from the phrases, and heard again from the line's window
alone; a line of under five words that is not heard alone joins the line
before it and is heard again with it), is 1 to 45 seconds long and is read at 6 to 25 characters a second.
Anything else is listed as a failure, never guessed.

Free and local: no ElevenLabs, no recording. Needs ffmpeg, the AWS CLI with
the lumenviae-agent profile (for the ETag; not with --fetch), and numpy, soundfile, rapidfuzz and
sherpa-onnx with the whisper-small model (WHISPER_DIR, by default the iOS
repo's Tools/ChantLines/cache/models/sherpa-onnx-whisper-small).
"""

import csv, difflib, hashlib, json, os, re, subprocess, sys, unicodedata, urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIST = ROOT / "priv/narration_scripts/female_v3_meditations.csv"
OUT = ROOT / "priv/narration_lines/female.json"
VOICE = "female"
API = "https://www.lumenviae.org/api/meditation-sets/"
AUDIO_API = "https://www.lumenviae.org/api/v2/meditations/audio"
# Our own requests stay out of the analytics (LumenViaeWeb.TestTraffic).
AGENT = {"User-Agent": "Mozilla/5.0 LumenViae narration_lines", "x-lumenviae-test": "1"}
BUCKET = "lumenviae-audio"
WHISPER = Path(os.environ.get("WHISPER_DIR", Path.home() /
    "Developer/lumenviae/ios/Tools/ChantLines/cache/models/sherpa-onnx-whisper-small"))

FRAME = 0.02          # seconds per loudness frame
QUIET = -32.0         # dB under the loud speech that counts as silence
GAP = 0.25            # the shortest silence that parts two phrases, in seconds
LEAD = 0.08           # a line starts this much before its sound
TAIL = 0.12           # and ends this much after it
MIN_LINE, MAX_LINE = 1.0, 45.0
SHORT_LINE = 5        # words: fewer are too little to be heard on their own
MIN_RATE, MAX_RATE = 6.0, 25.0     # characters of text a second
HEARD_ALL, HEARD_LINE = 0.90, 0.70
ABBREVIATIONS = {"st", "sts", "mt", "mr", "mrs", "dr", "ch", "cf", "viz", "vs", "ps", "lk", "jn"}
# One sound spelled two ways: the old books write "O" and "for ever", and
# Whisper writes "Oh" and "forever". Both sides are read as the first.
SAME = {"oh": ("o",), "forever": ("for", "ever")}

_recognizer = None


def opt(name, default=None):
    return sys.argv[sys.argv.index(name) + 1] if name in sys.argv else default


def norm(word):
    word = unicodedata.normalize("NFKD", word).encode("ascii", "ignore").decode()
    return word.lower().replace("'", "")


def words_of(text):
    """(normalized word, start offset, end offset) for every word."""
    return [(word, m.start(), m.end())
            for m in re.finditer(r"[A-Za-z0-9À-ɏ]+(?:['’][A-Za-z]+)*", text)
            for word in SAME.get(norm(m.group(0)), (norm(m.group(0)),))]


def sentence_ends(text):
    """Offsets just past each sentence's last mark."""
    ends = []
    for m in re.finditer(r"[.?!](?:[\"'”’)\]]*)(?=\s|$)", text):
        before = re.search(r"([A-Za-z]+)\.$", text[:m.start() + 1])
        if before and before.group(1).lower() in ABBREVIATIONS:
            continue
        ends.append(m.end())
    if not ends or ends[-1] < len(text.rstrip()):
        ends.append(len(text.rstrip()))
    return ends


def clause_ends(text, begin, end):
    """Offsets just past each semicolon inside text[begin:end], then end."""
    return [begin + m.end() for m in re.finditer(r";(?=\s)", text[begin:end])] + [end]


def wav_of(mp3, cache):
    out = cache / "wav" / (mp3.stem + ".wav")
    if not out.exists():
        out.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", str(mp3), "-ac", "1",
                        "-ar", "16000", str(out)], check=True)
    return out


def phrases(wav):
    import numpy as np
    import soundfile as sf
    audio, rate = sf.read(str(wav), dtype="float32")
    n = int(FRAME * rate)
    frames = audio[: len(audio) // n * n].reshape(-1, n)
    db = 20 * np.log10(np.sqrt((frames ** 2).mean(axis=1)) + 1e-9)
    loud = np.percentile(db, 95)
    sounding = db > loud + QUIET
    spans, start, quiet_run = [], None, 0
    for i, s in enumerate(sounding):
        if s:
            if start is None: start = i
            quiet_run = 0
        elif start is not None:
            quiet_run += 1
            if quiet_run * FRAME >= GAP:
                spans.append((start * FRAME, (i - quiet_run + 1) * FRAME)); start = None
    if start is not None:
        spans.append((start * FRAME, len(sounding) * FRAME))
    return [s for s in spans if s[1] - s[0] >= 0.1], len(audio) / rate


def hear(name, wav, spans, cache):
    path = cache / "asr" / f"{name}.json"
    known = json.loads(path.read_text()) if path.exists() else {}
    keys = [f"{a:.2f}-{b:.2f}" for a, b in spans]
    todo = [k for k in keys if k not in known]
    if todo:
        global _recognizer
        import numpy as np
        import sherpa_onnx
        import soundfile as sf
        if _recognizer is None:
            m = str(WHISPER / "small-")
            _recognizer = sherpa_onnx.OfflineRecognizer.from_whisper(
                encoder=m + "encoder.int8.onnx", decoder=m + "decoder.int8.onnx",
                tokens=m + "tokens.txt", language="en", task="transcribe",
                num_threads=int(os.environ.get("WHISPER_THREADS", os.cpu_count() or 4)))
        audio, rate = sf.read(str(wav), dtype="float32")
        for k in todo:
            a, b = (float(x) for x in k.split("-"))
            heard = []
            for c in np.arange(a, b, 28.0):   # Whisper hears 30 seconds at a time
                stream = _recognizer.create_stream()
                stream.accept_waveform(rate, audio[int(max(0, c - 0.05) * rate):int(min(b + 0.05, c + 28.0) * rate)])
                _recognizer.decode_stream(stream)
                heard.append(stream.result.text.strip())
            known[k] = " ".join(h for h in heard if h)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(known, ensure_ascii=False, indent=0))
    return [known[k] for k in keys]


def etag_matches(mp3, key):
    r = subprocess.run(["aws", "s3api", "head-object", "--bucket", BUCKET, "--key", key,
                        "--profile", "lumenviae-agent", "--query", "ETag", "--output", "text"],
                       capture_output=True, text=True)
    if r.returncode != 0:
        return False, "not in S3"
    md5 = hashlib.md5(mp3.read_bytes()).hexdigest()
    return r.stdout.strip().strip('"') == md5, "differs from the live file"


def lines_for(content, spans, heard, total):
    text_words = words_of(content)
    heard_words, heard_span = [], []
    for i, h in enumerate(heard):
        for w, _, _ in words_of(h):
            heard_words.append(w); heard_span.append(i)
    matcher = difflib.SequenceMatcher(None, [w for w, _, _ in text_words], heard_words, autojunk=False)
    span_of, matched = [None] * len(text_words), [False] * len(text_words)
    for a, b, size in matcher.get_matching_blocks():
        for k in range(size):
            span_of[a + k] = heard_span[b + k]; matched[a + k] = True
    if sum(matched) < HEARD_ALL * len(text_words):
        return None, f"only {sum(matched)} of {len(text_words)} words heard"
    # An unheard word ("O" heard as "Oh", "five thousand" as "5,000") lies
    # between the phrases of the heard words around it: a line may begin no
    # earlier than the next heard word's phrase and end no later than the
    # last heard word's.
    first_span, last_span, last = [0] * len(span_of), [0] * len(span_of), 0
    for i, s in enumerate(span_of):
        last = s if s is not None else last
        last_span[i] = last
    after = len(spans) - 1
    for i in range(len(span_of) - 1, -1, -1):
        after = span_of[i] if span_of[i] is not None else after
        first_span[i] = after
    starts = [s for _, s, _ in text_words]
    def first_word(offset): return next(i for i, s in enumerate(starts) if s >= offset)
    def piece(b, e): return (b, e, first_word(b), max(i for i, s in enumerate(starts) if s < e))
    def heard_for(p): return spans[last_span[p[3]]][1] - spans[first_span[p[2]]][0]
    sentences, begin = [], 0
    for end in sentence_ends(content):
        if any(begin <= s < end for s in starts):
            whole = piece(begin, end)
            # A sentence too long to be one line is cut at its semicolons;
            # clauses the narrator did not pause between are joined below.
            if heard_for(whole) > MAX_LINE:
                b = begin
                for e in clause_ends(content, begin, end):
                    if any(b <= s < e for s in starts):
                        sentences.append(piece(b, e)); b = e
            else:
                sentences.append(whole)
        elif sentences:
            # Marks with no word (the rest of ". . .") stay with the sentence before.
            sentences[-1] = (sentences[-1][0], end) + sentences[-1][2:]
        begin = end
    lines, group = [], None
    for n, (b, e, wa, wz) in enumerate(sentences):
        group = (group[0], e, group[2], wz) if group else (b, e, wa, wz)
        nxt = sentences[n + 1] if n + 1 < len(sentences) else None
        if nxt is None or first_span[nxt[2]] > last_span[wz]:
            lines.append(group); group = None
    # A line too short to follow (a closing "Amen.") joins the line before it.
    def span(line): return spans[last_span[line[3]]][1] - spans[first_span[line[2]]][0]
    joined = []
    for line in lines:
        if joined and span(line) < MIN_LINE:
            b, _, wa, _ = joined.pop(); joined.append((b, line[1], wa, line[3]))
        else:
            joined.append(line)
    lines = joined
    out, prev_end = [], 0.0
    for b, e, wa, wz in lines:
        text = re.sub(r"\s+", " ", content[b:e]).strip()
        start = max(prev_end, spans[first_span[wa]][0] - LEAD)
        end = min(total, spans[last_span[wz]][1] + TAIL)
        length = end - start
        heard_here = sum(matched[wa:wz + 1]) / (wz - wa + 1)
        if heard_here < HEARD_LINE:
            return None, f"line '{text[:40]}' only {heard_here:.0%} heard"
        if not MIN_LINE <= length <= MAX_LINE:
            return None, f"line '{text[:40]}' is {length:.1f}s"
        if not MIN_RATE <= len(text) / length <= MAX_RATE:
            return None, f"line '{text[:40]}' reads at {len(text) / length:.1f} characters a second"
        out.append({"text": text, "start": round(start, 2), "end": round(end, 2)})
        prev_end = end
    return out, None


def unheard(name, wav, lines, cache):
    """Hears each line's own window again, on its own: at least HEARD_LINE of
    its words must be there. None when every line passes, else the first
    line that does not, as (its index, why)."""
    heard = hear(name + ".lines", wav, [(l["start"], l["end"]) for l in lines], cache)
    for i, (line, h) in enumerate(zip(lines, heard)):
        want = [w for w, _, _ in words_of(line["text"])]
        got = [w for w, _, _ in words_of(h)]
        found = sum(b.size for b in difflib.SequenceMatcher(None, want, got, autojunk=False).get_matching_blocks())
        if found < HEARD_LINE * len(want):
            return i, f"line '{line['text'][:40]}' heard on its own as '{h[:40]}'"
    return None


def recheck(name, wav, lines, cache):
    """None when every line is heard on its own (`unheard`), else why not."""
    failed = unheard(name, wav, lines, cache)
    return failed[1] if failed else None


def settle(name, wav, lines, cache):
    """The lines once each is heard on its own, as (lines, None), or
    (None, why not). A line of under SHORT_LINE words is too little for
    Whisper to hear alone ("our homage and submission!"): it joins the line
    before it, and the two are heard again as one, within MAX_LINE."""
    while True:
        failed = unheard(name, wav, lines, cache)
        if failed is None:
            return lines, None
        i, why = failed
        if i == 0 or len(lines[i]["text"].split()) >= SHORT_LINE:
            return None, why
        before, line = lines[i - 1], lines[i]
        if line["end"] - before["start"] > MAX_LINE:
            return None, why
        joined = {"text": before["text"] + " " + line["text"], "start": before["start"], "end": line["end"]}
        lines = lines[:i - 1] + [joined] + lines[i + 1:]


def fetch(ids, voice, cache):
    """The voice's live recordings of these meditations, through the app's
    signed links: {meditation id: (mp3 path or None, file name or why not)}."""
    body = json.dumps({"data": {"meditation_ids": [int(i) for i in ids], "voice": voice}}).encode()
    asked = urllib.request.Request(AUDIO_API, data=body, headers={
        **AGENT, "Content-Type": "application/vnd.api+json", "Accept": "application/vnd.api+json"})
    found = {}
    for answer in json.load(urllib.request.urlopen(asked)):
        mid, url = str(answer["meditation_id"]), answer["audio"]["url"]
        if answer["voice"] != voice:
            found[mid] = (None, f"not recorded in {voice}"); continue
        name = url.split("?")[0].rsplit("/", 1)[1]
        mp3 = cache / "mp3" / voice / name
        if not mp3.exists():
            r = urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": AGENT["User-Agent"]}))
            data, etag = r.read(), (r.headers.get("ETag") or "").strip('"')
            if etag != hashlib.md5(data).hexdigest():
                found[mid] = (None, "download differs from its ETag"); continue
            mp3.parent.mkdir(parents=True, exist_ok=True)
            mp3.write_bytes(data)
        found[mid] = (mp3, name)
    return found


def main():
    fetching = "--fetch" in sys.argv
    audio_dir = None if fetching else Path(opt("--audio") or sys.exit("--audio DIR (the recordings) or --fetch is required"))
    cache = Path(opt("--cache", os.path.join(os.environ.get("TMPDIR", "/tmp"), "narration_lines")))
    only = set(opt("--ids", "").split(",")) - {""}
    listed = Path(opt("--list", LIST))
    out = Path(opt("--out", OUT)).resolve()
    voice = opt("--voice", VOICE)
    rows = [r for r in csv.DictReader(open(listed)) if not only or r["meditation_id"] in only]
    live = {}
    for set_id in sorted({r["set_id"] for r in rows}):
        for m in json.load(urllib.request.urlopen(urllib.request.Request(API + set_id, headers=AGENT)))["data"]["meditations"]:
            live[str(m["id"])] = m["content"]
    fetched = fetch([r["meditation_id"] for r in rows], voice, cache) if fetching else {}
    result = json.loads(out.read_text()) if out.exists() else {}
    failures = []
    for r in rows:
        mid = r["meditation_id"]
        if fetching:
            mp3, name = fetched.get(mid, (None, "no recording"))
            if mp3 is None:
                failures.append((mid, name)); result.pop(mid, None); continue
            if name != r["audio_file"]:
                failures.append((mid, f"the live recording is {name}")); result.pop(mid, None); continue
        else:
            mp3 = audio_dir / r["audio_file"]
        if not mp3.exists():
            failures.append((mid, "no recording")); continue
        if not fetching and "--no-etag" not in sys.argv:
            ok, why = etag_matches(mp3, f"voices/{voice}/{r['audio_file']}")
            if not ok:
                failures.append((mid, f"recording {why}")); result.pop(mid, None); continue
        # A voice's cache of its own: both voices name their files alike.
        wav = wav_of(mp3, cache / voice if fetching else cache)
        spans, total = phrases(wav)
        heard = hear(f"{voice}-{mp3.stem}" if fetching else mp3.stem, wav, spans, cache)
        lines, why = lines_for(live[mid], spans, heard, total)
        if lines is not None:
            lines, why = settle(f"{voice}-{mp3.stem}" if fetching else mp3.stem, wav, lines, cache)
        if lines is None:
            failures.append((mid, why)); result.pop(mid, None); continue
        result[mid] = {"audio_file": r["audio_file"], "lines": lines}
        print(f"#{mid} {r['audio_file']}: {len(lines)} lines over {total:.0f}s", flush=True)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(dict(sorted(result.items(), key=lambda kv: int(kv[0]))),
                              ensure_ascii=False, indent=1) + "\n")
    for mid, why in failures:
        print(f"#{mid}: FAILED, {why}", flush=True)
    print(f"{len(rows) - len(failures)} of {len(rows)} written to {out.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
