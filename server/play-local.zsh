#!/bin/zsh -f
# Local builds only. Reuse a server only when it serves this copy of the game.
set -euo pipefail
cd -- "${0:A:h:h}"
mode="${1:-}"
case "$mode" in
    web)
        label='Web 整包'
        folder=web
        port=8770
        compare=(index.html index.js)
        large=(index.wasm index.pck)
        ;;
    studio)
        label='Studio 分包'
        folder=dist-preview
        port=8771
        compare=(index.html index.js native-studio.js mobile-pack.js game-loader.js streaming-report.json)
        large=()
        [[ -d "$folder/chunks" ]] || { print -u2 '本机缺少 Studio 分包目录。'; exit 1; }
        ;;
    *) print -u2 '请选择 web 或 studio。'; exit 2 ;;
esac
shift
if (( $# == 0 )); then
    check_only=0
elif (( $# == 1 )) && [[ "$1" == --check ]]; then
    check_only=1
else
    print -u2 '请双击启动文件，或使用 --check 静默检查本机构建。'
    exit 2
fi
for item in "${compare[@]}" "${large[@]}"; do
    [[ -s "$folder/$item" ]] || { print -u2 "$label 缺少 $folder/$item。"; exit 1; }
done

# Keep the existing origin for saves. The previous root URL and its
# unversioned scripts may still be fresh in the browser's HTTP cache.
base_url="http://127.0.0.1:$port/play/"
curl_flags=(-q --noproxy '*' --fail --silent --max-time 3)
local_game_matches() {
    local item length
    for item in "${compare[@]}"; do
        curl "${curl_flags[@]}" "$base_url$item" | cmp -s "$folder/$item" - || return 1
    done
    for item in "${large[@]}"; do
        length=$(curl "${curl_flags[@]}" --head "$base_url$item" |
            awk 'tolower($1)=="content-length:" {print int($2)}') || return 1
        [[ "$length" == $(stat -f %z "$folder/$item") ]] || return 1
    done
    return 0
}
start_local_game() {
    if (( check_only )); then
        print "已检查 $label 的本机入口和加载文件  $base_url"
    else
        print "$label  $base_url"
        open "$base_url"
    fi
}
if local_game_matches; then
    start_local_game
    exit 0
fi
# The trap belongs only to our own loopback server, never an existing one.
python3 -B server/local-preview.py --play "$mode" &
local_game_pid=$!
trap 'kill "$local_game_pid" 2>/dev/null || true' EXIT
for attempt in {1..45}; do
    kill -0 "$local_game_pid" 2>/dev/null || break
    if local_game_matches; then
        start_local_game
        if (( ! check_only )); then
            print '试玩时请保留这个终端窗口。按 Control+C 停止本机服务。'
            wait "$local_game_pid"
        fi
        exit 0
    fi
    sleep .12
done
print -u2 "无法验证 $label。请先保存进度并关闭旧试玩窗口，检查端口 $port 和 $folder 目录后重试。"
exit 1
