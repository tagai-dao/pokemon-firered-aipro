// Studio test entry. Only the local harness exposes transfer and outage actions.
import batch from './renaiss/batch-01.json' with {type:'json'};
import {sceneAccessFor} from '../tagclaw-economy.mjs';
import {spawn} from 'node:child_process';
import {once} from 'node:events';
import assert from 'node:assert/strict';
const labels=[
  ['Renaiss metadata maps to tea edition','卡版识别'],
  ['level 5 partner with intact token id','领取 5 级伙伴'],
  ['retry leaves one partner','重复领取不增加角色'],
  ['collector cast animation','出战模型与动作'],
  ['RPC outage prevents battle but keeps partner','断网保留角色'],
  ['former holder cannot enter next battle','转出后拒绝出战'],
  ['training memory preserved','保留培养纪念'],
  ['save reload keeps memory without restoring access','读档不恢复权限'],
  ['former holder cannot reclaim','原持有者无法重领'],
  ['new holder claimed revision 2','新持有者领取']
];
const owned={key:'renaiss_partner',assetId:'56:0xf8646a3ca093e97bb404c3b25e675c0394dd5b30:42'};
for(const grant of ['role','battle']){
  for(const edition of ['ash','tea','burning_shadows','fossil']){
    const row=sceneAccessFor(owned,'partners',grant,{edition});
    assert.equal(row?.model,edition);
    assert.equal(row.policy,'next');
    assert.equal(row.history,true);
  }
  for (const card of batch) {
    const asset={...owned,assetId:owned.assetId.replace(/:42$/,':'+card.id)};
    const row=sceneAccessFor(asset,'partners',grant,{edition:'prism'});
    assert.equal(row?.model,'prism');
    assert.equal(row.policy,'next');
    assert.equal(row.history,true);
  }
  assert.equal(sceneAccessFor(owned,'partners',grant,{edition:'prism'}),null);
  assert.equal(sceneAccessFor(owned,'partners',grant,{edition:'unknown'}),null);
  assert.equal(sceneAccessFor(null,'partners',grant,{edition:'tea'}),null);
}
console.log('PASS 四种卡版及八枚独立卡片领取与出战映射');
const args=process.argv.includes('--preview')?['--windowed','--preview']:[];
const processTest=spawn(process.execPath,['verification/renaiss_flow.mjs',...args],{stdio:['ignore','pipe','inherit']});
let output='';
processTest.stdout.setEncoding('utf8');
processTest.stdout.on('data',chunk=>{output+=chunk;process.stdout.write(chunk)});
const [exit]=await once(processTest,'close');
const lines=new Set(output.split(/\r?\n/));
for(const [key,label] of labels){
  assert.ok(lines.has('PASS '+key),key);
  console.log('PASS '+label);
}
assert.equal(exit,0);
assert.ok(lines.has('RENAISS_FLOW true'));
