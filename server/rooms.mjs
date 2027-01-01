const alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
const roomId = /^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$/;
const pinCode = /^\d{4}$/;
const role = value => value === 'host' || value === 'guest';
const sdp = value => typeof value === 'string' && value.startsWith('v=0') && value.length <= 16000;
const response = (data, status = 200) => Response.json(data, {status, headers:{'Cache-Control':'no-store', 'Referrer-Policy':'no-referrer'}});
const fail = (error, status) => response({error}, status);
const clearIdentity = flow => {
    delete flow.wallet;
    delete flow.checkoutWallet;
    delete flow.twitterId;
    delete flow.accountId;
};

export async function roomRoute(req, env, player, parse) {
    const url = new URL(req.url);
    const [, api, room, id, action, extra] = url.pathname.split('/');
    if (api !== 'api' || room !== 'room' || extra !== undefined) return fail('not_found', 404);
    const method = req.method;
    const payload = ['POST'].includes(method) ? await parse(req).catch(() => null) : Object.fromEntries(url.searchParams);
    if (!payload || !pinCode.test(payload.pin)) return fail('bad_pin', 400);
    const useRoom = key => env.GAME_STATE.get(env.GAME_STATE.idFromName('room:' + key));
    const forward = (key, op) => useRoom(key).fetch('https://state/room/' + op, {
        method: 'POST', body: JSON.stringify({...payload, player}),
    });
    if (!id && action === undefined && method === 'POST') {
        const quota = env.GAME_STATE.get(env.GAME_STATE.idFromName('quota:' + player));
        if (!(await quota.fetch('https://state/quota/create', {method:'POST'})).ok) return fail('http', 429);
        for (let i = 0; i < 5; i++) {
            const key = Array.from(crypto.getRandomValues(new Uint8Array(6)), n => alphabet[n % alphabet.length]).join('');
            const result = await forward(key, 'create');
            if (result.ok) return response({id:key});
            if (result.status !== 409) return result;
        }
        return fail('http', 503);
    }
    if (!roomId.test(id ?? '')) return fail('not_found', 404);
    if (action === 'join' && method === 'POST') {
        const quota = env.GAME_STATE.get(env.GAME_STATE.idFromName('quota:' + player));
        if (!(await quota.fetch('https://state/quota/join', {method:'POST'})).ok) return fail('http', 429);
        return forward(id, 'join');
    }
    if (method === 'POST' && ['answer','ice'].includes(action)) return forward(id, action);
    if (action === undefined && method === 'GET') return forward(id, 'poll');
    if (action === undefined && method === 'DELETE') return forward(id, 'delete');
    return fail('not_found', 404);
}

export class GameState {
    constructor(ctx) { this.store = ctx.storage; }
    async alarm() {
        // Alarms may be delivered after a room ID or login flow was reused.
        // Read and expire each current record in the same transaction.
        await this.store.transaction(async tx => {
            const now = Date.now();
            let next = Infinity;
            for (const key of ['room','flow','joins','creates']) {
                const record = await tx.get(key);
                if (!record) continue;
                const deadline = record.expires ?? (record.window + 2) * 60000;
                if (deadline <= now) await tx.delete(key);
                else next = Math.min(next, deadline);
            }
            if (Number.isFinite(next)) await tx.setAlarm(next);
        });
    }
    async fetch(req) {
        const path = new URL(req.url).pathname;
        if (path === '/start') {
            await this.store.put('flow', { ...await req.json(), expires:Date.now() + 900000 });
            await this.store.setAlarm(Date.now() + 910000);
            return response({});
        }
        if (path.startsWith('/quota/')) {
            const key = path.endsWith('/join') ? 'joins' : 'creates';
            const window = Math.floor(Date.now() / 60000);
            return this.store.transaction(async tx => {
                const old = await tx.get(key);
                const value = old?.window === window ? old.count : 0;
                if (value >= (key === 'joins' ? 12 : 5)) return fail('http', 429);
                await tx.put(key, {window, count:value+1});
                await tx.setAlarm(Date.now() + 120000);
                return response({});
            });
        }
        if (path.startsWith('/room/')) {
            const data = await req.json();
            return this.store.transaction(tx => this.room(tx, path.slice(6), data));
        }
        const payload = req.method === 'POST' ? await req.text() : '';
        return this.store.transaction(async tx => {
            const flow = await tx.get('flow');
            if (!flow || flow.expires <= Date.now()) return fail('expired', 410);
            if (flow.code && flow.codeExpires <= Date.now()) {
                if (flow.appKey) return fail('expired', 410);
                delete flow.code;
                delete flow.player;
                delete flow.codeExpires;
                clearIdentity(flow);
                await tx.put('flow',flow);
            }
            if (path === '/pending' && !flow.code) return response({action:flow.action,expectedPlayer:flow.expectedPlayer});
            if (path === '/issue' && !flow.code) {
                clearIdentity(flow);
                await tx.put('flow', {...flow, ...JSON.parse(payload), codeExpires:flow.appKey ? flow.expires : Date.now()+60000});
                return response({});
            }
            const appFinish = path === '/app-finish' && flow.appKey && flow.appKey === payload;
            if (appFinish && !flow.code) return response({pending: true}, 202);
            if (flow.code && (appFinish || (path === '/consume' && !flow.appKey && flow.code === payload))) {
                await tx.delete('flow');
                return response({player:flow.player, action:flow.action, wallet:flow.wallet, checkoutWallet:flow.checkoutWallet, twitterId:flow.twitterId,accountId:flow.accountId});
            }
            return fail('expired', 410);
        });
    }

    async room(tx, op, data) {
        let room = await tx.get('room');
        if (room?.expires <= Date.now()) room = null;
        const {pin, player, kind, v, side} = data;
        if (op === 'create') {
            if (room) return fail('full', 409);
            if (!['trade','battle'].includes(kind) || v !== (kind === 'trade' ? 1 : 2) || !sdp(data.offer)) return fail('version', 400);
            room = {pin,kind,v,offer:data.offer,host:player,hostIce:[],guestIce:[], expires:Date.now()+300000};
            await tx.put('room',room);
            await tx.setAlarm(room.expires);
            return response({});
        }
        if (!room) return fail('not_found',404);
        if (pin !== room.pin) return fail('bad_pin',403);
        if (op === 'join') {
            if (kind !== room.kind) return fail('kind',409);
            if (v !== room.v) return fail('version',409);
            if (player === room.host || (room.guest && room.guest !== player)) return fail('full',409);
            room.guest = player;
            await tx.put('room',room);
            return response({offer:room.offer,host_ice:room.hostIce});
        }
        if (op === 'delete') {
            if (room.host !== player) return fail('bad_pin',403);
            await tx.delete('room');
            return response({});
        }
        if (op === 'answer') {
            if (room.guest !== player || !sdp(data.answer)) return fail('bad_pin',403);
            room.answer = data.answer;
        } else {
            if (!role(side) || room[side] !== player) return fail('bad_pin',403);
            if (op === 'poll') return response({answer:room.answer,ice:side === 'host' ? room.guestIce : room.hostIce});
            if (op !== 'ice' || !Array.isArray(data.candidates) || data.candidates.length > 32) return fail('http',400);
            const key = side + 'Ice';
            for (const c of data.candidates) {
                if (!c || typeof c.m !== 'string' || c.m.length > 64 || !Number.isInteger(c.i) || c.i < 0 ||
                    typeof c.n !== 'string' || c.n.length > 2048) return fail('http',400);
                if (room[key].length < 128 && !room[key].some(old => old.n === c.n && old.m === c.m && old.i === c.i)) room[key].push(c);
            }
        }
        await tx.put('room',room);
        return response({});
    }
}
