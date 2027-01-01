// A single object tracks the finalized history of this specific collectible.
const contract = '0xf8646a3ca093e97bb404c3b25e675c0394dd5b30';
const token = BigInt('47448126942962947145968385773494852613454301779441032542506814147931424899856').toString(16).padStart(64,'0');
const transfer = '0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef';
const hex = n => '0x' + n.toString(16);
const reply = (data, status = 200) => Response.json(data, {status, headers:{'Cache-Control':'no-store'}});
export const card = env => env.MEW_CARD.get(env.MEW_CARD.idFromName(contract + ':' + token));

async function rpc(url, method, params) {
    let res;
    try {
        res = await fetch(url, {method:'POST', headers:{'Content-Type':'application/json'},
            body:JSON.stringify({jsonrpc:'2.0',id:1,method,params}), signal:AbortSignal.timeout(8000)});
    } catch { throw Error(method + ':transport'); }
    if (!res.ok) throw Error(method + ':http_' + res.status);
    const data = await res.json().catch(() => null);
    if (data?.error || data?.result == null) {
        const code = Number.isInteger(data?.error?.code) ? data.error.code : 'invalid_response';
        throw Error(method + ':' + code);
    }
    return data.result;
}

export async function syncChain(previous, call) {
    if (await call('eth_chainId', []) !== '0x38') throw Error('wrong_network');
    const head = Number(BigInt((await call('eth_getBlockByNumber',['finalized',false])).number));
    const scan = previous?.scan ?? previous;
    if (!Number.isSafeInteger(head) || head < (scan?.block ?? 0)) throw Error('stale_rpc');
    let owner = scan?.owner;
    let epoch = scan?.epoch ?? 1;
    let block = scan?.block ?? head;
    // Keep each RPC range bounded. Long outages can span several invocations.
    // Intermediate scans are provisional; only the final owner check can revoke a claim.
    for (let page = 0; block < head && page < 6; page++) {
        const end = Math.min(head, block + 2000);
        const logs = await call('eth_getLogs',[{address:contract, fromBlock:hex(block+1),
            toBlock:hex(end), topics:[transfer,null,null,'0x'+token]}]);
        for (const log of logs.sort((a,b) => Number(BigInt(a.blockNumber)-BigInt(b.blockNumber)) || Number(BigInt(a.logIndex)-BigInt(b.logIndex)))) {
            const from = '0x'+log.topics[1].slice(-40).toLowerCase();
            const to = '0x'+log.topics[2].slice(-40).toLowerCase();
            if (log.removed || from !== owner) throw Error('incomplete_history');
            if (from !== to) { owner = to; epoch++; }
        }
        block = end;
    }
    if (block < head) return {...previous, scan:{block,owner,epoch}, caughtUp:false};
    const zero = '0x'+'0'.repeat(40);
    if (owner !== zero) {
        const raw = await call('eth_call',[{to:contract,data:'0x6352211e'+token},hex(head)]);
        if (!/^0x0{24}[a-f0-9]{40}$/i.test(raw)) throw Error('bad_owner');
        const confirmed = '0x'+raw.slice(-40).toLowerCase();
        if (previous && confirmed !== owner) throw Error('incomplete_history');
        owner = confirmed;
    }
    return {epoch,owner,block,claim:epoch === previous?.epoch ? previous.claim : null,caughtUp:true};
}

async function syncWithFallback(previous,env) {
    const urls = [env.BSC_RPC || 'https://bsc-rpc.publicnode.com',
        env.BSC_RPC_FALLBACK || 'https://rpc-bsc.48.club'];
    let last;
    for (const url of new Set(urls)) {
        try {
            // A retry starts from the same stored checkpoint and verifies its own finalized head.
            return await syncChain(previous,(method,params) => rpc(url,method,params));
        } catch (err) { last = err; }
    }
    throw last;
}

// Match Mew's level-five medium-slow experience and learnset in species.json.
function newMew(epoch, player) {
    const stats = ['hp','atk','def','spa','spd','spe'];
    const rolls = crypto.getRandomValues(new Uint8Array(stats.length));
    return {species:'Mew', level:5, met_level:5, met_zone:'gift', owner:'player', ot_id:player,
        card_epoch:epoch, card_revision:1, xp:135, moves:['pound'], moves2:[], nature:'hardy',
        ivs:Object.fromEntries(stats.map((s,i) => [s,rolls[i] % 32])),
        evs:Object.fromEntries(stats.map(s => [s,0])), meal_buff:{}};
}

export class MewCard {
    constructor(ctx,env) { this.store=ctx.storage; this.env=env; this.queue=Promise.resolve(); }
    fetch(req) {
        const result = this.queue.then(() => this.handle(req));
        this.queue = result.catch(() => {});
        return result.catch(() => reply({error:'unavailable'},503));
    }
    async handle(req) {
        const data = await req.json();
        if (data.op === 'health') {
            const run = await this.store.get('lastTick');
            const fresh = run?.ok && Date.now() - run.at < 360000;
            return reply({ready:Boolean(fresh), lastTick:run ?? null},fresh ? 200 : 503);
        }
        let state = await this.store.get('card');
        // Checkpoints survive process eviction and RPC outages.
        if (!state || !state.caughtUp || Date.now()-state.checked > 10000 || data.op !== 'status') {
            try {
                state = await syncWithFallback(state,this.env);
            } catch (err) {
                if (data.op === 'tick') {
                    const detail = /^(eth_[A-Za-z]+:(?:-?[0-9]+|http_[0-9]+|transport|invalid_response)|wrong_network|stale_rpc|incomplete_history|bad_owner)$/.test(err.message) ? err.message : 'unavailable';
                    await this.store.put('lastTick',{at:Date.now(),ok:false,block:state?.block ?? null,detail});
                }
                throw err;
            }
            state.checked = Date.now();
            await this.store.put('card',state);
        }
        if (data.op === 'tick') await this.store.put('lastTick',{at:Date.now(),ok:state.caughtUp,block:state.block,detail:state.caughtUp ? 'current' : 'catching_up'});
        if (!state.caughtUp) return reply({error:'catching_up'},503);
        if (data.op === 'tick') return reply({});
        if (data.wallet !== state.owner) return reply({status:'absent'});
        if (data.op === 'claim' && !state.claim && data.epoch === state.epoch) {
            state.claim = {player:data.player, revision:1, mon:newMew(state.epoch,data.player)};
        }
        const claim = state.claim;
        if (claim && claim.player !== data.player) return reply({status:'absent'});
        let accepted = false;
        if (data.op === 'save' && claim && data.epoch === state.epoch && data.revision === claim.revision) {
            const m = data.mon;
            if (!m || m.card_epoch !== state.epoch || m.card_revision !== claim.revision || m.species !== 'Mew' || !Number.isInteger(m.level) || m.level < 1 || m.level > 100 ||
                !Number.isSafeInteger(m.xp) || m.xp < 0 || !Array.isArray(m.moves) || m.moves.length > 4 ||
                !Array.isArray(m.moves2) || !m.ivs || !m.evs || !m.meal_buff) return reply({error:'invalid_mon'},400);
            claim.mon = m;
            claim.revision++;
            claim.mon.card_revision = claim.revision;
            accepted = true;
        }
        if (data.op === 'claim' || data.op === 'save') await this.store.put('card',state);
        return reply({status:claim?'claimed':'eligible',epoch:state.epoch,revision:claim?.revision,accepted,mon:claim?.mon});
    }
}
