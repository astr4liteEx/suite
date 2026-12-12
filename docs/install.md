# Install

`suite` installs the released Linux archives of the nine public suite tools.
It verifies each archive against the release `SHA256SUMS`, refuses unsafe tar
members, and delegates to the archive's own `install.sh`. It never builds from
source, clones a repository or edits `PATH`.

## Requirements

- Linux, `amd64` (`x86_64`) or `arm64` (`aarch64`). Other platforms are not
  supported and exit 1 at the platform check.
- Bash 4.2 or later.
- `curl` with `--proto` and `--proto-redir`, GNU `tar`, coreutils
  `sha256sum`, `mktemp` and `install`, plus `awk`, `sed`, `grep` and `uname`.
- No `sudo`, root access, Docker, Go or Python. Run as your normal user.
- `jq` is optional and only needed by the `knowledgebase-stats` extension at
  runtime; it is not a suite dependency.

## Install the suite command

A suite release archive contains the command and its pins. Install it into a
prefix or an exact bin directory:

```sh
tar -xzf suite_0.1.0_linux_amd64.tar.gz
sh suite_0.1.0_linux_amd64/install.sh --prefix "$HOME/.local"
```

`--prefix DIR` writes `<DIR>/bin/suite`; `--bin-dir DIR` writes `<DIR>/suite`.
The pinned `versions.env` and `manifest.tsv` go to `<bin>/.suite/` beside the
command, so the installed command needs no checkout. The layout is:

```text
<bin>/suite
<bin>/.suite/versions.env
<bin>/.suite/manifest.tsv
<bin>/.suite-state.tsv        (created by suite install/update)
```

The installer is offline, never uses `sudo`, and never edits `PATH` or a shell
profile. The archive also carries `README.md`, `LICENSE` and `docs/`.

## First install

From a suite checkout, `./suite install` installs all nine tools into
`${PREFIX:-$HOME/.local}/bin`:

```sh
./suite install
```

The checkout keeps `versions.env` and `manifest.tsv` beside the script. The
installed command reads them from `<bin>/.suite`. Neither form looks up
`latest` tags. To install a reviewed set, run the suite checkout or release
that pins it.

## Choose a root or a directory

`--prefix DIR` puts commands in `DIR/bin`. `--bin-dir DIR` uses exactly `DIR`.
They are mutually exclusive:

```sh
./suite install --prefix "$HOME/.local"
./suite install --bin-dir "$HOME/bin"
```

Relative paths resolve from the current directory. An empty path, `/`, a path
whose final component is not a directory, or a target whose nearest existing
parent is not writable is refused. `install` may create the final directory;
`list`, `doctor` and `--dry-run` never create it.

## Offline installs and `--from`

`--from DIR` reads a flat local release set instead of downloading:

```text
report_0.3.0_linux_amd64.tar.gz
report_0.3.0_linux_arm64.tar.gz
...
SHA256SUMS
```

`SHA256SUMS` is one combined GNU `sha256sum` file covering every selected
archive, produced with `sha256sum *.tar.gz >SHA256SUMS`. Subdirectories are not
searched. A symlinked directory, symlinked archive or missing checksum line is
refused; `--from` never contacts the network and never adopts a version that
differs from the pins.

`--base-url URL` replaces `https://github.com/astr4liteEx` for a remote set.
It must be HTTPS with no userinfo, query, fragment or trailing slash.

## Install only some tools

```sh
./suite install report prosecheck
./suite install report-plugins --plugins report-check,report-style
./suite install assetlist --assetlist-binaries assetlist-tui
./suite install knowledgebase --no-knowledgebase-stats
```

With no tool names, `install` selects the nine public tools. Private manifest
rows are never installed. `--dry-run` prints the resolved archives, sources
and installer invocations without downloading, extracting or writing.

## Update

`suite update` uses the pins in the running checkout. It is not a `latest`
lookup and never edits `versions.env`, `manifest.tsv` or git:

```sh
./suite update
./suite update report scanparse
./suite update --force report
```

With no names it considers public tools that are already installed. A tool that
is not installed is printed as `skipped (not installed)` and is not added. An
installed tool whose pinned version differs is installed; a current, intact
tool is `up-to-date`. `--force` reinstalls the pin. To move to new versions,
run a newer suite checkout or release.

## State file

Each bin directory records what the suite installed in `.suite-state.tsv`
(mode 0644, replaced by temp file plus rename). The header is:

```text
tool	version	archive_sha256	suite_version	files
```

`files` is a comma-separated `basename=sha256` list of the executables the suite
installed for that tool. State is per bin directory and is never global. It is
the only record; there is no cache, package database or old-version store.

`suite list` prints `tool`, pinned version, installed version or `-`, status
and installed files. Status is `installed`, `up-to-date`, `outdated`,
`damaged`, `missing` or `private`.

`suite doctor` checks the platform, required commands, manifest, checksum-pin
format, state readability, installed files and hashes, bin-directory
writability and `PATH`. It exits 0 when healthy and 1 when it finds a problem.
It prints the trusted-installer warning once and does not repair anything.

## PATH

The suite never edits `PATH`, `~/.bashrc`, `~/.profile` or system directories.
If the target directory is not on `PATH`, `install` prints one note. Add it
yourself, for example in your shell profile:

```sh
export PATH="$HOME/.local/bin:$PATH"
```

## Uninstall by hand

There is no `suite uninstall` in v0.1.0. Remove the files the state file lists
for the tool, then remove the tool's state row or delete
`<bin-dir>/.suite-state.tsv` when nothing remains:

```sh
bin=$HOME/.local/bin
awk -F'\t' '$1 == "report" { print $5 }' "$bin/.suite-state.tsv" |
	tr ',' '\n' | cut -d= -f1 | while read -r name; do
		rm -f -- "$bin/$name"
	done
```

The suite never deletes a file it did not install in the current run. Remove a
`knowledgebase-stats` you no longer want yourself after installing with
`--no-knowledgebase-stats`.

## Exit codes and failures

- 0: success, including a no-op update or a read-only pass.
- 1: runtime or data failure (download, checksum, extraction, installer,
  verification, state, unsupported platform, unhealthy doctor).
- 2: usage error (unknown command, option or tool, bad combination, invalid
  selection, missing option value).
- 3: security or policy refusal (non-HTTPS URL, unsafe or mismatched archive,
  archive version or top-level mismatch, symlink escape).

Failures are printed as `suite: <command>: <tool>: <stage>: <message>`; see
[troubleshooting](troubleshooting.md) for the stage list.
