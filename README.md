# suite

One front door for the rebuilt tool suite: a pinned manifest and a small shell
installer that fetches the released Linux archives, verifies their checksums,
and delegates installation to each archive's own `install.sh`.

`suite` is not a second package format. There is no package database, cache,
service, telemetry or `latest` lookup. One suite release pins one set of tool
versions, and the archives and `SHA256SUMS` come from each tool's own GitHub
release.

Linux only: `amd64` and `arm64`. Bash 4.2 or later is required.

## Components

| Command | Repository | What it does |
| --- | --- | --- |
| `report` | `report` | Small report engine for penetration-testing deliverables. |
| `report-plugins` | `report-plugins` | Stock report plugins: lint, spelling, style and secret checks, redaction, screenshots, Markdown render and setup. |
| `scanparse` | `scanparse` | Reads Nessus and nmap scans and emits JSON Lines records; ships five starter commands. |
| `prosecheck` | `prosecheck` | Offline review for writing: Markdown lint, spelling, grammar, house style and secrets. |
| `knowledgebase` | `knowledgebase` | Typed local knowledge base in one binary and one SQLite database. |
| `assetlist` | `assetlist` | Keeps a project's assets, services and evidence in one local JSON Lines file. |
| `assetcheck` | `assetcheck` | Checks component inventory records for outdated, unsupported or vulnerable software. |
| `report-tui` | `report-tui` | Terminal interface for browsing and editing report content. |
| `sources` | `sources` | Local source and fact platform for inventory questions with provenance. |

`chainkit` is a shared Go library, not a command. It has no archive and no
manifest row; it is vendored by the tools at build time and is never installed
by `suite`.

The private adapters (`kb-server`, `kb-netdb`, `sources-gateway`) and the
private `agent-kit` are excluded from this repository, from the manifest, from
the default set and from every command. They are not a hidden option: adding a
private tool needs its own token and download design.

## Install

From a checked-out or extracted suite archive, install the command and its
pinned data, then install the tools. The archive installer writes the command
to `<bin>/suite` and `versions.env`/`manifest.tsv` to `<bin>/.suite`:

```sh
sh install.sh --prefix "$HOME/.local"
suite install
```

From a checkout, `./suite install` installs all nine public commands into
`~/.local/bin` directly:

```sh
./suite install
```

Choose another root or an exact directory:

```sh
./suite install --prefix "$HOME/.local"
./suite install --bin-dir "$HOME/bin"
```

Install only some tools, choose optional members, or preview without writing:

```sh
./suite install report prosecheck
./suite install report-plugins --plugins report-check,report-style
./suite install assetlist --assetlist-binaries assetlist-tui
./suite install knowledgebase --no-knowledgebase-stats
./suite install --dry-run
```

Offline installs use a flat local release set and a combined `SHA256SUMS`:

```sh
./suite install --from /path/to/release-set
```

`suite` never edits `PATH` or shell startup files and never uses `sudo`. If the
target directory is not on `PATH`, `install` prints one note; add it yourself.

## Commands

```text
suite install [tool...] [options]
suite update [tool...] [options]
suite list [options]
suite doctor [options]
suite --version
suite --help
```

- `install` installs the selected tools, or all nine public tools when none are
  named. A current, intact installation is skipped unless `--force`.
- `update` reads the pins in the running checkout and considers installed
  public tools. A not-installed tool is `skipped (not installed)` and is not
  added. It never edits `versions.env`, `manifest.tsv` or git.
- `list` is read-only and prints one tab-separated row per manifest tool: tool,
  pinned version, installed version or `-`, status and installed files. Status
  is `installed`, `up-to-date`, `outdated`, `damaged`, `missing` or `private`.
- `doctor` checks the platform, required commands, manifest, checksum pins,
  state, installed files and hashes, bin-directory writability and `PATH`. It
  exits 0 when healthy and 1 when it finds a problem, warns once that the
  archive `install.sh` is trusted release code, and repairs nothing.

Tool and install options: `--bin-dir DIR`, `--prefix DIR`, `--from DIR`,
`--base-url URL`, `--force`, `--dry-run`, `--version`, `--help`.

Selection options (the tool must be selected): `--plugins LIST` for
`report-plugins`, `--assetlist-binaries LIST` for `assetlist`, and
`--knowledgebase-stats`/`--no-knowledgebase-stats` for `knowledgebase`.

The default root is `${PREFIX:-$HOME/.local}`, so the default bin directory is
`${PREFIX:-$HOME/.local}/bin`. The state file is
`<bin-dir>/.suite-state.tsv`; there is no global state.

## Documentation

- [Install](docs/install.md): requirements, `--prefix`/`--bin-dir`, the
  installed layout, `--from`, update, state, uninstall, `PATH` and no-sudo
  notes.
- [Release](docs/release.md): suite tag and version, reproducible archives,
  `SHA256SUMS`, install from an archive and the release checklist.
- [Security](docs/security.md): HTTPS, mandatory checksums, optional pins,
  trusted installers, tar refusals, write scope and vulnerability reporting.
- [Troubleshooting](docs/troubleshooting.md): exit codes and stages, missing
  dependencies, checksum mismatch, unsafe archives, unsupported platforms,
  damaged state, and scanparse/knowledgebase specifics.

## Workflows

The [workflow index](docs/workflows.md) has invented, offline examples that
link each tool's own documentation:

- [First report and TUI](docs/workflows/first-report.md): create, validate and
  render a small report, then open it in report-tui.
- [Scan to assets to report](docs/workflows/scan-to-report.md): read an
  invented nmap export into assetlist, assess it with assetcheck and write a
  report finding.
- [Knowledge and sources](docs/workflows/knowledge-sources.md): author a
  knowledge type and entry, match a scanner record, and answer a query from a
  source pack, match and fact.
- [Writing checks and plugins](docs/workflows/write-checks-plugins.md): add a
  prosecheck house-style rule and a small report filter plugin.

## Development

The repository check runs ShellCheck, the offline test suite (fake archives
and a combined `SHA256SUMS`, never the network), the release-path test and a
docs-link check:

```sh
scripts/check.sh
```

Build the release archives with:

```sh
scripts/release.sh --output dist
```

The tests never download, install outside their temporary directories, scan,
or require a released tag. The CI and release workflows are dormant until the
repository has a remote.

## License

MIT. See [LICENSE](LICENSE).
