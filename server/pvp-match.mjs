// Clients submit controls. The persisted match clock determines movement and hits.
const tickMs = 100;
const reconnectMs = 30_000;
const inputLifetimeMs = 500;

function fighter(x) {
    return {x, y:4, hp:100, dx:0, dy:0, attack:false, seq:0, inputAt:0, last:0, next:0};
}

function parseState(row) {
    return row.state ? JSON.parse(row.state) : {tick:row.started, fighters:[fighter(3), fighter(9)]};
}

function advance(row, now) {
    const game = parseState(row);
    const fighters = game.fighters;
    while (game.tick + tickMs <= now) {
        game.tick += tickMs;
        if (fighters.some(f => game.tick - (f.last || row.started) >= reconnectMs) ||
            game.tick - row.started >= 180_000) {
            return {game, phase:'expired', winner:null};
        }
        if (fighters.some(f => !f.last || game.tick - f.last > 1500)) continue;

        for (const f of fighters) {
            if (game.tick - f.inputAt > inputLifetimeMs) continue;
            f.x = Math.max(0, Math.min(12, f.x + 0.45 * f.dx));
            f.y = Math.max(0, Math.min(8, f.y + 0.45 * f.dy));
        }
        const inRange = Math.hypot(fighters[0].x - fighters[1].x, fighters[0].y - fighters[1].y) <= 4;
        const hits = fighters.map(f => {
            if (!f.attack || game.tick - f.inputAt > inputLifetimeMs || game.tick < f.next) return false;
            f.next = game.tick + 800;
            return inRange;
        });
        fighters.forEach((f,i) => { if (hits[1-i]) f.hp = Math.max(0, f.hp - 20); });
        if (fighters.every(f => !f.hp)) return {game, phase:'draw', winner:null};
        if (fighters.some(f => !f.hp)) return {game, phase:'ko', winner:fighters[0].hp ? row.a : row.b};
    }
    // Inputs can arrive between simulation ticks. Enforce the wall-clock
    // deadline before refreshing last, even if no tick reached it yet.
    if (fighters.some(f => now - (f.last || row.started) >= reconnectMs))
        return {game, phase:'expired', winner:null};
    return {game, phase:'active', winner:null};
}

export async function matchAction(db, command, player, requireValue, now = Date.now()) {
    const id = command.match;
    requireValue(typeof id === 'string' && /^[a-f0-9]{32}$/.test(id), 400, 'invalid_match');
    const input = command.action === 'input';
    if (input) {
        requireValue(Number.isSafeInteger(command.seq) && command.seq > 0 &&
            [-1,0,1].includes(command.dx) && [-1,0,1].includes(command.dy) &&
            typeof command.attack === 'boolean', 400, 'invalid_input');
    }
    for (let retry = 0; retry < 5; retry++) {
        const row = await db.prepare('SELECT * FROM pvp_matches WHERE id=? AND (a=? OR b=?)')
            .bind(id,player,player).first();
        requireValue(row, 404, 'unknown_match');
        const side = player === row.a ? 0 : 1;
        if (row.phase !== 'active') {
            return {match:id, side, rewarded:false, phase:row.phase, won:row.winner === player, game:parseState(row)};
        }
        now = Math.max(now,row.updated);
        const {game,phase,winner} = advance(row,now);
        const f = game.fighters[side];
        if (phase === 'active') {
            f.last = now;
            if (input && command.seq > f.seq) {
                f.seq = command.seq;
                f.inputAt = now;
                const length = Math.max(1,Math.hypot(command.dx,command.dy));
                f.dx = command.dx / length;
                f.dy = command.dy / length;
                f.attack = command.attack;
            }
        }
        const saved = await db.prepare(`UPDATE pvp_matches SET revision=revision+1,state=?,phase=?,winner=?,updated=?
            WHERE id=? AND revision=? AND phase='active'`)
            .bind(JSON.stringify(game),phase,winner,now,id,row.revision).run();
        if (saved.meta.changes) return {match:id, side, rewarded:false, phase, won:winner === player, game};
    }
    requireValue(false,409,'retry');
}

export async function expireMatches(db, now = Date.now()) {
    await db.prepare("UPDATE pvp_matches SET phase='expired',updated=? WHERE phase='active' AND updated<=?")
        .bind(now,now-reconnectMs).run();
    await db.prepare('DELETE FROM pvp_free_seats WHERE match_id IS NULL AND joined<=?').bind(now-15000).run();
    await db.prepare('DELETE FROM pvp_seats WHERE match_id IS NULL AND joined<=?').bind(now-15000).run();
}
