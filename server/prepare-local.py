"""Prepare the Web Local export for the editor preview and the loopback launcher."""
import hashlib
import json
from pathlib import Path
import re
import runpy
import tempfile

ROOT = Path(__file__).resolve().parents[1]
WEB = ROOT / "web"
SPLITTER = ROOT / "server/split-web-pack.py"
LOADER = ROOT / "server/public/game-loader.js"

START_FUNCTION = """
async function startLocalGame(options) {
    if (new URLSearchParams(location.search).has('full')) return engine.startGame(options);
    let packs;
    try {
        ({default: packs} = await import('./LOCAL_MODULE'));
    } catch (error) {
        console.warn('Local startup packs unavailable, opening full game.', error);
        return engine.startGame(options);
    }
    try {
        await window.aiproStartLocalGame(engine, options, packs);
    } catch (error) {
        const retry = new URL(location.href);
        retry.searchParams.set('full', '1');
        const link = document.createElement('a');
        link.href = retry.href;
        link.textContent = '使用完整包重试 / Retry with full game';
        link.style.cssText = 'position:fixed;bottom:10%;left:10%;z-index:20;color:white';
        document.body.appendChild(link);
        throw error;
    }
}
"""


def prepare():
    bridge = WEB / "index.draw.js"
    draw_script = (ROOT / "server/public/game-draw.js").read_bytes()
    if not bridge.exists() or bridge.read_bytes() != draw_script:
        bridge.write_bytes(draw_script)
    pack = WEB / "index.pck"
    stat = pack.stat()
    signature = hashlib.sha256(f"{stat.st_size}:{stat.st_mtime_ns}".encode())
    for source in (SPLITTER, SPLITTER.with_name("coast-regions.json"), LOADER, Path(__file__)):
        signature.update(source.read_bytes())
    cache = WEB / "local-packs"
    target = cache / signature.hexdigest()[:16]
    module = target / "start.js"
    page = WEB / "index.html"
    html = page.read_text()
    marker = "// AIPRO local startup"
    if marker not in html and html.count("engine.startGame({") != 1:
        raise ValueError("Unrecognized Godot export template")

    if not module.exists():
        cache.mkdir(exist_ok=True)
        with tempfile.TemporaryDirectory(dir=cache) as temp:
            stage = Path(temp) / "packs"
            stage.mkdir()
            runpy.run_path(str(SPLITTER))["split"](pack, stage, local=True, native=True)
            dependencies = json.loads((stage / "native-dependencies.json").read_text())
            packs = {}
            for path in sorted(stage.glob("index-*.pck")):
                key = path.stem[len("index-"):]
                packs[key] = {"size": path.stat().st_size,
                              "localUrl": (target / path.name).relative_to(WEB).as_posix()}
                if key in dependencies:
                    packs[key]["requires"] = dependencies[key]
            (stage / "start.js").write_text(LOADER.read_text() + "\nexport default " + json.dumps(packs) + ";\n")
            try:
                stage.rename(target)
            except OSError:
                if not module.exists():
                    raise

    relative = module.relative_to(WEB).as_posix()
    if marker in html:
        html = re.sub(r"import\('\./local-packs/[a-f0-9]+/start\.js'\)",
                      f"import('./{relative}')", html)
    else:
        html = html.replace("engine.startGame({", "startLocalGame({")
        html = html.replace("const GODOT_THREADS_ENABLED", marker + "\n" +
                            START_FUNCTION.replace("LOCAL_MODULE", relative) +
                            "\nconst GODOT_THREADS_ENABLED")
    if 'src="index.draw.js"' not in html:
        html = html.replace("</head>", '<script src="index.draw.js"></script></head>')
    if page.read_text() != html:
        with tempfile.NamedTemporaryFile(mode="w", dir=WEB, delete=False) as tmp:
            tmp.write(html)
        Path(tmp.name).chmod(page.stat().st_mode & 0o777)
        Path(tmp.name).replace(page)


if __name__ == "__main__":
    prepare()
