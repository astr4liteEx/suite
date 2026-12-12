# Troubleshooting

Run `./suite doctor` first. It checks the platform, required commands, manifest,
checksum-pin format, state file, installed files and hashes, bin-directory
writability and `PATH`, then exits 0 or 1. It does not repair anything.

## Exit codes and stages

| Code | Meaning |
| --- | --- |
| 0 | Success, including a no-op update or a read-only pass |
| 1 | Runtime or data failure: download, checksum, extract, installer, verify, state, platform, unhealthy doctor |
| 2 | Usage: unknown command, option or tool, bad combination, invalid selection, missing value |
| 3 | Security refusal: non-HTTPS, unsafe or mismatched archive, symlink escape |

Messages look like `suite: <command>: <tool>: <stage>: <message>`. Stages are
`usage`, `manifest`, `state`, `platform`, `download`, `checksum`, `extract`,
`security`, `install`, `verify` and `doctor`. `-` as the tool means the failure
is not tool-specific. A failure for one tool does not roll back another tool
that already verified.

## Missing dependencies

`missing required command: <name>` at the `platform` stage means `curl`, GNU
`tar`, coreutils (`sha256sum`, `mktemp`, `install`, `mkdir`, `rm`), `awk`,
`sed`, `grep`, `uname` or Bash is absent. The suite does not install packages
or fall back to another downloader or hasher. Install the distribution package,
then rerun.

`curl` must support `--proto` and `--proto-redir`. `jq` is optional and only
needed by `knowledgebase-stats` at runtime.

## Checksum mismatch

`checksum: archive digest does not match SHA256SUMS` or
`manifest checksum pin disagrees with the release` means the downloaded or
local archive is not the one the pin set expects. Do not bypass it. Check that
`--from` contains the archive at the exact pinned version and a combined
`SHA256SUMS`; check that the suite checkout and the release belong together.
The suite never adopts a local archive whose version differs from its pin.

## Unsafe or mismatched archive

Exit 3 at `security` or `extract` means the tar was refused: absolute or `..`
members, a symlink/hardlink/device/FIFO, a duplicate member, too many members,
too large, a wrong top-level directory, a missing regular `install.sh`, or an
archive version that differs from the pin. Use the release archive built by the
tool's packaging workflow; do not repack it.

## Unsupported platform

A non-Linux OS or a machine other than `x86_64`/`amd64` or
`aarch64`/`arm64` is unsupported; the command exits 1 at `platform`. There is
no other platform build, no source-build fallback and no emulation claim.

## Not on PATH

If the target bin directory is not on `PATH`, `install` prints one note and
`doctor` prints `warn PATH`. The suite never edits `PATH` or shell profiles. Add
the directory yourself, for example:

```sh
export PATH="$HOME/.local/bin:$PATH"
```

## `stage-prefix` targets

`scanparse` and `knowledgebase` archives accept only `--prefix`, not
`--bin-dir`. The suite handles this by installing into a private temp prefix
and copying the staged executables into the target. Do not pass `--root` or a
target path outside the temp root; there is no such option. If you run the
archive installer directly, expect it to create `<prefix>/bin`.

`scanparse`'s staged install copies every regular executable the installer
produced: `scanparse`, `scanparse-filter`, `scanparse-scope`,
`scanparse-search` and `scanparse-services`. The suite does not expose
scanparse's `--report` symlink mode, which writes a link outside the bin
directory; run the archive installer yourself if you want it.

## Knowledgebase and stats

`knowledgebase` is a `stage-prefix` tool. Its optional `knowledgebase-stats`
extension needs `jq` at runtime; that is not a suite dependency. The default
installs the extension when the archive contains it.
`--no-knowledgebase-stats` copies only the core and leaves any previously
installed stats file untouched and unrecorded. The suite never deletes a file
it did not install in the current run; remove an unwanted extension yourself.

`knowledgebase --report-tui` chain integration is not exposed because it writes
user configuration.

## Damaged state

`state` failures or a `damaged`/`missing` status in `suite list` mean the state
file or an installed file changed. A missing or corrupt state file means no
suite installation is recorded: `install` rewrites the entry, `update` treats
the tool as not installed, and `doctor` reports the problem. Rerun `install`
for the affected tool to repair it from the pinned archive. To start clean,
remove `<bin-dir>/.suite-state.tsv` and the files it listed, then install again.

`state file is a symlink` is refused with exit 3. Replace it with a regular
file or remove it deliberately.

## Selection and usage errors

Exit 2 means a usage problem: an unknown option or tool, a duplicate name, a
missing option value, `--bin-dir` with `--prefix`, `--from` with `--base-url`,
`--plugins` without `report-plugins`, `--assetlist-binaries` without
`assetlist`, a stats flag without `knowledgebase`, or an unknown/duplicate
member in a selection list. Selection flags list manifest members:
`--plugins` takes a comma-separated subset of the nine plugin commands,
`--assetlist-binaries` takes `assetlist`, `assetlist-tui` or both.

## `--from` failures

`--from` must be one flat directory containing every selected archive at the
pinned version plus one combined `SHA256SUMS`. Missing archives, a missing
checksum file, a malformed or duplicate checksum line, and symlinked
directories, archives or checksum files fail cleanly. Subdirectories are
ignored, not searched. `--dry-run` checks presence only and does not verify
remote digests.
