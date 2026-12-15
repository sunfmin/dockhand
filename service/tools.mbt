///|
let tools_action : String =
  #|import tarfile
  #|base = root/'personal'
  #|brew = home/'homebrew'
  #|local = home/'.local/bin'
  #|path = ':'.join(map(str,[local,root/'current/bin',home/'.pixi/bin',brew/'bin',brew/'sbin',system]))
  #|
  #|def safe(path):
  #|    require(path.resolve()==path and (not path.exists() or
  #|            path.is_dir() and path.stat().st_uid==uid and not path.stat().st_mode & 0o022))
  #|
  #|def managed_link(link):
  #|    if not os.path.lexists(link):
  #|        return None
  #|    require(link.is_symlink() and Path(os.readlink(link)).is_relative_to(base)
  #|            and link.resolve().is_relative_to(base),
  #|            'Keep the existing path. Check dockhand tools path and choose another --expose name.')
  #|    return os.readlink(link)
  #|
  #|def activate(link,dest):
  #|    old = managed_link(link)
  #|    if old!=str(dest):
  #|        link.parent.mkdir(parents=True,exist_ok=True)
  #|        with tempfile.TemporaryDirectory(dir=base) as tmp:
  #|            new = Path(tmp)/'link'
  #|            new.symlink_to(dest)
  #|            new.replace(link)
  #|    return old!=str(dest)
  #|
  #|def execute(env,*args,data=b''):
  #|    # Package hooks inherit this write boundary even from an admin login.
  #|    profile = '''(version 1)(allow default)
  #|      (deny file-write* (require-all (require-not (subpath (param "HOME"))) (require-not (literal "/dev/null"))))
  #|      (deny process-exec (literal "/usr/bin/sudo") (literal "/usr/bin/su"))'''
  #|    return subprocess.check_output(['/usr/bin/sandbox-exec','-D','HOME='+str(home),'-p',profile,*args],
  #|        cwd=env['HOME'],env=env,input=data,stderr=subprocess.DEVNULL).decode()
  #|
  #|def fetch(p,file,env,budget):
  #|    if valid(file,p):
  #|        return
  #|    require(p['url'] and budget>=p['bytes'],'Supply the verified cache or approve --download BYTES and a public --url.')
  #|    file.parent.mkdir(exist_ok=True)
  #|    with tempfile.TemporaryDirectory(dir=file.parent) as tmp:
  #|        part = Path(tmp)/'body'
  #|        execute(env,'/usr/bin/curl','-q','-fsS','--max-time','90','--max-filesize',str(p['bytes']),
  #|                '--proto','=https','-o',part,p['url'])
  #|        require(valid(part,p),'Check the approved digest and size, then repeat the same pin.')
  #|        part.replace(file)
  #|
  #|def package(method,name,version,exe,opts,apply,env):
  #|    global fix
  #|    archive = method=='archive'
  #|    sha = opts.get('--sha256','')
  #|    size = int(opts.get('--bytes','0'))
  #|    url = opts.get('--url','')
  #|    budget = int(opts.get('--download','0'))
  #|    require(re.fullmatch('[a-f0-9]{64}',sha) and 0<size<=1000000000 and budget>=0 and
  #|            (not url or re.fullmatch(r'https://[a-zA-Z0-9.-]+/[a-zA-Z0-9_./-]+',url)))
  #|    p = dict(sha256=sha,bytes=size,url=url)
  #|    cache = root/'cache'/(sha+('.tar.gz' if archive else '.bin'))
  #|    safe(cache.parent)
  #|    cached = valid(cache,p)
  #|    result = dict(cached=cached,download_bytes=0 if cached else size)
  #|    if apply and not exe.exists():
  #|        require(not exe.parent.parent.exists(),'Check a damaged installation before retrying.')
  #|        fix = 'Check transfer, checksum and private cache. Retry the reviewed pin.'
  #|        fetch(p,cache,env,budget)
  #|        with tempfile.TemporaryDirectory(dir=base) as tmp:
  #|            stage = Path(tmp)/'stage'
  #|            if archive:
  #|                unpack(cache,stage)
  #|            else:
  #|                (stage/'bin').mkdir(parents=True)
  #|                shutil.copyfile(cache,stage/'bin'/name)
  #|                (stage/'bin'/name).chmod(0o700)
  #|            fix = 'Check bin/TOOL and the exact --version in the approved package.'
  #|            observed = execute(env,stage/'bin'/name,'--version')
  #|            require(re.search(r'(?<![\d.])'+re.escape(version)+r'(?![\w.-])',observed))
  #|            (stage/'.verified').write_text(hashlib.sha256((stage/'bin'/name).read_bytes()).hexdigest())
  #|            stage.rename(exe.parent.parent)
  #|    if exe.exists():
  #|        require(exe.resolve()==exe and exe.is_file() and
  #|                hashlib.sha256(exe.read_bytes()).hexdigest()==(exe.parent.parent/'.verified').read_text())
  #|        result['download_bytes'] = 0
  #|    return result
  #|
  #|def manager(method,name,version,folder,expose,env):
  #|    tool = shutil.which(method,path=path)
  #|    require(tool,'Install the manager in your private PATH with dockhand tools install first.')
  #|    folder.mkdir(exist_ok=True)
  #|    env = dict(env,HOME=str(folder),PATH=path)
  #|    if method=='pixi':
  #|        env['PIXI_HOME'] = str(folder)
  #|        execute(env,tool,'global','install','-c','conda-forge','--expose',expose,name+'='+version)
  #|    elif method=='uv':
  #|        env['UV_TOOL_BIN_DIR'] = str(folder/'bin')
  #|        execute(env,tool,'tool','install',name+'=='+version)
  #|    elif method=='npm':
  #|        execute(env,tool,'install','--global','--prefix',folder,'--ignore-scripts','--no-audit',name+'@'+version)
  #|    else:
  #|        execute(env,tool,'use','--global','--pin',name+'@'+version)
  #|        dest = Path(execute(env,tool,'which',expose).strip()).resolve(strict=True)
  #|        require(dest.is_relative_to(folder))
  #|        (folder/'bin').mkdir(exist_ok=True)
  #|        link = folder/'bin'/expose
  #|        if not link.exists():
  #|            link.symlink_to(dest)
  #|        require(link.resolve()==dest)
  #|
  #|def install(args,apply):
  #|    global fix
  #|    method,pin,*flags = args
  #|    name,version = pin.rsplit('@',1)
  #|    require(re.fullmatch(r'(?:@[a-z0-9-]+/)?[a-zA-Z0-9][\w.+-]*',name) and
  #|            re.fullmatch(r'\d+(?:\.\d+)+(?:[_-][\w.-]+)?',version) and (method=='npm' or '/' not in name))
  #|    pinned = method in ('binary','archive')
  #|    native = method in ('formula','cask')
  #|    require(pinned or native or method in ('pixi','mise','uv','npm'))
  #|    require(name!='brew' or method=='archive')
  #|    network = flags[:1]==['--manager-downloads']
  #|    if network:
  #|        flags.pop(0)
  #|    opts = dict(zip(flags[::2],flags[1::2]))
  #|    keys = {'--sha256','--bytes','--url','--download'} if pinned else {'--mirror'} if native else {'--expose'}
  #|    require(len(opts)*2==len(flags) and opts.keys()<=keys and not (network and pinned))
  #|    expose = opts.get('--expose',name.split('/')[-1])
  #|    require(re.fullmatch(r'[a-zA-Z0-9][\w.+-]*',expose))
  #|    env = dict(clean)
  #|    if apply:
  #|        require(pinned or network,'Review the plan and approve separate manager traffic with --manager-downloads.')
  #|        env.update({k:v for k,v in os.environ.items() if k.lower() in ('http_proxy','https_proxy','no_proxy')})
  #|        safe(base/'tmp')
  #|        (base/'tmp').mkdir(exist_ok=True)
  #|        env['TMPDIR'] = str(base/'tmp')
  #|    plan = dict(pin=pin,method=method,role=role(),download_bytes=None,changed=None)
  #|    fix = 'Check private directories and manager prerequisites. See dockhand tools --help.'
  #|    if native:
  #|        return dict(plan,**brew_install(method,name,version,opts.get('--mirror'),env,apply))
  #|    require(not pinned or re.fullmatch('[a-f0-9]{64}',opts.get('--sha256','')))
  #|    folder = base/('~'.join([method,pin.replace('/','~'),expose,opts.get('--sha256','')]))
  #|    safe(folder)
  #|    safe(folder/'bin')
  #|    exe = folder/'bin'/expose
  #|    link = brew if name=='brew' else local/expose
  #|    dest = folder if name=='brew' else exe
  #|    prior = managed_link(link)
  #|    plan.update(link=str(link),previous=prior,changed=prior!=str(dest))
  #|    if pinned:
  #|        plan.update(package(method,name,version,exe,opts,apply,env))
  #|    elif apply and not (folder/'.ready').is_file():
  #|        manager(method,name,version,folder,expose,env)
  #|        require(exe.is_file() and os.access(exe,os.X_OK) and exe.resolve().is_relative_to(folder))
  #|        (folder/'.ready').touch()
  #|    if apply:
  #|        require(exe.is_file() and os.access(exe,os.X_OK) and exe.resolve().is_relative_to(folder))
  #|        plan['changed'] = activate(link,dest)
  #|    return plan
  #|
  #|def command(args):
  #|    global fix
  #|    holder()
  #|    fix = 'See dockhand tools --help. Use a versioned pin and preview first.'
  #|    if args==['path']:
  #|        return dict(path=path,role=role())
  #|    apply = args[-1:] == ['--apply']
  #|    if apply or args[-1:]==['--dry-run']:
  #|        args = args[:-1]
  #|    for d in [root,base,home/'.local',local]:
  #|        safe(d)
  #|    if apply:
  #|        root.mkdir(exist_ok=True)
  #|        base.mkdir(exist_ok=True)
  #|    lock = os.open(root,os.O_RDONLY) if apply else None
  #|    try:
  #|        if apply:
  #|            fcntl.flock(lock,fcntl.LOCK_EX)
  #|        if args[0]=='unlink':
  #|            _,name = args
  #|            require(re.fullmatch(r'[a-zA-Z0-9][\w.+-]*',name))
  #|            link = brew if name=='brew' else local/name
  #|            old = managed_link(link)
  #|            if old and apply:
  #|                link.unlink()
  #|            return dict(changed=bool(old),previous=old)
  #|        require(args[0]=='install')
  #|        return install(args[1:],apply)
  #|    finally:
  #|        if lock is not None:
  #|            os.close(lock)
