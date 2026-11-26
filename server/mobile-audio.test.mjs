import test from 'node:test';
import assert from 'node:assert/strict';
import {mobileSample} from './mobile-audio-build.mjs';
test('long stereo samples halve PCM storage while retaining duration and stereo; short sounds stay exact', () => {
    const ctx={createBuffer(ch,size,rate){const data=Array.from({length:ch},()=>new Float32Array(size));return {data,rate,size,getChannelData:c=>data[c]};}};
    for(const n of [3,192001]){
        const l=Float32Array.from({length:n},(_,i)=>i%2), r=new Float32Array(n).fill(-0.5);
        const b=mobileSample(ctx,l,r,n,48000);
        assert.equal(b.size,n===3?n:Math.ceil(n/2));
        assert.ok(Math.abs(b.size/b.rate-n/48000)<=1/48000);
        assert.equal(b.data[1][0],-0.5);
        assert.equal(b.data[0][0],n===3?0:0.5);
        assert.equal(b.data[0].at(-1),l.at(-1));
    }
});
