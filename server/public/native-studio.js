// Studio hosts the engine and resources. Only requests to the existing game API
// go through the player-authorized backend connection.
window.prepareNativeStudioGame = async function () {
    const backend = window.TagClawPlayer?.backend;
    if (!backend) return;
    // The host bridge is not a fetch implementation. Forward cancellation
    // and bound the wait even if a suspended host never answers its Promise.
    async function hostCall(start, signal, timeout = 18000) {
        if (signal?.aborted) throw signal.reason;
        let timer, cancel;
        try {
            return await Promise.race([new Promise((_, reject) => {
                cancel = () => reject(signal.reason);
                signal?.addEventListener("abort", cancel, {once:true});
                timer = setTimeout(() => reject(Error("连接游戏服务超时，请检查网络后重试。")), timeout);
            }), start()]);
        } finally {
            clearTimeout(timer);
            signal?.removeEventListener("abort", cancel);
        }
    }
    const session = await hostCall(() => backend.request("GET", "/api/session"));
    if (session.code !== 200 || !/^[a-f0-9]{64}$/.test(session.body?.player))
        throw Error("游戏账号尚未连接，请返回作品页重新授权。");
    window.aiproNative = true;
    // A live account connection unlocks inventory but does not change the save destination.
    window.aiproLocalSaves = session.body.guest === true;
    if (!window.aiproLocalSaves && /^#trainer-slot=[123]$/.test(location.hash)) {
        window.aiproLaunchAction = "trainer";
        window.aiproTrainerSlot = Number(location.hash.slice(-1)) - 1;
    }
    window.aiproPlayer = session.body.player;
    const address = /^0x[0-9a-f]{40}$/i.test(session.body.address) ? session.body.address : "";
    const shortAddress = address && address.slice(0,8)+"…"+address.slice(-6);
    function notice(message) {
        const dialog = document.createElement("dialog");
        dialog.style.cssText = "max-width:min(80vw,390px);border:2px solid #546777;border-radius:12px;padding:22px;color:#233747;background:#fffdf1;font:16px/1.65 system-ui";
        dialog.textContent = message;
        const button = document.createElement("button");
        button.textContent = "返回游戏";
        button.style.cssText = "display:block;margin:16px auto 0;padding:8px 20px;font:inherit;cursor:pointer";
        button.onclick = () => dialog.close();
        dialog.append(button);
        document.body.append(dialog);
        dialog.onclose = () => dialog.remove();
        dialog.showModal();
    }
    window.aiproLogout = () => {
        if (document.fullscreenElement) document.exitFullscreen().catch(() => {});
        notice("请先保存进度，再点击 TagClaw 页面顶部的「退出游戏登录」完成退出。");
    };
    let opening = false;
    window.aiproOpenDrawPanel = async () => {
        if (opening) return;
        opening = true;
        try {
            if (document.fullscreenElement) await document.exitFullscreen();
            await hostCall(() => backend.openGacha());
            notice("请查看 TagClaw 商铺窗口。仅在出现「打开 NFT Gacha 商铺」链接后继续，抽取需在商铺单独确认。");
        } catch (error) {
            const reason = String(error?.message || error || "");
            if (reason.includes("当前游戏版本未获此商铺权限")) {
                notice("当前游戏版本未获此商铺权限。请等待游戏发布方更新 TagClaw 商铺授权，无需重复绑定钱包或充值。");
            } else {
                notice("无法打开 NFT Gacha 商铺。" + (reason || "请稍后重试。"));
            }
        } finally {
            opening = false;
        }
    };
    window.aiproDrawPanelOpen = () => opening;
    const fetchResource = window.fetch.bind(window);
    const selfOrigin = new URL(location.href).origin;
    window.fetch = async (input, init) => {
        const url = new URL(input instanceof Request ? input.url : input,location.href);
        if ((url.origin !== "https://pokemon.tagai.fun" && url.origin !== selfOrigin) || !url.pathname.startsWith("/api/"))
            return fetchResource(input,init);
        const request = new Request(input instanceof Request ? input : url.href, init);
        const text = request.body ? await request.text() : "";
        // Match the longer deadlines granted by Net._http_call. In particular
        // don't report an early failure while a save or claim might still finish.
        const profile = url.pathname === "/api/session" && url.searchParams.has("profile");
        const timeout = profile || url.pathname === "/api/collection" ? 46000 :
            url.pathname === "/api/saves" ? 20000 : 18000;
        const result = await hostCall(() => backend.request(request.method, url.pathname + url.search,
            text ? JSON.parse(text) : {}), request.signal, timeout);
        if (result.code === 200 && profile) {
            let account;
            try { account = await hostCall(() => window.TagClawPlayer?.tagai?.getAccount?.(), request.signal, 1800); }
            catch (error) {
                if (request.signal.aborted) throw error;
                // The authenticated game profile remains available offline.
            }
            result.body.displayName = account?.name || result.body.displayName || account?.id || shortAddress;
        }
        if (result.code === 200 && url.pathname === "/api/wallet/assets" && shortAddress)
            result.body.owner = shortAddress;
        return Response.json(result.body,{status:result.code});
    };
};
