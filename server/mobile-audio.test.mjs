import test from 'node:test';
import assert from 'node:assert/strict';
import {runInNewContext} from 'node:vm';
import {bindGameAudio, mobileSample, patchStreamWorklet} from './mobile-audio-build.mjs';
import {patchWebEngine} from './web-engine.mjs';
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

test('a v6 engine gets one focus gate, including engine-initiated resume', () => {
    const source = '/* AIPRO web runtime v6 */GodotAudio.ctx=ctx;GodotAudio.ctx.resume().catch(()=>{})';
    const upgraded = patchWebEngine(source);
    assert.equal(patchWebEngine(upgraded), upgraded);
    assert.equal(upgraded.match(/function bindGameAudio/g).length,1);
    assert.match(upgraded,/if\(!GodotAudio.aiproBackground\?\.\(\)\)GodotAudio.ctx.resume/);
});

function bind(state = 'running') {
    const window = new EventTarget(), document = new EventTarget(), ctx = new EventTarget();
    document.hidden=false;
    const calls=[];
    const set = value => {ctx.state=value;ctx.dispatchEvent(new Event('statechange'));};
    ctx.state=state;
    ctx.suspend=async()=>{calls.push('suspend');set('suspended');};
    ctx.resume=async()=>{calls.push('resume');set('running');};
    const blocked = runInNewContext('('+bindGameAudio.toString()+')(ctx)',{window,document,ctx});
    return {calls,set,ctx,blocked,event: name=>window.dispatchEvent(new Event(name)),
        hidden: value=>{document.hidden=value;document.dispatchEvent(new Event('visibilitychange'));}};
}

test('hidden and unfocused game audio stays suspended until the visible frame regains focus', async()=>{
    const audio=bind();
    audio.event('blur'); audio.hidden(true);
    await Promise.resolve();
    assert.equal(audio.ctx.state,'suspended');
    audio.hidden(false);
    assert.ok(audio.blocked());
    audio.event('focus');
    assert.deepEqual(audio.calls,['suspend','resume']);
    audio.event('pagehide');audio.event('pageshow');
    await Promise.resolve();
    assert.equal(audio.ctx.state,'running');
    audio.set('closed');audio.event('blur');
    assert.deepEqual(audio.calls,['suspend','resume','suspend','resume']);
});

test('do not auto-start an audio context still waiting on a user gesture',()=>{
    const audio=bind('suspended');
    audio.hidden(true);audio.hidden(false);audio.event('focus');
    assert.deepEqual(audio.calls,[]);
});

test('rapid tab changes resume once, even when suspension has not settled',async()=>{
    const audio=bind();
    audio.event('blur');
    audio.event('focus');
    audio.event('pointerdown');
    await Promise.resolve();
    assert.deepEqual(audio.calls,['suspend','resume']);
    audio.hidden(true);
    await Promise.resolve();
    audio.set('running');
    await Promise.resolve();
    assert.equal(audio.ctx.state,'suspended');
    audio.hidden(false);
    assert.equal(audio.ctx.state,'running');
});

// Minimal engine protocol fixture. Never run a worker supplied by a remote game.
const fixture = [
 'class RingBuffer {constructor(data, size){this.buffer=data;this.size=size} data_left(){return this.size}}',
 'class GodotProcessor {static write_output(output, buffer){output[0].set(buffer)}',
 'start(p_data){this.output = new RingBuffer(p_data[0], p_data[0].length, false);}',
 'process(outputs){if (this.output === null) {return;} const output=outputs[0]; const chunk=output[0].length;',
 'GodotProcessor.write_output(output, this.output_buffer);',
 "this.port.postMessage({ 'cmd': 'read', 'data': chunk });}}",
 'new GodotProcessor()',
].join('\n');

test('non-threaded queue batches acknowledgements and ramps to zero at either edge of a dropout',()=>{
    const patched=patchStreamWorklet(fixture);
    assert.equal(patchStreamWorklet(patched),patched);
    assert.throws(()=>patchStreamWorklet('unknown'),/template/);
    for (const sampleRate of [44100,48000,96000]) {
        const stream=runInNewContext(patched,{sampleRate});
        const reads=[];
        stream.port={postMessage:m=>reads.push(m.data)};
        stream.start([new Float32Array(2048)]);
        function cycle(){
            stream.output_buffer=new Float32Array(128).fill(0.25);
            const out=new Float32Array(128);stream.process([[out]]);return out;
        }
        cycle();
        assert.ok(stream.output.size>=sampleRate*0.35);
        stream.output.size=0;
        const last=cycle();
        assert.equal(last[0],0.25);
        assert.equal(last.at(-1),0);
        stream.output.size=4096;
        const first=cycle();
        assert.equal(first[0],0);assert.equal(first.at(-1),0.25);
        cycle();
        assert.deepEqual(reads,[512]);
    }
});
