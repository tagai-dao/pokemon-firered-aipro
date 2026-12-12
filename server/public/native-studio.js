// Studio hosts the engine and resources. Only requests to the existing game API
// go through the player-authorized backend connection.
window.prepareNativeStudioGame = async function () {
    const backend = window.TagClawPlayer?.backend;
    if (!backend) return;
    const session = await backend.request("GET", "/api/session");
    if (session.code !== 200 || !/^[a-f0-9]{64}$/.test(session.body?.player))
        throw Error("游戏账号尚未连接，请返回作品页重新授权。");
    window.aiproNative = true;
    window.aiproPlayer = session.body.player;
    window.aiproOpenDrawPanel = () => backend.openGacha().catch(console.error);
    window.aiproDrawPanelOpen = () => false;
    const fetchResource = window.fetch.bind(window);
    window.fetch = async (input, init) => {
        const url = new URL(input instanceof Request ? input.url : input,location.href);
        if (url.origin !== "https://pokemon.tagai.fun" || !url.pathname.startsWith("/api/"))
            return fetchResource(input,init);
        const request = new Request(input,init);
        const text = request.body ? await request.text() : "";
        const result = await backend.request(request.method,url.pathname+url.search,text ? JSON.parse(text) : {});
        return Response.json(result.body,{status:result.code});
    };
};
