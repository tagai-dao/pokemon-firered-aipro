import test from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readdirSync,readFileSync} from 'node:fs';
import {gameData} from './competition.mjs';
import {body} from './worker.mjs';
import league from '../project/data/league.json' with {type:'json'};
import dex from '../project/data/species.json' with {type:'json'};

function fixture(){
    const sqlite=new DatabaseSync(':memory:');
    const migrations=new URL('./migrations/',import.meta.url);
    for(const file of readdirSync(migrations).sort()) sqlite.exec(readFileSync(new URL(file,migrations),'utf8'));
    const db={prepare(sql){return {bind(...args){const st=sqlite.prepare(sql);return {
        first(col){const r=st.get(...args);return col?r?.[col]:r;},
        all(){return {results:st.all(...args)};},run(){return {meta:st.run(...args)};}
    };}};}};
    const origin='https://pokemon.tagai.fun';
    async function call(path,data,player='a',headers={}) {
        const req=new Request(origin+'/api/'+path,{method:data?'POST':'GET',
            headers:{'Content-Type':'application/json',Origin:origin,...headers},body:data?JSON.stringify(data):undefined});
        const res=await gameData(req,{GAME_ORIGIN:origin,LEAGUE_DB:db},player?{player:player.repeat(64)}:null,body,
            (d,status=200)=>Response.json(d,{status}));
        return {status:res.status,...await res.json()};
    }
    return {call,sqlite,db};
}

test('three private save slots, session, origin and stale revisions',async()=>{
    const {call}=fixture();
    for(let slot=0;slot<3;slot++){
        const path='saves?slot='+slot;
        const data={revision:0,snapshot:{save_schema:1,aipro_slot:slot,scene:'res://scenes/world.tscn',state:{player_name:'Red'}}};
        assert.equal((await call(path,data,null)).status,401);
        assert.equal((await call(path,data,'a',{Origin:'https://invalid.example'})).status,403);
        assert.equal((await call(path,data)).revision,1);
        assert.equal((await call(path,data)).status,409);
        assert.equal((await call(path,{...data,revision:1})).revision,2);
        assert.deepEqual((await call(path)).snapshot,data.snapshot);
        assert.equal((await call(path,undefined,'b')).revision,0);
        const advanced={...data.snapshot,location:'Indigo Plateau'};
        assert.equal((await call(path,{revision:2,snapshot:advanced})).revision,3);
        assert.equal((await call(path,{restore_previous:true,revision:2,previous_revision:1})).status,409);
        assert.equal((await call(path,{restore_previous:true,revision:3,previous_revision:2})).revision,4);
        assert.deepEqual((await call(path)).snapshot,data.snapshot);
        assert.equal((await call(path)).previous_revision,3);
    }
});

test('automatic exit backups fill free slots then replace the oldest for that account',async()=>{
    const {call}=fixture();
    const path='saves?action=exit&account='+'a'.repeat(64);
    const backup=time=>({request_id:time.toString(16).padStart(32,'0'),
        snapshot:{save_schema:1,aipro_slot:2,saved_at_ms:time,scene:'res://scenes/world.tscn',state:{}}});
    for(const time of [300,100,200,400,400,50]){
        assert.equal((await call(path,backup(time))).status,200);
    }
    for(const [slot,time] of [300,400,200].entries()){
        const {snapshot}=await call('saves?slot='+slot);
        assert.equal(snapshot.saved_at_ms,time);
        assert.equal(snapshot.aipro_slot,slot);
    }
    assert.equal((await call(path,backup(500),'b')).status,401);
    assert.equal((await call('saves?action=list',undefined,'b')).slots.length,0);
});

test('league score preview, single submission on retry, personal best, frozen weekly field',async()=>{
    const {call,sqlite}=fixture();
    const stats={};
    for(const [s,v] of Object.entries(dex.Bulbasaur.base)) stats[s]=v+(s==='hp'?60:5);
    const zeros=Object.fromEntries(Object.keys(stats).map(k=>[k,0]));
    const mon={species:'Bulbasaur',nature:'hardy',level:50,ivs:zeros,evs:zeros,stats,moves:['tackle'],moves2:[]};
    const data={rules:1,submission:'1'.repeat(32),name:'Red',team:Array(6).fill(mon),
        run:{mode:'league',opponents:[league.tiers.weak[0],league.tiers.mid[0],league.tiers.strong[0],'blue:Squirtle'],time_ms:123000}};
    const board=()=>call('league?action=board&type=offline');
    assert.equal((await call('league?action=score',data)).points.length,4);
    assert.equal((await board()).entries.length,0);
    assert.equal((await call('league?action=hof',data)).rank,1);
    assert.equal((await call('league?action=hof',data)).rank,1);
    assert.equal(sqlite.prepare('select count(*) n from champion_teams').get().n,1);
    assert.equal((await board()).personal.name,'Red');
    assert.equal((await call('league?action=hof',{...data,rules:0})).status,426);
    const cup=await call('league?action=cup');
    assert.equal(cup.entrants.length,15);
    assert.deepEqual((await call('league?action=cup',undefined,'b')).entrants,cup.entrants);
    let line=[{id:'player',bst:Infinity}, ...cup.entrants];
    const opponents=[];
    while(line.length>1) {
        opponents.push(line[1].id);
        line=line.filter((r,i)=>i%2===0).map((left,i)=>left.bst>=line[i*2+1].bst?left:line[i*2+1]);
    }
    const finals={...data,submission:'2'.repeat(32),run:{mode:'cup',week:cup.week,opponents,time_ms:150000}};
    assert.equal((await call('league?action=hof',finals)).rank,1);
    assert.equal((await call('league?action=board&type=online')).personal.time_ms,150000);
    const stale={...finals,run:{...finals.run,week:'2000-01-03'}};
    assert.equal((await call('league?action=hof',stale)).error,'expired_cup');
});

test('daily replay and streak, ticket ownership, immutable finish, challenge board',async()=>{
    const {call}=fixture();
    const team=['Bulbasaur','Pikachu','Charmander'];
    const {token}=await call('daily?action=start',{tier:'easy',team});
    const data={token,tier:'easy',result:'win',name:'Red',attempt_id:'a'.repeat(32),time_ms:500,replay:{events:[]}};
    assert.equal((await call('daily?action=finish',data,'b')).status,409);
    assert.equal((await call('daily?action=finish',data)).days,1);
    assert.equal((await call('daily?action=finish',data)).replay_id,data.attempt_id);
    assert.equal((await call('daily?action=finish',{...data,time_ms:400})).status,409);
    assert.deepEqual((await call('daily?action=board&tier=easy')).personal.team,team);
    const start={difficulty:'medium',challenge_id:'underdog_mankey',revision:2,speed:'fast'};
    const ticket=await call('challenge?action=start',start);
    assert.equal((await call('challenge?action=finish',{token:ticket.token,time_ms:600,name:'Red'})).ok,true);
    const board=await call('challenge?action=board&difficulty=medium&speed=fast&period=week&challenge_id=underdog_mankey');
    assert.equal(board.personal.time_ms,600);
});

test('gift species, single redemption, account lookup limit',async()=>{
    const {call,sqlite}=fixture();
    sqlite.exec("INSERT INTO gifts(code,kind) VALUES('AB23','starter')");
    const data={code:'AB23',species:'Bulbasaur',slot:1,trainer:'12345:1234567890',action:'redeem'};
    assert.equal((await call('gift',{...data,action:'check'})).kind,'starter');
    assert.equal((await call('gift',{...data,species:'Mew'})).error,'bad_species');
    const {delivery}=await call('gift',data);
    assert.deepEqual((await call('gift',{...data,slot:2})).delivery,delivery);
    assert.deepEqual((await call('gift',{action:'pending'})).items,[delivery]);
    assert.equal((await call('gift',{action:'ack',receipt:delivery.receipt},'b')).status,404);
    assert.equal((await call('gift',{action:'ack',receipt:delivery.receipt})).ok,true);
    assert.deepEqual((await call('gift',{action:'pending'})).items,[]);
    assert.equal((await call('gift',data,'b')).error,'used');
    for(let i=0;i<40;i++) await call('gift',{action:'check',code:'AA22'},'c');
    assert.equal((await call('gift',{action:'check',code:'AA22'},'c')).status,429);
});

test('official duel resumes, settles from moves and grants one practice stamp',async()=>{
    const {call,sqlite}=fixture();
    const start=()=>call('official',{action:'start'});
    for(let match=0;match<2;match++){
        let run=await start();
        assert.equal((await start()).id,run.id);
        assert.equal((await call('official',{action:'status',id:run.id},'b')).status,404);
        assert.equal((await call('official',{action:'move',id:run.id,turn:0,move:'burst'})).status,422);
        while(run.outcome==='active'){
            const move=run.energy===2?'burst':run.incoming===14?'guard':'strike';
            const cmd={action:'move',id:run.id,turn:run.turn,move};
            run=await call('official',cmd);
            assert.equal(run.status,200);
            assert.deepEqual(await call('official',cmd),run);
        }
        assert.equal(run.outcome,'win');
        assert.equal(run.stamp,true);
    }
    let loss=await start();
    for(let turn=0;turn<12;turn++) loss=await call('official',{action:'move',id:loss.id,turn,move:'guard'});
    assert.equal(loss.outcome,'loss');
    assert.equal(sqlite.prepare('SELECT count(*) n FROM trial_rewards').get().n,1);
});

test('slot summaries are private and repeat delivery acknowledges only the same write', async()=>{
    const {call}=fixture();
    const account='a'.repeat(64);
    const listing='saves?action=list&account='+account;
    const path='saves?slot=2&account='+account;
    const data={revision:0,request_id:'a'.repeat(32),snapshot:{aipro_slot:2,save_schema:1,scene:'res://scenes/world.tscn',
        state:{player_name:'Red',badges:['Boulder'],play_time:45,party:['private']},location:'Pallet',saved_at:123}};
    assert.equal((await call(path,data)).revision,1);
    assert.equal((await call(path,data)).revision,1);
    assert.equal((await call(path,{...data,snapshot:{...data.snapshot,location:'Lavender'}})).status,409);
    const [row]=(await call(listing)).slots;
    assert.ok(row.backed_up_at>0);
    assert.deepEqual({...row,backed_up_at:0},{slot:2,revision:1,backed_up_at:0,location:'Pallet',saved_at:123,trainer:'Red',badges:1,play_time:45});
    assert.equal((await call(listing,null,'b')).status,401);
    assert.deepEqual((await call('saves?action=list',null,'b')).slots,[]);
    assert.equal((await call(path,{...data,revision:1},'b')).status,401);
    assert.equal((await call(path,{...data,revision:1,request_id:'b'.repeat(32)})).revision,2);
    assert.equal((await call(path,data)).status,409);
});

test('shadow weights require admission, deduplicate wins and exclude a prior week',()=>{
    const {sqlite}=fixture();
    const week=Math.floor((Date.now()/1000+259200)/604800);
    function start(id,player='p') {
        sqlite.prepare("INSERT INTO official_runs(id,player,event,rules,seed,opened) VALUES(?,?,'trial',1,0,0)").run(id,player);
    }
    function admit(id,w=week,wallet='wallet',token='1') {
        sqlite.prepare('INSERT INTO trial_shadow_runs VALUES(?,?,?,?,?)').run(id,w,wallet,token,'hash');
    }
    function finish(id) {
        sqlite.prepare("UPDATE official_runs SET outcome='win' WHERE id=?").run(id);
    }
    start('ordinary'); finish('ordinary');
    start('expired'); admit('expired',week-1); finish('expired');
    assert.equal(sqlite.prepare('SELECT COUNT(*) AS n FROM trial_shadow_weights').get().n,0);
    for (const id of ['one','two']) { start(id); admit(id); finish(id); }
    assert.deepEqual(sqlite.prepare('SELECT category FROM trial_shadow_weights ORDER BY category').all().map(r=>r.category),['finish','win']);
    start('other','q');
    assert.throws(()=>admit('other',week,'other-wallet'),/shadow_binding_conflict/);
});

test('free players match without wallets; only the referee can finish and a free KO earns zero', async()=>{
    const {call,sqlite}=fixture();
    assert.equal((await call('pvp',{action:'join',mode:'reward'})).status,401);
    assert.equal((await call('pvp',{action:'join',mode:'free'})).waiting,true);
    assert.equal((await call('pvp',{action:'join',mode:'reward'})).error,'other_division_active');
    const second=await call('pvp',{action:'join',mode:'free'},'b');
    assert.match(second.match,/^[a-f0-9]{32}$/);
    assert.equal(second.rewarded,false);
    const cmd={action:'snapshot',match:second.match};
    assert.equal((await call('pvp',cmd,'c')).status,404);
    const start=await call('pvp',cmd);
    assert.equal(start.phase,'active');
    assert.equal((await call('pvp',{...cmd,action:'finish',winner:'a'})).status,400);
    const {matchAction}=await import('./pvp-match.mjs');
    const row=sqlite.prepare('SELECT * FROM pvp_matches').get();
    const db={prepare(sql){return {bind(...args){const st=sqlite.prepare(sql);return {
        first:()=>st.get(...args),run:()=>({meta:st.run(...args)})};}};}};
    const requireValue=(v)=>assert.ok(v);
    let view;
    for (let i=1;i<=50;i++) {
        const now=row.started+i*100;
        await matchAction(db,{action:'input',match:row.id,seq:i,dx:0,dy:0,attack:false},row.b,requireValue,now);
        view=await matchAction(db,{action:'input',match:row.id,seq:i,dx:i<=10?1:0,dy:0,attack:true},row.a,requireValue,now);
        if (view.phase!=='active') break;
    }
    assert.equal(view.phase,'ko'); assert.equal(view.won,true);
    assert.equal(sqlite.prepare('SELECT count(*) n FROM pvp_finishes').get().n,0);
    assert.equal(sqlite.prepare('SELECT count(*) n FROM pvp_free_seats').get().n,0);
    assert.equal((await call('pvp',{action:'status'})).weight,0);
});

test('closed pool allocations use only distinct eligible results, preserve dust and are idempotent', async()=>{
    const {sqlite}=fixture();
    const {allocate,settleClosedWeek}=await import('./pvp-settlement.mjs');
    const {trialWeek,rewardToken}=await import('./trial-shadow.mjs');
    const week=trialWeek()-1;
    const time=(week*604800-259200+10)*1000;
    for (let i=1;i<=2;i++) sqlite.prepare('INSERT INTO pvp_entries VALUES(?,?,?,?,?)').run(week,'p'+i,'wallet'+i,''+i,'hash');
    for (let i=0;i<2;i++) {
        sqlite.prepare("INSERT INTO pvp_matches(id,week,a,b,started,updated) VALUES(?,?,'p1','p2',?,?)").run('m'+i,week,time,time);
        sqlite.prepare("UPDATE pvp_matches SET phase='ko',winner='p1' WHERE id=?").run('m'+i);
    }
    const db={prepare(sql){return {bind(...args){const st=sqlite.prepare(sql);return {
        first:()=>st.get(...args),all:()=>({results:st.all(...args)}),run:()=>st.run(...args)};}};},
        batch(stmts){sqlite.exec('BEGIN');try {stmts.forEach(s=>s.run());sqlite.exec('COMMIT');}catch(e){sqlite.exec('ROLLBACK');throw e;}}};
    const pool='0x'+'1'.repeat(40);
    const budget='100000000000000000001';
    sqlite.prepare('INSERT INTO pvp_budgets VALUES(?,?,?,?,?)').run(week,budget,rewardToken,'confirmed-event',pool);
    await settleClosedWeek(db,pool,week);
    await settleClosedWeek(db,undefined);
    assert.equal(sqlite.prepare('SELECT count(*) n FROM pvp_settlements').get().n,0);
    await settleClosedWeek(db,pool); await settleClosedWeek(db,pool);
    const rows=sqlite.prepare('SELECT units,weight FROM pvp_allocations ORDER BY player').all();
    assert.deepEqual(rows.map(r=>r.weight),[2,1]);
    assert.deepEqual(rows.map(r=>r.units),[BigInt(budget)*2n/3n,BigInt(budget)/3n].map(String));
    assert.equal(sqlite.prepare('SELECT remainder FROM pvp_settlements').get().remainder,'1');
    assert.equal(allocate(budget,[]).remainder,budget);
});

test('finalized NFT admission binds both players, excludes free seats and enforces the reward start limit', async()=>{
    const {db,sqlite}=fixture();
    const {pvpRewards}=await import('./pvp-rewards.mjs');
    const word=n=>BigInt(n).toString(16).padStart(64,'0');
    const wallet=i=>'0x'+word(i).slice(-40);
    const original=globalThis.fetch;
    let token=1;
    globalThis.fetch=async(_url,opts)=>{
        const {method,params}=JSON.parse(opts.body);
        let result;
        if (method==='eth_chainId') result='0x38';
        else if (method==='eth_getBlockByNumber') result={hash:'0x'+'1'.repeat(64),number:'0x100'};
        else {
            assert.equal(params[1],'0x100');
            assert.equal(params[0].to,'0xe86c2e52a5ebaf4afd18020834d5c771aff59cde');
            const data=params[0].data;
            if (data.startsWith('0x6352211e')) result='0x'+word(token);
            else if (data.startsWith('0x70a08231')) result='0x'+word(1);
            else result='0x'+word(32)+word(1)+word(token);
        }
        return Response.json({result});
    };
    const requireValue=(v,status,why)=>{if(!v)throw Error(why??String(status));};
    const act=(action,p,i,mode='reward')=>pvpRewards(db,{action,mode},p,wallet(i),{},requireValue);
    try {
        await act('admission','a',1);
        await assert.rejects(act('admission','other',2),/already_bound/);
        await act('join','free',0,'free');
        assert.equal((await act('join','a',1)).waiting,true);
        token=2;
        const seat=await act('join','b',2);
        assert.equal(seat.rewarded,true);
        assert.equal((await act('seat','free',0)).match,null);
        const t=Date.now();
        sqlite.prepare("UPDATE pvp_matches SET phase='ko',winner=a,updated=? WHERE id=?").run(t,seat.match);
        assert.equal((await act('status','a',1)).weight,2);
        assert.equal((await act('status','b',2)).weight,1);
        for(let n=0;n<4;n++) sqlite.prepare("INSERT INTO pvp_matches(id,week,a,b,started,updated,phase) VALUES(?,1,'a','b',?,?,'draw')").run('prior'+n,t,t);
        token=1;
        await assert.rejects(act('join','a',1),/reward_limit/);
    } finally {globalThis.fetch=original;}
});
