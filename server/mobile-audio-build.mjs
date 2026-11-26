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
