import test from 'node:test';
import assert from 'node:assert/strict';
import vm from 'node:vm';
import {readFile} from 'node:fs/promises';

test('records battle settlement and next safe save, suppresses canvas edge defaults only', async () => {
    const events = {}, canvas = {}, stored = new Map();
    const storage = {getItem:k=>stored.get(k),setItem:(k,v)=>stored.set(k,v)};
    const window = {sessionStorage:storage,localStorage:storage,addEventListener(){}};
    const document = {documentElement:{style:{}},body:{style:{},appendChild(){}},
        addEventListener:(k,f)=>events[k]=f,createElement:()=>({style:{}}),
        getElementById:()=>({addEventListener:(k,f)=>canvas[k]=f})};
    vm.runInNewContext(await readFile(new URL('./public/mobile-report.js',import.meta.url),'utf8'),
        {window,document,navigator:{userAgent:'iPhone'},location:{pathname:'/game/test/index.html'},
        innerWidth:393,setInterval(){},console:{log(){}},performance:{getEntriesByType:()=>[]}});
    events.DOMContentLoaded();
    for(const x of [3,150,390]){
        let prevented=false;
        canvas.touchstart({changedTouches:[{clientX:x}],cancelable:true,preventDefault(){prevented=true;}});
        assert.equal(prevented,x!==150);
    }
    window.aiproBattlePrint('[battle] end: won');
    window.aiproCheckpointRecorded();
    const run=JSON.parse(stored.get('aipro-device-report-v1'));
    assert.equal(run.lastBattle.result,'won');
    assert.equal(run.events.at(-1)[1],'battle/first-safe-checkpoint');
    assert.equal(run.discarded,null);
});
