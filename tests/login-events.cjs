// Drive the shipped page listeners without a browser, clock or network.
const assert = require('node:assert/strict');
const source = require('node:fs').readFileSync(0, 'utf8');
const listeners = source.split('client.viewOnly = true;')[1].split('</script>')[0];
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
