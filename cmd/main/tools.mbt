///|
fn tools_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "tools",
    group="Run by the account holder",
    text=(
      #|Install or upgrade your own tools on this Mac. Run dockhand here status and dockhand tools path as the holder. Use /usr/bin/python3 3.9+, sandbox-exec, curl and trusted packages. Ask the administrator for Command Line Tools if missing. Standard and admin use the same private path. Never retry permission failures with sudo. Root is refused. For owner-managed templates and mihomo use dockhand dev --help.
      #|
      #|Path returns role and path. For this shell prepend export PATH="$HOME/.local/bin:$HOME/.dockhand/current/bin:$HOME/.pixi/bin:$HOME/homebrew/bin:$HOME/homebrew/sbin:$PATH" after checking those directories. Use type -a TOOL to verify. Leave managed shell files intact.
      #|
      #|## Verified downloads
      #|
      #|Preview dockhand tools install binary pixi@0.60.0 --sha256 HEX --bytes LENGTH --url https://example.org/pixi --download LENGTH --dry-run with a real approved public HTTPS URL, exact length and independently checked lowercase SHA256. Omit the URL and allowance for an offline ~/.dockhand/cache/HEX.bin. Use archive for a relocatable tar.gz with executable bin/TOOL as in dev source and cache HEX.tar.gz. For private Homebrew use archive brew@VERSION prepared with the full runnable distribution including bin/brew. Each program must report its exact version with --version.
      #|
      #|Without --apply the command previews. Replace --dry-run with --apply last after checking cost and time. Example fields include {"pin":"pixi@0.60.0","method":"binary","role":"standard","link":"…","previous":null,"changed":true,"cached":false,"download_bytes":123}. A verified hit costs zero body bytes. No redirects or login. Retry the same pin after a failure. Use a new version to upgrade. Keep the previous command for rollback. Reapply it to switch back or preview dockhand tools unlink pixi then append --apply to remove a managed link. Files stay available. Never replace a foreign link or directory.
      #|
      #|## Package managers
      #|
      #|Use dockhand tools install formula jq@1.7.1 or dockhand tools install cask firefox@VERSION with the current published version. Reuse ~/homebrew/bin/brew or bootstrap as above. Check source and prefix. For an approved mirror append --manager-downloads --mirror https://mirror.example.org/homebrew-bottles before --apply. This selects the bottle and API domains for this invocation. Leave out --mirror for Homebrew defaults. Existing brew.env stays intact. Check its settings first.
      #|
      #|Use dockhand tools install pixi postgresql@16.4 --expose pg_config when a formula or dependency lacks a relocatable bottle. Also try mise node@22.14.0, uv ruff@0.9.0 or npm prettier@3.5.0 after tools install. Supply the manager on the tools path first, plus node for npm. Add --expose COMMAND if the executable differs. These pins have separate homes under ~/.dockhand/personal and expose one command in ~/.local/bin. npm lifecycle scripts are disabled.
      #|
      #|Append --manager-downloads immediately after the pin and --apply last for these manager operations. Null download_bytes means separately authorized traffic with no byte cap. Estimate it first or use verified downloads. Preview leaves the network alone. Managers resolve dependencies and verify their own artifacts. Use trusted sources and hooks. For one proxied install see dockhand proxy --help. Child output is suppressed. On holder_unavailable check fix, PATH, permissions and available space.
      #|
      #|Brew preview leaves changed unknown. Apply checks the platform bottles or a checksummed app-only cask for ~/Applications and upgrades the named package if installed. Back up the prefix and apps before changes. Check ~/homebrew/bin/brew list --versions and test the executable. For rollback restore that backup while idle. Switching brew archives switches whole prefixes. Keep the old one until verification.
    ),
  )
}
