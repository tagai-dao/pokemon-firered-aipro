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
            return await readSnapshot(rpc,read);
        } catch (err) { lastError=err; }
    }
    throw lastError;
}

export async function readSnapshot(rpc, read) {
    const chainId = await rpc('eth_chainId',[]);
    if (chainId!=='0x38') throw Error('Wrong chain');
    const block=await rpc('eth_getBlockByNumber',['finalized',false]);
    if (!/^0x[0-9a-f]{64}$/i.test(block.hash) || !/^0x[0-9a-f]+$/i.test(block.number)) throw Error('Invalid block');
    // Let the Studio SDK reuse this validated snapshot, including its block number.
    const snapshotRpc = (method, params) => {
        if (method === 'eth_chainId') return chainId;
        if (method === 'eth_getBlockByNumber' && params[0] === 'finalized') return block;
        if (method === 'eth_call' && params[1]?.blockHash === block.hash && params[1]?.requireCanonical)
            return rpc(method, params);
        throw Error('Invalid snapshot request');
    };
    return await read(block,(to,data,gasPrice)=>rpc('eth_call',[{to,data,gasPrice},block.number]),
        address=>rpc('eth_getBalance',[address,block.number]),()=>rpc('eth_gasPrice',[]),snapshotRpc);
}
