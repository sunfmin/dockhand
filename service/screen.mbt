///|
let screen_action : String =
  #|import ipaddress, signal
  #|
  #|def dns(name):
  #|    return (len(name)<=253 and '.' in name and name.rsplit('.',1)[1][:1].isalpha() and
  #|            all(re.fullmatch('[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?',label)
  #|                for label in name.split('.')))
  #|
  #|def tailhopper(path,host):
  #|    global fix
  #|    fix = 'Check your own regular tailhopper.json in your home and its array of networks.'
  #|    require(path.name=='tailhopper.json' and path.is_relative_to(home) and path.resolve()==path)
  #|    with os.fdopen(os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK),'rb') as f:
  #|        info = os.fstat(f.fileno())
  #|        require(stat.S_ISREG(info.st_mode) and info.st_uid==uid and not info.st_mode & 0o022)
  #|        rows = json.load(f)
  #|    require(isinstance(rows,list))
  #|    ports = []
  #|    for row in rows:
  #|        require(isinstance(row,dict) and type(row.get('user_enabled')) is bool)
  #|        suffix = row.get('claimed_magic_dns_suffix')
  #|        if row['user_enabled'] and suffix:
  #|            suffix = suffix.lower().removeprefix('.').removesuffix('.')
  #|            require(dns(suffix))
  #|            if host.endswith('.'+suffix):
  #|                ports.append(row.get('socks_port'))
  #|    require(len(ports)==1,'Check that exactly one enabled Tailhopper network claims a matching MagicDNS suffix.')
  #|    return ports[0]
  #|
  #|def read_exact(conn,n):
  #|    data = b''
  #|    while len(data)<n:
  #|        part = conn.recv(n-len(data))
  #|        require(part)
  #|        data += part
  #|    return data
  #|
  #|def socks(conn,host):
  #|    global fix
  #|    fix = 'Check the local SOCKS5 greeting and no-auth method.'
  #|    conn.sendall(b'\x05\x01\x00')
  #|    require(read_exact(conn,2)==b'\x05\x00')
  #|    fix = 'Check SOCKS5 CONNECT for the full MagicDNS name, selected tailnet and TCP 5900 access.'
  #|    conn.sendall(b'\x05\x01\x00\x03'+bytes([len(host)])+host.encode()+(5900).to_bytes(2,'big'))
  #|    reply = read_exact(conn,4)
  #|    require(reply[:3]==b'\x05\x00\x00')
  #|    size = read_exact(conn,1)[0] if reply[3]==3 else {1:4,4:16}.get(reply[3])
  #|    require(size)
  #|    read_exact(conn,size+2)
  #|
  #|def screen_peer(host,port,client=None):
  #|    global fix
  #|    fix = ('Check the SOCKS5 listener on this Mac at 127.0.0.1.' if port else
  #|           'Check direct DNS, routing and TCP 5900 access on this Mac.')
  #|    def expired(*_):
  #|        raise TimeoutError()
  #|    signal.signal(signal.SIGALRM,expired)
  #|    signal.alarm(10)
  #|    try:
  #|        with socket.create_connection((loopback,port) if port else (host,5900),timeout=10) as conn:
  #|            if port:
  #|                socks(conn,host)
  #|            fix = 'Missing or invalid RFB greeting. Check Screen Sharing on the authorized Mac.'
  #|            banner = read_exact(conn,12)
  #|            require(re.fullmatch(rb'RFB [0-9]{3}\.[0-9]{3}\n',banner))
  #|            signal.alarm(0)
  #|            event = dict(stage='rfb',banner=banner[:-1].decode())
  #|            if client is None:
  #|                return event
  #|            fix = 'Screen Sharing transport interrupted. Check the route and reconnect.'
  #|            client.sendall(banner)
  #|            print(json.dumps(event),flush=True)
  #|            bridge(client,conn.fileno(),conn.fileno())
  #|            return dict(stage='closed')
  #|    finally:
  #|        signal.alarm(0)
  #|
  #|def launch(url):
  #|    global fix
  #|    fix = 'Check Apple Screen Sharing on this Mac and retry here screen from the foreground terminal.'
  #|    subprocess.run(['/usr/bin/open','-a','/System/Applications/Utilities/Screen Sharing.app',url],
  #|                   env=clean,check=True,timeout=10,stdin=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
  #|
  #|def share(host,port,auto_open):
  #|    global fix
  #|    fix = 'Check local loopback access and retry here screen.'
  #|    with socket.socket() as server:
  #|        server.bind((loopback,0))
  #|        server.listen(1)
  #|        server.settimeout(60)
  #|        url = 'vnc://127.0.0.1:'+str(server.getsockname()[1])
  #|        if auto_open:
  #|            launch(url)
  #|        print(json.dumps(dict(stage='listening',url=url,scope='same Mac and account only',wait_seconds=60,
  #|                              stop='One connection. Close Screen Sharing or press Ctrl-C.')),flush=True)
  #|        fix = 'No local Screen Sharing connection within 60 seconds. Retry on the same Mac.'
  #|        client,_ = server.accept()
  #|    with client:
  #|        fix = 'Check that Screen Sharing is running under this account and lsof can verify it.'
  #|        require(caller(client))
  #|        return screen_peer(host,port,client)
  #|
  #|def screen(args):
  #|    global fix
  #|    fix = 'Use here screen HOST with one route and --probe, --local or --url-only. See dockhand here --help.'
  #|    host,*route,action = args
  #|    direct = route==['--direct']
  #|    require(action in ('--probe','--local') or action=='--url-only' and not direct)
  #|    require(host.isascii() and '%' not in host)
  #|    host = host.lower().removesuffix('.')
  #|    authority = host
  #|    port = None
  #|    if not dns(host):
  #|        require(direct)
  #|        ip = ipaddress.ip_address(host)
  #|        authority = '['+str(ip)+']' if ip.version==6 else str(ip)
  #|    if action=='--local':
  #|        require(status()['desktop'],'On the viewing Mac verify dockhand here status shows desktop true in foreground Terminal. '
  #|                'Rerun dockhand here screen '+host+' with its route and --local. For a proxy on that same Mac use --url-only to connect manually.')
  #|    if not direct:
  #|        flag,value = route
  #|        if flag=='--tailhopper':
  #|            port = tailhopper(Path(value),host)
  #|        else:
  #|            require(flag=='--socks-port' and re.fullmatch('[1-9][0-9]{0,4}',value))
  #|            port = int(value)
  #|        require(type(port) is int and 1<=port<=65535,'Check your loopback SOCKS5 port (1-65535).')
  #|    try:
  #|        if action=='--probe':
  #|            return screen_peer(host,port)
  #|        if port:
  #|            signal.signal(signal.SIGINT,signal.default_int_handler)
  #|            try:
  #|                return share(host,port,action=='--local')
  #|            except KeyboardInterrupt:
  #|                return dict(stage='stopped')
  #|        url = 'vnc://'+authority+':5900'
  #|        launch(url)
  #|        return dict(stage='requested',url=url)
  #|    except (TimeoutError,socket.timeout,subprocess.TimeoutExpired):
  #|        fix = 'Timeout. '+fix
  #|        raise
