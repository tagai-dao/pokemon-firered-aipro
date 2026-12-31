#!/usr/bin/env python3
"""Package a local offline walkthrough. Copy actual captures byte-for-byte."""
from __future__ import annotations
import argparse
import csv
import hashlib
import json
import re
from pathlib import Path
import shutil

ROOT = Path(__file__).resolve().parents[2]
DEST = ROOT/'docs/coast/story'
GROUPS = {
    "八座道馆": {
        "gym": "深灰道馆", "cerulean_gym": "华蓝道馆", "vermilion_gym": "枯叶道馆",
        "celadon_gym": "玉虹道馆", "fuchsia_gym":"浅红道馆", "saffron_gym":"金黄道馆",
        "cinnabar_gym":"红莲道馆", "viridian_gym":"常青道馆"
    },
    "城镇与遗迹": {
        "mtmoon":"月见山入口", "mtmoon_moonlight":"月见山 · 月光林",
        "ss_anne_b1f":"圣安奴号 · 下层船舱", "digletts_cave":"地鼠洞穴",
        "rock_tunnel":"岩山隧道", "rocket_hideout_b1f":"火箭队基地",
        "lavender_tower_in":"宝可梦塔 · 入口", "tower_6f":"宝可梦塔 · 六楼",
        "silph_co":"西尔佛公司", "silph_10f":"西尔佛公司 · 十楼", "saffron_dojo":"格斗道场",
        "safari_inside":"狩猎地带", "power_plant":"无人发电厂", "seafoam":"双子岛 · 东洞",
        "cinnabar_volcano":"红莲火山", "victory_road":"冠军之路 · 一层", "victory_road_2f":"冠军之路 · 二层"
    },
    "四天王与联盟": {
        "e4_lorelei":"科拿 · 双子岛冰湖","e4_bruno":"希巴 · 岩山隧道地下",
        "e4_agatha":"菊子 · 宝可梦塔顶层","e4_lance":"阿渡 · 狩猎地带",
        "indigo_plateau":"石英高原","league":"联盟大厅","league_arena":"冠军赛场"
    }
}

# Source pairs can be different revisions or a reversible isolation of a
# layer. The labels intentionally distinguish the two kinds of comparison.
PAIRS = [
    ("grass", "草丛里的绿毛虫", "静止草叶", "脚边让开",
     "原先的草叶会盖住小体型伙伴。修正受力坐标后，只推开伙伴周围的草叶。",
     "grass2/Caterpie-static", "grass2/Caterpie"),
    ("skin", "蹲下和伙伴打招呼", "调整前", "调整后",
     "同一场景的抚摸动作。手背、膝盖与脸颊的亮部保留肤色，头发和尾巴的摆动略有差异。",
     "friendsWeb/take-0161", "love15/take-0161"),
    ("canopy", "花影庭的回传", "树冠挡住镜头", "看得见回传",
     "两次抛接球都取自出手后第 33 帧。镜头后移时，只让过近的枝叶与构件让出视线。远处的树、池面和绣球仍在场。",
     "love14/take-0383", "love15/take-0383"),
    ("kit", "小驱的旅行装备", "挂点未匹配", "重新适配",
     "同一件旅装。小驱的背包使用单独的骨骼命名，行卷与水壶在转身、步行和跑动时都跟随包体。",
     "gearOrig7/chase180", "verify15/gear/chase180"),
    ("entrance", "大型对手登场", "原始首帧", "修正首帧",
     "同一场大岩蛇遭遇战的第一帧。镜头在第一次绘制前根据身体范围拉开，也为上下黑边预留空间。",
     "fly2/Onix-01", "baseline15/Onix-01"),
    ("plume", "空中登场的大比鸟", "头冠触及黑边", "保留起飞空间",
     "大比鸟能在相机取景后、画面显示前离地。相机在绘制前重新测量它的轮廓，给头冠和两侧飞羽留出空间。两次测试的振翅相位有差别。",
     "arrive10/Pidgeot-01","kanto15-1/Pidgeot-01"),
    ("depth", "大食花离镜头有多近", "早期取景", "按轮廓取景",
     "调试时发现，高度不足以代表长叶离镜头的距离。新镜头计算叶片、藤蔓和身体轮廓在画面中的位置，避开电影黑边。",
     "lensTry1/Victreebel-01","kanto15-61/Victreebel-01"),
    ("duel", "坂木的眼神", "调整前", "调整后",
     "新人训练家与常青道馆馆主的对战开场。检查模型的朝向、眼睛、面部受光和手里的精灵球。",
     "cardsWeb2/giovanni_gym", "cardsWebFinal/giovanni_gym"),
    ("touch", "第一次交手", "调整前", "调整后",
     "新手教学同一采样时刻。近身动作将模型重心沿出击方向送出，保留碰撞体和招式判定。",
     "close1/contact-0023", "close2/contact-0023"),
    ("door", "战后回到研究所", "旧窗景", "修正后",
     "从门边向内看。曾经覆盖整个镜头的天空现在只在窗框外可见，楼梯和地面的投影都保留下来。",
     "windowFinal/door-before", "windowFinal/door"),
    ("return", "收起腕表继续赶路", "地图已变，画面停留", "画面跟随地图",
     "从枯叶港打开腕表，再去 21 号水道。原先小地图已经更新，身后仍是定潮楼。修正 Web 背景取样后，骑乘和海面能正常出现。",
     "tiles6/Dragonite", "verify15/harbour/Dragonite"),
    ("flight", "飞越暗礁", "调整前", "调整后",
     "转向时，水域的通行边界曾把镜头推到骑手背后。现在镜头按可见礁石的高度避让，人物和翅膀仍留在画里。",
     "activityFinal/take-0098", "activity15/take-0098"),
    ("ship", "圣安奴号的舷窗", "隐藏装饰", "船舱全景",
     "在相同机位开关船舱装饰。对照圆窗、墙裙、铜条、舷侧木板和门牌，楼梯和通路保持原位。",
     "voyage2/ssa_b1f_in-plain", "voyage2/ssa_b1f_in"),
    ("vault", "月见山的穹顶", "隐藏顶岩", "顶岩可见",
     "对话时镜头降到人物肩高。远处的岩壁与洞顶衔接，填补顶部原有的黑色空隙。",
     "vault1/mtmoon-Vault-hidden", "vault1/mtmoon"),
    ("ice", "冰面保留层次", "调整前", "调整后",
     "同一 Web 入口的冰面从大片亮白恢复到浅蓝色。亮部留给边缘、霜花和冰晶。",
     "zonesWebA/seafoam", "ice1/seafoam"),
    ("arch","走到月洞门下","门体挡住镜头","镜头看透前景",
     "保持相同的过门机位。旧 Web 版把镜头前的门柱绘制成实心，挡住整屏。现在镜头穿过门体时只淡化挡住人的前景，门影还在。",
     "verify12/gallery/web/frames/moon_gate","verify15/gallery/web/frames/moon_gate"),
    ("academy","常青市的白墙","调整前","调整后",
     "观察常青市门廊、台阶和帽檐。Web 版按时段降低日间直射光，阴影里仍能看出木构的细节。",
     "dayGrade12/academy-00","day15/academy-00"),
    ("cape","风橘小站的日光","调整前","调整后",
     "在听澜岬同一处取景，比较车棚、树荫和草地。人物与草叶有待机动画，两张照片的动作略有不同。",
     "dayGrade12/citrus_bar-00","day15/citrus_bar-00")
]


def check(condition, message):
    if not condition:
        raise ValueError(message)


def build(staging: Path, source: Path, out: Path, later: bool, wider: str=""):
    out.mkdir(parents=True,exist_ok=True)
    records = []
    def frame(src, name):
        data=src.read_bytes()
        check(data[:4] == b'RIFF' and data[8:12] == b'WEBP' and len(data)>2400,str(src))
        digest=hashlib.sha256(data).hexdigest()
        file=out/(name+'.webp')
        shutil.copyfile(src,file)
        check(hashlib.sha256(file.read_bytes()).hexdigest()==digest, name)
        return digest
    checkpoints=json.loads((source/'rooms.json').read_text())
    items={row['id']:row for row in checkpoints}
    check(len(items)==len(checkpoints)==sum(map(len,GROUPS.values()))==32,"32 unique checkpoints required")
    plateau="indigo_plateau"
    if wider:
        check(re.fullmatch("[A-Za-z][A-Za-z0-9_-]*",wider),"invalid camera pass")
        extra=staging/wider
        log=extra.with_suffix(".log").read_text()
        original=source.with_suffix(".log").read_text()
        signature=r"^SOURCE_PCK ([0-9a-f]{64})$"
        check("OFFSCREEN_OK story_views" in log and "failures=0" in log and "TEMPORARY SCRIPT" not in log and
              re.search(signature,log,re.M)[1]==re.search(signature,original,re.M)[1],"field zoom")
        zoom=re.search(r"^FIELD_ZOOM indigo_plateau from=0\.0 to=([0-9.]+) at=.+ steps=(\d+)$",log,re.M)
        check(zoom and abs(float(zoom[1])-int(zoom[2])*.58)<.001,"invalid camera step")
        ticks=int(zoom[2])
        shot,=json.loads((extra/"rooms.json").read_text())
        default=items[plateau]
        check(all(default[key]==shot[key] for key in ("id","room","path","body")),"different scene at the plateau")
        check(default["actor_bounds"][3]>700 and shot["actor_bounds"][3]<676,"field zoom did not clear the bottom edge")
        items[plateau]=shot
    for group,mapping in GROUPS.items():
        for code,name in mapping.items():
            row=items[code]
            check(row.get("body") and row.get("actor_pixels",0)>256,code+" missing player")
            bounds=row["actor_bounds"]
            check(0<=bounds[0]<bounds[2]<1280 and 0<=bounds[1]<bounds[3]<720,code+" player clipped")
            selected=extra if wider and code==plateau else source
            digest=frame(selected/(code+".webp"),code)
            hidden=frame(selected/(code+"-actor-hidden.webp"),code+"-actor-hidden")
            check(hidden!=digest,code+" actor unchanged")
            records.append(dict(id=code,title=name,group=group,room=row['room'],path=row["path"],
                                actor=row['actor_pixels'],bounds=bounds,draws=row['draws'],sha256=digest,hidden=hidden))
    pairs=list(PAIRS)
    pairs.insert(2,("saddle", "首次飞行的快龙", "旧分包", "修正后",
                    "从独立测试档直接飞上 21 号水路，不先去图鉴。旧分包错过了飞行骨骼的绑定时机。右图中快龙的翼、尾、鞍具和骑手已经装配在一起。",
                    "fieldStudio15/harbour/Dragonite", "fieldStudio16/harbour/Dragonite"))
    if later:
        pairs.insert(4,("stream","水枪的出水点","调整前","调整后",
                        "同一战斗的水箭龟对风速狗。水柱从下颚附近出发，前端跟随实际弹道，碰撞后再由落点溅起水花。",
                        "aquaRange/take-0179","water15/take-0179"))
    if wider:
        pairs.append(("plateau","石英高原的取景","入场机位",f"拉远 {ticks} 格",
                    f"在石英高原的拱门前，用游戏镜头拉远 {ticks} 格。留意鞋底下方的空间和路边灯柱。主线图册选用拉远后的机位。",
                    wider+"/indigo_plateau-arrival",wider+"/indigo_plateau"))
    comparisons=[]
    for key,title,old,new,description,a,b in pairs:
        before=frame(staging/(a+'.webp'),key+'-a')
        after=frame(staging/(b+'.webp'),key+'-b')
        check(before!=after,key+" identical pair")
        comparisons.append(dict(id=key,title=title,left=old,right=new,caption=description,a=before,b=after))
    with (out/'checkpoints.csv').open('w',encoding='utf-8-sig',newline='') as f:
        writer=csv.writer(f)
        writer.writerow(['节点','地点','分组','房间','场景','主角可逆变化像素','轮廓边界','场景绘制调用','原图 SHA256','隐藏主角 SHA256'])
        writer.writerows(row.values() for row in records)
    payload=dict(rooms=records,pairs=comparisons)
    (out/'atlas.js').write_text('window.storyAtlas='+json.dumps(payload,ensure_ascii=False,separators=(',',':'))+';\n')
    print(len(records),'in-game moments;',min(r['actor'] for r in records),'min actor pixels;',len(pairs),'comparisons')


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("staging",type=Path)
    p.add_argument("--rooms",default="journey15")
    p.add_argument("--out",type=Path,default=DEST)
    p.add_argument("--with-jet",action="store_true")
    p.add_argument("--wider",default="",help="A paired field zoom pass at Indigo Plateau")
    opt=p.parse_args()
    build(opt.staging,opt.staging/opt.rooms,opt.out,opt.with_jet,opt.wider)
