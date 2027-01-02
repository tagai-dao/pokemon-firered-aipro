import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {gzipSync} from 'node:zlib';
import {readFile} from 'node:fs/promises';
import vm from 'node:vm';

const loader = await readFile(new URL('./public/game-loader.js', import.meta.url), 'utf8');
const bytes = new Uint8Array(64000).fill(42);
const sha256 = createHash('sha256').update(bytes).digest('hex');
const part = {url:'/payload/sha256/' + sha256 + '.bin', bytes:bytes.length, offset:0,
    length:bytes.length, sha256, gzip:false};

for (const scenario of ['late first byte', 'slow trickle', 'broken connection', 'resume range', 'warm cache', 'previous release']) {
    test('startup with ' + scenario, async () => {
        const cached = new Map();
        const old = {...part, url:'/payload/previous/engine.bin'};
        if (scenario === 'previous release') cached.set(old.url, bytes);
        if (scenario === 'warm cache') cached.set(part.url, bytes);
        const file = {size:bytes.length, parts:[part], legacy:[old]};
        const window = {addEventListener(){}, DecompressionStream, aiproBuildPayload:[
            file, {size:0, parts:[]},
        ]};
        const element = {after(){}, setAttribute(){}, removeAttribute(){}};
        let clock = 0;
        let requests = 0;
        const cache = {
            match:async url => cached.has(url) ? new Response(cached.get(url)) : undefined,
            put:async (url,response) => cached.set(url,await response.arrayBuffer()),
        };
        const fetch = async (_url, options) => {
            requests++;
            if (scenario === 'late first byte') clock += 15000;
            if (requests === 2 && ['resume range','broken connection'].includes(scenario)) {
                assert.equal(options.headers.Range, 'bytes=128-');
                if (scenario === 'resume range') return new Response(bytes.subarray(128), {status:206,
                    headers:{'Content-Range':'bytes 128-63999/64000'}});
            }
            if (requests !== 1 || !['slow trickle','broken connection','resume range'].includes(scenario)) return new Response(bytes);
            let reads = 0;
            const reader = {
                async read() {
                    if (++reads === 2 && scenario !== 'slow trickle') throw Error('offline');
                    clock += 16000;
                    return reads <= bytes.length / 128 ? {value:bytes.subarray(0,128), done:false} : {done:true};
                },
                async cancel(){}, releaseLock(){},
            };
            return {ok:true, body:{getReader:()=>reader}};
        };
        vm.runInNewContext(loader, {window, document:{createElement:()=>element,getElementById:()=>element},
            navigator:{language:'en',userAgent:'Chrome'}, location:new URL('https://test.invalid/'),
            caches:{open:async()=>cache}, performance:{now:()=>clock,measure(){}}, crypto, fetch,
            URLSearchParams, AbortController, Response, Uint8Array, console, setTimeout, clearTimeout, setInterval, clearInterval});
        let started = false;
        await window.aiproStartGame({
            async init() {
                const data = await (await window.aiproFetchEngine('index.wasm')).arrayBuffer();
                assert.deepEqual(new Uint8Array(data),bytes);
            },
            copyToFS(){}, async start(){started=true;},
        }, {args:[]}, {});
        assert.equal(started,true);
        assert.equal(requests, {'late first byte':1, 'slow trickle':1,'broken connection':2,'resume range':2,
            'warm cache':0,'previous release':0}[scenario]);
    });
}

test('alternating disconnects and rejected ranges exhaust retries', async () => {
    const window = {addEventListener(){}, DecompressionStream,
        aiproBuildPayload:[{size:bytes.length, parts:[part]}, {size:0, parts:[]}]};
    const element = {after(){}, setAttribute(){}, removeAttribute(){}};
    const requests = [];
    const fetch = async (_url, options) => {
        requests.push(options.headers.Range || 'full');
        if (requests.length > 12) throw Error('mock request limit');
        if (options.headers.Range) return new Response(null, {status:416});
        let reads = 0;
        return {ok:true, status:200, body:{getReader:()=>({
            async read() {
                if (reads++ === 0) return {value:bytes.subarray(0,128), done:false};
                throw Error('connection lost');
            },
            async cancel(){}, releaseLock(){},
        })}};
    };
    vm.runInNewContext(loader, {window, document:{createElement:()=>element,getElementById:()=>element},
        navigator:{language:'en',userAgent:'Chrome'}, location:new URL('https://test.invalid/'),
        caches:{open:async()=>null}, performance, crypto, fetch,
        URLSearchParams, AbortController, Response, Uint8Array, console:{...console,error(){}},
        setTimeout:(fn,ms)=>setTimeout(fn,ms < 25000 ? 0 : ms), clearTimeout, setInterval, clearInterval});
    await assert.rejects(window.aiproStartGame({async init(){}, copyToFS(){}, async start(){}}, {args:[]}, {}),
        /Game loading failed/);
    assert.equal(requests.length, 6);
    assert.deepEqual(requests.slice(0,4), ['full','bytes=128-','full','bytes=128-']);
});

for (const recover of [true, false]) {
    test('ignored Range with interrupted 200 ' + (recover ? 'recovers' : 'exhausts retries'), async () => {
        const window = {addEventListener(){}, DecompressionStream,
            aiproBuildPayload:[{size:bytes.length, parts:[part]}, {size:0, parts:[]}]};
        const element = {after(){}, setAttribute(){}, removeAttribute(){}};
        const requests = [];
        const fetch = async (_url, options) => {
            requests.push(options.headers.Range || 'full');
            if (requests.length > 12) throw Error('mock request limit');
            if (recover && requests.length === 3) {
                assert.equal(options.headers.Range, 'bytes=128-');
                return new Response(bytes.subarray(128), {status:206, headers:{'Content-Range':'bytes 128-63999/64000'}});
            }
            let reads = 0;
            return {ok:true, status:200, body:{getReader:()=>({
                async read() {
                    if (reads++ === 0) return {value:bytes.subarray(0,128), done:false};
                    throw Error('connection lost');
                },
                async cancel(){}, releaseLock(){},
            })}};
        };
        vm.runInNewContext(loader, {window, document:{createElement:()=>element,getElementById:()=>element},
            navigator:{language:'en',userAgent:'Chrome'}, location:new URL('https://test.invalid/'),
            caches:{open:async()=>null}, performance, crypto, fetch,
            URLSearchParams, AbortController, Response, Uint8Array, console:{...console,error(){}},
            setTimeout:(fn,ms)=>setTimeout(fn,ms < 25000 ? 0 : ms), clearTimeout, setInterval, clearInterval});
        let started = false;
        const startup = window.aiproStartGame({async init(){
            assert.deepEqual(new Uint8Array(await (await window.aiproFetchEngine('index.wasm')).arrayBuffer()), bytes);
        }, copyToFS(){}, async start(){started=true;}}, {args:[]}, {});
        if (recover) await startup;
        else await assert.rejects(startup, /Game loading failed/);
        assert.equal(started, recover);
        assert.equal(requests.length, recover ? 3 : 6);
        assert.deepEqual(requests.slice(0,2), ['full','bytes=128-']);
    });
}

test('an interrupted bundle keeps the verified prefix and fetches only the missing part', async () => {
    const second = new Uint8Array(1200).fill(7);
    const digest = createHash('sha256').update(second).digest('hex');
    const next = {...part, url:'/payload/sha256/' + digest + '.bin', offset:bytes.length,
        bytes:second.length, length:second.length, sha256:digest};
    const file = {size:bytes.length + second.length, parts:[part,next], bundles:[{first:0,count:2,url:'/batch'}]};
    const window = {addEventListener(){},DecompressionStream,aiproBuildPayload:[file,{size:0,parts:[]}]};
    const element = {after(){}, setAttribute(){}, removeAttribute(){}};
    const requests = [], saved = [];
    const fetch = async (url, options) => {
        requests.push(url);
        if (url === '/batch') return new Response(Buffer.concat([bytes, second.subarray(0,73)]));
        if (url === next.url.replace('/payload/', '/_resume/') + '?from=73') {
            assert.equal(options.headers.Range, 'bytes=73-');
            return new Response(second.subarray(73), {status:206, headers:{'Content-Range':'bytes 73-1199/1200'}});
        }
        throw Error('Unexpected request');
    };
    vm.runInNewContext(loader, {window,document:{createElement:()=>element,getElementById:()=>element},
        navigator:{language:'en',userAgent:'Chrome'},location:new URL('https://test.invalid/'),
        caches:{open:async()=>({match:async()=>undefined,put:async url=>saved.push(url)})},
        performance,crypto,fetch,URLSearchParams,AbortController,Response,Uint8Array,console,
        setTimeout,clearTimeout,setInterval,clearInterval});
    let started = false;
    await window.aiproStartGame({async init(){
        const data = new Uint8Array(await (await window.aiproFetchEngine('index.wasm')).arrayBuffer());
        assert.deepEqual(data.subarray(0,bytes.length),bytes);
        assert.deepEqual(data.subarray(bytes.length),second);
    },copyToFS(){}, async start(){started=true;}}, {args:[]}, {});
    assert.equal(started,true);
    assert.deepEqual(requests,['/batch',next.url.replace('/payload/', '/_resume/') + '?from=73']);
    assert.deepEqual(saved,[part.url,next.url]);
});

test('iOS mounts verified pages directly from IndexedDB and falls back to Cache Storage on quota errors', async () => {
    const records = new Map(), legacy = new Map(), requests = [];
    let quotaFull = false;
    const db = {
        transaction() {
            const tx = {objectStore: () => ({
                get(key) { return {result:records.get(key)}; },
                put(data, key) {
                    if (quotaFull) throw Error('Quota exceeded');
                    records.set(key, data);
                    return {};
                },
                delete(key) { records.delete(key); return {}; },
            })};
            queueMicrotask(() => tx.oncomplete?.());
            return tx;
        },
    };
    const indexedDB = {open() {
        const request = {result:db};
        queueMicrotask(() => request.onsuccess());
        return request;
    }};
    const cache = {
        match:async url => legacy.has(url) ? new Response(legacy.get(url)) : undefined,
        put:async (url, response) => legacy.set(url, await response.arrayBuffer()),
        delete:async url => legacy.delete(url),
    };
    const next = {...part, url:part.url + '?next', offset:bytes.length};
    async function start() {
        const boot = {size:bytes.length * 2, parts:[part,next], bundles:[{first:0,count:2,url:'/batch'}]};
        const window = {addEventListener(){}, DecompressionStream, pako:{}, aiproMountPack(){},
            aiproBuildPayload:[{size:0,parts:[]},boot]};
        const element = {after(){}, setAttribute(){}, removeAttribute(){}};
        const document = {readyState:'loading', addEventListener(){}, createElement:()=>element, getElementById:()=>element};
        vm.runInNewContext(loader, {window, document, navigator:{language:'en',userAgent:'iPhone'},
            location:new URL('https://test.invalid/'), indexedDB, caches:{open:async()=>cache},
            performance, crypto, URLSearchParams, AbortController, ReadableStream, Response, Uint8Array, console,
            setTimeout:(...args)=>setTimeout(...args).unref(), clearTimeout, setInterval, clearInterval,
            fetch:async url => {requests.push(url); return new Response(url === '/batch' ? Buffer.concat([bytes,bytes]) : bytes);}});
        let pages;
        await window.aiproStartGame({async init(){}, copyToFS(path, pack){pages=pack.pages;}, async start(){}}, {args:[]}, {});
        assert.equal(pages.length,2);
        for (const page of pages) assert.deepEqual(page.bytes,bytes);
        return pages;
    }
    const cold = await start();
    assert.deepEqual(requests,['/batch']);
    // The fake DB retains the exact put argument and returns it on get, so both
    // identity checks detect unnecessary Response conversions around IndexedDB.
    assert.equal(records.get(part.url),cold[0].bytes.buffer);
    const warm = await start();
    assert.equal(warm[1].bytes.buffer,records.get(next.url));
    assert.deepEqual(requests,['/batch']);
    records.set(next.url,new ArrayBuffer(bytes.length));
    quotaFull = true;
    await start();
    assert.equal(records.has(next.url),false);
    assert.equal(legacy.has(next.url),true);
    await start();
    assert.deepEqual(requests,['/batch',next.url]);
});

test('mobile canvas follows browser chrome, safe insets and a stale viewport after rotation', () => {
    const viewport = {width:844, height:340, scale:1, offsetLeft:0, offsetTop:0, addEventListener(){}};
    const canvas = {style:{}};
    const window = {visualViewport:viewport, addEventListener(){}};
    const records = ['aipro-mobile-lifecycle-v1','aipro-device-report-v1','aipro-device-report-v1-incident'];
    const checkpoint = 'aipro-ios-checkpoint-v1:test-player';
    for (const store of ['localStorage','sessionStorage']) {
        const data = new Set([...records, checkpoint]);
        window[store] = {data, removeItem:key=>data.delete(key)};
    }
    const context = {
        navigator:{userAgent:'iPhone',language:'zh-CN'}, location:{pathname:'/'},
        window, innerWidth:844, innerHeight:390, performance:{getEntriesByType:()=>[]},
        document:{
            readyState:'complete', addEventListener(){}, body:{appendChild(){}},
            createElement:()=>({style:{},setAttribute(){}}), getElementById:()=>canvas,
        },
        getComputedStyle:()=>({paddingTop:'3px',paddingLeft:'20px',paddingRight:'24px',paddingBottom:'12px'}),
    };
    vm.runInNewContext(loader,context);
    for (const store of ['localStorage','sessionStorage'])
        assert.deepEqual([...window[store].data], [checkpoint]);
    assert.deepEqual({...window.aiproCanvasArea},{width:800,height:325});
    assert.equal(canvas.style.left,'20px');
    assert.equal(canvas.style.top,'3px');
    context.devicePixelRatio=3;
    assert.equal(window.aiproCompactScene(),true);
    assert.ok(window.aiproDisplayScale() > 1.8);
    assert.ok(Math.abs(window.aiproDisplayScale() ** 2 * 800 * 325 - 1280 * 720) < 1);
    context.innerWidth=393;
    context.innerHeight=793;
    assert.ok(window.aiproDisplayScale() > 1);
    context.innerWidth=390;
    context.innerHeight=844;
    assert.deepEqual({...window.aiproCanvasArea},{width:346,height:829});
    viewport.width=390;
    viewport.height=750;
    assert.equal(window.aiproCanvasArea.height,735);
});

test('desktop exit persists offline, clears stale warning on return and retries once for the same account', async()=>{
    const events = {};
    const on = (type,fn) => (events[type] ??= []).push(fn);
    const fire = type => events[type]?.forEach(fn=>fn());
    const player = 'a'.repeat(64);
    const window = {aiproPlayer:player,addEventListener:on};
    const localStorage = {getItem(k){return this[k]??null;},setItem(k,v){this[k]=v;},removeItem(k){delete this[k];}};
    const notices = [];
    const document = {hidden:false,addEventListener:on,
        getElementById:()=>null,createElement:()=>({style:{},setAttribute(){},remove(){}}),
        body:{append:n=>notices.push(n)}};
    document.getElementById=id=>id==='status-progress'?{after(){}}:null;
    const navigator = {userAgent:'Desktop',language:'zh',onLine:false};
    const sent=[];
    vm.runInNewContext(loader,{window,document,localStorage,navigator,location:{pathname:'/',search:''},
        clearTimeout(){},setTimeout(){},crypto,Blob,AbortSignal,URLSearchParams,
        fetch:async(url,options)=>{
            sent.push([url,JSON.parse(options.body)]);
            return Response.json({ok:true});
        }});
    await window.aiproStartGame({async startGame(){}},{},{});
    let flushed=0;
    window.aiproFlushCheckpoint=()=>{
        flushed++;
        window.aiproQueueExitSave(JSON.stringify({saved_at_ms:100}));
    };
    document.hidden=true;
    fire('visibilitychange'); fire('pagehide');
    assert.equal(flushed,1);
    assert.equal(sent.length,0);
    navigator.onLine=true; document.hidden=false;
    fire('visibilitychange'); fire('online');
    await new Promise(resolve=>setImmediate(resolve));
    assert.equal(notices.length,0,'successful resume must not replay an offline warning');
    assert.equal(sent.length,1);
    assert.equal(sent[0][0],'/api/saves?action=exit&account='+player);
    assert.equal(sent[0][1].snapshot.saved_at_ms,100);
    assert.ok(!Object.keys(localStorage).some(key=>key.includes(':snapshot:')));
    const request = {snapshot:{saved_at_ms:200, aipro_slot:2}, revision:4, request_id:'b'.repeat(32)};
    window.aiproQueueVersionedExit(JSON.stringify(request));
    await window.aiproFinishUploads();
    assert.equal(sent[1][0],'/api/saves?slot=2&account='+player);
    assert.deepEqual(sent[1][1],request);
    assert.ok(Object.keys(localStorage).some(key=>key.includes(':versioned:')), 'missing revision acknowledgement retains the request');

});

test('native startup reaches the engine before the world and exposes shared area dependencies', async () => {
    const wire = new Uint8Array(2048).fill(12);
    const file = url => ({size:wire.length,parts:[{url,offset:0,length:wire.length,bytes:wire.length,
        gzip:false,sha256:createHash('sha256').update(wire).digest('hex')}]});
    const window = {addEventListener(){},parent:{postMessage(){}},DecompressionStream,aiproNativeStreaming:true,
        aiproBuildPayload:[file('engine'),file('opening'),file('world')],
        aiproRegions:{'zone-town':{...file('area'),requires:['kit-shared']},'kit-shared':file('kit')}};
    const events = {}, panels = [];
    let timeout, removed = false;
    const element = {after(){},setAttribute(){},removeAttribute(){},append(){},addEventListener(type,fn){events[type]=fn;},remove(){removed=true;},style:{}};
    let releaseWorld;
    const worldReady = new Promise(resolve => { releaseWorld=resolve; });
    const mounted = [], requests = [];
    let started = false;
    vm.runInNewContext(loader,{window,document:{createElement:()=>({...element}),getElementById:id=>id==='aipro-context-recovery'?null:element,
        body:{appendChild(node){panels.push(node);},append(node){panels.push(node);}}},
        navigator:{language:'en',userAgent:'Chrome'},location:new URL('https://test.invalid/?full=1'),
        caches:{open:async()=>null},performance,crypto,URLSearchParams,URL,AbortController,Response,Uint8Array,console,
        setTimeout(fn,ms){if(ms===6000 || ms===500){timeout=fn;return -1;}return setTimeout(fn,ms);},
        clearTimeout(id){if(id===-1) timeout=null;else clearTimeout(id);},setInterval,clearInterval,
        fetch:async url => {requests.push(url);if(url==='world') await worldReady;return new Response(wire);}});
    await window.aiproStartGame({async init(){assert.equal((await (await window.aiproFetchEngine('index.wasm')).arrayBuffer()).byteLength,wire.length);},
        copyToFS:path=>mounted.push(path),async start(){started=true;}}, {args:[]}, {});
    assert.equal(started,true);
    assert.deepEqual(mounted,['index.pck']);
    assert.equal(window.aiproWorldReady,false);
    assert.equal(requests.includes('area'),false);
    assert.equal(requests.includes('kit'),false);
    assert.deepEqual(Array.from(window.aiproRegionDependencies('zone-town')),['kit-shared']);
    releaseWorld();
    for(let i=0;i<30&&!window.aiproWorldReady;i++) await new Promise(resolve=>setTimeout(resolve,5));
    assert.equal(window.aiproWorldReady,true);
    assert.deepEqual(mounted,['index.pck','index-world.pck']);
    assert.equal(requests.includes('index.pck'),false);
    window.aiproArrival(true);
    window.aiproArrival(false);
    assert.equal(timeout,null);
    window.aiproArrival(true);
    timeout();
    assert.equal(panels.length,1);
    removed=false;
    window.aiproArrival(false);
    assert.equal(removed,true);
    events.webglcontextlost({preventDefault(){}});
    assert.equal(panels.at(-1).id,'aipro-context-recovery');
});

test('exit save handles quota fallback, stale/400 cleanup, and suppresses hidden online network warnings', async () => {
    const events = {};
    const on = (type, fn) => (events[type] ??= []).push(fn);
    const fire = type => events[type]?.forEach(fn => fn());
    const player = 'b'.repeat(64);
    const window = {aiproPlayer: player, addEventListener: on};
    let quotaFull = false;
    const localStorage = {
        getItem(k) { return this[k] ?? null; },
        setItem(k, v) { if (quotaFull) throw new Error('QuotaExceededError'); this[k] = v; },
        removeItem(k) { delete this[k]; },
    };
    const notices = [];
    const document = {
        hidden: false, addEventListener: on,
        getElementById: id => id === 'status-progress' ? {after() {}} : null,
        createElement: () => ({style: {}, setAttribute() {}, remove() {}}),
        body: {append: n => notices.push(n)},
    };
    const navigator = {userAgent: 'Desktop', language: 'zh', onLine: true};
    const sent = [];
    let nextStatus = 200;
    const retries = [];
    vm.runInNewContext(loader, {
        window, document, localStorage, navigator, location: {pathname: '/', search: ''},
        clearTimeout() {}, setTimeout(fn,ms) { retries.push({fn,ms}); return retries.length; }, crypto, Blob, AbortSignal, URLSearchParams,
        fetch: async (url, options) => {
            sent.push([url, JSON.parse(options.body)]);
            if (nextStatus === 0) throw new Error('aborted on pagehide');
            return new Response(JSON.stringify({ok: nextStatus === 200, revision: JSON.parse(options.body).revision + 1}), {status: nextStatus, headers: {'Content-Type': 'application/json'}});
        },
    });
    await window.aiproStartGame({async startGame() {}}, {}, {});

    // 1. Stale >24h item and 400 response are pruned instead of retrying forever.
    const staleKey = 'aipro-exit-save:' + player + ':snapshot:0001700000000000:stale';
    localStorage[staleKey] = JSON.stringify({snapshot: {saved_at_ms: Date.now() - 90000000}, request_id: 'stale'});
    const badKey = 'aipro-exit-save:' + player + ':snapshot:0001799999999999:bad';
    localStorage[badKey] = JSON.stringify({snapshot: {saved_at_ms: Date.now()}, request_id: 'bad'});
    nextStatus = 400;
    await window.aiproFinishUploads();
    assert.equal(localStorage[staleKey], undefined);
    assert.equal(localStorage[badKey], undefined);
    assert.equal(notices.length, 0);

    // 2. Hidden online fetch abort does NOT persist warningKey for next visit.
    nextStatus = 0;
    document.hidden = true;
    window.aiproQueueExitSave(JSON.stringify({saved_at_ms: Date.now()}));
    await window.aiproFinishUploads();
    assert.equal(localStorage['aipro-exit-save:' + player + ':warning'], undefined);

    navigator.onLine = false;
    const enqueue = (slot,time) => window.aiproQueueVersionedExit(JSON.stringify({
        snapshot:{saved_at_ms:time,aipro_slot:slot},revision:4,request_id:crypto.randomUUID()
    }));
    const now = Date.now();
    enqueue(0,now);
    enqueue(2,now+1);
    enqueue(0,now+2);
    const pending = () => Object.keys(localStorage).filter(k => k.includes(':versioned:')).sort()
        .map(k => JSON.parse(localStorage[k]).snapshot.aipro_slot);
    assert.deepEqual(pending(), [2,0]);
    const other = 'aipro-exit-save:other:snapshot:1:u';
    localStorage[other] = 'unrelated';
    navigator.onLine = true;

    // 3. QuotaExceededError falls back to direct in-memory fetch without spamming storage error.
    quotaFull = true;
    nextStatus = 200;
    document.hidden = false;
    const before = sent.length;
    window.aiproQueueExitSave(JSON.stringify({saved_at_ms: Date.now()}));
    await new Promise(resolve => setImmediate(resolve));
    assert.deepEqual(pending(), [2,0]);
    assert.equal(localStorage[other], 'unrelated');
    assert.equal(sent.length, before + 1);
    assert.equal(notices.length, 0);
    quotaFull = false;
    await window.aiproFinishUploads();
    const replay = sent.slice(before + 1).filter(([, body]) => Number.isInteger(body.revision));
    assert.deepEqual(replay.map(([, body]) => body.snapshot.saved_at_ms), [now + 1, now + 2]);
    assert.deepEqual(replay.map(([url]) => url), [2,0].map(slot => '/api/saves?slot=' + slot + '&account=' + player));
    assert.deepEqual(pending(), []);
    assert.equal(localStorage[other], 'unrelated');
    // A temporary gateway error is retried without changing the id or losing old versioned progress.
    nextStatus = 503;
    enqueue(1,now - 2*86400000);
    await window.aiproFinishUploads();
    const original = sent.at(-1);
    assert.deepEqual(pending(), [1]);
    assert.equal(notices.length, 0);
    assert.equal(retries.at(-1).ms, 5000);
    nextStatus = 200;
    retries.at(-1).fn();
    await window.aiproFinishUploads();
    assert.deepEqual(sent.at(-1),original);
    assert.deepEqual(pending(), []);
    assert.equal(localStorage[other], 'unrelated');
});

async function stagedLoader({regions = {}, cache, fetch, mount, local, world, mobile = false, shortWatchdog = false, clock, retryClock, connected = true} = {}) {
    const listeners = {};
    const panels = [];
    const window = {
        aiproRegions: regions, aiproNativeStreaming:true, DecompressionStream,
        aiproBuildPayload:[{size:0, parts:[]}, {size:0, parts:[]}],
        addEventListener(name, callback) { (listeners[name] ??= []).push(callback); },
    };
    if (world) window.aiproBuildPayload.push(world);
    if (mobile) Object.assign(window, {pako:{}, aiproMountPack(){}});
    window.parent = window;
    const element = {after(){}, setAttribute(){}, removeAttribute(k){delete this[k];}, append(...children){this.children=children;}, appendChild(){}, addEventListener(){},
        remove(){ const i=panels.indexOf(this); if (i>=0) panels.splice(i,1); }};
    const document = {
        readyState:'loading', addEventListener(){}, getElementById:()=>element,
        createElement: tag => ({...element, tag, style:{}, addEventListener(name,fn){this['on'+name]=fn;}}),
        body:{appendChild(panel){panels.push(panel);}},
    };
    const navigator = {language:'en',userAgent:mobile?'Android':'Chrome',onLine:connected};
    vm.runInNewContext(loader, {window,document,navigator,
        location:new URL('https://test.invalid/'), caches:{open:cache ?? (async()=>null)},
        performance:clock ? {now:()=>clock.now} : performance,crypto,URLSearchParams,URL,AbortController,Blob,Response,ReadableStream,DecompressionStream,
        Uint8Array, console:{warn(){},error(){}}, setInterval,clearInterval,
        clearTimeout(id){
            if (retryClock?.delete(id)) return;
            if (clock && id===clock) clock.tick=null;
            else clearTimeout(id);
        },
        requestAnimationFrame:queueMicrotask,
        setTimeout(fn,ms){
            if (retryClock && [2000,4000,8000,16000,30000].includes(ms)) {
                const scheduled = {ms, fn};
                retryClock.add(scheduled);
                return scheduled;
            }
            if(clock && (ms===6000 || ms===500)) {
                clock.delay=ms;
                clock.tick=fn;
                return clock;
            }
            const timer=setTimeout(fn, ms <= 1800 || (shortWatchdog && ms===12000) ? 5 : ms);
            return ms >= 15000 ? timer.unref() : timer;
        },
        fetch:fetch ?? (async()=>new Response(bytes))});
    const engine = {config:{fileSizes:{}},async init(){},async start(){},async startGame(){},copyToFS:mount ?? (()=>{})};
    if (local) await window.aiproStartLocalGame(engine, {}, local);
    else await window.aiproStartGame(engine, {args:[]}, {});
    return {window,panels,online(){navigator.onLine=true;for (const callback of listeners.online) callback();}};
}
const area = url => ({size:bytes.length,parts:[{...part,url}]});
const splitPack = (url,n) => ({size:n*bytes.length,parts:Array.from({length:n},(_,i)=>({
    ...part,url:url+i,offset:bytes.length*i
}))});
async function eventually(check) {
    for (let i=0; i<100; i++) {
        if (check()) return;
        await new Promise(resolve=>setTimeout(resolve,5));
    }
    assert.fail('The expected loader state was never reached');
}

test('area progress counts the mobile variant and required kits, never the neighbouring map', async()=>{
    const clock={now:0};
    let release;
    const gate=new Promise(resolve=>{release=resolve;});
    const {window,panels}=await stagedLoader({clock,mobile:true,
        regions:{'zone-port':area('desktop'),'mobile-zone-port':splitPack('mobile',2),
            'kit-trees':area('trees'),'zone-hill':area('optional')},
        fetch:async url=>{
            if(url==='mobile1') await gate;
            return new Response(bytes);
        }});
    // A confirmed destination can already be in flight on the title screen.
    window.aiproRegionStatus('zone-port');
    window.aiproArrival(true);
    try {
        window.aiproRegionStatus('zone-port');
        window.aiproRegionStatus('kit-trees');
        window.aiproRegionStatus('zone-hill',true);
        await eventually(()=>window.aiproRegionStatus('kit-trees')==='ready');
        assert.equal(panels.length,0);
        assert.equal(clock.delay,6000);
        clock.now=6000;
        clock.tick();
        const [label,bar,reload]=panels[0].children;
        assert.match(label.textContent,/Downloading area/);
        assert.equal(bar.max,3*bytes.length);
        await eventually(()=>{clock.tick();return bar.value===2*bytes.length;});
        clock.now+=59000;
        clock.tick();
        assert.equal(reload.hidden,true);
        release();
        await eventually(()=>window.aiproRegionStatus('zone-port')==='ready');
        clock.now+=5000;
        clock.tick();
        assert.match(label.textContent,/Preparing the scene/);
        assert.equal('value' in bar,false);
        assert.equal(reload.hidden,true);
        clock.now+=60000;
        clock.tick();
        assert.equal(reload.hidden,false);
        assert.match(label.textContent,/unsaved progress/);
        const stale=clock.tick;
        window.aiproArrival(false);
        assert.equal(clock.tick,null);
        stale();
        assert.equal(panels.length,0);
    } finally {release();window.aiproArrival(false);}
});

test('a failed building offers immediate retry and the panel goes away when the door opens', async()=>{
    const clock={now:0};
    let offline=true;
    const {window,panels,online}=await stagedLoader({clock,regions:{'kit-door':area('door')},
        fetch:async()=>{if(offline) throw Error('offline');return new Response(bytes);}});
    window.aiproArrival(true);
    window.aiproRegionStatus('kit-door');
    clock.tick();
    await eventually(()=>window.aiproRegionStatus('kit-door')==='failed');
    clock.now=90000;
    clock.tick();
    assert.deepEqual(panels.filter(p=>!p.hidden).map(p=>p.id),['aipro-region-retry']);
    offline=false;
    online();
    await eventually(()=>window.aiproRegionStatus('kit-door')==='ready');
    clock.tick();
    assert.equal(panels.length,1);
    assert.equal(panels[0].hidden,false);
    assert.equal(panels[0].children[2].hidden,true);
    window.aiproArrival(false);
    assert.equal(panels.length,0);
});

for (const blocked of ['open','match','put']) {
    test('a stalled cache '+blocked+' cannot prevent a verified area mount', {timeout:2000}, async()=>{
        const never = new Promise(()=>{});
        const cache = async () => blocked==='open' ? never : {
            match:()=> blocked==='match' ? never : null, put:()=>blocked==='put' ? never : null,
        };
        const mounts = [];
        const {window} = await stagedLoader({regions:{trail:area('trail')}, cache, mount:path=>mounts.push(path)});
        window.aiproRegionStatus('trail');
        await eventually(()=>window.aiproRegionStatus('trail')==='ready');
        assert.deepEqual(mounts,['index.pck','index-trail.pck']);
        assert.equal(window.aiproRegions.trail.buffer,undefined);
    });
}

test('optional art is nonblocking, one retry recovers both a destination and its dependency', async()=>{
    let connected=false;
    const requests=[];
    const {window,panels} = await stagedLoader({
        regions:{art:area('art'),zone:area('zone'),kit:area('kit')},
        fetch:async url=>{requests.push(url); if(!connected) throw Error('offline'); return new Response(bytes);}
    });
    window.aiproRegionStatus('art',true);
    await eventually(()=>window.aiproRegionStatus('art',true)==='failed');
    assert.equal(panels.length,0);
    for(const key of ['zone','kit']) window.aiproRegionStatus(key);
    await eventually(()=>['zone','kit'].every(key=>window.aiproRegionStatus(key)==='failed'));
    assert.equal(panels.length,1);
    assert.equal(requests.length,9);
    connected=true;
    panels[0].onclick();
    await eventually(()=>['zone','kit'].every(key=>window.aiproRegionStatus(key)==='ready'));
    assert.equal(panels.length,0);
    assert.equal(requests.length,11);
});

test('a hung regional response is aborted and the online event resumes the waiting map', async()=>{
    let attempts=0;
    const {window,panels,online} = await stagedLoader({
        regions:{zone:area('zone')}, shortWatchdog:true,
        fetch:async (_, {signal}) => ++attempts===1 ?
            new Promise((_,reject)=>signal.addEventListener('abort',()=>reject(signal.reason))) : new Response(bytes)
    });
    window.aiproRegionStatus('zone');
    await eventually(()=>panels.length===1);
    assert.equal(attempts,1);
    online();
    await eventually(()=>window.aiproRegionStatus('zone')==='ready');
    assert.equal(panels.length,0);
    assert.equal(attempts,2);
});

test('a slow world and several map dependencies share the same connection budget', async()=>{
    const started=[];
    let release, concurrent=0, peak=0;
    const gate=new Promise(resolve=>{release=resolve;});
    const regions={'zone-start':splitPack('town',2),'kit-a':area('a'),'kit-b':area('b')};
    const {window,panels}=await stagedLoader({
        world:splitPack('world',6), mobile:true, regions,
        fetch:async url=>{
            started.push(url);
            peak=Math.max(peak,++concurrent);
            await gate;
            concurrent--;
            return new Response(bytes);
        },
    });
    try {
        await eventually(()=>started.length===4);
        for(const key of Object.keys(regions))window.aiproRegionStatus(key);
        await eventually(()=>started.length>=5);
        assert.deepEqual(started,['world0','world1','world2','world3','town0']);
    } finally { release(); }
    await eventually(()=>window.aiproWorldReady && Object.keys(regions).every(k=>window.aiproRegionStatus(k)==='ready'));
    assert.equal(peak,5);
    assert.equal(new Set(started).size,10);
    assert.equal(panels.length,0);
});

test('a queued speculative transfer is promoted without waiting for background traffic', async()=>{
    const started=[];
    let release;
    const gate=new Promise(resolve=>{release=resolve;});
    const keys=['actor-a','actor-b','actor-c','actor-d','town-home'];
    const {window}=await stagedLoader({
        regions:Object.fromEntries(keys.map(k=>[k,area(k)])),
        fetch:async url=>{
            started.push(url);
            if (url!=='actor-d' && url!=='town-home') await gate;
            return new Response(bytes);
        },
    });
    try {
        for (const key of keys.slice(0,4)) window.aiproPrefetchRegion(key);
        await eventually(()=>started.length>=3);
        assert.deepEqual(started,keys.slice(0,3));
        window.aiproRegionStatus('actor-d');
        window.aiproRegionStatus('town-home');
        await eventually(()=>keys.slice(3).every(k=>window.aiproRegionStatus(k)==='ready'));
        assert.equal(started.length,5);
    } finally { release(); }
    await eventually(()=>keys.every(k=>window.aiproRegionStatus(k)==='ready'));
});

test('mount errors expose retry without an infinite download loop', async()=>{
    let attempts=0;
    const {window,panels} = await stagedLoader({
        regions:{zone:area('zone')},
        mount:path=>{if (path==='index-zone.pck' && ++attempts===1) throw Error('unavailable filesystem');}
    });
    window.aiproRegionStatus('zone');
    await eventually(()=>panels.length===1);
    panels[0].onclick();
    await eventually(()=>window.aiproRegionStatus('zone')==='ready');
    assert.equal(attempts,2);
    // A subsequent failure in Godot itself must also support an in-place remount.
    window.aiproRegionFailed('zone');
    panels[0].onclick();
    await eventually(()=>window.aiproRegionStatus('zone')==='ready');
    assert.equal(attempts,3);
});

test('local mobile PCKs remain raw and a rejected world can be mounted again', async()=>{
    const mounts=[];
    const local = Object.fromEntries(['boot','world','zone'].map(key=>[key,{localUrl:key,size:bytes.length}]));
    const {window,online} = await stagedLoader({local,mobile:true,
        mount:(path,data)=>{assert.equal(data.byteLength,bytes.length); mounts.push(path);}});
    await eventually(()=>window.aiproWorldReady);
    window.aiproRequireWorld();
    window.aiproWorldMountFailed();
    assert.equal(window.aiproWorldReady,false);
    online();
    await eventually(()=>window.aiproWorldReady);
    window.aiproWorldMounted();
    window.aiproRegionStatus('zone');
    await eventually(()=>window.aiproRegionStatus('zone')==='ready');
    assert.deepEqual(mounts,['index-world.pck','index-world.pck','index-zone.pck']);
});

test('larger mobile pages decompress before the first synchronous filesystem read',async()=>{
    const raw = new Uint8Array(3*1024*1024).fill(16);
    const compressed = gzipSync(raw);
    const region = {size:raw.length, parts:[{url:'large',offset:0,bytes:compressed.length,length:raw.length,
        gzip:true,sha256:createHash('sha256').update(compressed).digest('hex')}]};
    let mounted;
    const {window} = await stagedLoader({mobile:true,regions:{zone:region},fetch:async()=>new Response(compressed),
        mount:(path,pack)=>{if(path==='index-zone.pck') mounted=pack.pages[0];}});
    window.aiproRegionStatus('zone');
    await eventually(()=>window.aiproRegionStatus('zone')==='ready');
    assert.equal(mounted.gzip,false);
    assert.deepEqual(mounted.bytes,raw);
});

test('a delayed mobile model cannot occupy the last slot needed by a map', async()=>{
    const started=[];
    let release;
    const stalled=new Promise(resolve=>{release=resolve;});
    const {window}=await stagedLoader({
        mobile:true,regions:{actor:area('actor'),theme:area('theme'),zone:area('zone')},
        fetch:async url=>{
            started.push(url);
            if(url!=='zone')await stalled;
            return new Response(bytes);
        },
    });
    try {
        for(const key of ['actor','theme','zone'])window.aiproRegionStatus(key,true);
        await eventually(()=>started.length>0);
        assert.deepEqual(started,['actor']);
        window.aiproRegionStatus('zone');
        await eventually(()=>window.aiproRegionStatus('zone')==='ready');
        assert.deepEqual(started,['actor','zone']);
    } finally { release(); }
    await eventually(()=>window.aiproRegionStatus('theme',true)==='ready');
    assert.deepEqual(started,['actor','zone','theme']);
});

test('mobile terrain bypasses queued models and still leaves room for an urgent door', async()=>{
    const started=[];
    let release;
    const stalled=new Promise(resolve=>{release=resolve;});
    const keys=['actor-idle','music-town','zone-trail','kit-tree','town-home'];
    const {window}=await stagedLoader({
        mobile:true,regions:Object.fromEntries(keys.map(key=>[key,area(key)])),
        fetch:async url=>{
            started.push(url);
            if (url==='actor-idle'||url==='zone-trail') await stalled;
            return new Response(bytes);
        },
    });
    try {
        for(const key of keys.slice(0,4))window.aiproRegionStatus(key,true);
        await eventually(()=>started.length>=2);
        assert.deepEqual(started,['actor-idle','zone-trail']);
        window.aiproRegionStatus('town-home');
        await eventually(()=>window.aiproRegionStatus('town-home')==='ready');
        assert.deepEqual(started,['actor-idle','zone-trail','town-home']);
    } finally { release(); }
    await eventually(()=>window.aiproRegionStatus('music-town',true)==='ready');
    assert.deepEqual(started.slice(-2),['kit-tree','music-town']);
});

async function advanceRetry(clock, delay) {
    await eventually(() => clock.size > 0);
    assert.equal(clock.size, 1);
    const [timer] = clock;
    assert.equal(timer.ms, delay);
    clock.delete(timer);
    timer.fn();
}

test('world retries without input, preserving verified chunks without Cache Storage', async () => {
    const retryClock = new Set();
    const requests = [];
    let mounted;
    const {window, panels} = await stagedLoader({
        retryClock, world: splitPack('world', 3),
        fetch: async url => {
            requests.push(url);
            if (url === 'world1' && requests.filter(x => x === url).length <= 3)
                return new Response(null,{status:503});
            return new Response(bytes);
        },
        mount(path, data) {
            if (path === 'index-world.pck') mounted = new Uint8Array(data);
        }
    });
    window.aiproRequireWorld();
    await eventually(() => retryClock.size === 1);
    const [text, progress, button] = panels[0].children;
    assert.match(text.textContent, /automatically/);
    assert.equal(progress.value, bytes.length * 2);
    assert.equal(button.hidden, false);
    await advanceRetry(retryClock, 2000);
    await eventually(() => window.aiproWorldReady);
    assert.equal(button.hidden, true);
    assert.equal(retryClock.size, 0);
    assert.deepEqual(requests.sort(), ['world0','world1','world1','world1','world1','world2']);
    assert.deepEqual(mounted, new Uint8Array(bytes.length * 3).fill(42));
});

test('native world resumes a partial page on its original URL after timeout', async () => {
    const retryClock = new Set();
    const requests = [];
    let pages;
    const {window} = await stagedLoader({
        retryClock, mobile:true, world:area('chunks/terrain.bin'),
        fetch: async (url, {headers}) => {
            requests.push([url, headers.Range]);
            if (requests.length === 1) {
                let first = true;
                return {ok:true,status:200,body:{getReader:()=>({
                    async read() {
                        if (!first) throw new DOMException('timeout', 'AbortError');
                        first = false;
                        return {value:bytes.subarray(0,128),done:false};
                    },
                    async cancel(){}, releaseLock(){}
                })}};
            }
            return new Response(bytes.subarray(128), {status:206,
                headers:{'Content-Range':'bytes 128-63999/64000'}});
        },
        mount(path, file) {if (path === 'index-world.pck') pages = file.pages;}
    });
    await advanceRetry(retryClock, 2000);
    await eventually(() => window.aiproWorldReady);
    assert.deepEqual(requests, [['chunks/terrain.bin',undefined],['chunks/terrain.bin','bytes=128-']]);
    assert.deepEqual(pages[0].bytes,bytes);
});

test('repeated timeouts back off to 30s and a click plus online only resumes once', async () => {
    const retryClock = new Set();
    let attempts=0;
    const {window, panels, online} = await stagedLoader({
        retryClock, world:area('terrain'), shortWatchdog:true,
        fetch: async (_, {signal}) => ++attempts <= 7
            ? new Promise((_,reject) => signal.addEventListener('abort',()=>reject(signal.reason)))
            : new Response(bytes)
    });
    window.aiproRequireWorld();
    for (const ms of [2000,4000,8000,16000,30000,30000]) await advanceRetry(retryClock,ms);
    await eventually(() => retryClock.size === 1);
    panels[0].children[2].onclick();
    online();
    await eventually(() => window.aiproWorldReady);
    assert.equal(retryClock.size,0);
    assert.equal(attempts,8);
});

test('offline world waits for connectivity and resumes all lanes once', async () => {
    const retryClock = new Set();
    let requests = 0, restored = false;
    const {window, panels, online} = await stagedLoader({
        retryClock, connected:false, world:splitPack('world',3),
        fetch: async () => {
            requests++;
            if (!restored) throw Error('network down');
            return new Response(bytes);
        }
    });
    window.aiproRequireWorld();
    await eventually(() => panels[0].children[2].hidden === false && requests === 3);
    assert.match(panels[0].children[0].textContent,/Offline/);
    assert.equal(retryClock.size,0);
    restored = true;
    online();
    online();
    await eventually(() => window.aiproWorldReady);
    assert.equal(requests,6);
});

test('required area and kit share automatic recovery while optional art stays idle', async () => {
    const retryClock = new Set();
    let connected = false;
    const requests = [];
    const {window, panels} = await stagedLoader({
        retryClock, regions:{zone:area('zone'), kit:area('kit'), art:area('art')},
        fetch: async url => {
            requests.push(url);
            if (!connected) throw Error('network down');
            return new Response(bytes);
        }
    });
    window.aiproRegionStatus('art',true);
    for (const key of ['zone','kit']) window.aiproRegionStatus(key);
    await eventually(() => ['zone','kit','art'].every(key => window.aiproRegionStatus(key,key==='art')==='failed'));
    assert.equal(panels.length,1);
    connected=true;
    await advanceRetry(retryClock,2000);
    await eventually(() => ['zone','kit'].every(key => window.aiproRegionStatus(key)==='ready'));
    assert.equal(panels.length,0);
    assert.equal(requests.filter(url=>url==='art').length,3);
    assert.equal(requests.length,11);
});

test('a corrupt page is fetched again and never mounted before verification', async () => {
    const retryClock = new Set();
    let requests = 0, mounted;
    const {window} = await stagedLoader({
        retryClock, world:area('terrain'),
        fetch: async () => new Response(++requests < 4 ? new Uint8Array(bytes.length) : bytes),
        mount(path, data) {
            if (path === 'index-world.pck') mounted = new Uint8Array(data);
        }
    });
    await advanceRetry(retryClock,2000);
    assert.equal(mounted,undefined);
    await eventually(() => window.aiproWorldReady);
    assert.deepEqual(mounted,bytes);
    assert.equal(requests,4);
});

test('world mount errors offer a manual retry without starting a network retry loop', async () => {
    const retryClock = new Set();
    let mounts = 0;
    const {window,panels} = await stagedLoader({
        retryClock, world:area('terrain'),
        mount(path) {
            if (path === 'index-world.pck' && ++mounts === 1) throw Error('unavailable filesystem');
        }
    });
    window.aiproRequireWorld();
    const [label,,button] = panels[0].children;
    await eventually(() => !button.hidden);
    assert.match(label.textContent,/verify or open/);
    assert.equal(retryClock.size,0);
    button.onclick();
    await eventually(() => window.aiproWorldReady);
    assert.equal(mounts,2);
});

test('a local world pack automatically retries if its first transfer fails', async () => {
    const retryClock = new Set();
    let requests=0;
    const local = {boot:{localUrl:'boot',size:bytes.length},world:{localUrl:'world',size:bytes.length}};
    const {window} = await stagedLoader({
        local, retryClock,
        fetch:async () => {
            if (++requests === 1) throw Error('interrupted');
            return new Response(bytes);
        }
    });
    await advanceRetry(retryClock,2000);
    await eventually(() => window.aiproWorldReady);
    assert.equal(requests,2);
});
