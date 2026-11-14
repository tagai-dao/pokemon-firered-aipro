export const home = (authenticated, version) => `<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Pokémon FireRed AIPRO</title><link rel="stylesheet" href="/site.css"><script type="module" src="/site.js"></script></head>
<body data-game-path="/game/${version}/index.html"><main><p class="version">v0.1.0</p><h1>Pokémon FireRed AIPRO</h1>
${authenticated ? `<p>已连接 TagAI 账户</p><a class="button" href="/game/${version}/index.html">开始游戏</a>
<form action="/auth/logout" method="post"><button class="secondary">退出游戏账户</button></form>`
: '<p>用 TagAI 账户进入关都。支持 X 授权和邮箱验证码。</p><form action="/auth/start" method="post"><button>使用 TagAI 登录</button></form>'}
<p id="status" role="status"></p></main></body></html>`;

export const script = `
const status = document.getElementById('status');
for (const form of document.querySelectorAll('form')) {
    form.addEventListener('submit', async event => {
        event.preventDefault();
        const button = form.querySelector('button');
        button.disabled = true;
        status.textContent = '正在连接…';
        try {
            const res = await fetch(form.action, {method:'POST'});
            if (!res.ok) throw Error();
            const result = await res.json();
            location.assign(result.login || '/');
        } catch {
            status.textContent = '连接未完成，请重试。';
            button.disabled = false;
        }
    });
}
const params = new URLSearchParams(location.hash.slice(1));
const code = params.get('code');
if (code) {
    history.replaceState(null, '', '/');
    status.textContent = '正在验证登录…';
    fetch('/auth/finish', {method:'POST', headers:{'Content-Type':'application/json'}, body:JSON.stringify({code})})
        .then(res => { if (!res.ok) throw Error(); location.replace(document.body.dataset.gamePath); })
        .catch(() => { status.textContent = '登录验证未完成，请重新点击登录。'; });
}
`;

export const style = `
:root{color-scheme:dark;font:17px system-ui,sans-serif;background:#101c29;color:#fff4db}
body{margin:0;min-height:100vh;display:grid;place-items:center;background:radial-gradient(ellipse at 50% 100%,#27454e,transparent 75%)}
main{width:min(36rem,calc(100% - 3rem));padding:2rem 0;text-align:center}
.version{color:#f4a26c;font-weight:700;letter-spacing:.16em}
h1{font-size:clamp(2rem,6vw,4rem);line-height:1.05;margin:1rem auto;max-width:11em}
p{line-height:1.6}button,.button{display:inline-block;padding:.82rem 1.3rem;border:0;border-radius:.5rem;color:#1f1712;background:#ffb174;font:inherit;font-weight:750;text-decoration:none;cursor:pointer}
.secondary{color:inherit;background:transparent;border:1px solid #8795a2;margin-top:1rem}
#status{min-height:1.6em;color:#ffc39a}
`;
