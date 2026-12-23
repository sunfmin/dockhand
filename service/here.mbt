///|
let here_session : String =
  #|def terminal():
  #|    try:
  #|        if os.tcgetpgrp(1) != os.getpgrp():
  #|            return False
  #|        pid = os.getppid()
  #|        while pid > 1:
  #|            parent, exe = subprocess.check_output(['/bin/ps','-p',str(pid),'-o','ppid=,comm='],
  #|                env=clean,stderr=subprocess.DEVNULL,timeout=2,text=True).split(None,1)
  #|            if Path(exe.strip()).name in ('Terminal','iTerm2','iTermServer'):
  #|                return True
  #|            if Path(exe.strip()).name in ('sshd','sshd-session','tmux','screen','rex'):
  #|                break
  #|            pid = int(parent)
  #|    except (OSError,ValueError,subprocess.SubprocessError):
  #|        pass
  #|    return False
  #|
  #|def status():
  #|    try:
  #|        owner = os.stat('/dev/console').st_uid if sys.platform=='darwin' else None
  #|    except OSError:
  #|        owner = None
  #|    console = ('unknown' if owner is None else 'empty' if owner==0 else
  #|               'self' if owner==uid else 'other')
  #|    ssh = any(os.getenv(k) for k in ('SSH_CONNECTION','SSH_CLIENT','SSH_TTY'))
  #|    rex = any(os.getenv(k) for k in ('REX_BLOCK','REX_SERVER','REX_CLIENT','REX_SESSION'))
  #|    local = (not ssh and not rex and console=='self' and uid==os.geteuid()
  #|             and not any(os.getenv(k) for k in ('TMUX','STY','ORCA_SERVE_RUNTIME')) and terminal())
  #|    where = ('rex' if rex else 'ssh' if ssh else 'local' if local else
  #|             console if console in ('empty','other') else 'unknown')
  #|    return dict(account=pwd.getpwuid(uid).pw_name,uid=uid,role=role(),console=console,
  #|                ssh=ssh,rex=rex,location=where,desktop=local)

///|
let here_action : String =
  #|from urllib.parse import urlsplit
  #|
  #|def target(value):
  #|    if value.startswith(('http://','https://')):
  #|        url = urlsplit(value)
  #|        require(url.hostname and not url.username and url.password is None and
  #|                not any(c.isspace() for c in value) and not Path(value).exists())
  #|        if url.hostname in ('127.0.0.1','::1'):
  #|            value = url._replace(netloc='localhost'+(':'+str(url.port) if url.port else '')).geturl()
  #|        return value
  #|    file = Path(value)
  #|    require(file.is_file())
  #|    return str(file.resolve(strict=True))
  #|
  #|def command(args):
  #|    global fix
  #|    if args==['status']:
  #|        return status()
  #|    holder()
  #|    if args in (['screen-id'],['screen-stream']):
  #|        return own_screen(args[0])
  #|    if args[:1]==['screen-route']:
  #|        return ssh_route(*args[1:])
  #|    if args[:1]==['screen']:
  #|        return screen(args[1:])
  #|    fix = 'Use dockhand here open FILE_OR_URL --client FULL_ID or give the full text in your reply.'
  #|    if args==['copy','--local'] or (len(args)==3 and args[0]=='open' and args[2]=='--local'):
  #|        copy = args[0]=='copy'
  #|        cmd = ['/usr/bin/pbcopy'] if copy else ['/usr/bin/open',target(args[1])]
  #|        require(status()['desktop'])
  #|        subprocess.run(cmd,env=dict(clean,LC_ALL='en_US.UTF-8'),check=True,stderr=subprocess.DEVNULL)
  #|        return dict(delivered='clipboard' if copy else 'desktop')
  #|    fix = 'Reconnect the intended Rex app. Verify rex client ls --short=false, then dockhand here open FILE_OR_URL --client FULL_ID. See dockhand here --help.'
  #|    require(len(args) in (4,6) and args[0]=='open' and args[2]=='--client')
  #|    item, client = target(args[1]),args[3]
  #|    block = os.getenv('REX_BLOCK')
  #|    if len(args)==6:
  #|        require(args[4]=='--block' and args[5])
  #|        block = args[5]
  #|    return rex_open(item,client,block)
  #|
  #|def rex(*argv,viewer=False):
  #|    env = (dict(clean,PATH=os.getenv('PATH',system)) if viewer else
  #|           {k:v for k,v in os.environ.items() if k!='REX_CLIENT'})
  #|    return subprocess.check_output(['rex','--autostart=false',*argv],env=env,
  #|           timeout=30,stdin=subprocess.DEVNULL,stderr=subprocess.DEVNULL,text=True)
  #|
  #|def destination(args):
  #|    action,client,scope,block = args
  #|    require(action=='--client' and scope=='--block')
  #|    for prefix,value in [('client:',client),('block:',block)]:
  #|        require(re.fullmatch(prefix+r'[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}',value))
  #|    return client,block
  #|
  #|def rex_live(client,block):
  #|    global fix
  #|    fix = 'Check the full block and connected app with rex block ls -A --short=false and rex client ls --short=false -s FULL_BLOCK_ID on your local Rex server.'
  #|    blocks = rex('block','ls','--quiet','--short=false','-s',block,viewer=True)
  #|    require(blocks.splitlines().count(block)==1)
  #|    apps = json.loads(rex('client','ls','--json','-s',block,viewer=True))['clients']
  #|    app, = [row for row in apps if row['client_id']==client]
  #|    require(app['info']['kind']=='app' and app['connection_state']=='connected')
  #|
  #|def rex_open(item,client,block,viewer=False):
  #|    if viewer:
  #|        rex_live(client,block)
  #|    else:
  #|        ids = rex('client','ls','--quiet','--short=false',*(['-s',block] if block else [])).splitlines()
  #|        require(client and ids.count(client)==1)
  #|    rex('--client',client,'open','--',item,viewer=viewer)
  #|    return dict(delivered='rex',client=client)
