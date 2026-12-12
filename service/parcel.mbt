///|
/// Each length-prefixed Fernet record is bounded. The first authenticates
/// the SHA256 of the entire ordered plaintext stream. Verify that digest
/// and the caller's ciphertext checksum before opening a destination pipe.
async fn Key::frame(key : Key, file : @fs.File, data : Bytes) -> Unit {
  guard @env.rand(16) is Some(iv) else { fail("no entropy") }
  let token = @utf8.encode(key.seal(data, iv, @operators.now() / 1000L))
  let size = @buffer.Buffer()
  size.write_int_be(token.length())
  file.write(size.to_bytes())
  file.write(token)
}

///|
async fn parcel(
  artifact : @fs.File,
  key : Key,
  c : @core.Migration,
  send~ : @process.WriteToProcess? = None,
) -> (@core.Manifest, String) {
  let file = artifact.at(0L)
  let content = @crypto.SHA256::new()
  let cipher = @crypto.SHA256::new()
  let mut header = None
  while file.peek() is Some(_) {
    let prefix = file.read_exactly(4)
    guard prefix is [i32be(n)] && @core.within_budget(n, 1500000) else {
      fail("frame")
    }
    let token = file.read_exactly(n)
    cipher.update(prefix)
    cipher.update(token)
    let bytes = key.unseal(@utf8.decode(token))
    if header is None {
      header = Some(
        c.manifest(@json.parse(@utf8.decode(bytes), reject_duplicate_keys=true)),
      )
    } else {
      content.update(bytes)
      if send is Some(out) {
        out.write(bytes)
      }
    }
  }
  guard header is Some(m) &&
    @crypto.bytes_to_hex_string(content.finalize()) == m.home.hash else {
    fail("digest")
  }
  (m, @crypto.bytes_to_hex_string(cipher.finalize()))
}

///|
/// Only a clean account process sees plaintext. Keep the transfer key in
/// the owner process and use the same identity checks as development.
async fn exchange(
  r : Reservation,
  c : @core.Migration,
  path : String,
  key : Key,
  m : @core.Manifest,
  input : @fs.File?,
) -> String {
  let exporting = input is None
  let mode = if exporting { "send" } else { "receive" }
  let args = r.arguments(c.name, "dev", [home_script, mode])
  let tmp = path + ".partial"
  if exporting {
    @fs.remove(tmp, allow_missing=true)
  }
  let file = if input is Some(f) {
    f
  } else {
    @fs.open(tmp, mode=ReadWrite, create_mode=CreateNew, permission=0o600)
  }
  defer (if exporting { file.close() })
  @async.with_timeout(1200000, () => {
    @async.with_task_group(group => {
      let child = @process.spawn(
        group,
        "/bin/bash",
        ["-p", "-c", account_script, "dockhand", ..args],
        inherit_env=false,
        extra_env={
          "HOME": @env.get_env_var("HOME").unwrap_or(""),
          "PATH": @env.get_env_var("PATH").unwrap_or(""),
        },
        stdin=if exporting { Empty } else { FeedFromParent },
        stdout=if exporting { Collect } else { Discard },
        stderr=Discard,
        cancel_handler=@process.hard_cancel(),
      )
      if exporting {
        key.frame(file, @utf8.encode(ToJson::to_json(m).stringify()))
        while child.stdout.read() is Some(bytes) {
          key.frame(file, bytes)
        }
      } else {
        let (manifest, sha) = parcel(file, key, c, send=Some(child.stdin))
        child.stdin.close()
        guard manifest == m && sha == r.checksum else { fail("changed") }
      }
      guard child.wait() == 0 else { fail("home") }
    })
  })
  if exporting {
    file.sync()
    let (actual, sum) = parcel(file, key, c)
    guard actual == m else { fail("changed") }
    @fs.rename(tmp, path, replace=false)
    return sum
  }
  r.checksum
}
