///|
let back_login : String =
  #|import plistlib
  #|agents = home/'Library/LaunchAgents'
  #|private = home/'.local/state/ssh-back'
  #|keys = home/'.ssh'
  #|legacy = keys/'ssh-back'
  #|domain = 'gui/'+str(uid)
  #|sshd = 'ssh-back.sshd'
  #|local_port = 2222
  #|host_key = private/'ssh_host_ed25519_key'
  #|ed25519 = rb'ssh-ed25519 [A-Za-z0-9+/]{68}'
  #|
  #|def installed():
  #|    # Python replaced Dockhand. Even an unversioned argv[0] may point
  #|    # straight into a keg that Homebrew will remove on upgrade.
  #|    path = Path(shutil.which(dockhand) or '').absolute()
  #|    require(path.name=='dockhand' and path.is_file() and os.access(path,os.X_OK))
  #|    real = path.resolve()
  #|    for parent in real.parents:
  #|        if parent.name=='Cellar':
  #|            for link in ('bin/dockhand','opt/dockhand/bin/dockhand'):
  #|                candidate = parent.parent/link
  #|                if candidate.resolve()==real:
  #|                    return str(candidate)
  #|            raise ValueError()
  #|    return str(path)
  #|
  #|def read(path):
  #|    require(path.resolve()==path and not path.is_symlink())
  #|    if path.exists():
  #|        require(path.is_file() and path.stat().st_uid==uid)
  #|        return path.read_bytes()
  #|    return b''
  #|
  #|def directory(path):
  #|    require(path.resolve()==path)
  #|    path.mkdir(parents=True,exist_ok=True)
  #|    require(path.stat().st_uid==uid)
  #|
  #|def authorize(peer,public):
  #|    path = keys/'authorized_keys'
  #|    marker = b' ssh-back:'+peer.encode()
  #|    old = read(path)
  #|    rest = b''.join(line for line in old.splitlines(True) if not line.rstrip(b'\r\n').endswith(marker))
  #|    line = b'from="127.0.0.1,::1",no-agent-forwarding '+public+marker+b'\n' if public else b''
  #|    if line+rest!=old:
  #|        write(path,line+rest)
  #|    if public:
  #|        path.chmod(0o600)
  #|
  #|def tunnel_label(peer):
  #|    require(re.fullmatch(r'(?:[a-zA-Z0-9_][a-zA-Z0-9_.-]*@)?[a-zA-Z0-9][a-zA-Z0-9_.-]*',peer))
  #|    return 'ssh-back.tunnel.'+re.sub('[^A-Za-z0-9.]','-',peer)
  #|
  #|def launch(*args):
  #|    return subprocess.run(['/bin/launchctl',*args],stdin=subprocess.DEVNULL,env=clean,
  #|        stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=5)
  #|
  #|def job(label):
  #|    p = launch('print',domain+'/'+label)
  #|    if p.returncode in (113,125):
  #|        return None
  #|    p.check_returncode()
  #|    fields = dict(re.findall(r'^\t(\w+) = (.*)$',p.stdout.decode(),re.M))
  #|    require(fields.get('path')==str(agents/(label+'.plist')))
  #|    return fields
  #|
  #|def agent_args(label):
  #|    plist = plistlib.loads(read(agents/(label+'.plist')))
  #|    require(plist['Label']==label)
  #|    return plist['ProgramArguments']
  #|
  #|def tunnel_info(label):
  #|    args = agent_args(label)
  #|    if len(args)==6 and args[1:3]==['back','tunnel'] and args[-1]=='--apply':
  #|        peer,value,runner = args[3],args[4],'dockhand'
  #|    elif len(args)==5 and args[0]=='/bin/bash' and args[2]=='--run':
  #|        peer,value,runner = args[3],args[4],'ssh-back.sh'
  #|    else:
  #|        require(args[0]=='/usr/bin/ssh' and '-R' in args)
  #|        bind,value,dest,target = args[args.index('-R')+1].split(':')
  #|        require(bind==dest==loopback and number(target)==local_port)
  #|        peer,runner = args[-1],'ssh'
  #|    require(tunnel_label(peer)==label)
  #|    return dict(peer=peer,port=number(value),runner=runner)
  #|
  #|def login_status():
  #|    def state(label):
  #|        record = job(label)
  #|        return record.get('state','unknown') if record else 'not loaded'
  #|    tunnels = [dict(tunnel_info(p.stem),state=state(p.stem))
  #|               for p in sorted(agents.glob('ssh-back.tunnel.*.plist'))]
  #|    return dict(sshd=state(sshd),tunnels=tunnels)
  #|
  #|def install_agent(label,argv,refresh=False):
  #|    path = agents/(label+'.plist')
  #|    plist = dict(Label=label,ProgramArguments=argv,RunAtLoad=True,KeepAlive=True,
  #|        ThrottleInterval=30,StandardErrorPath=str(private/(label+'.log')))
  #|    before = read(path)
  #|    current = job(label)
  #|    if current:
  #|        if not refresh and current.get('pid') and before and plistlib.loads(before)==plist:
  #|            return
  #|        launch('bootout',domain+'/'+label).check_returncode()
  #|    write(path,plistlib.dumps(plist))
  #|    for _ in range(5):
  #|        if launch('bootstrap',domain,str(path)).returncode==0:
  #|            return
  #|        time.sleep(1)
  #|    launch('bootstrap',domain,str(path)).check_returncode()
  #|
  #|def prepare_key(alias):
  #|    directory(keys)
  #|    keys.chmod(0o700)
  #|    if legacy.exists() and not private.exists():
  #|        directory(private.parent)
  #|        require(legacy.resolve()==legacy and legacy.is_dir() and legacy.stat().st_uid==uid)
  #|        legacy.rename(private)
  #|    directory(private)
  #|    private.chmod(0o700)
  #|    require(not host_key.is_symlink() and not host_key.with_suffix('.pub').is_symlink())
  #|    if not host_key.exists():
  #|        subprocess.check_output(['/usr/bin/ssh-keygen','-q','-t','ed25519','-N','','-C',
  #|            'ssh-back@'+alias,'-f',str(host_key)],env=clean,stderr=subprocess.DEVNULL,stdin=subprocess.DEVNULL,timeout=10)
  #|
  #|def peer_change(plan,user=''):
  #|    key = host_key if private.exists() else legacy/host_key.name
  #|    public = b' '.join(read(key.with_suffix('.pub')).split()[:2])
  #|    require(re.fullmatch(ed25519,public) or (not public and plan['action']=='remove'))
  #|    out = remote(plan['peer'],['/usr/bin/perl','-',plan['action'],plan['alias'],user,
  #|        public.decode(),str(plan['port'] or '')],peer_files)
  #|    link = re.fullmatch(rb'SYMLINK (config|known_hosts\.ssh-back)\n',out)
  #|    if link:
  #|        local = 'Local tunnel and grant removed. ' if plan['action']=='remove' else ''
  #|        require(False,local+f'On the peer ~/.ssh/{link[1].decode()} is a symlink. '
  #|                'Preserve its contents in a regular file owned by the peer account and retry.')
  #|    require(out!=b'CONFLICT\n','A different host key is pinned for this LocalHostName. '
  #|            'Keep that pin and use a distinct name for each Mac.')
  #|    return out
  #|
  #|def start_sshd(user):
  #|    directory(agents)
  #|    path = private/'sshd_config'
  #|    config = f'''Port {local_port}
  #|ListenAddress {loopback}
  #|HostKey "{host_key}"
  #|PidFile "{private}/sshd.pid"
  #|AuthorizedKeysFile .ssh/authorized_keys
  #|AuthenticationMethods publickey
  #|PubkeyAuthentication yes
  #|PasswordAuthentication no
  #|KbdInteractiveAuthentication no
  #|UsePAM no
  #|PermitRootLogin no
  #|AllowUsers {user}
  #|Subsystem sftp /usr/libexec/sftp-server
  #|'''.encode()
  #|    changed = read(path)!=config
  #|    if changed:
  #|        write(path,config)
  #|    daemon = '/usr/sbin/sshd'
  #|    subprocess.check_output([daemon,'-t','-f',str(path)],env=clean,stderr=subprocess.DEVNULL,timeout=5)
  #|    install_agent(sshd,[daemon,'-D','-f',str(path),'-E',str(private/'sshd.log')],refresh=changed)
  #|    for _ in range(10):
  #|        try:
  #|            if local_owner(local_port)==(job(sshd) or {}).get('pid'):
  #|                return
  #|        except subprocess.CalledProcessError:
  #|            pass
  #|        time.sleep(1)
  #|    raise ValueError()
  #|
  #|def occupied(peer,port):
  #|    require(False,f'Peer port {port} is in use. Leave its listener alone. '
  #|            f'Choose another assigned port with dockhand back setup {peer} --port N --apply.')
  #|
  #|def start_tunnel(exe,peer,alias,port):
  #|    global fix
  #|    label = tunnel_label(peer)
  #|    log = private/(label+'.log')
  #|    require(not log.is_symlink())
  #|    # Read just this start's stderr. An old conflict is not evidence now.
  #|    with log.open('ab+') as errors:
  #|        errors.seek(0,os.SEEK_END)
  #|        install_agent(label,[exe,'back','tunnel',peer,str(port),'--apply'])
  #|        fix = 'Check the peer login and ~/.local/state/ssh-back/'+log.name+'. Retry setup or run back remove.'
  #|        check = remote_command(peer,['ssh','-o','BatchMode=yes','-o','StrictHostKeyChecking=yes',
  #|            '-o','ConnectTimeout=5','-o','ControlPath=none',alias,'echo BACK-OK'])
  #|        report = b''
  #|        for attempt in range(15):
  #|            if attempt:
  #|                time.sleep(2)
  #|            with subprocess.Popen(check,env=ssh_env,stdin=subprocess.DEVNULL,
  #|                                  stdout=subprocess.PIPE,stderr=subprocess.DEVNULL) as proc:
  #|                try:
  #|                    # Allow both handshakes (10s + 5s) and command startup.
  #|                    # Poll the log even when the peer's SSH is still waiting.
  #|                    for _ in range(40):
  #|                        try:
  #|                            reply,_ = proc.communicate(timeout=.5)
  #|                        except subprocess.TimeoutExpired:
  #|                            reply = None
  #|                        report += errors.read()
  #|                        if b'remote port forwarding failed' in report:
  #|                            occupied(peer,port)
  #|                        if reply is not None:
  #|                            if remote_output(proc,reply)==b'BACK-OK\n':
  #|                                return
  #|                            break
  #|                finally:
  #|                    proc.kill()
  #|    raise ValueError()
  #|
  #|def setup(user,plan):
  #|    global fix
  #|    peer,alias = plan['peer'],plan['alias']
  #|    fix = 'Run setup from the installed dockhand binary or its Homebrew link.'
  #|    exe = installed()
  #|    fix = 'Check permissions on ~/.ssh and the host key in ~/.local/state/ssh-back.'
  #|    prepare_key(alias)
  #|    fix = 'Check batch SSH, host trust and the marked peer config. Set DEV_PORT_BASE or specify --port in your block (offset 0 to 96).'
  #|    out = peer_change(plan,user)
  #|    busy = re.fullmatch(rb'BUSY (\d+)\n',out)
  #|    if busy:
  #|        occupied(peer,number(busy[1].decode()))
  #|    require(out!=b'FULL\n','No free peer port in DEV_PORT_BASE + 0 to 96. Review unused assignments before retrying.')
  #|    result = re.fullmatch(rb'PORT (\d+)\nPUBKEY ('+ed25519+rb')\n',out)
  #|    require(result)
  #|    port = number(result[1].decode())
  #|    require(plan['port'] in (None,port))
  #|    fix = 'Check your GUI login, 127.0.0.1:2222 and ~/.local/state/ssh-back/sshd.log. Retry setup or run back remove.'
  #|    start_sshd(user)
  #|    fix = 'Check ~/.ssh/authorized_keys and your login jobs. Retry setup or run back remove.'
  #|    authorize(peer,result[2])
  #|    start_tunnel(exe,peer,alias,port)
  #|    return dict(plan,port=port,ssh='ssh '+alias)
  #|
  #|def remove_agent(label):
  #|    path = agents/(label+'.plist')
  #|    if job(label):
  #|        require(path.exists())
  #|        launch('bootout',domain+'/'+label).check_returncode()
  #|    path.unlink(missing_ok=True)
  #|
  #|def remove_login(plan,label):
  #|    global fix
  #|    peer = plan['peer']
  #|    fix = 'Check the local login jobs and authorized_keys. Retry removal before disconnecting.'
  #|    remove_agent(label)
  #|    authorize(peer,None)
  #|    (private/(label+'.log')).unlink(missing_ok=True)
  #|    if not any(agents.glob('ssh-back.tunnel.*.plist')):
  #|        remove_agent(sshd)
  #|    fix = ('Local tunnel and grant removed. Peer unreachable or cleanup unconfirmed. '
  #|           f'Retry dockhand back remove {peer} --apply to clear its alias and pin.')
  #|    require(peer_change(plan)==b'REMOVED\n')
  #|    return dict(plan,remote_removed=True)
  #|
  #|def login_change(user,verb,peer,*options):
  #|    label = tunnel_label(peer)
  #|    port = mode = None
  #|    args = iter(options)
  #|    for option in args:
  #|        name,equals,value = option.partition('=')
  #|        if verb=='setup' and name=='--port':
  #|            require(port is None,'Specify --port once.')
  #|            port = number(value if equals else next(args,''))
  #|        else:
  #|            require(mode is None and option in ('--dry-run','--apply'),'Use just --dry-run or --apply.')
  #|            mode = option
  #|    alias = subprocess.check_output(['/usr/sbin/scutil','--get','LocalHostName'],
  #|        env=clean,stderr=subprocess.DEVNULL,timeout=5).decode('ascii').strip().lower()
  #|    require(re.fullmatch('[a-z0-9][a-z0-9-]*',alias) and re.fullmatch('[a-zA-Z0-9_][a-zA-Z0-9_.-]*',user))
  #|    plan = dict(peer=peer,alias=alias,port=port,local=local_port,action=verb,applied=mode=='--apply')
  #|    if verb=='setup':
  #|        plan.update(undo=['dockhand back remove '+peer+' --apply'])
  #|    if not plan['applied']:
  #|        return plan
  #|    # One user owns both the shared daemon and all the grant lines.
  #|    lock = os.open(home,os.O_RDONLY)
  #|    try:
  #|        fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
  #|        require(agents.resolve()==agents and private.resolve()==private)
  #|        if (agents/(label+'.plist')).exists():
  #|            require(tunnel_info(label)['peer']==peer,'Another peer uses this login label. Check dockhand back status.')
  #|        if (agents/(sshd+'.plist')).exists():
  #|            args = agent_args(sshd)
  #|            require(args[:3]==['/usr/sbin/sshd','-D','-f'] and Path(args[3]).parent in (private,legacy))
  #|        return setup(user,plan) if verb=='setup' else remove_login(plan,label)
  #|    finally:
  #|        os.close(lock)
