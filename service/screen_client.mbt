///|
let screen_client : String =
  #|# This program has no URL, script or browser selector supplied by the caller.
  #|# It sees two inherited binary pipes to one SSH child, never an HTTP server.
  #|client_program = r"""
  #|const {Socket} = require('node:net');
  #|const lines = require('node:readline').createInterface({input: process.stdin});
  #|const input = lines[Symbol.asyncIterator]();
  #|const read = async () => JSON.parse((await input.next()).value);
  #|const {chromium} = require('./node_modules/playwright-core');
  #|let browser, stopped = false;
  #|async function stop() {
  #|    if (stopped) return;
  #|    stopped = true;
  #|    console.log('stopped');
  #|    try { if (browser) await browser.close(); }
  #|    finally { process.exit(0); }
  #|}
  #|lines.on('close', stop);
  #|process.on('SIGTERM', stop);
  #|process.on('unhandledRejection', stop);
  #|process.on('uncaughtException', stop);
  #|(async () => {
  #|    const assets = await read();
  #|    const [rx, tx] = process.argv.slice(1).map(Number);
  #|    const source = new Socket({fd:rx,readable:true,writable:false});
  #|    const sink = new Socket({fd:tx,readable:false,writable:true});
  #|    browser = await chromium.launch({chromiumSandbox:true, args:['--disable-breakpad','--disable-crash-reporter']});
  #|    const page = await browser.newPage({serviceWorkers:'block',acceptDownloads:false});
  #|    const site = 'https://screen.invalid/';
  #|    const html = '<!doctype html><body><script type="module" src="/start.js"></script>';
  #|    const start = `
  #|        import RFB from '/core/rfb.js';
  #|        // Expose the routed socket's inherited properties on the raw channel.
  #|        const socket = new WebSocket('wss://screen.invalid/stream');
  #|        const channel = {};
  #|        for (const key of ['send','close','protocol','readyState','binaryType','onmessage','onerror','onopen','onclose'])
  #|            Object.defineProperty(channel,key,{enumerable:true, set:value => socket[key]=value,
  #|                get:() => ['send','close'].includes(key) ? socket[key].bind(socket) : socket[key]});
  #|        const client = new RFB(document.body, channel, {shared:true});
  #|        client.viewOnly = true;
  #|        let sent = false;
  #|        for (const type of ['disconnect','securityfailure','serververification'])
  #|            client.addEventListener(type, () => window.finish());
  #|        client.addEventListener('credentialsrequired', async event => {
  #|            if (sent || client._rfbAuthScheme !== 30 ||
  #|                event.detail.types.join(',') !== 'username,password') return window.finish();
  #|            sent = true;
  #|            client.sendCredentials(await window.credentials());
  #|        });
  #|        client.addEventListener('connect', () => sent ? window.connected() : window.finish());
  #|    `;
  #|    await page.route('**/*', route => {
  #|        const url = route.request().url();
  #|        if (url === site) return route.fulfill({contentType:'text/html',body:html});
  #|        if (!url.startsWith(site)) return route.abort();
  #|        const path = url.slice(site.length-1);
  #|        const body = path === '/start.js' ? start : assets[path];
  #|        return body ? route.fulfill({contentType:'text/javascript',body}) : route.abort();
  #|    });
  #|    let asked = false, opened = false;
  #|    await page.exposeFunction('credentials', async () => {
  #|        if (asked || !opened) return stop();
  #|        asked = true;
  #|        console.log('credentials');
  #|        return read();
  #|    });
  #|    await page.exposeFunction('connected', () => console.log('connected'));
  #|    await page.exposeFunction('finish', () => { void stop(); });
  #|    page.on('pageerror', stop);
  #|    page.on('crash', stop);
  #|    await page.routeWebSocket('**/*', ws => {
  #|        if (opened || ws.url() !== 'wss://screen.invalid/stream') return stop();
  #|        opened = true;
  #|        ws.onMessage(data => sink.write(data));
  #|        ws.onClose(stop);
  #|        source.on('data', chunk => ws.send(chunk));
  #|        source.on('end', stop);
  #|    });
  #|    await page.goto(site);
  #|})();
  #|"""
  #|
  #|def client_event(client,peer,event):
  #|    global fix
  #|    require(client.stdout.readline(128)==event+b'\n' and peer.poll() is None,
  #|            'Stopped. Check the pinned viewer, route, Screen Sharing account and any hardware challenge yourself. No retry.')
  #|
  #|def authenticate(files,peer,secret,ssh,entry,live):
  #|    global fix
  #|    fix = 'Verify the private viewer, node, playwright-core and Chromium installation in dockhand here --help.'
  #|    folder = root/'viewer'
  #|    require(folder.resolve()==folder and folder.stat().st_uid==uid and not folder.stat().st_mode & 0o022)
  #|    pipes = peer.stdout.fileno(),peer.stdin.fileno()
  #|    with child(['node','-e',client_program,*map(str,pipes)],trusted,cwd=folder,pass_fds=pipes,
  #|               stdin=subprocess.PIPE) as client:
  #|        modules = {k:v.decode() for k,v in files.items() if k.startswith(('/core/','/vendor/')) and k.endswith('.js')}
  #|        client.stdin.write(json.dumps(modules).encode()+b'\n')
  #|        client_event(client,peer,b'credentials')
  #|        observe_peer(ssh,entry,live)
  #|        require(peer.poll() is None)
  #|        client.stdin.write(json.dumps(secret).encode()+b'\n')
  #|        client_event(client,peer,b'connected')
  #|        stage('connected')
  #|        return dict(stage='closed',lock=observe_peer(ssh,entry,live)['lock'])
