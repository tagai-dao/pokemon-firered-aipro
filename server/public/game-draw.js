// The game owns navigation and the session quote. Only TagAI can request a signature.
(function installDrawPanel() {
    const signerOrigin = 'https://tagai.fun';
    let panel, frame, status, funds, retry, timeout, activeRequest, ready = false;
    function sendVisibility(visible) {
        frame?.contentWindow?.postMessage({pokemonDrawVisible:visible}, signerOrigin);
    }
    function close() {
        if (!panel?.open) return;
        // Restore the game even if the signer never mounted or stopped responding.
        panel.close();
        clearTimeout(timeout);
        activeRequest?.abort();
        sendVisibility(false);
        if (!ready) {
            frame = null;
            panel.remove();
            panel = null;
        }
        document.querySelector('canvas')?.focus({preventScroll:true});
    }
    async function quote() {
        activeRequest?.abort();
        const request = new AbortController();
        activeRequest = request;
        const limit = setTimeout(() => request.abort(), 13000);
        funds.textContent = '正在读取绑定钱包的 BNB 和单抽价格…';
        try {
            const reply = await fetch('/api/gacha/counter',{credentials:'same-origin',cache:'no-store',signal:request.signal});
            if (!reply.ok) throw Error(reply.status === 401 ? '请先登录已绑定钱包的 TagAI 账号。' : '报价暂时不可用。');
            const data = await reply.json();
            if (activeRequest === request && panel?.open)
                funds.textContent = '钱包余额 '+data.balance+' BNB　·　单抽 '+data.price+' BNB（另计网络费）';
        } catch (err) {
            if (activeRequest === request && panel?.open)
                funds.textContent = request.signal.aborted ? '报价读取超时。' : err.message;
        } finally { clearTimeout(limit); }
    }
    function connect() {
        clearTimeout(timeout);
        ready = false;
        retry.hidden = true;
        status.textContent = '正在连接 TagAI 签名柜台…';
        const next = document.createElement('iframe');
        next.title = '抽取、揭晓和保留';
        next.style.cssText = 'display:block;width:100%;height:min(52dvh,440px);border:0;background:#fff9e6';
        next.src = '/gacha?embed=1';
        const previous = frame;
        frame = next;
        if (previous) previous.replaceWith(next);
        else panel.append(next);
        function failed(message) {
            if (frame !== next || ready) return;
            status.textContent = message;
            retry.hidden = false;
        }
        next.addEventListener('load', () => {
            const local = next.contentDocument;
            if (local && local.URL !== 'about:blank')
                failed('签名柜台未连接，请核对游戏登录状态。');
        });
        timeout = setTimeout(() => failed('签名柜台连接超时。可重新连接，或返回游戏。'), 15000);
    }
    window.addEventListener('message', event => {
        if (!frame || event.source !== frame.contentWindow || event.origin !== signerOrigin) return;
        if (event.data === 'pokemon:gacha:close') close();
        if (event.data === 'pokemon:gacha:ready') {
            clearTimeout(timeout);
            ready = true;
            status.textContent = '';
            retry.hidden = true;
            sendVisibility(panel.open);
            if (panel.open) frame.focus();
        }
    });
    let opening = false;
    window.aiproDrawPanelOpen = () => opening || Boolean(panel?.open);
    function show() {
        if (panel?.open) return;
        if (document.pointerLockElement) document.exitPointerLock();
        if (!panel) {
            panel = document.createElement('dialog');
            panel.setAttribute('aria-label','Pokemon NFT Gacha · 卡牌揭晓');
            panel.style.cssText = 'width:min(94vw,760px);max-height:90dvh;overflow:auto;box-sizing:border-box;margin:auto;padding:12px;border:4px double #364857;border-radius:10px;background:#fff9e6;color:#243441';
            const bar = document.createElement('div');
            bar.style.cssText = 'position:sticky;top:0;display:flex;justify-content:flex-end;gap:8px;background:#fff9e6';
            const back = document.createElement('button');
            back.textContent = '返回游戏';
            back.type = 'button';
            back.style.cssText = 'padding:8px 16px;touch-action:manipulation';
            back.onclick = close;
            // Some game input handlers consume the release event before click.
            back.addEventListener('pointerdown', event => {
                if (event.button === 0) {event.preventDefault();event.stopPropagation();close();}
            });
            retry = document.createElement('button');
            retry.textContent = '重新连接';
            retry.onclick = () => { if (!ready) {connect();void quote();} };
            bar.append(retry,back);
            funds = document.createElement('p');
            status = document.createElement('p');
            status.setAttribute('role','status');
            panel.append(bar,funds,status);
            panel.addEventListener('cancel', e => {e.preventDefault();close();});
            document.body.append(panel);
        }
        panel.showModal();
        void quote();
        if (!ready) connect();
        else { sendVisibility(true); frame.focus(); }
    }
    window.aiproOpenDrawPanel = () => {
        if (opening || panel?.open) return;
        opening = true;
        // Leave the Godot input callback before showModal synchronously changes focus.
        setTimeout(() => {
            try { show(); }
            finally { opening = false; }
        }, 0);
    };
})();
