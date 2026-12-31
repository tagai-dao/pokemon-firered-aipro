#!/usr/bin/env python3
"""Prepare a temporary WebGL test entry point without touching the release.

Headless Godot on macOS only has the dummy renderer. Serve an in-memory
variant of the *unencrypted* local Web export to an isolated headless browser.
Only a small temporary prefix and footer are generated. The byte range in
between is read directly from the original Web export by offscreen.cjs.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import struct

from verify_packs import HEADER, ENTRY, INT, ROOT, require, file_sha

CLASS = ".godot/global_script_class_cache.cfg"
PLUGIN = """{
"base": &"SceneTree",
"class": &"AiproOffscreen",
"icon": "",
"is_abstract": false,
"is_tool": false,
"language": &"GDScript",
"path": "res://verification/runner.gd"
}"""


def fields(blob):
    require(blob[:4]==b"ECFG","Not a project settings file")
    length,=INT.unpack_from(blob,4)
    values={}
    pos=8
    for _ in range(length):
        pair=[]
        for _ in range(2):
            size,=INT.unpack_from(blob,pos)
            pos+=4
            pair.append(blob[pos:pos+size])
            pos+=size
        values[pair[0].decode()]=pair[1]
    require(pos==len(blob),"Unexpected project.binary trailer")
    return values


def wrap(data):
    return INT.pack(len(data))+data


def string(value):
    raw=wrap(value.encode())
    return INT.pack(4)+raw+b'\0'*(-len(raw)%4)


def settings(blob):
    cfg=fields(blob)
    cfg["application/run/main_loop_type"]=string("AiproOffscreen")
    cfg["application/run/main_scene"]=string("res://verification/blank.tscn")
    return b"ECFG"+INT.pack(len(cfg))+b"".join(wrap(k.encode())+wrap(v) for k,v in cfg.items())


def sources(script):
    require(re.fullmatch(r"[a-z0-9_]+",script), "Bad test name")
    result={}
    # Only pass the four pose fields. Never read pictures or pixel results
    # into a fresh camera validation, or copy private host paths to Web.
    if script=="player_views":
        guide=json.loads(Path(os.environ.get("AIPRO_LANDMARKS",ROOT/"verification/coast_spots.json")).read_text())
        poses={key: {field:row[field] for field in ("center","eye","place","kind")}
               for key,row in guide.items()}
        result["verification/landmarks.json"]=json.dumps(poses).encode()
    # Cross-build QA only accepts the synthetic slots this fixture wrote.
    # Never import a player's normal save folder or a local account profile.
    directory=os.environ.get("AIPRO_SYNTHETIC_SLOTS")
    if script=="upgrade_save" and directory:
        base=Path(directory)
        for i,key in enumerate(("pallet","celadon_game_corner","indigo_plateau")):
            p=base/f"carry{i}.json"
            require(p.is_file() and not p.is_symlink() and 0<p.stat().st_size<131072,"Invalid test slot")
            raw=p.read_bytes()
            slot=json.loads(raw)
            state=slot["state"]
            require(slot["aipro_slot"]==i and state["player_name"]==f"QA-{i}" and
                    state["money"]==5813+241*i and state["flags"]["coast_restore_test"]==key,
                    "Only isolated, synthetic test slots may be imported")
            result["verification/"+p.name]=raw
    needed=[script+".gd"]
    while needed:
        name=needed.pop()
        key="verification/"+name
        if key in result:
            continue
        body=(ROOT/key).read_text()
        for dep in re.findall(r'["\']([\w-]+\.gd)["\']',body):
            if (ROOT/"verification"/dep).exists():needed.append(dep)
        # Web has no native window to quit. Forward the fixture exit code
        # and files to the test process, then let the browser close.
        body=re.sub(r'(?<![.\w])quit\(', 'preload("res://verification/report.gd").finish(',body)
        result[key]=body.encode()
    result["verification/blank.tscn"]=b'[gd_scene format=3]\n\n[node name="Probe" type="Node"]\n'
    main='''extends "res://verification/NAME.gd"
class_name AiproOffscreen

func _initialize()->void:
	DirAccess.make_dir_recursive_absolute("user://proof")
	print("OFFSCREEN_BEGIN ", OS.get_cmdline_user_args())
	super()

'''
    result["verification/runner.gd"]=main.replace("NAME",script).encode()
    result["verification/report.gd"]=b'''extends RefCounted
static func finish(code:=0)->void:
	if code!=0:print("ERROR: fixture exit ",code)
	var window_js:=JavaScriptBridge.get_interface("window")
	var count:=0
	for filename in DirAccess.get_files_at("user://proof"):
		var data:=FileAccess.get_file_as_bytes("user://proof/"+filename)
		window_js.collectTestFile(filename,Marshalls.raw_to_base64(data))
		count+=1
	print("OFFSCREEN_DONE ",count)
'''
    return result


def prepare(source,script,dest,*,fixture=None):
    entries={}
    new=sources(script) if fixture is None else dict(fixture)
    require(all(k.startswith("verification/") and ".." not in Path(k).parts for k in new),
            "Only test code may be added to the Web export")
    print("SOURCE_PCK",file_sha(source))
    with source.open("rb") as f:
        header=HEADER.unpack(f.read(HEADER.size))
        magic,version,major,minor,patch,flags,base,directory=header
        require((magic,version,major,minor,flags)==(b'GDPC',4,4,7,2),"Use a local Godot 4.7 Web export")
        f.seek(directory)
        count,=INT.unpack(f.read(4))
        for _ in range(count):
            size,=INT.unpack(f.read(4))
            key=f.read(size).rstrip(b"\x00").decode()
            entries[key]=ENTRY.unpack(f.read(ENTRY.size))
        def get(key):
            at,length,digest,flags=entries[key]
            f.seek(base+at)
            data=f.read(length)
            require(hashlib.md5(data).digest()==digest, "damaged "+key)
            return data
        require(not (new.keys() & entries.keys()), "Tests must not override any game asset")
        cache=get(CLASS).decode()
        require("list=[" in cache, "Unknown class cache")
        new[CLASS]=cache.replace("list=[","list=["+PLUGIN+(", " if "list=[{" in cache else ""),1).encode()
        new["project.binary"]=settings(get("project.binary"))
    end=bytearray()
    for key,data in new.items():
        end.extend(b"\0"*(-(directory+len(end))%32))
        entries[key]=(directory+len(end)-base,len(data),hashlib.md5(data).digest(),0)
        end.extend(data)
    new_directory=directory+len(end)
    end.extend(INT.pack(len(entries)))
    for key,row in sorted(entries.items()):
        name=key.encode()
        end.extend(wrap(name+b"\0"*(-len(name)%4)))
        end.extend(ENTRY.pack(*row))
    dest.mkdir(exist_ok=True,parents=True)
    (dest/"tail.bin").write_bytes(end)
    (dest/"prefix.bin").write_bytes(HEADER.pack(*header[:-1],new_directory))
    (dest/"segment.json").write_text(json.dumps(dict(boundary=directory,size=directory+len(end))))
    print(script,len(new),"fixture files",len(end),"overlay bytes")


if __name__=="__main__":
    args=argparse.ArgumentParser(description=__doc__)
    args.add_argument("web",type=Path)
    args.add_argument("script")
    args.add_argument("dest",type=Path)
    opts=args.parse_args()
    prepare(opts.web/"index.pck",opts.script,opts.dest)
