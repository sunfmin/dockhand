///|
let proxy_cli : String =
  #|def control(state):
  #|    require(owner(port+1)==pid_of(job(label),agent))
  #|    conn = http.client.HTTPConnection(host,port+1,timeout=2)
  #|    try:
  #|        conn.request('GET','/proxies',headers={'Authorization':'Bearer '+config(state)['secret']})
  #|        result = conn.getresponse()
  #|        require(result.status==200)
  #|        return json.loads(result.read())['proxies']
  #|    finally:
  #|        conn.close()
  #|
  #|def command(args):
  #|    global fix
  #|    if args == ['status','--all']:
  #|        return summary()
  #|    identity()
  #|    require(root.resolve()==root and private.resolve()==private)
  #|    if args == ['status'] and not private.exists():
  #|        return dict(service='unconfigured')
  #|    private.mkdir(parents=True,exist_ok=True,mode=0o700)
  #|    path_ok(private, True)
  #|    lock = os.open(private,os.O_RDONLY)
  #|    fcntl.flock(lock,fcntl.LOCK_EX)
  #|    if args == ['recover']:
  #|        restore()
  #|        return dict(recovered=True)
  #|    fix = 'Inspect proxy status. If pending run dockhand proxy recover.'
  #|    if pending.exists() and args == ['status']:
  #|        return dict(service='pending')
  #|    require(not pending.exists())
  #|    state = load_state() if active.exists() else None
  #|    if args[0] in ('policy','run','exec'):
  #|        return dispatch(args,state)
  #|    if args == ['status']:
  #|        if not state:
  #|            return dict(service='unconfigured')
  #|        return dict(service='running' if state['running'] and health(state) else 'stopped',pin=state['pin'])
  #|    if args == ['setup'] and state:
  #|        return dict(configured=True,pin=state['pin'])
  #|    fix = 'Run dockhand proxy setup first. See dockhand proxy --help.'
  #|    require(state or args == ['setup'])
  #|    if args in (['setup'],['update']):
  #|        after = stage(state)
  #|        after['running'] = bool(state and state['running'])
  #|    else:
  #|        require(args in (['start'],['stop'],['restart']))
  #|        if args == ['start'] and state['running'] and job(label) and health(state):
  #|            return dict(service='running')
  #|        after = dict(state,running=args!=['stop'])
  #|    change(state,after)
  #|    return dict(service='running' if after['running'] else 'stopped',pin=after['pin'])
  #|
  #|original_mask = os.umask(0o077)
  #|fix = 'Use your standard Mac account with its assigned home and port block.'
  #|try:
  #|    print(json.dumps(command(json.loads(sys.argv[1]))))
  #|except (Exception,KeyboardInterrupt):
  #|    print(json.dumps(dict(error='proxy_unavailable',fix=fix)))
  #|    sys.exit(1)
