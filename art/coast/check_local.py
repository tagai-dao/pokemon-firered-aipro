#!/usr/bin/env python3
"""Read back the installed local game and its visual proof, without starting it.

Requires only Python and the project on disk. No temporary export chunks,
accounts, network connection, browser, editor or personal saves are needed.
"""
import json
from pathlib import Path

from visit_guide import check as check_visits
from garden_coverage import check as check_sweep
from stream_evidence import loads as stream_ledger, exposure as stream_light
from story_report import LIVE, REPORT, frame_set, game_catalogue, synced_entries, table
from verify_packs import ROOT, Mount, file_sha, log_assets, require, studio


def browser_data(path,name):
    source=path.read_text().strip()
    prefix="window."+name+"="
    require(source.startswith(prefix) and source.endswith(";"),path.name+" metadata format")
    return json.loads(source[len(prefix):-1])


def check_links():
    """Resolve local media and navigation as files, without starting a browser."""
    from html.parser import HTMLParser
    from urllib.parse import urlsplit,unquote

    class Page(HTMLParser):
        def __init__(self,source):
            super().__init__()
            self.ids=set()
            self.links=set()
            self.source=source
            self.feed(source.read_text())
            self.close()
        def handle_starttag(self,tag,pairs):
            for name,value in pairs:
                if name=="id":
                    require(value and value not in self.ids,self.source.name+" duplicate page identifier")
                    self.ids.add(value)
                if name in ("href","src","poster") and value and not value.startswith("data:"):
                    self.links.add(value)

    base=LIVE.parent
    paths=[base/"story.html",REPORT/"verification.html",*[LIVE/(s+".html") for s in ("index","actors","duels","hall")]]
    pages={f:Page(f) for f in paths}
    for path,page in pages.items():
        for value in page.links:
            parts=urlsplit(value)
            target=(path.parent/unquote(parts.path)).resolve() if parts.path else path
            require(not parts.netloc and not parts.scheme and target.is_relative_to(base) and target.is_file(),
                    "Missing local media or link "+path.name+" "+value)
            if parts.fragment and target in (paths[0],paths[1]):
                require(unquote(parts.fragment) in pages[target].ids,"Missing local section "+value)
    print("Checked",len(pages),"offline pages and",sum(len(p.links) for p in pages.values()),"static links.")


def check_story(release):
    require(browser_data(REPORT/"results.js","coastReport")==release,"gallery and receipt disagree")
    require(check_visits()==release["visits"],"location guide")
    check_sweep(table(REPORT,"garden-sweep"),release["visual"]["court"],REPORT,release["pck"])
    formal=release["story"]["formal"]
    cases=table(REPORT,"formal")
    require(len(cases)==formal["checks"]==15 and file_sha(REPORT/"formal.csv")==formal["sha256"],"story checks")
    for row in cases:
        require(file_sha(ROOT/"verification"/row[1])==row[4],"test script changed "+row[1])
    chapters=table(REPORT,"film")
    timeline=browser_data(REPORT/"film.js","storyChapters")
    require(len(timeline)==16 and len({x[0] for x in chapters})==16,"film chapters")
    count=0
    for row in chapters:
        require(row[8]==release["pck"],"clip source "+row[0])
        require(int(row[6])==count,"clip order "+row[0])
        count+=int(row[7])
    require(count==release["story"]["reel"]==round(timeline[-1]["end"]*24),"film length")
    require(file_sha(REPORT/"journey.mp4")==file_sha(REPORT.parent/"从真新镇到名人堂-游戏实录.mp4"),
            "Standalone film and interactive film disagree")
    atlas=browser_data(REPORT/"atlas.js","storyAtlas")
    rooms=table(REPORT,"checkpoints")
    require(len(atlas["rooms"])==len(rooms)==release["story"]["sites"]==32,"checkpoint count")
    for picture,record in zip(atlas["rooms"],rooms,strict=True):
        key=picture["id"]
        require(key==record[0] and int(record[5])==picture["actor"]>256,key+" main character")
        for field,suffix,digest in zip(("sha256","hidden"),("","-actor-hidden"),record[-2:],strict=True):
            require(file_sha(REPORT/(key+suffix+".webp"))==digest==picture[field],key+" player visibility")
    require(len({r["id"] for r in atlas["pairs"]})==len(atlas["pairs"])==21,"comparison count")
    locations=release["story"]["framing"]
    bounds=[p["bounds"] for p in atlas["rooms"]]
    margin=min(min(x,y,1279-r,719-b) for x,y,r,b in bounds)
    require(0<margin==locations["min"],"Verified main character margin")
    wide=next(item for item in atlas["rooms"] if item["id"]=="indigo_plateau")
    slider=next(item for item in atlas["pairs"] if item["id"]=="plateau")
    require(slider["b"]==wide["sha256"] and 719-wide["bounds"][3]==locations["newMargin"] and
            locations["oldMargin"]<locations["newMargin"] and locations["steps"]==6,
            "Plateau field camera check")
    for pair in atlas["pairs"]:
        for letter in ("a","b"):
            filename=pair["id"]+"-"+letter+".webp"
            require(file_sha(REPORT/filename)==pair[letter],"comparison "+filename)
    sunlight=release["daylight"]
    readings=table(LIVE,"daylight")
    require(len(readings)==len(sunlight["comparisons"])==sunlight["count"],"daylight cameras")
    for item,row in zip(sunlight["comparisons"],readings,strict=True):
        require(row[:2]==[item["site"],item["id"]] and list(map(float,row[3:]))==item["light"]+item["delta"]
                and file_sha(REPORT/item["file"])==item["sha256"],"exposure "+row[1])
    guide=release["guide"]
    require(len(guide)==len({r["sha256"] for r in guide})==18,"guide clips")
    for row in guide:
        path=Path("assets/coast/sound/zh")/(row["key"]+".ogg")
        require(path.as_posix()==row["file"] and row["caption"] and row["seconds"]>.35 and
                file_sha(ROOT/"project"/path)==file_sha(REPORT/"guide"/path.name)==row["sha256"],"guide "+row["key"])
    play=release["firstWalk"]
    require(len(play)==18 and sum(s["preview"]=="" for s in play)==16,"new game and temporary team encounters")
    require(len(release["checks"])==4 and len({r["sha256"] for r in play})==18,"Studio photos")
    for item in [*release["checks"],*play]:
        require(file_sha(REPORT/item["file"])==item["sha256"],"Studio "+item["file"])
    sun=release["daylight"]
    require(len(table(LIVE,"daylight"))==sun["count"] and len(sun["periods"])==5,"daylight count")
    for stage in sun["periods"]:
        require(len(stage["views"])==3,"daylight sites")
        for view in stage["views"]:
            require(file_sha(REPORT/view["file"])==view["sha256"],"sky "+view["file"])
    require(len(release["framing"])==3 and all(row["checked"]==176 for row in release["framing"]),"frame scan")
    print("Story",len(rooms),"checkpoints,",len(atlas["pairs"]),"comparisons,",sun["count"],"outdoor views.",flush=True)


def check_partners(release):
    from detail_audit import EXPECTED,STEPS,SCRIPT
    rig=release["actors"]["automatic"]
    levels=table(REPORT,"automatic")
    cast=table(LIVE,"characters")
    require(rig["script"]==file_sha(SCRIPT) and rig["table"]==file_sha(REPORT/"automatic.csv"),
            "character level test changed")
    require(len(levels)*len(STEPS)==rig["steps"] and len(levels)==len(cast)*len(EXPECTED)==428,
            "character level sample count")
    for i,entry in enumerate(cast):
        require(file_sha(ROOT/"project"/entry[3])==entry[4] and file_sha(ROOT/"project"/entry[5])==entry[6],
                "character mesh "+entry[2])
        for j,(name,pattern) in enumerate(EXPECTED.items()):
            sample=levels[2*i+j]
            require(sample[:3]==[entry[2],entry[1],entry[5]] and int(sample[3])>0 and
                    sample[4]==("低" if name=="low" else "高") and
                    sample[5:]==["近景" if x=="1" else "基础" for x in pattern],"model switch "+entry[2])
    watch=browser_data(LIVE/"wrist-data.js","wristSurvey")
    encounter=browser_data(LIVE/"opening-data.js","encounters")
    for name,bundle in (("watch",watch),("wild",encounter)):
        require({k:v for k,v in bundle.items() if k!="poses"}==release["visual"][name],name+" report")
        require(bundle["pck"]==release["pck"] and bundle["count"]==151 and bundle["min"]>0,name+" build")
    for case,asset in (("jump","wrist"),("bloom","bloom")):
        for frame,key in zip(watch[case],["old","new"],strict=True):
            require(file_sha(REPORT/f"{asset}-{key}.png")==frame["sha256"],asset+" comparison "+key)
    rows=table(LIVE,"wrist")
    shots=table(LIVE,"openings")
    roster=table(LIVE,"motion")
    require(len(roster)==151 and len(shots)==encounter["frames"]==453,"companion roster")
    require(watch["frames"]==26576 and watch["extra"]["frames"]==6912 and watch["images"]==604,"wrist totals")
    totals=0
    for n,(s,w,e,row) in enumerate(zip(roster,watch["poses"],encounter["poses"],rows,strict=True),1):
        require(n==w["n"]==e["n"]==int(s[0]) and row[:3]==s[:3] and e["name"]==s[2],"species "+str(n))
        label=s[2]
        extra=n in watch["extra"]["ids"]
        require(extra==("swing" in w["tests"]) and len(row)==44 and int(row[40])==(768 if extra else 0),label+" sample groups")
        for key,start,num in [("wrist",4,96),("summit",8,32),("gesture",12,48),("swing",40,768)]:
            if key=="swing" and not extra:continue
            t=w["tests"][key]
            require(list(map(float,row[start:start+4]))==[num,t["min"],t["max"],t["margin"]],label+" "+key)
            totals+=num
        require(int(row[3])==w["margin"]==min(t["margin"] for t in w["tests"].values())>0,label+" edge")
        for i,a in enumerate((0,4,8,12)):
            data=row[16+i*6:22+i*6]
            filename=f"turn-{n:03d}-{a:02d}.png"
            require(data[0]==filename and list(map(int,data[1:5]))==w["views"][i] and
                    file_sha(LIVE/"wrist"/filename)==data[5],"wrist "+filename)
        group=sorted(shots[(n-1)*3:n*3],key=lambda r:int(r[3]))
        require([int(r[3]) for r in group]==[1,2,5] and all(r[:3]==s[:3] for r in group),label+" encounter group")
        require(list(map(int,group[0][4:8]))==e["bounds"] and int(group[0][8])==e["pixels"] and
                min(float(r[11]) for r in group)==e["margin"]>4,label+" encounter framing")
        require(file_sha(LIVE/"openings"/f"{n:03d}.webp")==group[0][-1]==e["sha256"],label+" first frame")
    require(totals==33488 and min(p["margin"] for p in watch["poses"])==watch["min"],"wrist totals or margin")
    print("Partners",len(rows),"verified.",totals,"wrist samples and",len(shots),"encounter samples.",flush=True)


def check_shared_images(release,mounts):
    """A duplicate PNG UID must map to identical textures within each build."""
    from verify_packs import GAME, REMAP
    pairs=table(REPORT,"duplicate-images")
    require(len(pairs)==release["imports"]["duplicatePairs"]==len({r[0] for r in pairs}) and len(pairs) in (0,22),
            "UID warning table")
    native=0
    for left,right,count,expected in pairs:
        require(left.startswith("assets/sprites/picnic/") and right.startswith("assets/ui/cooking/") and
                int(count)>0 and ".." not in Path(left).parts+Path(right).parts and
                file_sha(GAME/left)==file_sha(GAME/right)==expected,"Shared PNG "+left)
        cached=[]
        for name in (left,right):
            source=GAME/(name+".import")
            if not source.is_file():continue
            targets=[GAME/p.decode() for p in REMAP.findall(source.read_bytes())]
            if targets and all(t.is_file() for t in targets):
                cached.append(sorted(file_sha(t) for t in targets))
        if len(cached)==2:
            require(cached[0]==cached[1],"Native texture pair "+left)
            native+=1
        for mount in mounts:
            def textures(key):
                return sorted(mount.files[p] for p in mount.resolve(key) if not p.endswith(".import"))
            a,b=textures(left),textures(right)
            require(a and a==b,mount.title+" compiled texture pair "+left)
    print("Identical PNG pairs",len(pairs),"in each build,",native,"in the local import cache.",flush=True)


def check(remeasure=False):
    # Historical galleries describe their own export. Match the installed
    # PCK against a fresh receipt before choosing the corresponding audit.
    rc=LIVE.parent/"rc"
    current = LIVE.parent / "local-sync/builds.json"
    if current.exists() and file_sha(ROOT/"web/index.pck") == json.loads(current.read_text())["indexSha256"]:
        from local_sync import verify
        verify()
        if remeasure:
            raise ValueError("Local-only builds do not include a new expression gallery.")
        return
    if (rc/"receipt.json").exists() and file_sha(ROOT/"web/index.pck")==json.loads((rc/"builds.json").read_text())["indexSha256"]:
        from check_candidate import check as check_current
        return check_current(remeasure)
    release=json.loads((REPORT/"verification.json").read_text())
    check_links()
    check_story(release)
    build=json.loads((LIVE/"builds.json").read_text())
    audit=json.loads((LIVE/"web/audit.json").read_text())
    expected=release["pck"]
    require(expected==build["indexSha256"]==audit["pck"] and not audit["failed"] and not audit["missing"],
            "the scene checks belong to another release")
    web=ROOT/"web"
    files={p.name:file_sha(p) for p in web.glob("index.*") if p.is_file()}
    require(files==release["webFiles"] and files["index.pck"]==expected and sorted(files)==build["syncedWeb"],
            "Web files changed")
    print("Web",len(files),"files",expected,flush=True)
    copies=synced_entries()
    require(copies==release["local"],"local Studio copy changed")
    full=Mount("Web")
    full.load("full",web/"index.pck")
    require(full.summary()==build["Web"],"local PCK inventory")
    local,extra=studio(ROOT/"dist-preview",web)
    require((local.verify_against(full)|extra)==build["Studio"],"local Studio inventory")
    check_shared_images(release,[full,local])
    rows,groups=log_assets([full,local])
    ledger=table(LIVE,"build-files")
    require(groups==build["assets"]==release["counts"] and len(rows)==len(ledger)==release["resources"],
            "source inventory")
    for row,saved in zip(rows,ledger,strict=True):
        require(row==saved[:5]+saved[-2:],"source, compiled hash or location changed for "+row[1])
    print("Studio",len(copies["names"]),"copies of",copies["files"],"files.",
          extra["chunks"],"chunks checked.",len(rows),"resources.",flush=True)
    stock={Path(r[1]).stem:r[2] for r in rows if r[0]=="scene"}
    require(game_catalogue(LIVE,stock)==release["native"],"native evidence")
    require(game_catalogue(LIVE/"web",stock,audit["evidence"])==release["web"],"Web evidence")
    stage=LIVE/"studio"
    evidence=json.loads((stage/"audit.json").read_text())["evidence"]
    require(game_catalogue(stage,stock,evidence)==release["studio"],"Studio rendered evidence")
    require(stream_ledger(stage,ROOT/"dist-preview",ledger)==release["stream"],"Studio mounted packages")
    require(stream_light(LIVE)==release["streamLight"],"Studio paired exposure")
    from street_album import check as street_check, check_tour
    check_tour(release["bookRoute"],REPORT,release["stream"])
    from stream_cast import check as check_cast
    print("Streamed actors",check_cast(release["streamCast"],REPORT,release["stream"]))
    from shore_album import check as shore_check
    print("Dry land comparisons",shore_check(release["shore"],LIVE,ledger))
    from equipment_album import check as gear_check
    print("Equipment comparisons",gear_check(release["gear"],LIVE,ledger))
    street_frames=street_check(release["streets"],LIVE,REPORT,ledger)
    street_frames+=street_check(release["frontages"],LIVE,REPORT,ledger,side=True)
    shots={digest for angle in ("streets","frontages") for place in release[angle]["stops"]
           for view in place["views"] for digest in view["hashes"]}
    require(len(shots)==street_frames,"Duplicate camera angle")
    print("Streets",street_frames,"day and night images.")
    sky=release["flightModel"]
    require(sky["changed"]==evidence["saddle_sky"]["pixels"] and len(sky["shots"])==3 and
            all(file_sha(REPORT/item["file"])==item["sha256"] and
                (item["entry"]==release["stream"]["entry"])==(i>0)
                for i,item in enumerate(sky["shots"])),"Studio first-flight proof")
    streamed=json.loads((stage/"catalog.js").read_text().split("=",1)[1].strip().rstrip(";"))
    third={item["id"]:item for item in streamed}
    matrices=table(LIVE,"scene-checks")
    native=table(LIVE,"native-imports")
    require(len(native)==len(stock)==len(matrices)==176 and len({r[2] for r in matrices})==176,"model count")
    for capture,mesh,record in zip(matrices,native,release["pairs"],strict=True):
        key=Path(capture[2]).stem
        require(key==record["id"] and capture[2]==mesh[1] and capture[13]==mesh[8]==stock[key],key+" GLB")
        require(int(capture[4])==record["views"][0]["pixels"] and
                int(capture[7])==record["views"][1]["pixels"],key+" pixels")
        view=third[key]["view"]
        require(len(capture)==23 and int(capture[19])==record["views"][2]["pixels"]==view["pixels"]
                and capture[18]==record["views"][2]["site"]==view["site"]
                and capture[20]==" × ".join(str(view[x]) for x in ("width","height"))
                and capture[21:]==["studio/frames/"+key+s+".webp" for s in ("","-hidden")],
                key+" Studio table or image link")
        require(int(mesh[4])==int(mesh[5])>0 and int(mesh[7])>0,key+" materials")
    print("Studio",len(streamed),"in-game pairs verified.",release["stream"]["regions"],"regional meshes.",flush=True)
    check_partners(release)
    from expression_album import check as check_expressions
    print("Expressions (frames, blink, greeting, residual)",
          check_expressions(release["expressions"],LIVE,release["pck"],remeasure=remeasure),flush=True)
    from garden_responses import check as check_greetings
    print("Garden (subjects, gestures, edge hits, min projected pixels, drift)",
          check_greetings(release["greetings"],LIVE,release["pck"]),flush=True)
    from upgrade_evidence import check as check_upgrade
    print("Old Web saves (slots, restored slots, maximum drift)",check_upgrade(release["upgrade"],REPORT,release["pck"]))
    from reload_evidence import GALLERY, check as check_reloads
    print("Browser updates (prior version, unchanged save bytes)",check_reloads(GALLERY,release))
    from route_report import verify_results
    print("Route checks",verify_results(REPORT,release),release["regression"])
    require(release["regression"]=={"最终工程":5,"最终整包":43},
            "All 48 interaction checks must be repeated on the final project and Web package")
    from strike_replay import verify
    print("Battle replay",verify(release,REPORT),"frames")
    frames=frame_set()
    require(frames==release["media"],"a frame or movie changed")
    print("PASS",len(stock),"model pairs in all three editions.",frames["files"],"image and movie files.")


if __name__=="__main__":
    import argparse
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--remeasure-expressions",action="store_true",
                        help="Recompute all 151 expression comparisons from their PNGs using FFmpeg")
    check(parser.parse_args().remeasure_expressions)
