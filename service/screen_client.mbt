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
  #|for (const event of ['SIGTERM','unhandledRejection','uncaughtException']) process.on(event,stop);
  #|(async () => {
  #|    const assets = await read();
  #|    const [rx, tx] = process.argv.slice(1).map(Number);
  #|    const source = new Socket({fd:rx,readable:true,writable:false});
  #|    const sink = new Socket({fd:tx,readable:false,writable:true});
  #|    browser = await chromium.launch({chromiumSandbox:true, args:['--disable-breakpad','--disable-crash-reporter']});
  #|    const page = await browser.newPage({serviceWorkers:'block',acceptDownloads:false});
  #|    const site = 'https://screen.invalid/';
  #|    const html = `<!doctype html><body><script type="module">
  #|        import RFB from '/core/rfb.js';
  #|        // Expose the routed socket's inherited properties on the raw channel.
  #|        const socket = new WebSocket('wss://screen.invalid/stream');
  #|        const channel = {};
  #|        for (const key of ['send','close','protocol','readyState','binaryType','onmessage','onerror','onopen','onclose'])
  #|            Object.defineProperty(channel,key,{enumerable:true, set:value => socket[key]=value,
  #|                get:() => ['send','close'].includes(key) ? socket[key].bind(socket) : socket[key]});
  #|        const client = new RFB(document.body, channel, {shared:true});
  #|        client.viewOnly = true;
  #|        let auth = 'idle', once;
  #|        const invalid = () => client._rfbAuthScheme !== 30 ||
  #|            client._rfbInitState !== 'Authentication' || client._rfbConnectionState !== 'connecting' ||
  #|            socket.readyState !== WebSocket.OPEN;
  #|        function finish() {
  #|            auth = 'stopped';
  #|            return window.finish();
  #|        }
  #|        for (const type of ['disconnect','securityfailure','serververification'])
  #|            client.addEventListener(type, finish);
  #|        client.addEventListener('credentialsrequired', async event => {
  #|            const types = event.detail?.types;
  #|            if (invalid() || !Array.isArray(types) || types.length !== 2 ||
  #|                types[0] !== 'username' || types[1] !== 'password') return finish();
  #|            // noVNC asks again on each ARD fragment until it has the fields.
  #|            if (auth === 'pending') return;
  #|            if (auth !== 'idle') return finish();
  #|            auth = 'pending';
  #|            const fields = await window.credentials();
  #|            if (auth !== 'pending' || invalid() || !fields) return finish();
  #|            auth = 'sent';
  #|            if (fields.unlock===true) once = fields.password;
  #|            client.sendCredentials({username:fields.username,password:fields.password});
  #|        });
  #|        // Anchor all pixel tests to the text located by Vision. The avatar
  #|        // above this panel and the wallpaper outside it can keep animating.
  #|        function caret(base, frame, box) {
  #|            let left = 940, right = 0, top = 600, bottom = 0, count = 0, light = 0;
  #|            for (let j=340; j<535; j++) {
  #|                for (let i=250; i<690; i++) {
  #|                    const p = (940*j+i)*4;
  #|                    const r = frame[p]-base[p], g = frame[p+1]-base[p+1], b = frame[p+2]-base[p+2];
  #|                    if (Math.max(Math.abs(r),Math.abs(g),Math.abs(b))<42) continue;
  #|                    left = Math.min(left,i); right = Math.max(right,i);
  #|                    top = Math.min(top,j); bottom = Math.max(bottom,j);
  #|                    light += r+g+b;
  #|                    count++;
  #|                }
  #|            }
  #|            if (!count) return 0;
  #|            const width = right-left+1, height = bottom-top+1;
  #|            if (width>6 || height<20 || height>46 || count<height*width*0.65 ||
  #|                Math.abs(light)<count*60) throw Error();
  #|            if (box) {
  #|                const [x,y,w,h] = box;
  #|                if (left<x-8 || right>x+8 || top<y-9 || bottom>y+h+9 ||
  #|                    height<h*0.8 || light<0) throw Error();
  #|                // The area following the empty-field placeholder must stay blank.
  #|                for (let j=y; j<y+h; j++) {
  #|                    for (let i=x+w+10; i<940-x-h; i++) {
  #|                        const p = (940*j+i)*4;
  #|                        for (let k=p; k<p+3; k++)
  #|                            if (Math.abs(base[k]-base[k-12])>42) throw Error();
  #|                    }
  #|                }
  #|            }
  #|            return light;
  #|        }
  #|        async function unlock(password) {
  #|            const [request,deadline] = await window.inspect();
  #|            const canvas = client._canvas, {width,height} = canvas;
  #|            const crop = document.createElement('canvas');
  #|            crop.width = 940; crop.height = 600;
  #|            const ctx = crop.getContext('2d',{willReadFrequently:true});
  #|            const wait = () => new Promise(resolve => setTimeout(resolve,70));
  #|            function check() {
  #|                if (request!=='inspect' || auth!=='connected' || Date.now()>=deadline ||
  #|                    client._rfbConnectionState!=='connected' || socket.readyState!==WebSocket.OPEN ||
  #|                    client._rfbAuthScheme!==30 || canvas!==client._canvas || canvas.width!==width ||
  #|                    canvas.height!==height || width<940 || height<660 || !client.viewOnly) throw Error();
  #|            }
  #|            function capture() {
  #|                check();
  #|                if (client._display.pending() || client._FBU.rects || client._flushing) return;
  #|                ctx.drawImage(canvas,Math.floor((width-940)/2),height-660,940,600,0,0,940,600);
  #|                return ctx.getImageData(0,0,940,600).data;
  #|            }
  #|            let moved = false, visible = 0, first;
  #|            const start = Date.now();
  #|            while (Date.now()-start<7000) {
  #|                const frame = capture();
  #|                if (frame && frame.some((v,i) => i%4!==3 && v>20)) {
  #|                    visible ||= Date.now();
  #|                    if (Date.now()-visible>=980) {
  #|                        first = frame;
  #|                        break;
  #|                    }
  #|                } else if (frame) {
  #|                    if (visible) throw Error();
  #|                    if (!moved && Date.now()-start>350) {
  #|                        moved = true;
  #|                        client.viewOnly = false;
  #|                        try { client._sendMouse(Math.floor(width/2),Math.floor(height/2),0); }
  #|                        finally { client.viewOnly = true; }
  #|                    }
  #|                }
  #|                await wait();
  #|            }
  #|            if (!first) throw Error();
  #|            // A visible caret can obscure the first character. Choose the darker
  #|            // phase, then require the difference to line up with Vision's field.
  #|            let low = 0, high = 0, base = first, lit = first;
  #|            for (let i=0; i<15; i++) {
  #|                await wait();
  #|                const next = capture();
  #|                if (!next) continue;
  #|                const light = caret(first,next);
  #|                if (light<low) { low = light; base = next; }
  #|                if (light>high) { high = light; lit = next; }
  #|            }
  #|            if (low===high) throw Error();
  #|            ctx.putImageData(new ImageData(base,940,600),0,0);
  #|            const [box] = await window.frame(crop.toDataURL('image/jpeg',0.92).split(',')[1]);
  #|            caret(base,lit,box);
  #|            let on, flips = 0, changed = Date.now();
  #|            function sample() {
  #|                const frame = capture();
  #|                if (!frame) return false;
  #|                const state = !!caret(base,frame,box);
  #|                const now = Date.now();
  #|                if (now-changed>850) throw Error();
  #|                if (on===undefined) on = state;
  #|                if (state!==on) {
  #|                    if (flips && now-changed<250) throw Error();
  #|                    on = state;
  #|                    changed = now;
  #|                    flips++;
  #|                }
  #|                return true;
  #|            }
  #|            while (flips<2) {
  #|                await wait();
  #|                sample();
  #|            }
  #|            // Continue checking while the final SSH observation is in flight.
  #|            let answer;
  #|            window.ready().then(value => { answer = value; },finish);
  #|            while (!answer) {
  #|                await wait();
  #|                sample();
  #|            }
  #|            if (answer[0]!=='submit' || !sample() || Date.now()>=answer[1] ||
  #|                !/^[ -~]{1,63}$/.test(password)) throw Error();
  #|            auth = 'spent';
  #|            // No await or other input event while writable.
  #|            client.viewOnly = false;
  #|            try {
  #|                for (const c of password) client.sendKey(c.charCodeAt(0));
  #|                client.sendKey(0xff0d);
  #|            } finally { client.viewOnly = true; }
  #|        }
  #|        client.addEventListener('connect', async () => {
  #|            if (auth !== 'sent') return finish();
  #|            auth = 'connected';
  #|            await window.connected();
  #|            if (once && auth==='connected') {
  #|                const password = once;
  #|                once = undefined;
  #|                try { await unlock(password); } catch { finish(); }
  #|            }
  #|        });
  #|    </script>`;
  #|    await page.route('**/*', route => {
  #|        const url = route.request().url();
  #|        if (url === site) return route.fulfill({contentType:'text/html',body:html});
  #|        if (!url.startsWith(site)) return route.abort();
  #|        const body = assets[url.slice(site.length-1)];
  #|        return body ? route.fulfill({contentType:'text/javascript',body}) : route.abort();
  #|    });
  #|    let asked = false, opened = false, expected;
  #|    const keys = [];
  #|    await page.exposeFunction('credentials', async () => {
  #|        if (asked || !opened) return stop();
  #|        asked = true;
  #|        console.log('credentials');
  #|        const fields = await read();
  #|        if (fields.unlock===true) expected = fields.password;
  #|        if (!stopped) return fields;
  #|    });
  #|    let connected = false, expires = 0;
  #|    await page.exposeFunction('connected', () => {
  #|        connected = true;
  #|        console.log('connected');
  #|    });
  #|    await page.exposeFunction('inspect', read);
  #|    await page.exposeFunction('frame', jpeg => {
  #|        const image = Buffer.from(jpeg,'base64');
  #|        console.log('frame '+image.length);
  #|        process.stdout.write(image);
  #|        return read();
  #|    });
  #|    await page.exposeFunction('ready', async () => {
  #|        console.log('ready');
  #|        const permit = await read();
  #|        if (!stopped && permit[0]==='submit') expires = permit[1];
  #|        return permit;
  #|    });
  #|    await page.exposeFunction('finish', () => { void stop(); });
  #|    for (const event of ['pageerror','crash']) page.on(event,stop);
  #|    await page.routeWebSocket('**/*', ws => {
  #|        if (opened || ws.url() !== 'wss://screen.invalid/stream') return stop();
  #|        opened = true;
  #|        ws.onMessage(data => {
  #|            if (stopped) return;
  #|            if (!connected || data[0]!==4) return sink.write(data);
  #|            // Forward only a complete set of noVNC key pairs for this ARD
  #|            // exchange. Cancellation before Return discards even the prefix.
  #|            if (!expected || Date.now()>=expires || data.length!==8) return stop();
  #|            const i = Math.floor(keys.length/2);
  #|            if (data[1]!==1-keys.length%2 ||
  #|                data.readUInt32BE(4)!==(i===expected.length ? 0xff0d : expected.charCodeAt(i))) return stop();
  #|            keys.push(data);
  #|            if (keys.length===2*(expected.length+1)) {
  #|                expected = undefined;
  #|                sink.write(Buffer.concat(keys), error => { if (!error && !stopped) console.log('submitted'); });
  #|                keys.length = 0;
  #|            }
  #|        });
  #|        ws.onClose(stop);
  #|        source.on('data', chunk => ws.send(chunk));
  #|        source.on('end', stop);
  #|    });
  #|    await page.goto(site);
  #|})();
  #|"""
  #|
  #|def check_stream(peer):
  #|    require(peer.poll() is None,'The SSH screen stream ended. Check the pinned route and system Screen Sharing. No retry.')
  #|
  #|def client_event(client,peer,event):
  #|    global fix
  #|    line = client.stdout.readline(128)
  #|    check_stream(peer)
  #|    require(line==event+b'\n',
  #|            'Viewer stopped. Check the pinned viewer, Screen Sharing account and any hardware challenge yourself. No retry.')
  #|
  #|def authenticate(files,peer,secret,ssh,entry,live,hold,unlock):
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
  #|        checked = observe_peer(ssh,entry,live)
  #|        if unlock:
  #|            same_lock(checked,live)
  #|            require(re.fullmatch('[ -~]{1,63}',secret['password']),
  #|                    'Use manual takeover for passwords outside printable ASCII. No attempt made.')
  #|            secret = dict(secret,unlock=True)
  #|        check_stream(peer)
  #|        fix = 'Viewer stopped before login. Check the pinned viewer and Screen Sharing. No retry.'
  #|        require(client.poll() is None and not select.select([client.stdout],[],[],0)[0])
  #|        client.stdin.write(json.dumps(secret).encode()+b'\n')
  #|        client_event(client,peer,b'connected')
  #|        stage('connected')
  #|        return watch_desktop(client,peer,ssh,entry,live,hold,secret['username'] if unlock else None)
