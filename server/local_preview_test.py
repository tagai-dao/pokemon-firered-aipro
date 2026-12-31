import gzip
import importlib.util
import json
import runpy
import tempfile
from pathlib import Path
import unittest
from unittest.mock import MagicMock, patch

spec = importlib.util.spec_from_file_location('local_preview', Path(__file__).with_name('local-preview.py'))
preview = importlib.util.module_from_spec(spec)
spec.loader.exec_module(preview)


class PreviewStartupTest(unittest.TestCase):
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


if __name__ == '__main__':
    unittest.main()
