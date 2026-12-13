<div align="center">

# suite

**One pinned front door for the suite's Linux releases**

[![CI](https://github.com/astr4liteEx/suite/actions/workflows/ci.yml/badge.svg)](https://github.com/astr4liteEx/suite/actions/workflows/ci.yml)
![Bash 4.2+](https://img.shields.io/badge/bash-4.2%2B-4EAA25?logo=gnu-bash&logoColor=white)
![Linux amd64/arm64](https://img.shields.io/badge/platform-linux%20amd64%20%7C%20arm64-lightgrey)
[![License: MIT](https://img.shields.io/badge/license-MIT-yellow.svg)](LICENSE)

[Overview](#overview) • [Install](#install) • [Quick start](#quick-start) • [Commands](#commands) • [Records](#records) • [Extensions](#extensions) • [Settings](#settings) • [Exit codes](#exit-codes) • [Recipes](#recipes) • [Development](#development) • [License](#license)

</div>

## Overview

`suite` is the v0.1.0 front door for the public tools. It carries one pinned manifest and a small shell installer. A suite release pins one set of tool versions, fetches each released Linux archive, verifies it against the release `SHA256SUMS` and delegates to the archive's own `install.sh`.

Install the command from the release archive, a checkout or an archive you build locally. The suite is not a second package format: it has no package database, cache service, telemetry or `latest` lookup.

- **One pin per release.** One suite release names one version of each public tool; the manifest and `versions.env` are the only source of versions.
- **Checksums first.** Every archive must match a release-level `SHA256SUMS` entry before extraction, and unsafe tar members are refused.
- **No root and no `PATH` edits.** The suite never uses `sudo`, never edits a shell profile and writes only the chosen bin directory and its state file.
- **Public tools only.** The nine public tools are in the manifest. The private adapters and agent-kit are not.

## Install

From the [v0.1.0 release](https://github.com/astr4liteEx/suite/releases/tag/v0.1.0): download `suite_0.1.0_linux_amd64.tar.gz` (or `suite_0.1.0_linux_arm64.tar.gz`) and `SHA256SUMS`, check the checksum, install the command, then install the nine tools:

```sh
sha256sum -c SHA256SUMS --ignore-missing
tar xzf suite_0.1.0_linux_amd64.tar.gz
sh suite_0.1.0_linux_amd64/install.sh --prefix "$HOME/.local"
suite install
```

From a checkout, the command and pins stay together:

```sh
./suite --version
./suite list
```

To make a local release archive, build it and install the command from the extracted directory:

```sh
scripts/release.sh --output dist
tar xzf dist/suite_0.1.0_linux_amd64.tar.gz -C /tmp
sh /tmp/suite_0.1.0_linux_amd64/install.sh --prefix "$HOME/.local"
```

The installer writes `suite` to `<prefix>/bin` and the pins to `<prefix>/bin/.suite`. It never edits `PATH`, uses `sudo` or downloads during installation. Installing the tools themselves needs all nine pinned releases to exist; until then the command reports which archive is missing.

The full install reference is in [docs/install.md](docs/install.md).

## Quick start

From a checkout, print the version, list the manifest and check the host:

```sh
./suite --version
./suite list
./suite doctor
```

`list` is read-only and prints one tab-separated row per public tool. `doctor` checks the platform, required commands, pins, state and `PATH`, and exits 1 until the pinned tools are in place.

## Commands

| Command | Reads | Does |
| --- | --- | --- |
| `suite install [tool...]` | `versions.env`, `manifest.tsv`, release archives | Installs the selected public tools, or all nine when none are named, after verifying each archive. |
| `suite update [tool...]` | the running pins, `.suite-state.tsv` | Considers installed public tools and installs a differing pinned version. It never adds a missing tool. |
| `suite list` | `manifest.tsv`, `.suite-state.tsv` | Prints tool, pinned version, installed version or `-`, status and installed files. |
| `suite doctor` | platform, pins, state, installed files | Checks the host and installation, then exits 0 when healthy and 1 when it finds a problem. |
| `suite --version` | `versions.env` | Prints the suite version. |
| `suite --help` | the command | Prints usage. |

Tool and install options: `--bin-dir DIR`, `--prefix DIR`, `--from DIR`, `--base-url URL`, `--force`, `--dry-run`. Selection options: `--plugins LIST` for report-plugins, `--assetlist-binaries LIST` for assetlist, and `--knowledgebase-stats`/`--no-knowledgebase-stats` for knowledgebase.

## Records

`suite` emits no JSON records. Its state is tab-separated text: the pins in `versions.env` and `manifest.tsv`, and the per-bin-directory record in `.suite-state.tsv`:

```text
tool	version	archive_sha256	suite_version	files
report	0.3.0	<64 lowercase hex>	0.1.0	report=<64 lowercase hex>
```

- `tool` is the command and the manifest name.
- `version` is the pinned numeric version, with no leading `v`.
- `archive_sha256` is the archive digest the suite verified.
- `files` is a comma-separated `basename=sha256` list of installed executables.

State is per bin directory and never global. There is no cache or package database.

## Extensions

`suite` has no extension mechanism. Tool-specific optional members are selected at install time with flags such as `--plugins`, `--assetlist-binaries` and `--knowledgebase-stats`. The default set is the nine public tools; private tools are never selected.

## Settings

The pins are the settings. A full `versions.env` for the v0.1.0 release:

```sh
# suite pins; numeric versions, no leading v
SUITE_VERSION=0.1.0
REPORT_VERSION=0.3.0
REPORT_PLUGINS_VERSION=0.2.0
SCANPARSE_VERSION=0.2.0
PROSECHECK_VERSION=0.2.0
KNOWLEDGEBASE_VERSION=0.2.0
ASSETLIST_VERSION=0.1.0
ASSETCHECK_VERSION=0.1.0
REPORT_TUI_VERSION=0.3.0
SOURCES_VERSION=0.1.0
```

`manifest.tsv` maps each version key to its repository, archive prefix, installer mode, members and visibility. The flags `--bin-dir` and `--prefix` choose where the command writes; `--from` and `--base-url` choose a local or remote release set. The suite writes no other settings and reads no user config file.

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | Success, including a no-op update or a read-only pass |
| 1 | Runtime or data failure: download, checksum, extraction, installer, verification, state, platform or an unhealthy doctor |
| 2 | Usage error: unknown command, option or tool, bad combination, invalid selection or a missing value |
| 3 | Security refusal: non-HTTPS URL, unsafe or mismatched archive, archive-version mismatch or a symlink escape |

Failures print as `suite: <command>: <tool>: <stage>: <message>`. The stages are listed in [docs/troubleshooting.md](docs/troubleshooting.md).

## Recipes

**Read the pins before an install.**

```sh
./suite --version
./suite list
```

**Check a host without writing anything.**

```sh
./suite doctor
```

**Build both Linux archives and their checksums.**

```sh
scripts/release.sh --output dist
(cd dist && sha256sum -c SHA256SUMS)
```

The release steps, including the archive layout and the checklist, are in [docs/release.md](docs/release.md). Security guarantees are in [docs/security.md](docs/security.md).

## Development

The repository check runs ShellCheck, the offline test suite (fake archives and a combined `SHA256SUMS`, never the network), the release-path test and a documentation-link check:

```sh
scripts/check.sh
```

The workflow definitions are in `.github/workflows/ci.yml` and `.github/workflows/release.yml`. The tests never download anything, install outside their temporary directories, scan or require a released tag. The workflow index with invented, offline examples is [docs/workflows.md](docs/workflows.md).

## License

MIT. See [LICENSE](LICENSE).
