///|
/// TMPDIR is process-wide: this package's one test sets it and restores it.
/// An absolute TMPDIR is used as the caller wrote it, the path a parent will
/// clean; a relative one is resolved, so the path still names the directory
/// after a change of the current directory.
async test "make keeps an absolute TMPDIR as written and resolves a relative one" {
  let saved = @env.get_env_var("TMPDIR")
  defer (match saved {
    Some(value) => @env.set_env_var("TMPDIR", value)
    None => @env.unset_env_var("TMPDIR")
  })
  let root = @fs.tmpdir(prefix="tempdir-test")
  defer @fs.remove(root, recursive=true)
  @env.set_env_var("TMPDIR", "\{root}/.")
  let kept = @tempdir.make("kept-")
  assert_true(kept.has_prefix("\{root}/./kept-"))
  assert_true(@fs.exists(kept))
  @env.set_env_var("TMPDIR", ".")
  let resolved = @tempdir.make("tempdir-test-")
  defer @fs.remove(resolved, recursive=true)
  assert_true(resolved.has_prefix("/"))
  assert_true(@fs.exists(resolved))
}
