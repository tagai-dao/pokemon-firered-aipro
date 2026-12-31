"""Collect pavilion, sign, keyboard, touch and electric attack probes from actual game sessions."""
from pathlib import Path
import json
import re
import shutil
from verify_packs import ROOT, file_sha, require
from rc_review import DEST, manifest_boot, verify_run

BOARDS = {
    "viridian-ViridianSign":"常青市", "pallet-PalletSign":"真新镇",
    "cerulean-CeruleanSign":"华蓝市", "cerulean-CeruleanSouthSign":"华蓝市",
    "cerulean-CampGateSign":"华蓝训练营", "vermilion-CitySign":"枯叶市",
    "lavender-CitySign":"紫苑镇",
}
PAVILION_VIEWS = ("approach","inside","orbit","exit")

def check(data,web=ROOT/"web",studio=ROOT/"dist-preview"):
    require(data["web"]==file_sha(web/"index.pck") and data["studio"]==file_sha(studio/"index.html"),
            "Input check builds changed")
    for label in ["Native","Web","Studio"]:
        checks=data[label]
        for key in (["pavilion"] if label=="Native" else ["pavilion","pavilion-night"]):
            walk=checks[key]
            require(walk["samples"]>0 and walk["faded"]==0 and walk["worst"]==0 and
                    walk["entrances"]==walk["exits"]==list(range(4)) and walk["orbit"]==list(range(8)),
                    label+" pavilion")
            if label!="Native":
                for view in PAVILION_VIEWS:
                    photo=DEST/f"{key}-{label}-{view}.png"
                    require(file_sha(photo)==walk["photos"][view],str(photo))
        require(checks["signs"]==data["Native"]["signs"] and set(checks["signs"])==set(BOARDS),label+" boards")
        for board,title in BOARDS.items():
            rows=checks["signs"][board]
            require(len(rows)==3 and rows[0]==rows[2]=="zh_CN "+title and rows[1].startswith("en "),
                    label+" translation "+board)
            if label!="Native":
                photo=DEST/f"sign-{label}-{board}.png"
                require(file_sha(photo)==checks["signPhotos"][board],str(photo))
        wrist=checks["wrist"]
        require(all(f"direct slot {i}" in wrist for i in range(1,7)) and
                all(f"party direct slot {i}" in wrist for i in range(1,5)),label+" numbers")
        require(set(["legacy Tab migration avoids occupied I","Tab leaves field free","I opens watch",
                     "Tab cannot close the watch","S carries fourth selection to party",
                     "S opens selected actions","actions keep selection","back retains party selection",
                     "touch selects fourth partner","party and field unchanged","empty slot ignored",
                     "empty party is safe","Esc closes watch"])<=set(wrist),label+" wrist")
        require(wrist==data["Native"]["wrist"] and len(wrist)>=39,label+" input coverage")
        moves=checks["electric"]
        require(moves==data["Native"]["electric"],label+" attack coverage")
        for move in ("thunder_shock","thunderbolt"):
            for scenario in ("dodge","moving","depart","pause","hit"):
                case=moves[move+" "+scenario]
                required=[move+" Q fired","projectile released","cooldown started","electric effect retired"]
                required+=["normal direct hit"] if scenario=="hit" else ["grazing contact started","no phantom damage"]
                if scenario=="moving":required.append("caster moved")
                if scenario=="pause":required.append("pause preserves flight")
                require(set(required)<=set(case),label+" "+move+" "+scenario)
        require(checks["field"],label+" return to field")
    print("Keyboard, touch and 10 electric attack scenarios passed on each of 3 builds")

def collect(root,web,studio):
    data={"web":file_sha(web/"index.pck"),"studio":file_sha(studio/"index.html")}
    for label in ["Native","Web","Studio"]:
        entry={"logs":{}}
        for script,marker in (("wrist","COAST_FIELD_DONE failures=0"),("volt","VOLT_DONE failures=0"),
                              ("sign","SIGNS_DONE readings=21 failures=0"),("cape","PAVILION_DONE failures=0"),
                              ("night","PAVILION_DONE failures=0")):
            if script=="night" and label=="Native":continue
            folder=root/(script+label)
            log=folder.with_suffix(".log")
            text=log.read_text()
            if label=="Web":verify_run(folder,marker,data["web"])
            if label=="Studio":
                verify_run(folder,marker,manifest_boot(folder,studio))
                require("STUDIO_WORLD_MOUNTED" in text,"Studio boot")
            require(text.count(marker)==1 and not re.search(r"ERROR:| FAIL |leaked at exit",text),str(log))
            entry["logs"][script]=file_sha(log)
            if script in ("cape","night"):
                key="pavilion" if script=="cape" else "pavilion-night"
                samples,faded,worst=re.findall(r"^PAVILION samples=(\d+) faded=(\d+) worst=([\d.]+)$",text,re.M)[0]
                walk=entry[key]=dict(samples=int(samples),faded=int(faded),worst=float(worst))
                for field,tag in [("entrances","center"),("exits","exit"),("orbit","orbit")]:
                    walk[field]=[int(i) for i in re.findall(r"^PAVILION "+tag+r" (\d+) ",text,re.M)]
                if label!="Native":
                    walk["photos"]={}
                    for view in PAVILION_VIEWS:
                        photo=folder/(view+".png")
                        shutil.copyfile(photo,DEST/f"{key}-{label}-{view}.png")
                        walk["photos"][view]=file_sha(photo)
            elif script=="sign":
                readings=entry["signs"]={}
                for zone,key,line in re.findall(r"^SIGN (\w+) (\w+) (.+)$",text,re.M):
                    readings.setdefault(zone+"-"+key,[]).append(line)
                if label!="Native":
                    entry["signPhotos"]={}
                    for board in BOARDS:
                        image=folder/(board+".png")
                        shutil.copyfile(image,DEST/f"sign-{label}-{board}.png")
                        entry["signPhotos"][board]=file_sha(image)
            elif script=="wrist":
                entry[script]=[s for s in re.findall(r"^COAST_CHECK OK (.+)$",text,re.M) if not s.endswith(" captured")]
            else:
                cases={}
                for line in text.splitlines():
                    if line.startswith("VOLT Q "):
                        case=" ".join(line.split()[2:4])
                        require(case not in cases and "active=true cooldown= cd=" in line,case)
                        require("VOLT OK "+case+" ready again" in text,case+" not ready")
                        cases[case]=[]
                    elif line.startswith("VOLT OK ") and not line.endswith(("ready again","returned to field")):
                        cases[case].append(line.removeprefix("VOLT OK "))
                entry["electric"]=cases
                entry["field"]="VOLT OK returned to field" in text
        data[label]=entry
    check(data,web,studio)
    (DEST/"interactions.json").write_text(json.dumps(data,indent=2,ensure_ascii=False)+"\n")

if __name__=="__main__":
    import argparse
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("root",type=Path)
    parser.add_argument("--web",type=Path,default=ROOT/"web")
    parser.add_argument("--studio",type=Path,default=ROOT/"dist-preview")
    args=parser.parse_args()
    collect(args.root,args.web,args.studio)
