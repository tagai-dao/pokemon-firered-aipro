import test from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readdirSync, readFileSync} from 'node:fs';
import {expireMatches, matchAction} from './pvp-match.mjs';

function fixture() {
    const sqlite = new DatabaseSync(':memory:');
    const migrations = new URL('./migrations/', import.meta.url);
    for (const file of readdirSync(migrations).sort()) sqlite.exec(readFileSync(new URL(file, migrations), 'utf8'));
    const db = {prepare(sql) { return {bind(...args) {
        const statement = sqlite.prepare(sql);
        return {first: () => statement.get(...args), run: () => ({meta: statement.run(...args)})};
    }}; }};
    const started = 100000;
    const insert = sqlite.prepare('INSERT INTO pvp_free_seats(player,week,joined) VALUES(?,?,?)');
    insert.run('a', 1, started);
    insert.run('b', 1, started);
    const row = sqlite.prepare('SELECT * FROM pvp_matches').get();
    return {sqlite, db, row, started};
}

function requireValue(value, status, message) {
    if (!value) throw Object.assign(new Error(message), {status});
}
const input = match => ({action:'input', match, seq:1, dx:1, dy:0, attack:false});
const fighter = x => ({x, y:4, hp:100, dx:0, dy:0, attack:false, seq:0, inputAt:0, last:0, next:0});

test('fresh expired matches return initialized game for snapshot and input', async () => {
    const {sqlite, db, row, started} = fixture();
    assert.equal(row.state, null);
    assert.equal(row.phase, 'active');
    await expireMatches(db, started + 30000);
    const expired = sqlite.prepare('SELECT phase,state FROM pvp_matches WHERE id=?').get(row.id);
    assert.equal(expired.phase, 'expired');
    assert.equal(expired.state, null);
    for (const command of [{action:'snapshot', match:row.id}, input(row.id)]) {
        const view = await matchAction(db, command, 'a', requireValue, started + 30000);
        assert.equal(view.phase, 'expired');
        assert.equal(view.won, false);
        assert.deepEqual(view.game, {tick:started, fighters:[fighter(3), fighter(9)]});
    }
});

test('active state persists through expiry and KO', async () => {
    for (const phase of ['expired', 'ko']) {
        const {sqlite, db, row, started} = fixture();
        await matchAction(db, {action:'snapshot', match:row.id}, 'b', requireValue, started);
        const active = await matchAction(db, input(row.id), 'a', requireValue, started + 100);
        assert.equal(active.phase, 'active');
        const persisted = JSON.parse(sqlite.prepare('SELECT state FROM pvp_matches WHERE id=?').get(row.id).state);
        assert.deepEqual(persisted, active.game);
        if (phase === 'expired') await expireMatches(db, started + 30100);
        else sqlite.prepare("UPDATE pvp_matches SET phase='ko',winner='a' WHERE id=?").run(row.id);
        const view = await matchAction(db, {action:'snapshot', match:row.id}, 'a', requireValue, started + 30100);
        assert.equal(view.phase, phase);
        assert.equal(view.won, phase === 'ko');
        assert.deepEqual(view.game, persisted);
    }
});

test('invalid match, unknown match and invalid input are rejected', async () => {
    const {db, row} = fixture();
    const check = (command, player, status, message) => assert.rejects(
        matchAction(db, command, player, requireValue), error => error.status === status && error.message === message);
    await check({action:'snapshot', match:'bad'}, 'a', 400, 'invalid_match');
    await check({action:'snapshot', match:'f'.repeat(32)}, 'a', 404, 'unknown_match');
    await check({action:'snapshot', match:row.id}, 'c', 404, 'unknown_match');
    for (const bad of [{seq:0}, {dx:2}, {dy:2}, {attack:1}]) {
        await check({...input(row.id), ...bad}, 'a', 400, 'invalid_input');
    }
});

test('heartbeat exactly at the disconnect deadline cannot revive a stale seat between ticks', async()=>{
    const {db,row,started}=fixture();
    const cmd={action:'snapshot', match:row.id};
    const last=started+79;
    await matchAction(db,cmd,'a',requireValue,last);
    await matchAction(db,cmd,'b',requireValue,last);
    assert.equal((await matchAction(db,cmd,'b',requireValue,last+29999)).phase,'active');
    const final=await matchAction(db,cmd,'a',requireValue,last+30000);
    assert.equal(final.phase,'expired');
    assert.equal(final.won,false);
    assert.equal((await matchAction(db,input(row.id),'b',requireValue,last+30001)).phase,'expired');
});

test('reordered inputs do not override newer movement or repeat attacks', async()=>{
    const {db,row,started}=fixture();
    await matchAction(db,{action:'snapshot',match:row.id},'b',requireValue,started);
    await matchAction(db,{...input(row.id),seq:2,dx:-1},'a',requireValue,started+1);
    const late=await matchAction(db,{...input(row.id),attack:true},'a',requireValue,started+101);
    const f=late.game.fighters[0];
    assert.deepEqual([f.seq,f.dx,f.attack,f.inputAt],[2,-1,false,started+1]);
});
