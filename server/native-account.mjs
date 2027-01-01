// Identify the same TagAI account used in the Studio player. The game still
// verifies Privy separately for its existing save key and NFT entitlements.
export async function nativeAccountId(api, twitterId, accessToken, fetcher = fetch) {
    const hex = value => Array.from(new Uint8Array(value), n=>n.toString(16).padStart(2,'0')).join('');
    const verifier = hex(crypto.getRandomValues(new Uint8Array(32)));
    const challenge = hex(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(verifier)));
    async function request(path, options) {
        let res;
        try {
            res = await fetcher(new URL('/tagclaw/desktop/'+path,api), {
                redirect:'manual',signal:AbortSignal.timeout(8000),...options,
            });
        } catch {
            throw Error('account_unavailable');
        }
        if (!res.ok) throw Error('account_unavailable');
        return res;
    }
    const post = async (path,input,headers={}) => {
        const res = await request(path,{method:'POST',headers:{'Content-Type':'application/json',...headers},body:JSON.stringify(input)});
        let value;
        try { value = await res.json(); }
        catch { throw Error('account_unavailable'); }
        if (!value || typeof value !== 'object' || Array.isArray(value)) throw Error('account_unavailable');
        const data = value.data ?? value;
        if (!data || typeof data !== 'object' || Array.isArray(data)) throw Error('account_unavailable');
        return data;
    };
    const {code} = await post('code',{twitterId,challenge},{accesstoken:accessToken});
    if (typeof code !== 'string' || !/^[0-9a-f]{64}$/.test(code)) throw Error('account_unavailable');
    const {account,token} = await post('exchange',{code,verifier});
    if (typeof token !== 'string' || !/^[0-9a-f]{64}$/.test(token)) throw Error('account_unavailable');
    await request('session',{method:'DELETE',headers:{Authorization:'Bearer '+token}});
    const id = account?.id;
    if (typeof id !== 'string' && !(typeof id === 'number' && Number.isSafeInteger(id))) throw Error('account_unavailable');
    const accountId = String(id);
    if (!/^[1-9][0-9]{0,19}$/.test(accountId)) throw Error('account_unavailable');
    return accountId;
}
