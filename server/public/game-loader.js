(() => {
    'use strict';
    try { window.TagClawPlayer?.moments?.setGameplay?.(false)?.catch?.(() => {}); } catch { /* optional player SDK */ }
    window.aiproLocalPreview = ['localhost','127.0.0.1','[::1]'].includes(location.hostname);
    window.aiproPreviewParam = key => key === 'gait' && !window.aiproLocalPreview ? '' :
        new URLSearchParams(location.search).get(key) || '';
    const output = document.createElement('div');
    output.className = 'aipro-load-detail';
    output.setAttribute('role', 'status');
    if (output.style) output.style.cssText = 'position:absolute;left:0;right:0;bottom:max(12px,calc(10% - 28px));text-align:center;color:#f4f6fb;font:14px/1.4 system-ui;z-index:2;text-shadow:0 1px 4px rgba(0,0,0,.8);pointer-events:none';
    const chinese = (navigator.language || '').startsWith('zh');
    const message = (zh, en) => chinese ? zh : en;
    const mib = bytes => (bytes / (1024 * 1024)).toFixed(1);
    let engineResponse;

    // iPad can report a desktop user agent even in a Home Screen web app.
    const appleMobile = /iP(hone|od|ad)/.test(navigator.userAgent) ||
        (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
    const mobileWeb = appleMobile || /Android/i.test(navigator.userAgent);
    if (mobileWeb) {
        window.aiproMobileGraphics = true;
        function fitMobileCanvas() {
            const canvas = document.getElementById('canvas');
            if (canvas.addEventListener) {
                document.documentElement.style.overscrollBehaviorX = 'none';
                document.body.style.overscrollBehaviorX = 'none';
                canvas.addEventListener('touchstart', event => {
                    const x = event.changedTouches[0]?.clientX;
                    if (event.cancelable && (x <= 24 || x >= innerWidth - 24)) event.preventDefault();
                }, {passive:false});
            }
            const probe = document.createElement('div');
            probe.style.cssText = 'position:fixed;visibility:hidden;pointer-events:none;padding:env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left)';
            document.body.appendChild(probe);
            const viewport = window.visualViewport;
            let bounds, layoutWidth, layoutHeight, visualWidth, visualHeight;
            const update = () => {
                layoutWidth = innerWidth;
                layoutHeight = innerHeight;
                visualWidth = viewport?.width;
                visualHeight = viewport?.height;
                const css = getComputedStyle(probe);
                const top = parseFloat(css.paddingTop) || 0;
                const left = parseFloat(css.paddingLeft) || 0;
                const bottom = parseFloat(css.paddingBottom) || 0;
                const right = parseFloat(css.paddingRight) || 0;
                // WebKit can expose pre-rotation visualViewport metrics after window.resize.
                const current = viewport && (viewport.scale !== 1 || Math.abs(viewport.width - innerWidth) <= 2);
                const width = current ? Math.min(viewport.width, innerWidth) : innerWidth;
                const height = current ? Math.min(viewport.height, innerHeight) : innerHeight;
                bounds = {
                    width:Math.max(1, Math.floor(width - left - right)),
                    height:Math.max(1, Math.floor(height - top - bottom)),
                };
                canvas.style.position = 'fixed';
                canvas.style.left = ((current ? viewport.offsetLeft : 0) + left) + 'px';
                canvas.style.top = ((current ? viewport.offsetTop : 0) + top) + 'px';
            };
            update();
            Object.defineProperty(window, 'aiproCanvasArea', {get() {
                if (layoutWidth !== innerWidth || layoutHeight !== innerHeight ||
                    visualWidth !== viewport?.width || visualHeight !== viewport?.height) update();
                return bounds;
            }});
            window.addEventListener('resize', update);
            viewport?.addEventListener('resize', update);
            viewport?.addEventListener('scroll', update);
        }
        if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', fitMobileCanvas, {once:true});
        else fitMobileCanvas();
        window.aiproCompactScene = () => appleMobile || document.wasDiscarded === true;
        window.aiproDisplayScale = () => {
            // Match the original 1280x720 canvas_items interface on landscape phones.
            // Keep small screens native and bound the cost of the final 2D framebuffer.
            const area = window.aiproCanvasArea;
            const pixels = (area?.width || innerWidth) * (area?.height || innerHeight);
            return Math.min(devicePixelRatio || 1, 3, Math.sqrt(1280 * 720 / Math.max(1, pixels)));
        };
    }

    for (const store of ['localStorage','sessionStorage']) {
        try {
            for (const key of ['aipro-mobile-lifecycle-v1','aipro-device-report-v1','aipro-device-report-v1-incident'])
                window[store]?.removeItem(key);
        } catch { /* storage is optional */ }
    }

    function setupRecovery() {
        if (!/^[a-f0-9]{64}$/.test(window.aiproPlayer || '')) return;
        const key = 'aipro-ios-checkpoint-v1:' + window.aiproPlayer;
        const read = () => {
            try {
                const checkpoint = JSON.parse(localStorage.getItem(key));
                if (typeof checkpoint?.save === 'string') return checkpoint;
            } catch { /* Storage may be unavailable. The game's normal save still applies. */ }
            return null;
        };
        window.aiproRecoveryEnabled = true;
        window.aiproReadCheckpoint = () => read()?.save ?? '';
        window.aiproRecordCheckpoint = save => {
            try { localStorage.setItem(key, JSON.stringify({time: Date.now(), save})); }
            catch { /* The normal save remains available. */ }
        };
        window.aiproClearCheckpoint = () => {
            try { localStorage.removeItem(key); } catch { /* optional recovery storage */ }
        };
        const last = read();
        if (mobileWeb && !new URLSearchParams(location.search).has('title') && !window.aiproLaunchAction &&
            last && Date.now() - last.time < 30 * 60 * 1000) {
            window.aiproLaunchAction = 'continue';
            window.aiproAutoResume = true;
        }
        const account = window.aiproPlayer;
        const pendingKey = 'aipro-exit-save:' + account;
        const warningKey = pendingKey + ':warning';
        const networkMessage = '进度已保留在本机，云存档待同步';
        let warned = false, retryTimer, delay = 5000;
        function retryLater() {
            if (!warned && !document.hidden && (navigator.onLine === false || delay > 5000)) { notify(networkMessage); warned = true; }
            if (retryTimer || navigator.onLine === false || document.hidden) return;
            retryTimer = setTimeout(() => { retryTimer = null; void upload(); }, delay);
            delay = Math.min(delay * 2, 120000);
        }
        function notify(text) {
            if (document.hidden) {
                if (text === networkMessage) return;
                try { localStorage.setItem(warningKey, text); } catch {}
                return;
            }
            let notice = document.getElementById('aipro-save-notice');
            if (!notice) {
                notice = document.createElement('div');
                notice.id = 'aipro-save-notice';
                notice.setAttribute('role','alert');
                notice.style.cssText = 'position:fixed;bottom:12%;left:50%;transform:translateX(-50%);background:#202434;color:white;padding:10px 16px;z-index:9999';
                document.body.append(notice);
            }
            notice.textContent = text;
            clearTimeout(notice.dismiss);
            notice.dismiss = setTimeout(() => notice.remove(), 6500);
        }
        const prefix = pendingKey + ':snapshot:';
        const versionedPrefix = pendingKey + ':versioned:';
        function pendingItems() {
            return Object.keys(localStorage).filter(key => key.startsWith(prefix) || key.startsWith(versionedPrefix)).sort();
        }
        let inFlight;
        function upload() {
            if (!inFlight) inFlight = sendPending().finally(() => { inFlight = null; });
            return inFlight;
        }
        window.aiproFinishUploads = upload;
        function postExitRequest(request, raw) {
            const versioned = Number.isInteger(request.revision);
            const query = versioned ? 'slot=' + request.snapshot.aipro_slot : 'action=exit';
            return fetch('/api/saves?' + query + '&account=' + account, {
                method:'POST', credentials:'same-origin', headers:{'Content-Type':'application/json'},
                body:raw, keepalive:new Blob([raw]).size < 60000, signal:AbortSignal.timeout(15000)
            });
        }
        async function sendPending() {
            try {
                let key;
                while ((key = pendingItems()[0])) {
                    const raw = localStorage.getItem(key);
                    if (!raw) { localStorage.removeItem(key); continue; }
                    let request;
                    try { request = JSON.parse(raw); } catch { localStorage.removeItem(key); continue; }
                    const savedAt = Number(request.snapshot?.saved_at_ms || 0);
                    if (!Number.isInteger(request.revision) && savedAt > 1e12 && Date.now() - savedAt > 86400000) {
                        localStorage.removeItem(key);
                        continue;
                    }
                    const versioned = Number.isInteger(request.revision);
                    const response = await postExitRequest(request, raw);
                    if (versioned && response.status === 409) {
                        // The game retains the local save and resolves divergence on continue.
                        localStorage.removeItem(key);
                        continue;
                    }
                    if (response.status === 400 || response.status === 404) {
                        localStorage.removeItem(key);
                        continue;
                    }
                    if (!response.ok) {
                        if ([408,429,500,502,503,504].includes(response.status)) { retryLater(); return; }
                        notify(response.status === 401 || response.status === 403 ? '请重新登录原 TagAI 账号以完成云存档' :
                            response.status === 413 ? '存档过大，无法进行云存档' : networkMessage);
                        return;
                    }
                    const ack = await response.json();
                    if (versioned ? ack.revision !== request.revision + 1 : ack.ok !== true) { retryLater(); return; }
                    localStorage.removeItem(key);
                }
                warned = false;
                clearTimeout(retryTimer); retryTimer = null; delay = 5000;
            } catch { retryLater(); }

        }
        function queueExit(request) {
            const group = Number.isInteger(request.revision) ? versionedPrefix : prefix;
            const key = group + String(request.snapshot.saved_at_ms).padStart(16,'0') + ':' + request.request_id;
            const raw = JSON.stringify(request);
            let stored = false;
            try {
                // Persist first. A quota error must never evict another pending save.
                localStorage.setItem(key, raw);
                stored = true;
                for (const oldKey of pendingItems()) {
                    if (oldKey === key || !oldKey.startsWith(group)) continue;
                    const previous = localStorage.getItem(oldKey);
                    let old;
                    try { old = JSON.parse(previous); } catch { continue; }
                    if (old?.snapshot?.aipro_slot !== request.snapshot.aipro_slot) continue;
                    if (old.revision !== request.revision) continue;
                    if (Number(old.snapshot?.saved_at_ms) <= Number(request.snapshot.saved_at_ms)
                        && localStorage.getItem(oldKey) === previous) localStorage.removeItem(oldKey);
                }
            } catch {
                if (!stored && navigator.onLine === false) notify('浏览器未能保存待同步记录，请联网后重新存档');
            }
            if (stored) {
                if (navigator.onLine === false) retryLater();
                else void upload();
            } else if (navigator.onLine !== false) {
                void postExitRequest(request, raw).catch(() => {});
            }
        }
        window.aiproQueueExitSave = save => queueExit({snapshot:JSON.parse(save),request_id:crypto.randomUUID().replaceAll('-', '')});
        window.aiproQueueVersionedExit = raw => queueExit(JSON.parse(raw));
        function resume() {
            try {
                const warning = localStorage.getItem(warningKey);
                if (warning) { localStorage.removeItem(warningKey); if (warning !== '网络原因，无法进行云存档' && warning !== networkMessage) notify(warning); }
            } catch {}
            void upload();
        }
        let flushed = false;
        const flush = () => {
            if (flushed) return;
            flushed = true;
            window.aiproFlushCheckpoint?.();
        };
        document.addEventListener('visibilitychange', () => {
            if (document.hidden) flush();
            else { flushed = false; resume(); }
        });
        window.addEventListener('pagehide', flush);
        window.addEventListener('pageshow', () => { flushed = false; resume(); });
        window.addEventListener('online', resume);
        window.aiproFlushOnDisplayLoss = flush;
        resume();
    }

    // Only confirmed destinations belong in the transition panel. A neighbouring
    // map or an optional portrait must never keep it open or reset its timeout.
    let arrival, readArrival;
    window.aiproArrival = active => {
        if (arrival) {
            clearTimeout(arrival.timer);
            arrival.panel?.remove();
            arrival = null;
        }
        if (!active) return;
        const current = arrival = {keys:new Set(), changed:performance.now()};
        let label, bar, reload, previous;
        function update() {
            if (arrival !== current) return;
            const {loaded=0, total=0, pending=0, failed=false} = readArrival?.(current.keys) ?? {};
            const state = [loaded, total, pending, failed].join('/');
            const now = performance.now();
            if (state !== previous) current.changed = now;
            previous = state;
            const stalled = now - current.changed >= 60000;
            if (failed) {
                // The retry notice replaces the ordinary progress panel.
                if (current.panel) current.panel.hidden = true;
            } else {
                if (!current.panel) {
                    const panel = current.panel = document.createElement('div');
                    panel.id = 'aipro-arrival-progress';
                    panel.setAttribute('role', 'status');
                    panel.style.cssText = 'position:fixed;z-index:9;top:50%;left:50%;transform:translate(-50%,-50%);width:min(88%,26rem);padding:14px;box-sizing:border-box;background:#19172f;color:white;border:1px solid #8174aa;border-radius:12px;font:16px/1.4 system-ui;text-align:center';
                    label = document.createElement('div');
                    bar = document.createElement('progress');
                    bar.style.cssText = 'width:100%;margin-top:8px';
                    reload = document.createElement('button');
                    reload.type = 'button';
                    reload.textContent = message('重新加载', 'Reload');
                    reload.style.cssText = 'margin-top:10px;padding:10px 18px;cursor:pointer';
                    reload.onclick = () => location.reload();
                    panel.append(label, bar, reload);
                    document.body.appendChild(panel);
                }
                current.panel.hidden = false;
                const fetching = pending > 0 && loaded < total;
                const text = stalled
                    ? message('地图加载时间较长。可继续等待，重新加载会丢失未保存的进度。', 'The map is taking longer. You can wait. Reloading will lose unsaved progress.')
                    : fetching ? message('正在下载区域资源 ', 'Downloading area ') + mib(loaded) + ' / ' + mib(total) + ' MiB'
                    : message('正在准备场景，完成后会自动继续。', 'Preparing the scene. The game will continue automatically.');
                if (label.textContent !== text) label.textContent = text;
                reload.hidden = !stalled;
                bar.hidden = stalled;
                if (fetching) {
                    bar.max = total;
                    bar.value = loaded;
                } else bar.removeAttribute('value');
            }
            current.timer = setTimeout(update, 500);
        }
        current.timer = setTimeout(update, 6000);
    };

    function setupDisplayRecovery() {
        const canvas = document.getElementById('canvas');
        if (!canvas?.addEventListener) return;
        canvas.addEventListener('webglcontextlost', event => {
            event.preventDefault();
            window.aiproArrival(false);
            window.aiproFlushOnDisplayLoss?.();
            if (document.getElementById('aipro-context-recovery')) return;
            markLaunch(false);
            const panel = document.createElement('div');
            panel.id = 'aipro-context-recovery';
            panel.setAttribute('role', 'alert');
            panel.style.cssText = 'position:fixed;z-index:20;inset:0;display:grid;place-content:center;gap:16px;text-align:center;background:#19172f;color:white;font:16px system-ui;padding:24px';
            panel.append(message('画面已中断，请重新加载。未保存的进度可能丢失。', 'Display interrupted. Reload to continue. Unsaved progress may be lost.'));
            const retry = document.createElement('button');
            retry.type = 'button';
            retry.textContent = message('恢复游戏', 'Resume game');
            retry.addEventListener('click', () => {
                const url = new URL(location.href);
                url.hash = '';
                history.replaceState(null, '', url);
                location.reload();
            });
            panel.append(retry);
            document.body.append(panel);
        });
    }

    function installAudioUnlock(ctx) {
        const button = document.createElement('button');
        button.type = 'button';
        button.hidden = true;
        button.textContent = message('启用声音', 'Enable sound');
        button.style.cssText = 'position:fixed;z-index:9;top:max(12px,env(safe-area-inset-top));right:max(12px,env(safe-area-inset-right));color:white;background:#201b34;border:1px solid #9082ba;border-radius:8px;padding:8px 13px;font:15px system-ui';
        document.body.appendChild(button);
        const refresh = () => {
            button.hidden = document.hidden || ctx.state === 'running' || ctx.state === 'closed';
        };
        const resume = () => {
            if (!document.hidden && (ctx.state === 'suspended' || ctx.state === 'interrupted')) {
                // Invoke synchronously inside the real tap, without waiting for downloads or timers.
                void ctx.resume().then(refresh, refresh);
            }
            refresh();
        };
        let enabledByGesture = false;
        const syncSession = () => {
            if (!navigator.audioSession || !enabledByGesture) return;
            const type = document.hidden ? 'auto' : 'playback';
            try {
                if (navigator.audioSession.type !== type) navigator.audioSession.type = type;
            } catch { /* optional WebKit API */ }
        };
        const onGesture = event => {
            if (!event.isTrusted) return;
            enabledByGesture = true;
            syncSession();
            resume();
        };
        const onForegroundChange = () => {
            syncSession();
            resume();
        };
        button.addEventListener('click', onGesture);
        const gestures = ['pointerup', 'touchend', 'keydown'];
        gestures.forEach(type => window.addEventListener(type, onGesture, {capture: true, passive: true}));
        document.addEventListener('visibilitychange', onForegroundChange);
        window.addEventListener('pageshow', onForegroundChange);
        ctx.addEventListener('statechange', () => {
            refresh();
            if (ctx.state !== 'closed') return;
            gestures.forEach(type => window.removeEventListener(type, onGesture, true));
            document.removeEventListener('visibilitychange', onForegroundChange);
            window.removeEventListener('pageshow', onForegroundChange);
            button.remove();
        });
        refresh();
    }
    if (appleMobile) window.aiproBindAudio = installAudioUnlock;

    // Safari may reload a killed web process. Do not automatically repeat a failed launch.
    const launchKey = 'aipro-ios-boot-v1:' + location.pathname;
    let launchAction;
    let launchMarker;
    function hasInterruptedLaunch() {
        if (!mobileWeb) return false;
        try {
            const previous = JSON.parse(sessionStorage.getItem(launchKey));
            if (!previous || Date.now() - previous.time >= 120000) return false;
            if (!new URLSearchParams(location.search).has('title') && !window.aiproLaunchAction &&
                previous.action === 'continue') {
                window.aiproLaunchAction = 'continue';
            }
            return true;
        } catch { return false; }
    }

    function markLaunch(running, graceMs = 0) {
        if (!mobileWeb) return;
        try {
            if (running) {
                launchMarker = JSON.stringify({time: Date.now(), action: launchAction});
                sessionStorage.setItem(launchKey, launchMarker);
            } else if (graceMs) {
                const current = launchMarker;
                setTimeout(() => { if (launchMarker === current) markLaunch(false); }, graceMs);
            } else {
                launchMarker = undefined;
                sessionStorage.removeItem(launchKey);
            }
        } catch { /* unavailable in some WebKit storage modes */ }
    }
    window.addEventListener('pagehide', () => markLaunch(false));
    // The packaged Godot engine calls this only for its own WebAssembly payload.
    window.aiproFetchEngine = function (path) {
        if (path === 'index.wasm' && engineResponse) {
            const response = engineResponse;
            engineResponse = undefined;
            return Promise.resolve(response);
        }
        if (path === 'index.pck') return fetch('index.pck?revision=13');
        return fetch(path);
    };

    async function timedDownload(part, signal, report, attempt, partial, smallResponses, inGame) {
        const controller = new AbortController();
        const cancel = () => controller.abort();
        signal.addEventListener('abort', cancel, {once: true});
        if (signal.aborted) cancel();
        let timer;
        const watchdog = (firstByte = false) => {
            clearTimeout(timer);
            timer = setTimeout(cancel, inGame ? 12000 : (firstByte ? 25000 : 40000) + 10000 * attempt);
        };
        try {
            watchdog(true);
            const nativeStream = !!window.aiproNativeStreaming;
            // TagClaw serves byte ranges at the original immutable chunk URL.
            // The hosted Web worker uses its own /_resume route instead.
            const start = partial.loaded;
            const end = !nativeStream && smallResponses ? Math.min(part.bytes, start + 192 * 1024) : part.bytes;
            const bounded = end < part.bytes;
            const ranged = start > 0 || bounded;
            const headers = ranged ? {Range: 'bytes=' + start + '-' + (bounded ? end - 1 : '')} : {};
            const url = ranged && !nativeStream ? part.url.replace('/payload/sha256/', '/_resume/sha256/') +
                '?from=' + start + (bounded ? '&end=' + end : '') : part.url;
            const response = await fetch(url, {signal: controller.signal, credentials: nativeStream ? 'same-origin' : 'omit', headers, cache: attempt ? 'reload' : 'default'});
            if (!response.ok || !response.body) {
                if (start && response.status === 416) partial.loaded = 0;
                throw new Error('HTTP ' + response.status);
            }
            if (response.status === 206) {
                const expected = 'bytes ' + start + '-' + (end - 1) + '/' + part.bytes;
                if (response.headers.get('Content-Range') !== expected) {
                    partial.loaded = 0;
                    void response.body.cancel().catch(() => {});
                    throw new Error('Invalid download range');
                }
            } else {
                partial.loaded = 0;
            }
            const data = partial.data;
            const reader = response.body.getReader();
            const limit = response.status === 206 ? end : part.bytes;
            let loaded = partial.loaded;
            try {
                while (true) {
                    const {value, done} = await reader.read();
                    if (done) break;
                    watchdog();
                    if (loaded + value.length > limit) throw new Error('Unexpected download length');
                    data.set(value, loaded);
                    loaded += value.length;
                    partial.loaded = loaded;
                    report(loaded, value.length);
                }
                if (loaded !== limit) throw new Error('Incomplete download');
            } finally {
                if (loaded !== limit) void reader.cancel().catch(() => {});
                reader.releaseLock();
            }
        } finally {
            clearTimeout(timer);
            signal.removeEventListener('abort', cancel);
        }
    }

    class CorruptChunk extends Error {}

    async function unpack(part, bytes, paged = false) {
        if (bytes.byteLength !== part.bytes) throw new Error('Unexpected download length');
        const digest = await crypto.subtle.digest('SHA-256', bytes);
        const hex = Array.from(new Uint8Array(digest), byte => byte.toString(16).padStart(2, '0')).join('');
        if (hex !== part.sha256) throw new CorruptChunk('Download checksum mismatch');
        // Small pages are inflated lazily. Studio also has 6–16 MiB pages.
        // Inflate those asynchronously while downloading, never inside a
        // synchronous Godot filesystem read on the browser main thread.
        if (paged && part.gzip && part.length <= 2 * 1024 * 1024) return bytes;
        const content = part.gzip
            ? new Uint8Array(await new Response(new Blob([bytes]).stream().pipeThrough(new DecompressionStream('gzip'))).arrayBuffer())
            : bytes;
        if (content.length !== part.length) throw new Error('Unexpected unpacked length');
        return content;
    }

    const wait = ms => new Promise(resolve => setTimeout(resolve, ms));
    let payloadCache;
    async function openPayloadCache() {
        // Keep verified chunks as byte views. Only Cache Storage needs a Response.
        const storage = await Promise.resolve().then(() => caches.open('aipro-game-payload-v1')).catch(() => null);
        const legacy = storage && {
            async match(url) {
                const hit = await storage.match(url);
                return hit ? new Uint8Array(await hit.arrayBuffer()) : null;
            },
            async put(url, bytes) { await storage.put(url, new Response(bytes)); },
            delete(url) { return storage.delete(url); },
        };
        if (!appleMobile || typeof indexedDB === 'undefined') return legacy;
        const db = await new Promise(resolve => {
            const request = indexedDB.open('aipro-game-payload-v1', 1);
            request.onupgradeneeded = () => request.result.createObjectStore('chunks');
            request.onsuccess = () => resolve(request.result);
            request.onerror = request.onblocked = () => resolve(null);
        }).catch(() => null);
        if (!db) return legacy;
        db.onversionchange = () => { db.close(); payloadCache = null; };
        const access = (mode, operation) => new Promise((resolve, reject) => {
            const tx = db.transaction('chunks', mode);
            const req = operation(tx.objectStore('chunks'));
            tx.oncomplete = () => resolve(req.result);
            tx.onabort = tx.onerror = () => reject(tx.error || Error('Payload storage failed'));
        });
        return {
            async match(url) {
                const bytes = await access('readonly', store => store.get(url)).catch(() => null);
                return bytes ? new Uint8Array(bytes) : legacy?.match(url);
            },
            async put(url, bytes) {
                const buffer = bytes.byteLength === bytes.buffer.byteLength ? bytes.buffer : bytes.slice().buffer;
                try { await access('readwrite', store => store.put(buffer, url)); }
                catch { await legacy?.put(url, bytes); }
            },
            async delete(url) {
                await access('readwrite', store => store.delete(url)).catch(() => {});
                await legacy?.delete(url);
            },
        };
    }

    // Storage can stall indefinitely (particularly after a tab resumes on iOS).
    // Cache failures must never hold the world or the next collision zone hostage.
    let cacheStalled = false;
    let pendingWrites = 0;
    async function cachedOperation(operation) {
        if (cacheStalled) return null;
        let timer;
        try {
            return await Promise.race([operation(), new Promise(resolve => {
                timer = setTimeout(() => { cacheStalled = true; resolve(null); }, 1800);
            })]);
        } catch { return null; }
        finally { clearTimeout(timer); }
    }
    function remember(cache, part, bytes) {
        // Do not retain an unbounded queue of pack copies on slow storage.
        if (!cache || cacheStalled || pendingWrites >= 8) return;
        pendingWrites++;
        void cachedOperation(() => cache.put(part.url, bytes)).finally(() => { pendingWrites--; });
    }

    // Maps, the shared world and optional art can all be requested together.
    // A browser can leave fetch() waiting for a connection longer than our
    // idle timeout on a healthy slow link. Count transfers, not just packs.
    const waitingTransfers = [];
    const transferLimit = 5;
    let transfers = 0;
    function pumpTransfers() {
        while (waitingTransfers.length && transfers < transferLimit) {
            // Re-evaluate promotions (e.g. a prefetched town just entered).
            // FIFO within each priority, with capacity left for urgent maps.
            let next = 0;
            for (let i = 1; i < waitingTransfers.length; i++) {
                if (waitingTransfers[i].priority() < waitingTransfers[next].priority()) next = i;
            }
            if (transfers + waitingTransfers[next].priority() >= transferLimit) return;
            const [request] = waitingTransfers.splice(next, 1);
            request.signal.removeEventListener('abort', request.cancel);
            transfers++;
            request.start();
        }
    }
    async function transfer(signal, priority, run) {
        if (!priority) return run(); // Initial engine and boot, before map requests.
        if (signal.aborted) throw Error('Cancelled');
        await new Promise((start, reject) => {
            const request = {start, priority, signal, cancel() {
                waitingTransfers.splice(waitingTransfers.indexOf(request), 1);
                reject(Error('Cancelled'));
            }};
            signal.addEventListener('abort', request.cancel, {once:true});
            waitingTransfers.push(request);
            pumpTransfers();
        });
        try {
            if (signal.aborted) throw Error('Cancelled');
            return await run();
        } finally {
            transfers--;
            pumpTransfers();
        }
    }

    // A group of stalled transfers shares one timer. Going online or choosing
    // Retry now cancels it before releasing the pending work.
    function mapRetryTimer(resume) {
        let timer, delay = 2000, retryAt = 0;
        function cancel() {
            clearTimeout(timer);
            timer = undefined;
            retryAt = 0;
        }
        function schedule() {
            if (timer !== undefined || navigator.onLine === false) return;
            retryAt = performance.now() + delay;
            timer = setTimeout(() => {
                timer = undefined;
                retryAt = 0;
                if (navigator.onLine !== false) resume();
            }, delay);
            delay = Math.min(delay * 2, 30000);
        }
        return {
            schedule, cancel,
            seconds: () => Math.max(0, Math.ceil((retryAt - performance.now()) / 1000)),
            reset() { cancel(); delay = 2000; }
        };
    }

    const startupLanes = () => window.aiproNativeStreaming && !mobileWeb ? 6 : 4;
    async function download(build, progress, {
        lanes = startupLanes(), inGame = false, priority = inGame ? () => 0 : null, waitForRetry
    } = {}) {
        // Local exports serve whole region packs directly from the loopback server.
        if (build.length === 1 && build[0].localUrl) {
            const pack = build[0];
            const started = performance.now();
            const partial = {data:new Uint8Array(pack.size), loaded:0};
            const {signal} = new AbortController();
            let retries = 0;
            while (partial.loaded < pack.size) {
                try {
                    await transfer(signal, priority, () => timedDownload({url:pack.localUrl, bytes:pack.size}, signal,
                        loaded => progress(loaded, pack.size, false, {cached:0, retries, rate:loaded * 1000 / Math.max(1, performance.now() - started)}),
                        retries, partial, false, true));
                } catch (error) {
                    if (!waitForRetry) throw error;
                    if (partial.loaded >= pack.size) partial.loaded = 0;
                    retries++;
                    await waitForRetry();
                }
            }
            pack.buffer = partial.data;
            return;
        }
        const jobs = [];
        const abort = new AbortController();
        const cache = await (payloadCache ??= cachedOperation(openPayloadCache));
        let cached = 0;
        const total = build.reduce((sum, file) => sum + file.parts.reduce((n, p) => n + p.bytes, 0), 0);
        for (const file of build) {
            if (file.paged) file.pages = [];
            else if (file.stream) file.blocks = [];
            else file.buffer = new Uint8Array(file.size);
            const store = (part, index, content, wire) => {
                if (file.paged) {
                    file.pages[index] = {length:part.length, gzip:part.gzip && wire === content, bytes:content};
                    return;
                }
                if (file.stream) file.blocks[index] = content;
                else file.buffer.set(content, part.offset);
            };
            const reused = new Set();
            for (const old of cache && !file.paged ? file.legacy || [] : []) {
                try {
                    const hit = await cachedOperation(() => cache.match(old.url));
                    if (!hit) continue;
                    const raw = await unpack(old, hit);
                    file.parts.forEach((part, index) => {
                        if (part.offset < old.offset || part.offset >= old.offset + old.length) return;
                        const start = part.offset - old.offset;
                        store(part, index, raw.subarray(start, start + part.length));
                        reused.add(index);
                        cached += part.bytes;
                    });
                    progress(cached,total,false,{cached, rate:0, retries:0});
                } catch { /* Fall back to individually verified chunks. */ }
            }
            const batches = new Map((file.bundles || []).map(bundle => [bundle.first, bundle]));
            for (let i = 0; i < file.parts.length;) {
                const bundle = batches.get(i);
                const end = i + (bundle?.count || 1);
                const entries = [];
                for (let index = i; index < end; index++) {
                    const part = file.parts[index];
                    if (!reused.has(index)) entries.push({part, paged:file.paged, store: (content, wire) => store(part,index,content,wire)});
                }
                if (entries.length) jobs.push({entries, bundle: entries.length === bundle?.count ? bundle : null});
                i = end;
            }
        }
        const pending = new Map();
        let completed = cached;
        let cursor = 0;
        let retrying = 0;
        let retries = 0;
        let batchFailures = 0;
        const buckets = new Map();
        const report = (bytes = 0) => {
            const now = Math.floor(performance.now() / 1000);
            buckets.set(now, (buckets.get(now) || 0) + bytes);
            for (const sec of buckets.keys()) if (sec <= now - 10) buckets.delete(sec);
            const rate = [...buckets.values()].reduce((a,b) => a+b,0) / 10;
            progress(completed + [...pending.values()].reduce((sum,n) => sum+n,0), total, retrying > 0, {cached,rate,retries});
        };
        async function restore({part, paged, store}) {
            if (cache) {
                try {
                    const wire = await cachedOperation(() => cache.match(part.url));
                    if (wire) {
                        store(await unpack(part, wire, paged), wire);
                        completed += part.bytes;
                        cached += part.bytes;
                        report();
                        return true;
                    }
                } catch {
                    await cachedOperation(() => cache.delete(part.url));
                }
            }
            return false;
        }
        async function load({part, paged, store, partial = {data: new Uint8Array(part.bytes), loaded: 0}}) {
            let attempt = 0;
            let furthest = partial.loaded;
            while (true) {
                if (abort.signal.aborted) throw new Error('Cancelled');
                let transferring = true;
                try {
                    await transfer(abort.signal, priority, () => timedDownload(part, abort.signal, (loaded, delta) => {
                        pending.set(part.url, loaded);
                        report(delta);
                    }, attempt, partial, batchFailures >= 2 || attempt >= 2, inGame));
                    transferring = false;
                    if (partial.loaded < part.bytes) {
                        if (partial.loaded > furthest) {
                            furthest = partial.loaded;
                            attempt = 0;
                        }
                        continue;
                    }
                    partial.loaded = 0;
                    const bytes = partial.data;
                    store(await unpack(part, bytes, paged), bytes);
                    completed += part.bytes;
                    pending.delete(part.url);
                    report();
                    remember(cache, part, bytes);
                    return;
                } catch (error) {
                    if (partial.loaded >= part.bytes) partial.loaded = 0;
                    pending.set(part.url, partial.loaded);
                    if (partial.loaded > furthest) {
                        furthest = partial.loaded;
                        attempt = 0;
                    } else attempt++;
                    if (abort.signal.aborted) throw error;
                    const stalled = attempt >= (inGame ? 3 : 5) ||
                        (inGame && (error.name === 'AbortError' || navigator.onLine === false));
                    if (stalled) {
                        // Keep the partially received chunk and all verified pages
                        // alive even in sandboxed frames without Cache Storage.
                        if (!waitForRetry || !(transferring || error instanceof CorruptChunk)) throw error;
                        retries++;
                        await waitForRetry();
                        continue;
                    }
                    retries++;
                    retrying++;
                    report();
                    await wait((inGame ? 180 : 600) * 2 ** attempt + Math.random() * 250);
                    retrying--;
                }
            }
        }
        // Commit each verified part immediately so an interrupted batch only retries its unfinished tail.
        async function loadBundle(bundle, missing) {
            const controller = new AbortController();
            const cancel = () => controller.abort();
            abort.signal.addEventListener('abort', cancel, {once:true});
            let timer, reader, buffer, offset = 0;
            const touch = () => { clearTimeout(timer); timer = setTimeout(cancel, inGame ? 8000 : 15000); };
            try {
                if (abort.signal.aborted) return;
                touch();
                const response = await fetch(bundle.url, {credentials: window.aiproNativeStreaming ? 'same-origin' : 'omit', signal:controller.signal});
                if (!response.ok || !response.body) throw Error('Bundle unavailable');
                reader = response.body.getReader();

                while (missing.length) {
                    const {value, done} = await reader.read();
                    if (done) throw Error('Incomplete bundle');
                    touch();
                    let consumed = 0;
                    while (consumed < value.length && missing.length) {
                        const {part, paged, store} = missing[0];
                        buffer ??= new Uint8Array(part.bytes);
                        const length = Math.min(value.length - consumed, buffer.length - offset);
                        buffer.set(value.subarray(consumed, consumed + length), offset);
                        consumed += length;
                        offset += length;
                        pending.set(bundle.url, offset);
                        report(length);
                        if (offset === buffer.length) {
                            const content = await unpack(part, buffer, paged);
                            store(content, buffer);
                            completed += part.bytes;
                            pending.delete(bundle.url);
                            missing.shift();
                            remember(cache, part, buffer);
                            offset = 0;
                            buffer = null;
                        }
                    }
                }
            } catch {
                if (offset > 0 && offset < buffer.length) missing[0].partial = {data:buffer, loaded:offset};
                if (!abort.signal.aborted) {
                    retries++;
                    batchFailures++;
                }
            } finally {
                clearTimeout(timer);
                pending.delete(bundle.url);
                abort.signal.removeEventListener('abort', cancel);
                if (reader) {
                    if (missing.length) void reader.cancel().catch(() => {});
                    reader.releaseLock();
                }
            }
        }
        async function lane() {
            while (cursor < jobs.length && !abort.signal.aborted) {
                const {entries, bundle} = jobs[cursor++];
                const missing = [];
                for (const entry of entries) if (!await restore(entry)) missing.push(entry);
                if (bundle && batchFailures < 2 && missing.length === entries.length)
                    await transfer(abort.signal, priority, () => loadBundle(bundle, missing));
                for (const entry of missing) await load(entry);
            }
        }
        const ticker = setInterval(report, 1000);
        try {
            report();
            await Promise.all(Array.from({length: lanes}, lane));
        } catch (error) {
            abort.abort();
            for (const file of build) {
                delete file.pages;
                delete file.buffer;
                delete file.blocks;
            }
            throw error;
        } finally {
            clearInterval(ticker);
        }
    }

    function details(stats) {
        return ' · ' + message('已缓存 ', 'Cached ') + mib(stats.cached) + ' MiB · ' +
            Math.round(stats.rate / 1024) + ' KiB/s' + (stats.retries ? ' · ' + message('重试 ', 'Retries ') + stats.retries : '');
    }

    const pagePacks = mobileWeb && typeof window.aiproMountPack === 'function' && !!window.pako;
    function mount(engine, path, file) {
        engine.copyToFS(path, file.paged ? file : file.buffer.buffer);
        delete file.buffer;
        delete file.pages;
    }

    function setupRegions(engine) {
        const states = new Map();
        const regions = window.aiproRegions || {};
        window.aiproRegionDependencies = key => regions[key]?.requires || [];
        const urgentQueue = [];
        const prefetchQueue = [];
        const speculative = new Set();
        const required = new Set();
        const failedAt = new Map();
        const received = new Map();
        const source = key => (mobileWeb && regions['mobile-' + key]) || regions[key];
        readArrival = keys => {
            let loaded = 0, total = 0, pending = 0;
            for (const key of keys) {
                const pack = source(key);
                const size = pack.localUrl ? pack.size : pack.parts.reduce((sum,p) => sum + p.bytes, 0);
                total += size;
                if (states.get(key) === 'ready') loaded += size;
                else {
                    pending++;
                    loaded += Math.min(received.get(key)?.bytes || 0, size);
                }
            }
            return {loaded,total,pending,failed:!!retry};
        };
        let active = 0;
        const maxActive = mobileWeb ? 3 : 6;
        const regionLanes = mobileWeb ? 2 : 4;
        let retry;

        const interrupted = new Set();
        const reconnect = mapRetryTimer(() => retryFailed(true));
        function retryFailed(automatic = false) {
            reconnect.cancel();
            retry?.remove();
            retry = null;
            for (const key of failedAt.keys()) {
                if (automatic && !interrupted.has(key)) continue;
                failedAt.delete(key);
                states.delete(key);
                if (required.has(key)) window.aiproRegionStatus(key);
            }
            showRetry();
        }
        function failed(key, network = false) {
            states.set(key, 'failed');
            failedAt.set(key, performance.now());
            if (!required.has(key)) return;
            if (network) {
                interrupted.add(key);
                reconnect.schedule();
            } else interrupted.delete(key);
            showRetry();
        }
        function showRetry() {
            const pending = [...failedAt.keys()].filter(key => required.has(key));
            if (!pending.length) return;
            const automatic = pending.some(key => interrupted.has(key));
            const label = automatic ? message('区域下载将自动重试 · 立即重试','Retrying area download automatically · Retry now')
                : message('区域资源无法打开，点击重试','Could not open area. Tap to retry.');
            if (retry) {
                retry.textContent = label;
                return;
            }
            // One action retries the destination and every failed dependency.
            retry = document.createElement('button');
            retry.id = 'aipro-region-retry';
            retry.type = 'button';
            retry.style.cssText = 'position:fixed;z-index:12;left:50%;top:18%;transform:translate(-50%,-50%);padding:12px 20px;background:#19172f;color:#fff;border:1px solid #8174aa;border-radius:10px;font:15px system-ui;cursor:pointer;box-shadow:0 8px 24px rgba(0,0,0,.45)';
            retry.textContent = label;
            retry.onclick = () => retryFailed();
            document.body.appendChild(retry);
        }
        function priority(key) {
            if (required.has(key)) return 0;
            return /^(zone|town|kit)-/.test(key) ? 1 : 2;
        }
        function enqueueUrgent(key) {
            const prefIdx = prefetchQueue.indexOf(key);
            if (prefIdx !== -1) prefetchQueue.splice(prefIdx, 1);
            if (urgentQueue.includes(key)) return;
            const index = urgentQueue.findIndex(queued => priority(queued) > priority(key));
            if (index < 0) urgentQueue.push(key);
            else urgentQueue.splice(index, 0, key);
        }
        function pump() {
            while (active < maxActive) {
                // On mobile, a model or music download can span several
                // seconds. Leave room for the next terrain AND an urgent
                // door/border even if both background transfers stall.
                const rank = priority(urgentQueue[0]);
                if (rank > 0 && active >= maxActive - 1) break;
                if (rank === 2 && mobileWeb && active > 0) break;
                const key = urgentQueue.shift() || prefetchQueue.shift();
                if (!key) break;
                // Each attempt owns its buffers. A cancelled lane may finish after a retry.
                const pack = {...source(key)};
                const progress = {bytes:0};
                received.set(key, progress);
                pack.paged = pagePacks && !pack.localUrl;
                active++;
                let downloading = true;
                download([pack], bytes => { progress.bytes = bytes; }, {
                    lanes: regionLanes, inGame: true, priority: () => priority(key)
                }).then(() => {
                    downloading = false;
                    if (interrupted.delete(key) && !interrupted.size) reconnect.reset();
                    mount(engine, 'index-' + key + '.pck', pack);
                    states.set(key, 'ready');
                }).catch(error => {
                    console.warn('[AIPRO region download]', key, error);
                    if (speculative.has(key)) states.delete(key);
                    else failed(key, downloading);
                }).finally(() => {
                    if (received.get(key) === progress) received.delete(key);
                    speculative.delete(key);
                    active--;
                    pump();
                });
            }
        }
        window.aiproRegionFailed = failed;
        window.addEventListener('online', () => retryFailed());
        window.aiproPrefetchRegion = key => {
            if (mobileWeb || !regions[key] || states.has(key)) return;
            speculative.add(key);
            states.set(key, 'loading');
            if (/^(town|zone)-/.test(key)) prefetchQueue.unshift(key);
            else prefetchQueue.push(key);
            pump();
        };
        window.aiproRegionStatus = (key, optional = false) => {
            if (!regions[key]) return 'bundled';
            if (arrival && !optional && states.get(key) !== 'ready' && /^(zone|town|kit)-/.test(key))
                arrival.keys.add(key);
            const promoted = !optional && !required.has(key);
            if (promoted) {
                required.add(key);
                pumpTransfers();
            }
            if (failedAt.has(key) && (promoted || (optional && !required.has(key) &&
                performance.now() - failedAt.get(key) >= 15000))) {
                failedAt.delete(key);
                states.delete(key);
            }
            const wasSpeculative = speculative.delete(key);
            if (!states.has(key)) {
                states.set(key, 'loading');
                enqueueUrgent(key);
                pump();
            } else if (wasSpeculative && prefetchQueue.includes(key)) {
                enqueueUrgent(key);
                pump();
            } else if (promoted && urgentQueue.includes(key)) {
                urgentQueue.splice(urgentQueue.indexOf(key), 1);
                enqueueUrgent(key);
                pump();
            }
            return states.get(key);
        };
    }

    function setupWorldDownload(engine, world) {
        world.paged = pagePacks && !world.localUrl;
        const panel = document.createElement('div');
        panel.setAttribute('role', 'status');
        panel.style.cssText = 'position:fixed;z-index:10;inset:auto 0 9%;width:min(90%,26rem);margin:auto;text-align:center;background:#19172f;color:#fff;border:1px solid #8174aa;border-radius:12px;padding:14px;font:16px system-ui;box-sizing:border-box';
        const text = document.createElement('div');
        const bar = document.createElement('progress');
        bar.style.cssText = 'width:100%;margin-top:8px';
        const retry = document.createElement('button');
        retry.type = 'button';
        retry.hidden = true;
        retry.textContent = message('立即重试', 'Retry now');
        retry.style.cssText = 'margin-top:10px;padding:8px 16px;cursor:pointer';
        panel.append(text, bar, retry);
        window.aiproStagedWorld = true;
        window.aiproWorldReady = false;
        let waitingForWorld = false;
        window.aiproRequireWorld = () => {
            waitingForWorld = true;
            if (window.aiproWorldReady) markLaunch(true);
            else if (window.aiproAutoResume) {
                setTimeout(() => { if (waitingForWorld && !window.aiproWorldReady) document.body.appendChild(panel); }, 2500);
            } else document.body.appendChild(panel);
        };
        window.aiproWorldMounted = () => {
            waitingForWorld = false;
            panel.remove();
            markLaunch(false, 20000);
        };
        let active = false;
        let pendingRetry, wake;
        const reconnect = mapRetryTimer(resumeTransfers);
        function resumeTransfers() {
            reconnect.cancel();
            retry.hidden = true;
            pendingRetry = null;
            wake?.();
            wake = null;
        }
        function waitForRetry() {
            if (!pendingRetry) {
                pendingRetry = new Promise(resolve => { wake = resolve; });
                retry.hidden = false;
                reconnect.schedule();
            }
            showInterruption();
            return pendingRetry;
        }
        function showInterruption() {
            const seconds = reconnect.seconds();
            if (navigator.onLine === false)
                text.textContent = message('网络已断开，联网后自动继续。', 'Offline. Download will resume when connected.');
            else if (seconds > 0)
                text.textContent = message(`地图下载中断，${seconds} 秒后自动重试`, `World download interrupted. Retrying automatically in ${seconds}s`);
            else
                text.textContent = message('正在自动重试…', 'Retrying automatically…');
        }
        function retryNow() {
            if (pendingRetry) resumeTransfers();
            else if (!retry.hidden) void loadWorld();
        }
        async function loadWorld() {
            if (active || window.aiproWorldReady) return;
            active = true;
            retry.hidden = true;
            try {
                const attempt = {...world};
                await download([attempt], (loaded, total, retrying, stats) => {
                    bar.max = total;
                    bar.value = loaded;
                    if (pendingRetry) return showInterruption();
                    text.textContent = (retrying ? message('正在重试 · ', 'Retrying · ') : '') +
                        message('正在加载冒险地图 ', 'Downloading the world ') + mib(loaded) + ' / ' + mib(total) + ' MiB' + details(stats);
                }, {inGame: true, waitForRetry});
                text.textContent = message('正在打开地图…', 'Opening the world…');
                markLaunch(true);
                mount(engine, 'index-world.pck', attempt);
                window.aiproWorldReady = true;
                if (!waitingForWorld) markLaunch(false);
            } catch (error) {
                resumeTransfers();
                markLaunch(false);
                console.error('[AIPRO world download]', error);
                text.textContent = message('地图校验或打开失败，请重试。', 'Could not verify or open the world. Retry to continue.');
                retry.hidden = false;
            } finally {
                reconnect.reset();
                active = false;
            }
        }
        retry.addEventListener('click', retryNow);
        window.addEventListener('online', retryNow);
        // An embedded page can miss the online event while frozen.
        window.addEventListener('pageshow', () => {
            if (pendingRetry && navigator.onLine !== false) resumeTransfers();
        });
        let fallback;
        window.aiproWorldMountFailed = () => {
            window.aiproWorldReady = false;
            text.textContent = message('地图无法打开，请重试。', 'Could not open the world. Retry to continue.');
            retry.hidden = false;
            if (fallback) return;
            const full = document.createElement('a');
            const url = new URL(location.href);
            if (!window.aiproNativeStreaming) url.searchParams.set('full', '1');
            if (launchAction) url.hash = new URLSearchParams({play: launchAction}).toString();
            full.href = url.href;
            full.textContent = window.aiproNativeStreaming ? message('重新加载游戏', 'Reload game') : message('加载完整包', 'Load full game');
            full.style.cssText = 'color:white;margin-left:1em';
            fallback = full;
            panel.appendChild(full);
            document.body.appendChild(panel);
        };
        return loadWorld;
    }

    window.aiproStartLocalGame = async function (engine, options, packs) {
        const {boot, world, ...regions} = packs;
        window.aiproRegions = regions;
        setupRegions(engine);
        const loadWorld = setupWorldDownload(engine, world);
        await engine.startGame({...options, mainPack: boot.localUrl,
            fileSizes: {...engine.config.fileSizes, [boot.localUrl]: boot.size}});
        void loadWorld();
    };

    window.aiproStartGame = async function (engine, config, originalOptions) {
        const progress = document.getElementById('status-progress');
        progress.after(output);
        setupRecovery();
        setupDisplayRecovery();
        if (hasInterruptedLaunch()) {
            throw new Error(message('手机上次中断了游戏启动。请点下方重试。', 'The previous mobile launch was interrupted. Select Retry loading to try again.'));
        }
        launchAction = window.aiproLaunchAction;
        try {
            if (window.aiproNativeStreaming && !window.DecompressionStream)
                throw new Error(message('请更新浏览器以使用按需加载。', 'Update your browser to use on-demand loading.'));
            if (!window.aiproNativeStreaming && (!window.DecompressionStream || new URLSearchParams(location.search).has('full'))) {
                markLaunch(true);
                await engine.startGame(originalOptions);
                markLaunch(false, 15000);
                return;
            }
            const build = window.aiproBuildPayload;
            if (!Array.isArray(build) || ![2, 3].includes(build.length)) throw new Error('Missing game payload');
            if (mobileWeb && build.length === 3) {
                (window.aiproMobileCore || []).forEach((pack, index) => {
                    if (pack) build[index + 1] = pack;
                });
            }
            build[0].stream = mobileWeb;
            build[1].paged = pagePacks;
            await download(build.slice(0, 2), (loaded, total, retrying, stats) => {
                if (window.aiproNativeStreaming && window.parent !== window) {
                    try { window.parent.postMessage({type:'tagclaw-load-progress',loaded,total}, location.origin === 'null' ? '*' : location.origin); } catch {}
                }
                progress.max = total;
                progress.value = loaded;
                output.textContent = (retrying ? message('正在重试网络连接 · ', 'Retrying connection · ') : '') +
                    message('加载游戏资源 ', 'Downloading game files ') + mib(loaded) + ' / ' + mib(total) + ' MiB' + details(stats);
            });
            output.textContent = message('正在启动游戏…', 'Starting the game…');
            progress.removeAttribute('value');
            markLaunch(true);
            const wasm = build[0];
            if (wasm.stream) {
                const blocks = wasm.blocks;
                delete wasm.blocks;
                let offset = 0;
                engineResponse = new Response(new ReadableStream({
                    pull(controller) {
                        const next = blocks[offset];
                        if (next) {
                            delete blocks[offset++];
                            controller.enqueue(next);
                        } else controller.close();
                    },
                }), {headers: {'Content-Type': 'application/wasm'}});
            } else {
                engineResponse = new Response(wasm.buffer, {headers: {'Content-Type': 'application/wasm'}});
                delete wasm.buffer;
            }
            await engine.init(config.executable);
            // The patched web export transfers this ArrayBuffer straight into MEMFS.
            mount(engine, 'index.pck', build[1]);
            setupRegions(engine);
            const loadWorld = build[2] && setupWorldDownload(engine, build[2]);
            await engine.start({args: ['--main-pack', 'index.pck', ...config.args]});
            markLaunch(false, 15000);
            if (loadWorld) {
                if (mobileWeb) requestAnimationFrame(() => requestAnimationFrame(loadWorld));
                else void loadWorld();
            }
        } catch (error) {
            markLaunch(false);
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
            markLaunch(false);
            location.reload();
        });
        notice.appendChild(retry);
        const mobileWeb = appleMobile || /Android/i.test(navigator.userAgent);
    if (mobileWeb) {
            const title = document.createElement('a');
            const url = new URL(location.href);
            url.hash = '';
            url.searchParams.set('title', '1');
            title.href = url.href;
            title.textContent = message('返回标题', 'Return to title');
            title.style.cssText = 'display:block;color:inherit;margin-top:.75em';
            title.addEventListener('click', () => markLaunch(false));
            notice.appendChild(title);
        }
    };
})();
