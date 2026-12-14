///|
/// Native @fs.tmpdir ignores TMPDIR on macOS and Linux. Honor the caller's
/// directory so a parent can also clean up after a killed child. The caller
/// must defer recursive removal as soon as this returns.
pub async fn make(prefix : String) -> String {
  guard @env.get_env_var("TMPDIR") is Some(base) && base != "" else {
    return @fs.tmpdir(prefix~)
  }
  guard @env.rand(8) is Some(bytes) else { fail("no entropy") }
  let name = prefix + @crypto.bytes_to_hex_string(bytes)
  let parent = if base.has_prefix("/") { base } else { @fs.realpath(base) }
  let path = parent.trim_end(chars="/").to_owned() + "/" + name
  @fs.mkdir(path, permission=0o700)
  path
}
