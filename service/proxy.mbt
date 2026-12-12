///|
#borrow(script, args)
extern "C" fn exec_proxy(script : Bytes, args : Bytes) -> Unit = "dockhand_proxy"

///|
fn proxy_script() -> String {
  let boot = Json::string(proxy_boundary + "\n" + proxy_boot).stringify()
  [
    proxy_boundary,
    "boot = " + boot,
    proxy_config,
    proxy_manager,
    proxy_run,
    proxy_admin,
    proxy_routes,
    proxy_legacy,
    proxy_cli,
  ].join("\n")
}

///|
/// Local only. Keep child options opaque to the operator and HTTP parsers.
pub fn proxy(args : Array[String]) -> Unit {
  exec_proxy(
    @utf8.encode(proxy_script() + "\u0000"),
    @utf8.encode(ToJson::to_json(args).stringify() + "\u0000"),
  )
}
