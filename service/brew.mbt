///|
let brew_action : String =
  #|def brew_install(kind,name,version,mirror,env,apply):
  #|    global fix
  #|    apps = home/'Applications'
  #|    safe(apps)
  #|    if brew.is_symlink():
  #|        managed_link(brew)
  #|    else:
  #|        safe(brew)
  #|    if mirror:
  #|        require(re.fullmatch(r'https://[A-Za-z0-9.-]+(?:/[\w.-]+)*',mirror))
  #|        env.update(HOMEBREW_BOTTLE_DOMAIN=mirror,HOMEBREW_API_DOMAIN=mirror+'/api')
  #|    plan = dict(prefix=str(brew),source=mirror or 'default',appdir=str(apps))
  #|    if not apply:
  #|        return plan
  #|    env.update(NONINTERACTIVE='1',HOMEBREW_NO_AUTO_UPDATE='1',HOMEBREW_NO_ANALYTICS='1',
  #|               HOMEBREW_NO_BOTTLE_SOURCE_FALLBACK='1',HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK='1',
  #|               HOMEBREW_NO_INSTALL_CLEANUP='1',HOMEBREW_NO_UPGRADE_QUIT_CASKS='1',
  #|               HOMEBREW_CASK_OPTS='--appdir='+str(apps))
  #|    tool = brew/'bin/brew'
  #|    require(tool.resolve().is_relative_to(brew.resolve()) and tool.is_file(),
  #|            'Check ~/homebrew or bootstrap a verified brew archive. See dockhand tools --help.')
  #|    def call(*args):
  #|        return execute(env,tool,*args).strip()
  #|    require(Path(call('--prefix')).resolve()==brew.resolve())
  #|    flag = '--'+kind
  #|    def installed():
  #|        return call('list',flag,'--versions').splitlines()
  #|    def versions():
  #|        return [v for line in installed() if line.split()[:1]==[name] for v in line.split()[1:]]
  #|    before = versions()
  #|    if version in before:
  #|        return dict(plan,changed=False)
  #|    verb = 'upgrade' if before else 'install'
  #|    if kind=='formula':
  #|        fix = 'Check the pin and relocatable bottles for all dependencies. For source builds use dockhand tools install pixi '+name+'@'+version+'.'
  #|        tag = call('ruby','-e','puts Utils::Bottles.tag.to_sym')
  #|        deps = call('deps','--formula',name).splitlines()
  #|        wanted = {name,*deps}
  #|        rows = json.loads(call('info','--json=v2','--formula',*sorted(wanted)))['formulae']
  #|        require(tag and {r['name'] for r in rows}==wanted)
  #|        for row in rows:
  #|            files = row['bottle']['stable']['files']
  #|            require((files.get(tag) or files.get('all') or {}).get('cellar') in (':any',':any_skip_relocation'))
  #|            if row['name']==name:
  #|                revision = row['revision']
  #|                require(row['versions']['stable']+('_'+str(revision) if revision else '')==version)
  #|        options = ['--force-bottle']
  #|    else:
  #|        fix = 'Use a checksummed, app-only cask without installers, hooks or dependencies. Verify its published version.'
  #|        row, = json.loads(call('info','--json=v2','--cask',name))['casks']
  #|        require(row['token']==name and row['version']==version and re.fullmatch('[a-f0-9]{64}',row['sha256']))
  #|        require(not row.get('depends_on',{}).keys() & {'formula','cask'})
  #|        require(row['artifacts'] and all(set(a)=={'app'} and len(a['app'])==1 and
  #|                re.fullmatch(r'[^/]+\.app',a['app'][0]) for a in row['artifacts']))
  #|        apps.mkdir(exist_ok=True)
  #|        options = ['--require-sha','--skip-cask-deps']
  #|        if not before:
  #|            options.append('--appdir='+str(apps))
  #|    fix = 'Inspect ~/homebrew/bin/brew list, free space and the approved source. Repeat the same pin after repair.'
  #|    call(verb,flag,*options,name)
  #|    require(version in versions())
  #|    return dict(plan,changed=True,previous=before)
