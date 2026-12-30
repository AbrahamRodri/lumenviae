#!/usr/bin/env python3
"""Times every recording under the one rule (`scripts/timed_pieces.py`,
`scripts/piece_timings.py`): the same pieces for every voice.

    WHISPER_SMALL=DIR python3 scripts/retime.py meditations --voice VOICE [--ids 121,122] [--cache DIR]
    mix run --no-start scripts/rosary_clips.exs > "$TMPDIR/rosary_clips.json"
    WHISPER_SMALL=DIR python3 scripts/retime.py clips --clips "$TMPDIR/rosary_clips.json" --voice VOICE [--cache DIR]

`meditations` times the voice's live recording of every meditation in a
set (fetched through the app's signed links, each checked against its
ETag) and writes `priv/narration_lines/pieces_<voice>.json`, keyed by
meditation id: `{"audio_file", "lines": [{"text", "start", "end"}]}`. A
data migration stores them (docs/CSV_IMPORT_GUIDE.md, "Timing a new
recording").

`clips` times the spoken Rosary's clips the voice recorded and writes
`priv/rosary_audio/lines/<voice>.json`, keyed by the clip's file:
`{"duration", "lines"}`, which the app reads as it is.

A recording that fails a check is listed and keeps the timings it had,
never guessed. Free and local: nothing is recorded, nothing is paid for.
Run it again after a stop: what Whisper heard is kept in the cache.
"""

import json, os, sys, urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import narration_lines as nl  # noqa: E402
import piece_timings as pt  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
SETS = "https://www.lumenviae.org/api/meditation-sets"


def get(url):
    return json.load(urllib.request.urlopen(urllib.request.Request(url, headers=nl.AGENT)))


def write(out, result, key=str):
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(dict(sorted(result.items(), key=lambda kv: key(kv[0]))),
                              ensure_ascii=False, indent=1) + "\n")


def meditations(voice, cache, only):
    texts = {}
    for one in get(SETS)["data"]:
        for m in get(f"{SETS}/{one['id']}")["data"]["meditations"]:
            if not only or str(m["id"]) in only:
                texts[str(m["id"])] = m["content"]
    out = ROOT / f"priv/narration_lines/pieces_{voice}.json"
    result = json.loads(out.read_text()) if out.exists() else {}
    failures = []
    for mid, (mp3, name) in sorted(nl.fetch(sorted(texts, key=int), voice, cache).items(), key=lambda kv: int(kv[0])):
        if mp3 is None:
            failures.append((mid, name)); result.pop(mid, None); continue
        lines, why, total = pt.time_recording(f"{voice}-{mp3.stem}", mp3, texts[mid], cache)
        if lines is None:
            failures.append((mid, why)); result.pop(mid, None); continue
        result[mid] = {"audio_file": name, "lines": lines}
        print(f"#{mid} {name}: {len(lines)} pieces over {total:.0f}s", flush=True)
        write(out, result, int)
    write(out, result, int)
    for mid, why in failures:
        print(f"#{mid}: FAILED, {why}", flush=True)
    print(f"{voice}: {len(texts) - len(failures)} of {len(texts)} written to {out.relative_to(ROOT)}", flush=True)


def clips(voice, cache, listed):
    import rosary_lines as rl
    recordings = {c["file"]: c for c in listed if c["voice"] == voice}
    urls = {}
    for asked in sorted({c["asked"] for c in listed if c["voice"] == voice}):
        urls.update(rl.served_urls(asked))
    out = ROOT / f"priv/rosary_audio/lines/{voice}.json"
    result = json.loads(out.read_text()) if out.exists() else {}
    timed, failures = 0, []
    for file, c in sorted(recordings.items()):
        label, url = f"{c['kind']} {c['name']}", urls.get((voice, file))
        mp3 = cache / "clips" / voice / file
        if url is None:
            failures.append((label, "not served")); continue
        if not rl.fetch(url, mp3):
            failures.append((label, "download differs from its ETag")); continue
        lines, why, total = pt.time_recording(f"{voice}-{mp3.stem}", mp3, c["text"], cache)
        if lines is None:
            failures.append((label, why)); continue
        result[file] = {"duration": round(total, 2), "lines": lines}
        timed += 1
        print(f"{voice} {label}: {len(lines)} pieces over {total:.1f}s", flush=True)
        if timed % 20 == 0:
            write(out, result)
    write(out, result)
    for label, why in failures:
        print(f"{voice} {label}: FAILED, {why}", flush=True)
    print(f"{voice}: {timed} of {len(recordings)} timed, written to {out.relative_to(ROOT)}", flush=True)


def main():
    kind = sys.argv[1] if len(sys.argv) > 1 else sys.exit("meditations or clips")
    voice = nl.opt("--voice") or sys.exit("--voice VOICE is required")
    cache = Path(nl.opt("--cache", os.path.join(os.environ.get("TMPDIR", "/tmp"), "retime")))
    if kind == "meditations":
        meditations(voice, cache, set(nl.opt("--ids", "").split(",")) - {""})
    elif kind == "clips":
        clips(voice, cache, json.load(open(nl.opt("--clips") or sys.exit("--clips FILE is required"))))
    else:
        sys.exit("meditations or clips")


if __name__ == "__main__":
    main()
