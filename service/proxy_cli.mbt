///|
let proxy_cli : String =
  #|def command(args):
  #|    global fix
  #|    if args == ['status','--all']:
  #|        return summary()
  #|    identity()
  #|    require(root.resolve()==root and private.resolve()==private)
  #|    if args == ['legacy']:
  #|        return legacy_info()
  #|    if args == ['takeover','--dry-run']:
  #|        require(not active.exists() and not pending.exists())
  #|        return dict(legacy=inspect_old()['loaded'],confirm='dockhand proxy takeover --confirm',retire=False)
  #|    if args == ['status'] and not private.exists():
  #|        return dict(service='unconfigured')
  #|    private.mkdir(parents=True,exist_ok=True,mode=0o700)
  #|    path_ok(private, True)
  #|    lock = os.open(private,os.O_RDONLY)
  #|    try:
  #|        fcntl.flock(lock,fcntl.LOCK_EX)
  #|        return locked(args)
  #|    finally:
  #|        os.close(lock)
  #|
  #|def locked(args):
  #|    global fix
  #|    if args == ['recover']:
  #|        restore()
  #|        return dict(recovered=True)
  #|    fix = 'Inspect proxy status. If pending run dockhand proxy recover.'
  #|    if pending.exists() and args == ['status']:
  #|        return dict(service='pending')
  #|    require(not pending.exists())
  #|    state = load_state() if active.exists() else None
  #|    if args == ['takeover','--confirm']:
  #|        require(not state)
  #|        return takeover()
  #|    if args == ['rollback'] and state:
  #|        return rollback(state)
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
  #|    if args[0] in ('check','select','optimize'):
  #|        return route(args,state)
  #|    if args in (['setup'],['update']):
  #|        after = stage(state)
  #|        after['running'] = bool(state and state['running'])
  #|        if state and 'legacy' in state:
  #|            after['legacy'] = state['legacy']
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
