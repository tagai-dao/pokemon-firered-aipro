// Public mint terms. A whitelist waiver, when applicable, is shown by TagAI at checkout.
import {rewardToken} from './trial-shadow.mjs';
const nft = '0xe86c2e52a5ebaf4afd18020834d5c771aff59cde';
const pair = '0x76f91d77f19a305f7d87590baf1a12abd7b3ec071550fe4cee45b1f6040835db';

export async function mintQuote(env) {
    async function rpc(method,params) {
        const response = await fetch(env.BSC_RPC || 'https://bsc-rpc.publicnode.com', {
            method:'POST',headers:{'Content-Type':'application/json'},signal:AbortSignal.timeout(6000),
            body:JSON.stringify({jsonrpc:'2.0',id:1,method,params})
        });
        if (!response.ok) throw Error('RPC unavailable');
        const {result}=await response.json();
        if (!result) throw Error('Missing chain data');
        return result;
    }
    const [chain,block]=await Promise.all([rpc('eth_chainId',[]),rpc('eth_blockNumber',[])]);
    if (chain!=='0x38') throw Error('Wrong chain');
    const [token,native]=await Promise.all(['0x5dbe4c15','0x476b09d6'].map(async data=>{
        const raw=await rpc('eth_call',[{to:nft,data},block]);
        if (!/^0x[0-9a-f]{64}$/i.test(raw)) throw Error('Invalid mint terms');
        return Number(BigInt(raw))/1e18;
    }));
    let usd=null;
    try {
        const response=await fetch('https://api.dexscreener.com/token-pairs/v1/bsc/'+rewardToken,{signal:AbortSignal.timeout(3000)});
        const market=(await response.json()).find(p=>p.pairAddress===pair && p.baseToken.address.toLowerCase()===rewardToken
            && /^0x0{40}$/.test(p.quoteToken.address));
        const estimate=token*Number(market.priceUsd)+native*Number(market.priceUsd)/Number(market.priceNative);
        if (estimate>0 && Number.isFinite(estimate)) usd=estimate.toFixed(2);
    } catch { /* Chain terms remain available if the USD feed is offline. */ }
    return {token,native,usd};
}
