export const manifest = {
    id: '/',
    name: 'Pokemon FireRed AIPRO（3D）',
    short_name: 'Pokemon FireRed AIPRO（3D）',
    start_url: '/',
    scope: '/',
    display: 'standalone',
    background_color: '#23132f',
    theme_color: '#23132f',
    icons: [192, 512].map(size => ({
        src: '/icons/icon-' + size + '.png',
        sizes: size + 'x' + size,
        type: 'image/png',
    })),
};

export const installHead = `<meta name="theme-color" content="#23132f">
<meta name="apple-mobile-web-app-title" content="Pokemon FireRed AIPRO（3D）">
<meta name="apple-mobile-web-app-capable" content="yes">
<link rel="manifest" href="/manifest.webmanifest">
<link rel="apple-touch-icon" href="/icons/apple-touch-icon.png">`;

export const serviceWorker = `
self.addEventListener('fetch', event => {
    const url = new URL(event.request.url);
    if (event.request.mode !== 'navigate' || event.request.method !== 'GET' ||
        url.origin !== self.location.origin || url.pathname !== '/') return;
    event.respondWith(fetch(event.request).catch(() => new Response(
        '<!doctype html><html lang="zh-CN"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Pokemon FireRed AIPRO（3D）</title><h1>当前无法连接游戏</h1><p>联网后重新打开游戏。</p><a href="/">重试</a>',
        {status: 503, headers: {'Content-Type': 'text/html; charset=utf-8'}}
    )));
});
`;

export const androidAssetLinks = [{
    relation: ['delegate_permission/common.handle_all_urls'],
    target: {
        namespace: 'android_app',
        package_name: 'com.aipro.firered',
        sha256_cert_fingerprints: [
            '56:FB:96:7E:E0:15:F9:7A:FB:84:CC:86:03:F8:9E:1A:D6:77:41:63:4E:C9:7D:A1:75:82:E1:9E:A5:BB:42:5F',
        ],
    },
}];
