import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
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
        setTimeout(fn,ms){if(ms===60000){timeout=fn;return -1;}return setTimeout(fn,ms);},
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
