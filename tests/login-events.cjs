// Drive the shipped page listeners without a browser, clock or network.
const assert = require('node:assert/strict');
const source = require('node:fs').readFileSync(0, 'utf8');
const listeners = source.slice(source.indexOf('let auth =')).split('</script>')[0];
const install = new Function('client', 'window', 'socket', 'WebSocket', listeners);

async function replay(change) {
    let release, stopped = false;
    const fields = new Promise(resolve => { release = resolve; });
    const events = {}, calls = [];
    const client = {
        _rfbAuthScheme: 30, _rfbConnectionState: 'connecting', _rfbInitState: 'Authentication',
        addEventListener(type, fn) { events[type] = fn; },
        sendCredentials() { calls.push('sent'); }
    };
    install(client, {
        credentials() { calls.push('asked'); return fields; },
        connected() { calls.push('connected'); },
        finish() { stopped = true; }
    }, {readyState: 1}, {OPEN: 1});
    const ask = (types = ['username', 'password']) => events.credentialsrequired({detail: {types}});
    const pending = ask();
    ask();
    ask();
    assert.deepEqual(calls, ['asked']);
    assert(!stopped);
    if (change === 'scheme') {
        client._rfbAuthScheme = 2;
        ask();
        client._rfbAuthScheme = 30;
    } else if (change === 'types') {
        ask(['username,password']);
    } else if (change === 'left-auth') {
        client._rfbInitState = 'SecurityResult';
    } else if (change !== 'sent' && change !== 'connected') {
        events[change]();
    }
    release({username: 'test', password: 'mock'});
    await pending;
    if (change === 'sent' || change === 'connected') {
        if (change === 'connected') events.connect();
        assert(!stopped);
        await ask();
        assert.deepEqual(calls, change === 'sent' ? ['asked','sent'] : ['asked','sent','connected']);
    } else {
        assert.deepEqual(calls, ['asked']);
    }
    assert(stopped, change);
}

for (const change of ['scheme','types','left-auth','disconnect','securityfailure',
                      'serververification','connect','sent','connected']) {
    replay(change).catch(error => { console.error(error); process.exitCode = 1; });
}

// Advance the shipped sampling loop with synthetic canvas pixels and no timers.
const screen = new Function('client','window','socket','WebSocket','document',
                            'Date','setTimeout','ImageData',listeners);
async function focus(change) {
    const events = {}, keys = [], moves = [];
    const channel = {readyState:1};
    let t = 0, done = false, stopped = false, frames = 0;
    const client = {
        _rfbAuthScheme:30, _rfbConnectionState:'connecting', _rfbInitState:'Authentication',
        _canvas:{width:1440,height:900}, _display:{pending:()=>false}, _FBU:{rects:0},
        viewOnly:true, addEventListener(name,fn) { events[name]=fn; },
        sendCredentials() {}, _sendMouse(...args) { moves.push(args); },
        sendKey(key) { keys.push(key); }
    };
    const empty = new Uint8ClampedArray(940*600*4).fill(55);
    const at = (x,y) => (y*940+x)*4;
    if (change==='filled') empty.fill(250,at(480,434),at(486,434));
    const lit = empty.slice();
    const left = change==='offset' ? 350 : 336;
    for (let j=422;j<(change==='dot'?429:454);j++)
        lit.fill(230,at(left,j),at(left+4,j));
    const ctx = {
        drawImage() {},
        getImageData() {
            if (t<490 || change==='black') return {data:new Uint8ClampedArray(4)};
            const active = Math.floor(t/490)%2 && change!=='still' && !(frames && change==='stale');
            const phase = active ? lit : empty;
            const data = done && change==='changed' ? phase.slice() : phase;
            data[at(470,160)] = t%255;  // animated avatar
            if (done && change==='changed') data[at(412,365)] = 255;
            return {data};
        },
        putImageData(image) { assert.equal(image.data[at(336,422)],55); }
    };
    const page = {
        credentials:()=>({username:'test',password:'a! 3',unlock:change!=='default'}),
        connected() {}, finish() { stopped = true; },
        inspect:()=>['inspect',12000],
        frame() { frames++; return [[336,424,106,28]]; },
        async ready() {
            done = true;
            if (change==='disconnect') events.disconnect();
            if (change==='reenter') events.connect();
            if (change==='closed') channel.readyState = 3;
            if (change==='resize') client._canvas.width++;
            if (change==='pending') client._FBU.rects++;
            if (change==='reject') return ['stop',12000];
            return ['submit',change==='timeout' ? t : 12000];
        }
    };
    screen(client,page,channel,{OPEN:1},{createElement:()=>({getContext:()=>ctx,toDataURL:()=>','})},
           {now:()=>t},(fn,ms)=>{t+=ms;fn();},class {constructor(data){this.data=data;}});
    await events.credentialsrequired({detail:{types:['username','password']}});
    client._rfbConnectionState = 'connected';
    await events.connect();
    assert(client.viewOnly);
    assert.deepEqual(moves,change==='default' ? [] : [[720,450,0]],change);
    assert.deepEqual(keys,change==='ok' ? [97,33,32,51,0xff0d] : [],change);
    assert.equal(stopped,!['ok','default'].includes(change),change);
    assert(frames<=1);
    if (change==='ok') {
        await events.connect();
        assert(stopped && keys.length===5);
    }
}
(async () => {
    for (const change of ['ok','default','black','still','offset','dot','filled','stale','changed',
                          'disconnect','reenter','closed','resize','pending','timeout','reject'])
        await focus(change);
})().catch(error => { console.error(error); process.exitCode = 1; });
