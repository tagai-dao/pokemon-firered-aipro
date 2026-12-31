import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {gzipSync, gunzipSync} from 'node:zlib';
import vm from 'node:vm';

test('two mounted mobile packs support interleaved seeks, short reads and page eviction', async () => {
    let inflations = 0;
    const window = {pako:{ungzip(data) { inflations++; return gunzipSync(data); }}};
    vm.runInNewContext(await readFile(new URL('./public/mobile-pack.js', import.meta.url),'utf8'), {window});
    const mounts = [];
    const fs = {create() { const node = {stream_ops:{}}; mounts.push(node); return node; }};
    const data = [3, 17].map(seed => Buffer.from(Array.from({length:501}, (_,i) => (i * seed) % 256)));
    for (const source of data) {
        const pages = [];
        for (let i=0; i<source.length; i+=64) {
            const part = source.subarray(i, i+64);
            const gzip = i % 192 !== 0;
            pages.push({length:part.length, gzip, bytes:gzip ? gzipSync(part) : part});
        }
        window.aiproMountPack(fs,'test.pck',{size:source.length,pages});
    }
    for (const length of [2,121,501,8]) {
        for (const start of [63,495,128,0,510]) {
            for (const [i,node] of mounts.entries()) {
                const target = Buffer.alloc(length+4,55);
                const count = node.stream_ops.read({node},target,2,length,start);
                const expected = data[i].subarray(start,start+length);
                assert.equal(count,expected.length);
                assert.deepEqual(target.subarray(2,2+count),expected);
                assert.equal(target[2+count],55);
            }
        }
    }
    assert.ok(inflations > 10);
});

test('mmap beyond the end of a mounted pack passes an empty view to MEMFS', async () => {
    const window = {};
    vm.runInNewContext(await readFile(new URL('./public/mobile-pack.js', import.meta.url),'utf8'), {window});
    let node;
    let mapped;
    const fs = {
        create() { return node = {stream_ops:{}}; },
        filesystems:{MEMFS:{stream_ops:{mmap(stream, length, position) {
            mapped = Array.from(stream.node.contents);
            assert.equal(length, 4);
            assert.equal(position, 0);
            return {ptr:123, allocated:true};
        }}}},
    };
    window.aiproMountPack(fs, 'test.pck', {size:3, pages:[{length:3, bytes:Buffer.from([1, 2, 3])}]});
    const original = node.contents;
    assert.deepEqual(node.stream_ops.mmap({node}, 4, 5, 0, 0), {ptr:123, allocated:true});
    assert.deepEqual(mapped, []);
    assert.equal(node.contents, original);
});
