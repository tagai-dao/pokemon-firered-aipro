"""Make a self-contained, offline copy of the concept album with original PNGs.
Usage: python3 art/coast/gallery.py /path/to/Album.html
"""
import base64
import re
import sys
from pathlib import Path

def export(output: Path) -> None:
    source = Path(__file__).resolve().parent / "concepts"
    page = (source / "index.html").read_text()
    files = re.findall(r"^ \['([a-z]+)',", page, flags=re.MULTILINE)
    if not files:
        raise ValueError("gallery list empty")
    # A standalone catalogue is portable. Keep each PNG lossless, and use its
    # real filename when saving it back to disk from the gallery.
    import json
    urls = {name: "data:image/png;base64," + base64.b64encode((source / (name + ".png")).read_bytes()).decode("ascii") for name in files}
    page = page.replace("const book=", "const urls=" + json.dumps(urls) + ";\nconst book=")
    page = page.replace("const url=id+'.png'", "const url=urls[id]")
    page = page.replace("""<a href="'+url+'">""", """<a download="'+id+'.png" href="'+url+'">""")
    page = page.replace('点击放大可查看原图','点击保存全尺寸 PNG 原图')
    page = page.replace('<a href="prompts.json">查看设计描述　↗</a>', '<span>离线图录</span>')
    output.parent.mkdir(parents=True, exist_ok=True)
    with output.open("x") as f:
        f.write(page)
    print(output, len(files), "illustrations")

if __name__ == "__main__":
    export(Path(sys.argv[1]))
