(() => {
    if (!/Android|iPhone|iPod|iPad/i.test(navigator.userAgent) &&
        !(navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1)) return;
    const key = 'aipro-device-report-v1';
    function read(storage, name) {
        try { return JSON.parse(window[storage].getItem(name)); } catch { return null; }
    }
    function write(storage, name, value) {
        try { window[storage].setItem(name, JSON.stringify(value)); } catch { /* optional storage */ }
    }
    const previous = read('sessionStorage', key) || read('localStorage', key);
    const navigation = performance.getEntriesByType('navigation')[0]?.type || 'unknown';
    const run = {build:location.pathname.split('/')[2], start:new Date().toISOString(),
        navigation, discarded:typeof document.wasDiscarded === 'boolean' ? document.wasDiscarded : null, events:[]};
    const suspect = previous && (navigation === 'reload' || run.discarded ||
        (!previous.exited && Date.now() - previous.last < 15 * 60 * 1000));
    if (suspect) write('localStorage', key + '-incident', previous);
    function persist() {
        run.last = Date.now();
        write('sessionStorage', key, run);
        write('localStorage', key, run);
    }
    function note(event) {
        run.events.push([new Date().toISOString(), event]);
        if (run.events.length > 40) run.events.shift();
        persist();
    }
    window.aiproReportStage = note;
    let awaitingCheckpoint = false;
    window.aiproBattlePrint = (...args) => {
        console.log(...args);
        const line = String(args[0]);
        if (line.startsWith('[battle] fight!')) note('battle/fighting');
        if (/^\[battle\] end: (won|lost|caught|fled|aborted)$/.test(line)) {
            run.lastBattle = {time:new Date().toISOString(), result:line.slice(14)};
            awaitingCheckpoint = true;
            note('battle/end/' + run.lastBattle.result);
        }
    };
    window.aiproCheckpointRecorded = () => {
        if (!awaitingCheckpoint) return;
        awaitingCheckpoint = false;
        note('battle/first-safe-checkpoint');
    };
    note('page-open');
    setInterval(() => { if (!document.hidden) persist(); }, 10000);
    document.addEventListener('visibilitychange', () => note(document.visibilityState));
    for (const type of ['webglcontextlost','webglcontextrestored'])
        document.addEventListener(type, () => note(type), true);
    window.addEventListener('pagehide', () => { run.exited = true; note('pagehide'); });
    window.addEventListener('pageshow', e => { if (e.persisted) { run.exited = false; note('pageshow-cache'); } });
    window.addEventListener('error', e => note('error/' + (e.error?.name || 'resource') + '/' + (e.lineno || 0)));
    window.addEventListener('unhandledrejection', e => note('rejection/' + (e.reason instanceof Error ? e.reason.name : 'unknown')));
    document.addEventListener('DOMContentLoaded', () => {
        const canvas = document.getElementById('canvas');
        if (canvas) {
            document.documentElement.style.overscrollBehaviorX = 'none';
            document.body.style.overscrollBehaviorX = 'none';
            canvas.addEventListener('touchstart', event => {
                const x = event.changedTouches[0]?.clientX;
                if (event.cancelable && (x <= 24 || x >= innerWidth - 24)) {
                    event.preventDefault();
                    note('canvas/edge-touch');
                }
            }, {passive:false});
        }
        const button = document.createElement('button');
        button.type = 'button';
        button.textContent = suspect ? '查看重启记录' : '运行记录';
        button.style.cssText = 'position:fixed;right:max(8px,env(safe-area-inset-right));top:max(6px,env(safe-area-inset-top));z-index:30;color:white;background:#273245;border:0;border-radius:5px;padding:5px 8px;font:12px system-ui';
        document.body.appendChild(button);
        button.onclick = () => {
            const dialog = document.createElement('dialog');
            const report = JSON.stringify({device:navigator.userAgent, standalone:navigator.standalone === true ||
                matchMedia('(display-mode: standalone)').matches, viewport:[innerWidth,innerHeight],
                lastIncident:read('localStorage', key + '-incident'), previous, current:run}, null, 2);
            const field = document.createElement('textarea');
            field.readOnly = true;
            field.value = report;
            field.setAttribute('aria-label','手机游戏故障报告');
            field.style.cssText = 'display:block;width:min(70vw,560px);height:40vh;margin-bottom:8px';
            const copy = document.createElement('button'), close = document.createElement('button');
            copy.textContent = '复制报告';
            copy.onclick = async () => {
                try { await navigator.clipboard.writeText(report); copy.textContent = '已复制'; }
                catch { field.focus(); field.select(); copy.textContent = '请长按复制'; }
            };
            close.textContent = '返回游戏';
            close.onclick = () => dialog.close();
            dialog.onclose = () => dialog.remove();
            dialog.append(field, copy, close);
            document.body.appendChild(dialog);
            dialog.showModal();
        };
    });
})();
