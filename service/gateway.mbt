///|
/// Resolve the managed Rex identity under the same lock as replacement.
/// No owner can select a PID, interface or gateway through the API.
async fn rex_listener(store : @db.Store, db : String) -> Int32 {
  let m = manager(db, label=REX_LABEL)
  let intent = store.read(rex_intent)
  guard intent.pin != "" &&
    intent.pending == "" &&
    @fs.kind(m.path, follow_symlink=false) == Regular &&
    @fs.read_text(m.path) == m.rex_unit(intent.pin) else {
    return 0
  }
  let v = m.observe_rex()
  guard v.verified() &&
    v.manager == REX_LABEL &&
    v.host == intent.host &&
    v.network == "running" &&
    v.node != "" &&
    (intent.node == "" || v.node == intent.node) else {
    return 0
  }
  v.pid
}

///|
async fn observe_mapping(
  store : @db.Store,
  m : Manager,
  node : String,
  old : Lease,
  write : Bool,
  redact~ : Bool = false,
) -> Json {
  let pid = if node == "rex" {
    rex_listener(store, m.db) catch {
      _ => 0
    }
  } else if health("tailscale") == "running" {
    -1
  } else {
    0
  }
  let result = inspect_local("python3", [
    "-I",
    "-S",
    "-c",
    renewal_probe + "\n" + gateway,
    if m.mac {
      "mac"
    } else {
      "linux"
    },
    node,
    pid.to_string(),
    old.port.max(@core.import_port(old.imported)).to_string(),
    old.tag,
    if write {
      "renew"
    } else {
      "inspect"
    },
    @jobs.pid().to_string(),
  ])
  guard result is Ok(text) &&
    (@json.parse(text) catch { _ => Json::null() }) is Object(fields) else {
    return { "result": "unavailable" }
  }
  if (write || redact) && fields.get("gateway") is Some(String(address)) {
    fields.remove("gateway")
    fields["gateway_hash"] = Json::string(digest(@utf8.encode(address)))
  }
  Json::object(fields)
}

///|
/// Share job and file checks between inventory and every renewal.
let renewal_probe : String =
  #|import json, os, subprocess, sys
  #|def run(*args):
  #|    return subprocess.check_output(args, text=True, timeout=1)
  #|
  #|def legacy(mac, rex):
  #|    name = 'rex-udp-relay' if rex else 'tailscale-port-map'
  #|    if not mac:
  #|        return any(run('systemctl', *(['--user'] if rex else []), verb,
  #|                       '--all', '--no-legend', '--no-pager', '*'+name+'*').strip()
  #|                   for verb in ('list-units','list-unit-files'))
  #|    domains = ['user/'+str(os.getuid()),'gui/'+str(os.getuid())] if rex else ['system']
  #|    folder = os.path.expanduser('~/Library/LaunchAgents') if rex else '/Library/LaunchDaemons'
  #|    label = 'orca-studio.'+name
  #|    try:
  #|        os.lstat(folder+'/'+label+'.plist')
  #|        return True
  #|    except FileNotFoundError:
  #|        pass
  #|    for domain in domains:
  #|        try:
  #|            run('launchctl','print',domain+'/'+label)
  #|            return True
  #|        except subprocess.CalledProcessError as e:
  #|            if e.returncode != 113:
  #|                raise
  #|    return False
  #|

///|
/// Resolve the route and SSDP control endpoint afresh. Never follow
/// redirects or contact a URL off the gateway.
let gateway : String =
  #|import http.client, ipaddress, re, socket, time
  #|import urllib.parse as url
  #|import xml.etree.ElementTree as xml
  #|platform, node, pid, fixed, tag, action, runner = sys.argv[1:]
  #|mac, rex = platform == 'mac', node == 'rex'
  #|protocols = []
  #|out = dict(protocols=protocols, result='unavailable', legacy=None, lease=None,
  #|           pid=None, internal=None, external=None, gateway=None)
  #|
  #|def listener():
  #|    p = int(pid)
  #|    if p < 0:
  #|        if mac:
  #|            status = run('launchctl','print','system/com.tailscale.tailscaled')
  #|            p = int(re.search(r'(?m)^\s*pid = (\d+)\s*$',status)[1])
  #|        else:
  #|            p = int(run('systemctl','show','--property=MainPID','--value','tailscaled.service'))
  #|    if p <= 0:
  #|        raise ValueError()
  #|    rows = run('lsof','-nP','-a','-p',str(p),'-i4UDP','-Fn').splitlines()
  #|    if [r for r in rows if r.startswith('p')] != ['p'+str(p)]:
  #|        raise ValueError()
  #|    address, = [r[1:] for r in rows if r.startswith('n') and '->' not in r]
  #|    host, port = address.rsplit(':',1)
  #|    if host not in ('*','0.0.0.0',lan) or not 1024 <= int(port) <= 65535:
  #|        raise ValueError()
  #|    return p, int(port)
  #|
  #|def route():
  #|    if mac:
  #|        raw = run('route','-n','get','default')
  #|        address = re.search(r'(?m)^\s*gateway: (\S+)',raw)[1]
  #|    else:
  #|        address = json.loads(run('ip','-j','-4','route','show','default'))[0]['gateway']
  #|    return str(ipaddress.IPv4Address(address))
  #|
  #|def udp():
  #|    s = socket.socket(socket.AF_INET,socket.SOCK_DGRAM)
  #|    s.settimeout(.25)
  #|    return s
  #|
  #|def discover():
  #|    with udp() as s:
  #|        s.bind((lan,0))
  #|        s.setsockopt(socket.IPPROTO_IP,socket.IP_MULTICAST_IF,socket.inet_aton(lan))
  #|        s.sendto(b'M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: "ssdp:discover"\r\nMX: 1\r\nST: upnp:rootdevice\r\n\r\n',('239.255.255.250',1900))
  #|        until = time.monotonic()+1.2
  #|        while time.monotonic()<until:
  #|            s.settimeout(until-time.monotonic())
  #|            packet, peer = s.recvfrom(8192)
  #|            if peer[0] == gw:
  #|                match = re.search(br'(?im)^location:\s*(http://\S+)',packet)
  #|                if match:
  #|                    return match[1].decode('ascii')
  #|    raise ValueError()
  #|
  #|def request(endpoint, data=None, headers=None):
  #|    u = url.urlsplit(endpoint)
  #|    if u.scheme != 'http' or u.hostname != gw or u.username is not None:
  #|        raise ValueError()
  #|    conn = http.client.HTTPConnection(gw,u.port or 80,timeout=.7,source_address=(lan,0))
  #|    try:
  #|        conn.request('POST' if data else 'GET',url.urlunsplit(('', '', u.path, u.query, '')),data,headers or {})
  #|        response = conn.getresponse()
  #|        raw = response.read(131073)
  #|        if len(raw)>131072 or b'<!DOCTYPE' in raw.upper() or b'<!ENTITY' in raw.upper() or b'\x00' in raw:
  #|            raise ValueError()
  #|        return response.status,xml.fromstring(raw)
  #|    finally:
  #|        conn.close()
  #|
  #|def soap(op, fields):
  #|    body = ''.join('<New%s>%s</New%s>'%(k,v,k) for k,v in fields.items())
  #|    data = ('<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" '
  #|            's:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body>'
  #|            '<u:%s xmlns:u="%s">%s</u:%s></s:Body></s:Envelope>'%(op,service,body,op))
  #|    status, root = request(control,data,{'Content-Type':'text/xml; charset="utf-8"',
  #|                                        'SOAPAction':'"%s#%s"'%(service,op)})
  #|    end = {'GetSpecificPortMappingEntry':'714','GetGenericPortMappingEntry':'713'}
  #|    if status==500 and op in end and root.findtext('./{*}Body/{*}Fault//{*}errorCode')==end[op]:
  #|        return None
  #|    reply = root.find('./{*}Body/{'+service+'}'+op+'Response')
  #|    if status!=200 or reply is None:
  #|        raise ValueError()
  #|    row = {e.tag.split('}')[-1]:e.text for e in reply}
  #|    if len(row)!=len(reply):
  #|        raise ValueError()
  #|    return row
  #|
  #|def listing():
  #|    matches = []
  #|    for i in range(64):
  #|        row = soap('GetGenericPortMappingEntry',dict(PortMappingIndex=i))
  #|        if row is None:
  #|            return matches
  #|        if (row['NewProtocol']=='UDP' and row['NewInternalClient']==lan and
  #|            int(row['NewInternalPort'])==inside and row['NewEnabled'] in ('1','true')):
  #|            matches.append(dict(external=int(row['NewExternalPort']),lease=int(row['NewLeaseDuration'])))
  #|
  #|def read():
  #|    out['external'] = out['lease'] = None
  #|    row = soap('GetSpecificPortMappingEntry',key)
  #|    if row is None:
  #|        return 'missing'
  #|    if (row['NewInternalClient']!=lan or int(row['NewInternalPort'])!=inside or
  #|        row['NewEnabled'] not in ('1','true')):
  #|        return 'conflict'
  #|    out.update(external=key['ExternalPort'],lease=int(row['NewLeaseDuration']))
  #|    if not tag or row['NewPortMappingDescription']!=owner or not 0 < out['lease'] <= 180:
  #|        return 'conflict'
  #|    return 'verified'
  #|
  #|lan = None
  #|try:
  #|    out['legacy'] = legacy(mac, rex)
  #|except Exception:
  #|    pass
  #|try:
  #|    gw = out['gateway'] = route()
  #|    with udp() as s:
  #|        s.connect((gw,5351))
  #|        lan = s.getsockname()[0]
  #|        for name, probe, size in [('nat-pmp',bytes(2),12),
  #|                ('pcp',b'\x02'+bytes(9)+b'\xff\xff'+socket.inet_aton(lan),24)]:
  #|            try:
  #|                s.send(probe)
  #|                reply = s.recv(1024)
  #|                if len(reply)>=size and reply[:4]==probe[:1]+b'\x80\x00\x00':
  #|                    protocols.append(name)
  #|            except OSError:
  #|                pass
  #|except Exception:
  #|    pass
  #|try:
  #|    process, inside = listener()
  #|    out.update(pid=process,internal=inside,target=max(0,int(fixed)) or inside)
  #|except Exception:
  #|    pass
  #|try:
  #|    if lan is None:
  #|        raise ValueError()
  #|    location = discover()
  #|    status, root = request(location)
  #|    if status!=200:
  #|        raise ValueError()
  #|    for entry in root.iterfind('.//{*}service'):
  #|        service = entry.findtext('{*}serviceType','')
  #|        if re.fullmatch(r'urn:schemas-upnp-org:service:WAN(IP|PPP)Connection:[12]',service):
  #|            control = url.urljoin(root.findtext('{*}URLBase') or location,entry.findtext('{*}controlURL'))
  #|            protocols.append('upnp')
  #|            break
  #|    else:
  #|        raise ValueError()
  #|    if out['internal']:
  #|        key = dict(RemoteHost='',ExternalPort=out['target'],Protocol='UDP')
  #|        owner = 'dockhand-'+tag
  #|        state = read()
  #|        if out['legacy'] is not False:
  #|            out['result'] = 'observing'
  #|        elif action=='inspect' or state=='conflict':
  #|            out['result'] = state
  #|        elif (re.fullmatch('[a-f0-9]{24}',tag) and route()==gw and listener()==(process,inside)
  #|              and not legacy(mac, rex) and os.getppid()==int(runner)):
  #|            soap('AddPortMapping',dict(key,InternalPort=inside,InternalClient=lan,
  #|                  Enabled=1,PortMappingDescription=owner,LeaseDuration=180))
  #|            out['result'] = read()
  #|        if action=='inspect' or out['legacy']:
  #|            out['mappings'] = None
  #|            out['mappings'] = listing()
  #|except Exception:
  #|    pass
  #|print(json.dumps(out))
