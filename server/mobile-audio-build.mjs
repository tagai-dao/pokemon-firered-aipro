// Inlined into the generated engine: do not capture module scope here.
export function mobileSample(ctx, left, right, frames, rate) {
    const step = frames >= rate * 4 && rate >= 32000 ? 2 : 1;
    const size = Math.ceil(frames / step);
    const buffer = ctx.createBuffer(2, size, rate / step);
    for (const [channel, source] of [left, right].entries()) {
        const out = buffer.getChannelData(channel);
        if (step === 1) out.set(source);
        else for (let i = 0; i < size; i++) {
            const j = i * 2;
            out[i] = (source[j] + source[Math.min(j + 1, frames - 1)]) * 0.5;
        }
    }
    return buffer;
}

export function patchMobileAudio(source) {
    const old = 'const audioBuffer=GodotAudio.ctx.createBuffer(numberOfChannels,framesTotal,sampleRate);audioBuffer.copyToChannel(new Float32Array(subLeft),0,0);audioBuffer.copyToChannel(new Float32Array(subRight),1,0);';
    if (source.split(old).length !== 2) throw Error('Unexpected Godot audio registration template');
    return source.replace(old, () => 'let audioBuffer;if(window.aiproMobileGraphics){audioBuffer=(' + mobileSample.toString() +
        ')(GodotAudio.ctx,subLeft,subRight,framesTotal,sampleRate)}else{' + old.replace('const audioBuffer=', 'audioBuffer=') + '}');
}

// Inlined into the engine. The hosted game runs inside an opaque sandbox:
// storage, BroadcastChannel and access to the parent document are unnecessary.
export function bindGameAudio(ctx) {
    let left = false, blurred = false, suspendedHere = false, closing = false;
    const background = () => left || blurred || document.hidden;
    const events = [];
    function listen(target, type, fn) {
        target.addEventListener(type, fn);
        events.push(() => target.removeEventListener(type, fn));
    }
    function sync() {
        if (ctx.state === 'closed') {
            for (const remove of events.splice(0)) remove();
            return;
        }
        if (background()) {
            if (ctx.state !== 'running' || closing) return;
            suspendedHere = closing = true;
            ctx.suspend().then(() => {
                closing = false;
                if (!background()) sync();
            }, () => { closing = false; });
        } else if (suspendedHere && !closing && ctx.state === 'suspended') {
            suspendedHere = false;
            ctx.resume().catch(() => { suspendedHere = true; });
        }
    }
    listen(ctx, 'statechange', sync);
    listen(document, 'visibilitychange', sync);
    listen(window, 'pagehide', () => { left = true; sync(); });
    listen(window, 'pageshow', () => { left = blurred = false; sync(); });
    listen(window, 'blur', () => { blurred = true; sync(); });
    listen(window, 'focus', () => { blurred = false; sync(); });
    listen(window, 'pointerdown', () => { blurred = false; sync(); });
    sync();
    return background;
}

// Only the single-threaded Web export streams BGM through a main-thread
// callback. Short SFX are native samples and bypass this queue. Keep the
// engine's WASM ring and the threaded SharedArrayBuffer protocol untouched.
export function patchStreamWorklet(source) {
    const marker = '/* AIPRO stream queue v1 */';
    if (source.startsWith(marker)) return source;
    const edits = [
        ['this.output = new RingBuffer(p_data[0], p_data[0].length, false);',
         'this.initialOutput = p_data[0];'],
        ['if (this.output === null) {', [
            'if (this.initialOutput && outputs[0]?.length) {',
            '    const channels = outputs[0].length;',
            '    const initial = this.initialOutput;',
            '    const frames = Math.ceil(sampleRate * 0.35 / 512) * 512;',
            '    const data = new Float32Array(Math.max(initial.length, frames * channels));',
            '    data.set(initial, data.length - initial.length);',
            '    this.output = new RingBuffer(data, data.length, false);',
            '    this.initialOutput = null;',
            '    this.pendingRead = 0;',
            '    this.readBatch = Math.min(initial.length, 512 * channels);',
            '}',
            'if (this.output === null) {',
         ].join('\n')],
        ["this.port.postMessage({ 'cmd': 'read', 'data': chunk });", [
            'this.pendingRead += chunk;',
            'if (this.pendingRead >= this.readBatch) {',
            "    this.port.postMessage({ 'cmd': 'read', 'data': this.pendingRead });",
            '    this.pendingRead = 0;',
            '}',
         ].join('\n')],
        ['GodotProcessor.write_output(output, this.output_buffer);', [
            'if (!this.threads) {',
            '    const low = this.output.data_left() < chunk;',
            '    if (low || this.faded) {',
            '        const end = output[0].length - 1;',
            '        for (let i = 0; i <= end; i++) {',
            '            const t = i / Math.max(1, end);',
            '            const gain = (this.faded ? t : 1) * (low ? 1 - t : 1);',
            '            for (let c = 0; c < output.length; c++) this.output_buffer[i * output.length + c] *= gain;',
            '        }',
            '    }',
            '    this.faded = low;',
            '}',
            'GodotProcessor.write_output(output, this.output_buffer);',
         ].join('\n')],
    ];
    for (const [token, replacement] of edits) {
        if (source.split(token).length !== 2) throw Error('Unexpected Godot stream worklet template: ' + token);
        source = source.replace(token, () => replacement);
    }
    return marker + '\n' + source;
}
