"""Produce a source inventory using the paths the Web PCK actually contains.
No network, user profile, credentials or licensing assumptions.
"""
from collections import Counter
import argparse
import csv
from pathlib import Path
from verify_packs import ROOT, Mount, file_sha, require

GROUPS = {
    "branding":"品牌与标识", "aipro_3d":"人物及伙伴模型", "coast":"听澜岬与旅途美术",
    "models":"世界模型与贴图", "pokemon":"伙伴图像与动画", "sprites":"精灵图与场景",
    "fonts":"字体", "audio":"音效与叫声", "vfx":"战斗特效",
    "music":"配乐", "zh":"普通话向导", "sound":"听澜岬音效",
    "interface":"界面、收藏与纹理", "other":"其他游戏资源",
}

def group(key):
    if key.startswith("assets/audio/music/"):return "music"
    if key.startswith("assets/coast/sound/zh/"):return "zh"
    if key.startswith("assets/coast/sound/"):return "sound"
    if key.startswith("assets/"):
        folder=key.split("/")[1]
        return folder if folder in GROUPS else "interface"
    return "other"

def inventory(pack, destination):
    web=Mount("Web")
    web.load("full",pack)
    counts=Counter()
    destination.mkdir(parents=True,exist_ok=True)
    source=ROOT/"project"
    seen=set()
    with (destination/"assets.csv").open("w",encoding="utf-8-sig",newline="") as stream:
        out=csv.writer(stream)
        out.writerow(["核查类别","包内逻辑路径","本机源文件 SHA256","包内资源路径","包内 SHA256","状态"])
        for key in sorted(web.files):
            if key.startswith(".godot/"):continue
            name=key.removesuffix(".import").removesuffix(".remap")
            if name in seen:continue
            if not name.startswith("assets/") and not name.endswith((".png",".webp",".jpg",".jpeg",".glb",".ogg",".wav",".ttf",".otf",".svg",".mp3",".gltf")):continue
            seen.add(name)
            items=web.resolve(name)
            kind=group(name)
            counts[kind]+=1
            path=source/name
            out.writerow([GROUPS[kind],name,file_sha(path) if path.is_file() else "待追溯",
                          " | ".join(items)," | ".join(web.files[m][1] for m in items),"待核对"])
    require(counts["music"] and counts["zh"]==18 and counts["fonts"],"missing asset groups")
    files=[source/"data/credits.json",source/"data/i18n/PokeAPI-LICENSE.md",
           *sorted((source/"addons/webrtc_native").glob("LICENSE.*")),
           source/"assets/fonts/AiproNotoSansSC-OFL.txt",ROOT/"server/public/vendor/pako-LICENSE.txt"]
    with (destination/"references.csv").open("w",encoding="utf-8-sig",newline="") as stream:
        out=csv.writer(stream)
        out.writerow(["仓库现有依据","SHA256","核查范围"])
        for path in files:
            out.writerow([path.relative_to(ROOT),file_sha(path),"片尾来源线索" if path.suffix==".json" else "仅核对相应组件及版本"])
    print("Web",file_sha(pack),sum(counts.values()),"logical assets")
    for kind,count in sorted(counts.items()):print(GROUPS[kind],count)

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pack",type=Path)
    parser.add_argument("destination",type=Path)
    args=parser.parse_args()
    inventory(args.pack,args.destination)
