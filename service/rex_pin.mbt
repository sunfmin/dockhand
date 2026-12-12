///|
const REX_ENTRY = "/Contents/MacOS/rex"

///|
priv suberror RexSignature {
  BadSignature
}

///|
priv struct RexBuild {
  path : String
  hash : String
  version : String
}

///|
/// Follow PATH aliases once, outside the seal. Never follow a link within
/// the bundle, including a dangling resource link or an indirect directory.
async fn rex_tree(dir : String) -> Unit {
  guard @fs.kind(dir, follow_symlink=false) == Directory else { fail("bundle") }
  for name in @fs.readdir(dir, include_hidden=true) {
    let path = dir + "/" + name
    match @fs.kind(path, follow_symlink=false) {
      Directory => rex_tree(path)
      Regular => ()
      _ => fail("unsafe bundle member")
    }
  }
}

///|
fn rex_bundle(path : String) -> String raise {
  guard path.strip_suffix(REX_ENTRY) is Some(root) else {
    fail("bundle layout")
  }
  root.to_owned()
}

///|
/// The executable digest identifies the reviewed build. Its embedded
/// signature binds Info.plist and the resource seal to those same bytes.
async fn Manager::check_rex(
  self : Manager,
  path : String,
  want : String,
) -> RexBuild {
  if self.mac {
    rex_tree(rex_bundle(path))
    let arch = rex_read("uname", ["-m"]).trim().to_owned()
    guard inspect_local(
        "codesign",
        [
          "--verify", "--strict", "-a", arch, "-R=identifier \"com.superlogical.rex.server\" and anchor apple generic and certificate leaf[subject.OU] = AG92C3PT77",
          path,
        ],
        timeout_ms=READ_MS,
      )
      is Ok(_) else {
      raise BadSignature
    }
  }
  guard @fs.kind(path, follow_symlink=false) == Regular else { fail("file") }
  let hash = digest(@fs.read_binary(path))
  guard want == "" || hash == want else { fail("digest") }
  { path, hash, version: rex_version(path), }
}

///|
/// Do not let an ancestor alias move the pin outside the acting home.
async fn Manager::pin_dir(self : Manager, create : Bool) -> Unit {
  let mut dir = self.home
  for name in [".local", "share", "dockhand", "bin"] {
    dir = dir + "/" + name
    if !@fs.exists(dir) {
      if !create {
        return
      }
      @fs.mkdir(dir, permission=0o700)
    }
    guard @fs.kind(dir, follow_symlink=false) == Directory else {
      fail("pin directory")
    }
  }
}

///|
/// A missing legacy Mac pin can be reconstructed only from the same
/// signed build. An existing bundle, even a broken one, is never replaced.
async fn Manager::rex_build(
  self : Manager,
  want : String,
  pending~ : Bool = false,
) -> RexBuild {
  if want != "" {
    self.pin_dir(false)
    let path = self.pin(want)
    if (if self.mac {
        @fs.exists(rex_bundle(path))
      } else {
        !pending || @fs.exists(path)
      }) {
      return self.check_rex(path, want)
    }
  }
  guard executable("rex") is Some(path) else { fail("PATH") }
  self.check_rex(@fs.realpath(path), want)
}

///|
async fn Manager::stage_rex(
  self : Manager,
  build : RexBuild,
  ticket : String,
) -> Unit {
  self.pin_dir(true)
  let path = self.pin(build.hash)
  if self.mac {
    let dest = rex_bundle(path)
    if !@fs.exists(dest) {
      let tmp = dest + "." + ticket
      @fs.mkdir(tmp, permission=0o700)
      defer @fs.remove(tmp, recursive=true)
      let copy = tmp + "/Server.rex"
      guard command("/bin/cp", ["-RP", rex_bundle(build.path), copy]).exit_code ==
        0 &&
        self.check_rex(copy + REX_ENTRY, build.hash).version == build.version else {
        fail("staged bundle")
      }
      @fs.chmod(copy, 0o700)
      @fs.rename(copy, dest, replace=false)
    }
  } else if !@fs.exists(path) {
    let bytes = @fs.read_binary(build.path)
    guard digest(bytes) == build.hash else { fail("changed candidate") }
    atomic_file(path, bytes, 0o700)
  }
  guard self.check_rex(path, build.hash).version == build.version else {
    fail("changed build")
  }
}
