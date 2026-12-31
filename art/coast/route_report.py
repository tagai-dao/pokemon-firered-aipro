"""Reconcile earlier native and WebGL checks with the final local release."""
from collections import Counter
import csv
import re
import shutil
from verify import SCENES, successful_marker
from verify_packs import file_sha, require

LABELS = {
    "scripts":"资源和脚本加载", "endurance":"长途飞行姿势", "gallop":"陆行坐骑步态",
    "physics":"接力赛物理", "faces":"伙伴表情", "arm":"旅装、腕表与向导",
    "hands":"靠近与抚摸", "interrupt":"中途取消互动", "cape":"听澜岬步行与收集",
    "wild":"手册的野外落点", "wild-gl":"野外落点抽查", "board-ride":"从手册开始骑乘",
    "rider":"坐骑与合影", "rider-gl":"乘龙合影", "book":"旅行手册和赛事",
    "town-map":"主线地图", "town-map-gl":"英文地图", "layout":"五种画面比例",
    "atlas":"立体沙盘", "atlas-gl":"沙盘操作抽查", "title":"返回标题",
    "stone":"地表与山石", "stone-gl":"道路与岩石抽查", "beacon":"灯塔与港口",
    "beacon-gl":"灯塔与港口复测", "doors":"建筑入口", "rooms":"真新镇室内",
    "story":"初始伙伴与主线", "blocks":"原野区、商店和塔楼往返", "cavern":"洞窟",
    "workshops":"玉虹百工的十八间店铺", "directory":"店铺目录与出入",
    "services":"治疗中心和友好商店", "pilot":"夜间引航", "juice-gl":"果汁车和奖励照片",
    "pilot-gl":"日间引航", "wayside":"沿途建筑", "road-doors":"沿途建筑的门",
    "lagoon":"岛屿和浅滩", "lagoon-gl":"水道复测", "metro":"城市街区",
    "relay":"潮汐接力", "relay-gl":"英文接力赛", "garden":"花影庭互动",
    "garden-gl":"英文庭院", "garden-lens":"庭院的伙伴取景", "court":"庭院移动和抛接球",
    "views":"旅行照片"
}

def regression(d, out, sha):
    require(LABELS.keys()==SCENES.keys(),"Update the coverage table when adding or removing a test")
    records=[]
    counts=Counter()
    for name,(script,flags,token,engine) in SCENES.items():
        if name=="garden-lens":
            folder=d/"garden15"
        elif engine in ("dummy","native"):
            folder=d/"logic15"/name
        elif name in ("rider-gl","book","blocks","directory","juice-gl"):
            folder=d/"back15"/name
        elif (d/"routes15"/(name+".log")).exists():
            folder=d/"routes15"/name
        elif name in ("atlas-gl","stone-gl"):
            folder=d/"back1"/name
        elif name in ("faces","arm","hands","interrupt","cape","wild","wild-gl","board-ride","rider",
                      "town-map","town-map-gl","layout","atlas","title"):
            folder=d/"finaltests"/name
        else:
            folder=d/"back2"/name
        log=folder.with_suffix(".log")
        text=log.read_text(errors="replace")
        require(not re.search(r"^(?:SCRIPT ERROR|ERROR:|SHADER ERROR|FAIL |FATAL|TEMPORARY SCRIPT |.*ObjectDB instances .*leaked|.*in use at exit)",text,re.M),
                "Failure in "+name)
        markers=[s for s in text.splitlines() if s.startswith(token)]
        require(len(markers)==1, "Unexpected completion marker for "+name)
        last=markers[0]
        require(successful_marker(last,token),"No successful completion for "+name)
        if engine in ("dummy","native"):
            if engine=="native":
                require(name=="title" and all("NATIVE_TITLE_STATE "+page in text for page in ("front","title","slots"))
                        and "BOOK OK original slot picker" in text and "BOOK OK no writes" in text,"Native hand-off")
            phase="最终工程"
            mode="Godot 无窗口逻辑"
        elif folder.parent.name=="finaltests":
            phase="前期"
            mode="本机兼容渲染" if engine=="gl_compatibility" else "本机 Forward+"
            require(("OpenGL API" if engine=="gl_compatibility" else "Forward+") in text,name+" rendering method")
        else:
            mode="WebGL 2"
            phase="最终整包" if folder.parent.name in ("back15","routes15") or name=="garden-lens" else "前期"
            require("OFFSCREEN_OK "+script+" " in text and "WebGL 2.0" in text,name+" browser output")
            if phase=="最终整包":
                require("SOURCE_PCK "+sha in text,name+" tested on different package")
        if name=="garden-lens":
            require("views=4832 clipped=0 returns=151" in last,"Court framing")
        require("/Users/" not in last and "/tmp/" not in last,"Private output")
        records.append([LABELS[name],name,phase,mode,script+".gd",flags,last,file_sha(log)])
        counts[phase]+=1
    with (out/"regression.csv").open("w",encoding="utf-8-sig",newline="") as f:
        writer=csv.writer(f)
        writer.writerow(["检查内容","用例","测量阶段","运行环境","检查脚本","运行选项","结果","日志 SHA-256"])
        writer.writerows(records)
    return dict(counts)


def verify_results(out,release):
    """Recheck the installed case list independently of the scratch logs."""
    path=out/"regression.csv"
    require(file_sha(path)==release["regressionSha256"],"Route table changed")
    with path.open(encoding="utf-8-sig",newline="") as f:
        rows=list(csv.reader(f))[1:]
    require(len(rows)==len(SCENES)==48 and rows==release["routeCases"],"Route table content")
    totals=Counter()
    for row,(name,(script,flags,token,engine)) in zip(rows,SCENES.items(),strict=True):
        label,case,phase,mode,runner,settings,marker,digest=row
        require([label,case,runner,settings]==[LABELS[name],name,script+".gd",flags],
                "Unexpected route "+case)
        require(successful_marker(marker,token) and re.fullmatch("[0-9a-f]{64}",digest),
                "Route receipt "+case)
        if engine in ("dummy","native"):
            require(phase=="最终工程" and mode=="Godot 无窗口逻辑","Logic test "+name)
        elif phase=="最终整包":
            require(mode=="WebGL 2","Web test "+name)
        else:
            require(phase=="前期" and mode in ("本机兼容渲染","本机 Forward+","WebGL 2"),"Test source "+name)
        totals[phase]+=1
    require(dict(totals)==release["regression"],"Regression group totals")
    return len(rows)


SEQUENCES = [
    ("风橘小站","back15/juice-gl", "png", [
        ("approach","走近果汁车"),("menu","选择口味"),("flow","按下压榨杆"),("served2","取走桃花冰")]),
    ("枯叶港引航","activity15","webp",[
        ("take-0278","灯塔亮起"),("take-0334","靠近定潮楼"),("take-0387","找到铜望远镜"),("take-0436","寻找进港船只")]),
    ("玉虹百工","back15/directory","png",[
        ("catalogue","查阅店铺"),("door_10","抵达店门"),("in_shop","进入店铺"),("at_table","走近工作台")]),
    ("水上合影","back15/rider-gl","png",[
        ("Lapras-compose","取景"),("Lapras-wave","挥手"),("export-0-rider0","留影")]),
    ("腕表和地图","verify15/harbour","webp",[
        ("watch","抬腕查看队伍"),("garden","进入花影庭"),("map","打开城镇地图"),("relief","展开立体沙盘")]),
    ("潮汐接力","verify15","webp",[
        ("harbour/regatta","选择伙伴"),("harbour/race","陆上起跑"),("relay/leg-skimmer","水面竞速"),("relay/leg-kite_wings","展翼滑翔")])
]

def trips(d,out):
    albums=[]
    hashes=set()
    for i,(label,folder,ext,shots) in enumerate(SEQUENCES):
        items=[]
        for j,(source,caption) in enumerate(shots):
            src=d/folder/(source+"."+ext)
            dest=out/f"trip-{i}-{j}.{ext}"
            shutil.copyfile(src,dest)
            digest=file_sha(dest)
            require(file_sha(src)==digest and digest not in hashes,"Invalid capture "+str(src))
            hashes.add(digest)
            items.append({"file":dest.name,"label":caption,"sha256":digest})
        albums.append({"title":label,"shots":items})
    return albums
