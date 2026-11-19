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

for (const scenario of ['late first byte', 'slow trickle', 'broken connection', 'warm cache', 'previous release']) {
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
        const fetch = async () => {
            requests++;
            if (scenario === 'late first byte') clock += 15000;
            if (requests !== 1 || !['slow trickle','broken connection'].includes(scenario)) return new Response(bytes);
            let reads = 0;
            const reader = {
                async read() {
                    if (++reads === 2 && scenario === 'broken connection') throw Error('offline');
                    clock += 16000;
                    return {value:bytes.subarray(0,128), done:false};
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
        assert.equal(requests, {'late first byte':1, 'slow trickle':2,'broken connection':2,
            'warm cache':0,'previous release':0}[scenario]);
    });
}
