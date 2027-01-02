import { test } from 'node:test';
import assert from 'node:assert/strict';
import {builds} from './build-manifest.mjs';
const [release]=Object.keys(builds);
import worker, {exchangePlayIdentity, GameState} from './worker.mjs';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync} from 'node:fs';
import {officialTrial} from './official-trial.mjs';
import {trialWeek} from './trial-shadow.mjs';

async function trialFixture(t, onFetch = () => {}) {
    const sqlite = new DatabaseSync(':memory:');
    t.after(() => sqlite.close());
    for (const file of ['0004_official_trial.sql','0006_trial_shadow.sql'])
        sqlite.exec(readFileSync(new URL('./migrations/' + file, import.meta.url), 'utf8'));
    const player = 'a'.repeat(64), wallet = '0x' + 'ab'.repeat(20), now = Date.now();
    const insert = sqlite.prepare("INSERT INTO official_runs(id,player,event,rules,seed,opened,outcome) VALUES(?,?,'cerulean-practice-v1',1,0,?,'loss')");
    const db = {
        prepare(sql) { return {bind(...args) { const statement = sqlite.prepare(sql); return {
            first() { return statement.get(...args); },
            run() { return {meta:statement.run(...args)}; },
        }; }}; },
        async batch(statements) {
            sqlite.exec('BEGIN');
            try { const result = statements.map(statement => statement.run()); sqlite.exec('COMMIT'); return result; }
            catch (error) { sqlite.exec('ROLLBACK'); throw error; }
        },
    };
    t.mock.method(globalThis, 'fetch', async (_url, options) => {
        const {method,params} = JSON.parse(options.body);
        if (method === 'eth_chainId') onFetch({sqlite,player,wallet,now});
        const word = n => BigInt(n).toString(16).padStart(64,'0');
        const result = {eth_chainId:'0x38',eth_getBlockByNumber:{number:'0x123',hash:'0x'+'e'.repeat(64)},
            eth_call: params?.[0]?.data?.startsWith('0x70a08231') ? '0x'+word(1) : '0x'+word(32)+word(1)+word(1)}[method];
        return Response.json({result});
    });
    const requireValue = (value, status = 422, error = 'invalid_data') => {
        if (!value) throw Object.assign(new Error(error), {status});
    };
    return {sqlite,player,wallet,now,insert,start:()=>officialTrial(db,{action:'start_shadow'},player,requireValue,wallet,{})};
}

test('reward duel respects the hourly limit and binds below it', async t => {
    const {sqlite,player,now,insert,start} = await trialFixture(t);
    for (let i = 0; i < 60; i++) insert.run(crypto.randomUUID(), player, now);
    await assert.rejects(start(),
        {status:429,message:'try_later'});
    assert.equal(sqlite.prepare('SELECT count(*) AS n FROM trial_shadow_runs').get().n,0);
    assert.equal(sqlite.prepare('SELECT count(*) AS n FROM trial_shadow_entries').get().n,0);
    sqlite.prepare('DELETE FROM official_runs WHERE id=(SELECT id FROM official_runs LIMIT 1)').run();
    const run = await start();
    assert.equal(run.outcome,'active');
    assert.equal(sqlite.prepare('SELECT run FROM trial_shadow_runs').get().run,run.id);
});

test('reward duel rejects a practice run created during admission', async t => {
    let inserted = false;
    const {sqlite,start} = await trialFixture(t, ({sqlite,player,now}) => {
        if (inserted) return;
        inserted = true;
        sqlite.prepare("INSERT INTO official_runs(id,player,event,rules,seed,opened) VALUES(?,?,'cerulean-practice-v1',1,0,?)").run(crypto.randomUUID(),player,now);
    });
    await assert.rejects(start(),{status:409,message:'finish_current_practice'});
    assert.equal(sqlite.prepare('SELECT count(*) AS n FROM trial_shadow_runs').get().n,0);
});

test('reward duel rolls back when the wallet is bound during admission', async t => {
    let inserted = false;
    const {sqlite,start} = await trialFixture(t, ({sqlite,wallet}) => {
        if (inserted) return;
        inserted = true;
        sqlite.prepare('INSERT INTO trial_shadow_entries VALUES(?,?,?,?)').run(trialWeek(),'b'.repeat(64),wallet,'1');
    });
    await assert.rejects(start(),{status:409,message:'shadow_binding_conflict'});
    assert.equal(sqlite.prepare("SELECT count(*) AS n FROM official_runs WHERE outcome='active'").get().n,0);
    assert.equal(sqlite.prepare('SELECT count(*) AS n FROM trial_shadow_runs').get().n,0);
});

test('login binds the redirect to the originating browser, and two players exchange room data', async (t) => {
    const states = new Map();
    const GAME_STATE = {
        idFromName: name => name,
        get(name) {
            if (!states.has(name)) {
                const data = new Map();
                const storage = { get: async key => structuredClone(data.get(key)), put: async (key, value) => data.set(key, structuredClone(value)),
                    delete: async key => data.delete(key), setAlarm: async () => {} };
                storage.transaction = f => f(storage);
                const object = new GameState({storage});
                states.set(name, {fetch: (url, init) => object.fetch(new Request(url, init))});
            }
            return states.get(name);
        },
    };
    const env = {GAME_STATE, GAME_ORIGIN:'https://pokemon.tagai.fun', TAGAI_ORIGIN:'https://tagai.fun',
        TAGAI_API:'https://tagai-api.invalid', SESSION_SECRET:'local test secret only 123456789000', ASSET_PREFIX:release,
        GAME_ASSETS: {fetch: async request => new URL(request.url).pathname.endsWith('.html')
            ? new Response('<html><head></head><body></body></html>') : new Response(new Uint8Array([1, 2, 3]))}};
    t.mock.method(globalThis, 'fetch', async (url, init) => {
        url = String(url);
        if (url === env.TAGAI_API + '/tagclaw/desktop/code') return Response.json({code:'b'.repeat(64)});
        if (url === env.TAGAI_API + '/tagclaw/desktop/exchange') return Response.json({token:'c'.repeat(64), account:{id:'17'}});
        if (url === env.TAGAI_API + '/tagclaw/desktop/session') return new Response(null,{status:204});
        if (url.startsWith(env.TAGAI_API + '/user/getUserProfile?')) {
            const id = new URL(url).searchParams.get('twitterId');
            return Response.json({twitterId:id === '3' ? 'different' : id,twitterName:id === '1' ? '小智' : '',twitterUsername:'trainer'+id,walletType:id==='4'?0:1,ethAddr:'0x'+'ef'.repeat(20)});
        }
        if (url === 'https://rpc-bsc.48.club') {
            const {method,params}=JSON.parse(init.body);
            if (method==='eth_chainId') return Response.json({result:'0x38'});
            if (method==='eth_getBlockByNumber') return Response.json({result:{number:'0x123',hash:'0x'+'e'.repeat(64)}});
            if (method==='eth_gasPrice') return Response.json({result:'0x2faf080'});
            if (method==='eth_getBalance') {
                assert.deepEqual(params,['0x'+'ab'.repeat(20),'0x123']);
                return Response.json({result:'0xde0b6b3a7640000'});
            }
            assert.equal(params[0].data,'0x987df4cd');
            assert.equal(params[0].gasPrice,'0x2faf080');
            return Response.json({result:'0x'+'0'.repeat(128)+(10n**16n).toString(16).padStart(64,'0')});
        }
        assert.equal(url, env.TAGAI_API + '/auth/pokemonIdentity');
        const {twitterId} = JSON.parse(init.body);
        if (twitterId === '2' && init.headers.accesstoken === 'refreshed') return Response.json({did:'did:privy:2',wallet:'0x'+'cd'.repeat(20)});
        return Response.json({success: true, data: {did: 'did:privy:' + twitterId, wallet:twitterId === '1' ? '0x'+'ab'.repeat(20) : undefined}});
    });
    function call(path, method = 'GET', data, origin, cookie) {
        const headers = {};
        if (origin) headers.Origin = origin;
        if (cookie) headers.Cookie = cookie;
        if (data) headers['Content-Type'] = 'application/json';
        return worker.fetch(new Request(env.GAME_ORIGIN + path, {method, headers, body:data && JSON.stringify(data)}), env);
    }
    async function login(twitterId, action) {
        const start = await call('/auth/start', 'POST', {action}, env.GAME_ORIGIN);
        assert.equal(start.status, 200);
        const loginURL = new URL((await start.json()).login);
        assert.equal(loginURL.pathname, '/pokemon-login.html');
        const flow = loginURL.searchParams.get('state');
        const flowCookie = start.headers.getSetCookie()[0].split(';')[0];
        const {code} = await (await call('/auth/authorize', 'POST', {flow, twitterId, accessToken:'test', privyAccessToken:'test'}, env.TAGAI_ORIGIN)).json();
        assert.equal((await call('/auth/finish', 'POST', {code}, env.GAME_ORIGIN)).status, 410);
        const finish = await call('/auth/finish', 'POST', {code}, env.GAME_ORIGIN, flowCookie);
        assert.equal(finish.status, 200);
        assert.deepEqual(await finish.json(), {action});
        assert.equal((await call('/auth/finish', 'POST', {code}, env.GAME_ORIGIN, flowCookie)).status, 410);
        return finish.headers.getSetCookie()[0].split(';')[0];
    }

    const nativeStart = await call('/auth/start','POST',{action:'native',installed:true},env.GAME_ORIGIN);
    const nativeFlow = new URL((await nativeStart.json()).login).searchParams.get('state');
    const cookies = nativeStart.headers.getSetCookie().map(v=>v.split(';')[0]).join('; ');
    assert.equal((await call('/auth/app-finish','POST',null,env.GAME_ORIGIN,cookies)).status,202);
    const approval = await call('/auth/authorize','POST',{flow:nativeFlow,twitterId:'1',accessToken:'test',privyAccessToken:'test'},env.TAGAI_ORIGIN);
    assert.equal(approval.status,200);
    assert.deepEqual(await approval.json(),{native:true});
    const nativeFinish = await call('/auth/app-finish','POST',null,env.GAME_ORIGIN,cookies);
    assert.deepEqual(await nativeFinish.json(),{action:'native',accountId:'17'});
    const nativeSession = nativeFinish.headers.getSetCookie()[0].split(';')[0];
    const nativePlayer = await (await call('/api/session','GET',null,undefined,nativeSession)).json();
    assert.equal(nativePlayer.address,'0x'+'ab'.repeat(20));
    assert.match(nativePlayer.player,/^[0-9a-f]{64}$/);
    const identity={accountId:'17',wallet:nativePlayer.address};
    const paired=await exchangePlayIdentity(env,{...identity,legacy:nativeSession});
    const again=await exchangePlayIdentity(env,{...identity,proof:paired.proof});
    assert.equal((await (await call('/api/session','GET',null,undefined,again.cookie)).json()).player,nativePlayer.player);
    for(const change of [{accountId:'18'},{wallet:'0x'+'cd'.repeat(20)}]){
        assert.equal(await exchangePlayIdentity(env,{...identity,...change,legacy:nativeSession}),null);
        assert.equal(await exchangePlayIdentity(env,{...identity,...change,proof:paired.proof}),null);
    }
    assert.equal(await exchangePlayIdentity(env,{...identity,proof:paired.proof+'x'}),null);
    assert.equal(await exchangePlayIdentity(env,{...identity,legacy:again.cookie}),null);
    assert.equal((await call('/api/session','GET',null,undefined,'__Host-pokemon='+paired.proof)).status,401);

    for (const path of ['/game','/game/']) assert.equal((await call(path)).headers.get('Location'),'/');
    assert.equal((await call('/checkout')).status,200);
    const entry = await (await call('/')).text();
    assert.match(entry, /按 S <\/span>启动游戏/);
    assert.match(entry, /data-action="continue"/);
    assert.match(entry, /data-action="new_game"/);
    assert.match(entry, /data-action="cloud" class="secondary">其他存档/);
    assert.doesNotMatch(entry, /index\.(pck|wasm)/);
    const manifest = await (await call('/manifest.webmanifest')).json();
    assert.equal(manifest.display, 'standalone');
    assert.equal(manifest.scope, '/');
    const links = await (await call('/.well-known/assetlinks.json')).json();
    assert.equal(links[0].target.package_name, 'com.aipro.firered');
    assert.match(links[0].target.sha256_cert_fingerprints[0], /^([0-9A-F]{2}:){31}[0-9A-F]{2}$/);

    const start = await call('/auth/start', 'POST', {action:'continue', installed:true}, env.GAME_ORIGIN);
    const flow = new URL((await start.json()).login).searchParams.get('state');
    const appCookies = start.headers.getSetCookie().map(value => value.split(';')[0]);
    const finishApp = cookie => call('/auth/app-finish', 'POST', null, env.GAME_ORIGIN, cookie);
    assert.equal((await finishApp(appCookies.join('; '))).status, 202);
    assert.equal((await finishApp(appCookies[0])).status, 410);
    assert.equal((await finishApp(appCookies.join('; '))).status, 202);
    const authorized = await call('/auth/authorize', 'POST', {flow, twitterId:'3', accessToken:'test', privyAccessToken:'test'}, env.TAGAI_ORIGIN);
    assert.equal(authorized.status, 200);
    const {code} = await authorized.json();
    assert.equal((await call('/auth/finish', 'POST', {code}, env.GAME_ORIGIN, appCookies[0])).status, 410);
    assert.equal((await finishApp(appCookies[0])).status, 410);
    const appSession = await finishApp(appCookies.join('; '));
    assert.deepEqual(await appSession.json(), {action:'continue'});
    assert.equal((await finishApp(appCookies.join('; '))).status, 410);

    const bookmark = await call('/game/v0.1.0-title-login/index.html?source=bookmark');
    assert.equal(bookmark.status, 302);
    assert.equal(bookmark.headers.get('Location'), '/game/' + release + '/index.html?source=bookmark');
    const compactURL = await call('/game/v0.1.0-web-compact/index.html');
    assert.equal(compactURL.status, 302);
    assert.equal(compactURL.headers.get('Location'), '/game/' + release + '/index.html');
    const installedURL = await call('/game/v0.1.0-web-staged/index.html?title=1');
    assert.equal(installedURL.status, 302);
    assert.equal(installedURL.headers.get('Location'), '/game/' + release + '/index.html?title=1');
    const previous = await call('/game/v0.1.1-web-touch/index.html?title=1');
    assert.equal(previous.headers.get('Location'), '/game/' + release + '/index.html?title=1');
    assert.equal((await call('/game/' + release + '/index.html')).headers.get('Location'),'/');
    for (const old of Object.keys(builds).filter(version => version !== release)) {
        const bookmark = await call('/game/' + old + '/index.html?source=old');
        assert.equal(bookmark.headers.get('Location'), '/game/' + release + '/index.html?source=old');
        const runtime = await call('/game/' + old + '/index.js', 'HEAD');
        assert.equal(runtime.status, 200);
        assert.equal(Number(runtime.headers.get('Content-Length')), builds[old]['index.js'].size);
    }
    const title = await call('/game/' + release + '/index.html','GET',null,null,await login('1','menu'));
    assert.equal(title.status, 200);
    const titlePage = await title.text();
    assert.match(titlePage, /window.aiproPlayer="[0-9a-f]{64}"/);
    assert.match(titlePage, /"mobile-zone-pallet_town":/);
    const mobile = JSON.parse(titlePage.match(/window\.aiproMobileCore=(\[.*?\]);window\.aiproRegions=/)[1]);
    const desktop = JSON.parse(titlePage.match(/window\.aiproBuildPayload=(\[.*?\]);window\.aiproMobileCore=/)[1]);
    assert.equal(mobile.length, 2);
    mobile.forEach((pack, index) => {
        assert.ok(pack.size > 0 && pack.size < desktop[index + 1].size);
        assert.equal(pack.parts.reduce((n, p) => n + p.length, 0), pack.size);
    });
    assert.equal((await call('/auth/start', 'POST', {action:'invalid'}, env.GAME_ORIGIN)).status, 400);
    assert.equal((await call('/api/room', 'POST', {pin:'1234'})).status, 401);
    await login('3', 'cloud');
    const host = await login('1', 'new_game');
    assert.equal((await call('/gacha')).status,401);
    assert.equal((await call('/api/wallet/assets?wallet=ignored')).status,401);
    assert.equal((await call('/gacha?embed=1','GET',null,null,host)).headers.get('Location'),
        env.TAGAI_ORIGIN+'/api/pokemon-draw?wallet=0x'+'ab'.repeat(20)+'&embed=1');
    assert.equal((await call('/api/gacha/counter')).status,401);
    assert.equal((await call('/gacha?wallet=ignored','GET',null,null,host)).headers.get('Location'),
        env.TAGAI_ORIGIN+'/api/pokemon-draw?wallet=0x'+'ab'.repeat(20));
    assert.deepEqual(await (await call('/api/gacha/counter','GET',null,null,host)).json(),{price:'0.01',balance:'1'});
    const guest = await login('2', 'continue');
    const settings = '/api/session?profile=1';
    assert.equal((await call(settings)).status,401);
    const profile = async cookie => (await call(settings,'GET',null,null,cookie)).json();
    assert.equal((await profile(host)).displayName,'小智');
    assert.equal((await profile(guest)).displayName,'trainer2');
    assert.equal((await profile(appSession.headers.getSetCookie()[0].split(';')[0])).displayName,null);
    const current = await (await call('/api/session','GET',null,null,host)).json();
    assert.equal(current.displayName, undefined);
    // Reproduce a signed, unexpired session created before the profile ID was included.
    const legacy = Buffer.from(JSON.stringify({player:current.player,exp:Date.now()+60000})).toString('base64url');
    const key = await crypto.subtle.importKey('raw',new TextEncoder().encode(env.SESSION_SECRET),{name:'HMAC',hash:'SHA-256'},false,['sign']);
    const signature = Buffer.from(await crypto.subtle.sign('HMAC',key,new TextEncoder().encode(legacy))).toString('base64url');
    assert.equal((await profile('__Host-pokemon='+legacy+'.'+signature)).profileNeedsLogin,true);
    env.TAGAI_NFT_CHECKOUT='enabled';
    const external = await login('4','menu');
    const destination = await call('/checkout','GET',null,null,external);
    assert.equal(new URL(destination.headers.get('Location')).searchParams.get('wallet'),'0x'+'ef'.repeat(20));
    assert.equal((await call('/api/mew','POST',{op:'status'},env.GAME_ORIGIN,external)).status,401);
    const trialAuth = await call('/auth/start','POST',{action:'trial'},env.GAME_ORIGIN,host);
    assert.deepEqual(await trialAuth.json(), {authenticated:true});
    const menuLogin = await call('/auth/start','POST',{action:'menu'},env.GAME_ORIGIN,guest);
    const menuFlow = new URL((await menuLogin.json()).login).searchParams.get('state');
    const bind = accessToken => call('/auth/authorize','POST',{flow:menuFlow,twitterId:'2',accessToken,privyAccessToken:'test'},env.TAGAI_ORIGIN);
    assert.deepEqual(await (await bind('test')).json(),{error:'wallet_pending'});
    assert.ok((await (await bind('refreshed')).json()).code);
    for (const [cookie, byte] of [[external,'ef'],[host,'ab']]) {
        const url = new URL((await call('/wallet','GET',null,null,cookie)).headers.get('Location'));
        assert.equal(url.origin+url.pathname,'https://tagai.fun/bsc/pokemon/wallet');
        assert.equal(url.searchParams.get('wallet'),'0x'+byte.repeat(20));
    }
    const walletInfo = await call('/api/wallet-session','GET',null,env.TAGAI_ORIGIN,external);
    assert.deepEqual(await walletInfo.json(),{wallet:'0x'+'ef'.repeat(20)});
    assert.equal(walletInfo.headers.get('Access-Control-Allow-Credentials'),'true');
    assert.equal((await call('/api/wallet-session','GET',null,env.TAGAI_ORIGIN)).status,401);
    const logout = await call('/auth/logout','POST',{},env.GAME_ORIGIN,host);
    assert.equal(logout.headers.getSetCookie().filter(cookie=>cookie.includes('Max-Age=0')).length,3);
    const direct = await call('/checkout','GET',null,null,host);
    assert.equal(direct.status,302);
    assert.equal(new URL(direct.headers.get('Location')).searchParams.get('wallet'),'0x'+'ab'.repeat(20));
    assert.equal((await call('/checkout','GET',null,null,guest)).status,200);
    assert.equal((await call('/checkout?reconnect=1','GET',null,null,host)).status,200);
    const reusedWallet=await (await call('/auth/start','POST',{action:'checkout'},env.GAME_ORIGIN,host)).json();
    assert.equal(reusedWallet.authenticated,true);
    assert.equal(new URL(reusedWallet.checkout).searchParams.get('wallet'),'0x'+'ab'.repeat(20));
    assert.equal((await (await call('/auth/start','POST',{action:'checkout',reconnect:true},env.GAME_ORIGIN,host)).json()).authenticated,undefined);
    const reconnect = await call('/auth/start','POST',{action:'checkout',installed:true},env.GAME_ORIGIN,guest);
    const flowId = new URL((await reconnect.json()).login).searchParams.get('state');
    const checkoutCookie = reconnect.headers.getSetCookie()[0].split(';')[0];
    const verify = (twitterId,accessToken='test') => call('/auth/authorize','POST',{flow:flowId,twitterId,accessToken,privyAccessToken:'test'},env.TAGAI_ORIGIN);
    assert.deepEqual(await (await verify('2')).json(),{error:'wallet_pending'});
    assert.equal((await verify('1')).status,403);
    const verifiedCode = (await (await verify('2','refreshed')).json()).code;
    assert.equal((await call('/auth/finish','POST',{code:verifiedCode},env.GAME_ORIGIN)).status,410);
    const completed = await call('/auth/finish','POST',{code:verifiedCode},env.GAME_ORIGIN,checkoutCookie);
    const checkout = new URL((await completed.json()).checkout);
    assert.equal(checkout.origin,'https://tagai.fun');
    assert.equal(checkout.pathname, '/pokemon-checkout.html');
    assert.equal(checkout.searchParams.get('wallet'),'0x'+'cd'.repeat(20));
    assert.match(checkout.searchParams.get('order'),/^[a-f0-9-]{36}$/);
    const existing = await call('/auth/start', 'POST', {action:'continue'}, env.GAME_ORIGIN, host);
    assert.deepEqual(await existing.json(), {authenticated:true});
    assert.equal(existing.headers.has('Set-Cookie'), false);
    const {player} = await (await call('/api/session','GET',null,null,host)).json();
    assert.match(player, /^[0-9a-f]{64}$/);
    env.MEW_CARD = {idFromName:id=>id, get:()=>({fetch:(_,init)=>Response.json(JSON.parse(init.body))})};
    const probe = {op:'status', player:'supplied', wallet:'0x'+'cd'.repeat(20)};
    assert.equal((await call('/api/mew','POST',probe,env.GAME_ORIGIN,guest)).status,401);
    assert.equal((await call('/api/mew','POST',probe,'https://other.invalid',host)).status,403);
    assert.deepEqual(await (await call('/api/mew','POST',probe,env.GAME_ORIGIN,host)).json(),
        {op:'status',player,wallet:'0x'+'ab'.repeat(20)});
    const html = await (await call('/game/' + release + '/index.html','GET',null,null,host)).text();
    assert.ok(html.includes(player));
    const part = await call('/game/' + release + '/index.wasm','GET',null,null,host);
    assert.deepEqual(new Uint8Array(await part.arrayBuffer()), new Uint8Array([1,2,3,1,2,3]));

    for (const [kind,v] of [['trade',1],['battle',2]]) {
        const pin = '1234';
        const post = (path, data, who) => call(path,'POST',{...data,pin},env.GAME_ORIGIN,who);
        const {id} = await (await post('/api/room',{kind,v,offer:'v=0 host'},host)).json();
        const room = '/api/room/' + id;
        assert.equal((await post(room + '/join',{kind,v},host)).status,409);
        assert.equal((await call(room + '/join','POST',{kind,v,pin:'0000'},env.GAME_ORIGIN,guest)).status,403);
        assert.equal((await post(room + '/join',{kind,v},guest)).status,200);
        assert.equal((await post(room + '/answer',{answer:'v=0 guest'},guest)).status,200);
        const ice = {n:'candidate:1',m:'0',i:0};
        assert.equal((await post(room + '/ice',{side:'guest',candidates:[ice]},guest)).status,200);
        assert.deepEqual(await (await call(room + '?pin=1234&side=host','GET',null,null,host)).json(), {answer:'v=0 guest',ice:[ice]});
        assert.equal((await call(room + '?pin=1234','DELETE',null,env.GAME_ORIGIN,guest)).status,403);
        assert.equal((await call(room + '?pin=1234','DELETE',null,env.GAME_ORIGIN,host)).status,200);
    }
});

test('partial download only returns the requested suffix even when static assets ignore Range', async () => {
    const name = 'b'.repeat(64) + '.bin';
    const env = {GAME_ASSETS:{fetch:async req=>{
        assert.equal(new URL(req.url).pathname,'/payload/sha256/' + name);
        return new Response(new Uint8Array([1,2,3,4,5]));
    }}};
    const request = start => new Request('https://test.invalid/_resume/sha256/' + name,{headers:{Range:'bytes='+start+'-'}});
    const response = await worker.fetch(request(2),env);
    assert.equal(response.status,206);
    assert.equal(response.headers.get('Content-Range'),'bytes 2-4/5');
    assert.deepEqual([...new Uint8Array(await response.arrayBuffer())],[3,4,5]);
    assert.equal((await worker.fetch(request(5),env)).status,416);
    const resumed = await worker.fetch(new Request('https://test.invalid/_resume/sha256/' + name + '?from=4'),env);
    assert.deepEqual([...new Uint8Array(await resumed.arrayBuffer())],[5]);
    const slice = await worker.fetch(new Request('https://test.invalid/_resume/sha256/' + name + '?from=1&end=3'),env);
    assert.equal(slice.headers.get('Content-Range'),'bytes 1-2/5');
    assert.deepEqual([...new Uint8Array(await slice.arrayBuffer())],[2,3]);
});
