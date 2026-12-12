# dockhand

Dockhand helps administrators and their agents operate Mac development hosts and Linux relays. This first build provides the local diagnostic entry point.

## Use

`dockhand --help` is the manual, and its only copy: it lists every command, and `dockhand <command> --help` says what one reads, writes and answers. Every command answers one JSON object on stdout; `dockhand doctor` says whether this machine can run it.

An agent that works with the tool is sent to its help by [the skill](skills/dockhand/SKILL.md).

## Develop

`./gate.sh` is the definition of "may land": the same for a person and for factorium. How the tool is built is `tide-cli help all`.
