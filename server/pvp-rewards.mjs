import {shadowAdmission,trialWeek,rewardToken} from './trial-shadow.mjs';
import {matchAction,expireMatches} from './pvp-match.mjs';

async function currentSeat(db,player) {
    return db.prepare(`SELECT joined,match_id,1 AS rewarded FROM pvp_seats WHERE player=?
        UNION ALL SELECT joined,match_id,0 FROM pvp_free_seats WHERE player=?`).bind(player,player).first();
}

export async function pvpRewards(db,b,player,wallet,env,requireValue) {
    const week=trialWeek();
    if (b.action==='status') {
        const entry=await db.prepare('SELECT weight,matches FROM pvp_weekly_weights WHERE week=? AND player=?')
            .bind(week,player).first();
        const total=await db.prepare('SELECT coalesce(sum(weight),0) AS weight FROM pvp_weekly_weights WHERE week=?')
            .bind(week).first();
        const last=await db.prepare(`SELECT week,units,weight,token,source_ref FROM pvp_allocations
            JOIN pvp_settlements USING(week) WHERE player=? ORDER BY week DESC LIMIT 1`).bind(player).first();
        return {week,rewardToken,funded:!!env.PVP_REWARD_POOL && !!(await db.prepare('SELECT 1 FROM pvp_budgets WHERE week=? AND token=? AND pool=?').bind(week,rewardToken,env.PVP_REWARD_POOL.toLowerCase()).first()),weight:entry?.weight??0,matches:entry?.matches??0,totalWeight:total.weight,
            lastAllocation:last??null};
    }
    if (['input','snapshot'].includes(b.action)) return matchAction(db,b,player,requireValue);
    requireValue(['admission','join','seat'].includes(b.action),400,'invalid_action');
    const mode=b.mode??'reward'; // Older clients exclusively played the NFT division.
    requireValue(['free','reward'].includes(mode),400,'invalid_division');
    const existing=await currentSeat(db,player);
    if (existing && (existing.match_id || Date.now()-existing.joined<15000)) {
        requireValue(b.action==='seat' || !!existing.rewarded===(mode==='reward'),409,'other_division_active');
        if (b.action!=='admission')
            return {match:existing.match_id,waiting:!existing.match_id,rewarded:!!existing.rewarded};
    }
    if (b.action!=='admission') {
        if (b.action==='seat') return {waiting:false,match:null};
        await expireMatches(db);
    }
    if (mode==='reward') {
        const admission=await shadowAdmission(db,player,wallet,env,requireValue,'pvp');
        await db.prepare(`INSERT INTO pvp_entries(week,player,wallet,token_id,block_hash) VALUES(?,?,?,?,?)
            ON CONFLICT DO NOTHING`).bind(admission.week,player,admission.wallet,admission.tokenId,admission.hash).run();
        const bound=await db.prepare('SELECT 1 FROM pvp_entries WHERE week=? AND player=? AND wallet=? AND token_id=?')
            .bind(week,player,admission.wallet,admission.tokenId).first();
        requireValue(bound,409,'wallet_or_nft_already_bound');
    }
    if (b.action==='admission') return {week,eligible:mode==='reward',rewarded:mode==='reward'};
    const seats=mode==='free'?'pvp_free_seats':'pvp_seats';
    try {
        await db.prepare(`INSERT INTO ${seats}(player,week,joined) VALUES(?,?,?) ON CONFLICT(player) DO NOTHING`)
            .bind(player,week,Date.now()).run();
    } catch(error) {
        if (String(error).includes('reward_limit')) requireValue(false,429,'reward_limit');
        if (!String(error).includes('already_seated')) throw error;
    }
    const seat=await currentSeat(db,player);
    requireValue(seat,409,'retry');
    requireValue(!!seat.rewarded===(mode==='reward'),409,'other_division_active');
    return {match:seat.match_id,waiting:!seat.match_id,rewarded:!!seat.rewarded};
}
