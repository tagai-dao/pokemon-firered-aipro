#!/usr/bin/env python3
"""Build and serve the existing Godot Web Local preset for OhMyGame."""

import argparse
import hashlib
import html
import json
import os
import re
import runpy
import shutil
import subprocess
import tempfile
import threading
import time
from functools import partial
from http import HTTPStatus
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit


ROOT = Path(__file__).resolve().parents[1]
DIST = ROOT / "dist-preview"
WEB_FILES = ("index.html", "index.js", "index.wasm", "index.pck")


def has_web_build():
    return (
        (DIST / "index.html").is_file()
        and (DIST / "index.js").is_file()
        and ((DIST / "chunks").is_dir() or all((DIST / name).is_file() for name in WEB_FILES))
    )


def godot_path():
    configured = os.environ.get("GODOT")
    if configured:
        return configured
    executable = shutil.which("godot")
    if executable:
        return executable
    for location in (Path("/Applications"), Path.home() / "Applications"):
        candidate = location / "Godot.app/Contents/MacOS/Godot"
        if candidate.is_file():
            return str(candidate)
    raise RuntimeError("找不到 Godot。请安装 Godot 4.7.1 及同版本的 Web 导出模板，或设置 GODOT 指向可执行文件。")


def _latest_source_mtime():
    latest = 0.0
    for rel in (
        "server/export-web.py",
        "server/bake-web.gd",
        "server/coast-regions.json",
        "server/mobile-audio-build.mjs",
        "server/web-engine.mjs",
        "server/public/vendor/pako-inflate-1.0.11.js",
        "server/split-web-pack.py",
        "server/prepare-native.mjs",
        "server/public/game-loader.js",
        "server/public/moments.js",
        "server/public/native-studio.js",
        "server/public/mobile-pack.js",
    ):
        path = ROOT / rel
        if path.is_file():
            latest = max(latest, path.stat().st_mtime)
    project = ROOT / "project"
    for dirpath, dirnames, filenames in os.walk(project):
        dirnames[:] = [d for d in dirnames if d not in (".godot", "marketing", "new 3d assets")]
        for name in filenames:
            try:
                latest = max(latest, os.stat(os.path.join(dirpath, name)).st_mtime)
            except OSError:
                pass
    return latest


def is_streamed_build_fresh():
    report = DIST / "streaming-report.json"
    if not (report.is_file() and (DIST / "index.html").is_file() and (DIST / "chunks").is_dir()):
        return False
    return report.stat().st_mtime >= _latest_source_mtime()


def build(force=False):
    if not force and is_streamed_build_fresh():
        print(f"{DIST.name}/ 流式构建已是最新，跳过重复导出。", flush=True)
        return
    executable = godot_path()
    # Godot rewrites import metadata. Keep the source project untouched.
    DIST.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".godot-preview-", dir=DIST.parent) as directory:
        staging = Path(directory)
        project = staging / "project"
        output = staging / "output"
        snapshot_ns = time.time_ns()
        source = ROOT / "project"
        # Keep foliage sidecars, import quality and pack boundaries in step
        # with the full local export, including on subsequent preview rebuilds.
        exporter = runpy.run_path(str(ROOT / "server/export-web.py"))
        exporter["stage_project"](source, project)
        output.mkdir()
        command = [executable, "--headless", "--path", str(project)]
        exporter["import_web_project"](command)
        exporter["run_godot"]([*command, "--export-release", "Web Local", str(output / "index.html")])
        if not all((output / name).is_file() for name in WEB_FILES):
            raise RuntimeError("Godot Web 导出不完整，请检查导出日志和模板。")
        runpy.run_path(str(ROOT / "server/split-web-pack.py"))["compact_web"](output)
        exporter["install_standalone_query"](output / "index.html")
        streamed = staging / "streamed"
        subprocess.run(
            ["node", str(ROOT / "server/prepare-native.mjs"), str(output), str(streamed)],
            check=True,
        )
        # Edits made while Godot exports belong to the next preview.
        if DIST == ROOT / "dist-preview":
            report = streamed / "streaming-report.json"
            os.utime(report, ns=(report.stat().st_atime_ns, snapshot_ns))
        previous = staging / "previous"
        if DIST.exists():
            DIST.rename(previous)
        try:
            streamed.rename(DIST)
        except OSError:
            if previous.exists():
                previous.rename(DIST)
            raise


class LocalGameHandler(SimpleHTTPRequestHandler):
    """Keep the save origin, but bypass older, heuristically cached startup URLs."""

    def translate_path(self, path):
        if path.startswith("/play/"):
            path = path[len("/play"):]
        return super().translate_path(path)

    def send_head(self):
        self.asset_tag = None
        url = urlsplit(self.path)
        if url.path in ("/", "/index.html", "/play"):
            self.send_response(HTTPStatus.FOUND)
            self.send_header("Location", "./play/" + ("?" + url.query if url.query else ""))
            self.send_header("Cache-Control", "no-cache")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return None

        # Content-addressed chunks can stay cached. Named files (including
        # the engine and full PCK) must be revalidated as a set on upgrades.
        if not re.fullmatch(r"/(?:play/)?chunks/[a-f0-9]{64}\.bin", url.path):
            path = Path(self.translate_path(self.path))
            if url.path == "/play/":
                path = path / "index.html"
            try:
                info = path.stat()
            except OSError:
                return super().send_head()
            # Last-Modified only resolves whole seconds. Two exports can
            # replace the same path within one second or copy an old mtime.
            self.asset_tag = f'W/"{info.st_ino:x}-{info.st_size:x}-{info.st_mtime_ns:x}-{info.st_ctime_ns:x}"'
            del self.headers["If-Modified-Since"]
            if self.headers.get("If-None-Match") == self.asset_tag:
                self.send_response(HTTPStatus.NOT_MODIFIED)
                self.end_headers()
                return None
        return super().send_head()

    def end_headers(self):
        if getattr(self, "asset_tag", None):
            self.send_header("ETag", self.asset_tag)
            self.send_header("Cache-Control", "no-cache")
        super().end_headers()


def serve_local(mode):
    # The desktop launchers must never initiate an export or expose the
    # project directory. Use the same ports as previous releases for IDBFS.
    folder, port = (ROOT / "dist-preview", 8771) if mode == "studio" else (ROOT / "web", 8770)
    if not (folder / "index.html").is_file():
        raise FileNotFoundError(folder / "index.html")
    handler = partial(LocalGameHandler, directory=folder)
    with ThreadingHTTPServer(("127.0.0.1", port), handler) as server:
        print(f"http://127.0.0.1:{port}/play/", flush=True)
        server.serve_forever()


def serve():
    host = os.environ.get("HOST", "127.0.0.1")
    port = int(os.environ.get("PORT", "8770"))
    build_error = ""

    def prepare():
        nonlocal build_error
        try:
            build()
        except (OSError, RuntimeError, ValueError, subprocess.CalledProcessError) as error:
            build_error = str(error)
            print(build_error, flush=True)

    class PreviewHandler(LocalGameHandler):
        def __init__(self, *args):
            super().__init__(*args, directory=DIST)

        def send_head(self):
            entry = urlsplit(self.path).path in ("/", "/index.html", "/play", "/play/", "/play/index.html")
            if not entry or has_web_build():
                return super().send_head()

            if build_error:
                status = HTTPStatus.INTERNAL_SERVER_ERROR
                refresh = ""
                message = f"Web 导出失败。{build_error}"
            else:
                status = HTTPStatus.OK
                refresh = '<meta http-equiv="refresh" content="3">'
                message = "正在导出 Godot 网页版。完成后会自动进入游戏。"
            body = (
                '<!doctype html><html lang="zh-CN"><meta charset="utf-8">'
                '<meta name="viewport" content="width=device-width, initial-scale=1">'
                f'{refresh}<title>游戏预览</title><p>{html.escape(message)}</p></html>'
            ).encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(body)
            return None

    with ThreadingHTTPServer((host, port), PreviewHandler) as server:
        if not is_streamed_build_fresh():
            threading.Thread(target=prepare, daemon=True).start()
        server.serve_forever()


def verify_release():
    # A publisher may still be reading dist. Never replace it during a build.
    config = json.loads((ROOT / "tagclawgame.json").read_text())
    name = config.get("nativeRelease", {}).get("directory")
    if not name:
        return False
    if not isinstance(name, str) or not re.fullmatch(r"dist(?:-[a-zA-Z0-9][a-zA-Z0-9._-]{0,95})?", name):
        raise RuntimeError("发布目录配置无效")
    source = ROOT / name
    if source.is_symlink() or not source.is_dir() or source == DIST:
        raise RuntimeError(f"发布目录无效：{name}")
    dest = ROOT / "dist"
    def files(folder):
        result = set()
        for item in folder.rglob("*"):
            if item.is_symlink():
                raise RuntimeError(f"发布包不能使用符号链接：{item}")
            if item.is_file():
                result.add(item.relative_to(folder))
        return result
    paths = files(source)
    check = runpy.run_path(str(Path(__file__).with_name("release_versions.py")))["check_versions"]
    version = check(ROOT, source, ROOT / "web")
    if dest.is_symlink():
        raise RuntimeError("dist 不能使用符号链接")
    if not dest.exists():
        shutil.copytree(source, dest)
    if paths != files(dest):
        raise RuntimeError(f"dist 与 {name} 文件列表不同，请在发布结束后同步版本。")
    refs = set(re.findall(r"chunks/[0-9a-f]{64}\.bin", (source / "index.html").read_text()))
    if not refs or refs != {str(p) for p in paths if p.parent == Path("chunks")}:
        raise RuntimeError("发布分包清单不完整")
    for path in paths:
        data = (dest / path).read_bytes()
        if data != (source / path).read_bytes() or (
            str(path) in refs and hashlib.sha256(data).hexdigest() != path.stem
        ):
            raise RuntimeError(f"发布文件校验失败：{path}")
    print(f"发布包 {name} v{version} 校验通过，{len(paths)} 个文件，{len(refs)} 个分包。")
    return True


def main():
    global DIST
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--build", action="store_true")
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--preview-build", action="store_true")
    parser.add_argument("--play", choices=("studio", "web"), help="Serve an existing local build on its usual port")
    args = parser.parse_args()
    if args.play:
        if args.build or args.preview_build or args.force:
            parser.error("--play cannot be combined with build options")
        try:
            serve_local(args.play)
        except KeyboardInterrupt:
            pass
        except OSError as error:
            parser.exit(1, f"无法启动本机试玩。{error}\n")
    elif args.build or args.preview_build:
        try:
            if args.build:
                if verify_release():
                    return
                DIST = ROOT / "dist"
            build(force=args.force)
        except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
            parser.exit(1, f"{error}\n")
    else:
        serve()


if __name__ == "__main__":
    main()
