// Run with Node, Playwright and Chrome. Use only local game files and an
// isolated, muted browser. The iframe has the community player's sandbox.
const { chromium } = require('playwright');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

async function verify(browser) {
    const root = fs.realpathSync(process.argv[2] || 'dist-preview');
    const context = await browser.newContext({ serviceWorkers: 'block' });
    const origin = 'http://127.0.0.1:8389/';
    await context.route('**/*', async route => {
        const url = route.request().url();
        if (!url.startsWith(origin)) return route.abort();
        const name = new URL(url).pathname;
        if (name === '/') return route.fulfill({
            contentType: 'text/html',
            body: '<iframe width="970" height="580" sandbox="allow-scripts allow-pointer-lock" allow="autoplay" src="/index.html"></iframe>'
        });
        const file = path.resolve(root, '.' + name);
        if (!file.startsWith(root + path.sep) || !fs.existsSync(file) ||
                !fs.realpathSync(file).startsWith(root + path.sep) || !fs.statSync(file).isFile()) {
            return route.fulfill({ status: 404, body: '' });
        }
        return route.fulfill({ path: file, headers: { 'Access-Control-Allow-Origin': '*' } });
    });
    await context.addInitScript(() => {
        window.contexts = [];
        window.AudioContext = class extends window.AudioContext {
            constructor(...args) { super(...args); window.contexts.push(this); }
        };
    });
    async function open() {
        const page = await context.newPage();
        await page.goto(origin, { waitUntil: 'domcontentloaded' });
        await page.bringToFront();
        const frame = page.frames()[1];
        await frame.waitForFunction(() => window.contexts.length, null, { timeout: 90000 });
        await page.mouse.click(60, 55);
        await frame.waitForFunction(() => window.contexts[0].state === 'running');
        return { page, frame };
    }
    const a = await open();
    const b = await open();
    const blank = await context.newPage();
    for (const active of [blank, b.page, a.page, b.page, a.page, blank, a.page]) {
        await active.bringToFront();
        const snapshot = () => Promise.all([a, b].map(({ frame }) => frame.evaluate(() =>
            window.contexts.map(ctx => ({ state: ctx.state, time: ctx.currentTime })))));
        await active.waitForTimeout(800);
        const before = await snapshot();
        await active.waitForTimeout(500);
        const after = await snapshot();
        console.log(after);
        for (const [i, game] of [a, b].entries()) {
            assert.equal(after[i].length, 1);
            const foreground = game.page === active;
            assert.equal(after[i][0].state, foreground ? 'running' : 'suspended');
            if (foreground) assert.ok(after[i][0].time > before[i][0].time);
            else assert.equal(after[i][0].time, before[i][0].time);
        }
    }
}

(async () => {
    const browser = await chromium.launch({ channel: 'chrome', headless: true, args: [
        '--mute-audio', '--disable-background-networking', '--enable-unsafe-swiftshader',
        '--autoplay-policy=no-user-gesture-required'
    ] });
    try { await verify(browser); } finally { await browser.close(); }
})().catch(error => { console.error(error); process.exitCode = 1; });
