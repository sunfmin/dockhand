///|
async test "the shipped skill and install examples lead to working host procedures" {
  // The directories it makes go under one that names its maker: killed, it
  // removes none of them itself.
  @scratch.with_dir("walkthrough", async fn(dir) {
    let result = @process.run(
      "tests/walkthrough",
      [binary()],
      inherit_env=false,
      extra_env={ "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "TMPDIR": dir },
      stdout=Collect,
      stderr=Collect,
      accepted_exit_code=_ => true,
    )
    assert_eq(result.exit_code, 0, msg=result.stderr_text())
  })
}
