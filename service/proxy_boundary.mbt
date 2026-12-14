///|
let proxy_boundary : String =
  #|import base64, fcntl, hashlib, http.client, json, os, plistlib, pwd, re, socket
  #|import stat, subprocess, sys, tempfile, time
  #|from pathlib import Path
  #|home = Path(os.environ.get('HOME','/'))
  #|root = home/'.dockhand'
  #|private = root/'proxy'
  #|active, pending = private/'active', private/'pending'
  #|agents = home/'Library/LaunchAgents'
  #|label, old = 'org.dockhand.proxy', 'orca-studio.mihomo'
  #|agent, original = (agents/(name+'.plist') for name in (label, old))
  #|saved = private/'legacy.plist'
  #|uid = os.getuid()
  #|domain = 'user/'+str(uid)
  #|port = (uid-300)*100+98
  #|host = '127.0.0.1'
  #|clean = dict(HOME=str(home), PATH='/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin', LC_ALL='C')
  #|
  #|def require(ok):
  #|    if not ok:
  #|        raise ValueError()
  #|
  #|def capture(*cmd, codes=(0,), data=b'', timeout=5):
  #|    p = subprocess.run(cmd, input=data, env=clean, timeout=timeout,
  #|                       stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
  #|    require(p.returncode in codes)
  #|    return p.stdout.decode()
  #|
  #|def read(path):
  #|    return json.loads(path.read_bytes())
  #|
  #|def path_ok(path, directory=False):
  #|    s = path.lstat()
  #|    require(s.st_uid == uid and not s.st_mode & 0o077)
  #|    require(stat.S_ISDIR(s.st_mode) if directory else stat.S_ISREG(s.st_mode) and s.st_nlink == 1)
  #|    return s
  #|
  #|def identity():
  #|    require(600 <= uid <= 790 and os.geteuid() == uid)
  #|    user = pwd.getpwuid(uid)
  #|    require(user.pw_gid == 20 and user.pw_shell == '/bin/zsh' and
  #|            not {0,80}.intersection(os.getgroups()) and
  #|            str(home) == user.pw_dir == '/Users/'+user.pw_name)
  #|    s = path_ok(home, True)
  #|    keys = 'RecordName UniqueID GeneratedUID PrimaryGroupID NFSHomeDirectory UserShell'.split()
  #|    record = dict(line.split(': ',1) for line in capture('dscl','.', '-read',home,*keys).splitlines())
  #|    guid = record['GeneratedUID']
  #|    require(re.fullmatch('[A-F0-9-]{36}', guid) and
  #|            [record[k] for k in keys] == [user.pw_name,str(uid),guid,'20',str(home),'/bin/zsh'])
  #|    require(os.environ.get('DEV_PORT_BASE',str(port-98)) == str(port-98))
  #|    return [uid, guid, s.st_dev, s.st_ino]
  #|
  #|def digest(path):
  #|    return hashlib.sha256(path.read_bytes()).hexdigest()
  #|
  #|def load_state():
  #|    path_ok(private, True)
  #|    path_ok(active)
  #|    state = read(active)
  #|    require(state['identity'] == identity())
  #|    return state
  #|
  #|def folder(state):
  #|    require(re.fullmatch('slot-[a-zA-Z0-9_-]+', state['slot']))
  #|    d = private/state['slot']
  #|    path_ok(d, True)
  #|    return d
  #|
  #|def config(state):
  #|    path = folder(state)/'config.yaml'
  #|    path_ok(path)
  #|    return read(path)
  #|
  #|def owner(number,who=uid):
  #|    lines = capture('lsof','-nP','-a','-iTCP:'+str(number),'-sTCP:LISTEN','-Fpun',
  #|                    codes=(0,1)).splitlines()
  #|    if not lines:
  #|        return None
  #|    pid, = [int(s[1:]) for s in lines if s.startswith('p')]
  #|    require([s for s in lines if s.startswith('u')] == ['u'+str(who)])
  #|    require([s for s in lines if s.startswith('n')] == ['n'+host+':'+str(number)])
  #|    return pid
  #|
  #|def vacant():
  #|    for number in (port,port+1):
  #|        with socket.socket() as s:
  #|            s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
  #|            s.bind((host,number))
  #|            s.listen()
  #|    return True
  #|
  #|def job(name,who=uid):
  #|    jobs = []
  #|    for kind in ('user/'+str(who),'gui/'+str(who)):
  #|        p = subprocess.run(['launchctl','print',kind+'/'+name], env=clean,
  #|                           timeout=4, capture_output=True)
  #|        if p.returncode == 0:
  #|            jobs.append((kind,p.stdout.decode()))
  #|        else:
  #|            require(p.returncode == 113 or (kind.startswith('gui/') and p.returncode == 125))
  #|    require(len(jobs) <= 1 or jobs[0][1].splitlines()[1:] == jobs[1][1].splitlines()[1:])
  #|    return jobs[0] if jobs else None
  #|
  #|def pid_of(record,path):
  #|    require(record)
  #|    lines = [s.strip() for s in record[1].splitlines()]
  #|    require('path = '+str(path) in lines)
  #|    pids = [int(s[6:]) for s in lines if s.startswith('pid = ')]
  #|    return pids[0] if pids else None
  #|
  #|def no_legacy():
  #|    require(not os.path.lexists(original) and not job(old))
  #|
  #|def owns_ports(pid,first=port,who=uid):
  #|    return pid and owner(first,who)==owner(first+1,who)==pid
  #|
  #|def service_pid(state):
  #|    no_legacy()
  #|    require(state['running'])
  #|    path_ok(agent)
  #|    require(digest(agent) == state['plist'])
  #|    pid = pid_of(job(label),agent)
  #|    require(pid)
  #|    return pid
  #|
  #|def managed(state):
  #|    require(owns_ports(service_pid(state),port))
  #|
  #|def curl_proxy(password):
  #|    args = ['--proxy','http://'+host+':'+str(port)]
  #|    if password is None:
  #|        return args,b''
  #|    return [*args,'--config','-'],('proxy-user = "'+password+'"\n').encode()
  #|
  #|def auth_probe(password):
  #|    conn = http.client.HTTPConnection(host,port,timeout=2)
  #|    headers = {'Host':'127.0.0.1:1'}
  #|    if password:
  #|        token = base64.b64encode(password.encode()).decode()
  #|        headers['Proxy-Authorization'] = 'Basic '+token
  #|    try:
  #|        conn.request('CONNECT','127.0.0.1:1',headers=headers)
  #|        return conn.getresponse().status
  #|    finally:
  #|        conn.close()
  #|
  #|def credential(state):
  #|    password, = config(state)['authentication']
  #|    require(re.fullmatch('dockhand:[a-f0-9]{64}',password))
  #|    require(auth_probe(None) == 407 and auth_probe(password) == 200)
  #|    return password
  #|
  #|def download_proxy():
  #|    require(not root.is_symlink() and not private.is_symlink() and not pending.exists())
  #|    if active.exists() or active.is_symlink():
  #|        state = load_state()
  #|        managed(state)
  #|        return curl_proxy(credential(state))
  #|    require(not agent.exists() and not job(label) and owner(port))
  #|    socket.create_connection((host,port),1).close()
  #|    return curl_proxy(None)
