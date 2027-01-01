import test from 'node:test';
import assert from 'node:assert/strict';
import {runInNewContext} from 'node:vm';
import {script} from './site.mjs';

function makePage(authResponses) {
    const requests = [];
    const listeners = new Map();
    const document = {
        body: {dataset: {gamePath: '/game/test/index.html'}},
        activeElement: null,
        hidden: false,
        addEventListener(type, handler) { listeners.set(type, handler); },
        getElementById(id) { return elements[id]; },
    };
    function element(action) {
        const handlers = new Map();
        return {
            dataset: action ? {action} : {}, hidden: true, disabled: false,
            addEventListener(type, handler) { handlers.set(type, handler); },
            click() { if (!this.disabled) handlers.get('click')?.(); },
            focus() { document.activeElement = this; },
        };
    }
    const choices = ['continue', 'new_game', 'collection', 'cloud', 'settings'].map(element);
    const elements = Object.fromEntries(['start', 'menu', 'status', 'open-login', 'settings', 'account', 'account-wallet', 'logout', 'back'].map(id => [id, element()]));
    elements.menu.querySelectorAll = () => choices;
    const fetch = async (path, options) => {
        if (path === '/auth/start') {
            requests.push(JSON.parse(options.body).action);
            const response = authResponses.shift();
            if (response instanceof Error) throw response;
            return response;
        }
        if (path === '/api/session') return {ok: false};
        throw new Error(`Unexpected fetch: ${path}`);
    };
    runInNewContext('(async () => {\n' + script + '\n})()', {
        document, window: {}, location: {hash: '', pathname: '/', search: ''},
        history: {}, localStorage: {getItem: () => null}, navigator: {}, fetch, URLSearchParams,
    });
    return {document, elements, choices, requests, keydown: event => listeners.get('keydown')(event)};
}

const authenticated = () => ({ok: true, json: async () => ({authenticated: true})});
const failed = () => ({ok: false, status: 500});
const flush = () => new Promise(resolve => setImmediate(resolve));

test('failed menu action preserves menu and S retries the focused button', async () => {
    const page = makePage([authenticated(), failed(), failed()]);
    const {start, menu} = page.elements;
    const collection = page.choices[2];
    start.click();
    await flush();
    assert.equal(menu.hidden, false);
    assert.equal(start.hidden, true);
    collection.click();
    await flush();
    assert.equal(menu.hidden, false);
    assert.equal(start.hidden, true);
    assert.equal(page.document.activeElement, collection);
    assert.ok(page.choices.every(button => !button.disabled));
    let prevented = false;
    page.keydown({key: 'S', repeat: false, preventDefault() { prevented = true; }});
    await flush();
    assert.equal(prevented, true);
    assert.deepEqual(page.requests, ['menu', 'collection', 'collection']);
});

test('failed title action restores the start button and focus', async () => {
    const page = makePage([failed()]);
    const {start, menu} = page.elements;
    start.click();
    await flush();
    assert.equal(start.hidden, false);
    assert.equal(menu.hidden, true);
    assert.equal(page.document.activeElement, start);
    assert.ok(page.choices.every(button => !button.disabled));
});
