///|
#borrow(script, args)
extern "C" fn exec_proxy(script : Bytes, args : Bytes) -> Unit = "dockhand_proxy"

///|
fn proxy_script() -> String {
  let boot = Json::string(proxy_boundary + "\n" + proxy_boot).stringify()
  [proxy_boundary, "boot = " + boot, proxy_actions].join("\n")
}

///|
let proxy_boot : String =
  #|os.umask(0o077)
  #|state = load_state()
  #|d = folder(state)
  #|require(state['running'] and d == Path(__file__).parent and digest(d/'mihomo') == state['sha'])
  #|no_legacy()
  #|vacant()
  #|os.chdir(d)
  #|os.execve(d/'mihomo',['mihomo','-d',str(d)],clean)
  #|

///|
let proxy_actions : String =
  #|import secrets, shutil, urllib.parse, urllib.request
  #|
  #|def subscription():
  #|    url = capture('optokens','get','dockhand','--field','MIHOMO_SUBSCRIPTION',timeout=25).strip()
  #|    require(urllib.parse.urlsplit(url).scheme == 'https')
  #|    class SecureRedirect(urllib.request.HTTPRedirectHandler):
  #|        def redirect_request(self,req,fp,code,msg,headers,newurl):
  #|            require(newurl.startswith('https://'))
  #|            return super().redirect_request(req,fp,code,msg,headers,newurl)
  #|    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}),SecureRedirect)
  #|    with opener.open(urllib.request.Request(url,headers={'User-Agent':'mihomo'}),timeout=12) as response:
  #|        require(response.geturl().startswith('https://'))
  #|        raw = response.read(2097153)
  #|    require(len(raw) <= 2097152)
  #|    try:
  #|        return json.loads(raw)
  #|    except ValueError:
  #|        return json.loads(capture('/usr/bin/ruby','--disable-gems','-ryaml','-rjson','-e',
  #|                                  'puts JSON.generate(YAML.safe_load(STDIN.read))',data=raw))
  #|
  #|def routes(data):
  #|    # Never pass through inbound, DNS, provider, script or routing options.
  #|    fields = set('name type server port username password uuid cipher alterId tls sni servername network udp flow client-fingerprint'.split())
  #|    secrets_in_nodes = set()
  #|    nodes = {}
  #|    groups = {}
  #|    for item in data['proxies']:
  #|        if item.get('type') not in ('http','socks5','ss','trojan','vmess','vless'):
  #|            continue
  #|        node = {k:v for k,v in item.items() if k in fields}
  #|        require(all(type(v) in (int,str,bool) for v in node.values()))
  #|        require(type(node['port']) == int and 0 < node['port'] <= 65535)
  #|        require(isinstance(node['server'],str) and re.fullmatch(r'[\w.:-]+',node['server']))
  #|        if node.get('network','tcp') == 'ws':
  #|            ws = item.get('ws-opts',{})
  #|            path = ws.get('path','/')
  #|            hostname = ws.get('headers',{}).get('Host',node['server'])
  #|            require(all(isinstance(s,str) and s.isprintable() for s in (path,hostname)))
  #|            node['ws-opts'] = dict(path=path,headers={'Host':hostname})
  #|        for key in ('username','password','uuid'):
  #|            if node.get(key):
  #|                secrets_in_nodes.add(str(node[key]))
  #|        require(node['name'] not in nodes)
  #|        nodes[node['name']] = node
  #|    require(0 < len(nodes) <= 512)
  #|    for group in data.get('proxy-groups',[]):
  #|        name = group['name']
  #|        require(name not in nodes and name not in groups)
  #|        groups[name] = group.get('proxies',[])
  #|    require(len(groups) <= 128)
  #|    for name in [*nodes,*groups]:
  #|        require(isinstance(name,str) and 0 < len(name) <= 128 and name.isprintable()
  #|                and not any(value in name for value in secrets_in_nodes)
  #|                and name.strip() == name and name not in ('DIRECT','REJECT','GLOBAL','Dockhand','Dockhand-All')
  #|                and not any(c in name for c in ',/\n'))
  #|    def flatten(name,seen):
  #|        if name in nodes:
  #|            yield name
  #|        elif name in groups and name not in seen:
  #|            seen.add(name)
  #|            for ref in groups[name]:
  #|                yield from flatten(ref,seen)
  #|    choices = {name:list(dict.fromkeys(flatten(name,set()))) for name in groups}
  #|    choices = {k:v for k,v in choices.items() if v}
  #|    if not any(len(v)==len(nodes) for v in choices.values()):
  #|        choices['Dockhand-All'] = list(nodes)
  #|    return list(nodes.values()),choices
  #|
  #|def render(data, previous):
  #|    nodes, choices = routes(data)
  #|    main = max(choices,key=lambda k:len(choices[k]))
  #|    if previous:
  #|        group, node = selection(previous)
  #|        require(node in choices[group])
  #|        main = group
  #|        choices[group].remove(node)
  #|        choices[group].insert(0,node)
  #|    selectors = [dict(name='Dockhand',type='select',proxies=[main]+[k for k in choices if k!=main])]
  #|    selectors.extend(dict(name=k,type='select',proxies=v) for k,v in choices.items())
  #|    rules = ['DOMAIN,localhost,DIRECT','DOMAIN-SUFFIX,local,DIRECT','DOMAIN-SUFFIX,ts.net,DIRECT']
  #|    for net in ('127.0.0.0/8','10.0.0.0/8','172.16.0.0/12','192.168.0.0/16','169.254.0.0/16',
  #|                '100.64.0.0/10','::1/128','fc00::/7','fe80::/10'):
  #|        rules.append('IP-CIDR,'+net+',DIRECT')
  #|    return {'port':port,'bind-address':host,'allow-lan':False,'log-level':'silent',
  #|            'authentication':['dockhand:'+secrets.token_hex(32)],
  #|            'external-controller':host+':'+str(port+1),'secret':secrets.token_hex(32),
  #|            'profile':{'store-selected':False},'mode':'rule','rules':rules+['MATCH,Dockhand'],
  #|            'proxies':nodes,'proxy-groups':selectors}
  #|
  #|def selection(cfg):
  #|    root_group, *groups = cfg['proxy-groups']
  #|    group = root_group['proxies'][0]
  #|    return group,next(g['proxies'][0] for g in groups if g['name']==group)
  #|
  #|def stage(before):
  #|    global fix
  #|    fix = 'Ask the owner to activate a standalone mihomo pin with dockhand dev apply.'
  #|    exe = (root/'current/bin/mihomo').resolve(strict=True)
  #|    pin = exe.parent.parent.name
  #|    require(re.fullmatch(r'mihomo@[0-9]+(?:\.[0-9]+)+',pin) and exe == root/'tools'/pin/'bin/mihomo')
  #|    approved = (exe.parent.parent/'.verified').read_text()
  #|    fix = 'Run optokens put dockhand --fields MIHOMO_SUBSCRIPTION with a private HTTPS Clash subscription. Retry setup or update.'
  #|    cfg = render(subscription(), config(before) if before else None)
  #|    d = Path(tempfile.mkdtemp(prefix='slot-',dir=private))
  #|    try:
  #|        (d/'boot.py').write_text(boot)
  #|        binary = d/'mihomo'
  #|        shutil.copyfile(exe,binary)
  #|        require(digest(binary)==approved)
  #|        binary.chmod(0o700)
  #|        write(d/'config.yaml',cfg)
  #|        fix = 'Check the approved mihomo version and supported subscription fields. Retry setup or update.'
  #|        capture(binary,'-t','-d',d,timeout=15)
  #|        return dict(identity=identity(),slot=d.name,sha=approved,pin=pin,running=False)
  #|    except BaseException:
  #|        shutil.rmtree(d)
  #|        raise
  #|
  #|def write(path,data):
  #|    with tempfile.NamedTemporaryFile(dir=path.parent,delete=False) as f:
  #|        f.write(data if isinstance(data,bytes) else json.dumps(data,ensure_ascii=False).encode())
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
  #|    eventually(vacant)
  #|
  #|def stop_known(states):
  #|    if os.path.lexists(agent):
  #|        path_ok(agent)
  #|        require(any(s and s.get('plist') == digest(agent) for s in states))
  #|        remove_job(label,agent)
  #|        agent.unlink()
  #|    else:
  #|        require(not job(label))
  #|
  #|def start(state):
  #|    no_legacy()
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
  #|    if plan.get('remove'):
  #|        require(not before and not after['running'] and 'legacy' not in after)
  #|        require(re.fullmatch('slot-[a-zA-Z0-9_-]+',after['slot']))
  #|        if os.path.lexists(private/after['slot']):
  #|            shutil.rmtree(folder(after))
  #|        pending.unlink()
  #|    else:
  #|        finish(after,before)
  #|
  #|def change(before,after,handoff=None):
  #|    global fix
  #|    fix = 'Check launchd, the two assigned ports and proxy status. Run dockhand proxy recover if pending.'
  #|    require(after['identity']==identity())
  #|    plan = dict(identity=after['identity'],before=before,after=after)
  #|    if handoff:
  #|        require(inspect_old()==handoff)
  #|        plan['handback'] = handoff
  #|    else:
  #|        no_legacy()
  #|        if before and before['running']:
  #|            if job(label):
  #|                managed(before)
  #|        else:
  #|            require(not job(label) and not os.path.lexists(agent))
  #|            vacant()
  #|    if after['running']:
  #|        agents.mkdir(parents=True,exist_ok=True)
  #|        require(agents.resolve()==agents)
  #|        after['plist'] = hashlib.sha256(launch(after)).hexdigest()
  #|    write(pending,plan)
  #|    try:
  #|        if handoff:
  #|            remove_job(old,original)
  #|            original.rename(saved)
  #|        else:
  #|            stop_known([before])
  #|        write(active,after)
  #|        if after['running']:
  #|            start(after)
  #|        finish(before,after)
  #|    except BaseException:
  #|        restore()
  #|        raise
  #|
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
  #|        require(owns_ports(pid,port))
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
  #|            return owns_ports(pid,port)
  #|        eventually(restored)
  #|    else:
  #|        require(not job(old))
  #|
  #|def rollback(state):
  #|    info = state['legacy']
  #|    no_legacy()
  #|    require(digest(saved)==info['sha'])
  #|    if state['running'] and job(label):
  #|        managed(state)
  #|    write(pending,dict(identity=identity(),before=None,after=state,handback=info))
  #|    restore()
  #|    return legacy_info()
  #|
  #|import signal
  #|policy = private/'policy'
  #|tools = ('git','brew','npm','uv','pixi','mise','codex','claude')
  #|bypass = 'localhost,127.0.0.1,::1,.local,.ts.net,100.64.0.0/10,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,fd7a:115c:a1e0::/48'
  #|
  #|def dispatch(args,state):
  #|    global fix
  #|    fix = 'Use proxy policy set TOOL proxy|direct, show TOOL or clear TOOL. Launch with proxy exec -- TOOL or proxy run -- TOOL.'
  #|    prefs = read(policy) if policy.exists() else {}
  #|    if args[0]=='policy':
  #|        verb,tool,*rest = args[1:]
  #|        require(tool in tools)
  #|        if verb=='set' and rest in (['proxy'],['direct']):
  #|            prefs[tool] = rest[0]
  #|        elif verb=='clear' and not rest:
  #|            prefs.pop(tool,None)
  #|        else:
  #|            require(verb=='show' and not rest)
  #|        if verb!='show':
  #|            write(policy,prefs)
  #|        return dict(tool=tool,policy=prefs.get(tool),effective=prefs.get(tool,'direct'))
  #|    verb,sep,*cmd = args
  #|    require(sep=='--' and cmd and (cmd[0] in tools or verb=='run' and cmd[:2]==['dockhand','tools']))
  #|    env = {k:v for k,v in os.environ.items() if k.lower() not in (
  #|        'http_proxy','https_proxy','all_proxy','no_proxy','npm_config_proxy',
  #|        'npm_config_https_proxy','npm_config_noproxy','mihomo_subscription')}
  #|    if verb=='run' or prefs.get(cmd[0],'direct')=='proxy':
  #|        fix = 'Check dockhand proxy status and start the authenticated proxy first.'
  #|        require(state)
  #|        managed(state)
  #|        address = 'http://'+credential(state)+'@'+host+':'+str(port)
  #|        env.update(HTTP_PROXY=address,HTTPS_PROXY=address,http_proxy=address,https_proxy=address,
  #|                   NO_PROXY=bypass,no_proxy=bypass)
  #|    fix = 'Install the requested executable on PATH.'
  #|    os.umask(original_mask)
  #|    signal.signal(signal.SIGPIPE,signal.SIG_DFL)
  #|    os.execvpe(cmd[0],cmd,env)
  #|
  #|def summary():
  #|    # Root never reads a holder file or connects to the service.
  #|    require(uid == os.geteuid() == 0)
  #|    rows = []
  #|    for user in pwd.getpwall():
  #|        who = user.pw_uid
  #|        if not 600 <= who <= 790 or user.pw_dir != '/Users/'+user.pw_name:
  #|            continue
  #|        status = 'unknown'
  #|        try:
  #|            record = job(label,who)
  #|            if not record:
  #|                status = 'absent'
  #|            else:
  #|                path = Path(user.pw_dir)/'Library/LaunchAgents'/agent.name
  #|                pid = pid_of(record,path)
  #|                first = (who-300)*100+98
  #|                if owns_ports(pid,first,who):
  #|                    status = 'listening'
  #|        except Exception:
  #|            pass
  #|        rows.append(dict(account=user.pw_name,service=status))
  #|    return dict(accounts=rows)
  #|
  #|def control(state,change=None,anonymous=False):
  #|    require(owner(port+1)==service_pid(state))
  #|    conn = http.client.HTTPConnection(host,port+1,timeout=2)
  #|    try:
  #|        headers = {} if anonymous else {'Authorization':'Bearer '+config(state)['secret']}
  #|        if change:
  #|            group,node = change
  #|            conn.request('PUT','/proxies/'+urllib.parse.quote(group,safe=''),json.dumps({'name':node}),headers)
  #|        else:
  #|            conn.request('GET','/proxies',headers=headers)
  #|        result = conn.getresponse()
  #|        if anonymous:
  #|            require(result.status in (401,403))
  #|        elif change:
  #|            require(result.status in (200,204))
  #|        else:
  #|            require(result.status==200)
  #|            return json.loads(result.read())['proxies']
  #|    finally:
  #|        conn.close()
  #|
  #|def current(state):
  #|    info = control(state)
  #|    group = info['Dockhand']['now']
  #|    return group,info[group]['now']
  #|
  #|def choose(state,pair):
  #|    group,node = pair
  #|    control(state,(group,node))
  #|    control(state,('Dockhand',group))
  #|    require(current(state)==pair)
  #|
  #|def remember(state,pair):
  #|    cfg = config(state)
  #|    for item in cfg['proxy-groups']:
  #|        if item['name'] in ('Dockhand',pair[0]):
  #|            name = pair[0] if item['name']=='Dockhand' else pair[1]
  #|            item['proxies'].remove(name)
  #|            item['proxies'].insert(0,name)
  #|    write(folder(state)/'config.yaml',cfg)
  #|
  #|def fetch(password,url,*args):
  #|    proxy_args,curl_input = curl_proxy(password)
  #|    return capture('curl','-q','-fsSL','--proto','=https','--max-time','6','--max-redirs','4',
  #|                   '--noproxy','',*proxy_args,*args,url,
  #|                   data=curl_input,timeout=8,codes=(0,28) if '-r' in args else (0,))
  #|
  #|def check(state):
  #|    def works(fn):
  #|        try:
  #|            fn()
  #|            return True
  #|        except Exception:
  #|            return False
  #|    def controller():
  #|        control(state,anonymous=True)
  #|        current(state)
  #|    service = works(lambda: service_pid(state))
  #|    controller_ok = service and works(controller)
  #|    try:
  #|        require(service and owner(port)==service_pid(state))
  #|        password = credential(state)
  #|    except Exception:
  #|        return dict(service=service,controller=controller_ok,authentication=False,github=None)
  #|    target = works(lambda: fetch(password,'https://github.com/','-I','-o','/dev/null'))
  #|    return dict(service=service,controller=controller_ok,authentication=True,github=target)
  #|
  #|def speed(password,url):
  #|    try:
  #|        output = fetch(password,url,'-r','0-4194303','--max-filesize','4194304',
  #|                       '-o','/dev/null','-w','%{http_code} %{size_download} %{speed_download}')
  #|        code,size,rate = output.split()
  #|        require(code in ('200','206') and int(size)>0)
  #|        return int(float(rate)/1024)
  #|    except Exception:
  #|        return 0
  #|
  #|def measure(state):
  #|    managed(state)
  #|    password = credential(state)
  #|    base = 'https://downloads.claude.ai/claude-code-releases'
  #|    github = 'https://github.com/astral-sh/uv/releases/download/0.13.6/uv-aarch64-apple-darwin.tar.gz'
  #|    try:
  #|        version = fetch(password,base+'/latest','--max-filesize','1024').strip()
  #|        require(re.fullmatch(r'\d+\.\d+\.\d+',version))
  #|        claude = speed(password,base+'/'+version+'/darwin-arm64/claude')
  #|    except Exception:
  #|        claude = 0
  #|    return claude,speed(password,github)
  #|
  #|def optimize(state,original_pair,choices):
  #|    group, node = original_pair
  #|    best, rates = original_pair,measure(state)
  #|    if min(rates) < 1024:
  #|        for other in [n for n in choices[group] if n!=node][:6]:
  #|            choose(state,(group,other))
  #|            trial = measure(state)
  #|            if min(trial)>0 and (min(trial),sum(trial))>(min(rates),sum(rates)):
  #|                best,rates = (group,other),trial
  #|        choose(state,best)
  #|        if best != original_pair:
  #|            rates = measure(state)
  #|            require(min(rates)>0)
  #|            remember(state,best)
  #|    return dict(group=group,node=best[1],claude_kib=rates[0],github_kib=rates[1],fast=min(rates)>=1024)
  #|
  #|def route(args,state):
  #|    global fix
  #|    fix = 'Check dockhand proxy status, start and inspect the selector with dockhand proxy select.'
  #|    if args == ['check']:
  #|        return check(state)
  #|    if args == ['optimize']:
  #|        return dict(confirm='dockhand proxy optimize --apply',warning='Up to 64 MiB of samples plus metadata. Temporarily changes routing for all your proxy clients.')
  #|    require(health(state))
  #|    cfg = config(state)
  #|    choices = {g['name']:g['proxies'] for g in cfg['proxy-groups'][1:]}
  #|    pair = selection(cfg)
  #|    group = pair[0]
  #|    if args[:2]==['select','--group'] and len(args)>=3:
  #|        group = args[2]
  #|        args = [args[0],*args[3:]]
  #|    require(group in choices)
  #|    if args==['select']:
  #|        return dict(current=pair,groups=list(choices),group=group,nodes=choices[group])
  #|    if args[0]=='select':
  #|        if args[1:]==['--region','jp']:
  #|            node = next(n for n in choices[group] if re.search(r'日本|🇯🇵|東京|东京|大阪|(?<![a-z])(?:jp|japan|tokyo|osaka)(?![a-z])',n,re.I))
  #|        else:
  #|            node, = args[1:]
  #|        require(node in choices[group])
  #|    else:
  #|        require(args==['optimize','--apply'])
  #|    try:
  #|        if args[0]=='optimize':
  #|            return optimize(state,pair,choices)
  #|        choose(state,(group,node))
  #|        remember(state,(group,node))
  #|        return dict(group=group,node=node)
  #|    except BaseException:
  #|        choose(state,pair)
  #|        raise
  #|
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
  #|    if args[:1]==['remove'] and not private.exists() and args[1:] in (['--dry-run'],['--confirm']):
  #|        return dict(changed=False)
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
  #|        previous = inspect_old()
  #|        change(None,dict(stage(None),running=True,legacy=previous),previous)
  #|        return dict(service='running',retire=False)
  #|    if args in (['remove','--dry-run'],['remove','--confirm']):
  #|        fix = 'Stop the proxy first. For takeover use dockhand proxy rollback. If pending run dockhand proxy recover.'
  #|        if not state:
  #|            return dict(changed=False)
  #|        require(not state['running'] and 'legacy' not in state and not saved.exists())
  #|        require(not job(label) and not os.path.lexists(agent))
  #|        folder(state)
  #|        if args[-1]=='--confirm':
  #|            write(pending,dict(identity=identity(),before=None,after=state,remove=True))
  #|            restore()
  #|        return dict(changed=True,undo=None,irreversible='Removes the stopped proxy slot. Run dockhand proxy setup to create a fresh one.')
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
  #|if __name__ == '__main__':
  #|    try:
  #|        print(json.dumps(command(json.loads(sys.argv[1]))))
  #|    except (Exception,KeyboardInterrupt):
  #|        print(json.dumps(dict(error='proxy_unavailable',fix=fix)))
  #|        sys.exit(1)
  #|
