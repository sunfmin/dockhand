///|
/// Run the whole filesystem operation after the UID switch. In particular
/// the owner process never opens an archive or follows a home symlink.
let dev_script : String =
  #|import fcntl, hashlib, json, os, re, shutil, socket, subprocess, sys, tarfile, tempfile
  #|from pathlib import Path
  #|os.umask(0o077)
  #|os.chdir(os.environ['HOME'])
  #|root=Path.cwd()/'.dockhand'
  #|current=root/'current'
  #|apply, port, packages, approved=sys.argv[1:]
  #|apply=apply=='apply'
  #|approved=json.loads(approved)
  #|packages=json.loads(packages)
  #|port=int(port)
  #|proxy='off'
  #|curl_input=b''
  #|if port:
  #|    try:
  #|        require(not root.is_symlink() and not private.is_symlink() and not pending.exists())
  #|        if active.exists() or active.is_symlink():
  #|            holder=load_state()
  #|            managed(holder)
  #|            curl_input=('proxy-user = "'+credential(holder)+'"\n').encode()
  #|        else:
  #|            require(not agent.exists() and not job(label) and owner(port))
  #|            socket.create_connection((host,port),1).close()
  #|        proxy='listening'
  #|    except Exception:
  #|        proxy='offline'
  #|def run(exe,*args):
  #|    try:
  #|        p=subprocess.run([exe,*args],timeout=4,stdin=subprocess.DEVNULL,
  #|                         stderr=subprocess.DEVNULL,stdout=subprocess.PIPE)
  #|        if p.returncode==0:
  #|            return p.stdout[:256].decode('ascii','ignore')
  #|    except (OSError, subprocess.TimeoutExpired):
  #|        pass
  #|    return None
  #|def version(exe):
  #|    if not exe.is_file() or exe.is_symlink():
  #|        return ''
  #|    flag={'go':'version','mihomo':'-v'}.get(exe.name,'--version')
  #|    text=run(exe,flag) or ''
  #|    m=re.search(r'(?<![0-9.])[0-9]+(?:\.[0-9]+)+(?![a-zA-Z0-9.-])',text)
  #|    return m.group() if m else 'unknown'
  #|def valid(file,p):
  #|    if file.is_symlink() or not file.is_file() or file.stat().st_size!=p['bytes']:
  #|        return False
  #|    digest=hashlib.sha256()
  #|    with file.open('rb') as f:
  #|        for block in iter(lambda:f.read(1048576),b''):
  #|            digest.update(block)
  #|    return digest.hexdigest()==p['sha256']
  #|def unpack(file,folder):
  #|    with tarfile.open(file,'r:gz') as tar:
  #|        remaining=4000000000
  #|        for item in tar:
  #|            if item.isdir():
  #|                continue
  #|            remaining-=item.size
  #|            if not item.isfile() or item.name.startswith('/') or '..' in Path(item.name).parts or remaining<0:
  #|                raise ValueError()
  #|            dest=folder/item.name
  #|            dest.parent.mkdir(parents=True,exist_ok=True)
  #|            with tar.extractfile(item) as src, dest.open('xb') as out:
  #|                shutil.copyfileobj(src,out)
  #|            dest.chmod(0o700 if item.mode & 0o111 else 0o600)
  #|def install(p,exe,want):
  #|    folder=exe.parent.parent
  #|    cache=root/'cache'/(p['sha256']+'.tar.gz')
  #|    step='permission'
  #|    cached=False
  #|    try:
  #|        if folder.is_symlink() or exe.parent.is_symlink():
  #|            return 'permission','',False
  #|        got=version(exe)
  #|        if not p['sha256']:
  #|            return 'source',got,False
  #|        def approved_binary(path):
  #|            receipt=path.parent.parent/'.verified'
  #|            return receipt.is_file() and receipt.read_text()==hashlib.sha256(path.read_bytes()).hexdigest()
  #|        if got==want and (exe.name!='mihomo' or approved_binary(exe)):
  #|            return 'ready',got,False
  #|        cached=valid(cache,p)
  #|        if not cached:
  #|            if not p['url']:
  #|                return ('checksum' if cache.exists() else 'cache'),got,False
  #|            if proxy=='offline':
  #|                return 'proxy',got,False
  #|            if p['pin'] not in approved:
  #|                return 'download',got,False
  #|            cache.parent.mkdir(exist_ok=True)
  #|            with tempfile.TemporaryDirectory(dir=cache.parent) as tmp:
  #|                file=Path(tmp)/'download'
  #|                step='proxy_download' if port else 'download'
  #|                args=['curl','-q','-fsS','--max-time','90','--max-filesize',str(p['bytes']),'--proto','=https']
  #|                if port:
  #|                    args+=['--proxy','http://127.0.0.1:'+str(port)]
  #|                    if curl_input:
  #|                        args+=['--config','-']
  #|                subprocess.run([*args,'-o',file,p['url']],input=curl_input,check=True,stderr=subprocess.DEVNULL,stdout=subprocess.DEVNULL)
  #|                if not valid(file,p):
  #|                    return 'checksum',got,False
  #|                file.replace(cache)
  #|                cached=True
  #|        if not apply:
  #|            return 'install',got,True
  #|        step='permission'
  #|        folder.parent.mkdir(exist_ok=True)
  #|        with tempfile.TemporaryDirectory(dir=folder.parent) as tmp:
  #|            stage=Path(tmp)/'new'
  #|            step='unpack'
  #|            unpack(cache,stage)
  #|            got=version(stage/'bin'/exe.name)
  #|            if got!=want:
  #|                return 'version',got,True
  #|            step='permission'
  #|            if exe.name=='mihomo':
  #|                (stage/'.verified').write_text(hashlib.sha256((stage/'bin'/exe.name).read_bytes()).hexdigest())
  #|            if folder.exists():
  #|                folder.rename(folder.parent/('old-'+Path(tmp).name))
  #|            stage.rename(folder)
  #|            return 'ready',version(exe),True
  #|    except Exception:
  #|        return step,'',cached
  #|def activate(links):
  #|    if current.is_symlink():
  #|        if not re.fullmatch(r'sets/set-[a-zA-Z0-9_-]+',os.readlink(current)):
  #|            return 'occupied'
  #|        if (current/'bin').is_dir() and {p.name:p.resolve() for p in (current/'bin').iterdir()}==links:
  #|            return 'active'
  #|    elif current.exists():
  #|        return 'occupied'
  #|    elif not links:
  #|        return 'active'
  #|    if not apply:
  #|        return 'switch'
  #|    if not links:
  #|        current.unlink()
  #|    else:
  #|        (root/'sets').mkdir(exist_ok=True)
  #|        folder=Path(tempfile.mkdtemp(prefix='set-',dir=root/'sets'))
  #|        (folder/'bin').mkdir()
  #|        for name,path in links.items():
  #|            (folder/'bin'/name).symlink_to(path)
  #|        link=folder/'link'
  #|        link.symlink_to(folder.relative_to(root))
  #|        link.replace(current)
  #|    return 'active'
  #|if any(p.is_symlink() for p in [root,root/'sets',root/'cache',root/'tools']):
  #|    sys.exit(1)
  #|if apply:
  #|    root.mkdir(exist_ok=True)
  #|    lock=os.open(root,os.O_RDONLY)
  #|    fcntl.flock(lock,fcntl.LOCK_EX)
  #|links={}
  #|rows=[]
  #|for p in packages:
  #|    name,want=p['pin'].split('@')
  #|    exe=root/'tools'/p['pin']/'bin'/name
  #|    links[name]=exe
  #|    step,got,cached=install(p,exe,want)
  #|    if step=='ready' and got!=want:
  #|        step='version'
  #|    login='none'
  #|    if name=='codex' and step=='ready':
  #|        login='handoff' if run(exe,'login','status') is None else 'authenticated'
  #|    rows.append(dict(pin=p['pin'],step=step,observed=got,cached=cached,login=login))
  #|try:
  #|    state=activate(links) if all(r['step']=='ready' for r in rows) else 'pending'
  #|except OSError:
  #|    state='permission'
  #|print(json.dumps(dict(state=state,proxy=proxy,rows=rows,writable=os.access(root if root.exists() else '.',os.W_OK))))

///|
async fn Reservation::dev_run(
  r : Reservation,
  name : String,
  packages : Array[@core.Package],
  proxy : Bool,
  approved : Array[String]?,
) -> @core.Observation? {
  let port = if proxy { r.base + 98 } else { 0 }
  let result = r.system(name, "dev", extra=[
    proxy_boundary + "\n" + dev_script,
    if approved is None {
      "probe"
    } else {
      "apply"
    },
    port.to_string(),
    ToJson::to_json(packages).stringify(),
    ToJson::to_json(approved.unwrap_or([])).stringify(),
  ])
  @core.observation(@json.parse(result), packages) catch {
    _ => None
  }
}
