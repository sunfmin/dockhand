///|
/// The peer fixture hides all tools except its own tailscale. The proxy
/// lab starts Python in this same async test process.
let test_path_lock : @async.Mutex = @async.Mutex()

///|
async test "a remote request needs the pinned socket peer and its own live bearer" {
  let dir = @fs.tmpdir(prefix="peer-")
  defer @fs.remove(dir, recursive=true)
  test_path_lock.acquire()
  defer test_path_lock.release()
  let path = @env.get_env_var("PATH").unwrap()
  defer @env.set_env_var("PATH", path)
  let fake = @fs.read_text(
    "\{@env.current_dir().unwrap()}/tests/fake/tailscale",
  )
  let executable = dir + "/tailscale"
  @fs.write_text(executable, fake, permission=0o700)
  @env.set_env_var("PATH", dir)
  let db = dir + "/store"
  let request = @core.Request::Operator(
    Issue(
      operator="owner",
      role=Owner,
      contact="",
      grant={ ..@core.unscoped, peer: "net-a/peer", },
      dry_run=false,
    ),
  )
  guard handle(request, caller=@core.here, db~) is Issued(token=Some(token), ..) else {
    fail("no token")
  }
  let peer : @serve.Asked = {
    path: "/ls",
    remote: "100.64.0.2:443",
    bearer: Some(token),
  }
  let body = ToJson::to_json(@core.Request::Inventory(host=None))
  assert_true(
    authenticated(body, peer, db, true) is Ok((_, Operator(role=Owner, ..))),
  )
  assert_true(
    authenticated(body, { ..peer, bearer: None, }, db, true) is Err(Refused(..)),
  )
  assert_true(
    authenticated(body, { ..peer, remote: "100.64.0.1:443", }, db, true)
    is Err(_),
  )
  assert_true(authenticated(body, peer, db, false) is Err(_))
  assert_eq(node_at("100.64.0.1:123", true), Some("net-a/self"))
  assert_eq(node_at(peer.remote, true), None)
  let url = "http://100.64.0.2:443"
  assert_eq(endpoint(url + "/net-a/peer"), Some(url))
  assert_eq(endpoint(url + "/net-b/peer"), None)
  assert_eq(endpoint(url), None)
  @fs.write_text(
    executable,
    fake.replace(old="\"StableID\":\"peer\"", new="\"StableID\":\"other\""),
  )
  assert_eq(endpoint(url + "/net-a/peer"), None)
  assert_true(authenticated(body, peer, db, true) is Err(_))
  let change : @core.Change = {
    host: "net-a/self",
    duties: "dev",
    revision: Some("0"),
    reason: "setup",
    confirm: None,
    dry_run: false,
  }
  assert_true(handle(Manage(change), caller=@core.here, db~) is Report(..))
  @fs.remove(executable)
  guard handle(Inventory(host=None), caller=@core.here, db~) is Report(report~) else {
    fail("no report")
  }
  assert_true(
    @json.parse(report)
    is {
      "scope": "unavailable",
      "nodes": [{ "managed": True, "presence": "unknown", .. }],
      ..
    },
  )
  assert_true(handle(Manage(change), caller=@core.here, db~) is Refused(..))
  let remove = @core.Request::Manage({
    ..change,
    duties: "",
    revision: Some("1"),
    reason: "retire",
  })
  assert_true(handle(remove, caller=@core.here, db~) is Report(..))
  assert_eq(endpoint(url + "/net-a/peer"), None)
}
