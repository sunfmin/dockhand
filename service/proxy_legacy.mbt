///|
let proxy_legacy : String =
  #|def legacy_info():
  #|    record = job(old)
  #|    return dict(installed=original.exists(),loaded=bool(record),retire=False,
  #|                parked=saved.exists(),pending=pending.exists())
  #|
  #|def inspect_old():
  #|    require(not saved.exists() and not agent.exists() and not job(label))
  #|    require(agents.resolve()==agents and not original.is_symlink() and original.stat().st_uid==uid)
  #|    unit = plistlib.loads(original.read_bytes())
  #|    directory = home/'mihomo'
  #|    require(unit['Label']==old and unit['ProgramArguments']==[str(directory/'mihomo'),'-d',str(directory)])
  #|    record = job(old)
  #|    if record:
  #|        pid = pid_of(record,original)
  #|        require(pid and owner(port)==owner(port+1)==pid)
  #|    else:
  #|        vacant()
  #|    return dict(loaded=bool(record),sha=digest(original))
  #|
  #|def handback(info):
  #|    require(not job(label) and not agent.exists())
  #|    if saved.exists():
  #|        require(digest(saved)==info['sha'] and not original.exists() and not original.is_symlink())
  #|        vacant()
  #|        saved.rename(original)
  #|    require(digest(original)==info['sha'])
  #|    if info['loaded']:
  #|        if not job(old):
  #|            vacant()
  #|            capture('launchctl','bootstrap',domain,original)
  #|        def restored():
  #|            record = job(old)
  #|            pid = record and pid_of(record,original)
  #|            return pid and owner(port)==owner(port+1)==pid
  #|        eventually(restored)
  #|    else:
  #|        require(not job(old))
  #|
  #|def takeover():
  #|    global fix
  #|    previous = inspect_old()
  #|    after = stage(None)
  #|    after.update(running=True,legacy=previous)
  #|    after['plist'] = hashlib.sha256(launch(after)).hexdigest()
  #|    fix = 'Check proxy legacy and proxy status. Use dockhand proxy recover to hand back an interrupted switch.'
  #|    require(inspect_old()==previous)
  #|    write(pending,dict(identity=identity(),before=None,after=after,handback=previous))
  #|    try:
  #|        remove_job(old,original)
  #|        original.rename(saved)
  #|        write(active,after)
  #|        start(after)
  #|        pending.unlink()
  #|        return dict(service='running',retire=False)
  #|    except BaseException:
  #|        restore()
  #|        raise
  #|
  #|def rollback(state):
  #|    info = state['legacy']
  #|    require(digest(saved)==info['sha'] and not original.exists() and not job(old))
  #|    if state['running'] and job(label):
  #|        managed(state)
  #|    write(pending,dict(identity=identity(),before=None,after=state,handback=info))
  #|    restore()
  #|    return legacy_info()
