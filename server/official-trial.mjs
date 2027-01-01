import {shadowAdmission,trialWeek,rewardToken} from './trial-shadow.mjs';

// Version 1 is a fixed rental duel. All randomness, health and turns live on the server.
const event='cerulean-practice-v1';
function incoming(run) {
    return (run.seed + run.turn) % 3 === 0 ? 14 : 5;
}
async function view(db,run) {
    const stamp=await db.prepare('SELECT 1 AS owned FROM trial_rewards WHERE player=? AND event=?')
        .bind(run.player,event).first();
    return {id:run.id,turn:run.turn,hp:run.hp,foe:run.foe,energy:run.energy,outcome:run.outcome,
        incoming:incoming(run),score:run.score,stamp:!!stamp};
}
export async function officialTrial(db,b,player,requireValue,wallet,env) {
    const owned=id=>db.prepare('SELECT * FROM official_runs WHERE id=? AND player=? AND event=?')
        .bind(id,player,event).first();
    if (b.action==='reward_status') {
        const {results}=await db.prepare('SELECT category FROM trial_shadow_weights WHERE week=? AND player=?')
            .bind(trialWeek(),player).all();
        return {phase:'shadow',rewardToken,weights:results.map(row=>row.category)};
    }
    if(b.action==='start' || b.action==='start_shadow') {
        const shadow=b.action==='start_shadow';
        const existing=await db.prepare("SELECT r.*,s.run AS shadow FROM official_runs r LEFT JOIN trial_shadow_runs s ON s.run=r.id WHERE r.player=? AND r.event=? AND r.outcome='active'")
            .bind(player,event).first();
        if (existing) {
            requireValue(!shadow || existing.shadow,409,'finish_current_practice');
            return view(db,existing);
        }
        const admission=shadow ? await shadowAdmission(db,player,wallet,env,requireValue) : null;
        const id=crypto.randomUUID();
        const seed=crypto.getRandomValues(new Uint32Array(1))[0];
        const create=db.prepare(`INSERT OR IGNORE INTO official_runs(id,player,event,rules,seed,opened)
            SELECT ?,?,?,1,?,? WHERE (SELECT count(*) FROM official_runs WHERE player=? AND opened>?)<60`)
            .bind(id,player,event,seed,Date.now(),player,Date.now()-3600000);
        if (admission) {
            const {week,wallet,tokenId,hash}=admission;
            try {
                await db.batch([create,db.prepare(`INSERT INTO trial_shadow_runs(run,week,wallet,token_id,block_hash)
                    SELECT ?,?,?,?,? WHERE EXISTS (SELECT 1 FROM official_runs WHERE id=?)`)
                    .bind(id,week,wallet,tokenId,hash,id)]);
            } catch (error) {
                if (String(error).includes('shadow_binding_conflict')) requireValue(false,409,'shadow_binding_conflict');
                throw error;
            }
        } else await create.run();
        const run=await db.prepare("SELECT r.*,s.run AS shadow FROM official_runs r LEFT JOIN trial_shadow_runs s ON s.run=r.id WHERE r.player=? AND r.event=? AND r.outcome='active'")
            .bind(player,event).first();
        requireValue(run,429,'try_later');
        requireValue(!shadow || run.shadow,409,'finish_current_practice');
        return view(db,run);
    }
    requireValue(typeof b.id==='string' && b.id.length===36,400);
    const run=await owned(b.id);
    requireValue(run,404,'unknown_run');
    if(b.action==='status') return view(db,run);
    requireValue(b.action==='move' && ['strike','guard','burst'].includes(b.move) && Number.isSafeInteger(b.turn));
    if(run.turn===b.turn+1 && run.last_move===b.move) return view(db,run);
    requireValue(run.outcome==='active' && b.turn===run.turn,409,'refresh');
    requireValue(b.move!=='burst' || run.energy===2,422,'charge_first');
    const guard=b.move==='guard';
    const damage=guard?0:b.move==='burst'?18:8;
    const foe=Math.max(0,run.foe-damage);
    const hp=foe===0?run.hp:Math.max(0,run.hp-(guard?1:incoming(run)));
    const turn=run.turn+1;
    const outcome=foe===0?'win':hp===0 || turn>=12?'loss':'active';
    const energy=guard?Math.min(2,run.energy+1):b.move==='burst'?0:run.energy;
    const score=outcome==='win'?100+hp*2-turn:0;
    await db.prepare(`UPDATE official_runs SET hp=?,foe=?,turn=?,energy=?,outcome=?,score=?,last_move=?
        WHERE id=? AND player=? AND turn=? AND outcome='active'`).bind(hp,foe,turn,energy,outcome,score,b.move,run.id,player,run.turn).run();
    const saved=await owned(run.id);
    requireValue(saved.turn===turn && saved.last_move===b.move,409,'refresh');
    return view(db,saved);
}
