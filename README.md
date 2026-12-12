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
| `scanparse` | `scanparse` | Reads Nessus and nmap scans and emits JSON Lines records. |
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

From a checkout, one command installs all nine public commands into
`~/.local/bin`:

```sh
./suite install
```

Choose another root or an exact directory:

```sh
./suite install --prefix "$HOME/.local"
./suite install --bin-dir "$HOME/bin"
```

Install only some tools, or preview without writing anything:

```sh
./suite install report prosecheck
./suite install --dry-run
```

Offline installs use a flat local release set and a combined `SHA256SUMS`:

```sh
./suite install --from /path/to/release-set
```

`suite` never edits `PATH` or shell startup files. If the target directory is
not on `PATH`, `install` prints one note; add it yourself.

Requirement: `~/.local/bin` on `PATH` for the commands to run by name.

## Commands

```text
suite install [tool...] [options]
suite list [options]
suite --version
suite --help
```

`list` is read-only and prints one tab-separated row per manifest tool:
tool, pinned version, installed version or `-`, status and installed files.
Status is one of `installed`, `up-to-date`, `outdated`, `damaged`, `missing`
or `private`.

Install options: `--bin-dir DIR`, `--prefix DIR`, `--from DIR`,
`--base-url URL`, `--force`, `--dry-run`, `--version`, `--help`.

## Install docs and workflows

Full install, security, troubleshooting and example-workflow documentation is
added in step 09.3 of the implementation plan. Until then, `./suite --help`
and this page are the command reference.

## Development

The repository check runs ShellCheck, the offline test suite (fake archives
and a combined `SHA256SUMS`, never the network) and a docs-link check:

```sh
scripts/check.sh
```

The tests never download, install outside their temporary directories, scan,
or require a released tag.

## License

MIT. See [LICENSE](LICENSE).
