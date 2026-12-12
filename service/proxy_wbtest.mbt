///|
async test "personal proxy checks both credentials, scopes children and recovers exclusive handoff" {
  let root = @fs.tmpdir(prefix="proxy-")
  defer @fs.remove(root, recursive=true)
  @fs.write_text(root + "/client", proxy_script())
  @fs.write_text(root + "/installer", dev_script)
  let result = @process.run(
    "python3",
    ["-I", "-S", "tests/proxy-lab", root],
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  assert_eq(result.exit_code, 0, msg=result.stderr_text())
  assert_eq(result.stdout_text().trim().to_owned(), "passed")
}
