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

test('desktop exit persists offline, warns on return and retries once for the same account', async()=>{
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
    assert.equal(notices[0].textContent,'网络原因，无法进行云存档');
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
