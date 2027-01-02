import test from 'node:test';
import assert from 'node:assert/strict';
import vm from 'node:vm';
import {readFileSync} from 'node:fs';

const source = readFileSync(new URL('./public/native-studio.js',import.meta.url),'utf8');
async function boot(guest=false,hash="",clock=setTimeout) {
    const notices = [], requests = [];
    const document = {
        body:{append(dialog){ notices.push(dialog.textContent); }},
        createElement(){ return {style:{},append(){},showModal(){}}; }
    };
    const backend = {
        async request(method,path,body) {
            requests.push({method,path,body});
            return {code:200,body:{guest,player:'a'.repeat(64),address:'0x'+'ab'.repeat(20)}};
        },
        async openGacha(){return true;}
    };
    const window = {fetch,TagClawPlayer:{backend,tagai:{async getAccount(){return {name:'测试玩家'};}}}};
    vm.runInNewContext(source,{window,document,URL,Request,Response,setTimeout:clock,clearTimeout,location:{hash,href:'https://play.tagclaw.com/'}});
    await window.prepareNativeStudioGame();
    return {window,backend,notices,requests};
}
const api = 'https://pokemon.tagai.fun/api/';
test('hosted profile, logout guidance and wallet on both pages',async()=>{
    const {window,notices}=await boot();
    assert.equal((await (await window.fetch(api+'session?profile=1')).json()).displayName,'测试玩家');
    window.aiproLogout();
    assert.match(notices[0],/退出游戏登录/);
    for(const page of ['', '?page=0'])
        assert.equal((await (await window.fetch(api+'wallet/assets'+page)).json()).owner,'0xababab…ababab');
});
test('gacha waits for host, suppresses duplicate taps and reports errors',async()=>{
    const {window,backend,notices}=await boot();
    await Promise.all([window.aiproOpenDrawPanel(),window.aiproOpenDrawPanel()]);
    assert.equal(notices.length,1);
    assert.match(notices[0],/打开 NFT Gacha 商铺/);
    backend.openGacha=async()=>{throw Error('未关联钱包');};
    await window.aiproOpenDrawPanel();
    assert.match(notices[1],/未关联钱包/);
    assert.equal(window.aiproDrawPanelOpen(),false);
});
test('collection POST preserves decimal token ID and save binding',async()=>{
    const {window,requests}=await boot();
    const body={op:'claim',id:'75469098360480165347779714559009350456256309307481336422664095179559284489643',trainer:'123:456',slot:2};
    await window.fetch(api+'collection',{method:'POST',body:new TextEncoder().encode(JSON.stringify(body))});
    assert.deepEqual(JSON.parse(JSON.stringify(requests.at(-1))),{method:'POST',path:'/api/collection',body});
});
test('relative /api/saves exit upload routes through TagClaw backend',async()=>{
    const {window,requests}=await boot();
    const body={snapshot:{saved_at_ms:123},request_id:'c'.repeat(32)};
    const res = await window.fetch('/api/saves?action=exit&account='+'a'.repeat(64),{method:'POST',body:JSON.stringify(body)});
    assert.equal(res.status,200);
    assert.deepEqual(JSON.parse(JSON.stringify(requests.at(-1))),{method:'POST',path:'/api/saves?action=exit&account='+'a'.repeat(64),body});
});

test('only account playback can open a validated trainer slot',async()=>{
    const guest=(await boot(true,'#trainer-slot=2')).window;
    assert.equal(guest.aiproLocalSaves,true);
    assert.equal(guest.aiproLaunchAction,undefined);
    for(const slot of [1,2,3]){
        const {window}=await boot(false,'#trainer-slot='+slot);
        assert.equal(window.aiproLocalSaves,false);
        assert.equal(window.aiproLaunchAction,'trainer');
        assert.equal(window.aiproTrainerSlot,slot-1);
    }
    assert.equal((await boot(false,'#trainer-slot=4')).window.aiproLaunchAction,undefined);
});
test('version permission denial stays separate from wallet failures',async()=>{
    const {window,backend,notices,requests}=await boot();
    const before=requests.length;
    let calls=0;
    backend.openGacha=async()=>{calls++;throw Error('当前游戏版本未获此商铺权限');};
    await Promise.all([window.aiproOpenDrawPanel(),window.aiproOpenDrawPanel()]);
    assert.equal(calls,1);
    assert.equal(requests.length,before);
    assert.match(notices[0],/发布方更新 TagClaw 商铺授权/);
    assert.doesNotMatch(notices[0],/请点击|检查钱包/);
    assert.equal(window.aiproDrawPanelOpen(),false);
});

test('profile remains usable when the optional host account bridge is missing or throws', async()=>{
    for (const tagai of [{}, {getAccount(){ throw Error('offline'); }}, {getAccount(){return null;}}]) {
        const {window}=await boot();
        window.TagClawPlayer.tagai=tagai;
        const profile=await (await window.fetch(api+'session?profile=1')).json();
        assert.equal(profile.displayName,'0xababab…ababab');
    }
});

test('a Request with POST overrides forwards the updated trade payload exactly once', async()=>{
    const {window,requests}=await boot();
    const original=new Request(api+'collection');
    const body={op:'verify',slot:2,id:'12345678901234567890'};
    await window.fetch(original,{method:'POST',body:JSON.stringify(body)});
    assert.equal(requests.length,2);
    assert.deepEqual(JSON.parse(JSON.stringify(requests.at(-1))),{method:'POST',path:'/api/collection',body});
});

test('host bridge honors cancellation even if the SDK stops answering', async()=>{
    const {window,backend}=await boot();
    const controller=new AbortController();
    backend.request=()=>new Promise(()=>{});
    const response=window.fetch(api+'session',{signal:controller.signal});
    controller.abort();
    await assert.rejects(response, {name:'AbortError'});
});

test('host deadline covers the full save and collection write windows', async()=>{
    const waits=[];
    const {window,backend}=await boot(false,"",(fn,ms)=>{
        waits.push(ms);
        return setTimeout(fn,ms);
    });
    await window.fetch(api+'saves?action=exit',{method:'POST',body:'{}'});
    await window.fetch(api+'collection',{method:'POST',body:'{}'});
    await window.fetch(api+'session?profile=1');
    assert.deepEqual(waits,[18000,20000,46000,46000,1800]);
    backend.request=()=>new Promise(()=>{});
    const controller=new AbortController();
    const response=window.fetch(api+'collection',{signal:controller.signal});
    controller.abort();
    await assert.rejects(response,{name:'AbortError'});
});

test('a hung host cannot keep the startup or panel waiting forever', async()=>{
    const {window,backend,notices}=await boot(false,"",(fn)=>setTimeout(fn,10));
    backend.request=backend.openGacha=()=>new Promise(()=>{});
    await assert.rejects(window.prepareNativeStudioGame(),/超时/);
    await window.aiproOpenDrawPanel();
    assert.equal(window.aiproDrawPanelOpen(),false);
    assert.match(notices.at(-1),/超时/);
});
