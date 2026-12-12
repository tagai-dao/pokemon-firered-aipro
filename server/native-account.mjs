// Identify the same TagAI account used in the Studio player. The game still
// verifies Privy separately for its existing save key and NFT entitlements.
export async function nativeAccountId(api, twitterId, accessToken, fetcher = fetch) {
    const hex = value => Array.from(new Uint8Array(value), n=>n.toString(16).padStart(2,'0')).join('');
    const verifier = hex(crypto.getRandomValues(new Uint8Array(32)));
    const challenge = hex(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(verifier)));
    async function request(path, options) {
        const res = await fetcher(new URL('/tagclaw/desktop/'+path,api), {
            redirect:'manual',signal:AbortSignal.timeout(8000),...options,
        });
        if (!res.ok) throw Error('account_unavailable');
        return res;
    }
    const post = async (path,input,headers={}) => {
        const res = await request(path,{method:'POST',headers:{'Content-Type':'application/json',...headers},body:JSON.stringify(input)});
        const value = await res.json(); return value.data || value;
    };
    const {code} = await post('code',{twitterId,challenge},{accesstoken:accessToken});
    if (!/^[0-9a-f]{64}$/.test(code)) throw Error('account_unavailable');
    const {account,token} = await post('exchange',{code,verifier});
    if (!/^[0-9a-f]{64}$/.test(token)) throw Error('account_unavailable');
    await request('session',{method:'DELETE',headers:{Authorization:'Bearer '+token}});
    if (!/^[1-9][0-9]{0,19}$/.test(account?.id)) throw Error('account_unavailable');
    return account.id;
}
