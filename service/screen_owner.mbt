///|
let screen_owner : String =
  #|from contextlib import contextmanager
  #|
  #|def digest(text):
  #|    return hashlib.sha256(text.encode()).hexdigest()
  #|
  #|def locked_cycle(row):
  #|    stamp = row.get('CGSSessionScreenLockedTime')
  #|    pid = row.get('kCGSSessionSecureInputPID')
  #|    if lock_state(row)=='locked' and all(type(n) is int and n>0 for n in (stamp,pid)):
  #|        code,data = read('/bin/ps','-ww','-p',str(pid),'-o','uid=,comm=')
  #|        window = b'/System/Library/CoreServices/loginwindow.app/Contents/MacOS/loginwindow'
  #|        if code==0 and data.strip().split(None,1)==[str(uid).encode(),window]:
  #|            return dict(stamp=digest(str(stamp)),secure=digest(str(pid)))
  #|
  #|def same_lock(row,prior):
  #|    cycle = row.get('cycle')
  #|    require(row['lock']=='locked' and isinstance(cycle,dict)
  #|            and all(re.fullmatch('[0-9a-f]{64}',cycle.get(k,'')) for k in ('stamp','secure'))
  #|            and cycle==prior.get('cycle'),
  #|            'Stop. Verify the same locked console and secure loginwindow. Update both Dockhand binaries. No retry.')
  #|
  #|def identity():
  #|    row = session()
  #|    account = pwd.getpwuid(uid).pw_name
  #|    number = row.get('kCGSSessionIDKey')
  #|    require(type(number) is int and number>0 and row.get('kCGSSessionUserNameKey',account)==account)
  #|    def identifier(field,*cmd):
  #|        code,data = read(*cmd)
  #|        require(code==0)
  #|        value, = re.findall(field+r'([0-9a-fA-F-]{36})',data.decode())
  #|        return value.lower()
  #|    machine = identifier(r'"IOPlatformUUID" = "','/usr/sbin/ioreg','-rd1','-c','IOPlatformExpertDevice')
  #|    guid = identifier('','/usr/bin/dsmemberutil','getuuid','-u',str(uid))
  #|    pin = digest(f'{machine}/{guid}/{uid}/{account}')
  #|    boot = identifier('','/usr/sbin/sysctl','-n','kern.bootsessionuuid')
  #|    return dict(pin=pin,uid=uid,user=digest(account),session=digest(f'{boot}/{number}'),lock=lock_state(row),cycle=locked_cycle(row))
  #|
  #|def own_screen(action):
  #|    global fix
  #|    fix = 'Check your own completed console login, local directory account and Screen Sharing on the target Mac.'
  #|    if action=='screen-id':
  #|        return identity()
  #|    require(os.getenv('SSH_CONNECTION') and not os.isatty(0))
  #|    before = identity()
  #|    with socket.create_connection((loopback,5900),timeout=5) as conn:
  #|        banner = read_exact(conn,12)
  #|        require(launch('system/com.apple.screensharing')=='running')
  #|        login = verify(identity(),before,before)
  #|        if login['cycle']!=before['cycle']:
  #|            login['cycle'] = None
  #|        print(json.dumps(login),flush=True)
  #|        os.write(1,banner)
  #|        bridge(conn,0,1,guard=lambda:verify(identity(),login,login))
  #|    sys.exit(0)
  #|
  #|def ssh_route(host,number):
  #|    require(dns(host) and host.isascii() and number.isdecimal() and 1<=int(number)<=65535)
  #|    with socket.create_connection((loopback,int(number)),timeout=5) as conn:
  #|        socks(conn,host,True,22)
  #|        bridge(conn,0,1)
  #|    sys.exit(0)
  #|
  #|@contextmanager
  #|def registration(host,route,unlock):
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
  #|        require(entry['route']==route and re.fullmatch('[0-9a-f]{64}',entry['pin'])
  #|                and type(entry['uid']) is int and entry['uid']>=501
  #|                and re.fullmatch('ssh-ed25519 [A-Za-z0-9+/]{68}',entry['key']))
  #|        for k in ('service','account'):
  #|            require(re.fullmatch('[a-zA-Z0-9][a-zA-Z0-9._-]{0,127}',entry[k]))
  #|        fcntl.flock(file, (fcntl.LOCK_EX if unlock else fcntl.LOCK_SH) | fcntl.LOCK_NB)
  #|        yield entry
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
  #|            re.fullmatch('[0-9a-f]{64}',row['user']) and re.fullmatch('[0-9a-f]{64}',row['session']) and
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
  #|    with subprocess.Popen(args,env=env,stdout=subprocess.PIPE,bufsize=0,
  #|                          stderr=kw.pop('stderr',subprocess.DEVNULL),**kw) as proc:
  #|        try:
  #|            yield proc
  #|        finally:
  #|            if proc.poll() is None:
  #|                proc.terminate()
  #|                try:
  #|                    proc.wait(timeout=2)
  #|                except subprocess.TimeoutExpired:
  #|                    proc.kill()
  #|
  #|trusted = dict(clean,PATH=os.getenv('PATH',system))
  #|
  #|def registered_screen(host,route,port,action,approval):
  #|    global fix
  #|    fix = 'Use --login-once [--unlock-once] --hold SECONDS (1 to 900) or --resume SESSION --client FULL_ID --block FULL_BLOCK_ID.'
  #|    manual = action=='--resume'
  #|    unlock = not manual and approval[:1]==['--unlock-once']
  #|    if unlock:
  #|        approval = approval[1:]
  #|    if manual:
  #|        session,*delivery = approval
  #|        require(re.fullmatch('[0-9a-f]{64}',session))
  #|        app = destination(delivery)
  #|    else:
  #|        flag,seconds,*delivery = approval
  #|        require(flag=='--hold' and re.fullmatch('[1-9][0-9]{0,2}',seconds) and int(seconds)<=900)
  #|        require(not (unlock and delivery),'Enroll separately with --login-once. Use --unlock-once only with an existing Secret.')
  #|        require(delivery in ([],['--local']) or destination(delivery))
  #|    for sig in (signal.SIGTERM,signal.SIGHUP,signal.SIGINT):
  #|        signal.signal(sig,signal.default_int_handler)
  #|    signal.signal(signal.SIGALRM,expired)
  #|    require(manual or not os.getenv('OP_SERVICE_ACCOUNT_TOKEN') and
  #|            os.getenv('XDG_CONFIG_HOME',str(home/'.config'))==str(home/'.config'),
  #|            'Use the holder’s default optokens configuration in ~/.config/optokens. Check optokens doctor.')
  #|    with registration(host,route,unlock) as entry, tempfile.TemporaryDirectory() as folder:
  #|        ssh = ssh_command(host,port,entry,folder)
  #|        initial = observe_peer(ssh,entry)
  #|        if unlock:
  #|            same_lock(initial,initial)
  #|        reference = digest(host+'/'+initial['pin']+'/'+initial['session'])
  #|        if manual:
  #|            require(session==reference,'Stop. The registered host or original console session changed.')
  #|        else:
  #|            files = viewer_files()
  #|            secret = credential(host,entry,initial,delivery)
  #|        def connect(conn=None,ws=None):
  #|            global fix
  #|            fix = 'Verify the same SSH host and system Screen Sharing service. Check allowed users on the target.'
  #|            signal.alarm(30)
  #|            try:
  #|                with child(ssh+['screen-stream'],trusted,stdin=subprocess.PIPE) as peer:
  #|                    live = verify(json.loads(peer.stdout.readline(1024)),entry,initial)
  #|                    if unlock:
  #|                        same_lock(live,initial)
  #|                    if manual:
  #|                        signal.alarm(900)
  #|                        bridge(conn,peer.stdout.fileno(),peer.stdin.fileno(),ws)
  #|                        return dict(stage='closed')
  #|                    return authenticate(files,peer,secret,ssh,entry,live,int(seconds),unlock)
  #|            finally:
  #|                signal.alarm(0)
  #|        try:
  #|            result = view(host,port,*app,resume=connect) if manual else connect()
  #|        except KeyboardInterrupt:
  #|            result = dict(stage='stopped')
  #|        finally:
  #|            saved = fix
  #|            disconnected = after_close(ssh,entry,initial)
  #|            fix = saved
  #|        if result.get('reason') in ('handoff','lost') or result.get('lock') in ('locked','unknown','relocked'):
  #|            result['next'] = takeover(reference)
  #|        if 'lock' in result:
  #|            result['last_connected'] = result.pop('lock')
  #|        return dict(result,lock=disconnected)
  #|
  #|def takeover(reference):
  #|    return ('Verify the desktop yourself. For a separate lock or hardware prompt use the console or repeat '
  #|            'the same host and route with --resume '+reference+' --client FULL_ID --block FULL_BLOCK_ID. '
  #|            'Confirm the original Mac and user before any input.')
  #|
  #|def after_close(ssh,entry,initial):
  #|    try:
  #|        lock = observe_peer(ssh,entry,initial)['lock']
  #|        if lock!='locked':
  #|            time.sleep(6)
  #|            lock = observe_peer(ssh,entry,initial)['lock']
  #|    except (Exception,KeyboardInterrupt):
  #|        lock = 'unknown'
  #|    print(json.dumps(dict(stage='disconnected',lock=lock)),flush=True)
  #|    return lock
  #|
  #|def watch_desktop(client,peer,ssh,entry,live,hold,account=None):
  #|    previous = None
  #|    deadline = time.monotonic()+hold
  #|    submitted = False
  #|    reason = 'expired'
  #|    signal.alarm(hold)
  #|    try:
  #|        if account:
  #|            until = min(deadline,time.monotonic()+18)
  #|            signal.setitimer(signal.ITIMER_REAL,max(0.001,until-time.monotonic()))
  #|            same_lock(observe_peer(ssh,entry,live),live)
  #|            unlock_screen(client,peer,ssh,entry,live,account,until)
  #|            # Once released, a lost receipt cannot prove that nothing was sent.
  #|            submitted = None
  #|            client_event(client,peer,b'submitted')
  #|            submitted = True
  #|            stage('submitted')
  #|            signal.setitimer(signal.ITIMER_REAL,max(0.001,deadline-time.monotonic()))
  #|            # Give loginwindow one second to consume Return before observing.
  #|            time.sleep(1)
  #|        while time.monotonic()<deadline:
  #|            current = observe_peer(ssh,entry,live)
  #|            if peer.poll() is not None or client.poll() is not None:
  #|                reason = 'lost'
  #|                break
  #|            lock = current['lock']
  #|            if lock!=previous:
  #|                changed = submitted and current.get('cycle') and current['cycle']['stamp']!=live['cycle']['stamp']
  #|                previous = 'relocked' if lock=='locked' and (previous=='unlocked' or changed) else lock
  #|                event = dict(stage='desktop',lock=previous)
  #|                if lock=='unknown':
  #|                    event['next'] = takeover(digest(ssh[-2]+'/'+entry['pin']+'/'+live['session']))
  #|                print(json.dumps(event),flush=True)
  #|                if lock=='locked':
  #|                    reason = 'handoff'
  #|                    break
  #|            left = deadline-time.monotonic()
  #|            if left<=0:
  #|                break
  #|            if select.select([client.stdout],[],[],min(5,left))[0]:
  #|                reason = 'lost'
  #|                break
  #|    except (OSError,ValueError,subprocess.SubprocessError):
  #|        if time.monotonic()<deadline:
  #|            if not account:
  #|                raise
  #|            reason = 'lost' if submitted is not False or peer.poll() is not None or client.poll() is not None else 'handoff'
  #|    finally:
  #|        signal.alarm(0)
  #|    result = dict(stage='closed',reason=reason,lock=previous or 'unknown')
  #|    if account:
  #|        result['submitted'] = submitted
  #|    return result
