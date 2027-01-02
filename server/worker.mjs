import {nativeAccountId} from "./native-account.mjs";
import {collection} from './collection.mjs';
import {walletAssets} from './wallet-assets.mjs';
import {expireMatches} from './pvp-match.mjs';
import {finalizedRead} from './bsc-read.mjs';
import {mintQuote} from './nft-mint-quote.mjs';
import {gameData} from './competition.mjs';
import { GameState, roomRoute } from './rooms.mjs';
import { home, script, gameLogin, titleCss } from './site.mjs';
import { androidAssetLinks, installHead, manifest, serviceWorker } from './pwa.mjs';
import { builds } from './build-manifest.mjs';
import {card, MewCard} from './mew.mjs';
export { GameState, MewCard };

const enc = new TextEncoder();
const sessionName = '__Host-pokemon';
const flowName = '__Host-pokemon-flow';
const appKeyName = '__Host-pokemon-app-key';
const confidential = { 'Cache-Control': 'no-store', 'Referrer-Policy': 'no-referrer' };
const cookie = (name, value, age) => `${name}=${value}; Path=/; Secure; HttpOnly; SameSite=Lax; Max-Age=${age}`;
const getCookie = (req, name) => (req.headers.get('Cookie') || '').split('; ').find(v => v.startsWith(name + '='))?.slice(name.length + 1);
const json = (data, status = 200, headers = {}) => Response.json(data, { status, headers: { ...confidential, ...headers } });
const state = (env, id) => env.GAME_STATE.get(env.GAME_STATE.idFromName(id));
const uuid = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const signKey = (env) => crypto.subtle.importKey('raw', enc.encode(env.SESSION_SECRET), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign', 'verify']);
const base64 = bytes => btoa(String.fromCharCode(...new Uint8Array(bytes))).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
const unbase64 = value => Uint8Array.from(atob(value.replaceAll('-', '+').replaceAll('_', '/')), c => c.charCodeAt(0));

function checkoutFor(env, wallet) {
    if (env.TAGAI_NFT_CHECKOUT !== 'enabled' || !/^0x[0-9a-f]{40}$/i.test(wallet ?? '')) return null;
    return 'https://tagai.fun/pokemon-checkout.html?wallet=' + wallet.toLowerCase() + '&order=' + crypto.randomUUID();
}

// The TagAI profile is indexed by the same identity authenticated by pokemonIdentity.
// Use its external wallet only as a checkout destination, never as an ownership proof.
async function tagaiProfile(env, twitterId) {
    const url = new URL('/user/getUserProfile', env.TAGAI_API);
    url.searchParams.set('twitterId', twitterId);
    const response = await fetch(url.href, {signal:AbortSignal.timeout(5000)});
    if (!response.ok) return;
    const result = await response.json();
    const user = result.success === true ? result.data : result;
    return user?.twitterId != null && String(user.twitterId) === twitterId ? user : undefined;
}

async function externalCheckoutAddress(env, twitterId) {
    const user = await tagaiProfile(env, twitterId);
    if (user?.walletType === 0 &&
        /^0x[0-9a-f]{40}$/i.test(user.ethAddr)) return user.ethAddr.toLowerCase();
}

function walletPage(wallet) {
    return /^0x[0-9a-f]{40}$/i.test(wallet ?? '') ? 'https://tagai.fun/bsc/pokemon/wallet?wallet='+wallet.toLowerCase() : null;
}

async function readSession(req, env) {
    const value = getCookie(req, sessionName);
    if (!value || value.length > 1800) return null;
    try {
        const [payload, sig, extra] = value.split('.');
        if (extra || !await crypto.subtle.verify('HMAC', await signKey(env), unbase64(sig), enc.encode(payload))) return null;
        const s = JSON.parse(new TextDecoder().decode(unbase64(payload)));
        return s.exp > Date.now() && /^[0-9a-f]{64}$/.test(s.player) ? s : null;
    } catch { return null; }
}

export async function body(req, limit = 65536) {
    if (!req.headers.get('Content-Type')?.startsWith('application/json')) throw new Error('invalid_body');
    const reader = req.body?.getReader();
    if (!reader) throw new Error('invalid_body');
    const decoder = new TextDecoder();
    let size = 0;
    let text = '';
    while (true) {
        const {done, value} = await reader.read();
        if (done) break;
        size += value.byteLength;
        if (size > limit) { await reader.cancel(); throw new Error('body_too_large'); }
        text += decoder.decode(value, { stream: true });
    }
    return JSON.parse(text + decoder.decode());
}

const assets = {
    'index.html': 'text/html; charset=utf-8', 'index.js': 'text/javascript', 'index.wasm': 'application/wasm',
    'index.pck': 'application/octet-stream', 'index.png': 'image/png', 'index.icon.png': 'image/png',
    'index.apple-touch-icon.png': 'image/png', 'index.audio.worklet.js': 'text/javascript',
    'index.audio.position.worklet.js': 'text/javascript',
};

async function gameAsset(req, env, pathname, player) {
    const [, , version, file = 'index.html', extra] = pathname.split('/');
    if (extra || !Object.hasOwn(builds, version) || !Object.hasOwn(assets, file || 'index.html')) return json({}, 404);
    // Old pages may still request their original engine, PCK or audio worklet.
    // New HTML navigations are redirected to the active version below.
    const name = file || 'index.html';
    if (!['GET', 'HEAD'].includes(req.method)) return json({}, 405);
    const fileInfo = builds[version]?.[name];
    if (!fileInfo) return json({error: 'build_unavailable'}, 503);
    const {size, parts} = fileInfo;
    const headers = {'Content-Type': assets[name], 'Content-Length': String(size),
        'Cache-Control': 'public, max-age=86400, no-transform', 'Referrer-Policy': 'no-referrer', 'X-Content-Type-Options': 'nosniff'};
    const getPart = part => env.GAME_ASSETS.fetch(new Request(new URL('/' + part, req.url), {headers: {'Accept-Encoding': 'identity'}}));
    if (name === 'index.html') {
        headers['Content-Security-Policy'] = "frame-ancestors 'none'; base-uri 'none'";
        headers['Cache-Control'] = 'no-store';
        delete headers['Content-Length'];
        if (req.method === 'HEAD') return new Response(null, {headers});
        const data = await getPart(parts[0]);
        if (!data.ok) return json({error:'build_unavailable'}, 503);
        let html = await data.text();
        const files = builds[version];
        const staged = files['index-world.pck'] && files['index-boot.pck'];
        const payload = (staged ? ['index.wasm', 'index-boot.pck', 'index-world.pck'] : ['index.wasm', 'index.pck']).map(file => ({
            size: builds[version][file].size, parts: files[file].payload, legacy: files[file].legacy, bundles: files[file].bundles,
        }));
        const regions = Object.fromEntries(Object.entries(files).filter(([name]) => /^index-(?:mobile-)?(zone|town|kit|music|dex|actor|portrait)-/.test(name)).map(([name, info]) =>
            [name.slice(6, -4), {size: info.size, parts: info.payload, requires: info.requires}]));
        const mobileCore = ['index-mobile-boot.pck', 'index-mobile-world.pck'].map(name => {
            const pack = files[name];
            return pack ? {size:pack.size, parts:pack.payload, bundles:pack.bundles} : null;
        });
        if (payload.every(file => file.parts)) {
            html = html.replace('user-scalable=no, initial-scale=1.0', 'user-scalable=no, initial-scale=1.0, viewport-fit=cover')
                .replace('src="index.js"', 'src="index.js?payload=8"')
                .replace('engine.startGame({', 'window.aiproStartGame(engine, GODOT_CONFIG, {')
                .replace("setStatusMode('notice');", "setStatusMode('notice'); window.aiproAddLoadRetry(statusNotice);")
                .replace('</head>', '<style>.aipro-load-detail{position:absolute;left:0;right:0;bottom:16%;text-align:center;color:white;text-shadow:0 1px 3px black;font:16px system-ui;pointer-events:none} #status-notice button{margin-top:1em;padding:0.5em 1em}</style><script>window.aiproBuildPayload=' + JSON.stringify(payload) + ';window.aiproMobileCore=' + JSON.stringify(mobileCore) + ';window.aiproRegions=' + JSON.stringify(regions) + ';</script><script src="/public/vendor/pako-inflate-1.0.11.js"></script><script src="/public/mobile-pack.js?v=4"></script><script src="/public/game-loader.js?v=35"></script></head>');
        }
        return new Response(html.replace('</head>', installHead + '<script>window.aiproPlayer=' + JSON.stringify(player ?? '') + ';</script><script src="/game-login.js"></script><script src="/public/game-draw.js"></script></head>'), {headers});
    }
    if (req.method === 'HEAD') return new Response(null, {headers});
    // Keep the declared length on the wire and let a failed part abort the download.
    const {readable, writable} = typeof FixedLengthStream === 'function'
        ? new FixedLengthStream(size) : new TransformStream();
    void (async () => {
        try {
            for (const part of parts) {
                const response = await getPart(part);
                if (!response.ok || !response.body) throw Error('Missing build part');
                await response.body.pipeTo(writable, {preventClose: true, preventAbort: true});
            }
            await writable.close();
        } catch (error) {
            await writable.abort(error).catch(() => {});
        }
    })();
    return new Response(readable, {headers});
}

export default {
    async scheduled(_event, env) {
        const [response] = await Promise.all([
            card(env).fetch('https://card/check',{method:'POST',body:JSON.stringify({op:'tick'})}),
            expireMatches(env.LEAGUE_DB)
        ]);
        if (!response.ok) throw Error('Card checkpoint pending');
    },
    async fetch(req, env) {
        const url = new URL(req.url);
        const path = url.pathname;
        if (req.method === 'GET' && /^\/_resume\/sha256\/[a-f0-9]{64}\.bin$/.test(path)) {
            const offset = url.searchParams.get('from') ?? /^bytes=(\d+)-$/.exec(req.headers.get('Range') || '')?.[1];
            if (!/^\d{1,7}$/.test(offset || '')) return new Response(null, {status:416});
            const source = new URL(path.replace('/_resume/', '/payload/'), url);
            const response = await env.GAME_ASSETS.fetch(new Request(source, {headers:{'Accept-Encoding':'identity'}}));
            if (!response.ok) return new Response(null, {status:response.status});
            const start = Number(offset);
            if (Number(response.headers.get('Content-Length')) > 1048576) {
                await response.body?.cancel();
                return new Response(null, {status:416});
            }
            const bytes = new Uint8Array(await response.arrayBuffer());
            const size = bytes.length;
            if (size <= start || size > 1048576) return new Response(null, {status:416});
            const end = Number(url.searchParams.get('end') ?? size);
            if (!Number.isSafeInteger(end) || end <= start || end > size) return new Response(null, {status:416});
            return new Response(bytes.subarray(start, end), {status:206, headers:{
                'Content-Type':'application/octet-stream', 'Cache-Control':'no-store, no-transform',
                'Content-Range': 'bytes ' + start + '-' + (end - 1) + '/' + size,
            }});
        }
        const origin = req.headers.get('Origin');
        const cors = {'Access-Control-Allow-Origin': env.TAGAI_ORIGIN, Vary: 'Origin'};
        const session = await readSession(req, env);
        const ready = typeof env.SESSION_SECRET === 'string' && env.SESSION_SECRET.length >= 32;
        if (path === '/api/nft-mint-quote' && req.method === 'GET') {
            try {
                const quote = await mintQuote(env);
                const checkout = checkoutFor(env, session?.wallet ?? session?.checkoutWallet);
                return json({...quote,checkout});
            }
            catch { return json({error:'quote_unavailable'},503); }
        }
        if (path === '/healthz/mew' && req.method === 'GET') return card(env).fetch('https://card/check',{method:'POST',body:JSON.stringify({op:'health'})});
        if (path === '/healthz') return json({ready}, ready ? 200 : 503);
        if (['/game','/game/'].includes(path)) return new Response(null,{status:302,headers:{...confidential,Location:'/'}});
        if (path === '/api/collection') return collection(req,env,session,body,json);
        if (path === '/api/wallet/assets' && req.method === 'GET') {
            const wallet = session?.wallet ?? session?.checkoutWallet;
            if (!/^0x[0-9a-f]{40}$/i.test(wallet ?? '')) return json({},401);
            const page = url.searchParams.get('page');
            if (page !== null && !/^(0|[1-9][0-9]{0,8})$/.test(page)) return json({},400);
            try { return json(await finalizedRead(env,(block,call,balance)=>walletAssets(wallet,call,balance,page))); }
            catch { return json({error:'wallet_unavailable'},503); }
        }
        if (path === '/api/wallet-session' && req.method === 'GET' && origin === env.TAGAI_ORIGIN) {
            const wallet = session?.wallet ?? session?.checkoutWallet;
            return json(wallet ? {wallet} : {}, wallet ? 200 : 401, {...cors, 'Access-Control-Allow-Credentials':'true'});
        }
        if (path === '/api/gacha/card' && req.method === 'GET') {
            const id=url.searchParams.get('id');
            if (!/^0x[0-9a-f]{1,64}$/.test(id ?? '')) return json({},400,cors);
            try {
                const reply=await fetch('https://begbet.fun/api/nfts/renaiss?id='+id,{signal:AbortSignal.timeout(5000)});
                if (!reply.ok) return json({},reply.status,cors);
                const metadata=await reply.json();
                return json({name:metadata.name,image:metadata.image,
                    grade:metadata.attributes?.find(a=>a.trait_type==='Grade')?.value},200,cors);
            } catch { return json({},503,cors); }
        }
        if (path === '/api/gacha/counter' && req.method === 'GET') {
            const wallet=session?.wallet ?? session?.checkoutWallet;
            if (!/^0x[0-9a-f]{40}$/i.test(wallet ?? '')) return json({},401);
            try {
                const format=wei=>{
                    const digits=wei.toString().padStart(19,'0');
                    return digits.slice(0,-18)+(('.'+digits.slice(-18)).replace(/0+$/,'').replace(/\.$/,''));
                };
                const data=await finalizedRead(env,async (_block,call,balance,getGasPrice)=>{
                    const gasPrice=await getGasPrice();
                    if (BigInt(gasPrice)<=0n) throw Error('Invalid gas price');
                    const [price,holding]=await Promise.all([call('0x7C9028e6BC41b21343c6CBFE41b59a6eA833aa30','0x987df4cd',gasPrice),balance(wallet)]);
                    if (!/^0x[0-9a-f]{192}$/i.test(price)) throw Error('quote');
                    return {price:format(BigInt('0x'+price.slice(-64))),balance:format(BigInt(holding))};
                });
                return json(data);
            } catch { return json({},503); }
        }
        if (path === '/gacha' && req.method === 'GET') {
            const wallet = session?.wallet ?? session?.checkoutWallet;
            if (!/^0x[0-9a-f]{40}$/i.test(wallet ?? ''))
                return new Response('请先在游戏首页登录 TagAI，再返回商铺。', {status:401,headers:{...confidential,'Content-Type':'text/plain; charset=utf-8'}});
            return new Response(null,{status:302,headers:{...confidential,Location:env.TAGAI_ORIGIN+'/api/pokemon-draw?wallet='+wallet.toLowerCase()+(url.searchParams.get('embed')==='1'?'&embed=1':'')}});
        }
        if (path === '/wallet') {
            const target = walletPage(session?.wallet ?? session?.checkoutWallet);
            if (target) return new Response(null,{status:302,headers:{...confidential,Location:target}});
        }
        if (path === '/checkout') {
            const checkout = checkoutFor(env, session?.wallet ?? session?.checkoutWallet);
            if (checkout && url.searchParams.get('reconnect') !== '1') return new Response(null,{status:302,headers:{...confidential,Location:checkout}});
        }
        if (path === '/' || path === '/checkout' || path === '/wallet') return new Response(home(env.ASSET_PREFIX), {headers: {
            ...confidential, 'Content-Type': 'text/html; charset=utf-8',
            'Content-Security-Policy': "default-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'",
        }});
        if (path === '/manifest.webmanifest') return Response.json(manifest, {headers: {
            'Content-Type': 'application/manifest+json', 'Cache-Control': 'public, max-age=300',
        }});
        if (path === '/.well-known/assetlinks.json') return Response.json(androidAssetLinks, {headers: {
            'Cache-Control': 'public, max-age=300',
        }});
        if (path === '/sw.js') return new Response(serviceWorker, {headers: {
            ...confidential, 'Content-Type': 'text/javascript; charset=utf-8',
        }});
        if (/^\/icons\/(icon-(192|512)|apple-touch-icon)\.png$/.test(path)) {
            return env.GAME_ASSETS.fetch(new Request(new URL('/public/' + path.split('/').pop(), req.url), req));
        }
        if (path === '/download/Pokemon-FireRed-AIPRO-Online.apk' && ['GET', 'HEAD'].includes(req.method)) {
            const asset = await env.GAME_ASSETS.fetch(req);
            if (!asset.ok) return json({}, 404);
            const headers = new Headers(asset.headers);
            headers.set('Content-Type', 'application/vnd.android.package-archive');
            headers.set('Content-Disposition', 'attachment; filename="Pokemon-FireRed-AIPRO-Online.apk"');
            return new Response(asset.body, {status: asset.status, headers});
        }
        if (path === '/title.css') return new Response(titleCss, {
            headers: {'Content-Type': 'text/css; charset=utf-8', 'Cache-Control': 'public, max-age=300'},
        });
        if (path === '/site.js' || path === '/game-login.js') return new Response(path === '/site.js' ? script : gameLogin, {
            headers: { ...confidential, 'Content-Type': 'text/javascript; charset=utf-8' },
        });
        if (['GET', 'HEAD'].includes(req.method) &&
            /^\/game\/(?:v0\.2\.[1-9][0-9]*|v0\.2\.0-[a-z0-9-]+|v0\.1\.1-web(?:-mobile|-paged|-touch)?|v0\.1\.0-(?:title-login|web-compact|web-staged|web-recovery|web-regions|web-lean|web-return))(?:\/index\.html|\/)?$/.test(path) &&
            path.split('/')[2] !== env.ASSET_PREFIX) {
            const target = '/game/' + env.ASSET_PREFIX + '/index.html' + url.search;
            return new Response(null, {status: 302, headers: {...confidential, Location: target}});
        }
        if (!session && ['GET','HEAD'].includes(req.method) && /^\/game\/[^/]+\/(?:index\.html)?$/.test(path))
            return new Response(null,{status:302,headers:{...confidential,Location:'/'}});
        if (path.startsWith('/game/')) return gameAsset(req, env, path, session?.player);
        if (['/api/pvp','/api/official','/api/saves','/api/league','/api/gift','/api/daily','/api/challenge'].includes(path))
            return gameData(req,env,session,body,json);
        if (path === '/api/mew' && req.method === 'POST') {
            if (!session || !session.wallet) return json({error:'wallet_login_required'},401);
            if (origin !== env.GAME_ORIGIN) return json({},403);
            const data = await body(req,8192).catch(() => null);
            if (!['status','claim','save'].includes(data?.op)) return json({},400);
            return card(env).fetch('https://card/check',{method:'POST',
                body:JSON.stringify({...data, player:session.player, wallet:session.wallet})});
        }
        if (path === '/api/session' && req.method === 'GET') {
            if (!session) return json({}, 401);
            const data = {player: session.player, address: session.wallet ?? session.checkoutWallet};
            if (url.searchParams.get('profile') === '1') {
                if (!session.twitterId) data.profileNeedsLogin = true;
                else {
                    const profile = await tagaiProfile(env, session.twitterId).catch(() => null);
                    data.displayName = [profile?.twitterName, profile?.twitterUsername]
                        .find(value => typeof value === 'string' && value.trim())?.trim() ?? null;
                }
            }
            return json(data);
        }
        if (path === '/auth/start' && req.method === 'POST' && origin === env.GAME_ORIGIN) {
            if (!ready) return json({error: 'login_unavailable'}, 503);
            const {action, installed, reconnect} = await body(req, 1024).catch(() => ({}));
            if (!['menu', 'new_game', 'continue', 'cloud', 'collection', 'trial', 'checkout', 'wallet', 'native'].includes(action)) return json({error: 'invalid_action'}, 400);
            if (action === 'checkout' && env.TAGAI_NFT_CHECKOUT !== 'enabled') return json({error:'checkout_unavailable'},503);
            if (session && action === 'checkout' && reconnect !== true) {
                const checkout = checkoutFor(env,session.wallet ?? session.checkoutWallet);
                if (checkout) return json({authenticated:true,checkout});
            }
            if (session && action === 'wallet' && walletPage(session.wallet ?? session.checkoutWallet))
                return json({authenticated:true,checkout:walletPage(session.wallet ?? session.checkoutWallet)});
            if (session && !['checkout','wallet','native'].includes(action) && (action !== 'menu' || session.wallet || session.checkoutWallet)) return json({authenticated: true});
            const flow = crypto.randomUUID();
            const appKey = installed === true && !['checkout','wallet'].includes(action) ? crypto.randomUUID() : null;
            const created = await state(env, 'auth:' + flow).fetch('https://state/start', {
                method: 'POST', body: JSON.stringify({action, appKey, expectedPlayer:['checkout','wallet'].includes(action) ? session?.player : undefined}),
            });
            if (!created.ok) return json({error: 'login_unavailable'}, 503);
            const login = new URL('/pokemon-login.html', env.TAGAI_ORIGIN);
            login.searchParams.set('state', flow);
            const response = json({login: login.href}, 200, {'Set-Cookie': cookie(flowName, flow, 900)});
            if (appKey) response.headers.append('Set-Cookie', cookie(appKeyName, appKey, 900));
            return response;
        }
        if (path === '/auth/authorize') {
            if (origin !== env.TAGAI_ORIGIN) return json({}, 403);
            if (req.method === 'OPTIONS') return new Response(null, {status: 204, headers: {
                ...cors, 'Access-Control-Allow-Methods': 'POST', 'Access-Control-Allow-Headers': 'content-type',
            }});
            if (!ready || req.method !== 'POST') return json({}, 503, cors);
            try {
                const { flow, accessToken, privyAccessToken, twitterId } = await body(req, 18000);
                if (!uuid.test(flow) || typeof twitterId !== 'string' || twitterId.length > 254 ||
                    typeof accessToken !== 'string' || typeof privyAccessToken !== 'string') return json({}, 400, cors);
                const flowState = state(env, 'auth:' + flow);
                const pending = await flowState.fetch('https://state/pending');
                if (!pending.ok) return json({error: 'expired'}, 410, cors);
                const verified = await fetch(env.TAGAI_API + '/auth/pokemonIdentity', {
                    method: 'POST', headers: {'Content-Type': 'application/json', accesstoken: accessToken},
                    body: JSON.stringify({twitterId, privyAccessToken}), signal: AbortSignal.timeout(15000),
                });
                const result = await verified.json();
                const identity = result.success === true ? result.data : result.success === undefined ? result : null;
                const did = identity?.did;
                if (!verified.ok || typeof did !== 'string' || !did.startsWith('did:privy:')) {
                    return json({error: result.error === 'wallet_pending' ? 'wallet_pending' : 'identity_unavailable'}, 401, cors);
                }
                const flowInfo = await pending.json();
                const digest = await crypto.subtle.digest('SHA-256', enc.encode(did));
                const player = [...new Uint8Array(digest)].map(value => value.toString(16).padStart(2, '0')).join('');
                if (flowInfo.expectedPlayer && flowInfo.expectedPlayer !== player) return json({error:'account_mismatch'},403,cors);
                const wallet = /^0x[0-9a-f]{40}$/i.test(identity.wallet ?? '') ? identity.wallet.toLowerCase() : undefined;
                let checkoutWallet;
                if (!wallet) {
                    try { checkoutWallet = await externalCheckoutAddress(env,twitterId); }
                    catch { if (['menu','checkout','wallet'].includes(flowInfo.action)) return json({error:'identity_unavailable'},503,cors); }
                }
                if (['menu','wallet','checkout'].includes(flowInfo.action) && !wallet && !checkoutWallet)
                    return json({error:'wallet_pending'},401,cors);
                const accountId = flowInfo.action === 'native' ? await nativeAccountId(env.TAGAI_API,twitterId,accessToken) : undefined;
                const code = crypto.randomUUID();
                const stored = await flowState.fetch('https://state/issue', {method: 'POST', body: JSON.stringify({player, code, wallet, checkoutWallet, twitterId, accountId})});
                // The community opener redeems via its bound app cookie, never a URL fragment.
                return stored.ok ? json(flowInfo.action === 'native' ? {native:true} : {code}, 200, cors) : json({error: 'expired'}, 410, cors);
            } catch {
                return json({error: 'identity_unavailable'}, 502, cors);
            }
        }
        if (['/auth/finish', '/auth/app-finish'].includes(path) && req.method === 'POST' && origin === env.GAME_ORIGIN) {
            const flow = getCookie(req, flowName);
            if (!ready || !uuid.test(flow)) return json({error: 'expired'}, 410);
            const appFinish = path === '/auth/app-finish';
            const key = appFinish ? getCookie(req, appKeyName) : (await body(req, 1024).catch(() => null))?.code;
            if (!uuid.test(key)) return json({error: 'expired'}, 410);
            const operation = appFinish ? 'app-finish' : 'consume';
            const consumed = await state(env, 'auth:' + flow).fetch('https://state/' + operation, {
                method: 'POST', body: key,
            });
            if (consumed.status === 202) return json({pending: true}, 202);
            if (!consumed.ok) return json({error: 'expired'}, 410);
            const { player, action, wallet, checkoutWallet, twitterId, accountId } = await consumed.json();
            const age = 86400;
            const serialized = base64(enc.encode(JSON.stringify({player, wallet, checkoutWallet, twitterId, accountId, exp: Date.now() + age * 1000})));
            const sig = base64(await crypto.subtle.sign('HMAC', await signKey(env), enc.encode(serialized)));
            const response = action === 'wallet' ? json({action,checkout:walletPage(wallet ?? checkoutWallet)}) : action === 'checkout' ? json({action,checkout:checkoutFor(env,wallet ?? checkoutWallet)}) : json(action === 'native' ? {action,accountId} : {action});
            response.headers.append('Set-Cookie', cookie(sessionName, serialized + '.' + sig, age));
            response.headers.append('Set-Cookie', cookie(flowName, '', 0));
            if (appFinish) response.headers.append('Set-Cookie', cookie(appKeyName, '', 0));
            return response;
        }
        if (path === '/auth/logout' && req.method === 'POST' && origin === env.GAME_ORIGIN) {
            const response = json({ok:true});
            for (const name of [sessionName,flowName,appKeyName]) response.headers.append('Set-Cookie',cookie(name,'',0));
            return response;
        }
        if (path === '/api/ice' && req.method === 'GET' && session) {
            return json({iceServers: await iceServers(env)});
        }
        if (path.startsWith('/api/room')) {
            if (!session) return json({error: 'http'}, 401);
            if (origin && origin !== env.GAME_ORIGIN) return json({error: 'http'}, 403);
            return roomRoute(req, env, session.player, body);
        }
        return json({}, 404);
    },
};

async function iceServers(env) {
    const stun = [{urls: ['stun:stun.l.google.com:19302']}];
    if (!env.TURN_KEY_ID || !env.TURN_KEY_TOKEN) return stun;
    try {
        const res = await fetch(`https://rtc.live.cloudflare.com/v1/turn/keys/${env.TURN_KEY_ID}/credentials/generate-ice-servers`, {
            method: 'POST', headers: {Authorization: 'Bearer ' + env.TURN_KEY_TOKEN, 'Content-Type': 'application/json'},
            body: JSON.stringify({ttl: 3600}), signal: AbortSignal.timeout(5000),
        });
        const {iceServers} = await res.json();
        return res.ok && Array.isArray(iceServers) ? iceServers : stun;
    } catch { return stun; }
}

// Private Play binding only. The verified subject comes from TagAI's
// Privy verification during login, never a client field or a save name.
export async function exchangePlayIdentity(env, {accountId, wallet, proof, legacy, verified}) {
    if (!/^[1-9]\d{0,19}$/.test(accountId) || !/^0x[0-9a-f]{40}$/.test(wallet) || /^0x0+$/.test(wallet)) return null;
    const key = await signKey(env);
    const sign = async input => base64(await crypto.subtle.sign('HMAC', key, enc.encode(input)));
    const domain = 'tagclaw:pokemon:link:v1:';
    if (verified && (!/^[a-f0-9]{64}$/.test(verified.player) ||
        typeof verified.subject!=='string' || !verified.subject || verified.subject.length>254 ||
        verified.accountId!==accountId || verified.wallet!==wallet)) return null;
    let link;
    if (proof) {
        try {
            const [data, signature, extra] = proof.split('.');
            if (extra !== undefined || !await crypto.subtle.verify('HMAC',key,unbase64(signature),enc.encode(domain+data))) return null;
            link = JSON.parse(new TextDecoder().decode(unbase64(data)));
        } catch { return null; }
    } else if (legacy) {
        const original = await readSession(new Request(env.GAME_ORIGIN,{headers:{Cookie:legacy}}),env);
        if (!original || original.playOnly || original.accountId!==accountId ||
            (original.wallet ?? original.checkoutWallet)?.toLowerCase()!==wallet) return null;
        link = {player:original.player,accountId,wallet:original.wallet,checkoutWallet:original.checkoutWallet,twitterId:original.twitterId};
    } else if (verified) {
        link={player:verified.player,accountId,wallet,twitterId:verified.subject};
    }
    if (verified && (link?.player!==verified.player || (link.wallet ?? link.checkoutWallet)?.toLowerCase()!==wallet ||
        typeof link.twitterId!=='string' || link.twitterId.toLowerCase()!==verified.subject.toLowerCase())) return null;
    if (!proof && link) {
        const data = base64(enc.encode(JSON.stringify(link)));
        proof = data+'.'+await sign(domain+data);
    }
    if (!link || link.accountId!==accountId || (link.wallet ?? link.checkoutWallet)?.toLowerCase()!==wallet) return null;
    const payload = base64(enc.encode(JSON.stringify({...link,playOnly:true,exp:Date.now()+3600000})));
    return {proof,cookie:sessionName+'='+payload+'.'+await sign(payload)};
}
