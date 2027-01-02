import contextlib
import gzip
import struct
import hashlib
import importlib.util
import io
import json
import os
import runpy
import sys
import tempfile
from http.client import HTTPResponse
from pathlib import Path
import unittest
from unittest.mock import MagicMock, patch

spec = importlib.util.spec_from_file_location('local_preview', Path(__file__).with_name('local-preview.py'))
preview = importlib.util.module_from_spec(spec)
spec.loader.exec_module(preview)


class LocalCacheTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        (self.root / "index.html").write_bytes(b"game")

    def request(self, path, method="GET", headers=""):
        # Run the real GET/HEAD handler without opening a listening socket.
        raw = f"{method} {path} HTTP/1.0\r\n{headers}\r\n".encode()
        connection = MagicMock()
        connection.makefile.return_value = io.BytesIO(raw)
        response = io.BytesIO()
        connection.sendall.side_effect = response.write
        with patch.object(preview.LocalGameHandler, "log_message"):
            preview.LocalGameHandler(connection, ("127.0.0.1", 1234), None, directory=self.root)
        connection.makefile.return_value = io.BytesIO(response.getvalue())
        result = HTTPResponse(connection, method=method)
        result.begin()
        return result

    def test_preserve_preview_and_save_origin(self):
        for path in ("/", "/play", "/index.html"):
            redirect = self.request(path + "?preview=surf")
            self.assertEqual(redirect.status, 302)
            self.assertEqual(redirect.getheader("Location"), "./play/?preview=surf")
        document = self.request("/play/?preview=surf")
        self.assertEqual(document.read(), b"game")
        self.assertEqual(document.getheader("Cache-Control"), "no-cache")

    def test_changed_scripts_and_full_pack_replace_cached_bytes(self):
        for name in ("index.js", "mobile-pack.js", "game-loader.js", "index.wasm", "index.pck"):
            asset = self.root / name
            asset.write_bytes(b"old")
            initial = self.request("/play/" + name)
            self.assertEqual(initial.read(), b"old")
            tag = initial.getheader("ETag")
            headers = (f"If-None-Match: {tag}\r\n"
                       f"If-Modified-Since: {initial.getheader('Last-Modified')}\r\n")
            cached = self.request("/play/" + name, headers=headers)
            self.assertEqual(cached.status, 304)
            self.assertEqual(cached.read(), b"")
            self.assertEqual(cached.getheader("ETag"), tag)
            updated = self.root / "replacement"
            updated.write_bytes(b"new")
            timestamp = asset.stat().st_mtime_ns
            os.utime(updated, ns=(timestamp, timestamp))
            updated.replace(asset)
            fresh = self.request("/play/" + name, headers=headers)
            self.assertEqual(fresh.status, 200)
            self.assertEqual(fresh.read(), b"new")
            self.assertNotEqual(fresh.getheader("ETag"), tag)
            self.assertEqual(fresh.getheader("Cache-Control"), "no-cache")

    def test_local_checks_use_head_and_hashed_chunks_remain_cacheable(self):
        (self.root / "index.pck").write_bytes(b"pack")
        check = self.request("/play/index.pck", method="HEAD")
        self.assertEqual(check.getheader("Content-Length"), "4")
        self.assertEqual(check.read(), b"")
        chunk = "chunks/" + "a" * 64 + ".bin"
        (self.root / "chunks").mkdir()
        (self.root / chunk).write_bytes(b"test")
        resource = self.request("/play/" + chunk)
        self.assertEqual(resource.read(), b"test")
        self.assertNotIn(resource.getheader("Cache-Control"), ("no-cache", "no-store"))


class PreviewStartupTest(unittest.TestCase):
    def test_godot_errors_with_zero_exit_do_not_replace_a_working_preview(self):
        exporter = runpy.run_path(str(Path(__file__).with_name("export-web.py")))
        log = io.StringIO()
        with tempfile.TemporaryDirectory() as temp, contextlib.redirect_stdout(log):
            folder = Path(temp)
            previous = folder / "dist-preview/index.html"
            previous.parent.mkdir()
            previous.write_text("working game")
            command = [sys.executable, "-c", 'import sys; print("ERROR: cannot read image", file=sys.stderr)']
            with patch.object(preview, "DIST", previous.parent), \
                 patch.object(preview, "godot_path", return_value="godot"), \
                 patch.object(preview.runpy, "run_path", return_value={
                     "stage_project": MagicMock(), "import_web_project": MagicMock(),
                     "run_godot": lambda _: exporter["run_godot"](command)}), \
                 self.assertRaisesRegex(RuntimeError, "cannot read image"):
                preview.build(force=True)
            self.assertEqual(previous.read_text(), "working game")
            self.assertIn("ERROR: cannot read image", log.getvalue())
            self.assertEqual(list(folder.iterdir()), [previous.parent])

    def test_streamed_foliage_preserves_both_densities_and_region_keys(self):
        write = runpy.run_path(str(Path(__file__).with_name("export-web.py")))["write_foliage"]
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            (root / "data").mkdir()
            cards = [[i, i / 7.0, "fern"] for i in range(4000)]
            for folder, data in (("zone_foliage", cards), ("mobile_foliage", cards[::5])):
                resource = write(root, folder, "route_1.json", data)
                self.assertEqual(resource, f"res://data/{folder}/route_1.bin")
                packed = (root / resource[6:]).read_bytes()
                self.assertEqual(json.loads(gzip.decompress(packed)), data)
                self.assertLess(len(packed), len(gzip.decompress(packed)))

    def test_single_pack_installs_query_hook_once_and_keeps_loader(self):
        install = runpy.run_path(str(Path(__file__).with_name("export-web.py")))["install_standalone_query"]
        with tempfile.TemporaryDirectory() as temp:
            html = Path(temp) / "index.html"
            html.write_text('<script>const GODOT_CONFIG = {"args":[]};</script>')
            install(html)
            first = html.read_text()
            install(html)
            self.assertEqual(first, html.read_text())
            self.assertEqual(first.count("window.aiproPreviewParam = key =>"), 1)
            self.assertIn('typeof window.aiproPreviewParam !== "function"', first)
            self.assertIn('const GODOT_CONFIG = {"args":[]}', first)
            html.write_text("<html>Unknown template</html>")
            with self.assertRaises(ValueError):
                install(html)

    def test_preview_uses_web_quality_and_keeps_originals(self):
        stage = runpy.run_path(str(Path(__file__).with_name("export-web.py")))["stage_project"]
        with tempfile.TemporaryDirectory() as temp:
            source = Path(temp) / "project"
            output = Path(temp) / "staged"
            (source / "data/maps").mkdir(parents=True)
            coast = source / "assets/coast"
            coast.mkdir(parents=True)
            (source / "export_presets.cfg").write_text("[preset.0]\n")
            data = {"foliage_cards": list(range(15))}
            (source / "data/maps/trail.json").write_text(json.dumps(data))
            meta = "compress/mode=0\ncompress/lossy_quality=0.7\n"
            for name in ("folio.png", "swells.png", "clinic_Paint.jpg", "clinic_Relief.jpg"):
                (coast / (name + ".import")).write_text(meta)
            stage(source, output)
            folder = output / "assets/coast"
            self.assertEqual(json.loads((output / "data/mobile_foliage/trail.json").read_text()), [0,5,10])
            self.assertEqual(json.loads((source / "data/maps/trail.json").read_text()), data)
            self.assertIn("compress/lossy_quality=0.96", (folder / "folio.png.import").read_text())
            self.assertIn("compress/lossy_quality=0.93", (folder / "clinic_Paint.jpg.import").read_text())
            for name in ("swells.png.import","clinic_Relief.jpg.import"):
                self.assertEqual((folder / name).read_text(), meta)
            self.assertEqual((coast / "folio.png.import").read_text(), meta)
            with self.assertRaises(ValueError):
                stage(source, source / "nested")

    def test_export_caps_only_uv_textures_and_collects_static_script_dependencies(self):
        stage = runpy.run_path(str(Path(__file__).with_name("export-web.py")))["stage_project"]
        with tempfile.TemporaryDirectory() as temp:
            source = Path(temp) / "source"
            target = Path(temp) / "build"
            (source / "data/maps").mkdir(parents=True)
            (source / "scripts").mkdir()
            (source / "export_presets.cfg").write_text("[preset.0]\n")
            (source / "scripts/widget.gd").write_text(
                'extends "res://scripts/base.gd"\nconst Art = preload("res://scripts/art.gd")\n'
                'var optional = load("res://scripts/extra.gd")\n')
            limits = [("coast/house_Paint.jpg", 1024), ("coast/leaf_Colour.jpg", 1024),
                      ("coast/house_Relief.jpg", 512), ("models/pallet_kit/cup.png", 1024),
                      ("aipro_3d/lets_go_actor.png", 512), ("ui/icon.png", 0),
                      ("sprites/foliage/trees/v3/oak.png", 512), ("sprites/foliage/sheet.png", 0)]
            for file, _ in limits:
                path = source / "assets" / (file + ".import")
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text('importer="texture"\nprocess/size_limit=0\n')
            stage(source, target)
            for file, cap in limits:
                original = source / "assets" / (file + ".import")
                self.assertIn("size_limit=0", original.read_text())
                self.assertIn("size_limit=" + str(cap), (target / original.relative_to(source)).read_text())
            index = json.loads((target / "data/web_scripts.json").read_text())
            self.assertEqual(index["res://scripts/widget.gd"], ["res://scripts/base.gd", "res://scripts/art.gd"])

    def test_existing_stale_preview_starts_rebuild(self):
        server = MagicMock()
        server.__enter__.return_value = server
        with patch.object(preview, 'has_web_build', return_value=True), \
             patch.object(preview, 'is_streamed_build_fresh', return_value=False), \
             patch.object(preview, 'ThreadingHTTPServer', return_value=server), \
             patch.object(preview.threading, 'Thread') as thread:
            preview.serve()
        thread.assert_called_once()
        thread.return_value.start.assert_called_once()
        server.serve_forever.assert_called_once()


class ReleaseVersionTest(unittest.TestCase):
    def test_release_detects_wrong_engine_and_stale_html_even_if_files_match(self):
        pack = runpy.run_path(str(Path(__file__).with_name("native-split.test.py")))["make_pack"]
        def metadata(version):
            return b"application/config/version" + struct.pack("<III", 16, 4, len(version)) + version
        with tempfile.TemporaryDirectory() as tmp, patch.object(preview, "ROOT", Path(tmp)):
            base = Path(tmp)
            studio = base / "dist-streamed-0.2.26"
            web = base / "web"
            static = base / "server/static/v0.2.26"
            for folder in [studio/"chunks", web, static, base/"project"]:
                folder.mkdir(parents=True)
            (base/"project/project.godot").write_text('config/version="0.2.26"')
            (base/"tagclaw-scenes.json").write_text('{"version":"0.2.26"}')
            (base/"tagclawgame.json").write_text(json.dumps({"nativeRelease":{"directory":studio.name}}))
            (base/"server/wrangler.toml").write_text('ASSET_PREFIX = "v0.2.26"')
            current = 'window.aiproVersion = "0.2.26";'
            for out in [web, static]:
                (out/"index.html").write_text(current)
            pack(web/"index.pck", {"project.binary":metadata(b"0.2.26")})
            (studio/"streaming-report.json").write_text('{"version":"0.2.26"}')
            def boot(version):
                pack(base/"boot.pck", {"project.binary":metadata(version)})
                raw = gzip.compress((base/"boot.pck").read_bytes())
                url = "chunks/" + hashlib.sha256(raw).hexdigest() + ".bin"
                (studio/url).write_bytes(raw)
                manifest = [{}, {"parts":[{"url":url,"offset":0,"gzip":True}]}, {}]
                (studio/"index.html").write_text(current + "window.aiproBuildPayload=" + json.dumps(manifest))
                return studio/url
            old = boot(b"0.2.23")
            with self.assertRaisesRegex(RuntimeError, "Studio Godot"):
                preview.verify_release()
            self.assertFalse((base/"dist").exists())
            old.unlink()
            boot(b"0.2.26")
            self.assertTrue(preview.verify_release())
            for folder in [studio,base/"dist"]:
                entry = folder/"index.html"
                entry.write_text(entry.read_text().replace("0.2.26","0.2.23"))
            with self.assertRaisesRegex(RuntimeError, "不一致"):
                preview.verify_release()


if __name__ == '__main__':
    unittest.main()
