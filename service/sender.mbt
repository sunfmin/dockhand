///|
let sender_action : String =
  #|import secrets, signal
  #|
  #|def temporary_sender(directory):
  #|    code,data = read('/usr/bin/getconf','DARWIN_USER_TEMP_DIR')
  #|    require(code==0)
  #|    base = Path(data.decode().rstrip('\n'))
  #|    if base.is_relative_to('/var/folders'):
  #|        base = Path('/private')/base.relative_to('/')
  #|    require(base.is_relative_to('/private/var/folders') and base.name=='T' and base.resolve(strict=True)==base
  #|            and directory.parent==base and re.fullmatch(r'BoltDisplay-check\.[A-Za-z0-9]{6}',directory.name))
  #|    for part in (base,directory):
  #|        info = part.lstat()
  #|        require(stat.S_ISDIR(info.st_mode) and info.st_uid==uid and stat.S_IMODE(info.st_mode)==0o700)
  #|    return base
  #|
  #|def sender(name,expected):
  #|    global fix
  #|    fix = 'Verify your canonical private boltdisplay executable, signature and independently approved SHA-256. Stop on any change.'
  #|    path,info = owned_file(name)
  #|    require(path.name=='boltdisplay' and info.st_nlink==1
  #|            and all(c.isprintable() for c in name) and not info.st_mode & 0o6000)
  #|    base = home if path.is_relative_to(home) else temporary_sender(path.parent)
  #|    parents = []
  #|    for parent in path.parents:
  #|        meta = parent.stat()
  #|        require(meta.st_uid in (0,uid) and not meta.st_mode & 0o022)
  #|        parents.append((meta.st_dev,meta.st_ino))
  #|        if parent==base:
  #|            break
  #|    with path.open('rb') as f:
  #|        data = f.read(128*1024*1024+1)
  #|    require(len(data)<=128*1024*1024 and data[:4] in (b'\xcf\xfa\xed\xfe',b'\xca\xfe\xba\xbe')
  #|            and hashlib.sha256(data).hexdigest()==expected)
  #|    require(read('/usr/bin/codesign','--verify','--strict',name)[0]==0)
  #|    current = path.lstat()
  #|    require(current.st_ino==info.st_ino and current.st_ctime_ns==info.st_ctime_ns)
  #|    return info.st_dev,info.st_ino,info.st_ctime_ns,parents
  #|
  #|def observation(code,data):
  #|    result = dict(exit=code)
  #|    if code==0 and len(data)<=65536:
  #|        try:
  #|            def unique(pairs):
  #|                require(len(dict(pairs))==len(pairs))
  #|                return dict(pairs)
  #|            value = json.loads(data,object_pairs_hook=unique)
  #|            recording,protocol = value['screenRecording'],value['sessionProtocol']
  #|            if type(recording) is bool and type(protocol) is int and protocol>0:
  #|                result.update(screenRecording=recording,sessionProtocol=protocol)
  #|        except (KeyError,ValueError,TypeError):
  #|            pass
  #|    return result
  #|
  #|def finished(data,target,name):
  #|    lines = data.decode().splitlines()
  #|    require(lines[0]==target+' = {')
  #|    def field(key):
  #|        prefix = '\t'+key+' = '
  #|        values = [s[len(prefix):] for s in lines if s.startswith(prefix)]
  #|        require(len(values)<=1)
  #|        return values[0] if values else None
  #|    require(field('program')==name)
  #|    code = field('last exit code')
  #|    if field('state')=='not running' and field('runs')=='1' and code and re.fullmatch('[0-9]{1,3}',code):
  #|        require(int(code)<=255)
  #|        return int(code)
  #|    return None
  #|
  #|def gui_diagnosis(name,verify):
  #|    global fix
  #|    domain = f'gui/{uid}'
  #|    label = 'org.dockhand.diagnose.'+secrets.token_hex(16)
  #|    target = domain+'/'+label
  #|    ctl = '/bin/launchctl'
  #|    with tempfile.TemporaryDirectory() as tmp:
  #|        path = Path(tmp)/'sender.plist'
  #|        pipe = Path(tmp)/'stdout'
  #|        os.mkfifo(pipe,0o600)
  #|        path.write_bytes(plistlib.dumps(dict(Label=label,ProgramArguments=[name,'diagnose'],
  #|            RunAtLoad=True,LimitLoadToSessionType='Aqua',StandardOutPath=str(pipe),
  #|            StandardErrorPath='/dev/null',EnvironmentVariables=clean)))
  #|        verify()
  #|        with os.fdopen(os.open(pipe,os.O_RDWR|os.O_NONBLOCK),'rb',buffering=0) as stream:
  #|            try:
  #|                fix = 'Check the holder GUI domain and launchctl bootstrap. No permission change is needed for this check.'
  #|                require(read(ctl,'bootstrap',domain,str(path))[0]==0)
  #|                end = time.monotonic()+8
  #|                fix = 'The GUI diagnostic did not confirm one numeric exit in time. Inspect the verified build before repeating.'
  #|                output = b''
  #|                while time.monotonic()<end:
  #|                    code,data = read(ctl,'print',target)
  #|                    require(code==0)
  #|                    output += stream.read(65537-len(output)) or b''
  #|                    status = finished(data,target,name)
  #|                    if status is not None:
  #|                        return observation(status,output)
  #|                    time.sleep(0.2)
  #|                raise TimeoutError()
  #|            finally:
  #|                read(ctl,'bootout',target)
  #|                require(launch(target)=='absent','Verify cleanup with launchctl print '+target+
  #|                        ' and if still loaded run launchctl bootout '+target+'.')
  #|
  #|def command(args):
  #|    global fix
  #|    for sig in (signal.SIGTERM,signal.SIGHUP):
  #|        signal.signal(sig,signal.default_int_handler)
  #|    verb,name,expected = args
  #|    require(verb=='diagnose')
  #|    def current():
  #|        row = session()
  #|        number = row.get('kCGSSessionIDKey')
  #|        require(type(number) is int and lock_state(row)!='locked','Check your own active GUI login and unlock it first.')
  #|        return number,sender(name,expected)
  #|    original = current()
  #|    def verify():
  #|        require(current()==original,'The console or executable changed. Discard these observations.')
  #|    here = status()
  #|    local = observation(*read(name,'diagnose'))
  #|    gui = gui_diagnosis(name,verify)
  #|    verify()
  #|    complete = 'screenRecording' in local and 'screenRecording' in gui
  #|    return dict(mac='settings',status='observed' if complete else 'unavailable',
  #|                context='rex' if here['rex'] else 'ssh' if here['ssh'] else 'local',
  #|                caller=local,gui=gui,frames='unverified',pairing='unverified',
  #|                next='Use the GUI result for this build. Check pairing and actual frames separately. Never grant SSH, Rex or tailscaled.' if complete else
  #|                'Check both exits and the exact CLI diagnose JSON. Leave access unchanged.')
