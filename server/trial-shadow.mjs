export const rewardToken = '0xfa81c13f979f0dff4a40b68c4aba147fa0723333';
const collection = '0xe86c2e52a5ebaf4afd18020834d5c771aff59cde';
const word = n => BigInt(n).toString(16).padStart(64,'0');
export const trialWeek = () => Math.floor((Date.now()/1000 + 259200)/604800);

export async function shadowAdmission(db,player,wallet,env,requireValue) {
    requireValue(/^0x[0-9a-f]{40}$/i.test(wallet ?? ''),401,'wallet_login_required');
    wallet = wallet.toLowerCase();
    const week = trialWeek();
    const bound = await db.prepare('SELECT wallet,token_id FROM trial_shadow_entries WHERE week=? AND player=?')
        .bind(week,player).first();
    requireValue(!bound || bound.wallet===wallet,409,'shadow_binding_conflict');
    async function rpc(method,params) {
        const response = await fetch(env.BSC_RPC || 'https://bsc-rpc.publicnode.com',{
            method:'POST', headers:{'Content-Type':'application/json'}, signal:AbortSignal.timeout(8000),
            body:JSON.stringify({jsonrpc:'2.0',id:1,method,params})
        });
        if (!response.ok) throw Error('rpc');
        const data=await response.json();
        if (data.error || data.result==null) throw Error('rpc');
        return data.result;
    }
    let block, tokenId;
    try {
        if (await rpc('eth_chainId',[]) !== '0x38') throw Error('chain');
        block = await rpc('eth_getBlockByNumber',['finalized',false]);
        if (!/^0x[0-9a-f]{64}$/i.test(block.hash)) throw Error('block');
        const call = data => rpc('eth_call',[{to:collection,data},block.number]);
        if (bound) {
            const owner = await call('0x6352211e'+word(bound.token_id));
            if (owner.toLowerCase()==='0x'+word(wallet)) tokenId=bound.token_id;
        } else if (BigInt(await call('0x70a08231'+word(wallet))) > 0n) {
            const raw = await call('0xc839fe94'+word(wallet)+word(0)+word(1));
            if (!new RegExp('^0x'+word(32)+'(?:'+word(0)+'|'+word(1)+'[0-9a-f]{64})$','i').test(raw)) throw Error('abi');
            if (raw.length===194) tokenId=BigInt('0x'+raw.slice(-64)).toString();
        }
    } catch { requireValue(false,503,'ownership_unavailable'); }
    requireValue(tokenId!=null,403,'nft_required');
    return {week,wallet,tokenId,hash:block.hash};
}
