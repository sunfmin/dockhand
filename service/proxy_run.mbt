///|
let proxy_run : String =
  #|import signal
  #|policy = private/'policy'
  #|tools = ('git','brew','npm','uv','codex','claude')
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
  #|    require(sep=='--' and cmd and cmd[0] in tools)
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
