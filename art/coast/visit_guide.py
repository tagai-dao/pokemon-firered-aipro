"""Make each comparison actionable from the story mode rather than the preview menu."""
import csv
import json
from collections import Counter
from pathlib import Path
from verify_packs import ROOT, require, file_sha

HERE=ROOT/"docs/coast/live"

TOWN={
    "ajisai":"在街边找绣球花，前后移动可以观察远景与近景的变化。",
    "ajisai_near":"沿街靠近绣球花，然后再退几步，比较花朵与叶片的细节。",
    "andone":"沿路寻找木制灯座，夜晚更容易看见灯光。",
    "bench":"沿镇内小路走到长椅旁，转向椅背看木条和支架。",
    "courier":"主角家门外停着自行车，转到侧面看车架。",
    "lab_board":"沿街往大木研究所走，先看门外的标牌。",
    "letterbox":"在主角家门口找信箱，靠近后转向正面。",
    "meridian":"走到大木研究所外，抬起视角看门前的铜拱。",
    "observatory":"在镇内找到大木研究所。退到外面看整个屋顶和立面。",
    "observatory_porch":"走近大木研究所，从侧面看入口的檐口和立柱。",
    "pier":"沿岸寻找临水的木栈道，朝水面转动视角。",
    "qing":"新旅程第一晚就能看见主角家。走到门前，再退到小路看全景。",
    "qing_porch":"从主角家的正门出来，回头看檐下的门廊。",
    "rail":"沿着街边木栏移动，靠近后对照栏柱与横梁。",
    "song":"在镇上找邻家的房子，从街上看它和主角家的屋面差别。",
    "song_porch":"走到邻家门前，从侧边观察檐下支架。",
    "town_board":"走到镇内的告示牌旁，转向有字的一面。",
    "vestibule":"在主角家门外转动镜头，透过入口看门厅的木作。",
    "lodging":"从主角家的门口进屋，在一楼看客厅与楼梯。",
    "loft":"回到主角家，沿室内楼梯上楼查看卧室。",
    "herbarium":"进入邻家，在室内查看墙边陈设。",
    "gallery":"进入大木研究所，在大厅里转动视角看研究台。"
}

CAPE={
    "moon_gate":"在真新镇沿东边的小路出镇，穿过写有「听澜岬」的月洞门。",
    "seal_station":"从真新镇向东过月洞门，沿途找集印台。出现互动提示后按 S。",
    "listening_pavilion":"从真新镇向东过月洞门，沿主路翻过山坡，到临海的亭子旁。",
    "citrus_bar":"从真新镇向东过月洞门，沿主路走过听澜亭，到海边的「风橘小站」按 S。",
    "skylark":"从真新镇向东进入听澜岬，走到山顶，转向空中跟着鸟群看。",
    "flight_feathers":"从真新镇向东进入听澜岬，到山顶看鸟群。鸟展开翅膀时更容易分辨飞羽。"
}

CITIES={
    "academy":"在常青市找训练家学堂，站到街道对面看正门和屋面。",
    "apricot":"走到华蓝市的自行车店前，从外面看杏色的门面与屋檐。",
    "clinic":"到常青市伙伴中心门外，站在路边看外墙。进入后还可查看中心内景。",
    "teahouse":"到常青市友好商店门前，先看外墙。进店后可查看货架与柜台。",
    "crane":"在枯叶市找到对战塔，退后抬头看鹤楼的屋顶。港口的定潮楼是另一处建筑。",
    "dawnmarket":"到石英高原的市集，找出售精灵球的店铺，从街上看朝市的门面。",
    "herbmarket":"到石英高原的市集，找树果店，从室外看药市的铺面与屋檐。",
    "twilightmarket":"到石英高原的市集，寻找招式学习器商铺。暮市是这间店的外观名。",
    "grocer":"在常青市集的摊位前，向里看摆着货物的木架。",
    "guild":"走近常青市集的摊亭，退到街道另一边，看会馆的檐廊和棚架。",
    "guildhall":"在深灰市的石屋街区查看会馆，隔街观察建筑正面。",
    "loggia":"在深灰市的石屋街区寻找带回廊的房子。稍微侧转镜头看廊柱。",
    "watchgate":"沿金黄市的道路向北走，接近北门前先看城门和屋脊。",
    "wine_cask":"到常青市的市集，从摊位边走过，把视角压低找木桶。",
    "arena":"在常青市走到道馆外，退到能看见屋檐的位置。进入道馆仍有剧情条件。",
    "orchard":"到常青市的鲜果摊旁，转向摊位正面。",
    "tangerines":"在常青市鲜果摊的台面找成堆的水果，靠近看果皮。",
    "museum":"到深灰市博物馆门前，后退几步看整个立面。",
    "pagoda":"在紫苑镇找到灵骨塔，从街上抬高视角看层层屋檐。",
    "emporium":"在玉虹市百货大楼前，退到街道对面看楼层与入口。",
    "park_hall":"从浅红市进原野区接待处，在柜台前看大厅。进入园区仍按原来的条件。",
    "ranger":"办妥入园手续后，在原野区内寻找护林站。",
    "rest_pavilion":"进入常青市的伙伴中心，在柜台前观察内景。其他城镇也使用这套陈设。",
    "shop_pavilion":"进入常青市的友好商店，在货架和柜台之间观察内景。",
    "skywatch":"沿 25 号道路走到观景台附近，转向建筑一侧。",
    "posthouse":"沿 2 号道路寻找驿站，从路边看入口。",
    "underpass":"沿 5 号道路寻找地下通道的入口，从室外观察。",
}

def visit(key,title,site,place):
    if key in TOWN: return "真新镇",TOWN[key]
    if key in CAPE:return "听澜岬",CAPE[key]
    if key.startswith("butterfly_"):
        return "听澜岬","从真新镇向东过月洞门，沿花径慢走，等蝴蝶飞过花丛。"
    if key.startswith("curio_") or key.startswith("exhibit_"):
        shop=title.split(" · ")[0]
        text="到玉虹市的「"+shop+"」一楼。"
        if key.startswith("curio_"):
            text+="靠近左侧小桌，出现「寻印」提示后按 S 查看手作。"
        else:
            text+="绕着一楼的陈列品看，留意店内墙面和桌面。"
        if shop not in site: text+="图中是另一处摆放同款模型的位置。"
        return "玉虹百工",text
    if key in ("shop_dais","shop_hall"):
        return "玉虹百工","进入玉虹市风帆玩具屋，在一楼查看展台和周围的室内布置。"
    if key in ("harbour_beacon","pilot_station") or key.startswith("pilot_"):
        text="到枯叶港栈道，朝灯塔走。"
        if key=="harbour_beacon":text+="夜里能看见灯光扫过港口。"
        else:text+="靠近塔前左侧的铜望远镜，出现「引航」后按 S。"
        if key in ("pilot_junk","pilot_packet","pilot_tug"):text+="在引航画面里切换目标船。"
        return "枯叶港引航",text
    if key in ("bedroll","canteen"):
        return "随身装备","自由行动时转到训练家背后，先看背包，再走动或跑步观察装备跟随。"
    if key.startswith("sleeve_"):
        look=title.removesuffix("袖口")
        return "随身装备","第一晚结束后，在室外按 I 抬腕，再按 U 试穿"+look+"的旅装。确认后重新抬腕看袖口。"
    if key=="tidewatch":
        return "随身装备","完成真新镇西边树林的夜间剧情。第二天醒来后到室外，按 I 抬腕。"
    if key.startswith("atlas_"):
        return "立体地图","获得城镇地图后，按 I 抬腕，在菜单中选择地图，再按 G 打开立体视图。转动地图看海面与城镇。"
    if key.startswith("garden_"):
        action={"garden_ball":"按 S 抛球，等伙伴把球传回来。","garden_koi":"拖动镜头，朝木台边的水池俯看。","garden_pavilion":"转动镜头看月洞门、回廊和水池。"}
        return "花影庭","室外按 I，左右选能活动的伙伴，再按 C 进入花影庭。"+action[key]
    if key.startswith("saddle_"):
        instructions={
            "saddle_land":"带上风速狗到 3 号道路。让它跟随，靠近后按 W 骑乘。",
            "saddle_sea":"取得浅红市徽章后，带乘龙去 19 号水道。在岸上靠近跟随的乘龙按 W，再走向水面。",
            "saddle_sky":"取得红莲岛徽章后，在陆地靠近跟随的快龙按 W 起飞。飞往 21 号水路看鞍具。"
        }
        return "骑乘",instructions[key]
    if key.startswith("outer_"):
        return "骑乘","取得红莲岛徽章后，在陆地上骑快龙飞往 21 号水路。转向远岛看海景，远景没有登船或传送入口。"
    if place.startswith("regatta_"):
        instruction="室外按 I 抬腕，再按 R 打开潮汐接力。"
        if place=="regatta_select":instruction+="在出发画面看沿途布景。"
        else:instruction+="开始比赛，留意画面中的里程。图中约在 "+place.split("_")[-1]+" 米处。"
        return "潮汐接力",instruction
    if key.startswith("islet_") or key.startswith(("windpalm_","beachpea_")):
        return "岛礁与海岸","取得浅红市徽章后，在 21 号水路骑乘龙靠近岛礁，转向岸边观察"+title.split(" ")[0]+"。"
    if key.startswith("basalt_") or key=="sea_cavern":
        return "岛礁与海岸","抵达红莲岛，在海边转向岩岸看"+title.split(" ")[0]+"。"
    if key in CITIES:return "城镇与道路",CITIES[key]
    if key.startswith("lane_"):
        return "城镇与道路","沿金黄市的街巷步行，看沿街门面。部分橱窗仅供观赏。"
    if key.startswith("row_"):
        return "玉虹百工","沿玉虹市的商店街走，从店外观察相邻立面的窗框、屋檐和门廊。"
    if key.startswith("lintel_"):
        return "城镇与道路","在"+site+"的建筑入口处抬起视角，找门框上方的"+title+"。"
    if key.startswith(("fir_","elm_")):
        return "城镇与道路","到"+site+"路边找成排的"+title.split(" · ")[0]+"，前后走动，观察随距离更换的树冠。"
    if key.startswith(("chalk_","camellia_")):
        return "城镇与道路","沿"+site+"的室外街道寻找"+title.split(" ")[0]+"，转向道路两侧查看。"
    raise ValueError("No location for "+key+" at "+site)

def entries():
    def read(folder):
        with (folder/"models.csv").open(encoding="utf-8-sig",newline="") as f:
            rows=list(csv.reader(f))[1:]
        require(len(rows)==176,"model catalogue length")
        return {Path(r[4]).stem:r for r in rows}
    native,web=read(HERE),read(HERE/"web")
    streamed=read(HERE/"studio") if (HERE/"studio/models.csv").is_file() else {}
    if streamed:
        require(streamed.keys()==native.keys(),"Studio visit list differs")
    require(native.keys()==web.keys() and len(native)==176,"visit lists differ")
    data={}
    records=[]
    for key in native:
        a,b=native[key],web[key]
        require(a[0]==b[0] and a[14]==b[14],"visit source "+key)
        group,note=visit(key,b[0],b[1],b[2])
        data[key]=dict(area=group,text=note,site=b[1])
        records.append([group,b[0],b[4],note,a[1],b[1],"index.html#"+key,"index.html?platform=web#"+key])
        if streamed:
            c=streamed[key]
            require(c[0]==b[0] and c[14]==b[14],"Studio visit source "+key)
            records[-1].extend([c[1],"index.html?platform=studio#"+key])
    return data,records


def write():
    hints,rows=entries()
    with (HERE/"visits.csv").open("w",encoding="utf-8-sig",newline="") as stream:
        writer=csv.writer(stream)
        header=["路线","名称","模型","在正式游戏中查看的方法（默认按键）","本机取景","Web 取景","本机图录","Web 图录"]
        if len(rows[0])==10:header.extend(["Studio 取景","Studio 图录"])
        writer.writerow(header)
        writer.writerows(sorted(rows))
    (HERE/"visits.js").write_text("window.coastVisits="+json.dumps(hints,ensure_ascii=False,separators=(",",":"))+";\n")
    return check()


def check():
    hints,rows=entries()
    payload=(HERE/"visits.js").read_text().strip()
    require(payload.startswith("window.coastVisits=") and payload.endswith(";") and
            json.loads(payload.split("=",1)[1][:-1])==hints,"unmatched directions")
    with (HERE/"visits.csv").open(encoding="utf-8-sig",newline="") as f:
        require(list(csv.reader(f))[1:]==sorted(rows),"visit file")
    return dict(groups=dict(Counter(r[0] for r in rows)),count=len(rows),table=file_sha(HERE/"visits.csv"))


if __name__=="__main__":
    print(write())
