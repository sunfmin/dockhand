///|
/// Decode a single bounded UTF-8 request on the caller before transport.
pub async fn read_request(
  file : String,
  replay~ : Bool = false,
) -> Result[@core.Request, @core.Answer] {
  async fn load() {
    if file == "-" {
      return read(@stdio.stdin, replay)
    }
    let source = @fs.open(file, mode=ReadOnly)
    defer source.close()
    read(source, replay)
  }
  try {
    if replay {
      @async.with_timeout(READ_MS, load)
    } else {
      load()
    }
  } catch {
    _ =>
      Err(
        @core.Answer::refuse(
          BadInput,
          "Cannot read the input.",
          "Check the path or use - for stdin.",
        ),
      )
  }
}

///|
async fn read(
  source : &@io.BinaryReader,
  replay : Bool,
) -> Result[@core.Request, @core.Answer] {
  let bytes = @buffer.Buffer()
  while source.read() is Some(chunk) {
    if bytes.length().to_int64() + chunk.length().to_int64() > @core.MAX_FILE {
      return Err(turned(TooLarge(limit=@core.MAX_FILE)))
    }
    bytes.write_bytesview(chunk)
  }
  let json = @json.parse(
    @utf8.decode(bytes.to_bytes()),
    reject_duplicate_keys=true,
  ) catch {
    _ =>
      return Err(
        @core.Answer::refuse(
          BadInput,
          "Expected one JSON object.",
          "Run dockhand help api or dockhand network --help for the input format.",
        ),
      )
  }
  if replay {
    Ok(Replay(observations=json.stringify()))
  } else {
    @core.request(json)
  }
}

///|
/// Read the operator field injected by optokens, or ask the profile directly.
/// Keep the credential out of argv, requests, and failure diagnostics.
async fn bearer() -> String? noraise {
  let field = "DOCKHAND_OPERATOR_TOKEN"
  let token = match @env.get_env_vars().get(field) {
    Some(token) => token
    None =>
      try {
        let result = @async.with_timeout(5000, () => {
          @process.run(
            "optokens",
            ["get", @core.binary, "--field", field],
            stdin=Empty,
            stdout=Collect,
            stderr=Discard,
          )
        })
        result.stdout_text()
      } catch {
        _ => return None
      }
  }
  if token != "" && token.iter().all(c => c > ' ' && c <= '~') {
    Some(token)
  } else {
    None
  }
}

///|
/// Accept a numeric loopback endpoint only. Check before reading a secret.
fn local_url(server : String) -> Bool {
  let url = server.trim_end(chars="/")
  guard url.strip_prefix("http://") is Some(address) &&
    address.rev_find(":") is Some(i) else {
    return false
  }
  let port = address[i + 1:]
  (address[:i] == "127.0.0.1" || address[:i] == "[::1]") &&
  port.length() > 0 &&
  port.length() <= 5 &&
  port.iter().all(c => c is ('0'..<='9'))
}
