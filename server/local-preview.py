#!/usr/bin/env python3
"""Build and serve the existing Godot Web Local preset for OhMyGame."""

import argparse
import html
import os
import shutil
import subprocess
import sys
import tempfile
import threading
from http import HTTPStatus
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit


ROOT = Path(__file__).resolve().parents[1]
DIST = ROOT / "dist"
WEB_FILES = ("index.html", "index.js", "index.wasm", "index.pck")


def has_web_build():
    return all((DIST / name).is_file() for name in WEB_FILES)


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


def build():
    executable = godot_path()
    # Godot rewrites import metadata. Keep the source project untouched.
    with tempfile.TemporaryDirectory(prefix="godot-preview-") as directory:
        staging = Path(directory)
        project = staging / "project"
        output = staging / "output"
        source = ROOT / "project"
        # Reuse imported assets in an isolated APFS clone on the development Mac.
        # Godot still scans and imports changed resources before exporting.
        if sys.platform == "darwin" and (source / ".godot/imported").is_dir():
            subprocess.run(["/bin/cp", "-cR", str(source), str(project)], check=True)
        else:
            shutil.copytree(source, project, ignore=shutil.ignore_patterns(".godot"))
        output.mkdir()
        command = [executable, "--headless", "--path", str(project)]
        subprocess.run([*command, "--import"], check=True)
        subprocess.run([*command, "--export-release", "Web Local", str(output / "index.html")], check=True)
        if not all((output / name).is_file() for name in WEB_FILES):
            raise RuntimeError("Godot Web 导出不完整，请检查导出日志和模板。")
        # Publish the entry point after its dependencies.
        DIST.mkdir(exist_ok=True)
        for file in output.iterdir():
            if file.name != "index.html" and file.is_file():
                shutil.copy2(file, DIST / file.name)
        entry = (output / "index.html").read_text()
        start = "engine.startGame({"
        if entry.count(start) != 1 or entry.count("}).then(() => {") != 1:
            raise RuntimeError("无法识别 Godot Web 入口，请检查导出模板。")
        entry = entry.replace('<script src="index.js">', '<script src="native-studio.js"></script><script src="index.js">')
        entry = entry.replace(start, "window.prepareNativeStudioGame().then(() => engine.startGame({")
        entry = entry.replace("}).then(() => {", "})).then(() => {")
        shutil.copy2(ROOT / "server/public/native-studio.js", DIST / "native-studio.js")
        (DIST / "index.html").write_text(entry)


def serve():
    host = os.environ.get("HOST", "127.0.0.1")
    port = int(os.environ.get("PORT", "8770"))
    build_error = ""

    def prepare():
        nonlocal build_error
        try:
            build()
        except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
            build_error = str(error)
            print(build_error, flush=True)

    class PreviewHandler(SimpleHTTPRequestHandler):
        def __init__(self, *args):
            super().__init__(*args, directory=DIST)

        def send_head(self):
            if has_web_build() or urlsplit(self.path).path not in ("/", "/index.html"):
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
        if not has_web_build():
            threading.Thread(target=prepare, daemon=True).start()
        server.serve_forever()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--build", action="store_true")
    args = parser.parse_args()
    if args.build:
        try:
            build()
        except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
            parser.exit(1, f"{error}\n")
    else:
        serve()


if __name__ == "__main__":
    main()
