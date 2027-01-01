import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';

const source = readFileSync(new URL('./public/moments.js',import.meta.url),'utf8');

test('changing or missing host never replays previous captures',()=>{
    const events=[];
    const window={};
    vm.runInNewContext(source,{window});
    const bridge=window.aiproMoments;
    bridge.setGameplay(true);
    assert.equal(bridge.capture('old','old',4),false);
    const sdk=()=>({setGameplay:active=>events.push(active),capture:x=>events.push(x.event)});
    window.TagClawPlayer={moments:sdk()};
    bridge.capture('one','one',4);
    bridge.capture('two','two',4);
    window.TagClawPlayer.moments=sdk();
    bridge.capture('three','three',5);
    bridge.setGameplay(false);
    assert.equal(bridge.capture('after','after',4),false);
    assert.deepEqual(events,[true,'one','two',true,'three',false]);
});

test('older and unavailable player APIs leave gameplay running',()=>{
    for (const moments of [{},{setGameplay(){throw Error('offline');}},
        {setGameplay(){},capture(){throw Error('unavailable');}}]) {
        const window={TagClawPlayer:{moments}};
        vm.runInNewContext(source,{window});
        window.aiproMoments.setGameplay(true);
        assert.equal(window.aiproMoments.capture('evolution','宝可梦进化成功',5),false);
    }
});

test('live events stay wired to their game actions',()=>{
    for(const [name,event] of [['game','starter_received'],['battle','trainer_victory'],
        ['progression','pokemon_caught'],['evolution','evolution']]){
        const gd=readFileSync(new URL('../project/scripts/'+name+'.gd',import.meta.url),'utf8');
        assert.equal(gd.split('moment("'+event+'",').length,2);
    }
});

test('trade and stone fallback evolutions share the successful in-ball highlight',()=>{
    const gd=readFileSync(new URL('../project/scripts/progression.gd',import.meta.url),'utf8');
    for (const name of ['trade_evolve','_stone_beat','stone_evolution']) {
        const body=gd.split('func '+name+'(')[1].split('\nfunc ')[0];
        assert.ok(body.includes('_evolve_in_ball(i, into)'),name);
    }
    const fallback=gd.split('func _evolve_in_ball')[1].split('\nfunc ')[0];
    assert.match(fallback,/m\.evolve\(into\)[\s\S]*Game\.moment\("evolution", "宝可梦进化成功", 5\)/);
});

test('failed async SDK activation is retried without replaying events',async()=>{
    let calls=0;
    const captured=[];
    const window={TagClawPlayer:{moments:{
        async setGameplay(active){ if (active && ++calls===1) throw Error('busy'); },
        async capture(item){ captured.push(item.event); throw Error('recorder unavailable'); }
    }}};
    vm.runInNewContext(source,{window});
    window.aiproMoments.setGameplay(true);
    await new Promise(resolve=>setImmediate(resolve));
    window.aiproMoments.capture('one','one',4);
    await new Promise(resolve=>setImmediate(resolve));
    assert.equal(calls,2);
    assert.deepEqual(captured,['one']);
});
