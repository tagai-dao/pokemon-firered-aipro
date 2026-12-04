"""Package the current local Godot export and its active startup packs."""
import re
import runpy
import shutil
from pathlib import Path

server = Path(__file__).resolve().parent
web = server.parent / "web"
runpy.run_path(str(server / "prepare-local.py"))["prepare"]()
page = (web / "index.html").read_text()
pack_dir = re.search(r"import\('\./(local-packs/[0-9a-f]+)/start\.js'\)", page)
if not pack_dir:
    raise RuntimeError("Active startup pack missing from index.html")

output = web / "dist"
output.mkdir(exist_ok=True)
for asset in web.glob("index.*"):
    shutil.copy2(asset, output / asset.name)
packs = Path(pack_dir.group(1))
shutil.copytree(web / packs, output / packs, dirs_exist_ok=True)
