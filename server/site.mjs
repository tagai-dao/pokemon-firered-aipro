import { installHead } from './pwa.mjs';

export const home = version => `<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
${installHead}
<title>Pokemon FireRed AIPRO（3D）</title><link rel="stylesheet" href="/title.css"><script type="module" src="/site.js"></script></head>
<body data-game-path="/game/${version}/index.html">
<main>
<h1><span>Pokemon</span> FireRed AIPRO（3D）</h1>
<button id="start" type="button" hidden><span class="keyboard">按 S </span>启动游戏</button>
<div id="menu" aria-label="游戏菜单" hidden>
<button type="button" data-action="continue">继续游戏</button>
<button type="button" data-action="new_game">开始新游戏</button>
<button type="button" data-action="collection">Renaiss 收藏伙伴</button>
<button type="button" data-action="cloud" class="secondary">其他存档</button>
<button type="button" data-action="settings">设置</button>
</div>
<a id="open-login" target="_blank" rel="noopener noreferrer" hidden>打开 TagAI 登录</a>
<section id="settings" hidden aria-label="设置"><h2>设置</h2><p id="account"></p><p id="account-wallet" hidden></p><button id="logout">退出账号</button><button id="back">返回</button></section>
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
button small{display:block;font-weight:400;margin-top:.25em}
button.secondary{background:transparent;color:#fff;text-decoration:underline}
#open-login{display:inline-block;color:#fff;padding:.7rem;font-weight:700}
#account{overflow-wrap:anywhere}
#status{min-height:1.5em}
@media(pointer:coarse){#start .keyboard{display:none}}
`;

const titleRequests = `
// The title disables input while requesting login. Keep the timer through
// the JSON read so a stalled response body also releases the menu.
async function titleRequest(path, options, readBody = true) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), path === '/api/session?profile=1' ? 46000 : 20000);
    try {
        const response = await fetch(path, {...options, signal:controller.signal});
        const data = readBody && response.ok && response.status !== 202 ? await response.json() : null;
        return {ok:response.ok, status:response.status, data};
    } finally {
        clearTimeout(timer);
    }
}
async function post(path, body) {
    const res = await titleRequest(path, {method:'POST', headers:{'Content-Type':'application/json'}, body:JSON.stringify(body)});
    if (!res.ok) throw Error('Request failed');
    return res.data;
}
async function logoutGame() {
    if (!confirm('退出当前游戏账号？')) return;
    try {
        window.aiproFlushCheckpoint?.();
        await window.aiproFinishUploads?.();
        const result = await titleRequest('/auth/logout', {method:'POST'}, false);
        if (!result.ok) throw Error();
        localStorage.removeItem('aipro-app-login-until');
        location.replace('/');
    } catch { alert('退出失败，请检查网络后重试。'); }
}
`;

export const script = `
${titleRequests}
const gamePath = document.body.dataset.gamePath;
const code = new URLSearchParams(location.hash.slice(1)).get('code');
const start = document.getElementById('start');
const menu = document.getElementById('menu');
const status = document.getElementById('status');
const choices = [...menu.querySelectorAll('button')];
const openLogin = document.getElementById('open-login');
const installed = navigator.standalone === true;
const pendingKey = 'aipro-app-login-until';
let busy = false;
let checking = false;
if ('serviceWorker' in navigator) navigator.serviceWorker.register('/sw.js').catch(() => {});

function pendingUntil(value) {
    try {
        if (value !== undefined) localStorage.setItem(pendingKey, String(value));
        return Number(localStorage.getItem(pendingKey));
    } catch {
        return 0;
    }
}
async function checkAppLogin() {
    if (checking || document.hidden) return;
    if (!pendingUntil()) return;
    if (Date.now() >= pendingUntil()) {
        pendingUntil(0);
        openLogin.hidden = true;
        showTitle('登录已过期，请重新选择游戏模式。');
        return;
    }
    checking = true;
    try {
        const response = await titleRequest('/auth/app-finish', {method: 'POST'});
        if (response.status === 410) {
            pendingUntil(0);
            openLogin.hidden = true;
            showTitle('登录已过期，请重新选择游戏模式。');
        } else if (response.ok && response.status !== 202) {
            const {action} = response.data;
            pendingUntil(0);
            launch(action);
        }
    } catch {
        // Keep the attempt available when switching windows or networks.
    } finally {
        checking = false;
    }
}
if (installed) {
    setInterval(checkAppLogin, 2500);
    document.addEventListener('visibilitychange', checkAppLogin);
    window.addEventListener('pageshow', checkAppLogin);
}
function showTitle(message = '') {
    menu.hidden = true;
    status.textContent = message;
    start.hidden = false;
}
function showMenu() {
    start.hidden = true;
    menu.hidden = false;
    choices[0].focus();
    void showSaveSummary();
}
async function showSaveSummary() {
    const button = choices[0];
    button.textContent = '继续游戏';
    try {
        const session = await titleRequest('/api/session', {cache:'no-store'});
        if (!session.ok) return;
        const {player} = session.data;
        if (!player) return;
        const response = await titleRequest('/api/saves?action=list&account=' + encodeURIComponent(player), {cache:'no-store'});
        if (!response.ok) return;
        const {slots} = response.data;
        let summary = slots.length === 1 ? slots[0] : null;
        let source = '云端';
        try {
            const checkpoint = JSON.parse(localStorage.getItem('aipro-ios-checkpoint-v1:' + player));
            const local = JSON.parse(checkpoint.save);
            if (local.location && local.state?.player_name) {
                source = '本机';
                summary = {location:local.location, trainer:local.state.player_name, play_time:local.state.play_time};
            }
        } catch { /* New devices only have the server summary. */ }
        if (!summary?.location) return;
        const minutes = Math.floor((summary.play_time || 0) / 60);
        const detail = document.createElement('small');
        detail.textContent = source + ' · ' + summary.location + ' · ' + summary.trainer + ' · ' + Math.floor(minutes / 60) + '时' + minutes % 60 + '分';
        button.append(detail);
    } catch { /* Local play remains available when the summary cannot load. */ }
}
function launch(action, checkout) {
    if (action === 'menu') {
        busy = false;
        choices.forEach(button => button.disabled = false);
        openLogin.hidden = true;
        status.textContent = '';
        showMenu();
        return;
    }
    if (['checkout','wallet'].includes(action)) {
        if (!checkout) throw Error("Wallet verification required");
        location.replace(checkout);
        return;
    }
    location.replace(gamePath + (['cloud', 'trial', 'collection'].includes(action) ? '?title=1' : '') + '#' + new URLSearchParams({play: action}));
}
async function choose(action) {
    if (busy) return;
    if (action === 'settings') {
        menu.hidden = true;
        document.getElementById('settings').hidden = false;
        const account = document.getElementById('account');
        const wallet = document.getElementById('account-wallet');
        wallet.hidden = true;
        account.textContent = '正在读取当前账号…';
        try {
            const result = await titleRequest('/api/session?profile=1', {cache:'no-store'});
            if (result.status === 401) { location.replace('/'); return; }
            if (!result.ok) throw Error();
            const {address, displayName, profileNeedsLogin} = result.data;
            account.textContent = displayName ? 'TagAI 账户：' + displayName : profileNeedsLogin ? '重新登录后可查看 TagAI 账户名称' : '暂时无法显示 TagAI 账户名称';
            if (address) {
                wallet.textContent = '当前钱包 ' + address.slice(0,6) + '…' + address.slice(-6);
                wallet.hidden = false;
            }
        } catch { account.textContent = '暂时无法读取账号信息'; }
        document.getElementById('logout').focus();
        return;
    }
    busy = true;
    choices.forEach(button => button.disabled = true);
    status.textContent = '正在打开 TagAI 登录…';
    try {
        const {login, authenticated, checkout} = await post('/auth/start', {action, installed: installed && !['checkout','wallet'].includes(action), reconnect: action === 'checkout' && location.search === '?reconnect=1'});
        if (authenticated) launch(action, checkout);
        else if (login && installed && !['checkout','wallet'].includes(action)) {
            openLogin.href = login;
            openLogin.hidden = false;
            pendingUntil(Date.now() + 900000);
            status.textContent = '在新窗口完成授权后，返回主屏幕游戏。';
            busy = false;
            choices.forEach(button => button.disabled = false);
            openLogin.focus();
        } else if (login) location.assign(login);
        else throw Error('Missing login destination');
    } catch {
        status.textContent = '暂时无法打开 TagAI 登录，请重试。';
        busy = false;
        choices.forEach(button => button.disabled = false);
        if (menu.hidden) start.hidden = false;
        (choices.find(button => button.dataset.action === action) || start).focus();
    }
}
document.getElementById('back').onclick = () => { document.getElementById('settings').hidden=true; showMenu(); };
document.getElementById('logout').onclick = logoutGame;
start.addEventListener('click', () => choose(location.pathname === '/wallet' ? 'wallet' : location.pathname === '/checkout' ? 'checkout' : 'menu'));
choices.forEach(button => button.addEventListener('click', () => choose(button.dataset.action)));
document.addEventListener('keydown', event => {
    if (busy || event.repeat) return;
    const key = event.key.toLowerCase();
    if (key === 's') {
        if (!start.hidden) start.click();
        else if (!menu.hidden) (choices.includes(document.activeElement) ? document.activeElement : choices[0]).click();
        else return;
    } else if (!menu.hidden && (key === 'arrowup' || key === 'arrowdown')) {
        const index = choices.indexOf(document.activeElement);
        const offset = key === 'arrowdown' ? 1 : -1;
        choices[(index + offset + choices.length) % choices.length].focus();
    } else return;
    event.preventDefault();
});
if (code) {
    history.replaceState(null, '', '/');
    status.textContent = '正在验证登录…';
    try {
        const {action, checkout} = await post('/auth/finish', {code});
        launch(action, checkout);
    } catch {
        showTitle('如从主屏幕应用发起登录，请返回主屏幕游戏继续。也可以重新选择游戏模式。');
    }
} else if (['/checkout','/wallet'].includes(location.pathname)) {
    start.hidden = false;
    start.textContent = location.pathname === '/wallet' ? '使用 TagAI 登录并打开钱包' : '使用 TagAI 登录并验证购买钱包';
    status.textContent = '请使用与游戏相同的 TagAI 账号。';
} else {
    if (installed && pendingUntil()) {
        showTitle('正在确认登录，可返回游戏或重新登录。');
        void checkAppLogin();
    } else showTitle();
}
`;

export const gameLogin = `
${titleRequests}
window.aiproLogout = logoutGame;
const action = new URLSearchParams(location.hash.slice(1)).get('play');
if (['new_game', 'continue', 'cloud', 'trial', 'collection', 'pvp'].includes(action)) {
    window.aiproLaunchAction = action;
    history.replaceState(null, '', location.pathname + location.search);
}
window.aiproLogin = async (action, onFailure) => {
    try {
        const {login, authenticated} = await post('/auth/start', {action});
        if (authenticated) { location.hash = "play=" + encodeURIComponent(action); location.reload(); }
        else if (login) location.assign(login);
        else throw Error("Login unavailable");
    } catch {
        onFailure();
    }
};
`;
