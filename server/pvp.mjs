import {expireMatches, matchAction} from './pvp-match.mjs';
import {trialWeek} from './trial-shadow.mjs';

async function seat(db, player, now) {
    // A match started before the free-only rollout can still be resumed.
    return db.prepare(`SELECT match_id FROM pvp_free_seats
        WHERE player=? AND (match_id IS NOT NULL OR joined>?)
        UNION ALL SELECT match_id FROM pvp_seats WHERE player=? AND match_id IS NOT NULL`)
        .bind(player, now - 15000, player).first();
}

export async function pvp(db, command, player, requireValue) {
    const {action, mode} = command;
    if (action === 'input' || action === 'snapshot') return matchAction(db, command, player, requireValue);
    requireValue(['join', 'seat', 'admission'].includes(action), 400, 'invalid_action');
    if (action !== 'seat') {
        // Legacy clients omitted mode when requesting the retired reward division.
        requireValue(mode === 'free', 410, 'division_closed');
    }
    if (action === 'admission') return {rewarded: false};
    const now = Date.now();
    if (action === 'join') await expireMatches(db, now);
    let current = await seat(db, player, now);
    if (!current && action === 'join') {
        await db.prepare(`INSERT INTO pvp_free_seats(player,week,joined) VALUES(?,?,?)
            ON CONFLICT(player) DO NOTHING`).bind(player, trialWeek(), now).run();
        current = await seat(db, player, now);
        requireValue(current, 409, 'retry');
    }
    return {match: current?.match_id ?? null, waiting: !!current && !current.match_id, rewarded: false};
}
