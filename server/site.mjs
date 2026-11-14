export const home = version => `<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Pokémon FireRed AIPRO</title><script type="module" src="/site.js"></script></head>
<body data-game-path="/game/${version}/index.html">
<p id="status" role="status">正在启动 Pokémon FireRed AIPRO…</p>
<a href="/game/${version}/index.html">返回游戏标题画面</a>
</body></html>`;

export const script = `
const gamePath = document.body.dataset.gamePath;
const code = new URLSearchParams(location.hash.slice(1)).get('code');
if (!code) {
    location.replace(gamePath);
} else {
    history.replaceState(null, '', '/');
    document.getElementById('status').textContent = '正在验证登录…';
    try {
        const res = await fetch('/auth/finish', {method:'POST', headers:{'Content-Type':'application/json'}, body:JSON.stringify({code})});
        if (!res.ok) throw Error('Login verification failed');
        const {action} = await res.json();
        location.replace(gamePath + '#' + new URLSearchParams({play: action ?? ''}));
    } catch {
        document.getElementById('status').textContent = '登录验证未完成，请返回游戏标题画面重试。';
    }
}
`;

export const gameLogin = `
const action = new URLSearchParams(location.hash.slice(1)).get('play');
if (action === 'new_game' || action === 'continue') {
    window.aiproLaunchAction = action;
    history.replaceState(null, '', location.pathname + location.search);
}
window.aiproLogin = async (action, onFailure) => {
    try {
        const res = await fetch('/auth/start', {
            method:'POST', headers:{'Content-Type':'application/json'}, body:JSON.stringify({action}),
        });
        if (!res.ok) throw Error('Login request failed');
        const {login} = await res.json();
        location.assign(login);
    } catch {
        onFailure();
    }
};
`;
