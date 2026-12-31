#!/bin/zsh
# Open the project's real boot scene. No preview party, flags or checkpoints.
set -eu
cd -- "${0:A:h}"
export PATH="/opt/homebrew/bin:/usr/local/bin:/Applications/Godot.app/Contents/MacOS:$PATH"
engine=$(command -v godot || command -v Godot || true)
if [[ -z "$engine" ]]; then
    print -u2 '本机需要 Godot 4.7 才能打开正式游戏。'
    exit 1
fi
if (( $# )); then
    if (( $# != 1 )) || [[ "$1" != --check ]]; then
        print -u2 '双击启动正式游戏，或用 --check 在后台核对入口、场景模型和腕表。'
        exit 2
    fi
    # This path must never fall through to an editor, the game window or
    # an existing profile. It reads the local import cache as installed.
    exec python3 -I - "$engine" <<'PY'
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

with tempfile.TemporaryDirectory(prefix="aipro-native-") as tmp:
    work=Path(tmp).resolve()
    receipt=work/"models.json"
    env=dict(os.environ, HOME=str(work), CFFIXED_USER_HOME=str(work),
             XDG_DATA_HOME=str(work/"data"), XDG_CONFIG_HOME=str(work/"config"))
    args=[sys.argv[1], "--headless", "--audio-driver", "Dummy", "--path", "project",
          "--script", "../verification/local_imports.gd", "--quit-after", "900",
          "--", str(receipt), "--no-analytics", "--sound-test"]
    check=subprocess.run(args, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    if check.returncode or not receipt.is_file() or "ERROR:" in check.stdout:
        print(check.stdout, file=sys.stderr)
        sys.exit(1)
    proof=json.loads(receipt.read_text())
    if proof["failures"] or proof["wrist"]!=151 or len(proof["scenes"])!=176:
        sys.exit("本机资源未通过检查。")
    print("本机正式入口检查通过　176 个场景模型　151 种腕表伙伴　"+proof["main"])
PY
fi
if [[ ! -f project/.godot/global_script_class_cache.cfg || ! -d project/.godot/imported ]]; then
    "$engine" --headless --path project --editor --import
fi
print '正式游戏 · 进入存档页后可选择「简体中文」、已有存档或新旅程'
print '方向键移动　Shift 跑步　S 确认　A 返回　Enter 菜单　按住右键转动视角　滚轮缩放'
print '徒步时 I 打开腕表　M 旅记　U 旅装　C 花影庭　R 潮汐接力　V 切换中文向导　P 合影'
exec "$engine" --path project -- --no-analytics
