///|
let proxy_manager : String =
  #|def write(path,data):
  #|    with tempfile.NamedTemporaryFile(dir=path.parent,delete=False) as f:
  #|        f.write(data if isinstance(data,bytes) else json.dumps(data).encode())
  #|        f.flush()
  #|        os.fsync(f.fileno())
  #|    os.replace(f.name,path)
  #|
  #|def launch(state):
  #|    d = folder(state)
  #|    require(digest(d/'mihomo') == state['sha'])
  #|    unit = dict(Label=label,ProgramArguments=['/usr/bin/python3','-I','-S',str(d/'boot.py')],
  #|                RunAtLoad=True,KeepAlive=True,LimitLoadToSessionType='Background',
  #|                EnvironmentVariables=clean,StandardOutPath='/dev/null',StandardErrorPath='/dev/null',
  #|                Umask=0o077)
  #|    return plistlib.dumps(unit)
  #|
  #|def eventually(test):
  #|    for _ in range(30):
  #|        try:
  #|            if test():
  #|                return
  #|        except (OSError,ValueError,http.client.HTTPException):
  #|            pass
  #|        time.sleep(.15)
  #|    raise ValueError()
  #|
  #|def health(state):
  #|    managed(state)
  #|    credential(state)
  #|    control(state,anonymous=True)
  #|    return current(state)==selection(config(state))
  #|
  #|def remove_job(name,path):
  #|    record = job(name)
  #|    if record:
  #|        pid_of(record,path)
  #|        capture('launchctl','bootout',record[0]+'/'+name)
  #|        eventually(lambda: not job(name))
  #|    def free():
  #|        vacant()
  #|        return True
  #|    eventually(free)
  #|
  #|def stop_known(states):
  #|    if agent.exists() or agent.is_symlink():
  #|        path_ok(agent)
  #|        require(any(s and s.get('plist') == digest(agent) for s in states))
  #|        remove_job(label,agent)
  #|        agent.unlink()
  #|    else:
  #|        require(not job(label))
  #|
  #|def start(state):
  #|    require(not job(old) and not original.exists() and not original.is_symlink())
  #|    require(identity() == state['identity'])
  #|    vacant()
  #|    unit = launch(state)
  #|    require(hashlib.sha256(unit).hexdigest()==state['plist'])
  #|    write(agent,unit)
  #|    capture('launchctl','bootstrap',domain,agent)
  #|    eventually(lambda: health(state))
  #|
  #|def finish(previous,keep):
  #|    pending.unlink()
  #|    if previous and (not keep or previous['slot']!=keep['slot']):
  #|        if re.fullmatch('slot-[a-zA-Z0-9_-]+', previous['slot']):
  #|            shutil.rmtree(private/previous['slot'],ignore_errors=True)
  #|
  #|def restore():
  #|    plan = read(pending)
  #|    before, after = plan['before'],plan['after']
  #|    require(plan['identity']==identity())
  #|    stop_known([before,after])
  #|    if before:
  #|        write(active,before)
  #|        if before['running']:
  #|            start(before)
  #|    else:
  #|        active.unlink(missing_ok=True)
  #|    if 'handback' in plan:
  #|        handback(plan['handback'])
  #|    finish(after,before)
  #|
  #|def change(before,after):
  #|    global fix
  #|    fix = 'Check launchd, the two assigned ports and proxy status. Run dockhand proxy recover if pending.'
  #|    require(not job(old) and not original.exists() and not original.is_symlink())
  #|    require(after['identity']==identity())
  #|    if before and before['running']:
  #|        if job(label):
  #|            managed(before)
  #|    else:
  #|        require(not job(label) and not agent.exists() and not agent.is_symlink())
  #|        vacant()
  #|    if after['running']:
  #|        agents.mkdir(parents=True,exist_ok=True)
  #|        require(agents.resolve()==agents)
  #|        after['plist'] = hashlib.sha256(launch(after)).hexdigest()
  #|    write(pending,dict(identity=identity(),before=before,after=after))
  #|    try:
  #|        stop_known([before])
  #|        write(active,after)
  #|        if after['running']:
  #|            start(after)
  #|        finish(before,after)
  #|    except BaseException:
  #|        restore()
  #|        raise
