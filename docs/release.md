# Release

The suite is released from its own repository. One release pins one set of
tool versions and ships the `suite` command that installs those releases.

## Version and tag

`SUITE_VERSION` in `versions.env` is the release version, numeric and without a
leading `v`. The Git tag is `v<version>`; for the first release that is
`v0.1.0` and the archives are named `suite_0.1.0_linux_<arch>.tar.gz`.

Archive names follow G1 for every Linux tool archive:

```text
<archive_prefix>_<version>_linux_<arch>.tar.gz
```

There is no leading `v` in the filename. The suite release must come after the
nine pinned public tool releases exist, because every `manifest.tsv` pin must
resolve to an archive and `SHA256SUMS`.

## Build and verify

From a clean checkout:

```sh
scripts/check.sh
scripts/release.sh --output dist
```

`scripts/release.sh` reads `SUITE_VERSION`, stages the same files for both
architectures, and writes:

```text
suite_0.1.0_linux_amd64.tar.gz
suite_0.1.0_linux_arm64.tar.gz
SHA256SUMS
```

The build is reproducible: fixed tar order, ownership, mode and mtime, and
`gzip -n`. Run it twice into fresh directories and compare byte-for-byte before
publishing. The suite is a Bash command, so the two archives contain the same
files and differ only in the top-level directory name; the architecture label
records which release asset the installer selected.

Each archive contains one top-level directory with `suite`, `install.sh`,
`versions.env`, `manifest.tsv`, `README.md`, `LICENSE` and `docs/`. Verify a
downloaded set with:

```sh
sha256sum -c SHA256SUMS
```

`SHA256SUMS` covers the archives, not the extracted files. There is no signing,
image, attestation or publisher-identity claim; G1 Q6 is checksums only.

## Install from the archive

```sh
tar -xzf suite_0.1.0_linux_amd64.tar.gz
sh suite_0.1.0_linux_amd64/install.sh --prefix "$HOME/.local"
```

`--prefix DIR` installs the command to `DIR/bin`. `--bin-dir DIR` installs it
exactly in `DIR`. The installer also writes the pinned `versions.env` and
`manifest.tsv` to `<bin>/.suite/`, which is where the installed command looks
for them. It never uses `sudo`, edits `PATH`, writes a shell profile or
contacts the network.

The installed layout is:

```text
<bin>/suite
<bin>/.suite/versions.env
<bin>/.suite/manifest.tsv
<bin>/.suite-state.tsv        (created by suite install/update)
```

`docs/install.md` explains `suite install`, `update`, `--from`, state and
uninstall.

## Release checklist

1. All nine pinned tool releases exist with their archives and `SHA256SUMS`.
2. `versions.env` and `manifest.tsv` match those releases; no leading `v`.
3. `scripts/check.sh` passes in the container or an equivalent Linux checkout.
4. `scripts/release.sh` runs twice into fresh directories; archives and
   `SHA256SUMS` compare equal.
5. Extract each archive, check the layout and modes, install into a temporary
   `--prefix`/`--bin-dir`, and run `suite --version`, `suite list` and
   `suite doctor`. A `--from` fixture install covers the offline path.
6. The release notes list the suite version, every pinned tool version, the
   archive names and the `SHA256SUMS` values, and link each tool's own release.
7. Tag `v<version>` and attach both archives plus `SHA256SUMS`. Do not move a
   published tag.
8. Record the published checksums and tag in the handoff. Do not claim a
   release, remote or push that did not happen.

The `.github/workflows/ci.yml` and `release.yml` files are ready but dormant:
the repository has no remote yet. CI runs `scripts/check.sh` on push and pull
request; the release workflow runs only for a `v*` tag, builds the archives and
creates a release with generated notes and the three assets. Neither workflow
uses secrets, signing, images or a private repository.
