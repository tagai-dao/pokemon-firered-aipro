import test from 'node:test';
import assert from 'node:assert/strict';
import {GameState} from './rooms.mjs';

class MemoryStorage {
    data = new Map();
    async get(key) { return structuredClone(this.data.get(key)); }
    async put(key, value) { this.data.set(key, structuredClone(value)); }
    async delete(key) { return this.data.delete(key); }
    async setAlarm(time) { this.alarm = time; }
    async transaction(callback) { return callback(this); }
}

function setup() {
    const storage = new MemoryStorage();
    const state = new GameState({storage});
    const request = (path, data) => state.fetch(new Request('https://state' + path,
        data === undefined ? {} : {method:'POST', body:typeof data === 'string' ? data : JSON.stringify(data)}));
    return {storage, request};
}

test('expired code does not leak previous identity into a new issuance', async () => {
    const {storage, request} = setup();
    assert.equal((await request('/start', {action:'native', appKey:null})).status, 200);
    assert.equal((await request('/issue', {player:'old-player', code:'old-code', wallet:'old-wallet', twitterId:'old-twitter', accountId:'old-account'})).status, 200);
    const flow = await storage.get('flow');
    flow.codeExpires = Date.now() - 1;
    await storage.put('flow', flow);
    assert.equal((await request('/pending')).status, 200);
    assert.equal((await request('/issue', {player:'new-player', code:'new-code', checkoutWallet:'new-checkout'})).status, 200);
    const consumed = await request('/consume', 'new-code');
    assert.equal(consumed.status, 200);
    assert.deepEqual(await consumed.json(), {player:'new-player', action:'native', checkoutWallet:'new-checkout'});
});

test('normal flow starts, becomes pending, issues and consumes once', async () => {
    const {request} = setup();
    assert.equal((await request('/start', {action:'menu', appKey:null, expectedPlayer:'player'})).status, 200);
    const pending = await request('/pending');
    assert.equal(pending.status, 200);
    assert.deepEqual(await pending.json(), {action:'menu', expectedPlayer:'player'});
    assert.equal((await request('/issue', {player:'player', code:'code', wallet:'wallet', twitterId:'twitter'})).status, 200);
    const consumed = await request('/consume', 'code');
    assert.equal(consumed.status, 200);
    assert.deepEqual(await consumed.json(), {player:'player', action:'menu', wallet:'wallet', twitterId:'twitter'});
    assert.equal((await request('/consume', 'code')).status, 410);
});

test('appKey flow rejects an expired issued code', async () => {
    const {storage, request} = setup();
    assert.equal((await request('/start', {action:'native', appKey:'app-key'})).status, 200);
    assert.equal((await request('/app-finish', 'app-key')).status, 202);
    assert.equal((await request('/issue', {player:'player', code:'code'})).status, 200);
    const flow = await storage.get('flow');
    flow.codeExpires = Date.now() - 1;
    await storage.put('flow', flow);
    assert.equal((await request('/app-finish', 'app-key')).status, 410);
});

test('a delayed cleanup alarm keeps a newly created trade room until its own deadline',async()=>{
    const {storage,request}=setup();
    const room={kind:'trade',v:1,pin:'0321',player:'alice',offer:'v=0'};
    assert.equal((await request('/room/create',room)).status,200);
    await request('/room/delete',room);
    assert.equal((await request('/room/create',room)).status,200);
    storage.deleteAll=async()=>storage.data.clear();
    const game=new GameState({storage});
    await game.alarm();
    assert.equal(storage.alarm, (await storage.get('room')).expires);
    assert.equal((await request('/room/join',{...room,player:'bob'})).status,200);
    const old=await storage.get('room');
    old.expires=Date.now()-10;
    await storage.put('room',old);
    await game.alarm();
    assert.equal(await storage.get('room'),undefined);
});
