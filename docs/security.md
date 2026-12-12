# Security

The suite is a downloader and delegator, not a package manager or a sandbox.
Its guarantees are narrow and deliberate.

## HTTPS only

Remote downloads use `curl` with certificate verification on, `--fail`,
`--proto '=https'`, `--proto-redir '=https'`, bounded connect and total time,
and no `--insecure`. A base URL must be HTTPS with no userinfo, query, fragment
or trailing slash. `http://`, `file://`, an empty host and unparseable URLs are
refused with exit 3 before any download. Redirects to a non-HTTPS URL fail.

## Checksums are mandatory

Every archive must have a release-level `SHA256SUMS` entry with exactly one
lowercase 64-hex digest for the expected archive basename. The suite computes
the archive digest and refuses a mismatch with exit 1. `SHA256SUMS` is required
even for `--from`; archive-internal checksum files are not used.

`manifest.tsv` may also carry an optional `sha256_amd64` or `sha256_arm64` pin.
When present it must agree with both the computed digest and the
`SHA256SUMS` line. An empty pin means "trust the release's `SHA256SUMS`", not
"skip verification".

A checksum proves transport integrity and an unchanged artifact. It is not a
signature, attestation or publisher-identity proof. The project uses checksums
only for v0.1.0; there is no GPG, cosign, SLSA or image verification claim.

## The archive installer is trusted code

Each verified archive contains an `install.sh` that the suite runs as your
user. It is trusted release code, not a sandbox. The checksum proves the
archive is the one the release published; it does not prove who published it.
`suite doctor` prints this warning once, and this page is the durable copy.

The suite runs the installer from the extracted top-level directory with the
manifest's shell. For `bin-dir` tools it passes `--bin-dir` and the selected
member names. For `stage-prefix` tools (`scanparse`, `knowledgebase`) it passes
`--prefix` a private temporary directory and then copies only regular
executable files into the target. The installer does not receive a path
outside the private temp root or the target bin directory.

## Unsafe archives are refused

Before extraction the suite inspects the tar listing and refuses, with exit 3:

- an absolute member or a `..` path component;
- a symlink, hardlink, device, FIFO or other non-regular member;
- a duplicate member;
- more than 10,000 members, more than 256 MiB compressed or more than 512 MiB
  uncompressed;
- anything not below one top-level `<archive_prefix>_<version>_linux_<arch>/`
  directory, or a missing regular `install.sh` there;
- a top-level or archive-version mismatch.

Extraction happens with `umask 022`, without following links and without
preserving ownership, into a fresh empty directory under a private
`mktemp -d` root (mode 0700) below `${TMPDIR:-/tmp}`. The root is removed on
success, failure, interrupt and termination. Archives are never downloaded into
the bin directory.

## Write scope

An install writes only the chosen bin directory, its `.suite-state.tsv`, and
the private temp root. It never edits `PATH`, shell startup files, system
directories, `versions.env`, `manifest.tsv` or git. There is no cache and no
package database.

## No root, no sudo

The suite never runs `sudo`, `su` or `doas`. Run it as your normal user. Root
use is unsupported and unnecessary; `suite doctor` warns when it is run as
root.

## Private tools and credentials

`chainkit` is a library and has no row. The private adapters (`kb-server`,
`kb-netdb`, `sources-gateway`) and `agent-kit` are excluded from the manifest,
the default set and every command. The suite does not read private
repositories, tokens or credentials. Adding a private tool requires a new
decision with its own download and token design.

## Reporting a vulnerability

Report a security problem privately to the repository owner rather than in a
public issue. Include the suite version, the affected command, the platform and
the exact stage and message. Do not include tokens, client data or real scan
output.
