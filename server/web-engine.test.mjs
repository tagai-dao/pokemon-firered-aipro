import {test} from 'node:test';
import assert from 'node:assert/strict';
import vm from 'node:vm';
import {bindCanvasKeys, patchWebEngine, prepareRenderer, readLocalSaves, standaloneDisplay} from './web-engine.mjs';

function display(options) {
    const window={};
    const context={window, document:{}, innerWidth:844, innerHeight:390, devicePixelRatio:3, ...options};
    vm.runInNewContext('('+standaloneDisplay.toString()+')()',context);
    return context;
}

test('canvas blur, page hide and tab switching release each missing physical key exactly once',()=>{
    class KeyboardEvent extends Event {
        constructor(type,options) {
            super(type,options);
            this.code=options.code;
            this.key=options.key;
            this.location=options.location;
            this.isComposing=options.isComposing;
        }
    }
    const canvas=new EventTarget(), window=new EventTarget(), document=new EventTarget();
    document.getElementById=id=>id==='canvas'?canvas:null;
    const up=[];
    canvas.addEventListener('keyup',e=>up.push([e.code,e.key,e.location]));
    vm.runInNewContext('('+bindCanvasKeys.toString()+')()', {window, document, KeyboardEvent});
    const key={code:'Numpad2',key:'ArrowDown',location:3};
    const press=()=>canvas.dispatchEvent(new KeyboardEvent('keydown',key));
    press();
    press();
    canvas.dispatchEvent(new KeyboardEvent('keydown',{code:'KeyB',isComposing:true}));
    window.dispatchEvent(new KeyboardEvent('keydown',{code:'KeyW'}));
    document.dispatchEvent(new Event('visibilitychange'));
    assert.equal(up.length,0);
    canvas.dispatchEvent(new Event('blur'));
    window.dispatchEvent(new Event('blur'));
    assert.deepEqual(up,[[key.code,key.key,key.location]]);
    press();
    canvas.dispatchEvent(new KeyboardEvent('keyup',key));
    window.dispatchEvent(new Event('pagehide'));
    assert.equal(up.length,2);
    press();
    window.dispatchEvent(new Event('pagehide'));
    press();
    document.hidden=true;
    document.dispatchEvent(new Event('visibilitychange'));
    assert.equal(up.length,4);
});

test('standalone Android and desktop-UA iPad cap pixel density but retain small displays',()=>{
    for (const navigator of [{userAgent:'Android'}, {userAgent:'Safari',platform:'MacIntel',maxTouchPoints:5}]) {
        const context=display({navigator});
        const {window}=context;
        assert.equal(window.aiproMobileGraphics,true);
        assert.ok(844*390*window.aiproDisplayScale()**2 <= 1280*720+1);
        context.devicePixelRatio=1;
        assert.equal(window.aiproDisplayScale(),1);
        context.innerWidth=2048;
        context.innerHeight=1536;
        assert.ok(window.aiproDisplayScale()<1);
        assert.equal(window.aiproCompactScene(),navigator.userAgent==='Safari');
    }
});

test('standalone leaves desktops and an existing safe-area loader in charge',()=>{
    const navigator={userAgent:'Macintosh',platform:'MacIntel',maxTouchPoints:0};
    assert.equal(display({navigator}).window.aiproMobileGraphics,undefined);
    const scale=()=>1.5;
    const {window}=display({navigator:{userAgent:'Android'},window:{aiproDisplayScale:scale}});
    assert.equal(window.aiproDisplayScale,scale);
});

test('software rendering uses the running canvas and a nonblocking hint, unknown GPUs retain defaults',()=>{
    for (const [renderer,software] of [
        ['ANGLE (Vulkan SwiftShader Device)',true], ['llvmpipe (LLVM)',true],
        ['ANGLE Metal Apple M1',false], ['WebKit WebGL',false], [null,false], ['denied',false],
    ]) {
        let panel, dismiss, probes=0;
        const gl={
            getExtension(name){
                assert.equal(name,'WEBGL_debug_renderer_info');
                if (renderer==='denied') throw Error('Privacy control');
                return renderer && {UNMASKED_RENDERER_WEBGL:1234};
            },
            getParameter(key){ assert.equal(key,1234); return renderer; },
        };
        const canvas={getContext(type){ probes++; assert.equal(type,'webgl2'); return gl; }};
        const document={
            getElementById(id){ assert.equal(id,'canvas'); return canvas; },
            createElement(tag){
                assert.equal(tag,'div');
                return {style:{},setAttribute(){},remove(){panel=null;}};
            },
            body:{append(node){panel=node;}},
        };
        const {window}=display({navigator:{userAgent:'Chrome',language:'zh-CN'},window:{aiproStartGame(){}},
            document,setTimeout(fn){dismiss=fn;}});
        assert.equal(probes,0);
        assert.equal(window.aiproSoftwareRendering(),software);
        assert.equal(probes,1);
        assert.equal(Boolean(panel),software);
        if (software) {
            assert.match(panel.textContent,/硬件加速/);
            assert.match(panel.style.cssText,/pointer-events:none/);
            dismiss();
            assert.equal(panel,null);
        }
    }
});

test('standalone WebGL loss offers a manual recovery and never silently reloads',()=>{
    let lost, panel, reloads=0;
    const document={
        getElementById:id=>id==='canvas'?{addEventListener(event,callback){
            assert.equal(event,'webglcontextlost');
            lost=callback;
        }}:panel,
        createElement:()=>({style:{},setAttribute(){},append(...contents){this.contents=contents;}}),
        body:{append(element){panel=element;}},
    };
    const options={document,navigator:{userAgent:'Android',language:'zh-CN'},location:{reload(){reloads++;}}};
    display(options);
    lost({preventDefault(){}});
    assert.equal(panel.id,'aipro-context-recovery');
    assert.match(panel.contents[0],/未保存/);
    assert.equal(reloads,0);
    panel.contents[1].onclick();
    assert.equal(reloads,1);
    lost=undefined;
    display({...options,window:{aiproStartGame(){}}});
    assert.equal(lost,undefined);
});

test('macOS Firefox limits lights while preserving resolution, MSAA and save files',()=>{
    function writes(userAgent,maxTouchPoints=0) {
        const files=[];
        const fs={writeFile:(path,text)=>files.push({path,text})};
        vm.runInNewContext('('+prepareRenderer.toString()+')(fs)',{fs,navigator:{userAgent,maxTouchPoints}});
        return files;
    }
    const mac='Mozilla/5.0 (Macintosh; Intel Mac OS X 10.15; rv:153.0) Gecko/20100101 Firefox/153.0';
    const files=writes(mac);
    assert.equal(files.length,1);
    assert.equal(files[0].path,'/override.cfg');
    assert.match(files[0].text,/^compact_web=true$/m);
    assert.match(files[0].text,/^limits\/opengl\/max_renderable_lights\.web=8$/m);
    assert.doesNotMatch(files[0].text, /msaa|scaling_3d|resolution/);
    assert.deepEqual(writes(mac,5),[]);
    for (const ua of ['Macintosh Chrome/159.0 Safari/537', 'Macintosh Safari/605.1.15',
        'iPhone FxiOS/153.0','Android Gecko/20100101 Firefox/153.0','Windows NT 10.0 Firefox/153.0'])
        assert.deepEqual(writes(ua),[]);
});

test('blocked initial save sync leaves the database intact and continues in the same tab',()=>{
    let timer, done, panel, reloads=0;
    const results=[];
    const context={
        navigator:{language:'zh-CN'},
        document:{
            createElement:()=>({style:{},setAttribute(){},append(...values){this.values=values;},remove(){panel=null;}}),
            body:{append(element){panel=element;}},
        },
        location:{reload(){reloads++;}},
        setTimeout(callback,ms){assert.equal(ms,12000);timer=callback;return 1;},
        clearTimeout(id){assert.equal(id,1);timer=null;},
        fs:{syncfs(read,callback){assert.equal(read,true);done=callback;}},
        ready:err=>results.push(err),
    };
    const start=()=>vm.runInNewContext('('+readLocalSaves.toString()+')(fs,ready)',context);
    start();
    assert.equal(panel,undefined);
    timer();
    assert.equal(panel.id,'aipro-save-recovery');
    assert.match(panel.values[0],/存档/);
    assert.equal(reloads,0);
    assert.deepEqual(results,[]);
    done(null);
    assert.equal(timer,null);
    assert.equal(panel,null);
    assert.deepEqual(results,[null]);
    start();
    const failure=new Error('storage unavailable');
    done(failure);
    assert.equal(timer,null);
    assert.equal(panel,null);
    assert.deepEqual(results,[null,failure]);
    context.fs.syncfs=()=>{throw failure;};
    assert.throws(start,/storage unavailable/);
    assert.equal(timer,null);
});

const tables = ['buffers', 'framebuffers', 'renderbuffers', 'textures', 'queries', 'vaos', 'syncs'];
const graphicsHooks = 'function blit(gl){var prevScissorTest=gl.getParameter(3089);return prevScissorTest}function upload(shader,source){GLctx.shaderSource(GL.shaders[shader],source)}';
const handles = [
    graphicsHooks,
    'var GL={counter:1,getNewId:table=>{var ret=GL.counter++;for(var i=table.length;i<ret;i++){table[i]=null}return ret},',
    ...tables.map(name => name + ':[],drop_' + name + ':id=>{GL.' + name + '[id]=null},'),
    'programs:[],dropProgram:id=>{GL.programs[id]=null}}; GL',
].join('');
const oldEngine = '/* AIPRO web runtime v3 */\n' + handles;

test('WebGL reuses deleted names only in the same table, with no alias of live handles', () => {
    const gl = vm.runInNewContext(patchWebEngine(oldEngine));
    const keep = new Map();
    function allocate(table) {
        const id = gl.getNewId(table);
        assert.ok(id > 0 && !table[id]);
        table[id] = {id};
        return id;
    }
    for (const key of tables) {
        const table = gl[key];
        const id = allocate(table);
        keep.set(key, table[id]);
    }
    for (let turn = 0; turn < 1000; turn++) {
        const active = new Set([...keep.values()].map(obj => obj.id));
        for (const key of tables) {
            const table = gl[key];
            const drop = gl['drop_' + key];
            const id = allocate(table);
            assert.ok(!active.has(id));
            active.add(id);
            drop(id);
            drop(id);
            drop(0);
            drop(-1);
            drop(9999999);
            assert.equal(table[id], null);
            const next = allocate(table);
            const second = allocate(table);
            assert.equal(next, id);
            assert.notEqual(second, id);
            assert.ok(!active.has(second));
            active.add(second);
            drop(next);
            drop(second);
            const pinned = keep.get(key);
            assert.equal(table[pinned.id], pinned);
        }
    }
    assert.equal(gl.counter, 1 + tables.length * 3);
    const program = allocate(gl.programs);
    gl.dropProgram(program);
    assert.ok(allocate(gl.programs) > program);
});

test('repacking v4 drops the Firefox MSAA override and keeps existing GL hooks', () => {
    const old = "/* AIPRO web runtime v4 */\n(function prepareRenderer(fs) { fs.writeFile('/override.cfg', 'msaa_3d.web=0'); })(FS);"+graphicsHooks;
    const patched = patchWebEngine(old);
    assert.ok(patched.includes(prepareRenderer.toString()));
    assert.doesNotMatch(patched, /msaa_3d/);
    assert.equal(patchWebEngine(patched), patched);
});

test('the prior web runtime upgrades exactly once and rejects ambiguous GL hooks', () => {
    const patched = patchWebEngine(oldEngine);
    assert.ok(patched.startsWith('/* AIPRO web runtime v6 */'));
    assert.equal(patchWebEngine(patched), patched);
    for (const table of tables) {
        const hook = 'GL.' + table + '[id]=null';
        assert.throws(() => patchWebEngine(oldEngine.replace(hook, '')), /template/);
        assert.throws(() => patchWebEngine(oldEngine + hook), /template/);
    }
});

test('the standalone export and both packagers safely share one runtime patch',()=>{
    const snippets=[
        handles,
        'FS.syncfs(true,function(err){})',
        'return fetch(file).then(function (response)',
        'FS.writeFile(path,new Uint8Array(buffer))',
        'getAudioBuffer(){return this._duplicateAudioBuffer()}',
        'GodotAudio.ctx=ctx;',
        'GodotAudio.ctx.resume()',
        'width=Math.floor(window.innerWidth*scale);height=Math.floor(window.innerHeight*scale)',
        'GodotDisplayScreen.hidpi?window.devicePixelRatio||1:1',
        'const audioBuffer=GodotAudio.ctx.createBuffer(numberOfChannels,framesTotal,sampleRate);audioBuffer.copyToChannel(new Float32Array(subLeft),0,0);audioBuffer.copyToChannel(new Float32Array(subRight),1,0);',
    ];
    const patched=patchWebEngine(snippets.join('\n'));
    assert.equal(patchWebEngine(patched),patched);
    for (const pattern of ['aipro-save-recovery','aiproMountPack','canOwn:','return this._audioBuffer','aiproFetchEngine','aiproCanvasArea','aiproBindAudio']) {
        assert.ok(patched.includes(pattern),pattern);
    }
    assert.throws(()=>patchWebEngine(snippets.filter((_,i)=>i!==1).join('\n')),/template/);
    assert.throws(()=>patchWebEngine(snippets.concat(snippets[1]).join('\n')),/template/);
});

// Synthetic std140 declarations with the same types and offsets as the
// desktop export. Member names intentionally differ from the engine.
function lightFixture() {
    const structs = [
        'struct LightData { vec3 pos; float radius; vec3 dir; float size; vec3 color; float falloff; float a; float b; float c; float alpha; vec3 pad; uint mode; vec4 width; vec4 height; };',
        'struct DirectionalLightData { vec3 dir; float energy; vec3 color; float size; uint bake; float opacity; float spec; highp uint mask; };',
        'struct PositionalShadowData { mat4 matrix; vec3 pos; float bias; vec3 pad; float scale; };',
        'struct DirectionalShadowData { vec3 dir; float pixel; vec4 bias; vec4 offsets; mat4 a; mat4 b; mat4 c; mat4 d; float from; float to; vec2 pad; };',
    ];
    for (const [binding,type,name] of [
        ['OmniLightData','LightData','omni_lights'],
        ['SpotLightData','LightData','spot_lights'],
        ['AreaLightData','LightData','area_lights'],
        ['DirectionalLights','DirectionalLightData','directional_lights'],
        ['PositionalShadows','PositionalShadowData','positional_shadows'],
        ['DirectionalShadows','DirectionalShadowData','directional_shadows'],
    ]) structs.push('layout(std140) uniform '+binding+' {\n'+type+' '+name+'[MAX_COUNT];\n};');
    return structs.join('\n') + '\n' + [
        'omni_lights[i].pos', 'spot_lights[idx].alpha', 'area_lights[7].height',
        'directional_lights[i].mask', 'positional_shadows[i].scale',
        'directional_shadows[i].d', 'directional_shadows[i].to',
    ].join(';');
}

test('v5 desktop blits query SCISSOR_TEST without changing mobile state reads', () => {
    const patched = patchWebEngine('/* AIPRO web runtime v5 */\n' + graphicsHooks);
    assert.equal(patchWebEngine(patched), patched);
    const calls = [];
    const gl = {
        isEnabled(key) { calls.push(['enabled',key]); return true; },
        getParameter(key) { calls.push(['parameter',key]); return false; },
    };
    const context = {gl, window:{}};
    vm.runInNewContext(patched, context);
    assert.equal(context.blit(gl),true);
    context.window.aiproMobileGraphics = true;
    assert.equal(context.blit(gl),false);
    assert.deepEqual(calls,[['enabled',3089],['parameter',3089]]);
});

test('only Mac Firefox uses packed light blocks, preserving all std140 offsets and integer masks', () => {
    const shader = lightFixture();
    const patched = patchWebEngine('/* AIPRO web runtime v5 */\n' + graphicsHooks);
    function upload(userAgent,source=shader,maxTouchPoints=0,mobile=false) {
        let output;
        const context = {window:{aiproMobileGraphics:mobile},navigator:{userAgent,maxTouchPoints},
            GL:{shaders:[1]},GLctx:{shaderSource(id,text){assert.equal(id,1);output=text;}}};
        vm.runInNewContext(patched,context);
        context.upload(0,source);
        return output;
    }
    const mac = 'Macintosh Firefox/151';
    const result = upload(mac);
    for (const expr of [
        'uintBitsToFloat(omni_lights_rows[int(i)*7+0].xyz)',
        'uintBitsToFloat(spot_lights_rows[int(idx)*7+3].w)',
        'uintBitsToFloat(area_lights_rows[int(7)*7+6].xyzw)',
        'directional_lights_rows[int(i)*3+2].w',
        'uintBitsToFloat(positional_shadows_rows[int(i)*6+5].w)',
        'mat4(uintBitsToFloat(directional_shadows_rows[int(i)*20+15])',
        'uintBitsToFloat(directional_shadows_rows[int(i)*20+18])',
        'uintBitsToFloat(directional_shadows_rows[int(i)*20+19].y)',
    ]) assert.ok(result.includes(expr), expr);
    assert.equal(upload(mac,shader,5),shader);
    assert.equal(upload(mac,shader,0,true),shader);
    assert.equal(upload('Macintosh Chrome/150'),shader);
    assert.equal(upload('Windows Firefox/151'),shader);
    for (const changed of [shader.replace('vec3 pos','vec4 pos'), shader+'\nomni_lights[i+1].pos',
        shader.replace('mat4 a;', 'mat4 a[2];'), shader.replace('SpotLightData','UnknownBlock'), 'void main(){}'])
        assert.equal(upload(mac,changed),changed);
});
