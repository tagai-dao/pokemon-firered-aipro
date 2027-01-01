// Run from the repository root with Node 22+ and an imported Godot 4.7 project.
// The game uses its normal HTTP client. Only the authenticated session, D1 and
// chain are local fixtures. No test endpoints or test identities ship in Worker.
import {createServer} from 'node:http';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync} from 'node:fs';
import {spawn} from 'node:child_process';
import {once} from 'node:events';
import assert from 'node:assert/strict';
import {collection,identifyCard} from '../server/collection.mjs';
import {readSnapshot} from '../server/bsc-read.mjs';

const id='75469098360480165347779714559009350456256309307481336422664095179559284489643';
const contract='0xf8646a3ca093e97bb404c3b25e675c0394dd5b30';
const wallet='0x'+'1'.repeat(40), nextWallet='0x'+'2'.repeat(40);
const db=new DatabaseSync(':memory:');
db.exec(readFileSync(new URL('../server/migrations/0012_collection_partners.sql',import.meta.url),'utf8'));
const env={LEAGUE_DB:{prepare(sql){
    const st=db.prepare(sql);
    return {bind:(...args)=>({first:()=>st.get(...args),run:()=>st.run(...args)})};
}}};
const batch=JSON.parse(readFileSync(new URL('./renaiss/batch-01.json',import.meta.url)));
let active=id;
const fixture = token=>{
    const row=batch.find(r=>r.id===token);
    if(row)return identifyCard({
        product_type:'GRADED_CARD',name:row.name,
        token_info:{token_id:token,chain:'BSC Mainnet',contract_address:contract},
        attributes:Object.entries({Set:row.set,Year:row.year,'Card Number':row.number,Status:'IN_VAULT'})
            .map(([trait_type,value])=>({trait_type,value}))
    },token);
    return identifyCard({
    product_type:'GRADED_CARD',name:'Tea Party',
    token_info:{token_id:token,chain:'BSC Mainnet',contract_address:contract},
    attributes:Object.entries({Set:'Pokémon Japanese SM-P-Sun and Moon Promotional Cards',Year:'2019','Card Number':'325',Status:'IN_VAULT'})
        .map(([trait_type,value])=>({trait_type,value}))
},token);
};
const metadata=process.argv.includes('--live-metadata')?undefined:fixture;
let owner=wallet, offline=false, height=100;
const word=n=>'0x'+BigInt(n).toString(16).padStart(64,'0');
const history=[];
async function rpc(method,params) {
    if(offline) throw Error('simulated outage');
    if(method==='eth_chainId') return '0x38';
    if(method==='eth_getBlockByNumber') return {hash:word(height),number:'0x'+height.toString(16)};
    assert.equal(method,'eth_call');
    const [{to,data},block]=params;
    assert.equal(to,contract);
    if(data==='0x70a08231'+word(wallet).slice(2)) return word(owner===wallet?1:0);
    if(data==='0x2f745c59'+word(wallet).slice(2)+word(0).slice(2)) return word(active);
    assert.equal(data,'0x6352211e'+word(active).slice(2));
    assert.deepEqual(block,{blockHash:word(height),requireCanonical:true});
    return word(owner);
}
async function call(input,user=wallet){
    const req=new Request(env.GAME_ORIGIN,{method:'POST',headers:{Origin:env.GAME_ORIGIN}});
    const reply=await collection(req,env,{wallet:user,player:user},async()=>input,
        (body,status)=>({body,status}),(_,read)=>readSnapshot(rpc,read),metadata);
    history.push([input.op,reply.status]);
    console.log(input.op,reply.status,reply.body.error??'');
    return reply;
}
const server=createServer(async(req,res)=>{
    try {
        const chunks=[];
        for await(const chunk of req) chunks.push(chunk);
        const data=JSON.parse(Buffer.concat(chunks).toString());
        let result={status:200,body:{}};
        if(req.url==='/test/select'){
            assert(data.id===id||batch.some(r=>r.id===data.id));
            active=data.id;
        }
        else if(req.url==='/test/offline') offline=true;
        else if(req.url==='/test/transfer') {offline=false;owner=nextWallet;height++;}
        else if(req.url==='/api/collection') result=await call(data);
        else result.status=404;
        res.writeHead(result.status,{'Content-Type':'application/json'}).end(JSON.stringify(result.body));
    } catch(e){console.error(e);res.writeHead(500).end('{}');}
});
server.listen(0,'127.0.0.1');
await once(server,'listening');
env.GAME_ORIGIN='http://127.0.0.1:'+server.address().port;

try {
    const mode=process.argv.includes('--windowed') ? ['--windowed','--resolution','960x540'] : ['--headless'];
    const game=spawn('godot',[...mode,'--path','project','--script',new URL('./renaiss_flow.gd',import.meta.url).pathname,'--',env.GAME_ORIGIN,...(process.argv.includes('--preview')?['interactive']:[])],
        {stdio:'inherit',timeout:mode.includes("--windowed") ? 300000 : 120000});
    const [code]=await once(game,'exit');
    assert.equal(code,0);
    assert.deepEqual(history.splice(0,3*batch.length),batch.flatMap(()=>[['list',200],['claim',200],['verify',200]]));
    assert.deepEqual(history,[['list',200],['claim',200],['claim',200],['verify',200],['verify',503],['verify',403],['claim',403]]);
    const claim=await call({op:'claim',id,trainer:'new:1',slot:0},nextWallet);
    assert.equal(claim.status,200);
    assert.equal(claim.body.revision,2);
    console.log('PASS new holder claimed revision 2');
} finally {
    server.close();
    db.close();
}
