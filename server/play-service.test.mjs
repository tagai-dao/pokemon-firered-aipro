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
test('verified identity accepts a linked checkout-only session and proof', async()=>{
    const env={GAME_ORIGIN:'https://pokemon.tagai.fun',SESSION_SECRET:crypto.randomUUID()};
    const identity={accountId:'17',wallet:'0x'+'ab'.repeat(20)};
    const verified={...identity,subject:'100',player:'a'.repeat(64)};
    const checkoutWallet='0x'+'Ab'.repeat(20);
    const legacy=async twitterId=>{
        const data=Buffer.from(JSON.stringify({player:verified.player,accountId:identity.accountId,checkoutWallet,twitterId,exp:Date.now()+60000})).toString('base64url');
        const signature=(await import('node:crypto')).createHmac('sha256',env.SESSION_SECRET).update(data).digest('base64url');
        return '__Host-pokemon='+data+'.'+signature;
    };
    const linked=await exchangePlayIdentity(env,{...identity,legacy:await legacy(verified.subject),verified});
    assert.ok(linked);
    const renewed=await exchangePlayIdentity(env,{...identity,proof:linked.proof,verified});
    assert.ok(renewed);
    const session=JSON.parse(Buffer.from(renewed.cookie.split('=')[1].split('.')[0],'base64url'));
    assert.equal(session.checkoutWallet,checkoutWallet);
    assert.equal(session.wallet,undefined);
    for (const change of [{subject:'200'},{player:'7'.repeat(64)},{wallet:'0x'+'bc'.repeat(20)}])
        assert.equal(await exchangePlayIdentity(env,{...identity,proof:linked.proof,verified:{...verified,...change}}),null);
    assert.equal(await exchangePlayIdentity(env,{...identity,legacy:await legacy(undefined),verified:{...verified,subject:'undefined'}}),null);
});
test("first Play visit restores the same Privy player without a native cookie, refuses subject drift",async()=>{
    const env={GAME_ORIGIN:'https://pokemon.tagai.fun',SESSION_SECRET:crypto.randomUUID()};
    const identity={accountId:'17',wallet:'0x'+'ab'.repeat(20)};
    const verified={...identity,subject:'100',player:'8'.repeat(64)};
    const first=await exchangePlayIdentity(env,{...identity,verified});
    assert.ok(first);
    const state=JSON.parse(Buffer.from(first.cookie.split('=')[1].split('.')[0],'base64url'));
    assert.equal(state.player,verified.player);
    assert.equal(state.playOnly,true);
    assert.ok(await exchangePlayIdentity(env,{...identity,proof:first.proof,verified}));
    for(const change of [{subject:'200'},{player:'7'.repeat(64)},{accountId:'20'},{wallet:'0x'+'bc'.repeat(20)}])
        assert.equal(await exchangePlayIdentity(env,{...identity,proof:first.proof,verified:{...verified,...change}}),null);
    assert.equal(await exchangePlayIdentity(env,{...identity,verified:{...verified,player:'RED'}}),null);
});
