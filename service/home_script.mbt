///|
/// Runs after the UID switch. The canonical stream is a sequence of
/// JSON lines (path, private mode or directory, length) and counted bytes.
/// The same walk computes the review digest and verifies the destination.
let home_script : String =
  #|import fcntl,hashlib,json,os,re,shutil,stat,subprocess,sys,tempfile
  #|op=sys.argv[1]
  #|os.umask(0o077)
  #|os.chdir(os.environ['HOME'])
  #|home=os.stat('.')
  #|if op=='accept':
  #|    def call(*args):
  #|        return subprocess.check_output(args,stdin=subprocess.DEVNULL,timeout=5).decode().strip()
  #|    path=os.environ['HOME']+'/Library/Application Support/rex/server.sock'
  #|    login=call('/usr/bin/env','-u','DEV_PORT_BASE','/bin/zsh','-lc','cd && printf "%s:%s:%s" "$UID" "$PWD" "$DEV_PORT_BASE"')
  #|    r=json.loads(call('rex','--autostart=false','--timeout','1s','server','status','--json'))
  #|    network=r['tailscale']
  #|    sockets=call('lsof','-nP','-a','-u',str(os.getuid()),'-p',str(r['pid']),'-U','-Fn').splitlines()
  #|    if (login!=f"{os.getuid()}:{os.environ['HOME']}:{os.environ['DEV_PORT_BASE']}" or
  #|        r['endpoint']!='unix://'+path.replace(' ','%20') or not r['host_id'] or not r['instance_id'] or
  #|        'n'+path not in sockets or network['state']!='running' or not network['dns_name'] or
  #|        network['https']['state']!='available'): sys.exit(1)
  #|    print('accepted')
  #|    sys.exit()
  #|roots={'Documents','Desktop','Projects','Work','Pictures','Music','Movies','Downloads','.editorconfig'}
  #|hidden={'.editorconfig','.gitignore','.gitattributes'}
  #|def allowed(name):
  #|    n=name.casefold()
  #|    return (name not in ('','..','.') and '/' not in name and ':' not in name and
  #|        (not n.startswith('.') or name in hidden) and
  #|        not re.search(r'(credential|login.data|password|passwd|secret|token|keychain|api.?key|private.?key|id_(?:rsa|dsa|ecdsa|ed25519)|device.?id|machine.?id|host.?id|authorized_keys|cookie|auth\.json|\.pem$|\.key$|\.p12$|\.pfx$|\.kdbx$|\.ovpn$|\.keytab$|\.sock$)',n) and
  #|        n not in ('library','rex','tailscale','ssh','gnupg','node_modules'))
  #|def check(st):
  #|    if st.st_dev!=home.st_dev or st.st_uid!=os.getuid() or getattr(st,'st_flags',0)&0x40000000:
  #|        raise ValueError()
  #|def blocks(f,n):
  #|    tail=b''
  #|    while n:
  #|        b=f.read(min(n,262144))
  #|        if not b: raise EOFError()
  #|        if re.search(rb'-----BEGIN [^-\r\n]{0,64}PRIVATE KEY-----|(?:password|(?:access|refresh|id)[_-]?token|api[_-]?key|client[_-]?secret|authorization|device[_-]?id|machine[_-]?id)["\x27]?\s*[:=]\s*\S|https?://[^/\s]{1,128}@',tail+b,re.I):
  #|            raise ValueError()
  #|        tail=b[-256:]
  #|        yield b
  #|        n-=len(b)
  #|digest=hashlib.sha256()
  #|files=size=0
  #|def emit(b):
  #|    digest.update(b)
  #|    if op=='send': sys.stdout.buffer.write(b)
  #|def enter(parent):
  #|    os.fchdir(root)
  #|    for part in parent.split('/') if parent else ():
  #|        fd=os.open(part,os.O_DIRECTORY|os.O_NOFOLLOW|os.O_RDONLY)
  #|        check(os.fstat(fd))
  #|        os.fchdir(fd)
  #|        os.close(fd)
  #|root=os.open('.',os.O_RDONLY)
  #|def walk(parent):
  #|    global files,size
  #|    for name in sorted(os.listdir('.')):
  #|        if not parent and name not in roots: continue
  #|        path=os.path.join(parent,name)
  #|        st=os.lstat(name)
  #|        if stat.S_ISLNK(st.st_mode) or stat.S_ISSOCK(st.st_mode): raise ValueError()
  #|        if not allowed(name): continue
  #|        check(st)
  #|        directory=stat.S_ISDIR(st.st_mode)
  #|        if not directory and (not stat.S_ISREG(st.st_mode) or st.st_nlink!=1): raise ValueError()
  #|        mode=0o700 if directory or st.st_mode&0o100 else 0o600
  #|        if op=='compare' and stat.S_IMODE(st.st_mode)!=mode: raise ValueError()
  #|        n=-1 if directory else st.st_size
  #|        emit((json.dumps([path,mode,n])+'\n').encode())
  #|        if directory:
  #|            enter(path)
  #|            walk(path)
  #|            enter(parent)
  #|        else:
  #|            files+=1
  #|            size+=n
  #|            with os.fdopen(os.open(name,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK),'rb') as f:
  #|                if not os.path.samestat(os.fstat(f.fileno()),st): raise ValueError()
  #|                for b in blocks(f,n): emit(b)
  #|                if f.read(1): raise ValueError()
  #|def receive():
  #|    stream=sys.stdin.buffer
  #|    dirs={''}
  #|    for line in stream:
  #|        path,mode,n=json.loads(line)
  #|        parent,name=os.path.split(path)
  #|        if (parent not in dirs or not allowed(name) or (not parent and path not in roots) or
  #|            path!=os.path.join(parent,name) or mode not in (0o600,0o700) or n< -1): raise ValueError()
  #|        enter(parent)
  #|        if n==-1:
  #|            if not os.path.lexists(name): os.mkdir(name,0o700)
  #|            st=os.lstat(name)
  #|            check(st)
  #|            if not stat.S_ISDIR(st.st_mode) or stat.S_IMODE(st.st_mode)!=0o700: raise ValueError()
  #|            dirs.add(path)
  #|        elif os.path.lexists(name):
  #|            st=os.lstat(name)
  #|            check(st)
  #|            if not stat.S_ISREG(st.st_mode) or st.st_nlink!=1 or stat.S_IMODE(st.st_mode)!=mode: raise ValueError()
  #|            with os.fdopen(os.open(name,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK),'rb') as f:
  #|                for b in blocks(stream,n):
  #|                    if f.read(len(b))!=b: raise ValueError()
  #|                if f.read(1): raise ValueError()
  #|        else:
  #|            if shutil.disk_usage('.').free<n: raise OSError()
  #|            with tempfile.NamedTemporaryFile(dir='.',prefix='.incoming-') as f:
  #|                for b in blocks(stream,n): f.write(b)
  #|                f.flush()
  #|                os.fchmod(f.fileno(),mode)
  #|                os.fsync(f.fileno())
  #|                os.link(f.name,name)
  #|if op=='receive':
  #|    fcntl.flock(root,fcntl.LOCK_EX)
  #|    receive()
  #|elif op=='capacity':
  #|    print('enough' if shutil.disk_usage('.').free>=int(sys.argv[2]) else 'full')
  #|else:
  #|    walk('')
  #|    if op!='send': print(json.dumps(dict(files=str(files),bytes=str(size),hash=digest.hexdigest())))
