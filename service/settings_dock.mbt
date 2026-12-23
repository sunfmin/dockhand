///|
let settings_dock : String =
  #|labels = {'Desktop & Dock':'Animate opening applications','桌面与程序坞':'弹跳打开应用程序'}
  #|extension = '/System/Library/ExtensionKit/Extensions/DesktopSettings.appex/Contents/MacOS/DesktopSettings'
  #|review = 'Run dockhand mac settings view dock again. Check the current value before changing it.'
  #|visible = 'Show Animate opening applications in Desktop & Dock, unobscured and enabled. Use Screen Sharing for unsupported layouts and protected controls.'
  #|
  #|def operable(row):
  #|    require('CGSSessionScreenIsLocked' not in row or lock_state(row)=='unlocked',handoff)
  #|    return uid,row.get('kCGSSessionIDKey'),lock_state(row)
  #|
  #|def observe(ax):
  #|    global fix
  #|    fix = focus
  #|    login = operable(session())
  #|    get = ax.get
  #|    app = get(ax.system,'FocusedApplication')
  #|    pid = ax.pid(app)
  #|    owner = process_identity(pid,settings/'Contents/MacOS/System Settings')
  #|    windows = get(app,'Windows')
  #|    require(windows and len(windows)==1)
  #|    win = windows[0]
  #|    def foreground():
  #|        require(ax.equal(app,get(ax.system,'FocusedApplication')) and get(app,'Frontmost') is True
  #|                and ax.equal(win,get(app,'FocusedWindow')) and ax.pid(win)==pid
  #|                and get(win,'Main') is True and get(win,'Modal') is False
  #|                and get(win,'Minimized') is False,focus)
  #|    foreground()
  #|    title = get(win,'Title')
  #|    require(get(win,'Role')=='AXWindow' and get(win,'Subrole')=='AXStandardWindow' and title in labels)
  #|    number = ax.window(win)
  #|    stack = [(win,())]
  #|    matches = []
  #|    for _ in range(1024):
  #|        node,path = stack.pop()
  #|        role = get(node,'Role')
  #|        require(role and role not in ('AXSheet','AXDialog','AXPopover','AXMenu','AXAlert')
  #|                and not (path and role=='AXWindow'))
  #|        if role=='AXCheckBox' and labels[title] in (get(node,'Title'),get(node,'Description')):
  #|            matches.append((node,path))
  #|        children = get(node,'Children') or []
  #|        require(len(path)<64 and len(stack)+len(children)<=1024)
  #|        stack.extend((child,path+(i,)) for i,child in enumerate(children))
  #|        if not stack:
  #|            break
  #|    require(not stack and len(matches)==1,visible)
  #|    node,path = matches[0]
  #|    provider = ax.pid(node)
  #|    source = owner if provider==pid else process_identity(provider,extension)
  #|    require(login==operable(session()) and owner==process_identity(pid,settings/'Contents/MacOS/System Settings'),focus)
  #|    foreground()
  #|    require(get(win,'Title')==title and ax.window(win)==number and get(node,'Role')=='AXCheckBox'
  #|            and labels[title] in (get(node,'Title'),get(node,'Description'))
  #|            and get(node,'Enabled') is True and ax.exposed(node),visible)
  #|    value = get(node,'Value')
  #|    require(value in (0,1),visible)
  #|    identity = (login,owner,number,title,source,path,get(node,'Identifier'))
  #|    foreground()
  #|    return identity,node,'on' if value else 'off'
  #|
  #|def snapshot(identity,value,stamp):
  #|    state = json.dumps([identity,value,stamp]).encode()
  #|    return str(stamp)+'.'+hashlib.sha256(state).hexdigest()
  #|
  #|def control(args,row):
  #|    global fix
  #|    operable(row)
  #|    fix = access
  #|    ax = Accessibility()
  #|    identity,node,value = observe(ax)
  #|    result = dict(mac='settings',page='dock',control='animate',value=value,
  #|                  snapshot=snapshot(identity,value,int(time.time())),status='observed')
  #|    if args==['view','dock']:
  #|        return result
  #|    require(args[:3]==['set','dock','animate'] and args[3] in ('on','off')
  #|            and args[5:] in ([],['--dry-run']),review)
  #|    desired,token = args[3:5]
  #|    stamp = int(token.split('.')[0])
  #|    require(0<=time.time()-stamp<=60 and token==snapshot(identity,value,stamp),review)
  #|    if len(args)==6 or desired==value:
  #|        return dict(result,status='preview' if len(args)==6 else 'unchanged',changed=desired!=value)
  #|    current,target,now = observe(ax)
  #|    require(current==identity and ax.equal(node,target) and value==now and 0<=time.time()-stamp<=60,review)
  #|    unknown = dict(mac='settings',page='dock',control='animate',status='unverified',changed=None,fix=review)
  #|    try:
  #|        if ax.press(target):
  #|            time.sleep(0.25)
  #|            after,_,seen = observe(ax)
  #|            if after==identity and seen==desired:
  #|                fresh = snapshot(after,seen,int(time.time()))
  #|                return dict(result,status='verified',changed=True,value=seen,snapshot=fresh,
  #|                            undo=f'dockhand mac settings set dock animate {value} {fresh}')
  #|    except Exception:
  #|        pass
  #|    return unknown
