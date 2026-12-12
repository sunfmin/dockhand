///|
let proxy_routes : String =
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
  #|    write(folder(state)/'config.yaml',json.dumps(cfg,ensure_ascii=False).encode())
  #|
  #|def fetch(password,url,*args):
  #|    return capture('curl','-q','-fsSL','--proto','=https','--max-time','6','--max-redirs','4',
  #|                   '--noproxy','','--proxy','http://'+host+':'+str(port),'--config','-',*args,url,
  #|                   data=curl_auth(password),timeout=8,codes=(0,28) if '-r' in args else (0,))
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
  #|def rank(pair):
  #|    return min(pair),sum(pair)
  #|
  #|def optimize(state,original_pair,choices):
  #|    group, node = original_pair
  #|    best, rates = original_pair,measure(state)
  #|    if min(rates) < 1024:
  #|        for other in [n for n in choices[group] if n!=node][:6]:
  #|            choose(state,(group,other))
  #|            trial = measure(state)
  #|            if min(trial)>0 and rank(trial)>rank(rates):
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
