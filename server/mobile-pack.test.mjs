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

test('retry replaces a rejected read-only pack without leaking memory or stale pages', async()=>{
    const window={pako:{ungzip:gunzipSync}};
    vm.runInNewContext(await readFile(new URL('./public/mobile-pack.js',import.meta.url),'utf8'),{window});
    let node;
    const fs={
        analyzePath:()=>({object:node}),
        create(){assert.ok(!node); return node={stream_ops:{}};},
        unlink(){node=null;},
    };
    for(const byte of [3,9]){
        const data=Buffer.alloc(32,byte), bytes=gzipSync(data);
        window.aiproMountPack(fs,'area.pck',{size:data.length,pages:[{length:data.length,gzip:true,bytes}]});
        assert.deepEqual(Buffer.from(node.contents.subarray()),data);
        assert.equal(window.aiproPackMemory().mountedPageBytes,bytes.length);
        assert.equal(window.aiproPackMemory().decodedCacheBytes,data.length);
    }
});

test('variable page sizes support seeks, cross-page reads and mmap without stalling', async () => {
    const window = {pako:{ungzip:gunzipSync}};
    const source = Buffer.from('0123456789');
    const target = Buffer.alloc(source.length + 2);
    const scope = vm.createContext({window, target});
    vm.runInContext(await readFile(new URL('./public/mobile-pack.js', import.meta.url), 'utf8'), scope);
    const fs = {
        create() { return scope.node = {stream_ops:{}}; },
        filesystems:{MEMFS:{stream_ops:{mmap({node}) { return Buffer.from(node.contents); }}}},
    };
    for (const lengths of [[4,2,4], [2,4,4], [2,2,6], [1,1,3,1,4]]) {
        let offset = 0;
        const pages = lengths.map((length, i) => {
            const part = source.subarray(offset, offset + length);
            offset += length;
            const gzip = i % 2 === 1;
            return {length, gzip, bytes:gzip ? gzipSync(part) : part};
        });
        window.aiproMountPack(fs, 'area.pck', {pages, size:source.length});
        // A regression in the page cursor must fail the test instead of hanging the suite.
        vm.runInContext('node.stream_ops.read({}, target, 1, 10, 0)', scope, {timeout:1000});
        assert.deepEqual(target.subarray(1, -1), source);
        const node = scope.node;
        for (let start = source.length + 1; start >= 0; start--) {
            target.fill(255);
            const count = node.stream_ops.read({node}, target, 1, 6, start);
            const expected = source.subarray(start, start + 6);
            assert.equal(count, expected.length);
            assert.deepEqual(target.subarray(1, count + 1), expected);
            assert.equal(target[count + 1], 255);
            assert.deepEqual(node.stream_ops.mmap({node}, 6, start, 0, 0), expected);
        }
    }
});

test('an invalid replacement page table leaves the working mount and cache intact', async () => {
    const window = {pako:{ungzip:gunzipSync}};
    vm.runInNewContext(await readFile(new URL('./public/mobile-pack.js', import.meta.url), 'utf8'), {window});
    let node;
    const fs = {
        analyzePath:() => ({object:node}),
        create() { return node = {stream_ops:{}}; },
        unlink() { assert.fail('removed the valid file'); },
    };
    const bytes = Buffer.from('pack');
    const page = {length:4, gzip:true, bytes:gzipSync(bytes)};
    window.aiproMountPack(fs, 'area.pck', {size:4, pages:[page]});
    assert.deepEqual(Buffer.from(node.contents.subarray()), bytes);
    const memory = window.aiproPackMemory();
    for (const file of [
        {size:0, pages:[]}, {size:4, pages:[page, {length:0, bytes}]},
        {size:5, pages:[page]}, {size:3, pages:[page]}, {size:4, pages:[undefined]},
        {size:3, pages:[{length:3, bytes}]}, {size:4, pages:[{length:4, gzip:true}]},
    ]) {
        assert.throws(() => window.aiproMountPack(fs, 'area.pck', file), /mobile pack/);
        assert.deepEqual(window.aiproPackMemory(), memory);
        assert.deepEqual(Buffer.from(node.contents.subarray()), bytes);
    }
});
