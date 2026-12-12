# Agent notes

This repository is the public suite hub and installer. Follow the suite rules
in [`../AGENTS.md`](../AGENTS.md); this file records what is specific here.
The repository was created by step 09.2 of the implementation plan.

## Boundaries

- `suite` is one Bash command plus a pinned manifest. It is not a package
  manager, daemon, Go binary or GUI.
- The manifest is the only source of truth: `versions.env` pins versions and
  `manifest.tsv` names the tools, repositories, archive prefixes and install
  modes. Both are reviewed and released together.
- Installation delegates to each archive's `install.sh`; the suite does not
  build from source, clone repositories, run `go install`, reimplement binary
  lists or vendor tool source or binaries.
- The default set is the nine public commands. `chainkit` is a library and has
  no row. Private adapters and `agent-kit` are excluded from the manifest and
  every command.
- Linux only, `amd64` and `arm64`. No `sudo`, no `PATH` or shell-profile edit,
  no writes outside the chosen bin directory and its `.suite-state.tsv`.
- HTTPS only; `SHA256SUMS` is mandatory; unsafe tar members are refused;
  extraction happens in a private temp directory. The archive `install.sh` is
  trusted release code, not a sandbox.

## Working rules

- `scripts/check.sh` is the gate: ShellCheck, `tests/run.sh` and docs links.
  It uses no network. Never weaken or skip a test to make it pass.
- Tests build fake archives and a combined `SHA256SUMS` under `--from`; they
  never download, install into a real user directory, scan or require a
  released tag. `--from` and `--dry-run` are the supported seams.
- `install`, `update`, `list`, `doctor` and the per-tool selection flags are
  implemented. The docs under `docs/` cover install, security,
  troubleshooting and release; example workflows belong to 09.4.
- The installed layout is `<bin>/suite` plus `<bin>/.suite/{versions.env,
  manifest.tsv}`. A checkout or extracted archive keeps the data beside the
  script; `suite` falls back to `.suite` when they are absent. `install.sh`
  creates the installed form without `sudo`, network or `PATH` edits.
- `scripts/release.sh` builds the reproducible `suite_<version>_linux_<arch>
  .tar.gz` pair and `SHA256SUMS`; `tests/release.sh` builds twice, compares,
  inspects the layout, installs into temporary directories and runs one
  `--from` smoke. CI/release workflows stay dormant until a remote exists.
- Record a change to the manifest fields, pins, default set, archive naming,
  install modes or write scope as a decision before implementing it.
- Do not add a remote, push, publish, tag, release or image.

## Commits

Work on `solo/<plan>-<step>` and commit there. The coordinator merges into
`rebuild` after the check passes.
