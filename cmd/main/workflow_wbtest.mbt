///|
async test "the shipped skill and install examples lead to working host procedures" {
  let result = @process.run(
    "tests/walkthrough",
    [binary()],
    inherit_env=false,
    extra_env={ "PATH": "/usr/bin:/bin:/usr/sbin:/sbin" },
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  assert_eq(result.exit_code, 0, msg=result.stderr_text())
}
