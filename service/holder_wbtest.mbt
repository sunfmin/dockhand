///|
async fn holder_lab(
  name : String,
  lab~ : String = "tests/holder-lab",
  args~ : Array[String] = [],
) -> Unit {
  let root = @tempdir.make("holder-")
  defer @fs.remove(root, recursive=true)
  @fs.write_text(
    root + "/client",
    if name == "desktop" {
      desktop_script()
    } else if name == "permissions" {
      [holder_boundary, owned_executable, path_reader].join("\n")
    } else if name == "settings" {
      settings_script()
    } else {
      holder_script(name)
    },
  )
  test_path_lock.acquire()
  defer test_path_lock.release()
  let result = @process.run(
    "python3",
    ["-I", "-S", lab, root, name, ..args],
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  assert_eq(result.exit_code, 0, msg=result.stderr_text())
  assert_eq(result.stdout_text().trim().to_owned(), "passed")
}

///|
async test "display follows the verified console or the explicit live Rex app" {
  holder_lab("here")
}

///|
async test "personal installs respect the home, pin, cache, budget and bottle boundary" {
  holder_lab("tools")
}

///|
async test "return SSH verifies the peer, retries loss and drains connections before revocation" {
  holder_lab("back")
}

///|
async test "SSH desktop separates login and foreground from a locked on-demand display" {
  holder_lab("desktop")
}

///|
async test "screen sharing checks the chosen RFB path and closes the one local connection" {
  holder_lab("here", lab="tests/screen-lab")
}

///|
async test "only a completed console login can receive a locked Settings handoff" {
  holder_lab("settings")
}

///|
async test "only a unique exact path record answers for an owned executable" {
  holder_lab("permissions")
}

///|
async test "Rex opens one viewer for the named live client in the verified block" {
  holder_lab("here", lab="tests/viewer-lab")
}

///|
async test "only the registered SSH stream and matching static account get one native login" {
  holder_lab("here", lab="tests/login-lab")
}

///|
async test "the pinned sender runs only diagnose and needs a real GUI exit and confirmed removal" {
  holder_lab("sender", lab="tests/sender-lab")
}

///|
async test "the native form stays with one live Rex app and a single same-origin submission" {
  holder_lab("here", lab="tests/enrollment-lab")
}
