"""Verify rendered expressions at a locked wrist camera and publish the four original PNGs.

FFmpeg is only a decoder. Compute changes at the same pixels that return to
baseline and keep a separate baseline-to-reset measurement. An atlas binding
alone does not imply either a visible blink or a distinct greeting.
"""
import csv
import io
import json
import shutil
import struct
import subprocess

from verify_packs import ROOT, file_sha, require

POSES=(0,2,3,4)
STABLE=10
CHANGE=44
SCRIPT=ROOT/"verification/expression_survey.gd"
PREFIX="window.coastExpressions="
TITLE=["编号","中文","物种","表情绑定","眼睛","瞳孔","嘴","骨骼","眨眼变化像素","回应变化像素","复原残差像素",
       "眨眼变化区域","回应变化区域","取景区域","复原最大通道差之和"] + [
    item for title in ["平时","眨眼","回应","复原"] for item in (title+"原图",title+" SHA256")]

def frame_name(row,index):
    return f"face-{row['n']:03d}-{index}.png"

def verify_png(raw,name):
    require(raw.startswith(b"\x89PNG\r\n\x1a\n") and struct.unpack_from(">II",raw,16)==(SIZE,SIZE),
            "invalid expression frame "+str(name))

SIZE=381
AREA=SIZE**2
STRIDE=4*AREA

def read_plates(path,records):
    for start in range(0,len(records),8):
        batch=records[start:start+8]
        bodies=[]
        for meta in batch:
            for index in POSES:
                name=path/frame_name(meta,index)
                raw=name.read_bytes()
                verify_png(raw,name)
                bodies.append(raw)
        proc=["ffmpeg","-nostdin","-v","error","-threads","1","-filter_threads","1","-f","image2pipe",
              "-c:v","png","-i","-","-pix_fmt","rgba","-f","rawvideo","-"]
        decoded=subprocess.run(proc,input=b"".join(bodies),stdout=subprocess.PIPE,check=True).stdout
        require(len(decoded)==len(bodies)*STRIDE,"incomplete expression decode")
        raw=memoryview(decoded)
        for i,row in enumerate(batch):
            yield row,[raw[(4*i+j)*STRIDE:(4*i+j+1)*STRIDE] for j in range(4)]

def diff(left,right,restored):
    a,b,c=map(lambda v:v.cast("I"),(left,right,restored))
    if left==right:return {"pixels":0,"box":[]}
    x0=y0=SIZE
    x1=y1=used=0
    for i,v in enumerate(a):
        if b[i]==v:continue
        j=i*4
        if left[j+3]<6 and right[j+3]<6:continue
        if c[i]!=v and sum(abs(left[j+k]-restored[j+k]) for k in range(4))>STABLE:continue
        if sum(abs(left[j+k]-right[j+k]) for k in range(4))<CHANGE:continue
        y,x=divmod(i,SIZE)
        used+=1
        x0=min(x0,x)
        y0=min(y0,y)
        x1=max(x1,x)
        y1=max(y1,y)
    return {"pixels":used,"box":[x0,y0,x1,y1] if used else []}


def measurements(frames):
    neutral,blink,greet,restored=frames
    peak=0
    if neutral!=restored:
        for i,(a,b) in enumerate(zip(neutral.cast("I"),restored.cast("I"))):
            j=i*4
            if a!=b and max(neutral[j+3],restored[j+3])>=6:
                peak=max(peak,sum(abs(neutral[j+k]-restored[j+k]) for k in range(4)))
    return {"reset":diff(neutral,restored,neutral)["pixels"],"peak":peak,
            "blink":diff(neutral,blink,restored),"greet":diff(neutral,greet,restored)}

def focus(row):
    changed=[row[key]["box"] for key in ("blink","greet") if row[key]["pixels"]]
    if not changed:
        return row["rects"][0]
    return [fn(values) for fn,values in zip([min,min,max,max],zip(*changed))]

def table(live):
    with (live/"motion.csv").open(encoding="utf-8-sig",newline="") as src:
        data=list(csv.reader(src))[1:]
    require([int(r[0]) for r in data]==list(range(1,152)),"expression subject order")
    return [(int(n),zh,name) for n,zh,name,*_ in data]

def sheet(rows):
    data=io.StringIO(newline="")
    writer=csv.writer(data)
    writer.writerow(TITLE)
    for r in rows:
        marks=[r["blink"]["box"],r["greet"]["box"],r["focus"]]
        files=[value for pose,sha in zip(POSES,r["hashes"])
               for value in ["expressions/"+frame_name(r,pose),sha]]
        writer.writerow([r["n"],r["zh"],r["name"],r["actor"],r["eyes"],r["lids"],r["mouth"],int(r["bones"]),
                         r["blink"]["pixels"],r["greet"]["pixels"],r["reset"],
                         *[" ".join(map(str,box)) for box in marks],r["peak"],*files])
    return data.getvalue().encode("utf-8-sig")

def json_data(rows,sha):
    payload={"pck":sha,"size":SIZE,"change":CHANGE,"stable":STABLE,"poses":rows}
    return PREFIX+json.dumps(payload,ensure_ascii=False,separators=(",",":"))+";\n"

def totals(rows,live,sha):
    return {"pck":sha,"fixture":file_sha(SCRIPT),"subjects":len(rows),"frames":len(rows)*4,
            "bindings":sum(bool(r["actor"]) for r in rows),"bones":sum(bool(r["bones"]) for r in rows),
            "blink":sum(bool(r["blink"]["pixels"]) for r in rows),
            "greet":sum(bool(r["greet"]["pixels"]) for r in rows),
            "reset":sum(r["reset"] for r in rows),"peak":max(r["peak"] for r in rows),
            "table":file_sha(live/"expressions.csv"),"script":file_sha(live/"expression-data.js")}

def check(proof,live,sha,remeasure=False):
    data=(live/"expression-data.js").read_text()
    require(data.startswith(PREFIX) and data.endswith(";\n"),"expression browser data")
    rows=json.loads(data[len(PREFIX):-2])["poses"]
    require(len(rows)==151 and data==json_data(rows,sha),"expression source pack or scale")
    folder=live/"expressions"
    require(len(list(folder.glob("*.png")))==604,"expression file count")
    for r,identity in zip(rows,table(live)):
        key="expression "+str(r["n"])
        require((r["n"],r["zh"],r["name"])==identity and r["lens"]>0,key+" identity")
        require(len(r["hashes"])==len(r["rects"])==4 and r["focus"]==focus(r),key+" metadata")
        for rect in r["rects"]+[r["focus"]]:
            require(0<=rect[0]<=rect[2]<SIZE and 0<=rect[1]<=rect[3]<SIZE,key+" clipped")
        for action in ("blink","greet"):
            delta=r[action]
            box=delta["box"]
            require(0<=delta["pixels"]<=AREA and bool(box)==bool(delta["pixels"]),key+" "+action)
            if box:
                require(0<=box[0]<=box[2]<SIZE and 0<=box[1]<=box[3]<SIZE and
                        delta["pixels"]<=(box[2]-box[0]+1)*(box[3]-box[1]+1),key+" changed region")
        require(bool(r["actor"])==bool(r["blink"]["pixels"]) and
                (r["actor"] or not r["greet"]["pixels"]) and r["reset"]==0 and 0<=r["peak"]<CHANGE,
                key+" visible pose or reset")
        for index,digest in zip(POSES,r["hashes"]):
            item=folder/frame_name(r,index)
            verify_png(item.read_bytes(),item)
            require(file_sha(item)==digest,key+" frame "+str(index))
    require((live/"expressions.csv").read_bytes()==sheet(rows),"expression measurements")
    require(totals(rows,live,sha)==proof and proof["bindings"]==proof["blink"]==117 and
            proof["greet"]==111 and proof["bones"]==3,"expression coverage")
    if remeasure:
        for r,frames in read_plates(folder,rows):
            require(all(r[k]==v for k,v in measurements(frames).items()),"expression recheck "+r["name"])
    return (proof["frames"],proof["blink"],proof["greet"],proof["reset"])

def assemble(path,live,sha):
    log=path.with_suffix(".log").read_text().splitlines()
    mount=(path.parent/"retest15/faces.log").read_text().splitlines()
    for source,last,done in ((log,"OFFSCREEN_OK expression_survey 605 0 downloads",
                              "EXPRESSIONS_DONE subjects=151 control=117 failures=0"),
                             (mount,"OFFSCREEN_OK faces 13 0 downloads",
                              "COAST_FACES_DONE models=151 animated=117 failures=0")):
        require(source[0]=="SOURCE_PCK "+sha and last in source and done in source,"incomplete expression run")
    rows=json.loads((path/"expressions.json").read_text())
    require(len(rows)==151,"missing expression subject")
    for r,(n,zh,name) in zip(rows,table(live)):
        require((r["n"],r["name"])==(n,name) and
                f"FACE {n} {name} {r['actor']} {r['eyes']}/{r['lids']}/{r['mouth']}" in mount and
                f"EXPRESSIONS {n} {name} control={str(bool(r['actor'])).lower()} bone={str(r['bones']).lower()}" in log,
                "expression rig mismatch "+name)
        r["zh"]=zh
    folder=live/"expressions"
    folder.mkdir(exist_ok=True)
    for r,frames in read_plates(path,rows):
        r.update(measurements(frames))
        r["focus"]=focus(r)
        r["hashes"]=[]
        for index in POSES:
            file=path/frame_name(r,index)
            r["hashes"].append(file_sha(file))
            dest=folder/file.name
            if not dest.exists() or file_sha(dest)!=r["hashes"][-1]:
                shutil.copyfile(file,dest)
    (live/"expressions.csv").write_bytes(sheet(rows))
    (live/"expression-data.js").write_text(json_data(rows,sha))
    proof=totals(rows,live,sha)
    check(proof,live,sha)
    return proof
