(() => {
    'use strict';
    const output = document.createElement('div');
    output.className = 'aipro-load-detail';
    output.setAttribute('role', 'status');
    const chinese = (navigator.language || '').startsWith('zh');
    const message = (zh, en) => chinese ? zh : en;
    const mib = bytes => (bytes / (1024 * 1024)).toFixed(1);
    let engineResponse;
    // The packaged Godot engine calls this only for its own WebAssembly payload.
    window.aiproFetchEngine = function (path) {
        if (path === 'index.wasm' && engineResponse) {
            const response = engineResponse;
            engineResponse = undefined;
            return Promise.resolve(response);
        }
        return fetch(path);
    };

    async function timedDownload(part, signal, report, attempt) {
        const controller = new AbortController();
        const cancel = () => controller.abort();
        signal.addEventListener('abort', cancel, {once: true});
        if (signal.aborted) cancel();
        let timer;
        const watchdog = () => {
            clearTimeout(timer);
            timer = setTimeout(cancel, 25000 + 10000 * attempt);
        };
        try {
            watchdog();
            const response = await fetch(part.url, {signal: controller.signal, credentials: 'omit', cache: attempt ? 'reload' : 'default'});
            if (!response.ok || !response.body) throw new Error('HTTP ' + response.status);
            const data = new Uint8Array(part.bytes);
            const reader = response.body.getReader();
            let loaded = 0;
            try {
                while (true) {
                    const {value, done} = await reader.read();
                    if (done) break;
                    watchdog();
                    if (loaded + value.length > data.length) throw new Error('Unexpected download length');
                    data.set(value, loaded);
                    loaded += value.length;
                    report(loaded);
                }
                if (loaded !== data.length) throw new Error('Incomplete download');
                return data;
            } finally {
                if (loaded !== data.length) void reader.cancel().catch(() => {});
                reader.releaseLock();
            }
        } finally {
            clearTimeout(timer);
            signal.removeEventListener('abort', cancel);
        }
    }

    async function unpack(part, bytes, target) {
        if (bytes.byteLength !== part.bytes) throw new Error('Unexpected download length');
        const digest = await crypto.subtle.digest('SHA-256', bytes);
        const hex = Array.from(new Uint8Array(digest), byte => byte.toString(16).padStart(2, '0')).join('');
        if (hex !== part.sha256) throw new Error('Download checksum mismatch');
        const content = part.gzip
            ? new Uint8Array(await new Response(new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'))).arrayBuffer())
            : bytes;
        if (content.length !== part.length) throw new Error('Unexpected unpacked length');
        target.set(content, part.offset);
    }

    const wait = ms => new Promise(resolve => setTimeout(resolve, ms));
    async function download(build, progress) {
        const jobs = build.flatMap(file => {
            file.buffer = new Uint8Array(file.size);
            return file.parts.map((part) => ({part, target: file.buffer}));
        });
        const total = jobs.reduce((sum, job) => sum + job.part.bytes, 0);
        const pending = new Map();
        const abort = new AbortController();
        // Browsers can deny Cache Storage or evict data. The HTTP cache still works in that case.
        const cache = await Promise.resolve().then(() => caches.open('aipro-game-payload-v1')).catch(() => null);
        let completed = 0;
        let cursor = 0;
        let retrying = 0;
        const report = () => progress(completed + [...pending.values()].reduce((sum, n) => sum + n, 0),
            total, retrying > 0);
        async function load({part, target}) {
            if (cache) {
                try {
                    const hit = await cache.match(part.url);
                    if (hit) {
                        await unpack(part, new Uint8Array(await hit.arrayBuffer()), target);
                        completed += part.bytes;
                        report();
                        return;
                    }
                } catch {
                    await cache.delete(part.url).catch(() => {});
                }
            }
            for (let attempt = 0; attempt < 5; attempt++) {
                if (abort.signal.aborted) throw new Error('Cancelled');
                try {
                    const bytes = await timedDownload(part, abort.signal, loaded => {
                        pending.set(part.url, loaded);
                        report();
                    }, attempt);
                    await unpack(part, bytes, target);
                    completed += part.bytes;
                    pending.delete(part.url);
                    report();
                    if (cache) await cache.put(part.url, new Response(bytes)).catch(() => {});
                    return;
                } catch (error) {
                    pending.delete(part.url);
                    if (abort.signal.aborted || attempt === 4) throw error;
                    retrying++;
                    report();
                    await wait(600 * 2 ** attempt + Math.random() * 400);
                    retrying--;
                }
            }
        }
        async function lane() {
            while (cursor < jobs.length && !abort.signal.aborted) await load(jobs[cursor++]);
        }
        try {
            report();
            await Promise.all(Array.from({length: 4}, lane));
        } catch (error) {
            abort.abort();
            throw error;
        }
    }

    function setupWorldDownload(engine, world) {
        const panel = document.createElement('div');
        panel.setAttribute('role', 'status');
        panel.style.cssText = 'position:fixed;z-index:10;inset:auto 0 9%;width:min(90%,26rem);margin:auto;text-align:center;background:#19172f;color:#fff;border:1px solid #8174aa;border-radius:12px;padding:14px;font:16px system-ui;box-sizing:border-box';
        const text = document.createElement('div');
        const bar = document.createElement('progress');
        bar.style.cssText = 'width:100%;margin-top:8px';
        const retry = document.createElement('button');
        retry.type = 'button';
        retry.hidden = true;
        retry.textContent = message('重试', 'Retry');
        panel.append(text, bar, retry);
        window.aiproStagedWorld = true;
        window.aiproWorldReady = false;
        window.aiproRequireWorld = () => {
            if (!window.aiproWorldReady) document.body.appendChild(panel);
        };
        window.aiproWorldMounted = () => panel.remove();
        let active = false;
        async function loadWorld() {
            if (active || window.aiproWorldReady) return;
            active = true;
            retry.hidden = true;
            try {
                await download([world], (loaded, total, retrying) => {
                    text.textContent = (retrying ? message('正在重试 · ', 'Retrying · ') : '') +
                        message('正在加载冒险地图 ', 'Downloading the world ') + mib(loaded) + ' / ' + mib(total) + ' MiB';
                    bar.max = total;
                    bar.value = loaded;
                });
                text.textContent = message('正在打开地图…', 'Opening the world…');
                engine.copyToFS('index-world.pck', world.buffer.buffer);
                window.aiproWorldReady = true;
            } catch (error) {
                console.error('[AIPRO world download]', error);
                text.textContent = message('地图下载中断，重试可继续。', 'World download interrupted. Retry to resume.');
                retry.hidden = false;
            } finally {
                delete world.buffer;
                active = false;
            }
        }
        retry.addEventListener('click', loadWorld);
        window.aiproWorldMountFailed = () => {
            text.textContent = message('地图无法打开，请使用完整包重试。', 'Could not open the world. Restart with the full pack.');
            retry.hidden = true;
            bar.hidden = true;
            const full = document.createElement('a');
            const url = new URL(location.href);
            url.searchParams.set('full', '1');
            if (launchAction) url.hash = new URLSearchParams({play: launchAction}).toString();
            full.href = url.href;
            full.textContent = message('加载完整包', 'Load full game');
            full.style.color = 'white';
            panel.appendChild(full);
            document.body.appendChild(panel);
        };
        const launchAction = window.aiproLaunchAction;
        return loadWorld;
    }

    window.aiproStartGame = async function (engine, config, originalOptions) {
        const progress = document.getElementById('status-progress');
        progress.after(output);
        try {
            if (!window.DecompressionStream || new URLSearchParams(location.search).has('full')) {
                return await engine.startGame(originalOptions);
            }
            const build = window.aiproBuildPayload;
            if (!Array.isArray(build) || ![2, 3].includes(build.length)) throw new Error('Missing game payload');
            await download(build.slice(0, 2), (loaded, total, retrying) => {
                progress.max = total;
                progress.value = loaded;
                output.textContent = (retrying ? message('正在重试网络连接 · ', 'Retrying connection · ') : '') +
                    message('加载游戏资源 ', 'Downloading game files ') + mib(loaded) + ' / ' + mib(total) + ' MiB';
            });
            output.textContent = message('正在启动游戏…', 'Starting the game…');
            progress.removeAttribute('value');
            engineResponse = new Response(build[0].buffer, {headers: {'Content-Type': 'application/wasm'}});
            delete build[0].buffer;
            await engine.init(config.executable);
            // The patched web export transfers this ArrayBuffer straight into MEMFS.
            engine.copyToFS('index.pck', build[1].buffer.buffer);
            delete build[1].buffer;
            const loadWorld = build[2] && setupWorldDownload(engine, build[2]);
            await engine.start({args: ['--main-pack', 'index.pck', ...config.args]});
            if (loadWorld) void loadWorld();
        } catch (error) {
            console.error('[AIPRO loader]', error);
            throw new Error(message('游戏加载失败，请点击下方重试。已下载的资源会尽量保留。', 'Game loading failed. Retry below to reuse files already downloaded.'));
        }
    };

    window.aiproAddLoadRetry = function (notice) {
        output.remove();
        const retry = document.createElement('button');
        retry.type = 'button';
        retry.textContent = message('重试加载', 'Retry loading');
        retry.addEventListener('click', () => {
            if (window.aiproLaunchAction) {
                const url = new URL(location.href);
                url.hash = new URLSearchParams({play: window.aiproLaunchAction}).toString();
                history.replaceState(null, '', url);
            }
            location.reload();
        });
        notice.appendChild(retry);
    };
})();
