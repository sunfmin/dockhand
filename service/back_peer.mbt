///|
/// No second Dockhand installation. Send the program on stdin, with shell
/// arguments quoted once for the peer's login shell. Tailscale SSH can
/// return zero even when the remote command failed.
let back_peer : String =
  #|import shlex
  #|ssh = ['/usr/bin/ssh','-T','-a','-x','-o','BatchMode=yes','-o','StrictHostKeyChecking=yes',
  #|       '-o','UpdateHostKeys=no','-o','ControlMaster=no','-o','ControlPath=none']
  #|ssh_env = clean.copy()
  #|if os.getenv('SSH_AUTH_SOCK'):
  #|    ssh_env['SSH_AUTH_SOCK'] = os.environ['SSH_AUTH_SOCK']
  #|
  #|def remote_command(peer,words):
  #|    command = shlex.join(words)+r"""; printf '\nssh-back-exit %d\n' "$?" """
  #|    return [*ssh,'-o','ClearAllForwardings=yes','-o','ConnectTimeout=10',peer,command]
  #|
  #|def remote_output(proc,stdout):
  #|    out,mark,status = stdout.rpartition(b'\nssh-back-exit ')
  #|    if proc.returncode==0 and mark and status==b'0\n':
  #|        return out
  #|
  #|def remote(peer,words,script='',timeout=20):
  #|    p = subprocess.run(remote_command(peer,words),
  #|        input=script.encode(),env=ssh_env,timeout=timeout,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL)
  #|    out = remote_output(p,p.stdout)
  #|    require(out is not None)
  #|    return out
  #|
  #|# The peer already ships Perl for the banner probe. Keep file edits byte
  #|# oriented, including the last line, and serialize selection and recording
  #|# on the directory: atomic replacement changes the config file's inode.
  #|peer_files = r'''
  #|use strict;
  #|use Fcntl qw(:flock);
  #|use File::Temp qw(tempfile);
  #|use IO::Socket::INET;
  #|use Sys::Hostname;
  #|my ($verb,$alias,$user,$hostkey,$port) = @ARGV;
  #|umask 077;
  #|my $dir = "$ENV{HOME}/.ssh";
  #|if ($verb eq 'remove' && !-e $dir && !-l $dir) { print "REMOVED\n"; exit }
  #|mkdir $dir unless -d $dir;
  #|die unless !-l $dir && -o $dir && chdir $dir;
  #|open my $lock, '<', '.' or die;
  #|flock $lock, LOCK_EX or die;
  #|sub read_file {
  #|    my ($name) = @_;
  #|    if (-l $name) { print "SYMLINK $name\n"; exit }
  #|    return '' unless -e $name;
  #|    die unless -f $name && -o $name;
  #|    open my $f, '<', $name or die;
  #|    local $/;
  #|    my $bytes = <$f>;
  #|    die unless defined $bytes && close $f;
  #|    return $bytes;
  #|}
  #|sub replace_file {
  #|    my ($name,$old,$new) = @_;
  #|    return if $new eq $old;
  #|    my ($f,$tmp) = tempfile(DIR=>'.',UNLINK=>1);
  #|    print $f $new or die;
  #|    close $f or die;
  #|    rename $tmp,$name or die;
  #|}
  #|my $cfg = read_file('config');
  #|my $kh = 'known_hosts.ssh-back';
  #|my $pins = read_file($kh);
  #|my $other = '';
  #|for (split /(?<=\n)/,$pins) {
  #|    if (/^\Q$alias\E[ \t]+([^\r\n]+)/) {
  #|        if ($1 ne $hostkey) { print "CONFLICT\n"; exit }
  #|    } else {
  #|        $other .= $_;
  #|    }
  #|}
  #|my ($inside,$previous,%used);
  #|my $rest = '';
  #|for (split /(?<=\n)/,$cfg) {
  #|    if (/^# >>> ssh-back \Q$alias\E(?:（.*）)?\r?$/) {
  #|        die if $inside || defined $previous;
  #|        $inside = 1;
  #|    } elsif (/^# <<< ssh-back \Q$alias\E\r?$/) {
  #|        die unless $inside && defined $previous;
  #|        $inside = 0;
  #|        next;
  #|    } elsif ($inside && /^# (?:>>>|<<<) ssh-back /) {
  #|        die;
  #|    }
  #|    if (/^\s*Port(?:\s*=\s*|\s+)(\d+)\b/i) {
  #|        if ($inside) {
  #|            die if defined $previous;
  #|            $previous = $1;
  #|        } else {
  #|            $used{0+$1} = 1;
  #|        }
  #|    }
  #|    $rest .= $_ unless $inside;
  #|}
  #|die if $inside;
  #|if ($verb eq 'remove') {
  #|    replace_file('config',$cfg,$rest);
  #|    replace_file($kh,$pins,$other);
  #|    print "REMOVED\n";
  #|    exit;
  #|}
  #|# Reuse the marked port even while that Mac's own tunnel holds it.
  #|# For a new Mac start at the old default and work down, leaving 97..99.
  #|my $base = $ENV{DEV_PORT_BASE} // '';
  #|$port ||= $previous;
  #|die unless ($base =~ /^[1-9]\d{3,4}$/ && $base>=1024 && $base<=65436) || ($base eq '' && $port);
  #|sub free_port {
  #|    my ($n) = @_;
  #|    return !$used{$n} && IO::Socket::INET->new(LocalAddr=>'127.0.0.1',
  #|        LocalPort=>$n,Proto=>'tcp',Listen=>1);
  #|}
  #|if ($port) {
  #|    die unless $port =~ /^[1-9]\d{3,4}$/ && $port>=1024 && $port<=65535;
  #|    my $new = !defined($previous) || $port ne $previous;
  #|    die if $new && $base && ($port<$base || $port>$base+96);
  #|    if ($used{$port} || ($new && !free_port($port))) {
  #|        print "BUSY $port\n"; exit;
  #|    }
  #|} else {
  #|    for (reverse $base..($base+96)) {
  #|        if (free_port($_)) { $port = $_; last }
  #|    }
  #|    if (!$port) { print "FULL\n"; exit }
  #|}
  #|chmod 0700,'.' or die;
  #|my $id = 'id_ed25519_back';
  #|die if -l $id || -l "$id.pub";
  #|if (!-e $id) {
  #|    system('ssh-keygen','-q','-t','ed25519','-N','','-C','ssh-back@'.hostname(),'-f',"$dir/$id")==0 or die;
  #|}
  #|die unless -f $id && -o $id;
  #|my ($key) = read_file("$id.pub") =~ /\A(ssh-ed25519 [A-Za-z0-9+\/]{68})(?:\s|$)/;
  #|die unless $key;
  #|my $block = <<END;
  #|# >>> ssh-back $alias（由 dockhand 管理）
  #|Host $alias
  #|  HostName 127.0.0.1
  #|  Port $port
  #|  User $user
  #|  IdentityFile ~/.ssh/$id
  #|  IdentitiesOnly yes
  #|  HostKeyAlias $alias
  #|  UserKnownHostsFile ~/.ssh/$kh
  #|  StrictHostKeyChecking yes
  #|# <<< ssh-back $alias
  #|END
  #|replace_file($kh,$pins,"$alias $hostkey\n".$other);
  #|replace_file('config',$cfg,$block.$rest);
  #|print "PORT $port\nPUBKEY $key\n";
  #|'''
