import test from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync} from 'node:fs';
import {collection,identifyCard} from './collection.mjs';

const origin='https://pokemon.tagai.fun';
const contract='0xf8646a3ca093e97bb404c3b25e675c0394dd5b30';
const id='97145969300606569159253824086481391738311597668990687571564889317993582625664';
function sample(token) {
    return {name:"Ash's Pikachu", product_type:'GRADED_CARD', token_info:{contract_address:contract,chain:'BSC Mainnet',token_id:token},
        attributes:Object.entries({Set:'Pokémon Japanese SM-P-Sun and Moon Promotional Cards','Card Number':'75',Year:'2017',Status:'IN_VAULT'}).map(([trait_type,value])=>({trait_type,value}))};
}
test('only matching verified metadata opens a supported edition',()=>{
    assert.equal(identifyCard(sample(id),id).edition,'ash');
    assert.throws(()=>identifyCard(sample('1'),id));
    const wrong=sample(id);
    wrong.attributes[0].value='One Piece';
    assert.equal(identifyCard(wrong,id).edition,undefined);
});
test('Burning Shadows #40 Pikachu is claimable only for the matching vaulted edition',()=>{
    const token='83710274435837179321657119367045261994374612060452561956197589308109613747912';
    const meta={...sample(token),name:'PSA 8 NM-MT 2017 Pokémon Burning Shadows 40 Pikachu'};
    const traits={Set:'Pokémon Burning Shadows','Card Number':'40',Year:'2017',Status:'IN_VAULT',Serial:'PSA109120940'};
    const identify=(changes={})=>identifyCard({...meta,attributes:Object.entries({...traits,...changes})
        .map(([trait_type,value])=>({trait_type,value}))},token);
    assert.deepEqual(identify(),{id:token,name:meta.name,serial:traits.Serial,species:'Pikachu',
        edition:'burning_shadows',label:'燃烧暗影皮卡丘'});
    for (const change of [{'Card Number':'41'},{Year:'2018'},{Status:'REDEEMED'}])
        assert.equal(identify(change).edition,undefined);
});
test('one reusable partner across saves and devices, isolated by player and finalized owner',async()=>{
    const sqlite=new DatabaseSync(':memory:');
    sqlite.exec(readFileSync(new URL('./migrations/0012_collection_partners.sql',import.meta.url),'utf8'));
    const env={GAME_ORIGIN:origin,LEAGUE_DB:{prepare(sql){const st=sqlite.prepare(sql);return {bind(...a){
        return {first:()=>st.get(...a),run:()=>st.run(...a)};
    }};}}};
    const a='0x'+'1'.repeat(40), b='0x'+'2'.repeat(40);
    let owner=a,block=5;
    const read=(_,fn)=>{
        const head={number:'0x'+block.toString(16),hash:'0x'+block.toString(16).padStart(64,'0')};
        return fn(head,null,null,null,async(method,params)=>{
            if(method==='eth_chainId') return '0x38';
            if(method==='eth_getBlockByNumber') return head;
            assert.equal(method,'eth_call');
            assert.deepEqual(params[1],{blockHash:head.hash,requireCanonical:true});
            assert.equal(params[0].to,contract);
            assert.equal(params[0].data,'0x6352211e'+BigInt(id).toString(16).padStart(64,'0'));
            return '0x'+owner.slice(2).padStart(64,'0');
        });
    };
    const run=(op,wallet,slot=2,reader=read,player=wallet)=>collection(new Request(origin,{method:'POST',headers:{Origin:origin}}),
        env,{player,wallet},async()=>({op,id,slot,trainer:slot===2?'RED:123':'IANYIN:456'}),(data,status)=>({data,status}),
        reader,async token=>identifyCard(sample(token),token));
    assert.equal((await run('claim',b)).status,403);
    const retry=await Promise.all([run('claim',a),run('claim',a)]);
    assert.deepEqual(retry.map(r=>r.data.revision),[1,1]);
    const first=sqlite.prepare('SELECT * FROM collection_partners').get();
    for(const op of ['claim','verify']){
        assert.deepEqual(await run(op,a,0),retry[0]);
        assert.equal((await run(op,a,0,read,'another-player')).status,409);
    }
    assert.deepEqual(sqlite.prepare('SELECT * FROM collection_partners').get(),first);
    block--;
    assert.equal((await run('verify',a,0)).status,503);
    block++;
    assert.equal((await run('verify',a,2,()=>{throw Error('offline')})).status,503);
    assert.equal((await run('verify',a)).status,200);
    owner=b; block++;
    assert.equal((await run('verify',a)).status,403);
    assert.equal((await run('verify',a,0)).status,403);
    assert.equal((await run('verify',b)).status,409);
    assert.equal((await run('claim',b,0)).data.revision,2);
    assert.equal(sqlite.prepare('SELECT COUNT(*) AS n FROM collection_partners').get().n,1);
    sqlite.close();
});

test('list reads every wallet page at one block and retains unsupported cards',async()=>{
    const wallet='0x'+'3'.repeat(40);
    const ids=[1n,2n,BigInt(id),4n];
    const read=async(_,fn)=>fn({number:'0x10'},async(address,data)=>{
        assert.equal(address,contract);
        const account=wallet.slice(2).padStart(64,'0');
        if (data==='0x70a08231'+account) return '0x4';
        assert.ok(data.startsWith('0x2f745c59'+account));
        return '0x'+ids[Number(BigInt('0x'+data.slice(-64)))].toString(16);
    });
    const request=new Request(origin,{method:'POST',headers:{Origin:origin}});
    const call=page=>collection(request,{GAME_ORIGIN:origin},{wallet,player:'qa'},
        async()=>({op:'list',page}),(data,status)=>({data,status}),read,async token=>{
            const m=sample(token);
            if (token!==id) m.product_type='OTHER';
            return identifyCard(m,token);
        });
    const first=await call(0),last=await call(1);
    assert.equal(first.data.more,true);
    assert.deepEqual(first.data.cards.map(c=>c.id),ids.slice(0,3).map(String));
    assert.equal(first.data.cards[0].edition,undefined);
    assert.equal(first.data.cards[2].edition,'ash');
    assert.equal(last.data.more,false);
    assert.equal(last.data.cards[0].id,'4');
    assert.equal((await call(-1)).status,400);
});

test('a checkout-only address cannot establish collection ownership', async () => {
    const request = new Request(origin, {method: 'POST', headers: {Origin: origin}});
    const session = {player: 'qa', checkoutWallet: '0x' + '1'.repeat(40)};
    const response = await collection(request, {GAME_ORIGIN: origin}, session,
        () => assert.fail('unverified wallet reached request processing'), (_, status) => status);
    assert.equal(response, 401);
});

test('reviewed models require exact token, vault and edition and cannot cross cards',async()=>{
    const rows=JSON.parse(readFileSync(new URL('../verification/renaiss/batch-01.json',import.meta.url)));
    for(const row of rows){
        const meta={...sample(row.id),name:row.name,attributes:Object.entries({
            Set:row.set,Year:row.year,'Card Number':row.number,Status:'IN_VAULT'
        }).map(([trait_type,value])=>({trait_type,value}))};
        const card=identifyCard(meta,row.id);
        assert.equal(card.species,row.species);
        assert.equal(card.edition,'prism');
        assert.equal(identifyCard({...meta,name:'other'},row.id).edition,undefined);
        assert.equal(identifyCard({...meta,token_info:sample('1').token_info},'1').edition,undefined);
        meta.attributes.at(-1).value='REDEEMED';
        assert.equal(identifyCard(meta,row.id).edition,undefined);
    }
});

test('a visual approval cannot grant role or battle without a matching project rule',async()=>{
    const row={id:'98765432101234',species:'Eevee'};
    const wallet='0x'+'5'.repeat(40);
    const head={number:'0x20',hash:'0x'+'a'.repeat(64)};
    const read=(_,fn)=>fn(head,async(address,data)=>{
        assert.equal(address,contract);
        return data.startsWith('0x70a08231')?'0x1':'0x'+BigInt(row.id).toString(16);
    },null,null,async(method,params)=>{
        if(method==='eth_chainId')return '0x38';
        if(method==='eth_getBlockByNumber')return head;
        assert.equal(method,'eth_call');
        assert.equal(params[0].to,contract);
        assert.equal(params[0].data,'0x6352211e'+BigInt(row.id).toString(16).padStart(64,'0'));
        return '0x'+wallet.slice(2).padStart(64,'0');
    });
    const call=op=>collection(new Request(origin,{method:'POST',headers:{Origin:origin}}),
        {GAME_ORIGIN:origin},{wallet,player:'qa'},async()=>({op,id:row.id,trainer:'RED',slot:0}),
        (data,status)=>({data,status}),read,async id=>({id,species:row.species,edition:'prism'}));
    const list=await call('list');
    assert.equal(list.data.cards[0].previewOnly,true);
    assert.equal((await call('claim')).status,422);
});

test('draft previews cannot populate edition or species used for grants', async()=>{
    const {candidatePreview}=await import('./renaiss-reviewed.mjs');
    const meta=sample('24');
    meta.token_info.proof_of_integrity={fingerprint:'Pokémon | sample'};
    meta.attributes[0].value='Pokémon Test';
    meta.name='Pokémon Test 75 Charizard ex';
    const preview=()=>candidatePreview(meta,identifyCard(meta,'24'));
    const model=await preview();
    assert.equal(model.previewSpecies,'Charizard');
    assert.equal(model.suggested,false);
    assert.equal(model.edition,undefined);
    assert.equal(model.species,undefined);
    meta.name='Pokémon Test 75 Energy';
    const companion=await preview();
    assert.equal(companion.suggested,true);
    assert.deepEqual(companion,await preview());
    assert.equal(companion.edition,undefined);
    meta.token_info.proof_of_integrity.fingerprint='One Piece | sample';
    assert.equal((await preview()).previewSpecies,undefined);
    meta.token_info.proof_of_integrity.fingerprint='Pokémon | sample';
    meta.attributes.at(-1).value='REDEEMED';
    assert.equal((await preview()).previewSpecies,undefined);
});

test('non-string session wallets are rejected before processing a card request', async () => {
    const req = new Request(origin, {method:'POST', headers:{Origin:origin}});
    for (const wallet of [123, {}, ['0x'+'1'.repeat(40)]]) {
        const response = await collection(req, {GAME_ORIGIN:origin}, {player:'qa',wallet},
            () => assert.fail('malformed wallet reached processing'), (_,status) => status);
        assert.equal(response,401);
    }
});
