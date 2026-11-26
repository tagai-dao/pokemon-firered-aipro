// A single object tracks the finalized history of this specific collectible.
const contract = '0xf8646a3ca093e97bb404c3b25e675c0394dd5b30';
const token = BigInt('47448126942962947145968385773494852613454301779441032542506814147931424899856').toString(16).padStart(64,'0');
const transfer = '0xddf252ad1be2c89b69c2b068fc378daa952ba7f163c4a11628f55a4df523b3ef';
const hex = n => '0x' + n.toString(16);
const reply = (data, status = 200) => Response.json(data, {status, headers:{'Cache-Control':'no-store'}});
export const card = env => env.MEW_CARD.get(env.MEW_CARD.idFromName(contract + ':' + token));

async function rpc(url, method, params) {
    const res = await fetch(url, {method:'POST', headers:{'Content-Type':'application/json'},
        body:JSON.stringify({jsonrpc:'2.0',id:1,method,params}), signal:AbortSignal.timeout(8000)});
    const data = await res.json();
    if (!res.ok || data.error || data.result == null) throw Error('rpc_unavailable');
    return data.result;
}

export async function syncChain(previous, call) {
    if (await call('eth_chainId', []) !== '0x38') throw Error('wrong_network');
    const head = Number(BigInt((await call('eth_getBlockByNumber',['finalized',false])).number));
    if (!Number.isSafeInteger(head) || head < (previous?.block ?? 0)) throw Error('stale_rpc');
    const end = previous ? Math.min(head, previous.block + 2000) : head;
    let state = previous ? {...previous} : {epoch:1, claim:null};
    if (previous && end > previous.block) {
        const logs = await call('eth_getLogs',[{address:contract, fromBlock:hex(previous.block+1),
            toBlock:hex(end), topics:[transfer,null,null,'0x'+token]}]);
        for (const log of logs.sort((a,b) => Number(BigInt(a.blockNumber)-BigInt(b.blockNumber)) || Number(BigInt(a.logIndex)-BigInt(b.logIndex)))) {
            const from = '0x'+log.topics[1].slice(-40).toLowerCase();
            const to = '0x'+log.topics[2].slice(-40).toLowerCase();
            if (log.removed || from !== state.owner) throw Error('incomplete_history');
            if (from !== to) { state.owner = to; state.epoch++; state.claim = null; }
        }
    }
    // A burn ends the entitlement, including while ownerOf would revert.
    const zero = '0x'+'0'.repeat(40);
    if (!previous || state.owner !== zero) {
        const raw = await call('eth_call',[{to:contract,data:'0x6352211e'+token},hex(end)]);
        if (!/^0x0{24}[a-f0-9]{40}$/i.test(raw)) throw Error('bad_owner');
        const owner = '0x'+raw.slice(-40).toLowerCase();
        if (previous && owner !== state.owner) throw Error('incomplete_history');
        state.owner = owner;
    }
    return {...state, block:end, caughtUp:end === head};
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
        let state = await this.store.get('card');
        // Checkpoints survive process eviction and RPC outages.
        if (!state || !state.caughtUp || Date.now()-state.checked > 10000 || data.op !== 'status') {
            state = await syncChain(state,(m,p) => rpc(this.env.BSC_RPC || 'https://bsc-rpc.publicnode.com',m,p));
            state.checked = Date.now();
            await this.store.put('card',state);
        }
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
            accepted = true;
        }
        if (data.op === 'claim' || data.op === 'save') await this.store.put('card',state);
        return reply({status:claim?'claimed':'eligible',epoch:state.epoch,revision:claim?.revision,accepted,mon:claim?.mon});
    }
}
