import {test} from 'node:test';
import assert from 'node:assert/strict';
import {MewCard} from './mew.mjs';

test('one claim per continuous holder, including a finalized round trip between checks', async t => {
    const a = '0x'+'ab'.repeat(20), b = '0x'+'cd'.repeat(20);
    const topic = addr => '0x'+addr.slice(2).padStart(64,'0');
    let owner=a, block=100, logs=[], offline=false;
    t.mock.method(globalThis,'fetch',async (_,opts) => {
        if (offline) throw Error('offline');
        const {method} = JSON.parse(opts.body);
        const result = {eth_chainId:'0x38',eth_getBlockByNumber:{number:'0x'+block.toString(16)},
            eth_getLogs:logs,eth_call:topic(owner)}[method];
        return Response.json({result});
    });
    const storage = new Map();
    const object = new MewCard({storage:{get:k=>structuredClone(storage.get(k)),put:(k,v)=>storage.set(k,structuredClone(v))}},{});
    const call = async (op, data={}) => {
        const result = await object.fetch(new Request('https://card/check',{method:'POST',body:JSON.stringify({op,player:'p',wallet:a,...data})}));
        return result.json();
    };
    const first=await call('status');
    assert.equal(first.status,'eligible');
    const [one,two]=await Promise.all([call('claim',{epoch:first.epoch}), call('claim',{epoch:first.epoch})]);
    assert.deepEqual(one,two);
    const mon={card_epoch:first.epoch,card_revision:1,species:'Mew',level:35,xp:42875,moves:['pound'],moves2:[],ivs:{},evs:{},meal_buff:{}};
    const save={epoch:first.epoch,revision:1,mon};
    assert.equal((await call('save',save)).accepted,true);
    assert.equal((await call('save',{...save,mon:{...mon,level:5}})).mon.level,35);
    offline=true;
    assert.equal((await call('tick')).error,'unavailable');
    offline=false;
    assert.equal((await call('tick')).error,undefined);
    assert.equal((await call('status')).mon.level,35);
    block++;
    const log=(from,to,i)=>({blockNumber:'0x65',logIndex:'0x'+i,topics:['',topic(from),topic(to)]});
    logs=[log(a,b,1),log(b,a,2)];
    await call('tick');
    const again=await call('save',save);
    assert.equal(again.status,'eligible');
    assert.equal(again.epoch,first.epoch+2);
    assert.equal((await call('claim',{epoch:first.epoch})).status,'eligible');
    const fresh = await call('claim',{epoch:again.epoch});
    assert.equal(fresh.mon.level,5);
    assert.deepEqual(fresh.mon.moves,['pound']);
    assert.equal((await call('save',{...save,epoch:again.epoch})).error,'invalid_mon');
    block++;
    logs=[log(a,b,0)]; owner=b;
    await call('tick');
    assert.equal((await call('status')).status,'absent');
    assert.equal((await call('status',{wallet:b,player:'q'})).status,'eligible');
});
