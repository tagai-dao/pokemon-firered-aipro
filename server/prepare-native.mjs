// Produce a self-contained Studio build. Only the engine and opening PCK are
// fetched before startup; the existing Godot WebRegion hooks mount later packs.
import { mkdtemp, mkdir, readFile, writeFile, readdir, open, rm, cp } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createHash } from 'node:crypto';
import { gzipSync } from 'node:zlib';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { patchMobileAudio } from './mobile-audio-build.mjs';

export function patchNativeEngine(original) {
  const fetchCall = 'return fetch(file).then(function (response)';
  const fileWrite = 'FS.writeFile(path,new Uint8Array(buffer))';
  if (![fetchCall, fileWrite].every(token => original.split(token).length === 2))
    throw Error('Unsupported Godot web template: review native streaming hooks');
  return patchMobileAudio(original)
    .replace(fetchCall, 'return (window.aiproFetchEngine || fetch)(file).then(function (response)')
    .replace(fileWrite, 'if(buffer.pages){window.aiproMountPack(FS,path,buffer);return}FS.writeFile(path,new Uint8Array(buffer),{canOwn:buffer instanceof ArrayBuffer})');
}

export async function prepareNative(source, output) {
  source = resolve(source); output = resolve(output);
  if (source === output) throw Error('Use a separate output directory to preserve the full export');
  try { if ((await readdir(output)).length) throw Error('Output directory must be empty'); }
  catch (error) { if (error.code !== 'ENOENT') throw error; }
  await mkdir(join(output, 'chunks'), {recursive:true});
  const temporary = await mkdtemp(join(tmpdir(), 'aipro-native-packs-'));
  const server = fileURLToPath(new URL('.', import.meta.url));
  try {
    await promisify(execFile)('python3', ['-c',
      'import runpy,sys;from pathlib import Path;runpy.run_path(sys.argv[1])["split"](Path(sys.argv[2]),Path(sys.argv[3]),local=True,native=True)',
      join(server,'split-web-pack.py'), join(source,'index.pck'), temporary], {maxBuffer:4 * 1024 ** 2});
    const unique = new Map();
    async function payload(file, chunkSize = 16 * 1024 ** 2, gzipLevel = 3) {
      const handle = await open(file);
      try {
        const {size} = await handle.stat();
        const parts = [];
        for (let offset = 0; offset < size; offset += chunkSize) {
          const length = Math.min(chunkSize,size-offset), bytes = Buffer.alloc(length);
          if ((await handle.read(bytes,0,length,offset)).bytesRead !== length) throw Error('Incomplete export: '+file);
          const compressed = gzipSync(bytes,{level:gzipLevel});
          const gzip = compressed.length < length * 0.9, data = gzip ? compressed : bytes;
          const sha256 = createHash('sha256').update(data).digest('hex');
          const url = 'chunks/' + sha256 + '.bin';
          if (!unique.has(url)) { await writeFile(join(output,url),data); unique.set(url,data.length); }
          parts.push({url,offset,length,bytes:data.length,gzip,sha256});
        }
        return {size,parts};
      } finally { await handle.close(); }
    }
    const engine = await payload(join(source,'index.wasm'), 8 * 1024 ** 2, 9);
    const packs = {};
    for (const name of (await readdir(temporary)).filter(name => name.endsWith('.pck')).sort()) {
      const key = name.slice(6,-4);
      // Keep the first screen parallel and large shared packs below the
      // Studio file count limit. Region packs keep their existing 16 MiB cap.
      const packChunk = (key === 'boot' ? 6 : key === 'world' ? 12 : 16) * 1024 ** 2;
      const level = key === 'boot' || key === 'world' ? 9 : 6;
      packs[key] = await payload(join(temporary,name), packChunk, level);
    }
    await writeFile(join(output,'index.js'),patchNativeEngine(await readFile(join(source,'index.js'),'utf8')));
    for (const name of ['index.png','index.icon.png','index.apple-touch-icon.png','index.audio.worklet.js','index.audio.position.worklet.js'])
      await cp(join(source,name),join(output,name));
    for (const name of ['native-studio.js','game-loader.js','mobile-pack.js'])
      await cp(join(server,'public',name),join(output,name));
    await cp(join(server,'public/vendor/pako-inflate-1.0.11.js'),join(output,'pako-inflate.js'));
    const dependencies = JSON.parse(await readFile(join(temporary,'native-dependencies.json'),'utf8'));
    for (const [key, requires] of Object.entries(dependencies)) packs[key].requires = requires;
    const regions = Object.fromEntries(Object.entries(packs).filter(([key]) => !['boot','world'].includes(key)));
    const config = `<script>window.aiproNativeStreaming=true;window.aiproBuildPayload=${JSON.stringify([engine,packs.boot,packs.world])};window.aiproRegions=${JSON.stringify(regions)};</script>`;
    let html = await readFile(join(source,'index.html'),'utf8');
    const call = 'engine.startGame({';
    if (html.split(call).length !== 2) throw Error('Unrecognized Godot entry');
    html = html.replace(call,'window.aiproStartGame(engine, GODOT_CONFIG, {');
    if (!html.includes('window.prepareNativeStudioGame().then('))
      html = html.replace('window.aiproStartGame(engine, GODOT_CONFIG, {','window.prepareNativeStudioGame().then(() => window.aiproStartGame(engine, GODOT_CONFIG, {')
        .replace("}).then(() => {\n\t\t\tsetStatusMode('hidden');", "})).then(() => {\n\t\t\tsetStatusMode('hidden');");
    html = html.replace('<script src="native-studio.js"></script>','');
    html = html.replace('</head>',config + '<script src="pako-inflate.js"></script><script src="mobile-pack.js"></script><script src="game-loader.js"></script><script src="native-studio.js"></script></head>');
    html = html.replace("setStatusMode('notice');", "setStatusMode('notice'); window.aiproAddLoadRetry(statusNotice);");
    await writeFile(join(output,'index.html'),html);
    const wire = file => file.parts.reduce((sum,part) => sum+part.bytes,0);
    const version = html.match(/window\.aiproVersion = "([0-9.]+)"/)?.[1];
    const report = {version,initialBytes:wire(engine)+wire(packs.boot),worldBytes:wire(packs.world),totalBytes:[...unique.values()].reduce((sum,n)=>sum+n,0),packs:Object.fromEntries(Object.entries(packs).map(([key,value])=>[key,{rawBytes:value.size,downloadBytes:wire(value)}]))};
    await writeFile(join(output,'streaming-report.json'),JSON.stringify(report,null,2)+'\n');
    const count = unique.size + (await readdir(output)).filter(name=>name!=='chunks').length;
    if (count > 512) throw Error('Streaming build exceeds Studio file limit: '+count);
    console.log(JSON.stringify({initialMiB:report.initialBytes/2**20,worldMiB:report.worldBytes/2**20,totalMiB:report.totalBytes/2**20,files:count}));
    return report;
  } finally { await rm(temporary,{recursive:true,force:true}); }
}
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const [source,output] = process.argv.slice(2);
  if (!source || !output) throw Error('Usage: node server/prepare-native.mjs <full-export> <empty-output>');
  await prepareNative(source,output);
}
