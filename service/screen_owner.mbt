///|
let screen_owner : String =
  #|from contextlib import contextmanager
  #|
  #|def digest(text):
  #|    return hashlib.sha256(text.encode()).hexdigest()
  #|
  #|def identity():
  #|    account = holder()
  #|    require(status()['console']=='self' and launch(f'gui/{uid}')=='present')
  #|    row = console_session(strict=True)
  #|    session = row.get('kCGSSessionIDKey')
  #|    require(type(session) is int and session>0)
  #|    def identifier(field,*cmd):
  #|        code,data = read(*cmd)
  #|        require(code==0)
  #|        value, = re.findall(field+r'([0-9a-fA-F-]{36})',data.decode())
  #|        return value.lower()
  #|    machine = identifier(r'"IOPlatformUUID" = "','/usr/sbin/ioreg','-rd1','-c','IOPlatformExpertDevice')
  #|    guid = identifier('','/usr/bin/dsmemberutil','getuuid','-u',str(uid))
  #|    pin = digest(f'{machine}/{guid}/{uid}/{account}')
  #|    return dict(pin=pin,uid=uid,user=digest(account),session=session,lock=lock_state(row))
  #|
  #|def own_screen(action):
  #|    global fix
  #|    fix = 'Check your own completed console login, local directory account and Screen Sharing on the target Mac.'
  #|    if action=='screen-id':
  #|        return identity()
  #|    require(os.getenv('SSH_CONNECTION') and not os.isatty(0))
  #|    identity()
  #|    with socket.create_connection((loopback,5900),timeout=5) as conn:
  #|        banner = read_exact(conn,12)
  #|        require(launch('system/com.apple.screensharing')=='running')
  #|        print(json.dumps(identity()),flush=True)
  #|        os.write(1,banner)
  #|        bridge(conn,0,1)
  #|    sys.exit(0)
  #|
  #|def ssh_route(host,number):
  #|    require(dns(host) and host.isascii() and number.isdecimal() and 1<=int(number)<=65535)
  #|    with socket.create_connection((loopback,int(number)),timeout=5) as conn:
  #|        socks(conn,host,True,22)
  #|        bridge(conn,0,1)
  #|    sys.exit(0)
  #|
  #|def registration(host,route):
  #|    global fix
  #|    fix = 'Check the private registration for this full DNS name, route, SSH key and account. See dockhand here --help.'
  #|    folder = root/'screens'
  #|    path = folder/(host+'.json')
  #|    require(path.resolve(strict=True)==path)
  #|    for directory in (root,folder):
  #|        info = directory.stat()
  #|        require(info.st_uid==uid and not info.st_mode & 0o022)
  #|    with os.fdopen(os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK)) as file:
  #|        info = os.fstat(file.fileno())
  #|        require(stat.S_ISREG(info.st_mode) and info.st_nlink==1 and info.st_uid==uid and not info.st_mode & 0o077)
  #|        entry = json.load(file)
  #|    require(entry['route']==route and re.fullmatch('[0-9a-f]{64}',entry['pin'])
  #|            and type(entry['uid']) is int and entry['uid']>=501
  #|            and re.fullmatch('ssh-ed25519 [A-Za-z0-9+/]{68}',entry['key']))
  #|    for k in ('service','account'):
  #|        require(re.fullmatch('[a-zA-Z0-9][a-zA-Z0-9._-]{0,127}',entry[k]))
  #|    return entry
  #|
  #|def ssh_command(host,port,entry,folder):
  #|    known = Path(folder)/'known_hosts'
  #|    known.write_text(host+' '+entry['key']+'\n')
  #|    args = ['/usr/bin/ssh','-F','/dev/null','-T','-a','-x','-o','BatchMode=yes',
  #|            '-o','StrictHostKeyChecking=yes','-o','UpdateHostKeys=no','-o','GlobalKnownHostsFile=/dev/null',
  #|            '-o','UserKnownHostsFile='+str(known),'-o','ClearAllForwardings=yes','-o','ConnectTimeout=8',
  #|            '-o','ServerAliveInterval=5','-o','ServerAliveCountMax=2']
  #|    if port:
  #|        args += ['-o',f'ProxyCommand=dockhand here screen-route {host} {port}']
  #|    return args+[host,'exec "$HOME/.local/bin/dockhand" here']
  #|
  #|def verify(row,entry,prior=None):
  #|    require(row['uid']==entry['uid'] and row['pin']==entry['pin'] and
  #|            re.fullmatch('[0-9a-f]{64}',row['user']) and type(row['session']) is int and
  #|            row['lock'] in ('locked','unlocked','unknown') and
  #|            (not prior or all(row[k]==prior[k] for k in ('session','user'))),
  #|            'Stop. Recheck the registered Mac, short account name, UID and original console login.')
  #|    return row
  #|
  #|def observe_peer(ssh,entry,prior=None):
  #|    global fix
  #|    fix = 'Verify the pinned SSH key, selected route and quiet batch SSH. Install the trusted target binary at ~/.local/bin/dockhand and run ~/.local/bin/dockhand here screen-id.'
  #|    data = subprocess.check_output(ssh+['screen-id'],env=trusted,stdin=subprocess.DEVNULL,
  #|                                   stderr=subprocess.DEVNULL,timeout=12)
  #|    return verify(json.loads(data),entry,prior)
  #|
  #|@contextmanager
  #|def child(args,env=clean,**kw):
  #|    proc = subprocess.Popen(args,env=env,stdout=subprocess.PIPE,bufsize=0,
  #|                            stderr=kw.pop('stderr',subprocess.DEVNULL),**kw)
  #|    try:
  #|        yield proc
  #|    finally:
  #|        if proc.poll() is None:
  #|            proc.terminate()
  #|            try:
  #|                proc.wait(timeout=2)
  #|            except subprocess.TimeoutExpired:
  #|                proc.kill()
  #|        proc.wait()
  #|        for pipe in (proc.stdin,proc.stdout,proc.stderr):
  #|            if pipe:
  #|                pipe.close()
  #|
  #|trusted = dict(clean,PATH=os.getenv('PATH',system))
  #|
  #|def login_once(host,route,port,approval):
  #|    global fix
  #|    require(approval in ([],['--local']) or destination(approval))
  #|    for sig in (signal.SIGTERM,signal.SIGHUP,signal.SIGINT):
  #|        signal.signal(sig,signal.default_int_handler)
  #|    signal.signal(signal.SIGALRM,expired)
  #|    require(not os.getenv('OP_SERVICE_ACCOUNT_TOKEN') and not os.getenv('XDG_CONFIG_HOME'),
  #|            'Use the holder’s default optokens configuration in ~/.config/optokens. Check optokens doctor.')
  #|    entry = registration(host,route)
  #|    files = viewer_files()
  #|    with tempfile.TemporaryDirectory() as folder:
  #|        ssh = ssh_command(host,port,entry,folder)
  #|        initial = observe_peer(ssh,entry)
  #|        secret = credential(host,entry,initial,approval)
  #|        fix = 'Verify the same SSH host and system Screen Sharing service. Check allowed users on the target.'
  #|        signal.alarm(30)
  #|        try:
  #|            with child(ssh+['screen-stream'],trusted,stdin=subprocess.PIPE) as peer:
  #|                live = verify(json.loads(peer.stdout.readline(1024)),entry,initial)
  #|                return authenticate(files,peer,secret,ssh,entry,live)
  #|        finally:
  #|            signal.alarm(0)
