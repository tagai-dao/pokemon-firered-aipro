"""Record the garden's greeting and fallback behavior from in-game portraits."""
import csv
import io
import json
import shutil
import struct

from expression_album import PREFIX as EXPRESSIONS
from verify_packs import ROOT, file_sha, require

SCRIPT=ROOT/"verification/garden_response.gd"
PREFIX="window.coastGreetings="
PHASES=("start","jump")
SIZE=(768,432)
COLUMNS=["编号","中文","物种","写真按键","两轮叫声触发","两轮动作触发","起跳高度（场景单位）",
         "起跳机位的垂直投影位移（像素）","复位偏差（场景单位）","起始轮廓","跃起轮廓",
         "起始画面","起始 SHA256","跃起画面","跃起 SHA256"]

def filename(n,phase):
    return f"responses/wave-{n:03d}-{phase}.webp"

def data(path,prefix):
    raw=path.read_text()
    require(raw.startswith(prefix) and raw.endswith(";\n"),"bad gallery content "+path.name)
    return json.loads(raw[len(prefix):-2])

def box_text(row,phase):
    return " ".join(map(str,row[phase]))

def sheet(rows):
    output=io.StringIO(newline="")
    writer=csv.writer(output)
    writer.writerow(COLUMNS)
    for r in rows:
        writer.writerow([r["n"],r["zh"],r["name"],r["action"],r["sounds"],r["bursts"],
                         r["height"],r["pixels"],r["rest"],*[box_text(r,p) for p in PHASES],
                         *[v for p in PHASES for v in (filename(r["n"],p),r["files"][p])]])
    return output.getvalue().encode("utf-8-sig")

def totals(rows,live,sha):
    return {"pck":sha,"fixture":file_sha(SCRIPT),"subjects":len(rows),"frames":len(rows)*2,
            "gestures":sum(r["action"]=="V" for r in rows),
            "sounds":sum(r["sounds"] for r in rows),"bursts":sum(r["bursts"] for r in rows),
            "minPixels":min(r["pixels"] for r in rows),"maxDrift":max(r["rest"] for r in rows),
            "edgeHits":sum(x==0 or y==0 or a==SIZE[0]-1 or b==SIZE[1]-1
                           for r in rows for x,y,a,b in (r["start"],r["jump"])),
            "script":file_sha(live/"response-data.js"),"table":file_sha(live/"responses.csv")}

def check(proof,live,sha):
    faces=data(live/"expression-data.js",EXPRESSIONS)
    shots=data(live/"response-data.js",PREFIX)
    rows=shots["poses"]
    require(faces["pck"]==shots["pck"]==sha and shots["size"]==list(SIZE) and
            len(faces["poses"])==len(rows)==151 and len(list((live/"responses").glob("*.webp")))==302,
            "garden response provenance")
    hashes=set()
    for n,(r,f) in enumerate(zip(rows,faces["poses"]),1):
        tag="garden response "+str(n)
        require(r["n"]==f["n"]==n and r["name"]==f["name"] and r["zh"]==f["zh"] and
                r["action"]==("Z" if f["actor"] else "V"),tag+" identity")
        require(r["bursts"]==r["sounds"]==2 and r["height"]>.04 and r["pixels"]>1 and
                0<=r["rest"]<=.0001,tag+" action or recovery")
        for p in PHASES:
            x,y,a,b=r[p]
            require(0<=x<x+6<a<SIZE[0] and 0<=y<y+6<b<SIZE[1],tag+" frame")
            path=live/filename(n,p)
            with path.open("rb") as src:
                header=src.read(30)
            require(header[:4]==b"RIFF" and header[8:16]==b"WEBPVP8 " and
                    struct.unpack_from("<HH",header,26)==SIZE,tag+" WebP")
            digest=file_sha(path)
            require(digest==r["files"][p] and digest not in hashes,tag+" "+p)
            hashes.add(digest)
    require(sheet(rows)==(live/"responses.csv").read_bytes() and proof==totals(rows,live,sha)
            and proof["gestures"]==34 and len(hashes)==302,"garden response coverage")
    return (len(rows),proof["gestures"],proof["edgeHits"],proof["minPixels"],proof["maxDrift"])

def assemble(path,live,sha):
    log=path.with_suffix(".log").read_text().splitlines()
    faces=data(live/"expression-data.js",EXPRESSIONS)
    rows=json.loads((path/"garden-responses.json").read_text())
    require("SOURCE_PCK "+sha in log and "OFFSCREEN_OK garden_response 303 0 downloads" in log and
            "BOOK OK shared portrait viewport" in log and "BOOK OK unpaused without saving" in log and
            len(rows)==151 and not any(" FAIL " in line for line in log),"garden response run")
    (live/"responses").mkdir(exist_ok=True)
    events=[line for line in log if line.startswith("RESPONSE ")]
    require(len(events)==151,"garden event count")
    for n,(r,f,line) in enumerate(zip(rows,faces["poses"],events),1):
        require(r["n"]==n and line.startswith(f"RESPONSE {n} {r['name']} key={r['action']} "),"garden event mismatch")
        r["zh"]=f["zh"]
        r["files"]={}
        for p in PHASES:
            dest=live/filename(n,p)
            src=path/dest.name
            r["files"][p]=file_sha(src)
            if not dest.is_file() or file_sha(dest)!=r["files"][p]:
                shutil.copyfile(src,dest)
    (live/"responses.csv").write_bytes(sheet(rows))
    (live/"response-data.js").write_text(PREFIX+json.dumps({"pck":sha,"size":SIZE,"poses":rows},
                                            ensure_ascii=False,separators=(",",":"))+";\n")
    proof=totals(rows,live,sha)
    require(f"GARDEN_RESPONSE_DONE count=151 gestures=34 tight={proof['edgeHits']} errors=0" in log,
            "incomplete garden or margin count")
    check(proof,live,sha)
    return proof
