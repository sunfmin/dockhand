///|
async test "relay inventory starts in observation on both transports" {
  with_served(s => {
    for via in [s.here, ["--server", s.url, ..s.access]] {
      let before = answered([..via, "relay", "ls"])
      assert_true(
        before is { "relay": "ls", "entries": [], "pending": False, .. },
      )
      assert_eq(
        ran(
          [
            ..via, "relay", "deploy", "41000", "--public", "1.2.3.4", "--to", "127.0.0.1:80",
          ],
        ).0,
        2,
      )
    }
  })
}
