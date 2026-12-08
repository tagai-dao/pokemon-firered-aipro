import {test} from 'node:test';
import assert from 'node:assert/strict';
import {walletAssets} from './wallet-assets.mjs';
import {rewardToken} from './trial-shadow.mjs';

test('wallet inventory preserves decimals and enumerates the owner’s last page', async () => {
    const wallet = '0x'+'ab'.repeat(20);
    const cards = '0xf8646a3ca093e97bb404c3b25e675c0394dd5b30';
    const word = n => BigInt(n).toString(16).padStart(64,'0');
    const call = async (to,data) => {
        if (data==='0x313ce567') return '0x06';
        if (data==='0x70a08231'+word(wallet)) return to===rewardToken ? '0x12d687' : to===cards ? '0x04' : '0x02';
        assert.equal(to,cards);
        assert.equal(data,'0x2f745c59'+word(wallet)+word(3));
        return '0x'+word(95);

    };
    assert.deepEqual(await walletAssets(wallet,call,async()=>1n,9),{
        bnb:'0.000000000000000001',aipro:'1.234567',nfts:'2',collection:'4',page:1,cards:['0x5f']
    });
});
