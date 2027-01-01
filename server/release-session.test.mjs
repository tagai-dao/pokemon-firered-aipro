// Local-only rehearsal. Two cookie jars, isolated SQLite, real Worker routes.
// No real identity provider, account, wallet, cloud binding or network access.
import test from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readFileSync,readdirSync} from 'node:fs';
import worker,{GameState} from './worker.mjs';

test('two independent sessions retain six slots through retries, conflicts and rollback',async t=>{
    const sql=new DatabaseSync(':memory:');
    t.after(()=>sql.close());
    const migrations=new URL('./migrations/',import.meta.url);
    for (const file of readdirSync(migrations).filter(s=>s.endsWith('.sql')).sort())
        sql.exec(readFileSync(new URL(file,migrations),'utf8'));
    const db={prepare(query){return {bind(...args){
        const statement=sql.prepare(query);
        return {
            run(){return {meta:statement.run(...args)}},
            first(col){const row=statement.get(...args);return col?row?.[col]:row},
            all(){return {results:statement.all(...args)}}
        };
    }}}};
    const states=new Map();
    const env={GAME_ORIGIN:'https://game.invalid',TAGAI_ORIGIN:'https://login.invalid',
        TAGAI_API:'https://accounts.invalid',SESSION_SECRET:'isolated local fixture no real account',
        LEAGUE_DB:db,GAME_STATE:{idFromName:key=>key,get(key){
            if(!states.has(key)){
                const map=new Map();
                const storage={get:async k=>structuredClone(map.get(k)),put:async(k,v)=>map.set(k,structuredClone(v)),
                    delete:async k=>map.delete(k),setAlarm:async()=>{},transaction:async f=>f(storage)};
                const service=new GameState({storage});
                states.set(key,{fetch:(url,options)=>service.fetch(new Request(url,options))});
            }
            return states.get(key);
        }}};
    t.mock.method(globalThis,'fetch',async (input,init)=>{
        const url=new URL(String(input));
        assert.equal(url.origin,env.TAGAI_API);
        if(url.pathname==='/user/getUserProfile'){
            const twitterId=url.searchParams.get('twitterId');
            return Response.json({twitterId,twitterName:'local-'+twitterId,twitterUsername:'demo'+twitterId});
        }
        assert.equal(url.pathname,'/auth/pokemonIdentity');
        const {twitterId}=JSON.parse(init.body);
        return Response.json({success:true,data:{did:'did:privy:'+twitterId}});
    });
    const call=(path,cookie='',body,origin=env.GAME_ORIGIN)=>worker.fetch(new Request(env.GAME_ORIGIN+path,{
        method:body?'POST':'GET',headers:{Cookie:cookie,Origin:origin,'Content-Type':'application/json'},
        body:body?JSON.stringify(body):undefined}),env);
    async function login(id){
        const start=await call('/auth/start','',{action:'continue'});
        assert.equal(start.status,200);
        const flow=new URL((await start.json()).login).searchParams.get('state');
        const jar=start.headers.getSetCookie()[0].split(';')[0];
        const authorized=await call('/auth/authorize','',{flow,twitterId:id,accessToken:'test',privyAccessToken:'test'},env.TAGAI_ORIGIN);
        assert.equal(authorized.status,200);
        const {code}=await authorized.json();
        const result=await call('/auth/finish',jar,{code});
        assert.equal(result.status,200);
        const cookie=result.headers.getSetCookie()[0].split(';')[0];
        const {player}=await (await call('/api/session',cookie)).json();
        assert.match(player,/^[a-f0-9]{64}$/);
        return {cookie,player};
    }
    const a=await login('1'), b=await login('2');
    assert.notEqual(a.player,b.player);
    const read=async (path,user)=> {
        const res=await call(path,user.cookie);
        assert.equal(res.status,200);
        return res.json();
    };
    const second=await login('1');
    assert.equal(second.player,a.player);
    for(let slot=0;slot<3;slot++){
        const path='/api/saves?slot='+slot;
        const snapshot={save_schema:1,aipro_slot:slot,scene:'res://scenes/world/overworld.tscn',
            state:{player_name:'A',money:2020+slot,badges:[],party:[]}};
        const original={revision:0,request_id:'a'.repeat(32),snapshot};
        assert.equal((await call(path,a.cookie,original)).status,200);
        assert.equal((await read(path,b)).revision,0);
        const own={...snapshot,state:{...snapshot.state,player_name:'B',money:9000+slot}};
        assert.equal((await call(path,b.cookie,{...original,snapshot:own})).status,200);
        // Lost response and identical retry on a second session of account A.
        assert.equal((await (await call(path,second.cookie,original)).json()).revision,1);
        assert.deepEqual((await read(path,second)).snapshot,snapshot);
        const update={...original,revision:1,request_id:'b'.repeat(32),snapshot:{...snapshot,location:'Indigo Plateau'}};
        assert.equal((await (await call(path,second.cookie,update)).json()).revision,2);
        assert.equal((await call(path,a.cookie,{...original,revision:1})).status,409);
        assert.equal((await call(path,a.cookie,{restore_previous:true,revision:2,previous_revision:1})).status,200);
        const recovered=await read(path,a);
        assert.equal(recovered.revision,3);
        assert.deepEqual(recovered.snapshot,snapshot);
        assert.deepEqual((await read(path,b)).snapshot,own);
        assert.equal((await read(path,b)).revision,1);
    }
    assert.equal(sql.prepare('SELECT count(*) AS n FROM saves').get().n,6);
    assert.equal(sql.prepare('SELECT count(*) AS n FROM previous_saves').get().n,3);
    assert.equal(sql.prepare('PRAGMA integrity_check').get().integrity_check,'ok');
});
