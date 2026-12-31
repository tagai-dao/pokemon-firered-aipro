#!/usr/bin/env python3
"""Build the local film index from the actual chapters and Mandarin tracks.

The reader uses a local script tag, so Finder can open it without a web
server. No hosting, embedded video copies or third-party libraries.
"""
import argparse
import json
from pathlib import Path
import re
import subprocess

ROOM = Path(__file__).resolve().parents[2] / "docs/coast"
FILMS = [
    ("journey", "山海同行", "ride-flight.jpg", "立体舆图、飞行与夜航"),
    ("light", "灯火归航", "packet.png", "压榨果汁，为三艘船引航"),
    ("garden", "花影庭", "garden-greet.png", "腕表、抛接球与庭院写真"),
    ("shops", "玉虹百工", "toys.png", "十八间小店与手作印记"),
    ("town", "听澜海岸", "pair.png", "从真新镇到潮汐接力"),
]


def timecode(stamp):
    h, m, s = stamp.replace(",", ".").split(":")
    return int(h)*3600 + int(m)*60 + float(s)


def describe(key, title, art, intro):
    path = ROOM / (title + ("-便携版" if key == "town" else "-游戏实录") + ".mp4")
    if not (ROOM/art).is_file():
        raise FileNotFoundError(art)
    meta = json.loads(subprocess.check_output([
        "ffprobe", "-v", "error", "-of", "json", "-show_chapters", "-show_format",
        "-show_streams", path,
    ]))
    movie = next(x for x in meta["streams"] if x["codec_type"] == "video")
    seconds = int(movie["nb_frames"]) / 24
    assert (movie["width"],movie["height"],movie["r_frame_rate"]) == (1920,1080,"24/1")
    assert abs(float(meta["format"]["duration"]) - seconds)<.08
    shots = []
    cursor = 0.0
    for part in meta["chapters"]:
        begin, end = float(part["start_time"]), float(part["end_time"])
        assert abs(begin-cursor)<.003 and end>begin, part
        shots.append([begin,part["tags"]["title"]])
        cursor=end
    assert abs(cursor-seconds)<.025
    text = subprocess.check_output([
        "ffmpeg", "-v", "error", "-i", path, "-map", "0:s:0", "-f", "srt", "-"
    ], text=True)
    subs = []
    for line in re.split(r"\n\s*\n",text.strip()):
        num, stamp, caption = line.split("\n",2)
        start, end = map(timecode,stamp.split(" --> "))
        assert num.isdigit() and 0<=start<end<=seconds+.08
        subs.append([start,end,caption.strip()])
    print(title,int(movie["nb_frames"]),"frames",len(shots),"chapters",len(subs),"cues")
    return dict(key=key,name=title,poster=art,file=path.name,description=intro,
                duration=round(seconds,3),chapters=shots,subtitles=subs)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check",action="store_true")
    args=parser.parse_args()
    films=[describe(*row) for row in FILMS]
    out=ROOM/"chapters.js"
    data="// Generated from local movies by art/coast/screening.py\nconst REELS = [\n"
    data+=",\n".join("  "+json.dumps(f,ensure_ascii=False,separators=(",",":")) for f in films)
    data+="\n]\n"
    if args.check:
        if not out.exists() or out.read_text()!=data:
            raise SystemExit("Stale chapter list. Run art/coast/screening.py to rebuild it.")
    else:
        out.write_text(data)


if __name__=="__main__":
    main()
