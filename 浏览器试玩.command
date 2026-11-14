#!/bin/zsh
set -eu
cd -- "${0:A:h}"
address="http://127.0.0.1:8770/"
if [[ ! -f web/index.html ]]; then
    print -u2 '尚无 Web 构建。请先导出 Web Local。'
    exit 1
fi
if curl -fsSI --max-time 2 "${address}index.wasm" >/dev/null 2>&1; then
    open "$address"
    exit 0
fi
python3 -m http.server 8770 --bind 127.0.0.1 --directory web &
server_pid=$!
trap 'kill "$server_pid" 2>/dev/null || true' EXIT
for attempt in {1..30}; do
    if curl -fsSI --max-time 1 "${address}index.wasm" >/dev/null 2>&1; then
        open "$address"
        wait "$server_pid"
        exit 0
    fi
    kill -0 "$server_pid" 2>/dev/null || break
    sleep .1
done
print -u2 '无法启动本地试玩服务器（端口 8770）。'
exit 1
