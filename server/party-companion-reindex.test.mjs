import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync, mkdtempSync, writeFileSync, rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {spawnSync} from 'node:child_process';

test('depositing a party member keeps remaining companions aligned with their party slots', () => {
    const source = readFileSync(new URL('../project/scripts/state/game_state.gd', import.meta.url), 'utf8');
    const method = source.match(/^func remove_from_party\(i: int\):[\s\S]*?(?=^func withdraw_from_box\()/m)?.[0];
    assert.ok(method, 'remove_from_party must be present');
    const dir = mkdtempSync(join(tmpdir(), 'companion-reindex-'));
    try {
        writeFileSync(join(dir, 'project.godot'), '[application]\nconfig/name="Companion reindex test"\n');
        writeFileSync(join(dir, 'state.gd'), 'extends RefCounted\nvar party: Array = []\nvar companions: Dictionary = {}\n' + method);
        writeFileSync(join(dir, 'test.gd'), `extends SceneTree
class Companion:
    extends RefCounted
    var follow_slot: int
    func _init(slot: int):
        follow_slot = slot
func _initialize():
    var state = load("res://state.gd").new()
    var first = Companion.new(0)
    var last = Companion.new(2)
    state.party = ["first", "deposited", "last"]
    state.companions = {0: first, 2: last}
    state.remove_from_party(1)
    if state.party != ["first", "last"] or state.companions.get(1) != last or first.follow_slot != 0 or last.follow_slot != 1:
        printerr("FAIL: companion slots after deposit: first=%d last=%d, expected 0 and 1" % [first.follow_slot, last.follow_slot])
        quit(1)
        return
    print("PASS: companion slots follow party reindexing")
    quit(0)
`);
        const result = spawnSync('godot', ['--headless', '--path', dir, '--script', 'res://test.gd'], {encoding:'utf8'});
        assert.equal(result.status, 0, (result.stdout || '') + (result.stderr || '') + (result.error || ''));
    } finally {
        rmSync(dir, {recursive:true, force:true});
    }
});
