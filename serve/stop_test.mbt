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
    while url.val == "" {
      @async.sleep(5)
    }
    let address = @socket.Addr::parse(url.val.strip_prefix("http://").unwrap())
    let flight = @socket.Tcp::connect(address)
    defer flight.close()
    flight.write(
      b"POST /echo HTTP/1.1\r\nHost: x\r\nContent-Length: 2\r\n\r\n{}",
    )
    while !asked.val {
      @async.sleep(5)
    }
    served.cancel()
    for i = 0; i < 500 && !ended.val; i = i + 1 {
      @async.sleep(10)
    }
    assert_true(ended.val, msg="it did not end")
  })
}
