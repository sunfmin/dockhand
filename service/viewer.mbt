///|
/// All state, including the WebSocket path, lives in one holder invocation.
let viewer_action : String =
  #|import base64, io, secrets, zipfile
  #|
  #|def viewer_files():
  #|    global fix, h11, wsproto, events
  #|    fix = ('Install the pinned noVNC 1.7.0 ZIP and wsproto and h11 wheels as in dockhand here --help, '
  #|           'then run dockhand here screen --check-viewer.')
  #|    def checked(name,digest):
  #|        path = root/'viewer'/name
  #|        require(path.resolve()==path)
  #|        with os.fdopen(os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK),'rb') as file:
  #|            info = os.fstat(file.fileno())
  #|            require(stat.S_ISREG(info.st_mode) and info.st_uid==uid and not info.st_mode & 0o022)
  #|            data = file.read(2000000)
  #|        require(hashlib.sha256(data).hexdigest()==digest)
  #|        return data
  #|    archive = checked('noVNC-1.7.0.zip','d55e9cce9a611294df33c7200f32f35108652de2d86a468bebcfc6f2a1c9a196')
  #|    # Import exactly the checked bytes, even if the installation changes.
  #|    with tempfile.TemporaryDirectory() as folder:
  #|        for name,digest in [
  #|            ('h11-0.16.0','63cf8bbe7522de3bf65932fda1d9c2772064ffb3dae62d55932da54b31cb6c86'),
  #|            ('wsproto-1.2.0','b9acddd652b585d75b20477888c56642fdade28bdfd3579aa24a4d2c037dd736')]:
  #|            wheel = Path(folder)/name
  #|            wheel.write_bytes(checked(name+'-py3-none-any.whl',digest))
  #|            sys.path.append(str(wheel))
  #|        import h11, wsproto
  #|        from wsproto import events
  #|        del sys.path[-2:]
  #|    with zipfile.ZipFile(io.BytesIO(archive)) as z:
  #|        return {name.removeprefix('noVNC-1.7.0'):z.read(name) for name in z.namelist()
  #|                if name.startswith('noVNC-1.7.0/') and not name.endswith('/')}
  #|
  #|def viewer_page(html,path,nonce):
  #|    # Use upstream's credential dialog and mandatory settings. Clear the
  #|    # invitation from history and keep the independent socket path in memory.
  #|    settings = dict(host='',port=0,path=path,autoconnect=True,reconnect=False,
  #|                    logging='none',password=None,shared=True,resize='scale',repeaterID='')
  #|    start = '<script type="module" nonce="'+nonce+'">history.replaceState(null,"","/");'
  #|    html = html.replace(b'<script type="module">',start.encode())
  #|    return html.replace(b'mandatory: mandatory',b'mandatory: '+json.dumps(settings).encode())
  #|
  #|def stage(name):
  #|    print(json.dumps(dict(stage=name)),flush=True)
  #|
  #|def browser(server,pid,files,invite,client,block):
  #|    global fix
  #|    types = dict(js='text/javascript',css='text/css',json='application/json',svg='image/svg+xml',
  #|                 png='image/png',ico='image/x-icon',woff='font/woff',ttf='font/ttf',mp3='audio/mpeg')
  #|    nonce = secrets.token_urlsafe(24)
  #|    path = 'websockify/'+secrets.token_urlsafe(32)
  #|    authority = None
  #|    pending = {}
  #|    try:
  #|        while True:
  #|            fix = 'Check Rex localhost forwarding, your local Rex server PID and UID with lsof, and the 90 second viewer deadline.'
  #|            ready = select.select([server,*pending],[],[])[0][0]
  #|            if ready is server:
  #|                conn,_ = server.accept()
  #|                conn.settimeout(5)
  #|                pending[conn] = h11.Connection(h11.SERVER)
  #|                require(len(pending)<=16 and caller(conn,pid))
  #|                continue
  #|            http = pending[ready]
  #|            data = ready.recv(16384)
  #|            if not data:
  #|                pending.pop(ready)
  #|                ready.close()
  #|                continue
  #|            http.receive_data(data)
  #|            req = http.next_event()
  #|            if req is h11.NEED_DATA:
  #|                continue
  #|            require(isinstance(req,h11.Request) and req.method==b'GET' and req.http_version==b'1.1')
  #|            require(isinstance(http.next_event(),h11.EndOfMessage) and not http.trailing_data[0])
  #|            def fields(name):
  #|                return [v.decode('ascii') for k,v in req.headers if k==name]
  #|            name, = fields(b'host')
  #|            target = req.target.decode('ascii')
  #|            origin = fields(b'origin')
  #|            if fields(b'upgrade'):
  #|                fix = 'Viewer upgrade refused. Recheck the Rex app and open a fresh session.'
  #|                require(authority==name and origin==['http://'+name] and target=='/'+path)
  #|                key, = fields(b'sec-websocket-key')
  #|                require(len(base64.b64decode(key,validate=True))==16)
  #|                ws = wsproto.WSConnection(wsproto.ConnectionType.SERVER)
  #|                ws.initiate_upgrade_connection(list(req.headers),req.target)
  #|                request, = ws.events()
  #|                require(isinstance(request,events.Request))
  #|                rex_live(client,block)
  #|                server.close()
  #|                ready.sendall(ws.send(events.AcceptConnection()))
  #|                stage('websocket')
  #|                pending.pop(ready)
  #|                return ready,ws
  #|            # Rex can rewrite the port on the phone. Pin its first loopback
  #|            # authority for all subsequent requests, including the Origin.
  #|            mime,body = 'text/plain',b''
  #|            safe = (origin in ([],['http://'+name]) and
  #|                    fields(b'sec-fetch-site') in ([],['none'],['same-origin']))
  #|            first = (safe and authority is None and target==invite and
  #|                     re.fullmatch(r'(?:localhost|127\.0\.0\.1|\[::1\]):[1-9][0-9]{0,4}',name)
  #|                     and int(name.rsplit(':',1)[1])<=65535)
  #|            if first:
  #|                authority = name
  #|                mime,body = 'text/html',viewer_page(files['/vnc.html'],path,nonce)
  #|            elif safe and authority==name and (target.startswith(('/app/','/core/','/vendor/')) or
  #|                                              target in ('/package.json','/defaults.json','/mandatory.json')):
  #|                suffix = target.rsplit('.',1)[-1]
  #|                if suffix in types:
  #|                    mime,body = types[suffix],files.get(target,b'')
  #|            policy = ("default-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'; "
  #|                      "style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; "
  #|                      "script-src 'self' 'nonce-"+nonce+"'; connect-src 'self' ws://"+(authority or 'localhost'))
  #|            headers = [('Content-Type',mime),('Content-Length',str(len(body))),('Cache-Control','no-store'),
  #|                       ('Referrer-Policy','no-referrer'),('X-Content-Type-Options','nosniff'),
  #|                       ('Cross-Origin-Resource-Policy','same-origin'),('Content-Security-Policy',policy)]
  #|            ready.sendall(http.send(h11.Response(status_code=200 if body else 404,headers=headers))+
  #|                          http.send(h11.Data(data=body))+http.send(h11.EndOfMessage()))
  #|            if first:
  #|                stage('page')
  #|            if http.our_state is h11.MUST_CLOSE:
  #|                pending.pop(ready)
  #|                ready.close()
  #|            else:
  #|                http.start_next_cycle()
  #|    finally:
  #|        for conn in pending:
  #|            conn.close()
  #|
  #|def rex_pid():
  #|    global fix
  #|    fix = 'Verify your trusted rex on PATH and the local account server with rex server status --json.'
  #|    info = json.loads(rex('server','status','--json',viewer=True))
  #|    require(info['you']['transport']=='unix' and info['you']['uid']==uid and info['pid']>1)
  #|    return info['pid']
  #|
  #|def view(host,port,client,block,resume=None):
  #|    global fix
  #|    for sig in (signal.SIGTERM,signal.SIGHUP):
  #|        signal.signal(sig,signal.default_int_handler)
  #|    files = viewer_files()
  #|    pid = rex_pid()
  #|    with socket.socket() as server:
  #|        server.bind((loopback,0))
  #|        server.listen(16)
  #|        invite = '/' if resume else '/'+secrets.token_urlsafe(32)
  #|        rex_open('http://localhost:'+str(server.getsockname()[1])+invite,client,block,viewer=True)
  #|        signal.signal(signal.SIGALRM,expired)
  #|        signal.alarm(90)
  #|        try:
  #|            stage('requested')
  #|            conn,ws = browser(server,pid,files,invite,client,block)
  #|            with conn:
  #|                if resume:
  #|                    return resume(conn,ws)
  #|                return screen_peer(host,port,conn,ws)
  #|        finally:
  #|            signal.alarm(0)
