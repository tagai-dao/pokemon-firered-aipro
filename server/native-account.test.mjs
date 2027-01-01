import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {nativeAccountId} from './native-account.mjs';

const code = 'a'.repeat(64);
const token = 'b'.repeat(64);

function mockFetch(codePayload = {code}, exchangePayload = {account: {id: '17'}, token}) {
    const calls = [];
    const fetcher = async (url, options) => {
        const path = new URL(url).pathname.split('/').pop();
        calls.push({path, ...options});
        return {ok: true, json: async () => path === 'code' ? codePayload : exchangePayload};
    };
    return {calls, fetcher};
}

async function run(codePayload, exchangePayload) {
    const mock = mockFetch(codePayload, exchangePayload);
    const result = await nativeAccountId('https://example.com', 'twitter-id', 'access-token', mock.fetcher);
    return {...mock, result};
}

const unavailable = error => error instanceof Error && error.message === 'account_unavailable';

test('normalizes valid numeric and string IDs, verifies PKCE, and revokes session', async () => {
    for (const id of [17, '17']) {
        const {result, calls} = await run({data: {code}}, {data: {account: {id}, token}});
        assert.equal(result, '17');
        const codeRequest = JSON.parse(calls[0].body);
        const exchangeRequest = JSON.parse(calls[1].body);
        assert.equal(codeRequest.twitterId, 'twitter-id');
        assert.equal(calls[0].headers.accesstoken, 'access-token');
        assert.equal(exchangeRequest.code, code);
        assert.equal(codeRequest.challenge, createHash('sha256').update(exchangeRequest.verifier).digest('hex'));
        assert.equal(calls[2].path, 'session');
        assert.equal(calls[2].method, 'DELETE');
        assert.equal(calls[2].headers.Authorization, `Bearer ${token}`);
    }
});

test('rejects invalid IDs after revoking the session', async () => {
    for (const id of [Number.MAX_SAFE_INTEGER + 1, ['17'], {}, null, true, 1.5, '0', '017']) {
        const {calls, fetcher} = mockFetch({code}, {account: {id}, token});
        await assert.rejects(nativeAccountId('https://example.com', 'twitter-id', 'access-token', fetcher), unavailable, `id: ${JSON.stringify(id)}`);
        assert.equal(calls.at(-1).path, 'session');
        assert.equal(calls.at(-1).method, 'DELETE');
        assert.equal(calls.at(-1).headers.Authorization, `Bearer ${token}`);
    }
});

test('rejects non-string codes and tokens', async () => {
    for (const bad of [[code], {toString: () => code}, 17, null]) {
        const {calls, fetcher} = mockFetch({code: bad});
        await assert.rejects(nativeAccountId('https://example.com', 'twitter-id', 'access-token', fetcher), unavailable);
        assert.equal(calls.length, 1);
    }
    for (const bad of [[token], {toString: () => token}, 17, null]) {
        const {calls, fetcher} = mockFetch({code}, {account: {id: '17'}, token: bad});
        await assert.rejects(nativeAccountId('https://example.com', 'twitter-id', 'access-token', fetcher), unavailable);
        assert.equal(calls.length, 2);
    }
});

test('rejects null and non-object JSON payloads cleanly', async () => {
    for (const payload of [null, 17, 'text', [], {data: null}, {data: 'text'}]) {
        await assert.rejects(nativeAccountId('https://example.com', 'twitter-id', 'access-token', mockFetch(payload).fetcher), unavailable);
        await assert.rejects(nativeAccountId('https://example.com', 'twitter-id', 'access-token', mockFetch({code}, payload).fetcher), unavailable);
    }
});

test('malformed account responses and failed requests surface only account_unavailable', async () => {
    const malformed = async () => new Response('<html>maintenance</html>');
    const offline = async () => { throw new TypeError('network unavailable'); };
    for (const path of ['code', 'exchange', 'session']) {
        // The DELETE session response has no JSON body.
        for (const failure of path === 'session' ? [offline] : [malformed, offline]) {
            const mock = mockFetch();
            const fetcher = (url, options) => url.pathname.endsWith('/'+path) ? failure() : mock.fetcher(url, options);
            await assert.rejects(nativeAccountId('https://example.com', 'twitter-id', 'access-token', fetcher), unavailable);
        }
    }
});
