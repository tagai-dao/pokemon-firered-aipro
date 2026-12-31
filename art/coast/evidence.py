#!/usr/bin/env python3
"""Collect frame evidence from a main-game verification run. No inspection
camera may count towards game-camera passes. Never copy personal save data."""
import argparse
import csv
import hashlib
import json
import re
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PROJECT = ROOT / "project"
ASSETS = PROJECT / "assets/coast"
HERE = ROOT / "docs/coast/live"
UNITS = ["", "风帆玩具屋", "玫瑰咖啡", "丁香花房", "常春藤裁缝铺", "橡树焙房", "霓虹游戏厅", "树果面包房", "雪松书屋",
         "晴日球社", "翡翠茶寮", "珍珠照相馆", "弦月乐器行", "花蜜点心铺", "琥珀礼舍", "糖果工坊", "兰花手作", "橄榄披萨", "枫染织坊"]
PLACES = {
    "Arcanine": "３号道路 · 陆上骑乘", "Dragonite": "２１号水路 · 飞行", "Lapras": "１９号水路 · 冲浪",
    "bedroom": "真新镇 · 卧室", "player_house": "真新镇 · 家中", "rival_house": "真新镇 · 邻家", "lab": "真新镇 · 研究所",
    "pallet_town": "真新镇", "vc_center_in": "常青市 · 中心", "vc_mart_in": "常青市 · 商店", "viridian_city": "常青市",
    "pewter_city": "深灰市", "cerulean_city": "华蓝市", "saffron_city": "金黄市", "vermilion_city": "枯叶市",
    "vermilion_pilot": "枯叶市 · 灯塔引航", "celadon_city": "玉虹市", "lavender_town": "紫苑镇", "fc_safari_in": "原野区 · 接待处",
    "safari_zone": "原野区", "indigo_plateau": "石英高原", "cinnabar_island": "红莲岛", "route_21_flight": "２１号水路 · 飞行",
    "cape_summit": "听澜岬 · 山顶", "windward_cape": "听澜岬", "butterfly_path": "听澜岬 · 花径",
    "garden": "腕表 · 花影庭", "garden_pond": "花影庭 · 水池", "town_map": "地图 · 立体沙盘",
    "wrist": "腕表 · 同行伙伴", "regatta_select": "潮汐接力 · 出发",
    "wrist_red": "腕表 · 赤红", "wrist_green": "腕表 · 小绿", "wrist_chase": "腕表 · 小驱", "wrist_elaine": "腕表 · 小步",
}
TITLES = {
    "academy": "训练家学堂", "ajisai": "绣球花丛", "ajisai_near": "近景绣球花", "andone": "街角木灯", "apricot": "杏色店面",
    "arena": "道馆", "atlas_junk": "沙盘帆船", "atlas_world": "立体城镇地图", "bedroll": "背包行卷", "bench": "长椅",
    "canteen": "随身水壶", "citrus_bar": "山海果汁车", "clinic": "伙伴中心", "coast_rail": "滨海护栏", "courier": "自行车",
    "course_barrier": "赛道障碍", "course_buoy": "赛道浮标", "crane": "鹤楼", "dawnmarket": "朝市", "emporium": "百货大楼",
    "flight_feathers": "飞羽", "gallery": "研究所内厅", "garden_ball": "绣球", "garden_koi": "池中锦鲤", "garden_pavilion": "花影庭",
    "grocer": "市集货架", "guild": "街边会馆", "guildhall": "会馆", "harbour_beacon": "定潮楼 · 港口灯塔",
    "herbarium": "邻家内室", "herbmarket": "药市", "islet_bastion": "岛岸岩壁", "islet_glow": "浅滩光斑", "islet_limestone": "岛礁石灰岩",
    "islet_reef": "岛礁", "islet_rill": "岛上溪流", "islet_shoal": "浅滩", "islet_spray": "岸边浪花", "kite_wings": "滑翔风筝翼",
    "lab_board": "研究所标牌", "letterbox": "信箱", "lintel_indigo": "靛蓝门额", "lintel_jade": "青玉门额",
    "lintel_plum": "梅色门额", "lintel_red": "朱红门额", "listening_pavilion": "听澜亭", "lodging": "家中客厅",
    "loft": "楼上卧室", "loggia": "回廊楼", "meridian": "研究所铜拱", "moon_bridge": "月桥", "moon_gate": "月洞门",
    "museum": "博物馆", "observatory": "大木研究所", "observatory_porch": "研究所门廊", "orchard": "鲜果摊",
    "oriole": "海上帆舟", "outer_junk": "远海帆船", "outer_keep": "远岛城楼", "outer_pines": "远岛松林", "outer_town": "远岛城镇",
    "pagoda": "灵骨塔", "park_hall": "原野接待大厅", "pier": "栈道", "pilot_junk": "引航 · 帆船", "pilot_packet": "引航 · 客轮",
    "pilot_station": "引航台", "pilot_tug": "引航 · 拖船", "posthouse": "驿站", "qing": "主角家", "qing_porch": "主角家门廊",
    "rail": "木栏", "ranger": "护林站", "regatta_flag": "接力赛旗", "rest_pavilion": "伙伴中心内景",
    "row_book": "书店街楼", "row_court": "转角街楼", "row_jade": "花房街楼", "row_rose": "咖啡街楼", "row_twin": "双开间街楼",
    "row_wheat": "面包房街楼", "saddle_land": "陆行鞍垫", "saddle_sea": "水上鞍垫", "saddle_sky": "飞行鞍垫",
    "sea_cavern": "海蚀洞", "seal_station": "集印台", "shop_dais": "百工展台", "shop_hall": "工坊内厅",
    "shop_pavilion": "友好商店内厅", "signal_tower": "赛道信号塔", "skimmer": "水面滑板", "skylark": "海鸟",
    "skywatch": "观景台", "sleeve_chase": "小驱袖口", "sleeve_elaine": "小步袖口", "sleeve_green": "小绿袖口",
    "sleeve_red": "赤红袖口", "song": "邻家宅院", "song_porch": "邻家门廊", "tangerines": "柑橘筐", "teahouse": "友好商店",
    "tidewatch": "潮汐腕表", "town_board": "城镇告示牌", "twilightmarket": "暮市", "underpass": "地下通道入口", "vestibule": "门厅",
    "watchgate": "城门", "windgate": "赛道风门", "wine_cask": "木桶",
}
FAMILIES = {"butterfly": "蝴蝶", "elm": "榆树", "fir": "松树", "lane": "街巷店面", "camellia": "山茶",
            "basalt": "玄武岩", "beachpea": "海滨花丛", "chalk": "白垩岩", "windpalm": "海岛棕榈"}


def label(key):
    if key in TITLES:
        return TITLES[key]
    family, number = key.rsplit("_", 1)
    if family in ["curio", "exhibit"]:
        return UNITS[int(number)] + (" · 手作" if family == "curio" else " · 陈列")
    if family in ["elm", "fir"]:
        return FAMILIES[family] + " · " + ["近景", "中景", "远景"][int(number)]
    return FAMILIES[family] + " " + str(int(number) + 1).zfill(2)


def place(code):
    if code in PLACES:
        return PLACES[code]
    if code.startswith("route_"):
        return code.split("_")[1] + (" 号水路" if code == "route_21" else " 号道路")
    if code.startswith("regatta_"):
        return "潮汐接力 · " + code.split("_")[1] + " 米"
    if re.fullmatch(r"b\d\d_1f_in", code):
        return "玉虹市 · " + UNITS[int(code[1:3])]
    raise KeyError(code)


def group(k, loc):
    if k.startswith(("sleeve_", "saddle_")) or k in ["bedroll", "canteen", "tidewatch"]:
        return "行装与骑乘"
    if k.startswith(("exhibit_", "curio_", "shop_")):
        return "市集与工坊"
    if k in ["garden_ball", "garden_koi", "garden_pavilion", "atlas_world", "atlas_junk"] or loc.startswith("regatta_"):
        return "腕表活动"
    if k.startswith(("butterfly_", "elm_", "fir_", "ajisai", "camellia_", "chalk_")) or k in ["skylark", "flight_feathers"]:
        return "花木与生灵"
    if k.startswith(("outer_", "islet_", "pilot_", "beachpea_", "windpalm_", "basalt_")) or loc in ["windward_cape", "route_21"] or k in ["harbour_beacon", "sea_cavern"]:
        return "山海与港口"
    if loc in ["bedroom", "player_house", "lab", "rival_house", "vc_center_in", "vc_mart_in", "fc_safari_in"]:
        return "室内"
    return "街区与建筑"


def metadata(inputs):
    entries = {}
    for path in inputs:
        source = Path(path).resolve()
        trace = source.with_suffix(".log")
        if trace.is_file():
            lines = trace.read_text(errors="replace")
            if re.search(r"^(?:SCRIPT ERROR|ERROR:|SHADER ERROR|FAIL )", lines, re.M) or not re.search(r"^COMPLETE .*failures=0$", lines, re.M):
                raise ValueError(f"{source.name} failed, cannot use it as proof")
        for key, view in json.loads((source / "evidence.json").read_text())["rendered"].items():
            file = ASSETS / f"{key}.glb"
            if not file.is_file() or file.parent != ASSETS:
                raise ValueError(key)
            if view["pixels"] < 68 or not (view["src"].startswith("res://assets/coast/" + key + ".glb::") or
                view["src"].startswith("copy:" + key + "_")):
                raise ValueError((key, view))
            row = {**view, "reference": str(source / key)}
            entries.setdefault(key, []).append(row)
    return entries


def digest(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()


def import_entry(glb):
    ref = glb.with_suffix(".glb.import").read_text()
    mesh = PROJECT / re.search(r'^path="res://([^"]+\.scn)"', ref, re.M)[1]
    hashfile = mesh.with_suffix(".md5").read_text()
    if not mesh.is_file() or hashlib.md5(glb.read_bytes()).hexdigest() != re.search(r'source_md5="([a-f0-9]+)"', hashfile)[1]:
        raise ValueError("Stale import for " + glb.name)
    return {"sha256": digest(glb), "bytes": glb.stat().st_size, "imported": mesh.relative_to(PROJECT).as_posix()}


def install_pair(dest, key, sample):
    view = dict(sample)
    base = view.pop("reference")
    for suffix in ["", "-hidden"]:
        src = Path(base + suffix + ".webp")
        if src.read_bytes()[8:12] != b"WEBP":
            raise ValueError(str(src))
        shutil.copyfile(src, dest / (key + suffix + ".webp"))
    if digest(dest / (key + ".webp")) == digest(dest / (key + "-hidden.webp")):
        raise ValueError("Unchanged image " + key)
    view["site"] = place(view["place"])
    return view


def rank(row):
    # The optional second pass explores alternative angles for crops and
    # foreground obstructions. It never substitutes for a gameplay shot.
    return row["kind"] == "game", bool(row.get("survey")), row["pixels"]


def inspection(samples,game):
    """Add only supplemental photos of objects that appear small in play."""
    if game["pixels"]>=16000:
        return None
    candidates=(r for r in samples if r["kind"]=="inspection" and r["pixels"]>game["pixels"]*1.33)
    return max(candidates,default=None,key=rank)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("inputs", type=Path, nargs="+")
    p.add_argument("--out", type=Path, default=HERE)
    target=p.add_mutually_exclusive_group()
    target.add_argument("--web",action="store_true",help="Write a camera set in web/ from released Web data")
    target.add_argument("--studio",action="store_true",help="Write a camera set in studio/ from streamed sessions")
    p.add_argument("--targets", type=Path, help="Export landmark references for player_views.gd instead")
    opts = p.parse_args()
    entries = metadata(opts.inputs)
    if opts.targets:
        opts.targets.write_text(json.dumps({k: max(rows, key=rank) for k, rows in entries.items()}, indent=1))
        return
    files = sorted(ASSETS.glob("*.glb"))
    if len(files) != 176:
        raise ValueError("Check source inventory")
    out = opts.out.resolve()
    if opts.web or opts.studio:
        out=out/("studio" if opts.studio else "web")
        for sample in opts.inputs:
            log=sample.resolve().with_suffix(".log").read_text()
            if opts.studio and ("STUDIO_WORLD_MOUNTED" not in log or "STUDIO_MOUNT " not in log):
                raise ValueError(f"Expected a streamed run for {sample.name}")
            if "OFFSCREEN_OK " not in log or "TEMPORARY SCRIPT " in log:
                raise ValueError(f"Expected a packaged Web run for {sample.name}")
    frames = out / "frames"
    frames.mkdir(parents=True, exist_ok=True)
    records = []
    for file in files:
        k = file.stem
        winning = max(entries[k], key=rank)
        if winning["kind"] != "game":
            raise ValueError("Missing normal-camera pair for " + k)
        view = install_pair(frames, k, winning)
        record = {**import_entry(file), "id": k, "name": label(k), "category": group(k, view["place"]), "view": view}
        alt = inspection(entries[k],view)
        if alt:
            record["detail"] = install_pair(frames, k + "-detail", alt)
        records.append(record)
    slot="studioModels" if opts.studio else ("webModels" if opts.web else "liveModels")
    (out / "catalog.js").write_text(f"window.{slot} = " + json.dumps(records, ensure_ascii=False, indent=1) + ";\n")
    with (out / "models.csv").open("w", encoding="utf-8-sig", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(["模型", "游戏位置", "地点代码", "分类", "文件名", "视口", "可逆变化像素", "屏幕范围 x1 y1 x2 y2",
                         "节点", "渲染资源", "镜头位置", "角色位置", "显示", "隐藏", "GLB SHA256", "字节", "Godot 导入"])
        for r in records:
            v = r["view"]
            k = r["id"]
            writer.writerow([r["name"], v["site"], v["place"], r["category"], k + ".glb", f'{v["width"]} × {v["height"]}',
                            v["pixels"], " ".join(map(str, v["bounds"])), v["node"], v["src"], v["eye"],
                            v.get("pose", {}).get("actor", ""), f"frames/{k}.webp", f"frames/{k}-hidden.webp", r["sha256"],
                            r["bytes"], r["imported"]])
    print(f"GAME_VIEWS={len(records)} EXTRA_VIEWS={sum('detail' in r for r in records)}")


if __name__ == "__main__":
    main()
