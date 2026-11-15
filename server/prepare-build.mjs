import { cp, mkdir, open, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const [source, version = 'v0.1.0'] = process.argv.slice(2);
if (!source || !/^v[0-9]+\.[0-9]+\.[0-9]+(?:-[a-z0-9-]+)?$/.test(version)) throw Error('Usage: node server/prepare-build.mjs <Godot export directory> [version]');
const here = new URL('.', import.meta.url);
const target = fileURLToPath(new URL('./static/' + version, here));
await mkdir(target, {recursive:true});
await cp(new URL('./public/', here), new URL('./static/public/', here), {recursive:true});
const files = ['index.html','index.js','index.wasm','index.pck','index.png','index.icon.png',
    'index.apple-touch-icon.png','index.audio.worklet.js','index.audio.position.worklet.js'];
const chunkSize = 24 * 1024 * 1024;
const manifest = {};
for (const name of files) {
    const file = await open(join(source,name));
    try {
        const {size} = await file.stat();
        const parts = [];
        for (let offset = 0; offset < size; offset += chunkSize) {
            const length = Math.min(chunkSize,size-offset);
            const bytes = Buffer.alloc(length);
            const {bytesRead} = await file.read(bytes,0,length,offset);
            if (bytesRead !== length) throw Error('Incomplete file: '+name);
            const part = name + (size > chunkSize ? '.' + parts.length.toString().padStart(2,'0') : '');
            await writeFile(join(target,part),bytes);
            parts.push(version+'/'+part);
        }
        manifest[name] = {size,parts};
    } finally { await file.close(); }
}
await writeFile(new URL('./build-manifest.mjs',here), 'export const builds = ' + JSON.stringify({[version]:manifest},null,2) + ';\n');
