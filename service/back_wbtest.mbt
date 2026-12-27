///|
async test "return SSH previews changes and refuses other accounts and unsafe arguments" {
  holder_lab("back", lab="tests/back-lab", args=["preview"])
}

///|
async test "two personal Macs share a peer account and keep distinct assigned return ports" {
  holder_lab("back", lab="tests/back-lab", args=["setup"])
}

///|
async test "return SSH keeps a script port outside the current block but constrains new ports" {
  holder_lab("back", lab="tests/back-lab", args=["carried_port"])
}

///|
async test "return SSH names a symlinked peer config or pin file without following it" {
  holder_lab("back", lab="tests/back-lab", args=["symlinks"])
}

///|
async test "return SSH allows a slow peer and a successful fifteenth login check" {
  holder_lab("back", lab="tests/back-lab", args=["slow"])
}

///|
async test "return SSH accepts both port spellings before or after the action flag" {
  holder_lab("back", lab="tests/back-lab", args=["flags"])
}

///|
async test "return SSH skips reserved and busy ports and explains a late forwarding failure promptly" {
  holder_lab("back", lab="tests/back-lab", args=["ports"])
}

///|
async test "return SSH requires remote success in the output even on a zero transport exit" {
  holder_lab("back", lab="tests/back-lab", args=["failed"])
}

///|
async test "the return tunnel restarts on two missed banners unless the transfer is busy" {
  holder_lab("back", lab="tests/back-lab", args=["watch"])
}

///|
async test "return SSH takes over script jobs in place and removes just the named peer" {
  holder_lab("back", lab="tests/back-lab", args=["takeover"])
}

///|
async test "return SSH removes the local grant on peer failure and can finish later" {
  holder_lab("back", lab="tests/back-lab", args=["offline"])
}

///|
async test "a different personal Mac cannot overwrite or remove an existing return pin" {
  holder_lab("back", lab="tests/back-lab", args=["alias_conflict"])
}
