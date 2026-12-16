// Dockhand owns this adapter to authenticate the transport peer.

///|
/// Why `serve` or `call` refused: each is a refusal of the tool's, its code
/// named beside it.
#derive(Eq, Debug)
pub(all) suberror ServeError {
  /// `not_loopback`: an address other than loopback, without an
  /// authenticator.
  NotLoopback(String)
  /// `listen_failed`: a loopback address that cannot be listened on.
  ListenFailed(listen~ : String, why~ : String)
  /// `no_server`: the server cannot be reached, or answered what is not
  /// JSON.
  NoServer(server~ : String, why~ : String)
  /// `too_large`: a file larger than the tool takes, refused before it is
  /// read.
  TooLarge(file~ : String, limit~ : Int64)
  /// `usage`: a file the request names cannot be read.
  NoFile(file~ : String, why~ : String)
}

///|
/// What the server refuses itself, before `handle`: the tool answers each
/// as its refusal, with the status its core derives.
#derive(Eq, Debug)
pub(all) enum Refused {
  /// `unknown_path`: a method and path no command has, as `POST /x`.
  UnknownPath(String)
  /// `bad_request`: a body that is not a request; says why.
  BadRequest(String)
  /// `not_ready`: `GET /readyz` while the server drains.
  NotReady
  /// `too_large`: a body past what the tool takes, or a file past `limit`.
  TooLarge(limit~ : Int64)
}

///|
/// What the server read of a request beside its body, for the tool's
/// authenticator: the path it was sent to, which routes and authenticates,
/// and the token its `Authorization: Bearer <token>` header carries, none
/// without one.
#derive(Eq, Debug)
pub(all) struct Asked {
  path : String
  remote : String
  bearer : String?
}

///|
/// What `head` asks beside its body.
fn asked(head : @http.RequestHeader, conn : @http.ServerConnection) -> Asked {
  let bearer = head.headers
    .get("Authorization")
    .bind(value => value.trim().strip_prefix("Bearer "))
    .map(token => token.trim().to_owned())
    .filter(token => token != "")
  { path: head.path, remote: conn.remote_addr().to_string(), bearer, }
}

///|
/// How long a server sent SIGTERM waits for the requests it is answering,
/// in milliseconds: under the 30 s a container is given to stop.
pub const DRAIN : Int32 = 20000

///|
/// The room a body has beside its files, in bytes: the request's JSON and
/// each part's headers. A body past the tool's largest file and this room
/// is refused as soon as the server has read past it.
pub const ROOM : Int64 = 1048576L

///|
/// The longest request id taken from a caller, in bytes.
const MAX_ID : Int32 = 128

///|
/// Whether `listen`, `<host>:<port>`, is a loopback address: `127.x.x.x`,
/// `localhost` or `[::1]`.
pub fn loopback(listen : String) -> Bool {
  guard listen.rev_find(":") is Some(i) else { return false }
  let host = listen[:i]
  host == "localhost" ||
  host == "[::1]" ||
  (
    host.has_prefix("127.") &&
    host.iter().all(c => c == '.' || (c >= '0' && c <= '9'))
  )
}

///|
/// The path a request is sent to, from its JSON: `/<command>`, or
/// `/<command>/<verb>` for a command with verbs.
pub fn path(request : Json) -> String {
  guard request is Object(fields) &&
    fields.get("command") is Some(String(command)) else {
    return "/"
  }
  match fields.get("verb") {
    Some(String(verb)) => "/\{command}/\{verb}"
    _ => "/\{command}"
  }
}

///|
/// The topic `<binary> help api`: every path `serve` answers, each with its
/// command's line, from `paths` as the manual derives them each time, each
/// of `streams` marked a stream's.
pub fn api(
  binary : String,
  paths : Array[(String, String)],
  streams~ : Array[String] = [],
  open? : Array[String],
) -> String {
  let authenticated = match open {
    None => ""
    Some(open) =>
      "\n\nEvery path but `/healthz`, `/readyz` and the open ones, \{open.map(p => "`POST \{p}`").join(", ")}, which any caller may call, takes the caller's access token as `Authorization: Bearer <token>`: without one it is refused `no_credential`, past its time `credential_expired`, forged or ended `bad_credential`, each 401."
  }
  let commands = paths
    .map(p => {
      let command = p.0.split("/").filter(w => w != "").map(w => w.to_owned())
      let stream = if streams.contains(p.0) { " A stream." } else { "" }
      "- `POST \{p.0}`: `\{binary} \{command.collect().join(" ")}`, \{p.1}\{stream}"
    })
    .join("\n")
  (
    $|The paths `\{binary} serve` answers, derived from this manual each time it is asked for.
    $|
    $|A command's path is `POST /<command>`, `/<command>/<verb>` for one with verbs. Its body is the whole request as JSON, `{"command": "…", …}`, a `--dry-run` left out false; its response body is the answer the command prints, with status 200, or the status the refusal derives beside its exit code. A command that takes a file is sent as `multipart/form-data`: the part `request` the request, the file field naming the part that holds the file. Every response carries `X-Request-Id`, the request's or one made up, and each request is one JSON line on the server's stderr.
    $|
    $|A stream's path takes a chunked body of NDJSON, `application/x-ndjson`: the request as its first line, then the command's input as it is read. It answers status 200 and a chunked body, each line as it is emitted, `{"event": …}`, the last line the answer: byte for byte what the command prints run here. Both bodies flow at once.
    $|
  ) +
  commands +
  (
    $|
    $|- `GET /healthz`: `{"live": true}` while the process serves.
    $|- `GET /readyz`: `{"ready": true}` while it is not draining, else refused `not_ready`.
    $|
    $|Any other path is refused `unknown_path`; a body that is not a request, `bad_request`; a file or body larger than the tool takes, `too_large`.
  ) +
  authenticated
}

///|
/// Writes `answer` on a line of stdout at once, unbuffered: a caller waits
/// for `serve`'s first line.
pub async fn say(answer : Json) -> Unit {
  @stdio.stdout.write(@utf8.encode(answer.stringify() + "\n")) catch {
    _ => ()
  }
}

///|
/// What a server holds while it runs.
priv struct State {
  mut draining : Bool
  mut live : Int32
  mut made : Int32
}

///|
/// Serves on `listen`, loopback by default, until cancelled (SIGTERM, SIGINT):
/// `POST` on one of `paths` with a request as its body is answered by
/// `answer`, given the request's JSON, a file field naming its part
/// rewritten to the file's path on this machine; what the server refuses
/// itself, `refused` answers. A `POST` on one of `streams` is a stream's:
/// its body's first line is the request, the rest what `streamed` reads,
/// and what it writes is the response's body, status 200, NDJSON in
/// chunks, each written as it is written. `GET /healthz` and `GET /readyz`
/// it answers. Each response carries `X-Request-Id`, and each request is
/// one JSON line on stderr. `listening` is told the URL once it listens.
/// Cancelled, it takes no new connection, answers `/readyz` `not_ready`,
/// and returns once every request it is answering is answered; those left
/// after `drain` ms, and the connections still open, are cut.
pub async fn serve(
  listen : String,
  paths~ : Array[String],
  answer~ : async (Json, Asked) -> (Int32, Json),
  refused~ : (Refused) -> (Int32, Json),
  listening~ : async (String) -> Unit,
  max_file~ : Int64,
  streams~ : Array[String] = [],
  streamed? : async (Json, Asked, &@io.BinaryReader, &@io.BinaryWriter) -> Unit,
  drain~ : Int32 = DRAIN,
  authenticated_bind~ : Bool = false,
) -> Unit raise ServeError {
  if !loopback(listen) && !authenticated_bind {
    raise NotLoopback(listen)
  }
  let server = @http.Server(@socket.Addr::parse(listen), reuse_addr=true) catch {
    error => raise ListenFailed(listen~, why="\{error}")
  }
  let state = { draining: false, live: 0, made: 0, }
  let respond = Respond::{
    paths,
    answer,
    refused,
    max_file,
    streams,
    streamed,
  }
  listening("http://\{server.local_addr()}") catch {
    error => raise ListenFailed(listen~, why="\{error}")
  }
  let accepted = @async.Queue(kind=Unbounded)
  @async.with_task_group(group => {
    // Cancelling serve reaches this task alone.
    group.spawn_bg(() => {
      defer {
        state.draining = true
        server.close()
        accepted.close()
      }
      for ;; {
        accepted.put(server.accept())
      }
    })
    // Shielded: a request in flight is answered after SIGTERM. What is left
    // once drained is cancelled, not only closed: closing a connection does
    // not wake the task that reads it, which would keep serve from ending.
    @async.protect_from_cancel(() => {
      @async.with_task_group(connections => {
        for ;; {
          let conn = accepted.get() catch { _ => break }
          connections.spawn_bg(() => {
            defer conn.close()
            connection(conn, state, respond)
          })
        }
        let mut waited = 0
        while state.live > 0 && waited < drain {
          @async.sleep(10)
          waited += 10
        }
        connections.return_immediately()
      })
    })
  }) catch {
    _ => ()
  }
}

///|
/// How a server answers what it is sent: the tool's paths, its `answer`
/// and `refused`, the largest file it takes, and its streams' paths and
/// how it runs one.
priv struct Respond {
  paths : Array[String]
  answer : async (Json, Asked) -> (Int32, Json)
  refused : (Refused) -> (Int32, Json)
  max_file : Int64
  streams : Array[String]
  streamed : (async (Json, Asked, &@io.BinaryReader, &@io.BinaryWriter) -> Unit)?
}

///|
/// Answers each request on `conn` in turn, until the caller closes it, a
/// body is left unread, or a request read while the server drains is
/// answered. One read before the drain is not its last, however late it is
/// answered or its line written: the connection still answers `/readyz`.
async fn connection(
  conn : @http.ServerConnection,
  state : State,
  respond : Respond,
) -> Unit noraise {
  for ;; {
    let request = conn.read_request() catch { _ => return }
    state.live += 1
    let draining = state.draining
    let started = @async.now()
    let id = match request.headers.get("X-Request-Id") {
      Some(id) if good_id(id) => id
      _ => {
        state.made += 1
        "\{started.to_string(radix=16)}-\{state.made}"
      }
    }
    let (status, sent, whole) = if respond.streamed is Some(streamed) &&
      request.meth is Post &&
      respond.streams.contains(request.path) {
      (
        stream(conn, id, asked(request, conn), streamed, respond.refused),
        true,
        false,
      )
    } else {
      let (status, body, whole) = respond.to(conn, request, draining) catch {
        error => {
          let (status, body) = (respond.refused)(BadRequest("\{error}"))
          (status, body, false)
        }
      }
      (status, send(conn, status, body, id), whole)
    }
    let line : Json = {
      "request_id": Json::string(id),
      "client": Json::string(conn.remote_addr().to_string()),
      "method": Json::string(request.meth.to_string()),
      "path": Json::string(request.path),
      "status": Json::number(status.to_double()),
      "ms": Json::number((@async.now() - started).to_double()),
    }
    @stdio.stderr.write(@utf8.encode(line.stringify() + "\n")) catch {
      _ => ()
    }
    // Once its line is written: the drain cuts what is not live.
    state.live -= 1
    if !sent || !whole || draining {
      return
    }
  }
}

///|
/// Sends `body` as the response, its status `status`, carrying back the
/// request id `id`: whether it was sent whole.
async fn send(
  conn : @http.ServerConnection,
  status : Int32,
  body : Json,
  id : String,
) -> Bool noraise {
  try {
    conn.send_response(status, reason(status), extra_headers={
      "Content-Type": "application/json",
      "X-Request-Id": id,
    })
    conn.write(@utf8.encode(body.stringify()))
    conn.end_response()
    true
  } catch {
    _ => false
  }
}

///|
/// Answers a stream's request on `conn`: its body's first line the
/// request, or its body whole when it has no newline, `bad_request` when
/// it is not a JSON object; then status 200 and
/// what the stream writes as it writes it, while it reads the rest of the
/// body. Answers the status.
async fn stream(
  conn : @http.ServerConnection,
  id : String,
  asked : Asked,
  streamed : async (Json, Asked, &@io.BinaryReader, &@io.BinaryWriter) -> Unit,
  refused : (Refused) -> (Int32, Json),
) -> Int32 noraise {
  // A body of one line, with no newline, is the request alone.
  let line = try {
    match conn.peek_until(b"\n") {
      Some(_) => conn.read_until(b"\n")
      None => read_body(conn, ROOM)
    }
  } catch {
    _ => None
  }
  guard line is Some(line) && parsed(line) is Some(Object(_) as request) else {
    let (status, body) = refused(
      BadRequest("the body's first line is not a request"),
    )
    send(conn, status, body, id) |> ignore
    return status
  }
  try {
    conn.send_response(200, reason(200), extra_headers={
      "Content-Type": "application/x-ndjson",
      "X-Request-Id": id,
    })
    streamed(request, asked, conn, conn)
    conn.end_response()
  } catch {
    _ => ()
  }
  200
}

///|
/// Whether `id`, a caller's `X-Request-Id`, is one printable token of at
/// most `MAX_ID` bytes.
fn good_id(id : String) -> Bool {
  id.length() > 0 &&
  id.length() <= MAX_ID &&
  id.iter().all(c => c > ' ' && c <= '~')
}

///|
/// The status line's reason for `status`.
fn reason(status : Int32) -> String {
  match status {
    200 => "OK"
    400 => "Bad Request"
    401 => "Unauthorized"
    403 => "Forbidden"
    404 => "Not Found"
    409 => "Conflict"
    410 => "Gone"
    413 => "Content Too Large"
    500 => "Internal Server Error"
    502 => "Bad Gateway"
    503 => "Service Unavailable"
    _ => "Refused"
  }
}

///|
/// The status and body that answer `request`, and whether its body was
/// read whole, so the connection can serve another.
async fn Respond::to(
  self : Respond,
  conn : @http.ServerConnection,
  head : @http.RequestHeader,
  draining : Bool,
) -> (Int32, Json, Bool) {
  match (head.meth, head.path) {
    (Get, "/healthz") => (200, { "live": true }, true)
    (Get, "/readyz") if draining => {
      let (status, body) = (self.refused)(NotReady)
      (status, body, true)
    }
    (Get, "/readyz") => (200, { "ready": true }, true)
    (Post, path) if self.paths.contains(path) => {
      guard read_body(conn, self.max_file + ROOM) is Some(body) else {
        let (status, body) = (self.refused)(TooLarge(limit=self.max_file))
        return (status, body, false)
      }
      let content_type = head.headers.get("Content-Type").unwrap_or("")
      let (status, body) = match self.request(body, content_type) {
        Ok((request, dir)) => {
          defer (if dir is Some(dir) { @fs.remove(dir, recursive=true) })
          (self.answer)(request, asked(head, conn))
        }
        Err(refusal) => (self.refused)(refusal)
      }
      (status, body, true)
    }
    (meth, path) => {
      conn.skip_request_body()
      let (status, body) = (self.refused)(UnknownPath("\{meth} \{path}"))
      (status, body, true)
    }
  }
}

///|
/// The body of the request on `conn`, or `None` once it is past `bound`
/// bytes: read no further.
async fn read_body(conn : @http.ServerConnection, bound : Int64) -> Bytes? {
  let buffer = Buffer()
  let mut total = 0L
  while conn.read() is Some(chunk) {
    total += chunk.length().to_int64()
    if total > bound {
      return None
    }
    buffer.write_bytesview(chunk)
  }
  Some(buffer.to_bytes())
}

///|
/// The request `body` holds as JSON, and the directory its files were
/// written to, if it sent any; or the refusal of a body that is not one.
async fn Respond::request(
  self : Respond,
  body : Bytes,
  content_type : String,
) -> Result[(Json, String?), Refused] {
  guard content_type.to_lower().has_prefix("multipart/form-data") else {
    return match parsed(body) {
      Some(json) => Ok((json, None))
      None => Err(BadRequest("the body is not JSON"))
    }
  }
  guard boundary(content_type) is Some(boundary) &&
    multipart(body, boundary) is Some(parts) else {
    return Err(BadRequest("the body is not `multipart/form-data`"))
  }
  guard parts.iter().find_first(p => p.0 == "request") is Some((_, json)) &&
    parsed(json) is Some(Object(fields)) else {
    return Err(BadRequest("the part `request` is not a JSON object"))
  }
  let files = parts.filter(p => p.0 != "request")
  if files.iter().any(p => p.1.length().to_int64() > self.max_file) {
    return Err(TooLarge(limit=self.max_file))
  }
  if files.is_empty() {
    return Ok((Json::object(fields), None))
  }
  let dir = @tempdir.make("serve-")
  // The responder takes over cleanup only after all files were written.
  let mut ready = false
  defer (if !ready { @fs.remove(dir, recursive=true) })
  let request : Map[String, Json] = Map([])
  for key, value in fields {
    request[key] = value
  }
  for i, file in files {
    let (name, data) = file
    let at = "\{dir}/\{i}"
    @fs.write_binary(at, data, create_mode=CreateOrTruncate)
    if request.get(name) is Some(String(part)) && part == name {
      request[name] = Json::string(at)
    }
  }
  ready = true
  Ok((Json::object(request), Some(dir)))
}

///|
/// `body` read as UTF-8 JSON, if it is.
fn parsed(body : Bytes) -> Json? {
  try @json.parse(@utf8.decode(body), reject_duplicate_keys=true) catch {
    _ => None
  } noraise {
    json => Some(json)
  }
}

///|
/// The boundary a `multipart/form-data` content type names, as it was sent:
/// its case is the body's, while the parameter's name is read in any case.
fn boundary(content_type : String) -> String? {
  for parameter in content_type.split(";") {
    guard parameter.find("=") is Some(i) else { continue }
    if parameter[:i].trim().to_lower() == "boundary" {
      let value = parameter[i + 1:].trim().trim(chars="\"").to_owned()
      return if value == "" { None } else { Some(value) }
    }
  }
  None
}

///|
/// The parts of a `multipart/form-data` `body` delimited by `boundary`,
/// each by its name with what it holds; `None` when it is not one.
fn multipart(body : Bytes, boundary : String) -> Array[(String, Bytes)]? {
  let view = body[:]
  let delimiter = @utf8.encode("\r\n--" + boundary)
  let first = @utf8.encode("--" + boundary)
  guard view.find(first[:]) is Some(start) else { return None }
  let parts = []
  let mut at = start + first.length()
  for ;; {
    let rest = view[at:]
    if rest.length() >= 2 && rest[0] == b'-' && rest[1] == b'-' {
      return Some(parts)
    }
    guard rest.length() >= 2 && rest[0] == b'\r' && rest[1] == b'\n' else {
      return None
    }
    let from = at + 2
    guard view[from:].find(delimiter[:]) is Some(length) else { return None }
    let part = view[from:from + length]
    guard part.find(b"\r\n\r\n"[:]) is Some(end) else { return None }
    let headers = @utf8.decode(part[:end]) catch { _ => return None }
    guard part_name(headers) is Some(name) else { return None }
    parts.push((name, part[end + 4:].to_owned()))
    at = from + length + delimiter.length()
  }
}

///|
/// The name a part's `Content-Disposition` gives it.
fn part_name(headers : String) -> String? {
  let lower = headers.to_lower()
  guard lower.find("content-disposition:") is Some(at) else { return None }
  let line = headers[at:]
  let mut from = 0
  while line[from:].find("name=\"") is Some(i) {
    let start = from + i
    from = start + 6
    // `filename="…"` names the file, not the part.
    if start > 0 && line[start - 1] != ' ' && line[start - 1] != ';' {
      continue
    }
    guard line[from:].find("\"") is Some(end) else { return None }
    return Some(line[from:from + end].to_owned())
  }
  None
}

///|
/// Sends `request`, as JSON, to the path it names on `server`, and answers
/// the JSON the server answered. Each field of `files` that holds a path
/// on this machine is sent as a part of `multipart/form-data` named for
/// it, the field naming the part; a file larger than `max_file` is refused
/// `TooLarge` before it is read. A `bearer` token, the caller's credential,
/// is sent as `Authorization: Bearer <token>`.
pub async fn call(
  server : String,
  request : Json,
  files~ : Array[String] = [],
  max_file~ : Int64,
  bearer? : String,
) -> Json raise ServeError {
  let base = server.trim_end(chars="/").to_owned()
  let url = base + path(request)
  let headers : Map[@http.CaseInsensitiveString, String] = match bearer {
    Some(token) => { "Authorization": "Bearer \{token}" }
    None => {}
  }
  let sending = []
  if request is Object(fields) {
    for field in files {
      guard fields.get(field) is Some(String(file)) else { continue }
      let size = @fs.file_size(file) catch {
        error => raise NoFile(file~, why="\{error}")
      }
      if size > max_file {
        raise TooLarge(file~, limit=max_file)
      }
      sending.push((field, file))
    }
  }
  let (_, body) = if sending.is_empty() {
    @http.post_json(url, request, headers~) catch {
      error => raise NoServer(server=base, why="\{error}")
    }
  } else {
    let (content_type, form) = form(request, sending)
    headers["Content-Type"] = content_type
    @http.post_binary(url, form, headers~) catch {
      error => raise NoServer(server=base, why="\{error}")
    }
  }
  body.json() catch {
    error =>
      raise NoServer(server=base, why="it answered what is not JSON: \{error}")
  }
}

///|
/// `request` as `multipart/form-data`, each of `files`, a field and the
/// path it holds, a part named for the field, which then names it: its
/// content type and its body.
async fn form(
  request : Json,
  files : Array[(String, String)],
) -> (String, Bytes) raise ServeError {
  let boundary = "tide-\{@async.now().to_string(radix=16)}"
  let fields : Map[String, Json] = Map([])
  if request is Object(given) {
    for key, value in given {
      fields[key] = value
    }
  }
  let buffer = Buffer()
  let parts = []
  for file in files {
    let (field, at) = file
    let data = @fs.read_binary(at) catch {
      error => raise NoFile(file=at, why="\{error}")
    }
    parts.push((field, data))
    fields[field] = Json::string(field)
  }
  let head = (name : String, extra : String) => {
    buffer.write_bytesview(
      @utf8.encode(
        "--\{boundary}\r\nContent-Disposition: form-data; name=\"\{name}\"\{extra}\r\n\r\n",
      ),
    )
  }
  head("request", "\r\nContent-Type: application/json")
  buffer.write_bytesview(
    @utf8.encode(Json::object(fields).stringify() + "\r\n"),
  )
  for part in parts {
    head(part.0, "; filename=\"\{part.0}\"")
    buffer.write_bytesview(part.1)
    buffer.write_bytesview(b"\r\n")
  }
  buffer.write_bytesview(@utf8.encode("--\{boundary}--\r\n"))
  ("multipart/form-data; boundary=\{boundary}", buffer.to_bytes())
}

///|
/// Carries the stream command `request` to the server at `server`, the path
/// its command names: the body is the request as one line, then `input` as
/// it is read, in chunks, while the response's body is written on `output`
/// as it arrives, both at once. Answers its last line, the answer; `None`
/// once `output`'s reader is gone, when nothing more is written. A
/// `bearer` token is sent as `call` sends it.
pub async fn call_stream(
  server : String,
  request : Json,
  input : &@io.BinaryReader,
  output : &@io.BinaryWriter,
  bearer? : String,
) -> Json? raise ServeError {
  let authorization = match bearer {
    Some(token) => "Authorization: Bearer \{token}\r\n"
    None => ""
  }
  let base = server.trim_end(chars="/").to_owned()
  guard base.strip_prefix("http://") is Some(rest) else {
    raise NoServer(server=base, why="not an http:// URL")
  }
  let authority = rest.split("/").next().unwrap_or(rest).to_owned()
  guard authority.rev_find(":") is Some(colon) &&
    number(authority[colon + 1:], 10) is Some(port) &&
    port > 0 &&
    port < 65536 else {
    raise NoServer(server=base, why="it names no port")
  }
  let answered = try {
    let conn = @socket.Tcp::connect_to_host(
      authority[:colon].trim(chars="[]"),
      port=port.to_uint16(),
    )
    defer conn.close()
    let answer = Ref(None)
    @async.with_task_group(group => {
      group.spawn_bg(no_wait=true, allow_failure=true, () => {
        conn.write(
          @utf8.encode(
            "POST \{path(request)} HTTP/1.1\r\nHost: \{authority}\r\nContent-Type: application/x-ndjson\r\n\{authorization}Transfer-Encoding: chunked\r\nConnection: close\r\n\r\n",
          ),
        )
        chunk(conn, @utf8.encode(request.stringify() + "\n"))
        while input.read() is Some(bytes) {
          chunk(conn, bytes)
        }
        conn.write(b"0\r\n\r\n")
      })
      answer.val = Some(received(conn, output))
    })
    answer.val.unwrap_or(Err("no answer"))
  } catch {
    error => Err("\{error}")
  }
  match answered {
    Ok(answer) => answer
    Err(why) => raise NoServer(server=base, why~)
  }
}

///|
/// `text` read as a number in `radix`, 10 or 16, if it is one.
fn number(text : StringView, radix : Int32) -> Int32? {
  let text = text.trim()
  if text.length() == 0 || text.length() > 8 {
    return None
  }
  let mut n = 0
  for c in text {
    let digit = match c {
      '0'..<='9' => c.to_int() - '0'.to_int()
      'a'..<='f' if radix == 16 => c.to_int() - 'a'.to_int() + 10
      'A'..<='F' if radix == 16 => c.to_int() - 'A'.to_int() + 10
      _ => return None
    }
    n = n * radix + digit
  }
  Some(n)
}

///|
/// Writes `bytes` on `conn` as one chunk of a chunked body.
async fn chunk(conn : @socket.Tcp, bytes : Bytes) -> Unit {
  if bytes.length() > 0 {
    conn.write(@utf8.encode(bytes.length().to_string(radix=16) + "\r\n"))
    conn.write(bytes)
    conn.write(b"\r\n")
  }
}

///|
/// Reads the response on `conn` and writes its body on `output` as it
/// arrives: its last line, read as JSON; `None` once `output`'s reader is
/// gone; why, when there is no answer.
async fn received(
  conn : @socket.Tcp,
  output : &@io.BinaryWriter,
) -> Result[Json?, String] {
  guard conn.read_until(b"\r\n") is Some(status) &&
    @utf8.decode(status).has_prefix("HTTP/1.") else {
    return Err("it answered what is not HTTP")
  }
  let mut chunked = false
  let mut length = None
  while conn.read_until(b"\r\n") is Some(line) && line.length() > 0 {
    let header = @utf8.decode(line)
    guard header.find(":") is Some(colon) else { continue }
    let name = header[:colon].to_lower()
    let value = header[colon + 1:].trim()
    if name == "transfer-encoding" {
      chunked = value.to_lower() == "chunked"
    } else if name == "content-length" {
      length = number(value, 10)
    }
  }
  let lines = Lines::{ last: Buffer(), open: Buffer(), output, }
  let written = try {
    if chunked {
      while conn.read_until(b"\r\n") is Some(size) {
        let size = @utf8.decode(size)
        guard number(size[:size.find(";").unwrap_or(size.length())], 16)
          is Some(size) else {
          return Err("a chunk's size is not a number")
        }
        if size == 0 {
          break
        }
        lines.write(conn.read_exactly(size))
        conn.drop_exactly(2)
      }
    } else if length is Some(length) {
      lines.write(conn.read_exactly(length))
    } else {
      while conn.read() is Some(bytes) {
        lines.write(bytes)
      }
    }
    // A body that is not a stream's ends without its newline.
    if lines.open.length() > 0 {
      lines.write(b"\n")
    }
    true
  } catch {
    @io.WriterError::TransportError(_, ..) => false
    error => raise error
  }
  if !written {
    return Ok(None)
  }
  match parsed(lines.last.to_bytes()) {
    Some(answer) => Ok(Some(answer))
    None => Err("its last line is not JSON")
  }
}

///|
/// What a stream's client has written of the response's body: its last
/// whole line, and what follows it, on `output`.
priv struct Lines {
  last : Buffer
  open : Buffer
  output : &@io.BinaryWriter
}

///|
/// Writes `bytes`, the body's next, on the output, written through.
async fn Lines::write(self : Lines, bytes : Bytes) -> Unit {
  self.output.write(bytes)
  self.output.flush_partial_data()
  for byte in bytes {
    if byte == b'\n' {
      self.last.reset()
      self.last.write_bytesview(self.open.to_bytes())
      self.open.reset()
    } else {
      self.open.write_byte(byte)
    }
  }
}
