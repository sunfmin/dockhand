///|
let holder_bridge : String =
  #|import select, socket
  #|loopback = '127.0.0.1'
  #|
  #|def bridge(conn,reader,writer,ws=None,guard=None):
  #|    # Backpressure in either direction must still let the other side drain.
  #|    sock = conn.fileno()
  #|    for fd in (sock,reader,writer):
  #|        os.set_blocking(fd,False)
  #|    paths = {sock:writer,reader:sock}
  #|    buffers = {writer:b'',sock:b''}
  #|    check = 0
  #|    while paths or any(buffers.values()):
  #|        if guard and time.monotonic()>=check:
  #|            guard()
  #|            check = time.monotonic()+2
  #|        reads = [fd for fd,out in paths.items() if not buffers[out]]
  #|        # Bound queued pong replies without stopping input during a display update.
  #|        if ws and len(buffers[sock])>65536 and sock in reads:
  #|            reads.remove(sock)
  #|        writes = [fd for fd,b in buffers.items() if b]
  #|        ready,writable,_ = select.select(reads,writes,[],2 if guard else None)
  #|        for fd in writable:
  #|            buffers[fd] = buffers[fd][os.write(fd,buffers[fd]):]
  #|        for fd in ready:
  #|            block = os.read(fd,65536)
  #|            if block and ws and fd==sock:
  #|                ws.receive_data(block)
  #|                for event in ws.events():
  #|                    if isinstance(event,events.BytesMessage):
  #|                        buffers[writer] += event.data
  #|                    elif isinstance(event,events.Ping):
  #|                        buffers[sock] += ws.send(event.response())
  #|                    elif not isinstance(event,events.Pong):
  #|                        return
  #|            elif block:
  #|                buffers[paths[fd]] += ws.send(events.BytesMessage(data=block)) if ws else block
  #|            else:
  #|                paths.clear()
  #|                break
  #|
  #|def caller(conn,pid=None):
  #|    # Verify the connecting side, not our own accepted descriptor.
  #|    peer,here = conn.getpeername()[1],conn.getsockname()[1]
  #|    lines = subprocess.check_output(['/usr/sbin/lsof','-nP','-a','-iTCP:'+str(peer),
  #|        '-sTCP:ESTABLISHED','-Fpun'],env=clean,stderr=subprocess.DEVNULL,timeout=5,text=True).splitlines()
  #|    owner = None
  #|    for line in lines:
  #|        if line.startswith('p'):
  #|            owner = None
  #|            process = line[1:]
  #|        if line.startswith('u'):
  #|            owner = line[1:]
  #|        if line=='n%s:%d->%s:%d'%(loopback,peer,loopback,here):
  #|            return owner==str(uid) and (pid is None or process==str(pid))
  #|    return False

///|
let back_action : String =
  #|import errno, secrets, signal, time
  #|ssh = ['/usr/bin/ssh','-T','-a','-x','-o','BatchMode=yes','-o','StrictHostKeyChecking=yes',
  #|       '-o','UpdateHostKeys=no','-o','ControlMaster=no','-o','ControlPath=none','-o','ConnectTimeout=10']
  #|ssh_no_forward = [*ssh,'-o','ClearAllForwardings=yes']
  #|
  #|def receive(port):
  #|    # Fixed SSH peer command. Bind explicitly, independent of GatewayPorts.
  #|    require(os.getenv('SSH_CONNECTION') and not os.isatty(0))
  #|    with socket.socket() as server:
  #|        server.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
  #|        try:
  #|            server.bind((loopback,port))
  #|        except OSError as error:
  #|            if error.errno==errno.EADDRINUSE:
  #|                os.write(1,b'X')
  #|                return
  #|            raise
  #|        server.listen(1)
  #|        os.write(1,b'R')
  #|        if 0 in select.select([0,server],[],[])[0]:
  #|            return
  #|        conn,_ = server.accept()
  #|    with conn:
  #|        if not caller(conn):
  #|            return
  #|        os.write(1,b'C')
  #|        bridge(conn,0,1)
  #|
  #|def local_owner(number):
  #|    lines = subprocess.check_output(['/usr/sbin/lsof','-nP','-a','-iTCP:'+str(number),
  #|        '-sTCP:LISTEN','-Fpcun'],env=clean,stderr=subprocess.DEVNULL,timeout=5,text=True).splitlines()
  #|    def fields(key):
  #|        return [line[1:] for line in lines if line.startswith(key)]
  #|    require(fields('u')==[str(uid)] and fields('c')==['sshd'] and
  #|            fields('n')==[loopback+':'+str(number)])
  #|    pid, = fields('p')
  #|    return pid
  #|
  #|def transport(peer,port):
  #|    cmd = [*ssh_no_forward,'-F','/dev/null','-o','ServerAliveInterval=15','-o','ServerAliveCountMax=3',
  #|           peer,'dockhand','back','receive',str(port),'--authorize']
  #|    return subprocess.Popen(cmd,env=clean,stdin=subprocess.PIPE,stdout=subprocess.PIPE,
  #|                            stderr=subprocess.DEVNULL,start_new_session=True)
  #|
  #|def session(peer,port,local,owner,report,stop):
  #|    proc = transport(peer,port)
  #|    try:
  #|        reader = proc.stdout.fileno()
  #|        deadline = time.monotonic()+30
  #|        for expected in (b'R',b'C'):
  #|            while not select.select([reader],[],[],1)[0]:
  #|                if stop() or expected==b'R' and time.monotonic()>deadline:
  #|                    return False
  #|            code = os.read(reader,1)
  #|            if not code:
  #|                return False
  #|            require(code!=b'X','Remote port occupied. Keep its listener and review another assigned port.')
  #|            require(code==expected,'Check the peer Dockhand version and quiet noninteractive SSH startup.')
  #|            if stop():
  #|                return False
  #|            report('waiting' if code==b'R' else 'busy')
  #|        with socket.create_connection((loopback,local),timeout=5) as conn:
  #|            require(local_owner(local)==owner)
  #|            banner = b''
  #|            while len(banner)<8:
  #|                data = conn.recv(8-len(banner))
  #|                require(data)
  #|                banner += data
  #|            require(banner==b'SSH-2.0-')
  #|            os.write(proc.stdin.fileno(),banner)
  #|            try:
  #|                bridge(conn,reader,proc.stdin.fileno())
  #|            except ConnectionError:
  #|                pass
  #|        return True
  #|    finally:
  #|        proc.stdin.close()
  #|        proc.stdout.close()
  #|        try:
  #|            proc.wait(timeout=3)
  #|        except subprocess.TimeoutExpired:
  #|            proc.terminate()
  #|            proc.wait()
  #|
  #|def supervise(peer,port,local,report,stop):
  #|    global fix
  #|    while not stop():
  #|        fix = 'Check your dedicated public-key sshd on the specified loopback port and rerun dockhand back enable.'
  #|        owner = local_owner(local)
  #|        report('connecting')
  #|        if not session(peer,port,local,owner,report,stop) and not stop():
  #|            report('retrying')
  #|            for _ in range(10):
  #|                if stop():
  #|                    break
  #|                time.sleep(1)
  #|
  #|def number(text):
  #|    require(re.fullmatch('[1-9][0-9]{3,4}',text) and 1024<=int(text)<=65535)
  #|    return int(text)
  #|
  #|def command(args):
  #|    global fix
  #|    user = holder()
  #|    fix = 'Use dockhand back --help. Check your authorized accounts, assigned ports and private home.'
  #|    verb, *rest = args
  #|    if verb=='status' and not rest:
  #|        return login_status()
  #|    if verb in ('setup','remove'):
  #|        return login_change(user,verb,*rest)
  #|    if verb=='tunnel':
  #|        peer,value,apply = rest
  #|        require(apply=='--apply')
  #|        run_tunnel(peer,number(value))
  #|    if verb=='receive':
  #|        value,auth = rest
  #|        require(auth=='--authorize')
  #|        try:
  #|            receive(number(value))
  #|        except OSError:
  #|            sys.exit(1)
  #|        sys.exit(0)
  #|    enable = verb=='enable'
  #|    if enable:
  #|        peer,value,dest,auth = rest
  #|        require(re.fullmatch(r'[a-z_][a-z0-9_-]*@[a-zA-Z0-9][a-zA-Z0-9.-]*',peer))
  #|        local = number(dest)
  #|        require(auth in ('--dry-run','--authorize'))
  #|    else:
  #|        require(verb in ('status','revoke'))
  #|        value,*flags = rest
  #|        require(not flags or verb=='revoke' and (flags==['--dry-run'] or len(flags)==2 and flags[0]=='--confirm'))
  #|    port = number(value)
  #|    folder = root/'back'/value
  #|    state,request = folder/'status',folder/'revoke'
  #|    require(folder.resolve()==folder)
  #|    if enable and auth=='--authorize':
  #|        folder.mkdir(parents=True,exist_ok=True)
  #|    if not folder.exists():
  #|        running = False
  #|        lock = None
  #|    else:
  #|        require(folder.stat().st_uid==uid and not folder.stat().st_mode & 0o077)
  #|        lock = os.open(folder,os.O_RDONLY)
  #|        try:
  #|            fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
  #|            running = False
  #|        except BlockingIOError:
  #|            running = True
  #|    try:
  #|        if not enable:
  #|            if not running:
  #|                return dict(state='stopped',changed=False)
  #|            require(state.is_file() and not state.is_symlink(),'Starting. Retry dockhand back status '+value)
  #|            current = json.loads(state.read_bytes())
  #|            if request.is_file() and not request.is_symlink() and json.loads(request.read_bytes())==current['id']:
  #|                current.update(state='draining')
  #|            if verb=='revoke' and len(flags)==2:
  #|                require(flags[1]==current['id'],'Connection changed. Check dockhand back status '+value+' again.')
  #|                write(request,current['id'])
  #|                current.update(changed=current['state']!='draining',state='draining')
  #|            elif verb=='revoke':
  #|                current.update(confirm='dockhand back revoke '+value+' --confirm '+current['id'])
  #|            return current
  #|        require(not running,'Check dockhand back status '+value+' before starting another connection.')
  #|        plan = dict(peer=peer,port=port,local=local,undo=['dockhand back revoke '+value])
  #|        if auth=='--dry-run':
  #|            return dict(plan,changed=True)
  #|        token = secrets.token_hex(12)
  #|        stopping = False
  #|        def interrupt(*_):
  #|            nonlocal stopping
  #|            stopping = True
  #|        for sig in (signal.SIGINT,signal.SIGTERM,signal.SIGHUP):
  #|            signal.signal(sig,interrupt)
  #|        def stop():
  #|            return stopping or request.is_file() and not request.is_symlink() and json.loads(request.read_bytes())==token
  #|        def report(phase):
  #|            write(state,dict(plan,id=token,state=phase))
  #|        report('starting')
  #|        try:
  #|            supervise(peer,port,local,report,stop)
  #|        finally:
  #|            state.unlink()
  #|        return dict(state='stopped',changed=True)
  #|    finally:
  #|        if lock is not None:
  #|            os.close(lock)
