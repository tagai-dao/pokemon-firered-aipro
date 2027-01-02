// The standalone page, Studio and the Worker must all use the same Godot
// memory, audio and display hooks. The two packagers may receive an engine
// that was already patched at export time.
import {readFile, writeFile} from 'node:fs/promises';
import {resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {patchMobileAudio, bindGameAudio, patchStreamWorklet} from './mobile-audio-build.mjs';

// Godot releases action overrides on blur, but its physical-key state can
// survive a lost keyup. Replay the missing releases through the same canvas
// binding, including remapped keys. Never capture text fields on the page.
export function bindCanvasKeys() {
    const canvas = document.getElementById('canvas');
    if (!canvas) return;
    const held = new Map();
    canvas.addEventListener('keydown', event => {
        if (!event.isComposing && event.code)
            held.set(event.code, {code:event.code, key:event.key, location:event.location});
    }, true);
    canvas.addEventListener('keyup', event => held.delete(event.code), true);
    function release() {
        const missed = [...held.values()];
        held.clear();
        for (const key of missed)
            canvas.dispatchEvent(new KeyboardEvent('keyup', {...key, cancelable:true, bubbles:true}));
    }
    canvas.addEventListener('blur', release);
    window.addEventListener('blur', release);
    window.addEventListener('pagehide', release);
    document.addEventListener('visibilitychange', () => { if (document.hidden) release(); });
}

// The single-PCK export has no game-loader.js. Leave the loader's safe-area
// and viewport handling in charge when it is present.
export function standaloneDisplay() {
    // Settings calls this once after Godot has opened its own context. No
    // extra GPU context is created, and the renderer name stays local.
    window.aiproSoftwareRendering = () => {
        try {
            const gl = document.getElementById('canvas')?.getContext('webgl2');
            const info = gl?.getExtension('WEBGL_debug_renderer_info');
            if (!info || !/SwiftShader|llvmpipe|softpipe|Software Rasterizer|Microsoft Basic Render Driver/i.test(
                gl.getParameter(info.UNMASKED_RENDERER_WEBGL))) return false;
        } catch {
            // Browsers can withhold this extension or block the query.
            return false;
        }
        const hint = document.createElement('div');
        hint.id = 'aipro-software-rendering';
        hint.setAttribute('role', 'status');
        hint.style.cssText = 'position:fixed;top:14px;left:50%;transform:translateX(-50%);width:max-content;max-width:86%;padding:10px 16px;border-radius:8px;background:#19172fee;color:white;font:15px/1.5 system-ui;z-index:12;pointer-events:none';
        hint.textContent = (navigator.language || '').startsWith('zh')
            ? '浏览器正在用软件渲染，游戏可能很慢。请检查浏览器的硬件加速设置。'
            : 'Software rendering can slow the game down. Check hardware acceleration in your browser settings.';
        document.body.append(hint);
        setTimeout(() => hint.remove(), 18000);
        return true;
    };
    // The complete local PCK has no staged loader to handle WebGL loss.
    // Keep the current page until the player explicitly chooses to reload.
    if (!window.aiproStartGame) {
        const canvas = document.getElementById?.('canvas');
        canvas?.addEventListener('webglcontextlost', event => {
            event.preventDefault();
            if (document.getElementById('aipro-context-recovery')) return;
            const zh = (navigator.language || '').startsWith('zh');
            const panel = document.createElement('div');
            panel.id = 'aipro-context-recovery';
            panel.setAttribute('role', 'alert');
            panel.style.cssText = 'position:fixed;inset:0;z-index:20;display:grid;place-content:center;gap:16px;text-align:center;padding:24px;background:#19172f;color:white;font:16px system-ui';
            const reload = document.createElement('button');
            reload.type = 'button';
            reload.textContent = zh ? '重新加载' : 'Reload';
            reload.onclick = () => location.reload();
            panel.append(zh ? '画面已中断，重新加载后未保存的进度可能丢失。' :
                'Display interrupted. Reloading may lose unsaved progress.', reload);
            document.body.append(panel);
        }, {once:true});
    }
    if (window.aiproDisplayScale) return;
    const apple = /iP(hone|od|ad)/.test(navigator.userAgent) ||
        (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
    if (apple || /Android/i.test(navigator.userAgent)) {
        window.aiproMobileGraphics = true;
        window.aiproCompactScene = () => apple || document.wasDiscarded === true;
        window.aiproDisplayScale = () => Math.min(devicePixelRatio || 1, 3,
            Math.sqrt(1280 * 720 / Math.max(1, innerWidth * innerHeight)));
    }
}

// macOS Gecko spends seconds enumerating uniforms per material with 32
// lights. Keep nearby lights and leave resolution and MSAA at desktop defaults.
export function prepareRenderer(fs) {
    const ua = navigator.userAgent;
    if (!/Macintosh/.test(ua) || !/Firefox\//.test(ua) || navigator.maxTouchPoints > 1) return;
    fs.writeFile('/override.cfg', '[aipro]\ncompact_web=true\n[rendering]\nlimits/opengl/max_renderable_lights.web=8\n');
}

// IDBFS can wait for a different tab to release an older database. This
// initial sync owns the user's saves. Never race it with an empty filesystem.
export function readLocalSaves(fs, ready) {
    let panel;
    const timer = setTimeout(() => {
        const zh = (navigator.language || '').startsWith('zh');
        panel = document.createElement('div');
        panel.id = 'aipro-save-recovery';
        panel.setAttribute('role', 'status');
        panel.style.cssText = 'position:fixed;inset:0;z-index:20;display:grid;place-content:center;justify-items:center;gap:16px;padding:24px;text-align:center;background:#19172f;color:white;font:16px/1.6 system-ui';
        const reload = document.createElement('button');
        reload.type = 'button';
        reload.textContent = zh ? '重新加载' : 'Reload';
        reload.style.cssText = 'padding:12px 24px;font:inherit;cursor:pointer';
        reload.onclick = () => location.reload();
        panel.append(zh ? '正在等待读取本机存档。请先保存并关闭其他游戏标签页。这里会自动继续，也可以重新加载。' :
            'Waiting for local saves. Save and close any other game tabs. This page will continue automatically, or you can reload.', reload);
        document.body.append(panel);
    }, 12000);
    function clear() {
        clearTimeout(timer);
        panel?.remove();
    }
    try {
        fs.syncfs(true, error => {
            clear();
            ready(error);
        });
    } catch (error) {
        clear();
        throw error;
    }
}

// The engine gives each WebGL resource a new global number and fills the
// gaps in every handle table with nulls. Deleting the object alone leaves
// all those array slots behind as maps come and go. A retired number can
// be used again in the same table. Leave program/shader IDs (deferred
// deletion), uniform locations, and context handles under engine control.
function releaseName(table, id) {
    if (!(id > 0) || !table[id]) return;
    table[id] = null;
    (table.releasedNames ??= []).push(id);
}

function patchHooks(source, edits) {
    for (const [needle, replacement] of edits) {
        if (source.split(needle).length !== 2)
            throw Error('Unsupported Godot web template. Check hook ' + needle);
        source = source.replace(needle, replacement);
    }
    return source;
}

// The macOS GL driver enumerates every struct member of every light when
// Firefox links a program. Keep the exact std140 bytes but expose 16-byte
// rows and read only the individual fields that the shader actually uses.
export function packSceneLights(source) {
    if (!source.includes('struct LightData {') || !source.includes('uniform OmniLightData {')) return source;
    const layouts = {
        LightData: 'vec3 float vec3 float vec3 float float float float float vec3 uint vec4 vec4',
        DirectionalLightData: 'vec3 float vec3 float uint float float uint',
        PositionalShadowData: 'mat4 vec3 float vec3 float',
        DirectionalShadowData: 'vec3 float vec4 vec4 mat4 mat4 mat4 mat4 float float vec2',
    };
    // Only these known layouts have no implicit padding between fields.
    const structs = new Map();
    for (const [type, layout] of Object.entries(layouts)) {
        const definition = source.split('struct ' + type + ' {')[1]?.split('};')[0];
        if (!definition) return source;
        const fields = new Map();
        let offset = 0;
        for (const line of definition.replace(/\/\/[^\n]*/g, '').split(';')) {
            if (!line.trim()) continue;
            const field = line.trim().match(/^(?:(?:highp|mediump|lowp)\s+)?(float|uint|vec[234]|mat4)\s+(\w+)$/);
            if (!field) return source;
            const [, kind, name] = field;
            const width = kind === 'mat4' ? 16 : Number(kind.at(-1)) || 1;
            fields.set(name, {kind, width, offset});
            offset += width;
        }
        if ([...fields.values()].map(f => f.kind).join(' ') !== layout) return source;
        structs.set(type, {fields, stride: offset / 4});
    }
    const arrays = new Map();
    const block = /layout\(std140\) uniform (OmniLightData|SpotLightData|AreaLightData|DirectionalLights|PositionalShadows|DirectionalShadows) \{[^\n]*\n\s*(\w+) (\w+)\[(MAX_\w+)\];\s*\};/g;
    let result = source.replace(block, (original, binding, type, name, count) => {
        const spec = structs.get(type);
        if (!spec) return original;
        arrays.set(name, spec);
        return 'layout(std140) uniform ' + binding + ' { highp uvec4 ' + name + '_rows[' + count + '*' + spec.stride + ']; };';
    });
    if (arrays.size !== 6) return source;
    const access = /\b((?:omni|spot|area|directional)_lights|(?:directional|positional)_shadows)\[(\w+)\]\.(\w+)/g;
    result = result.replace(access, (original, array, index, member) => {
        const spec = arrays.get(array);
        const field = spec?.fields.get(member);
        if (!field) return original;
        const {offset, width, kind} = field;
        const row = i => array + '_rows[int(' + index + ')*' + spec.stride + '+' + (Math.floor(offset/4)+i) + ']';
        if (kind === 'mat4') return 'mat4(' + [0,1,2,3].map(i => 'uintBitsToFloat(' + row(i) + ')').join(',') + ')';
        const value = row(0) + '.' + 'xyzw'.slice(offset % 4, offset % 4 + width);
        return kind === 'uint' ? value : 'uintBitsToFloat(' + value + ')';
    });
    for (const name of arrays.keys()) {
        if (new RegExp('\\b' + name + '\\s*\\[').test(result)) return source;
    }
    return result;
}

// isEnabled reads the same SCISSOR_TEST flag without a synchronous
// getParameter round trip on every desktop frame. Keep mobile blits intact.
function desktopHooks(source) {
    return patchHooks(source, [
        ['var prevScissorTest=gl.getParameter(3089)',
            'var prevScissorTest=window.aiproMobileGraphics?gl.getParameter(3089):gl.isEnabled(3089)'],
        ['GLctx.shaderSource(GL.shaders[shader],source)',
            'if(!window.aiproMobileGraphics && /Macintosh/.test(navigator.userAgent) && /Firefox\\//.test(navigator.userAgent) && !(navigator.maxTouchPoints>1))' +
            'source=(' + packSceneLights.toString() + ')(source);GLctx.shaderSource(GL.shaders[shader],source)'],
    ]);
}

const previous = '/* AIPRO web runtime v3 */';
const reused = '/* AIPRO web runtime v4 */';
const desktopQuality = '/* AIPRO web runtime v5 */';
const marker = '/* AIPRO web runtime v6 */';
const audioMarker = '/* AIPRO web runtime v7 */';

// Previously patched exports carry their own copy of prepareRenderer.
function upgradeRenderer(source) {
    return source.replace(/function prepareRenderer\(fs\) \{[^{}]*\}/, () => prepareRenderer.toString());
}
export function patchWebEngine(original) {
    if (original.startsWith(audioMarker)) return original;
    const v6 = previousHooks(original).slice(marker.length);
    if (!v6.includes('GodotAudio.ctx=ctx;')) return audioMarker + v6;
    return audioMarker + patchHooks(v6, [
        ['GodotAudio.ctx=ctx;', 'GodotAudio.ctx=ctx;GodotAudio.aiproBackground=(' + bindGameAudio.toString() + ')(ctx);'],
        ['GodotAudio.ctx.resume().catch(()=>{})', 'if(!GodotAudio.aiproBackground?.())GodotAudio.ctx.resume().catch(()=>{})'],
    ]);
}
function previousHooks(original) {
    if (original.startsWith(marker)) return original;
    if (original.startsWith(desktopQuality)) return marker + desktopHooks(original.slice(desktopQuality.length));
    if (original.startsWith(reused)) return marker + desktopHooks(upgradeRenderer(original.slice(reused.length)));
    const tables = ['buffers', 'framebuffers', 'renderbuffers', 'textures', 'queries', 'vaos', 'syncs'];
    const graphics = patchHooks(original, [
        ['getNewId:table=>{var ret=GL.counter++;',
            'releaseName:' + releaseName.toString() + ',getNewId:table=>{' +
            'if(table.releasedNames?.length)return table.releasedNames.pop();var ret=GL.counter++;'],
        ...tables.map(name => ['GL.' + name + '[id]=null', 'GL.releaseName(GL.' + name + ',id)']),
    ]);
    if (original.startsWith(previous)) return marker + desktopHooks(upgradeRenderer(graphics.slice(previous.length)));
    const edits = [
        ['FS.syncfs(true,function(err){', '(' + prepareRenderer.toString() + ')(FS);(' + readLocalSaves.toString() + ')(FS,function(err){'],
        ['return fetch(file).then(function (response)',
            'return (window.aiproFetchEngine || fetch)(file).then(function (response)'],
        // A PCK is read-only after mounting. Transfer the buffer to MEMFS,
        // avoiding a second copy of the entire pack at startup.
        ['FS.writeFile(path,new Uint8Array(buffer))',
            'if(buffer.pages){window.aiproMountPack(FS,path,buffer);return}FS.writeFile(path,new Uint8Array(buffer),{canOwn:path.endsWith(".pck")&&buffer instanceof ArrayBuffer})'],
        // Voices have separate source nodes, but share read-only decoded PCM.
        ['getAudioBuffer(){return this._duplicateAudioBuffer()}', 'getAudioBuffer(){return this._audioBuffer}'],
        ['GodotAudio.ctx=ctx;', 'GodotAudio.ctx=ctx;window.aiproBindAudio?.(ctx);'],
        ['GodotAudio.ctx.resume()', 'GodotAudio.ctx.resume().catch(()=>{})'],
        ['width=Math.floor(window.innerWidth*scale);height=Math.floor(window.innerHeight*scale)',
            'const area=window.aiproCanvasArea;width=Math.floor((area?.width??window.innerWidth)*scale);height=Math.floor((area?.height??window.innerHeight)*scale)'],
        ['GodotDisplayScreen.hidpi?window.devicePixelRatio||1:1',
            'GodotDisplayScreen.hidpi?(window.aiproDisplayScale?.()??(window.devicePixelRatio||1)):1'],
    ];
    const source = desktopHooks(patchHooks(patchMobileAudio(graphics), edits));
    return marker + '\n(' + standaloneDisplay.toString() + ')();\n(' + bindCanvasKeys.toString() + ')();\n' + source;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
    const file = process.argv[2];
    const original = await readFile(file, 'utf8');
    const worklet = resolve(file, '../index.audio.worklet.js');
    const audio = await readFile(worklet, 'utf8');
    const patched = patchStreamWorklet(audio);
    await writeFile(file, patchWebEngine(original));
    await writeFile(worklet, patched);
}
