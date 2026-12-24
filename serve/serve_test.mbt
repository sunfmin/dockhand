// tide-cli skeleton 49, d9004d584b57eff6: tide-cli upgrade rewrites this file while the hash matches the rest of it; delete this line to keep your edits.

///|
/// The largest file the tests' server takes, in bytes.
let max_file : Int64 = 16L

///|
/// What the tests' server answers what it refuses itself: the refusal's
/// code, under a status of its own.
fn refused(refusal : @serve.Refused) -> (Int32, Json) {
  match refusal {
    UnknownPath(path) =>
      (404, { "error": Json::string(path), "code": "unknown_path" })
    BadRequest(why) =>
      (400, { "error": Json::string(why), "code": "bad_request" })
    NotReady => (503, { "code": "not_ready" })
    TooLarge(..) => (413, { "code": "too_large" })
  }
}

///|
/// Whether `path` is absolute: from `/`, or from a drive, as Windows names
/// it (`C:\`).
fn absolute(path : String) -> Bool {
  path.has_prefix("/") || (path.length() > 2 && path[1:3] is (":\\" | ":/"))
}

///|
/// How long a test waits for what it needs, in milliseconds: the limit of
/// a hang, not a time anything should take, so well over what a loaded host
/// takes.
const HANG : Int64 = 60000L

///|
/// Waits until `met`, asked again and again; past `HANG`, fails saying
/// `what` never came.
async fn until(what : String, met : async () -> Bool) -> Unit {
  let from = @async.now()
  while !met() {
    assert_true(@async.now() - from < HANG, msg="in \{HANG} ms, never: \{what}")
    @async.sleep(5)
  }
}

///|
/// Runs `body` against a server on a free loopback port that answers
/// `POST /echo` and `POST /db/export` with the request it was sent, each
/// file field with what its file holds and a bearer token with its path, its
/// status the request's `status`, 200 without one, and streams `POST /count`: an event
/// `{"read": <bytes>}` for each chunk it reads, then `{"bytes": <all>}`;
/// `body` is given the server's URL.
async fn with_server(body : async (String) -> Unit) -> Unit {
  @async.with_task_group(group => {
    let url = Ref("")
    group.spawn_bg(() => {
      @serve.serve(
        "127.0.0.1:0",
        paths=["/echo", "/db/export"],
        answer=(request, asked) => {
          guard request is Object(fields) else { return (400, request) }
          let echoed : Map[String, Json] = Map([])
          for key, value in fields {
            echoed[key] = value
          }
          if asked.bearer is Some(token) {
            echoed["bearer"] = Json::string(token)
            echoed["path"] = Json::string(asked.path)
          }
          if fields.get("photo") is Some(String(at)) && absolute(at) {
            echoed["photo"] = Json::string(@fs.read_text(at))
          }
          let status = match fields.get("status") {
            Some(Number(status, ..)) => status.to_int()
            _ => 200
          }
          (status, Json::object(echoed))
        },
        refused~,
        listening=at => url.val = at,
        max_file~,
        streams=["/count"],
        streamed=(_, asked, input, output) => {
          let mut bytes = 0
          if asked.bearer is Some(token) {
            let event : Json = { "event": { "bearer": Json::string(token) } }
            output.write(@utf8.encode(event.stringify() + "\n"))
          }
          while input.read() is Some(chunk) {
            bytes += chunk.length()
            let event : Json = { "event": { "read": chunk.length() } }
            output.write(@utf8.encode(event.stringify() + "\n"))
            output.flush_partial_data()
          }
          output.write(@utf8.encode("{\"bytes\":\{bytes}}\n"))
        },
      )
    })
    until("the server listens", () => url.val != "")
    body(url.val)
    group.return_immediately()
  })
}

///|
async test "a request is answered on the path its command and verb name" {
  with_server(url => {
    let request : Json = { "command": "db", "verb": "export", "dry_run": false }
    assert_eq(@serve.path(request), "/db/export")
    assert_eq(@serve.call(url, request, max_file~), request)
    assert_eq(@serve.call(url + "/", { "command": "echo" }, max_file~), {
      "command": "echo",
    })
  })
}

///|
async test "an unknown path is refused unknown_path, a body not JSON bad_request" {
  with_server(url => {
    let answer = @serve.call(url, { "command": "nosuch" }, max_file~)
    assert_eq(answer, { "error": "POST /nosuch", "code": "unknown_path" })
    let (head, body) = @http.post_text(url + "/echo", "{")
    assert_eq(head.code, 400)
    assert_eq(body.json(), {
      "error": "the body is not JSON",
      "code": "bad_request",
    })
  })
}

///|
async test "healthz and readyz answer while it serves; the request id is echoed or made" {
  with_server(url => {
    let (head, body) = @http.get(url + "/healthz", headers={
      "X-Request-Id": "abc-1",
    })
    assert_eq((head.code, body.json()), (200, { "live": true }))
    assert_eq(head.headers.get("X-Request-Id"), Some("abc-1"))
    let (head, body) = @http.get(url + "/readyz", headers={
      "X-Request-Id": "not one token",
    })
    assert_eq((head.code, body.json()), (200, { "ready": true }))
    guard head.headers.get("X-Request-Id") is Some(made) else {
      fail("no request id")
    }
    assert_true(made != "not one token" && made != "", msg=made)
  })
}

///|
async test "a file is sent as a part its field names, and read on the server" {
  @scratch.with_dir("serve-test", async fn(root) {
    @fs.write_text("\{root}/photo", "small")
    with_server(url => {
      let answer = @serve.call(
        url,
        { "command": "echo", "photo": Json::string("\{root}/photo"), "n": 1 },
        files=["photo"],
        max_file~,
      )
      assert_eq(answer, { "command": "echo", "photo": "small", "n": 1 })
    })
  })
}

///|
async test "a file past the limit is refused too_large: by the client before it is read, by the server once read past" {
  @scratch.with_dir("serve-test", async fn(root) {
    @fs.write_text("\{root}/photo", "seventeen bytes!!")
    with_server(url => {
      let request : Json = {
        "command": "echo",
        "photo": Json::string("\{root}/photo"),
      }
      let refused = refusal(() => {
        @serve.call(url, request, files=["photo"], max_file~) |> ignore
      })
      assert_eq(refused, Some(TooLarge(file="\{root}/photo", limit=max_file)))
      // Sent anyway, the server refuses it.
      let form = "--b\r\nContent-Disposition: form-data; name=\"request\"\r\n\r\n{\"command\":\"echo\",\"photo\":\"photo\"}\r\n--b\r\nContent-Disposition: form-data; name=\"photo\"; filename=\"photo\"\r\n\r\nseventeen bytes!!\r\n--b--\r\n"
      let (head, body) = @http.post_binary(url + "/echo", @utf8.encode(form), headers={
        "Content-Type": "multipart/form-data; boundary=b",
      })
      assert_eq((head.code, body.json()), (413, { "code": "too_large" }))
      // A body past the file's limit and the room beside it is refused as it
      // is read.
      let big = "x".repeat((max_file + @serve.ROOM).to_int() + 1)
      let (head, _) = @http.post_text(url + "/echo", big)
      assert_eq(head.code, 413)
    })
  })
}

///|
async test "a multipart body is read by its boundary as sent, the header's names in any case" {
  with_server(url => {
    let form = "--aBc\r\nContent-Disposition: form-data; name=\"request\"\r\n\r\n{\"command\":\"echo\"}\r\n--aBc--\r\n"
    for
      content_type in [
        "multipart/form-data; boundary=aBc", "Multipart/Form-Data; charset=utf-8; Boundary=\"aBc\"",
      ] {
      let (head, body) = @http.post_binary(url + "/echo", @utf8.encode(form), headers={
        "Content-Type": content_type,
      })
      assert_eq(
        (head.code, body.json()),
        (200, { "command": "echo" }),
        msg=content_type,
      )
    }
  })
}

///|
async test "a multipart body whose header names an empty boundary is refused bad_request" {
  with_server(url => {
    // Framed by the empty boundary, so only its refusal keeps it from being read.
    let form = "--\r\nContent-Disposition: form-data; name=\"request\"\r\n\r\n{\"command\":\"echo\"}\r\n----\r\n"
    let (head, body) = @http.post_binary(url + "/echo", @utf8.encode(form), headers={
      "Content-Type": "multipart/form-data; boundary=\"\"",
    })
    assert_eq(
      (head.code, body.json()),
      (
        400,
        {
          "error": "the body is not `multipart/form-data`",
          "code": "bad_request",
        },
      ),
    )
  })
}

///|
async test "serve refuses an address other than loopback, and one it cannot listen on" {
  let never = (_ : Json, _ : @serve.Asked) => (200, Json::null())
  let not_loopback = refusal(() => {
    @serve.serve(
      "0.0.0.0:0",
      paths=[],
      answer=(request, asked) => never(request, asked),
      refused~,
      listening=_ => (),
      max_file~,
    )
  })
  assert_eq(not_loopback, Some(NotLoopback("0.0.0.0:0")))
  assert_true(@serve.loopback("127.0.0.1:7878"))
  assert_true(@serve.loopback("[::1]:7878"))
  assert_true(!@serve.loopback("127.evil:7878"))
  with_server(url => {
    let taken = url.strip_prefix("http://").unwrap().to_owned()
    let failed = refusal(() => {
      @serve.serve(
        taken,
        paths=[],
        answer=(request, asked) => never(request, asked),
        refused~,
        listening=_ => (),
        max_file~,
      )
    })
    assert_true(failed is Some(ListenFailed(..)))
  })
}

///|
async test "a server that is not there is refused no_server" {
  let refused = refusal(() => {
    @serve.call("http://127.0.0.1:1", { "command": "echo" }, max_file~)
    |> ignore
  })
  assert_true(refused is Some(NoServer(server="http://127.0.0.1:1", ..)))
}

///|
/// The next line `out` holds, without its newline.
async fn line(out : @io.MemoryPipeRead) -> String? {
  out.read_until(b"\n").map(line => @utf8.decode(line))
}

///|
async test "a stream's lines arrive as they are written, while its input is still sent, its answer last" {
  with_server(url => {
    let (input, feed) = @io.memory_pipe()
    let (out, output) = @io.memory_pipe()
    @async.with_task_group(group => {
      let answer = group.spawn(() => {
        @serve.call_stream(url, { "command": "count" }, input, output)
      })
      feed.write(b"ab")
      assert_eq(line(out), Some("{\"event\":{\"read\":2}}"))
      feed.write(b"c")
      assert_eq(line(out), Some("{\"event\":{\"read\":1}}"))
      feed.close()
      assert_eq(line(out), Some("{\"bytes\":3}"))
      assert_eq(answer.wait(), Some({ "bytes": 3 }))
    })
  })
}

///|
async test "a stream's client prints a path's answer that is not a stream's as its last line" {
  with_server(url => {
    let (out, output) = @io.memory_pipe()
    @async.with_task_group(group => {
      let answer = group.spawn(() => {
        @serve.call_stream(url, { "command": "nosuch" }, empty(), output)
      })
      assert_eq(
        line(out),
        Some("{\"error\":\"POST /nosuch\",\"code\":\"unknown_path\"}"),
      )
      assert_eq(
        answer.wait(),
        Some({ "error": "POST /nosuch", "code": "unknown_path" }),
      )
    })
    // A stream's body of one line, with no newline, is the request alone.
    let (head, body) = @http.post_json(url + "/count", { "command": "count" })
    assert_eq((head.code, body.text()), (200, "{\"bytes\":0}\n"))
    // A stream's body whose first line is not a request is refused.
    let (head, body) = @http.post_text(url + "/count", "nope\n")
    assert_eq(
      (head.code, body.json()),
      (
        400,
        {
          "error": "the body's first line is not a request",
          "code": "bad_request",
        },
      ),
    )
  })
}

///|
async test "a stream's client whose output's reader is gone answers none" {
  with_server(url => {
    let (input, feed) = @io.memory_pipe()
    let (out, output) = @io.memory_pipe()
    out.close()
    @async.with_task_group(group => {
      let answer = group.spawn(() => {
        @serve.call_stream(url, { "command": "count" }, input, output)
      })
      feed.write(b"ab")
      assert_eq(answer.wait(), None)
      feed.close()
    })
  })
  let refused = refusal(() => {
    @serve.call_stream(
      "http://127.0.0.1:1",
      { "command": "count" },
      empty(),
      @io.memory_pipe().1,
    )
    |> ignore
  })
  assert_true(refused is Some(NoServer(server="http://127.0.0.1:1", ..)))
}

///|
test "help api lists each path with its command's line" {
  let api = @serve.api("x", [("/db/export", "Answers the store whole.")])
  assert_true(api.has_prefix("The paths `x serve` answers"), msg=api)
  assert_true(
    api.contains(
      "- `POST /db/export`: `x db export`, Answers the store whole.\n",
    ),
    msg=api,
  )
}

///|
/// What `run` refused, if it did.
async fn refusal(
  run : async () -> Unit raise @serve.ServeError,
) -> @serve.ServeError? {
  run() catch {
    error => return Some(error)
  }
  None
}

///|
/// An input with nothing in it.
fn empty() -> @io.MemoryPipeRead {
  let (read, write) = @io.memory_pipe()
  write.close()
  read
}

///|
test "help api marks a stream's path" {
  let api = @serve.api(
    "x",
    [("/count", "Counts stdin."), ("/doctor", "Says.")],
    streams=["/count"],
  )
  assert_true(
    api.contains("- `POST /count`: `x count`, Counts stdin. A stream.\n"),
    msg=api,
  )
  assert_true(api.contains("- `POST /doctor`: `x doctor`, Says.\n"), msg=api)
  assert_true(api.contains("`application/x-ndjson`"), msg=api)
}

///|
async test "a caller's bearer token reaches the tool with its path, called or streamed" {
  with_server(url => {
    let answer = @serve.call(
      url,
      { "command": "db", "verb": "export" },
      max_file~,
      bearer="t0k3n",
    )
    assert_eq(answer, {
      "command": "db",
      "verb": "export",
      "bearer": "t0k3n",
      "path": "/db/export",
    })
    // None without one.
    let answer = @serve.call(url, { "command": "echo" }, max_file~)
    assert_eq(answer, { "command": "echo" })
    let (out, written) = @io.memory_pipe()
    @async.with_task_group(group => {
      let answer = group.spawn(() => {
        @serve.call_stream(
          url,
          { "command": "count" },
          empty(),
          written,
          bearer="t0k3n",
        )
      })
      assert_eq(line(out), Some("{\"event\":{\"bearer\":\"t0k3n\"}}"))
      assert_eq(line(out), Some("{\"bytes\":0}"))
      assert_eq(answer.wait(), Some({ "bytes": 0 }))
    })
  })
}

///|
test "help api with open paths says every other takes a bearer token" {
  let api = @serve.api("x", [("/doctor", "Says.")], open=["/login"])
  assert_true(
    api.contains("the open ones, `POST /login`, which any caller may call"),
    msg=api,
  )
  assert_true(api.contains("`Authorization: Bearer <token>`"), msg=api)
  assert_true(!@serve.api("x", []).contains("Bearer"))
}

///|
async test "a stream's client reads an answer of neither length nor chunks until the server closes" {
  @async.with_task_group(group => {
    let server = @socket.TcpServer(@socket.Addr::parse("127.0.0.1:0"))
    let port = server.local_addr().port
    group.spawn_bg(() => {
      let conn = server.accept()
      defer conn.close()
      // The whole request, its chunked body's last chunk too: closing on a
      // request not read would reset the connection, not end it.
      conn.read_until(b"\r\n0\r\n\r\n") |> ignore
      conn.write(
        b"HTTP/1.0 200 OK\r\nContent-Type: application/x-ndjson\r\n\r\n",
      )
      conn.write(b"{\"event\":{\"read\":2}}\n{\"bytes\":2}")
    })
    let (out, output) = @io.memory_pipe()
    let answer = group.spawn(() => {
      @serve.call_stream(
        "http://127.0.0.1:\{port}",
        { "command": "count" },
        empty(),
        output,
      )
    })
    assert_eq(line(out), Some("{\"event\":{\"read\":2}}"))
    assert_eq(line(out), Some("{\"bytes\":2}"))
    assert_eq(answer.wait(), Some({ "bytes": 2 }))
    server.close()
  })
}

///|
/// What the server answers on `conn` once `text` is sent on it: the
/// response whole, up to the end of its chunked body, or what came of it
/// before the server closed `conn`.
async fn exchange(conn : @socket.Tcp, text : String) -> String {
  let got = StringBuilder()
  try {
    conn.write(@utf8.encode(text))
    while !got.to_string().has_suffix("0\r\n\r\n") {
      guard conn.read() is Some(bytes) else { break }
      got.write_string(@utf8.decode(bytes))
    }
  } catch {
    error => got.write_string("cut: \{error}")
  }
  got.to_string()
}

///|
/// The head of a `POST` on `path` whose body is `length` bytes.
fn post(path : String, length : Int32) -> String {
  "POST \{path} HTTP/1.1\r\nHost: x\r\nContent-Length: \{length}\r\n\r\n"
}

///|
async test "a request refused with its body left unread is its connection's last" {
  with_server(url => {
    let address = @socket.Addr::parse(url.strip_prefix("http://").unwrap())
    let conn = @socket.Tcp::connect(address)
    defer conn.close()
    let big = "x".repeat((max_file + @serve.ROOM).to_int() + 1)
    exchange(conn, post("/echo", big.length()) + big) |> ignore
    let next = exchange(conn, "GET /readyz HTTP/1.1\r\nHost: x\r\n\r\n")
    assert_false(next.contains("HTTP/1.1"), msg=next)
  })
}

///|
async test "a body whose chunks are malformed is refused bad_request, a command's and a stream's" {
  with_server(url => {
    let address = @socket.Addr::parse(url.strip_prefix("http://").unwrap())
    for path in ["/echo", "/count"] {
      let conn = @socket.Tcp::connect(address)
      defer conn.close()
      let got = exchange(
        conn,
        "POST \{path} HTTP/1.1\r\nHost: x\r\nTransfer-Encoding: chunked\r\n\r\nnope\r\n",
      )
      assert_true(
        got.has_prefix("HTTP/1.1 400 Bad Request\r\n") &&
        got.contains("\"code\":\"bad_request\""),
        msg="\{path}: \{got}",
      )
    }
  })
}

///|
async test "a refusal's status line names its reason" {
  with_server(url => {
    for
      expected in [
        (401, "Unauthorized"),
        (403, "Forbidden"),
        (409, "Conflict"),
        (410, "Gone"),
      ] {
      let (head, _) = @http.post_json(url + "/echo", {
        "status": Json::number(expected.0.to_double()),
      })
      assert_eq((head.code, head.reason), expected)
    }
  })
}

///|
async test "cancelled, serve answers readyz not_ready on a connection open and the request in flight, takes no new connection, then ends" {
  @async.with_task_group(group => {
    let url = Ref("")
    let asked = Ref(0)
    let ended = Ref(false)
    // Opened when the test ends too, so one that fails does not hang.
    let gate = @async.Semaphore(1, initial_value=0)
    defer gate.release()
    let served = group.spawn(() => {
      defer {
        ended.val = true
      }
      @serve.serve(
        "127.0.0.1:0",
        paths=["/echo"],
        answer=(request, _) => {
          asked.val += 1
          gate.acquire()
          (200, request)
        },
        refused~,
        listening=at => url.val = at,
        max_file~,
        streams=["/count"],
        streamed=(_, _, input, output) => {
          asked.val += 1
          while input.read() is Some(chunk) {
            output.write(chunk)
          }
        },
      )
    })
    until("the server listens", () => url.val != "")
    let address = @socket.Addr::parse(url.val.strip_prefix("http://").unwrap())
    let idle = @socket.Tcp::connect(address)
    defer idle.close()
    let ready = exchange(idle, "GET /readyz HTTP/1.1\r\nHost: x\r\n\r\n")
    assert_true(ready.has_prefix("HTTP/1.1 200"), msg=ready)
    // Two requests in flight, the server answering both: one held by the
    // gate, and a stream whose body is only half sent.
    let body = "{\"command\":\"echo\"}"
    let held = @socket.Tcp::connect(address)
    defer held.close()
    held.write(@utf8.encode(post("/echo", body.length()) + body))
    let line = "{\"command\":\"count\"}\n"
    let rest = "the rest"
    let half = @socket.Tcp::connect(address)
    defer half.close()
    half.write(
      @utf8.encode(post("/count", line.length() + rest.length()) + line),
    )
    until("the requests in flight are being answered", () => asked.val == 2)
    served.cancel()
    until("a new connection is refused", () => {
      try {
        @socket.Tcp::connect(address).close()
        false
      } catch {
        _ => true
      }
    })
    let not_ready = async fn(conn : @socket.Tcp) {
      let ready = exchange(conn, "GET /readyz HTTP/1.1\r\nHost: x\r\n\r\n")
      assert_true(ready.has_prefix("HTTP/1.1 503"), msg=ready)
      assert_true(ready.contains("\"code\":\"not_ready\""), msg=ready)
    }
    not_ready(idle)
    // A request read in the drain is its connection's last.
    let last = exchange(idle, "GET /readyz HTTP/1.1\r\nHost: x\r\n\r\n")
    assert_false(last.contains("HTTP/1.1"), msg=last)
    // Read before the drain and answered in it, a request leaves its
    // connection open.
    gate.release()
    let answered = exchange(held, "")
    assert_true(answered.has_prefix("HTTP/1.1 200"), msg=answered)
    assert_true(answered.contains(body), msg=answered)
    not_ready(held)
    let answered = exchange(half, rest)
    assert_true(answered.has_prefix("HTTP/1.1 200"), msg=answered)
    assert_true(answered.contains(rest), msg=answered)
    // Then it ends, nothing more sent to it.
    until("the server ends", () => ended.val)
  })
}

///|
async test "past its drain, serve cuts the request still being answered and ends" {
  @async.with_task_group(group => {
    let url = Ref("")
    let asked = Ref(false)
    let ended = Ref(false)
    // Opened when the test ends, so a server that waits for ever fails the
    // test and does not hang it.
    let gate = @async.Semaphore(1, initial_value=0)
    defer gate.release()
    let served = group.spawn(() => {
      defer {
        ended.val = true
      }
      @serve.serve(
        "127.0.0.1:0",
        paths=["/echo"],
        answer=(request, _) => {
          asked.val = true
          gate.acquire()
          (200, request)
        },
        refused~,
        listening=at => url.val = at,
        max_file~,
        drain=50,
      )
    })
    until("the server listens", () => url.val != "")
    let address = @socket.Addr::parse(url.val.strip_prefix("http://").unwrap())
    let flight = @socket.Tcp::connect(address)
    defer flight.close()
    flight.write(
      b"POST /echo HTTP/1.1\r\nHost: x\r\nContent-Length: 2\r\n\r\n{}",
    )
    until("the request is being answered", () => asked.val)
    served.cancel()
    until("the server ends", () => ended.val)
  })
}
