// Keep the signer on TagAI’s origin and the game in its original document.
(function installDrawPanel() {
    let panel, frame, notice, timer, ready = false;
    const signerOrigin = 'https://tagai.fun';
    const canvas = () => document.querySelector('canvas');
    function close() {
        if (!panel?.open) return;
        frame?.contentWindow?.postMessage({pokemonDrawVisible:false}, signerOrigin);
        panel.close();
        if (!ready) {
            clearTimeout(timer);
            panel.remove();
            panel = frame = null;
        }
        canvas()?.focus({preventScroll:true});
    }
    window.addEventListener('message', event => {
        if (!frame || event.source !== frame.contentWindow || event.origin !== signerOrigin) return;
        if (event.data === 'pokemon:gacha:close') close();
        if (event.data === 'pokemon:gacha:ready') {
            clearTimeout(timer);
            ready = true;
            notice.hidden = true;
            frame.hidden = false;
            frame.contentWindow.postMessage({pokemonDrawVisible:panel.open}, signerOrigin);
            if (panel.open) frame.focus();
        }
    });
    window.aiproDrawPanelOpen = () => Boolean(panel?.open);
    window.aiproOpenDrawPanel = () => {
        if (!panel) {
            ready = false;
            panel = document.createElement('dialog');
            panel.setAttribute('aria-label','Pokemon NFT Gacha · 卡牌揭晓');
            panel.style.cssText = 'width:min(94vw,760px);max-height:90dvh;box-sizing:border-box;margin:auto;padding:12px;border:4px double #364857;border-radius:10px;background:#fff9e6;color:#243441';
            notice = document.createElement('p');
            notice.textContent = '正在连接 TagAI 签名柜台…';
            frame = document.createElement('iframe');
            frame.title = '抽取、揭晓和保留';
            frame.style.cssText = 'width:100%;height:min(66dvh,490px);border:0';
            frame.hidden = true;
            frame.addEventListener('load', () => {
                // A successful redirect ends on TagAI. Same-origin content here is the
                // game's sign-in error or a preview without a signing service.
                const local = frame?.contentDocument;
                if (!local || local.URL === 'about:blank' || ready) return;
                clearTimeout(timer);
                notice.textContent = '暂未连接签名柜台。请返回游戏，核对 TagAI 登录状态。';
            });
            const back = document.createElement('button');
            back.textContent = '返回游戏';
            back.style.cssText = 'display:block;margin:8px 0 0 auto;padding:6px 16px';
            back.onclick = close;
            panel.append(notice,frame,back);
            panel.addEventListener('cancel', e => {e.preventDefault();close();});
            document.body.append(panel);
            frame.src = '/gacha?embed=1';
            timer = setTimeout(() => {
                notice.textContent = '签名柜台暂未连接。请返回游戏，核对登录状态后重试。';
            },15000);
        }
        if (!panel.open) panel.showModal();
        if (ready) {
            frame.contentWindow.postMessage({pokemonDrawVisible:true}, signerOrigin);
            frame.focus();
        }
    };
})();
