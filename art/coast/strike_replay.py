"""Give each logged move a short, frame-accurate local WebP sequence."""
import re
import shutil

from verify_packs import file_sha, require

# These are the actual encounters that the player labels and chapter cards
# describe. A move with the right timing but the wrong target must not pass.
MATCHES={
    "fire":("Charizard","Venusaur","flamethrower"),
    "water":("Blastoise","Arcanine","water_gun"),
    "close":("Blastoise","Pidgeot","water_gun"),
    "spark":("Pikachu","Blastoise","thunderbolt")
}

def check_events(key,record):
    first=MATCHES[key]
    contacts=record["contacts"]
    expected=[first]
    if key=="close":expected.append(("Pidgeot","Blastoise","wing_attack"))
    if key=="fire":
        require(len(contacts)>=2,"missing flame contacts")
        expected*=len(contacts)
    require([tuple(c[1:]) for c in contacts]==expected,key+" wrong move or recipient")
    ticks=[record["cast"]]+[int(c[0]) for c in contacts]
    require(ticks==sorted(set(ticks)) and ticks[0]>0,key+" decision order")
    require((record["jet"]>0)==(key in ("water","close")) and record["protected"]>0,key+" missing visual checks")


def event_frames(log, key):
    """Return the first complete image following each simulation callback."""
    stamps=[(kind,int(tick),int(done)) for kind,tick,done in
            re.findall(r"^MOVIE_EVENT (cast|hit) (\d+) (\d+)$",log,re.M)]
    events=[(kind.lower() if kind=="CAST" else "hit",int(tick))
            for kind,tick in re.findall(r"^(CAST|CONTACT) (\d+) ",log,re.M)]
    require(len(events)>1 and events[0][0]=="cast" and all(s=="hit" for s,_ in events[1:]),key+" cast or contact")
    require([(k,i) for k,i,_ in stamps]==events,key+" event clock")
    first_after=[last+1 for _,_,last in stamps]
    require(len(first_after)>=2 and sorted(set(first_after))==first_after,key+" hit chronology")
    return first_after


def sequence(log, takes, root, key, observations):
    check_events(key,observations)
    first_after=event_frames(log,key)
    require(re.findall(r"^CAST (\d+) (\w+) (\w+)$",log,re.M)==
            [(str(observations["cast"]),MATCHES[key][2],"true")],key+" cast failed")
    if observations["jet"]:
        require(len(re.findall(r"^JET \d+ joint=\S*Jaw\S* .* d=0\.0$",log,re.M))==
                min(14,observations["jet"]),key+" jet joint or tip")
    require(len(first_after)==len(observations["contacts"])+1,key+" contact count")
    start,end=first_after[0]-3,first_after[-1]+8
    require(start>0 and 12<end-start<96 and re.fullmatch("[a-z]+",key),key+" replay length")
    folder=root/"strike"
    folder.mkdir(exist_ok=True)
    frames=[]
    for index,num in enumerate(range(start,end+1)):
        src=takes/f"take-{num:04d}.webp"
        with src.open("rb") as f:
            header=f.read(12)
        require(header[:4]==b"RIFF" and header[8:]==b"WEBP",key+" frame "+str(num))
        dst=folder/f"{key}-{index:02d}.webp"
        digest=file_sha(src)
        if not dst.exists() or file_sha(dst)!=digest:
            shutil.copyfile(src,dst)
        require(file_sha(dst)==digest,"movie frame copy")
        frames.append(digest)
    return {"id":key,"first":start,"after":first_after,"images":frames}

def verify(release,root):
    folder=root/"strike"
    files=set()
    require(set(release["battle"])=={k+"Final" for k in MATCHES},"incomplete battle set")
    for label,action in release["battle"].items():
        replay=action["replay"]
        key=replay["id"]
        require(key+"Final"==label and len(replay["after"])==len(action["contacts"])+1,"wrong attack "+label)
        check_events(key,action)
        require(sorted(set(replay["after"]))==replay["after"],"misordered battle images "+key)
        require(replay["first"]+3==replay["after"][0] and
                replay["first"]+len(replay["images"])==replay["after"][-1]+9,"attack frame range "+label)
        for index,digest in enumerate(replay["images"]):
            image=folder/f"{key}-{index:02d}.webp"
            require(file_sha(image)==digest,"strike image "+image.name)
            files.add(image)
    require(files==set(folder.glob("*.webp")),"extraneous battle image")
    return len(files)
