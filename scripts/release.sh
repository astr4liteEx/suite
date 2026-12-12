#!/usr/bin/env bash
# release.sh: build the reproducible suite release archives and SHA256SUMS.
#
# Archive names follow G1: <tool>_<version>_linux_<arch>.tar.gz with a numeric
# version and no leading v. The suite is one Bash command, so the amd64 and
# arm64 archives differ only in the top-level directory name; both are built
# from the same files with fixed ownership, mode and mtime.
set -euo pipefail
export LC_ALL=C

here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
output=$here/dist
version=

usage() {
	cat <<'EOF'
Usage: scripts/release.sh [--output DIR]

Build suite_<version>_linux_amd64.tar.gz, suite_<version>_linux_arm64.tar.gz
and SHA256SUMS in DIR (default: dist/). The version comes from SUITE_VERSION in
versions.env. The output is reproducible: fixed tar order and metadata, and
gzip with no name or timestamp.
EOF
}

die() {
	printf 'release.sh: %s\n' "$*" >&2
	exit 1
}

while [ "$#" -gt 0 ]; do
	case $1 in
	--output)
		[ "$#" -ge 2 ] || die "missing value for --output"
		output=$2
		shift 2
		;;
	--output=*)
		output=${1#*=}
		[ -n "$output" ] || die "missing value for --output"
		shift
		;;
	--help | -h)
		usage
		exit 0
		;;
	*)
		die "unknown argument: $1"
		;;
	esac
done

[ -f "$here/versions.env" ] || die "missing versions.env"
version=$(sed -n 's/^SUITE_VERSION=//p' "$here/versions.env")
[ -n "$version" ] || die "versions.env has no SUITE_VERSION"
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+([.-][0-9A-Za-z.-]+)?$ ]] ||
	die "invalid SUITE_VERSION: $version"
[[ $version != v* ]] || die "SUITE_VERSION must not start with v"

for file in suite install.sh versions.env manifest.tsv README.md LICENSE; do
	[ -f "$here/$file" ] || die "missing $file"
done
[ -d "$here/docs" ] || die "missing docs/"

mkdir -p "$output" || die "cannot create $output"
output=$(cd "$output" && pwd -P)

tmp=$(mktemp -d "${TMPDIR:-/tmp}/suite-release.XXXXXXXX")
cleanup() {
	rm -rf -- "$tmp"
}
trap cleanup EXIT HUP INT TERM

umask 022
for arch in amd64 arm64; do
	top="suite_${version}_linux_${arch}"
	stage=$tmp/$top
	mkdir -p "$stage/docs"
	install -m 0755 "$here/suite" "$stage/suite"
	install -m 0755 "$here/install.sh" "$stage/install.sh"
	install -m 0644 "$here/versions.env" "$stage/versions.env"
	install -m 0644 "$here/manifest.tsv" "$stage/manifest.tsv"
	install -m 0644 "$here/README.md" "$stage/README.md"
	install -m 0644 "$here/LICENSE" "$stage/LICENSE"
	cp -R "$here/docs/." "$stage/docs/"
	find "$stage/docs" -type d -exec chmod 0755 {} +
	find "$stage/docs" -type f -exec chmod 0644 {} +

	tar --sort=name --format=gnu --mtime='@0' --owner=0 --group=0 \
		--numeric-owner -C "$tmp" -cf - "$top" | gzip -n -9 \
		>"$output/$top.tar.gz" || die "cannot build $top.tar.gz"
done

(
	cd "$output" || exit 1
	sha256sum "suite_${version}_linux_amd64.tar.gz" \
		"suite_${version}_linux_arm64.tar.gz" >SHA256SUMS.tmp
	mv -f SHA256SUMS.tmp SHA256SUMS
	sha256sum -c SHA256SUMS >/dev/null
)

printf 'release.sh: built suite %s\n' "$version"
cat "$output/SHA256SUMS"
