import {rewardToken,trialWeek} from './trial-shadow.mjs';

// Each funded period is independent; integer dust stays in the pool.
export function allocate(budget,entries) {
    if (!/^(0|[1-9][0-9]*)$/.test(budget)) throw Error('invalid_budget');
    const amount=BigInt(budget);
    const total=entries.reduce((sum,e)=>{
        if (!Number.isSafeInteger(e.weight) || e.weight<1 || e.weight>10) throw Error('invalid_weight');
        return sum+e.weight;
    },0);
    const rows=entries.map(e=>({...e,units:String(amount*BigInt(e.weight)/BigInt(total))}));
    return {total,rows,remainder:String(rows.reduce((left,e)=>left-BigInt(e.units),amount))};
}

export async function settleClosedWeek(db,pool,week=trialWeek()) {
    // The reference Dark Forest pool is bound to its own world. Only an
    // explicitly approved, distinct tournament pool may fund allocations.
    if (!/^0x[0-9a-f]{40}$/.test(pool??'') || pool==='0x375ded0c49aeb8ddd3e9db6a4b5c84a0add93c9f') return;
    const budget=await db.prepare(`SELECT b.* FROM pvp_budgets b LEFT JOIN pvp_settlements s USING(week)
        WHERE s.week IS NULL AND b.week<? AND b.token=? AND b.pool=? ORDER BY b.week LIMIT 1`).bind(week,rewardToken,pool).first();
    if (!budget) return;
    const {results}=await db.prepare(`SELECT w.player,e.wallet,w.weight FROM pvp_weekly_weights w
        JOIN pvp_entries e USING(week,player) WHERE w.week=? ORDER BY e.wallet`).bind(budget.week).all();
    const result=allocate(budget.units,results);
    const start=db.prepare(`INSERT OR IGNORE INTO pvp_settlements(week,token,source_ref,total_weight,remainder)
        VALUES(?,?,?,?,?)`).bind(budget.week,rewardToken,budget.source_ref,result.total,result.remainder);
    const writes=result.rows.map(r=>db.prepare(`INSERT OR IGNORE INTO pvp_allocations(week,player,wallet,units,weight)
        VALUES(?,?,?,?,?)`).bind(budget.week,r.player,r.wallet,r.units,r.weight));
    await db.batch([start,...writes]);
}
