#!/usr/bin/env python3
"""Launch the WebGL camera tests with Studio's real world and regional downloads.

Only the QA copy of boot gets a different entry point. Keep its unchanged
chunks, the JS loader and every other original release part intact. No server,
release, user account, cloud slot, or browser profile is written.
"""
import gzip
import json
import re
import sys
from pathlib import Path
from offscreen import prepare, sources
from verify_packs import ROOT, GAME, Mount, file_sha, manifest, require, sha


def fixture(script):
    files=sources(script)
    restore=script=="upgrade_save"
    standalone=script in ("expression_survey","png_uids","wrist_controls","electric_recovery",
                          "sprint_stream","viridian_walk","input_recovery","mobile_controls","checkpoint_parity",
                          "battle_interrupt","battle_pause","tower_media","moments_web","partner_portraits",
                          "cache_lifetime","battle_replacements","plaza_walk","field_arrival")
    require("verification/live_world.gd" in files or restore or standalone,"Expected a world, portrait, or save fixture")
    body=(ROOT/"verification/stream_runner.gd").read_text()
    require(body.startswith('extends "player_views.gd"'),"Unexpected test entry")
    if standalone:
        # Mount the shared world, then let the game request each
        # character through the normal Studio loader. No injected models.
        body=body.split("\nfunc _boot()",1)[0]
    elif restore:
        # Restore with the game's usual shared-world mount. Keep the view
        # audit and its inventory out of the synthetic slot comparison.
        require(body.count("\nfunc _boot()")==1 and all(f"verification/carry{i}.json" in files for i in range(3)),
                "Expected three isolated snapshots from the previous Web package")
        body=body.split("\nfunc _boot()",1)[0]
    else:
        inventory=sorted(p.stem for p in (GAME/"assets/coast").glob("*.glb"))
        require(len(inventory)==176,"Unexpected coast inventory")
        files["verification/stream_targets.txt"]="\n".join(inventory).encode()
    files["verification/runner.gd"]=body.replace("player_views.gd",f"{script}.gd",1).encode()
    key="verification/report.gd"
    hook=b'\tvar window_js:='
    require(files[key].count(hook)==1, "Cannot report mounted regions")
    files[key]=files[key].replace(hook,b'''\tfor key in WebRegion.mounted:
\t\tif WebRegion.mounted[key]:print("STUDIO_MOUNT ",key)
'''+hook)
    return files


def build(folder,script,out):
    require((folder/"streaming-report.json").is_file(),"Expected a local Studio directory")
    base=manifest(folder)
    source=base["boot"]
    require(set(source)=={"size","parts"},"Unknown Studio pack declaration")
    raw=bytearray()
    for part in source["parts"]:
        path=part["url"]
        require(re.fullmatch(r"chunks/[a-f0-9]{64}\.bin",path) and part["offset"]==len(raw),path)
        data=(folder/path).read_bytes()
        require(len(data)==part["bytes"] and sha(data)==part["sha256"]==Path(path).stem,"Damaged boot chunk")
        content=gzip.decompress(data) if part["gzip"] else data
        require(len(content)==part["length"],"Bad original chunk length")
        raw.extend(content)
    require(len(raw)==source["size"],"Bad Studio boot size")
    original=Mount("original")
    original.read("boot",raw)
    tmp=out/"original.pck"
    with tmp.open("xb") as f:
        f.write(raw)
    prepare(tmp,script,out,fixture=fixture(script))
    tmp.unlink()
    info=json.loads((out/"segment.json").read_text())
    if script == "field_arrival":
        info["areaChunks"] = [p["url"] for key, spec in base.items()
                              if key not in ("engine", "world", "boot") for p in spec["parts"]]
        # Only fault a landing dependency if no other pack needs that chunk.
        info["gateChunks"] = {}
        for zone in ("safari_zone", "viridian_forest"):
            for prefix in ("zone-", "mobile-zone-"):
                key = prefix + zone
                if key not in base or not base[key]["parts"]:
                    continue
                chunk = base[key]["parts"][0]["url"]
                if not any(name != key and any(p["url"] == chunk for p in entry["parts"])
                           for name, entry in base.items()):
                    info["gateChunks"][key] = chunk
        (out/"segment.json").write_text(json.dumps(info))
    if script in ("battle_pause", "tower_media"):
        # Shared chunks must still be available if a required pack owns them.
        owners = {}
        for name, spec in base.items():
            for part in spec["parts"]:
                owners.setdefault(part["url"], set()).add(name)
        optional = ("portrait-",) if script == "tower_media" else ("music-", "actor-", "dex-", "portrait-")
        info["mediaChunks"] = {url: sorted(names) for url, names in owners.items()
                               if all(name.startswith(optional) for name in names)}
        (out/"segment.json").write_text(json.dumps(info))
    if script in ("sprint_stream", "viridian_walk"):
        delayed = [("zone-route_1", "delayChunk"), ("mobile-zone-route_1", "mobileDelayChunk")]
        if script == "viridian_walk":
            # The interior pack itself can be shared by several towns.
            # Intercept the center's actual building dependency.
            delayed = [("kit-center_kit", "doorChunk")] if "kit-center_kit" in base.get("town-viridian", {}).get("requires", []) else []
        for key, field in delayed:
            if key not in base and key.startswith("mobile-"):
                continue
            chunk = base[key]["parts"][0]["url"]
            require({name for name, entry in base.items() if any(p["url"] == chunk for p in entry["parts"])}
                    == {key}, "Cannot independently delay " + key)
            info[field] = chunk
        (out/"segment.json").write_text(json.dumps(info))
    head=(out/"prefix.bin").read_bytes()
    raw[:len(head)]=head
    raw[info["boundary"]:]=(out/"tail.bin").read_bytes()
    require(len(raw)==info["size"],"Bad test pack size")
    qa=Mount("QA")
    qa.read("boot",raw)
    touched={k for k,v in original.files.items() if qa.files.get(k)!=v}
    require(touched=={".godot/global_script_class_cache.cfg","project.binary"},
            f"Forbidden change to released file {touched}")
    require(all(k.startswith("verification/") for k in qa.files.keys()-original.files.keys()),"Extra content")
    print("SOURCE_STUDIO",file_sha(folder/"index.html"))
    print("STUDIO_BOOT_VERIFIED",len(original.files)-len(touched),"original files unchanged")
    region=out/"chunks"
    region.mkdir()
    parts=[]
    step=source["parts"][0]["length"]
    for i,offset in enumerate(range(0,len(raw),step)):
        block=raw[offset:offset+step]
        if i<len(source["parts"]):
            old=source["parts"][i]
            prev=(folder/old["url"]).read_bytes()
            if offset==old["offset"] and block==(gzip.decompress(prev) if old["gzip"] else prev):
                parts.append(old)
                continue
        digest=sha(block)
        url="chunks/"+digest+".bin"
        (out/url).write_bytes(block)
        parts.append(dict(url=url,sha256=digest,offset=offset,bytes=len(block),length=len(block),gzip=False))
    html=(folder/"index.html").read_text()
    mark="window.aiproBuildPayload="
    left,sep,tail=html.partition(mark)
    payload,n=json.JSONDecoder().raw_decode(tail)
    require(payload[1]==source,"Boot pack mismatch")
    payload[1]=dict(size=len(raw),parts=parts)
    (out/"index.html").write_text(left+sep+json.dumps(payload,separators=(",",":"))+tail[n:])
    updated=manifest(out)
    require(updated.keys()==base.keys() and all(updated[k]==base[k] for k in base if k!="boot"),
            "World or region manifest changed")


if __name__=="__main__":
    build(Path(sys.argv[1]),sys.argv[2],Path(sys.argv[3]))
