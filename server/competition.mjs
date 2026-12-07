import {pvpRewards} from './pvp-rewards.mjs';
import {officialTrial} from './official-trial.mjs';
import league from '../project/data/league.json' with {type:'json'};
import dex from '../project/data/species.json' with {type:'json'};
import moves from '../project/data/moves.json' with {type:'json'};
import challenges from '../project/data/challenges.json' with {type:'json'};
import rentals from '../project/data/rental_challenges.json' with {type:'json'};

const starters = Object.keys(league.blue.parties);
const evolved = new Set(Object.values(dex).flatMap(sp =>
    (sp.evolutions ?? [sp.evolution]).filter(Boolean).map(e => e.into)));
const natureStats = ['atk','def','spe','spa','spd'];
const natures = ['hardy','lonely','brave','adamant','naughty','bold','docile','relaxed','impish','lax',
    'timid','hasty','serious','jolly','naive','modest','mild','quiet','bashful','rash',
    'calm','gentle','sassy','careful','quirky'];
const moveset = new Set(moves.moves.map(m => m.id));
const trainers = {...league.aces, [league.champion_ace.id]:league.champion_ace};
const definitions = new Map([...challenges,...rentals.challenges].map(d => [d.id,d]));
const dayMs = 86400000;
const date = time => new Date(time).toISOString().slice(0,10);
const today = () => date(Date.now());
const weekStart = () => date(Date.now() - ((new Date().getUTCDay()+6)%7)*dayMs);
const integer = (v,min,max) => Number.isSafeInteger(v) && v>=min && v<=max;
const avg = list => list.reduce((a,b)=>a+b,0)/list.length;
const base = sp => Object.hasOwn(dex,sp) && dex[sp].base;
const bst = sp => Object.values(base(sp)).reduce((a,b)=>a+b,0);
const round = n => Math.round(n*10)/10;
const nameOf = b => typeof b.name==='string' && b.name.trim().slice(0,32) || 'Trainer';
class Invalid extends Error {
    constructor(status, message) { super(message); this.status=status; }
}
function requireValue(value, status=422, error='invalid_data') {
    if (!value) throw new Invalid(status,error);
}

async function cup(db, week) {
    const read = () => db.prepare('SELECT entrants FROM cups WHERE week=?').bind(week).first('entrants');
    let roster = await read();
    if (!roster) {
        const {results} = await db.prepare(`SELECT player AS id,name,team,bst FROM (
            SELECT *,row_number() OVER(PARTITION BY player ORDER BY created DESC,submission) AS n
            FROM champion_teams WHERE ranked=1 AND week<?)
            WHERE n=1 ORDER BY score DESC,time_ms,player LIMIT 16`).bind(week).all();
        const entrants = results.map(r=>({...r,team:JSON.parse(r.team)}));
        for (const [id,t] of Object.entries(trainers)) {
            if (entrants.length===16) break;
            entrants.push({id,name:t.name,bst:avg(t.party.map(bst))});
        }
        await db.prepare('INSERT OR IGNORE INTO cups VALUES(?,?)').bind(week,JSON.stringify(entrants)).run();
        roster = await read();
    }
    return JSON.parse(roster);
}

async function board(db, query, args, player, resets_at) {
    // Fetch only the visible entries and the signed-in player's neighborhood.
    const {results} = await db.prepare(`WITH ranked AS (${query}),
        mine AS (SELECT rank FROM ranked WHERE player_id=?)
        SELECT * FROM ranked WHERE rank<=10 OR abs(rank-(SELECT rank FROM mine))<=1 ORDER BY rank`)
        .bind(...args,player).all();
    for (const row of results) if (row.team) row.team=JSON.parse(row.team);
    const personal=results.find(r=>r.player_id===player);
    return {entries:results.filter(r=>r.rank<=10),personal:personal??{},nearby:personal?
        results.filter(r=>Math.abs(r.rank-personal.rank)<=1):[],resets_at};
}
function leagueBoard(db,week,mode,player) {
    return board(db,`SELECT player AS player_id,name,score,time_ms,
        row_number() OVER(ORDER BY score DESC,time_ms,player) AS rank FROM (
        SELECT *,row_number() OVER(PARTITION BY player ORDER BY score DESC,time_ms,submission) AS best
        FROM champion_teams WHERE week=? AND mode=? AND ranked=1) WHERE best=1`,
        [week,mode],player,(Date.parse(week)+7*dayMs)/1000);
}

function validateMon(m) {
    requireValue(m && base(m.species) && integer(m.level,1,100) && !league.cup.legendary.includes(m.species));
    for (const key of ['moves','moves2']) requireValue(Array.isArray(m[key]) && m[key].length<=4 && m[key].every(move=>moveset.has(move)));
    requireValue(m.moves.length && typeof m.nature==='string' && m.nature.length<=20);
    const nature=natures.indexOf(m.nature);
    requireValue(nature>=0);
    const boosted=natureStats[Math.floor(nature/5)], reduced=natureStats[nature%5];
    let evs=0;
    for (const stat of Object.keys(base(m.species))) {
        requireValue(integer(m.ivs?.[stat],0,31) && integer(m.evs?.[stat],0,252));
        evs+=m.evs[stat];
        const core=Math.floor((2*base(m.species)[stat]+m.ivs[stat]+Math.floor(m.evs[stat]/4))*m.level/100);
        const raw=stat==='hp'?core+m.level+10:core+5;
        const factor=boosted===reduced?1:stat===boosted?1.1:stat===reduced?0.9:1;
        requireValue(m.stats?.[stat]===Math.floor(raw*factor));
    }
    requireValue(evs<=510);
}
async function leagueAction(db,action,q,b,player) {
    const week=weekStart();
    if (action==='cup') return {week, entrants:await cup(db,week),player_id:player};
    if (action==='board') {
        const result=await leagueBoard(db,week,q.get('type')==='online'?'cup':'league',player);
        if (!result.personal.rank) delete result.personal;
        return {...result,week};
    }
    requireValue(['score','hof'].includes(action),404);
    requireValue(b.rules===league.cup.rules_version,426,'rules_version');
    requireValue(Array.isArray(b.team) && b.team.length && b.team.length<=6);
    b.team.forEach(validateMon);
    const run=b.run;
    requireValue(run && ['league','cup'].includes(run.mode) && integer(run.time_ms,1,7*dayMs) &&
        Array.isArray(run.opponents) && run.opponents.length===4 && new Set(run.opponents).size===4);
    const online=run.mode==='cup';
    requireValue(!online || run.week===week,422,'expired_cup');
    const roster=online?await cup(db,week):[];
    if (online) {
        const field=roster.filter(r=>r.id!==player).slice(0,15);
        let line=[{id:player,bst:Infinity}, ...field];
        for (const opponent of run.opponents) {
            requireValue(line[1]?.id===opponent,422,'invalid_bracket');
            const winners=[];
            for(let i=0;i<line.length;i+=2) winners.push(line[i].bst>=line[i+1].bst?line[i]:line[i+1]);
            line=winners;
        }
    }
    const strength=avg(b.team.map(m=>Object.keys(base(m.species)).reduce((sum,k)=>sum+m.stats[k],0)));
    const points=run.opponents.map((id,i)=>{
        let party;
        if (online) {
            const rival=roster.find(r=>r.id===id && r.id!==player);
            requireValue(rival);
            party=rival.team?.map(m=>m.species)??trainers[id].party;
        } else if (i===3 && typeof id==='string' && id.startsWith('blue:')) {
            requireValue(starters.includes(id.slice(5)));
            party=league.blue.parties[id.slice(5)].map(m=>m[0]);
        } else {
            requireValue(i===3?id===league.champion_ace.id:league.tiers[['weak','mid','strong'][i]].includes(id));
            party=trainers[id].party;
        }
        const level=(online?league.cup.levels:league.levels)[i];
        const totals=party.toSorted((a,b)=>bst(b)-bst(a)).slice(0,league.team_size[i]).map(sp=>
            Object.entries(base(sp)).reduce((sum,[k,v])=>sum+Math.floor((2*v+(online?52:0))*level/100)+(k==='hp'?level+10:5),0));
        return round(100*league.cup.round_mult[i]*avg(totals)/strength);
    });
    const ranked=b.team.length===league.cup.ranked_size;
    const score=round(points.reduce((a,v)=>a+v,0));
    const result={ranked,reason:ranked?'':'team_size',score,points,week,time_ms:run.time_ms,player_id:player};
    if (action==='score') return result;
    requireValue(/^[a-f0-9]{32,64}$/.test(b.submission??''));
    await db.prepare(`INSERT INTO champion_teams VALUES(?,?,?,?,?,?,?,?,?,?,?,?) ON CONFLICT(player,submission) DO NOTHING`)
        .bind(player,b.submission,week,run.mode,nameOf(b),JSON.stringify(b.team),avg(b.team.map(m=>bst(m.species))),score,
            JSON.stringify(points),run.time_ms,Number(ranked),Date.now()).run();
    const saved=await db.prepare('SELECT * FROM champion_teams WHERE player=? AND submission=?').bind(player,b.submission).first();
    return {...result,ranked:!!saved.ranked,score:saved.score,points:JSON.parse(saved.points),week:saved.week,time_ms:saved.time_ms,
        rank:(await leagueBoard(db,saved.week,saved.mode,player)).personal.rank??0};
}

async function tower(db,kind,action,q,b,player) {
    const daily=kind==='daily';
    const tier=(daily?b.tier:b.difficulty)??q.get(daily?'tier':'difficulty');
    const challenge=daily?'daily':(b.challenge_id??q.get('challenge_id'));
    const speed=daily?'':(b.speed??q.get('speed'));
    if (action==='finish') {
        const row=await db.prepare('SELECT * FROM attempts WHERE token=? AND player=? AND kind=?')
            .bind(String(b.token),player,kind).first();
        requireValue(row,409,'invalid_ticket');
        const result=daily?b.result:({won:'win',lost:'loss',abandoned:'abandoned'}[b.result]??(b.result?null:'win'));
        requireValue(['win','loss','abandoned'].includes(result) && integer(b.time_ms,0,dayMs) && (result!=='win'||b.time_ms>0));
        requireValue(!daily || (/^[a-f0-9]{32}$/.test(b.attempt_id) && tier===row.tier));
        const id=daily?b.attempt_id:null;
        if (!row.result) {
            requireValue(Date.now()-row.opened<7*dayMs,409,'expired_ticket');
            await db.prepare(`UPDATE OR IGNORE attempts SET result=?,time_ms=?,name=?,attempt_id=?,replay=?
                WHERE token=? AND result IS NULL`).bind(result,b.time_ms,nameOf(b),id,
                daily && b.replay?JSON.stringify(b.replay):null,row.token).run();
        }
        const stored=await db.prepare('SELECT result,time_ms,attempt_id,replay IS NOT NULL AS replay FROM attempts WHERE token=?').bind(row.token).first();
        requireValue(stored.result===result && stored.time_ms===b.time_ms && stored.attempt_id===id,409,'ticket_used');
        const days=daily?(await streak(db,tier,player,row.day)).personal.days??0:0;
        return {ok:true,days,replay_id:stored.replay?id:''};
    }
    const def=definitions.get(challenge);
    requireValue(['easy','medium','hard'].includes(tier) && (daily || (def && ['fast','slow'].includes(speed))));
    if (action==='start') {
        const team=b.team??[];
        requireValue(Array.isArray(team) && team.length<=6);
        if (daily) requireValue(new Set(team).size===3 && team.length===3 && team.every(sp=>base(sp)));
        else {
            requireValue(b.revision===def.revision);
            if (def.mode==='rental') requireValue(b.pool_revision===def.pool_revision && b.arena_id===def.arena_id &&
                b.arena_revision===def.arena_revision && new Set(team).size===3 && team.length===3 && team.every(id=>rentals.pool.some(r=>r.id===id)));
        }
        const token=crypto.randomUUID();
        const inserted=await db.prepare(`INSERT INTO attempts(token,player,kind,challenge,tier,speed,team,opened,day)
            SELECT ?,?,?,?,?,?,?,?,? WHERE (SELECT count(*) FROM attempts WHERE player=? AND opened>?)<60`)
            .bind(token,player,kind,challenge,tier,speed,JSON.stringify(team),Date.now(),today(),player,Date.now()-3600000).run();
        requireValue(inserted.meta.changes,429,'too_many_attempts');
        return {token,player_id:player};
    }
    if (daily && action==='streak') return streak(db,tier,player,today());
    requireValue(action==='board',404);
    const week=!daily && q.get('period')==='week';
    const start=week?weekStart():today();
    const order=def?.mode==='rental'?'wins DESC,time_ms,player_id':'time_ms,player_id';
    return board(db,`SELECT *,row_number() OVER(ORDER BY ${order}) AS rank FROM
        (SELECT player AS player_id,name,team,min(time_ms) AS time_ms,count(*) AS wins FROM attempts
        WHERE kind=? AND challenge=? AND tier=? AND speed=? AND day>=? AND result='win' GROUP BY player)`,
        [kind,challenge,tier,speed,start],player,(Date.parse(start)+(week?7:1)*dayMs)/1000);
}

function streak(db,tier,player,day) {
    return board(db,`WITH wins AS (SELECT player,day,max(name) AS name FROM attempts
        WHERE kind='daily' AND tier=? AND result='win' AND day<=? GROUP BY player,day),
        islands AS (SELECT *,julianday(day)-row_number() OVER(PARTITION BY player ORDER BY day) AS island FROM wins)
        SELECT *,row_number() OVER(ORDER BY days DESC,player_id) AS rank FROM (
        SELECT player AS player_id,name,count(*) AS days FROM islands GROUP BY player,island HAVING max(day)=?)`,
        [tier,day,day],player,(Date.parse(day)+dayMs)/1000);
}
async function gift(db,b,player) {
    const fields='receipt,slot,trainer,species,delivered';
    if (b.action==='pending') {
        const rows=await db.prepare(`SELECT ${fields} FROM gifts WHERE player=? AND receipt IS NOT NULL AND delivered IS NULL ORDER BY redeemed LIMIT 30`).bind(player).all();
        return {ok:true,items:rows.results};
    }
    if (b.action==='ack') {
        const result=await db.prepare('UPDATE gifts SET delivered=coalesce(delivered,?) WHERE receipt=? AND player=?')
            .bind(Date.now(),String(b.receipt),player).run();
        requireValue(result.meta.changes,404,'unknown_receipt');
        return {ok:true};
    }
    requireValue(['redeem','check'].includes(b.action) && /^[A-HJ-NP-Z2-9]{4}$/.test(b.code),400,'bad_code');
    const hour=Math.floor(Date.now()/3600000);
    const quota=await db.prepare(`INSERT INTO gift_checks VALUES(?,?,1) ON CONFLICT(player) DO UPDATE
        SET count=CASE WHEN hour=excluded.hour THEN count+1 ELSE 1 END,hour=excluded.hour
        WHERE hour<>excluded.hour OR count<40`).bind(player,hour).run();
    requireValue(quota.meta.changes,429,'rate_limited');
    const row=await db.prepare('SELECT * FROM gifts WHERE code=?').bind(b.code).first();
    requireValue(row,404,'bad_code');
    if (row.player===player && row.receipt) {
        return {ok:true,delivery:await db.prepare(`SELECT ${fields} FROM gifts WHERE code=?`).bind(b.code).first()};
    }
    requireValue(!row.player,409,'used');
    if (b.action==='check') {
        requireValue(!row.player,409,'used');
        return {ok:true,kind:row.kind};
    }
    requireValue(row.kind==='starter'?starters.includes(b.species):
        base(b.species) && !evolved.has(b.species) && !league.cup.legendary.includes(b.species),422,'bad_species');
    requireValue(integer(b.slot,0,2) && typeof b.trainer==='string' && /^\d{5}:\d{1,12}$/.test(b.trainer),426,'update_required');
    await db.prepare('UPDATE gifts SET player=?,species=?,redeemed=?,receipt=?,slot=?,trainer=? WHERE code=? AND player IS NULL')
        .bind(player,b.species,Date.now(),crypto.randomUUID(),b.slot,b.trainer,b.code).run();
    const delivery=await db.prepare(`SELECT ${fields} FROM gifts WHERE code=? AND player=?`).bind(b.code,player).first();
    requireValue(delivery,409,'used');
    return {ok:true,delivery};
}

async function save(db,q,b,player,read) {
    if (q.has('account')) requireValue(q.get('account')===player,401,'account_changed');
    if (read && q.get('action')==='list') {
        const {results}=await db.prepare(`SELECT slot,revision,backed_up_at,
            json_extract(snapshot,'$.location') AS location,json_extract(snapshot,'$.saved_at') AS saved_at,
            json_extract(snapshot,'$.saved_at_ms') AS saved_at_ms,
            json_extract(snapshot,'$.state.player_name') AS trainer,json_extract(snapshot,'$.state.play_time') AS play_time,
            json_array_length(snapshot,'$.state.badges') AS badges FROM saves WHERE player=? ORDER BY slot`).bind(player).all();
        for (const row of results) if (row.saved_at_ms == null) delete row.saved_at_ms;
        return {slots:results};
    }
    if (!read && q.get('action')==='exit') {
        const s=b.snapshot;
        requireValue(q.get('account')===player,401,'account_changed');
        requireValue(s?.save_schema===1 && integer(s.aipro_slot,0,2) &&
            integer(s.saved_at_ms,1,Number.MAX_SAFE_INTEGER) && s.state && typeof s.state==='object' &&
            !Array.isArray(s.state) && /^res:\/\/scenes\/.*\.tscn$/.test(s.scene) &&
            typeof b.request_id==='string' && /^[0-9a-f]{32}$/.test(b.request_id));
        // Choose and write in one statement so concurrent exits cannot claim the same empty slot.
        // A delayed retry older than all retained saves must not displace newer progress.
        await db.prepare(`WITH slots(id) AS (VALUES(0),(1),(2)), candidate AS (
            SELECT id, s.revision, COALESCE(json_extract(s.snapshot,'$.saved_at_ms'),
                json_extract(s.snapshot,'$.saved_at')*1000,s.backed_up_at*1000,0) AS stamp
            FROM slots LEFT JOIN saves s ON s.player=? AND s.slot=id
            ORDER BY s.revision IS NOT NULL,stamp,id LIMIT 1)
            INSERT INTO saves(player,slot,revision,snapshot,request_id,backed_up_at)
            SELECT ?,id,1,json_set(?,'$.aipro_slot',id),?,unixepoch() FROM candidate
            WHERE (revision IS NULL OR stamp<?) AND NOT EXISTS
                (SELECT 1 FROM saves WHERE player=? AND request_id=?)
            ON CONFLICT(player,slot) DO UPDATE SET revision=saves.revision+1,snapshot=excluded.snapshot,
                request_id=excluded.request_id,backed_up_at=excluded.backed_up_at`)
            .bind(player,player,JSON.stringify(s),b.request_id,s.saved_at_ms,player,b.request_id).run();
        return {ok:true};
    }
    const slot=Number(q.get('slot'));
    requireValue(q.has('slot') && integer(slot,0,2),400);
    if (read) {
        const row=await db.prepare(`SELECT s.revision,s.snapshot,s.backed_up_at,(SELECT revision FROM previous_saves
            WHERE player=s.player AND slot=s.slot) AS previous_revision FROM saves s WHERE player=? AND slot=?`).bind(player,slot).first();
        return row?{revision:row.revision,backed_up_at:row.backed_up_at??0,snapshot:JSON.parse(row.snapshot),previous_revision:row.previous_revision??0}:{revision:0};
    }
    if (b.restore_previous===true) {
        const write=await db.prepare(`UPDATE saves SET snapshot=(SELECT snapshot FROM previous_saves WHERE player=? AND slot=?),
            revision=revision+1,request_id=NULL,backed_up_at=unixepoch() WHERE player=? AND slot=? AND revision=? AND EXISTS
            (SELECT 1 FROM previous_saves WHERE player=? AND slot=? AND revision=?)`)
            .bind(player,slot,player,slot,b.revision,player,slot,b.previous_revision).run();
        requireValue(write.meta.changes,409,'revision_conflict');
        return {revision:b.revision+1};
    }
    const s=b.snapshot;
    requireValue(integer(b.revision,0,Number.MAX_SAFE_INTEGER) && s?.save_schema===1 && s.aipro_slot===slot &&
        s.state && !Array.isArray(s.state) && typeof s.state==='object' && /^res:\/\/scenes\/.*\.tscn$/.test(s.scene));
    const requestId=b.request_id??null;
    requireValue(requestId===null || (typeof requestId==='string' && /^[a-f0-9]{32}$/.test(requestId)));
    const args=[JSON.stringify(s),requestId,player,slot];
    const write=b.revision===0?
        await db.prepare('INSERT OR IGNORE INTO saves(snapshot,request_id,player,slot,revision,backed_up_at) VALUES(?,?,?,?,1,unixepoch())').bind(...args).run():
        await db.prepare('UPDATE saves SET snapshot=?,request_id=?,backed_up_at=unixepoch(),revision=revision+1 WHERE player=? AND slot=? AND revision=?').bind(...args,b.revision).run();
    if (!write.meta.changes && requestId) {
        const applied=await db.prepare('SELECT revision FROM saves WHERE player=? AND slot=? AND revision=? AND request_id=? AND snapshot=?')
            .bind(player,slot,b.revision+1,requestId,args[0]).first();
        if (applied) return {revision:applied.revision};
    }
    requireValue(write.meta.changes,409,'revision_conflict');
    return {revision:b.revision+1};
}

export async function gameData(req,env,session,parseBody,json) {
    const url=new URL(req.url);
    const kind=url.pathname.slice(5);
    const action=url.searchParams.get('action');
    const read=req.method==='GET';
    try {
        requireValue(session,401,'login_required');
        requireValue(!req.headers.has('Origin') || req.headers.get('Origin')===env.GAME_ORIGIN,403,'wrong_origin');
        const canRead=kind==='saves'||(kind==='league' && ['board','cup'].includes(action))||
            (['daily','challenge'].includes(kind) && ['board','streak'].includes(action));
        requireValue(read?canRead:req.method==='POST' && (!canRead || kind==='saves'),405,'method');
        const db=env.LEAGUE_DB;
        requireValue(db,503,'database_unavailable');
        const b=read?{}:await parseBody(req,kind==='saves'?900000:kind==='daily'?500000:32768).catch(e=>{
            throw new Invalid(e.message==='body_too_large'?413:400,'invalid_body');
        });
        requireValue(b && typeof b==='object' && !Array.isArray(b),400);
        // Separate account storage keys from public leaderboard identifiers.
        const player=(await crypto.subtle.digest('SHA-256',new TextEncoder().encode('aipro-board:'+session.player)));
        const alias=Array.from(new Uint8Array(player).slice(0,12),v=>v.toString(16).padStart(2,'0')).join('');
        if (kind==='saves') return json(await save(db,url.searchParams,b,session.player,read));
        if (kind==='league') return json(await leagueAction(db,action,url.searchParams,b,alias));
        if (kind==='pvp') return json(await pvpRewards(db,b,alias,session.wallet,env,requireValue));
        if (kind==='official') return json(await officialTrial(db,b,alias,requireValue,session.wallet,env));
        if (kind==='gift') return json(await gift(db,b,alias));
        return json(await tower(db,kind,action,url.searchParams,b,alias));
    } catch(e) {
        if (!(e instanceof Invalid)) console.error('Game database request failed',kind,e.message);
        return json({ok:false,error:e instanceof Invalid?e.message:'database_unavailable'},e.status??503);
    }
}
