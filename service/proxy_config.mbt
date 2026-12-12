///|
let proxy_config : String =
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
  #|        for key in ('password','uuid'):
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
  #|        (d/'config.yaml').write_text(json.dumps(cfg,ensure_ascii=False))
  #|        fix = 'Check the approved mihomo version and supported subscription fields. Retry setup or update.'
  #|        capture(binary,'-t','-d',d,timeout=15)
  #|        return dict(identity=identity(),slot=d.name,sha=approved,pin=pin,running=False)
  #|    except BaseException:
  #|        shutil.rmtree(d)
  #|        raise
