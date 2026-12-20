import test from 'node:test';
import assert from 'node:assert/strict';
import {exchangePlayIdentity} from './worker.mjs';

test('never infer a Privy identity from a wallet, malformed cookie, or unsigned proof',async()=>{
    const env={GAME_ORIGIN:'https://pokemon.tagai.fun',SESSION_SECRET:crypto.randomUUID()};
    const data={accountId:'17',wallet:'0x'+'11'.repeat(20)};
    for (const input of [{},{legacy:'__Host-pokemon=abc.def'},{proof:'abc.def'},{proof:'x'},{wallet:null}])
        assert.equal(await exchangePlayIdentity(env,{...data,...input}),null);
});
test('linked checkout wallet stays checkout-only after session renewal', async()=>{
    const env={GAME_ORIGIN:'https://pokemon.tagai.fun',SESSION_SECRET:crypto.randomUUID()};
    const identity={accountId:'17',wallet:'0x'+'ab'.repeat(20)};
    const data=Buffer.from(JSON.stringify({player:'a'.repeat(64),accountId:'17',checkoutWallet:identity.wallet,exp:Date.now()+60000})).toString('base64url');
    const signature=(await import('node:crypto')).createHmac('sha256',env.SESSION_SECRET).update(data).digest('base64url');
    const linked=await exchangePlayIdentity(env,{...identity,legacy:'__Host-pokemon='+data+'.'+signature});
    const renewed=await exchangePlayIdentity(env,{...identity,proof:linked.proof});
    const session=JSON.parse(Buffer.from(renewed.cookie.split('=')[1].split('.')[0],'base64url'));
    assert.equal(session.checkoutWallet,identity.wallet);
    assert.equal(session.wallet,undefined);
});
