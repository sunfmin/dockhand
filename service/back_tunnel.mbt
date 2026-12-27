///|
/// A working outer SSH keepalive can hide a stalled forwarded listener.
/// Test the inner SSH greeting from the peer, without sending a credential.
let back_tunnel : String =
  #|probe = r'''
  #|use IO::Socket::INET;
  #|$SIG{ALRM} = sub { print "NO-BANNER\n"; exit };
  #|alarm 10;
  #|my $s = IO::Socket::INET->new(PeerAddr=>'127.0.0.1',PeerPort=>$ARGV[0],Timeout=>5);
  #|my $prefix;
  #|print($s && read($s,$prefix,8)==8 && $prefix eq 'SSH-2.0-' ? "BANNER-OK\n" : "NO-BANNER\n");
  #|'''
  #|
  #|def received(pid):
  #|    try:
  #|        rows = subprocess.check_output(['/usr/bin/nettop','-P','-L','1','-n','-x','-p',str(pid),'-J','bytes_in'],
  #|            env=clean,stdin=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=5).splitlines()
  #|        return int(rows[1].split(b',')[1])
  #|    except (IndexError,ValueError,OSError,subprocess.SubprocessError):
  #|        return None
  #|
  #|def watch(proc,peer,port):
  #|    misses = 0
  #|    while proc.poll() is None:
  #|        before = received(proc.pid)
  #|        try:
  #|            proc.wait(timeout=60)
  #|            return
  #|        except subprocess.TimeoutExpired:
  #|            pass
  #|        try:
  #|            reply = remote(peer,['/usr/bin/perl','-',str(port)],probe,timeout=25)
  #|        except (ValueError,OSError,subprocess.SubprocessError):
  #|            # The peer itself is unreachable. Let SSH keepalives decide.
  #|            continue
  #|        if reply==b'BANNER-OK\n':
  #|            misses = 0
  #|        elif reply==b'NO-BANNER\n':
  #|            # A large transfer can delay the next handshake by over a minute.
  #|            after = received(proc.pid)
  #|            if before is not None and after is not None and after-before>=65536:
  #|                misses = 0
  #|                print('Busy tunnel, keeping the transfer.',file=sys.stderr)
  #|                continue
  #|            misses += 1
  #|            print(f'No SSH banner ({misses}/2).',file=sys.stderr)
  #|            if misses==2:
  #|                return
  #|
  #|def run_tunnel(peer,port):
  #|    label = tunnel_label(peer)
  #|    require((job(label) or {}).get('pid')==str(os.getpid()))
  #|    require(tunnel_info(label)==dict(peer=peer,port=port,runner='dockhand'))
  #|    require(local_owner(local_port)==(job(sshd) or {}).get('pid'))
  #|    cmd = [*ssh,'-N','-o','ExitOnForwardFailure=yes','-o','ConnectTimeout=10',
  #|           '-o','ServerAliveInterval=30','-o','ServerAliveCountMax=3',
  #|           '-R',f'{loopback}:{port}:{loopback}:{local_port}',peer]
  #|    signal.signal(signal.SIGTERM,signal.default_int_handler)
  #|    proc = subprocess.Popen(cmd,env=ssh_env,stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL)
  #|    try:
  #|        watch(proc,peer,port)
  #|    finally:
  #|        if proc.poll() is None:
  #|            proc.terminate()
  #|            proc.send_signal(signal.SIGCONT)
  #|            try:
  #|                proc.wait(timeout=3)
  #|            except subprocess.TimeoutExpired:
  #|                proc.kill()
  #|                proc.wait()
  #|    sys.exit(1)
