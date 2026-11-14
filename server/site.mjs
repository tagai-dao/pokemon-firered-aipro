export const home = version => `<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Pokémon FireRed AIPRO</title><link rel="stylesheet" href="/title.css"><script type="module" src="/site.js"></script></head>
<body data-game-path="/game/${version}/index.html">
<main>
<h1><span>Pokémon</span> FireRed AIPRO</h1>
<button id="start" type="button" hidden>按 S 启动游戏</button>
<div id="menu" aria-label="游戏菜单" hidden>
<button type="button" data-action="continue">继续游戏</button>
<button type="button" data-action="new_game">开始新游戏</button>
</div>
<p id="status" role="status">正在启动…</p>
<noscript>请启用 JavaScript 以启动游戏。</noscript>
</main>
</body></html>`;

export const titleCss = `
[hidden]{display:none!important}
*{box-sizing:border-box}
body{font-family:system-ui,sans-serif;margin:0;min-height:100vh;color:#fff;background:linear-gradient(165deg,#23132f 12%,#82342f 57%,#df8b3e);display:grid;place-items:center;padding:1.25rem}
main{width:min(100%,56rem);text-align:center;padding:2rem 1rem 4rem}
h1{font-size:clamp(2rem,7vw,4.5rem);line-height:1.05;margin:0 0 2rem;color:#ffe3b3;text-shadow:0 .07em #58312f}
h1 span{display:block;color:#ffdb38;text-shadow:.055em .06em #254b86,-.04em -.04em #254b86;font-size:1.2em}
button{display:block;margin:.75rem auto;padding:.7rem 1.5rem;color:#232138;background:#fff6df;border:2px solid transparent;border-radius:.5rem;font:inherit;font-weight:700;cursor:pointer}
button:focus-visible{border-color:#ffcb45;outline:3px solid #241935;outline-offset:2px}
button:disabled{opacity:.65;cursor:wait}
#status{min-height:1.5em}
`;

export const script = `
const gamePath = document.body.dataset.gamePath;
const code = new URLSearchParams(location.hash.slice(1)).get('code');
const start = document.getElementById('start');
const menu = document.getElementById('menu');
const status = document.getElementById('status');
const choices = [...menu.querySelectorAll('button')];
let busy = false;
function showTitle(message = '') {
    status.textContent = message;
    start.hidden = false;
}
function showMenu() {
    start.hidden = true;
    menu.hidden = false;
    choices[0].focus();
}
function launch(action) {
    location.replace(gamePath + '#' + new URLSearchParams({play: action}));
}
async function post(path, body) {
    const res = await fetch(path, {method:'POST', headers:{'Content-Type':'application/json'}, body:JSON.stringify(body)});
    if (!res.ok) throw Error('Request failed');
    return res.json();
}
async function choose(action) {
    if (busy) return;
    busy = true;
    choices.forEach(button => button.disabled = true);
    status.textContent = '正在打开 TagAI 登录…';
    try {
        const {login, authenticated} = await post('/auth/start', {action});
        if (authenticated) launch(action);
        else if (login) location.assign(login);
        else throw Error('Missing login destination');
    } catch {
        status.textContent = '暂时无法打开 TagAI 登录，请重试。';
        busy = false;
        choices.forEach(button => button.disabled = false);
        choices.find(button => button.dataset.action === action).focus();
    }
}
start.addEventListener('click', showMenu);
choices.forEach(button => button.addEventListener('click', () => choose(button.dataset.action)));
document.addEventListener('keydown', event => {
    if (busy || event.repeat) return;
    const key = event.key.toLowerCase();
    if (key === 's') {
        if (!start.hidden) showMenu();
        else if (!menu.hidden) (choices.includes(document.activeElement) ? document.activeElement : choices[0]).click();
        else return;
    } else if (!menu.hidden && (key === 'arrowup' || key === 'arrowdown')) {
        (document.activeElement === choices[0] ? choices[1] : choices[0]).focus();
    } else return;
    event.preventDefault();
});
if (code) {
    history.replaceState(null, '', '/');
    status.textContent = '正在验证登录…';
    try {
        const {action} = await post('/auth/finish', {code});
        launch(action);
    } catch {
        showTitle('登录验证未完成，请重新选择游戏模式。');
    }
} else {
    showTitle();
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
