import {test} from 'node:test';
import assert from 'node:assert/strict';
import {execFile} from 'node:child_process';
import {cp, mkdir, mkdtemp, rm, writeFile} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {promisify} from 'node:util';
import {pathToFileURL} from 'node:url';

test('hosted build carries shared kits and mobile variants and rejects missing dependencies', async t=>{
    const folder = await mkdtemp(join(tmpdir(), 'aipro-hosted-'));
    t.after(()=>rm(folder,{force:true, recursive:true}));
    for (const name of ['prepare-build.mjs', 'web-engine.mjs', 'mobile-audio-build.mjs'])
        await cp(new URL(name,import.meta.url),join(folder,name));
    const source = join(folder,'export');
    await mkdir(source);
    await mkdir(join(folder,'public'));
    for (const name of ['index.html','index.wasm','index.pck','index.png','index.icon.png',
        'index.apple-touch-icon.png','index.audio.worklet.js','index.audio.position.worklet.js',
        'index-boot.pck','index-world.pck','index-zone-pallet_town.pck',
        'index-kit-coast-qing.pck','index-mobile-kit-coast-qing.pck'])
        await writeFile(join(source,name),name);
    await writeFile(join(source,'index.js'),'/* AIPRO web runtime v4 */');
    const run = () => promisify(execFile)(process.execPath,[join(folder,'prepare-build.mjs'),source,'v0.2.23-test']);
    const dependencies = kit => writeFile(join(source,'native-dependencies.json'),
        JSON.stringify({'zone-pallet_town':[kit]}));
    await assert.rejects(run(),/Unlinked map resources/);
    await dependencies('kit-missing');
    await assert.rejects(run(),/Missing kit-missing/);
    await dependencies('kit-coast-qing');
    await writeFile(join(folder,'build-manifest.mjs'), 'export const builds = {"v0.2.22":{"index.js":{"size":123}}};');
    await run();
    const {builds} = await import(pathToFileURL(join(folder,'build-manifest.mjs')));
    assert.equal(builds['v0.2.22']['index.js'].size,123);
    const files = builds['v0.2.23-test'];
    assert.deepEqual(files['index-zone-pallet_town.pck'].requires,['kit-coast-qing']);
    for (const key of ['index-kit-coast-qing.pck','index-mobile-kit-coast-qing.pck']) {
        assert.equal(files[key].payload[0].length,key.length);
        assert.equal(files[key].parts.length,0);
    }
});
