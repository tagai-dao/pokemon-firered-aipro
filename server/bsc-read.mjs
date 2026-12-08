// Retry the whole snapshot on one endpoint so all calls use the same chain and block.
export async function finalizedRead(env, read) {
    const providers = new Set([env.BSC_RPC || 'https://rpc-bsc.48.club',
        env.BSC_RPC_FALLBACK || 'https://bsc-dataseed.bnbchain.org', 'https://bsc-rpc.publicnode.com']);
    let lastError;
    for (const url of providers) {
        const signal = AbortSignal.timeout(3500);
        async function rpc(method, params) {
            const response = await fetch(url, {method:'POST',headers:{'Content-Type':'application/json'},
                body:JSON.stringify({jsonrpc:'2.0',id:1,method,params}),signal});
            if (!response.ok) throw Error('RPC HTTP '+response.status);
            const data=await response.json();
            if (data.error || data.result==null) throw Error('Invalid RPC response');
            return data.result;
        }
        try {
            if (await rpc('eth_chainId',[])!=='0x38') throw Error('Wrong chain');
            const block=await rpc('eth_getBlockByNumber',['finalized',false]);
            if (!/^0x[0-9a-f]{64}$/i.test(block.hash) || !/^0x[0-9a-f]+$/i.test(block.number)) throw Error('Invalid block');
            return await read(block,(to,data,gasPrice)=>rpc('eth_call',[{to,data,gasPrice},block.number]),
                address=>rpc('eth_getBalance',[address,block.number]),()=>rpc('eth_gasPrice',[]));
        } catch (err) { lastError=err; }
    }
    throw lastError;
}
