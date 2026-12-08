import {rewardToken} from './trial-shadow.mjs';

const cards = '0xf8646a3ca093e97bb404c3b25e675c0394dd5b30';
const membership = '0xe86c2e52a5ebaf4afd18020834d5c771aff59cde';
const pageSize = 3;
function units(value, decimals) {
    const digits = BigInt(value).toString().padStart(decimals+1,'0');
    if (!decimals) return digits;
    return (digits.slice(0,-decimals)+'.'+digits.slice(-decimals)).replace(/0+$/,'').replace(/\.$/,'');
}
export async function walletAssets(wallet,call,balance,page=null) {
    const account = wallet.slice(2).toLowerCase().padStart(64,'0');
    const query = '0x70a08231'+account;
    const [bnb,token,precision,nfts,collection] = await Promise.all([
        balance(wallet),call(rewardToken,query),call(rewardToken,'0x313ce567'),call(membership,query),call(cards,query)
    ]);
    const total = BigInt(collection);
    const result = {bnb:units(bnb,18),aipro:units(token,Number(BigInt(precision))),nfts:BigInt(nfts).toString(),collection:total.toString()};
    if (page !== null) {
        const last = total ? (total-1n)/BigInt(pageSize) : 0n;
        const current = BigInt(page)>last ? last : BigInt(page);
        const first = current*BigInt(pageSize);
        const count = Number(total-first < BigInt(pageSize) ? total-first : BigInt(pageSize));
        result.page = Number(current);
        result.cards = await Promise.all(Array.from({length:count}, async (_,i) => {
            const index = (first+BigInt(i)).toString(16).padStart(64,'0');
            const id = await call(cards,'0x2f745c59'+account+index);
            return '0x'+BigInt(id).toString(16);
        }));
    }
    return result;
}
