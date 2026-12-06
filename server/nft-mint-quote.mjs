import {finalizedRead} from './bsc-read.mjs';
// Public mint terms. A whitelist waiver, when applicable, is shown by TagAI at checkout.
import {rewardToken} from './trial-shadow.mjs';
const nft = '0xe86c2e52a5ebaf4afd18020834d5c771aff59cde';
const pair = '0x76f91d77f19a305f7d87590baf1a12abd7b3ec071550fe4cee45b1f6040835db';

export async function mintQuote(env) {
    const [token,native]=await finalizedRead(env,(_block,call)=>
        Promise.all(['0x5dbe4c15','0x476b09d6'].map(async data=>{
            const raw=await call(nft,data);
            if (!/^0x[0-9a-f]{64}$/i.test(raw)) throw Error('Invalid mint terms');
            const digits=BigInt(raw).toString().padStart(19,'0');
            const fraction=digits.slice(-18).replace(/0+$/,'');
            return digits.slice(0,-18)+(fraction ? '.'+fraction : '');
        })));
    let usd=null;
    try {
        const response=await fetch('https://api.dexscreener.com/token-pairs/v1/bsc/'+rewardToken,{signal:AbortSignal.timeout(3000)});
        const market=(await response.json()).find(p=>p.pairAddress===pair && p.baseToken.address.toLowerCase()===rewardToken
            && /^0x0{40}$/.test(p.quoteToken.address));
        const estimate=Number(token)*Number(market.priceUsd)+Number(native)*Number(market.priceUsd)/Number(market.priceNative);
        if (estimate>0 && Number.isFinite(estimate)) usd=estimate.toFixed(2);
    } catch { /* Chain terms remain available if the USD feed is offline. */ }
    return {token,native,usd};
}
