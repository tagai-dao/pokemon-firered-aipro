import {patchMobileAudio} from './mobile-audio-build.mjs';
import { access, readdir, cp, mkdir, open, readFile, writeFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { gzipSync } from 'node:zlib';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const [source, version = 'v0.1.1-web-touch'] = process.argv.slice(2);
if (!source || !/^v[0-9]+\.[0-9]+\.[0-9]+(?:-[a-z0-9-]+)?$/.test(version)) throw Error('Usage: node server/prepare-build.mjs <Godot export directory> [version]');
const here = new URL('.', import.meta.url);
const target = fileURLToPath(new URL('./static/' + version, here));
await mkdir(target, {recursive:true});
await cp(new URL('./public/', here), new URL('./static/public/', here), {recursive:true});
const files = ['index.html','index.js','index.wasm','index.pck','index.png','index.icon.png',
    'index.apple-touch-icon.png','index.audio.worklet.js','index.audio.position.worklet.js'];
const stageFiles = ['index-boot.pck', 'index-world.pck'];
const staged = await Promise.all(stageFiles.map(name => access(join(source, name)).then(() => true, () => false)));
if (staged.some(Boolean) && !staged.every(Boolean)) throw Error('Both staged PCK files are required');
if (staged[0]) {
    stageFiles.push(...(await readdir(source)).filter(name => /^index-(?:mobile-(?:boot|world)|(?:mobile-)?(?:zone|town|music|dex|actor|portrait)-[a-z0-9_]+)\.pck$/.test(name)));
    files.push(...stageFiles);
}
const chunkSize = 24 * 1024 * 1024;
const manifest = {};
const payloadSize = 1024 * 1024;
const payloadRoot = fileURLToPath(new URL('./static/payload/', here));
const payloadTarget = join(payloadRoot, 'sha256');

await mkdir(payloadTarget, {recursive: true});
await writeFile(join(payloadRoot, '..', '_headers'), '/payload/*\n  Cache-Control: public, max-age=31536000, immutable, no-transform\n');
for (const name of files) {
    if (name === 'index.js') {
        const original = await readFile(join(source, name), 'utf8');
        const fetchCall = 'return fetch(file).then(function (response)';
        const fileWrite = 'FS.writeFile(path,new Uint8Array(buffer))';
        // Each voice has its own source node. The decoded PCM can be shared
        // across simultaneous voices, including a new source created on resume.
        const sampleBuffer = 'getAudioBuffer(){return this._duplicateAudioBuffer()}';
        const audioInit = 'GodotAudio.ctx=ctx;';
        const audioResume = 'GodotAudio.ctx.resume()';
        const screenScale = 'GodotDisplayScreen.hidpi?window.devicePixelRatio||1:1';
        const viewportSize = 'width=Math.floor(window.innerWidth*scale);height=Math.floor(window.innerHeight*scale)';
        if (![viewportSize, fetchCall, fileWrite, sampleBuffer, audioInit, audioResume, screenScale].every(token => original.includes(token))) {
            throw Error('Unsupported Godot web template: review the loader hooks');
        }
        const script = patchMobileAudio(original)
            .replace(fetchCall, 'return (window.aiproFetchEngine || fetch)(file).then(function (response)')
            .replace(sampleBuffer, 'getAudioBuffer(){return this._audioBuffer}')
            .replace(audioInit, audioInit + 'window.aiproBindAudio?.(ctx);')
            .replace(audioResume, audioResume + '.catch(()=>{})')
            .replace(viewportSize, 'const area=window.aiproCanvasArea;width=Math.floor((area?.width??window.innerWidth)*scale);height=Math.floor((area?.height??window.innerHeight)*scale)')
            .replace(screenScale, 'GodotDisplayScreen.hidpi?(window.aiproDisplayScale?.()??(window.devicePixelRatio||1)):1')
            .replace(fileWrite, 'if(buffer.pages){window.aiproMountPack(FS,path,buffer);return}FS.writeFile(path,new Uint8Array(buffer),{canOwn:(path==="index.pck"||path.startsWith("index-")&&path.endsWith(".pck"))&&buffer instanceof ArrayBuffer})');
        await writeFile(join(target, name), script);
        manifest[name] = {size: Buffer.byteLength(script), parts: [version + '/' + name]};
        continue;
    }
    const file = await open(join(source,name));
    try {
        const {size} = await file.stat();
        const parts = [];
        for (let offset = 0; !stageFiles.includes(name) && offset < size; offset += chunkSize) {
            const length = Math.min(chunkSize,size-offset);
            const bytes = Buffer.alloc(length);
            const {bytesRead} = await file.read(bytes,0,length,offset);
            if (bytesRead !== length) throw Error('Incomplete file: '+name);
            const part = name + (size > chunkSize ? '.' + parts.length.toString().padStart(2,'0') : '');
            await writeFile(join(target,part),bytes);
            parts.push(version+'/'+part);
        }
        manifest[name] = {size,parts};
        if (name === 'index.wasm' || stageFiles.includes(name) || (!staged[0] && name === 'index.pck')) {
            const payload = [];
            for (let offset = 0; offset < size; offset += payloadSize) {
                const length = Math.min(payloadSize, size - offset);
                const bytes = Buffer.alloc(length);
                if ((await file.read(bytes, 0, length, offset)).bytesRead !== length) {
                    throw Error('Incomplete file: ' + name);
                }
                const compressed = gzipSync(bytes, {level: 3});
                const gzip = compressed.length < bytes.length * 0.90;
                const data = gzip ? compressed : bytes;
                const sha256 = createHash('sha256').update(data).digest('hex');
                const part = sha256 + '.bin';
                await writeFile(join(payloadTarget, part), data);
                payload.push({url: '/payload/sha256/' + part, offset, length, bytes: data.length, gzip, sha256});
            }
            manifest[name].payload = payload;
            if (['index.wasm','index-boot.pck','index-world.pck','index-mobile-boot.pck','index-mobile-world.pck'].includes(name)) {
                const bundles = [];
                for (let first = 0; first < payload.length; first += 6) {
                    const parts = payload.slice(first, first + 6);
                    if (parts.length < 2) continue;
                    const data = Buffer.concat(await Promise.all(parts.map(p => readFile(join(payloadTarget, p.sha256 + '.bin')))));
                    const hash = createHash('sha256').update(data).digest('hex');
                    await writeFile(join(payloadTarget, hash + '.bin'), data);
                    bundles.push({url:'/payload/sha256/' + hash + '.bin', first, count:parts.length});
                }
                manifest[name].bundles = bundles;
            }
            // Read compatible four-MiB entries left by the previous release locally.
            const legacy = [];
            if (['index.wasm','index-boot.pck','index-world.pck'].includes(name)) {
                for (let offset = 0; offset < size; offset += 4 * payloadSize) {
                    const length = Math.min(size - offset, 4 * payloadSize);
                    const raw = Buffer.alloc(length);
                    if ((await file.read(raw, 0, length, offset)).bytesRead !== length) throw Error('Incomplete legacy group');
                    const compressed = gzipSync(raw, {level: 3});
                    const gzip = compressed.length < length * 0.9;
                    const data = gzip ? compressed : raw;
                    const sha256 = createHash('sha256').update(data).digest('hex');
                    const url = '/payload/v0.1.0-web-recovery/' + name + '.' + sha256 + '.bin';
                    legacy.push({url, offset, length, bytes:data.length, gzip, sha256});
                }
            }
            manifest[name].legacy = legacy;
        }
    } finally { await file.close(); }
}
await writeFile(new URL('./build-manifest.mjs',here), 'export const builds = ' + JSON.stringify({[version]:manifest},null,2) + ';\n');
