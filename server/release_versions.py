"""Check the actual Godot version and each local publishing surface, offline."""
import gzip
import json
import mmap
import re
import runpy
from pathlib import Path


def engine_version(data):
    read_pack = runpy.run_path(str(Path(__file__).with_name("split-web-pack.py")))["read_pack"]
    _, base, entries = read_pack(data)
    for name, offset, length, *_ in entries:
        if name.rstrip(b"\0") != b"project.binary":
            continue
        settings = data[base + offset:base + offset + length]
        # Godot 4 binary project setting: length-prefixed UTF-8 string Variant.
        _, found, tail = settings.partition(b"application/config/version")
        if found and int.from_bytes(tail[4:8], "little") == 4:
            size = int.from_bytes(tail[8:12], "little")
            if 1 <= size <= 64:
                return tail[12:12 + size].decode("utf-8")
    raise RuntimeError("Godot 启动包缺少 application/config/version")


def check_versions(root, studio, web):
    def field(file, pattern):
        match = re.search(pattern, file.read_text(), re.MULTILINE)
        if not match:
            raise RuntimeError(f"{file} 缺少版本号")
        return match[1]

    expected = field(root / "project/project.godot", r'^config/version="(\d+\.\d+\.\d+)"')
    def check(location, value):
        if value != expected:
            raise RuntimeError(f"{location} 版本 {value} 与项目 {expected} 不一致，请重新导出")

    check("场景", json.loads((root / "tagclaw-scenes.json").read_text())["version"])
    check("Web 服务", field(root / "server/wrangler.toml", r'^ASSET_PREFIX = "v([0-9.]+)"'))
    if studio.name.startswith("dist-streamed-"):
        check("发布目录", studio.name.removeprefix("dist-streamed-"))
    for folder in [studio, web, root / "server/static" / ("v" + expected)]:
        check(folder.name, field(folder / "index.html", r'window\.aiproVersion = "([0-9.]+)"'))
    check("分包清单", json.loads((studio / "streaming-report.json").read_text())["version"])
    with (web / "index.pck").open("rb") as file, mmap.mmap(file.fileno(), 0, access=mmap.ACCESS_READ) as data:
        check("Web Godot", engine_version(data))
    html = (studio / "index.html").read_text()
    initial, _ = json.JSONDecoder().raw_decode(html.partition("window.aiproBuildPayload=")[2])
    boot = bytearray()
    for part in initial[1]["parts"]:
        if not re.fullmatch(r"chunks/[a-f0-9]{64}\.bin", part["url"]) or part["offset"] != len(boot):
            raise RuntimeError("Studio 启动分包路径或偏移无效")
        data = (studio / part["url"]).read_bytes()
        boot.extend(gzip.decompress(data) if part["gzip"] else data)
    check("Studio Godot", engine_version(boot))
    return expected
