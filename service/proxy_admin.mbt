///|
let proxy_admin : String =
  #|def summary():
  #|    # Root never reads a holder file or connects to the service.
  #|    require(uid == os.geteuid() == 0)
  #|    rows = []
  #|    for user in pwd.getpwall():
  #|        who = user.pw_uid
  #|        if not 600 <= who <= 790 or user.pw_dir != '/Users/'+user.pw_name:
  #|            continue
  #|        status = 'unknown'
  #|        try:
  #|            record = job(label,who)
  #|            if not record:
  #|                status = 'absent'
  #|            else:
  #|                path = Path(user.pw_dir)/'Library/LaunchAgents'/agent.name
  #|                pid = pid_of(record,path)
  #|                first = (who-300)*100+98
  #|                if pid and owner(first,who) == owner(first+1,who) == pid:
  #|                    status = 'listening'
  #|        except Exception:
  #|            pass
  #|        rows.append(dict(account=user.pw_name,service=status))
  #|    return dict(accounts=rows)
