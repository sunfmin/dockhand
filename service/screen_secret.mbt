///|
let screen_secret : String =
  #|import http.client, ssl
  #|
  #|def form_address(url,pid):
  #|    # The destination must be the listener of this exact optokens child.
  #|    require(url.scheme in ('http','https') and url.port and url.hostname and
  #|            not url.username and not url.password and not url.fragment and url.path.startswith('/'))
  #|    lines = subprocess.check_output(['/usr/sbin/lsof','-nP','-a','-p',str(pid),
  #|            '-iTCP:'+str(url.port),'-sTCP:LISTEN','-Fun'],env=clean,
  #|            stderr=subprocess.DEVNULL,timeout=5,text=True).splitlines()
  #|    address, = [line[1:].rsplit(':',1)[0].strip('[]') for line in lines if line.startswith('n')]
  #|    ip = ipaddress.ip_address(address)
  #|    require('u'+str(uid) in lines and (ip in ipaddress.ip_network('100.64.0.0/10')
  #|            or ip in ipaddress.ip_network('fd7a:115c:a1e0::/48')))
  #|    return address
  #|
  #|def form_request(conn,url,proc,authority,cookie):
  #|    # Only forward the native page and its one same-origin submission.
  #|    # Keep the upstream capability on this side. Never parse field data.
  #|    conn.settimeout(8)
  #|    with conn.makefile('rb') as stream:
  #|        method,path,version = stream.readline(4096).decode('ascii').split()
  #|        headers = http.client.parse_headers(stream)
  #|        require(version=='HTTP/1.1' and not headers.get('Transfer-Encoding'))
  #|        host, = headers.get_all('Host')
  #|        require(re.fullmatch(r'(localhost|127\.0\.0\.1|\[::1\]):[1-9][0-9]{0,4}',host))
  #|        if method=='GET' and path=='/favicon.ico':
  #|            conn.sendall(b'HTTP/1.1 404 Not Found\r\nConnection: close\r\n\r\n')
  #|            return
  #|        target = url.path+('?'+url.query if url.query else '')
  #|        if not authority:
  #|            require(method=='GET' and path=='/' and not headers.get('Origin')
  #|                    and headers.get('Sec-Fetch-Site') in (None,'none'))
  #|            length = 0
  #|        else:
  #|            require(method=='POST' and path in ('/',target) and host==authority
  #|                    and headers.get_all('Origin')==['http://'+host]
  #|                    and cookie in headers.get('Cookie','').split('; '))
  #|            size, = headers.get_all('Content-Length')
  #|            length = int(size)
  #|            require(0<length<=65536 and headers.get_content_type()=='application/x-www-form-urlencoded')
  #|        address = form_address(url,proc.pid)
  #|        require(proc.poll() is None)
  #|        with socket.create_connection((address,url.port),timeout=8) as raw:
  #|            with (ssl.create_default_context().wrap_socket(raw,server_hostname=url.hostname)
  #|                  if url.scheme=='https' else raw) as upstream:
  #|                request = [method+' '+target+' HTTP/1.1','Host: '+url.netloc,'Connection: close']
  #|                if length:
  #|                    request += ['Content-Type: application/x-www-form-urlencoded','Content-Length: '+str(length)]
  #|                upstream.sendall(('\r\n'.join(request)+'\r\n\r\n').encode('ascii'))
  #|                if length:
  #|                    upstream.sendall(stream.read(length))
  #|                with http.client.HTTPResponse(upstream) as response:
  #|                    response.begin()
  #|                    require(response.status==200)
  #|                    body = response.read(262145)
  #|                    require(len(body)<=262144)
  #|        conn.sendall(('HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\n'
  #|                      'Connection: close\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\n'
  #|                      "Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; "
  #|                      "form-action 'self'; base-uri 'none'; frame-ancestors 'none'\r\n"
  #|                      'Set-Cookie: '+cookie+'; HttpOnly; SameSite=Strict'+('; Max-Age=0' if length else '')+
  #|                      '\r\nContent-Length: '+str(len(body))+'\r\n\r\n').encode()+body)
  #|        return host
  #|
  #|def enroll(args,delivery):
  #|    global fix
  #|    fix = 'For a missing Secret select --local in foreground Terminal or --client FULL_ID --block FULL_BLOCK_ID in Rex.'
  #|    local = delivery==['--local']
  #|    app = None if local else destination(delivery)
  #|    pid = None if local else rex_pid()
  #|    def check():
  #|        if local:
  #|            require(status()['desktop'])
  #|        else:
  #|            rex_live(*app)
  #|    check()
  #|    fix = 'Check optokens doctor, the native one-time form and the chosen device. Check optokens list before starting again.'
  #|    signal.alarm(600)
  #|    try:
  #|        with child(['optokens','put',*args,'--fields','Host,Username,Password'],trusted,
  #|                   stdin=subprocess.DEVNULL,stderr=subprocess.PIPE) as proc, socket.socket() as server:
  #|            for _ in range(16):
  #|                line = proc.stderr.readline(4096).strip()
  #|                require(line)
  #|                if line.startswith((b'http://',b'https://')):
  #|                    url = urlsplit(line.decode('ascii'))
  #|                    break
  #|            else:
  #|                raise ValueError()
  #|            form_address(url,proc.pid)
  #|            server.bind((loopback,0))
  #|            server.listen(2)
  #|            location = 'http://localhost:'+str(server.getsockname()[1])+'/'
  #|            if local:
  #|                check()
  #|                subprocess.run(['/usr/bin/open',location],check=True,timeout=5,env=clean,
  #|                               stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  #|            else:
  #|                rex_open(location,*app,viewer=True)
  #|            stage('optokens')
  #|            cookie = 'dockhand='+secrets.token_urlsafe(32)
  #|            authority = None
  #|            for _ in range(6):
  #|                with server.accept()[0] as conn:
  #|                    require(caller(conn,pid))
  #|                    check()
  #|                    seen = form_request(conn,url,proc,authority,cookie)
  #|                    if seen and authority:
  #|                        break
  #|                    authority = seen or authority
  #|            else:
  #|                raise ValueError()
  #|            server.close()
  #|            out,_ = proc.communicate(timeout=10)
  #|            require(proc.returncode==0 and json.loads(out)['secret']==args[0]+'/'+args[2])
  #|    finally:
  #|        signal.alarm(0)
  #|
  #|def tokens(*args,offline=False,env=trusted):
  #|    # A disappearing item must not turn get into an implicit sync.
  #|    prefix = ['/usr/bin/sandbox-exec','-p','(version 1)(allow default)(deny network*)'] if offline else []
  #|    return json.loads(subprocess.check_output([*prefix,'optokens',*args],env=env,
  #|                      stdin=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=30))
  #|
  #|def credential(host,entry,initial,delivery):
  #|    global fix
  #|    fix = 'Check optokens status and list. Keep the named static Secret unique. Resolve pending work separately.'
  #|    name,account = entry['service'],entry['account']
  #|    args = [name,'--account',account]
  #|    def matches(item):
  #|        return (item['service']==name and item['account']==account and item['kind']=='static'
  #|                and sorted(item['fields'])==['Host','Password','Username'])
  #|    def check_pending():
  #|        # A staged deletion disappears from list and loses its Secret name.
  #|        # Reject ambiguous titles as well as exact service/account matches.
  #|        ref = name+'/'+account
  #|        title = name if account=='default' else name+'.'+account
  #|        for change in tokens('status')['pending']:
  #|            require(change['secret']!=ref and change['item'] not in (title,ref))
  #|    def listed(env):
  #|        rows = tokens('list',offline=env is trusted,env=env)
  #|        found = [r for r in rows['secrets'] if r['service']==name and r['account']==account]
  #|        if found:
  #|            item, = found
  #|            require(matches(item))
  #|        return bool(found)
  #|    lock = os.open(root,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW)
  #|    try:
  #|        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
  #|        with tempfile.TemporaryDirectory() as tmp:
  #|            env = trusted
  #|            if not listed(env):
  #|                require(delivery,'Missing Secret. Check the registered name. For enrollment select --local or a full Rex client and block.')
  #|                check_pending()
  #|                # Check the vault from a separate empty Copy. Even a concurrent
  #|                # writer's pending changes cannot ride along on this sync.
  #|                config = Path(tmp)/'optokens'
  #|                config.mkdir()
  #|                for file in ('token','vault','site'):
  #|                    source = home/'.config'/'optokens'/file
  #|                    if source.exists():
  #|                        (config/file).symlink_to(source)
  #|                env = dict(trusted,XDG_CONFIG_HOME=tmp)
  #|                if not listed(env):
  #|                    env = trusted
  #|                    check_pending()
  #|                    require(not listed(env))
  #|                    enroll(args,delivery)
  #|                    require(listed(env))
  #|            item = tokens('get',*args,'--json',offline=True,env=env)
  #|    finally:
  #|        os.close(lock)
  #|    fix = 'Stop. Verify the exact Host, Username and Password in your registered static Secret. No login was attempted.'
  #|    fields = item['fields']
  #|    require(matches(item) and fields['Host']==host
  #|            and digest(fields['Username'])==initial['user'])
  #|    for key in ('Username','Password'):
  #|        require(0<len(fields[key].encode())<=63 and '\0' not in fields[key])
  #|    return dict(username=fields['Username'],password=fields['Password'])
