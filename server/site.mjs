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
<button type="button" data-action="trial">官方练习赛</button>
<button type="button" data-action="pvp">真人联机奖励赛</button>
<button type="button" data-action="cloud" class="secondary">其他存档</button>
<button type="button" data-action="settings">设置</button>
</div>
<section id="pvp" hidden aria-labelledby="pvp-heading">
<h2 id="pvp-heading">真人联机奖励赛</h2>
<p>免费场可以练习。有奖场验证 AIPRO NFT，每周与不同对手的前五场有效胜负计入份额，胜方 2 分，负方 1 分。</p>
<button id="pvp-free" type="button">免费匹配</button>
<button id="pvp-enter" type="button">验证 NFT 并参加有奖赛</button>
<a href="/checkout" target="_blank" rel="noopener noreferrer">购买 AIPRO NFT</a>
<p id="pvp-status" role="status"></p><button id="pvp-back" type="button">返回</button></section>
<a id="open-login" target="_blank" rel="noopener noreferrer" hidden>打开 TagAI 登录</a>
<section id="settings" hidden aria-label="设置"><h2>设置</h2><p id="account"></p><button id="logout">退出账号</button><button id="back">返回</button></section>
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
#status{min-height:1.5em}
@media(pointer:coarse){#start .keyboard{display:none}}
`;

const logoutScript = `
async function logoutGame() {
    if (!confirm('退出当前游戏账号？')) return;
    try {
        window.aiproFlushCheckpoint?.();
        await window.aiproFinishUploads?.();
        const result = await fetch('/auth/logout', {method:'POST'});
        if (!result.ok) throw Error();
        localStorage.removeItem('aipro-app-login-until');
        location.replace('/');
    } catch { alert('退出失败，请检查网络后重试。'); }
}
`;

export const script = `
${logoutScript}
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
        const response = await fetch('/auth/app-finish', {method: 'POST'});
        if (response.status === 410) {
            pendingUntil(0);
            openLogin.hidden = true;
            showTitle('登录已过期，请重新选择游戏模式。');
        } else if (response.ok && response.status !== 202) {
            const {action} = await response.json();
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
        const session = await fetch('/api/session', {cache:'no-store'});
        if (!session.ok) return;
        const {player} = await session.json();
        if (!player) return;
        const response = await fetch('/api/saves?action=list&account=' + encodeURIComponent(player), {cache:'no-store'});
        if (!response.ok) return;
        const {slots} = await response.json();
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
    location.replace(gamePath + (['cloud', 'trial'].includes(action) ? '?title=1' : '') + '#' + new URLSearchParams({play: action}));
}
async function post(path, body) {
    const res = await fetch(path, {method:'POST', headers:{'Content-Type':'application/json'}, body:JSON.stringify(body)});
    if (!res.ok) throw Error('Request failed');
    return res.json();
}
const pvp = document.getElementById('pvp');
const pvpStatus = document.getElementById('pvp-status');
async function enterDivision(mode) {
    if (busy) return;
    busy = true;
    try {
        const reply = await fetch('/api/pvp',{method:'POST',headers:{'Content-Type':'application/json'},
            body:JSON.stringify({action:'admission',mode})});
        const data = await reply.json();
        if (!reply.ok) {
            const reasons={other_division_active:'你正在另一种模式中排队或对战。请先完成原场次，或等待队列过期。',nft_required:'当前钱包未持有 AIPRO NFT，可购买后重试或参加免费场。',
                wallet_login_required:'请使用已验证的钱包登录。',wallet_or_nft_already_bound:'本周的钱包或 NFT 已绑定其他资格。'};
            pvpStatus.textContent=reasons[data.error] || '暂时无法验证参赛资格，请重试。';
            return;
        }
        location.assign(gamePath+'?title=1&division='+mode+'#play=pvp');
    } catch { pvpStatus.textContent='网络异常，请重试。'; }
    finally { busy=false; }
}
document.getElementById('pvp-free').onclick=()=>enterDivision('free');
document.getElementById('pvp-enter').onclick=()=>enterDivision('reward');
document.getElementById('pvp-back').onclick=()=>{pvp.hidden=true;showMenu();};
async function choose(action) {
    if (busy) return;
    if (action === 'pvp') {
        menu.hidden=true; pvp.hidden=false;
        document.getElementById('pvp-free').focus();
        pvpStatus.textContent='正在读取本周份额…';
        try {
            const data=await post('/api/pvp',{action:'status'});
            pvpStatus.textContent='本周有效对局 '+data.matches+' 场，个人 '+data.weight+' 分，全池 '+data.totalWeight+' 分。'
                +(data.lastAllocation?' 上次已核算 '+data.lastAllocation.units+' 个代币最小单位。':data.funded?' 本周已有核准预算，将在关账后分配。':' 本周有奖场先记录份额，尚未确认可发预算。');
        } catch { pvpStatus.textContent='暂时无法读取份额。'; }
        return;
    }
    if (action === 'settings') {
        menu.hidden = true;
        document.getElementById('settings').hidden = false;
        const account = document.getElementById('account');
        account.textContent = '正在读取当前账号…';
        try {
            const result = await fetch('/api/session', {cache:'no-store'});
            if (result.status === 401) { location.replace('/'); return; }
            if (!result.ok) throw Error();
            const {address} = await result.json();
            account.textContent = address ? '当前钱包 ' + address.slice(0,6) + '…' + address.slice(-6) : 'TagAI 账号已登录';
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
        start.hidden = false;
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
    if (installed && pendingUntil()) void checkAppLogin();
    else showTitle();
}
`;

export const gameLogin = `
${logoutScript}
window.aiproLogout = logoutGame;
const action = new URLSearchParams(location.hash.slice(1)).get('play');
if (['new_game', 'continue', 'cloud', 'trial', 'pvp'].includes(action)) {
    window.aiproLaunchAction = action;
    history.replaceState(null, '', location.pathname + location.search);
}
window.aiproLogin = async (action, onFailure) => {
    try {
        const res = await fetch('/auth/start', {
            method:'POST', headers:{'Content-Type':'application/json'}, body:JSON.stringify({action}),
        });
        if (!res.ok) throw Error('Login request failed');
        const {login, authenticated} = await res.json();
        if (authenticated) { location.hash = "play=" + encodeURIComponent(action); location.reload(); }
        else if (login) location.assign(login);
        else throw Error("Login unavailable");
    } catch {
        onFailure();
    }
};
`;
