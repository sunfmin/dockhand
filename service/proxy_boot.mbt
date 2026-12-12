///|
let proxy_boot : String =
  #|os.umask(0o077)
  #|state = load_state()
  #|d = folder(state)
  #|require(state['running'] and d == Path(__file__).parent and digest(d/'mihomo') == state['sha'])
  #|require(not original.exists() and not original.is_symlink() and not job(old))
  #|vacant()
  #|os.chdir(d)
  #|os.execve(d/'mihomo',['mihomo','-d',str(d)],clean)
