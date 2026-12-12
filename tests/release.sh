#!/usr/bin/env bash
# Release-path tests: build the suite archives twice, verify the checksums and
# layout, install the command into temporary prefixes and run one --from smoke.
# No network, no real tool release and no writes outside the temporary root.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/suite-release-test.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT

tests=0
pass() {
	tests=$((tests + 1))
	printf 'ok %d - %s\n' "$tests" "$*"
}
fail() {
	printf 'FAIL: %s\n' "$*" >&2
	exit 1
}
pin() {
	sed -n "s/^$1=//p" "$here/versions.env"
}
arch() {
	case $(uname -m) in
	x86_64 | amd64) printf amd64 ;;
	aarch64 | arm64) printf arm64 ;;
	*) fail "unsupported test architecture: $(uname -m)" ;;
	esac
}

version=$(pin SUITE_VERSION)
[ -n "$version" ] || fail "no SUITE_VERSION"
arch=$(arch)
a=$tmp/a
b=$tmp/b
mkdir -p "$a" "$b"

"$here/scripts/release.sh" --output "$a" >/dev/null
"$here/scripts/release.sh" --output "$b" >/dev/null
pass "release.sh builds twice"

for arch_name in amd64 arm64; do
	file="suite_${version}_linux_${arch_name}.tar.gz"
	cmp "$a/$file" "$b/$file" ||
		fail "$file is not byte-identical across builds"
done
cmp "$a/SHA256SUMS" "$b/SHA256SUMS" || fail "SHA256SUMS is not reproducible"
pass "archives and SHA256SUMS are byte-identical"

(
	cd "$a" || exit 1
	sha256sum -c SHA256SUMS >/dev/null
)
pass "SHA256SUMS verifies"

[ -s "$a/SHA256SUMS" ] || fail "empty SHA256SUMS"
[ "$(wc -l <"$a/SHA256SUMS")" -eq 2 ] || fail "SHA256SUMS must cover two archives"
case "$version" in
v*) fail "SUITE_VERSION must not start with v" ;;
esac
tar -tzf "$a/suite_${version}_linux_amd64.tar.gz" >"$tmp/members"
if grep -Eq '(^/|(^|/)\.\.(/|$))' "$tmp/members"; then
	fail "archive contains an absolute or .. member"
fi
pass "archive names and members are safe"

unpack=$tmp/unpack
mkdir -p "$unpack"
tar -xzf "$a/suite_${version}_linux_${arch}.tar.gz" -C "$unpack"
top=$unpack/suite_${version}_linux_${arch}
[ -d "$top" ] || fail "archive must have one top-level directory"
for file in suite install.sh versions.env manifest.tsv README.md LICENSE; do
	[ -f "$top/$file" ] || fail "archive is missing $file"
done
[ -d "$top/docs" ] || fail "archive is missing docs/"
[ -f "$top/docs/release.md" ] || fail "archive is missing docs/release.md"
[ "$(stat -c %a "$top/suite")" = 755 ] || fail "suite mode must be 755"
[ "$(stat -c %a "$top/install.sh")" = 755 ] || fail "install.sh mode must be 755"
[ "$(stat -c %a "$top/versions.env")" = 644 ] || fail "versions.env mode must be 644"
[ "$(stat -c %a "$top/manifest.tsv")" = 644 ] || fail "manifest.tsv mode must be 644"
pass "archive layout and modes"

# Install with --prefix and then run the installed command from another cwd.
prefix=$tmp/prefix
(
	cd "$tmp" || exit 1
	sh "$top/install.sh" --prefix "$prefix" >/dev/null
)
installed=$prefix/bin/suite
[ -x "$installed" ] || fail "install.sh did not install suite"
[ -f "$prefix/bin/.suite/versions.env" ] || fail "install.sh did not install versions.env"
[ -f "$prefix/bin/.suite/manifest.tsv" ] || fail "install.sh did not install manifest.tsv"
[ ! -e "$prefix/bin/versions.env" ] || fail "install.sh must keep data in .suite"
out=$(
	cd "$tmp" || exit 1
	"$installed" --version
)
[ "$out" = "suite $version" ] || fail "installed --version: $out"
pass "installed suite finds its data"

rows=$("$installed" list --bin-dir "$prefix/bin" | wc -l)
[ "$rows" -eq 9 ] || fail "installed list must print nine rows, got $rows"
PATH=$prefix/bin:$PATH "$installed" doctor --bin-dir "$prefix/bin" >/dev/null
pass "installed list and doctor are healthy on an empty state"

# Install with --bin-dir too, so a shared bin directory is exercised.
bin=$tmp/bin
sh "$top/install.sh" --bin-dir "$bin" >/dev/null
[ -x "$bin/suite" ] || fail "--bin-dir install did not create suite"
[ -f "$bin/.suite/versions.env" ] || fail "--bin-dir install missing versions.env"
pass "install.sh supports --bin-dir"

# One offline --from install with a fake report archive at the pinned version.
rel=$tmp/release-set
fake=$tmp/fake
report_version=$(pin REPORT_VERSION)
fake_top=report_${report_version}_linux_${arch}
mkdir -p "$rel" "$fake/$fake_top"
cat >"$fake/$fake_top/install.sh" <<'EOF'
#!/bin/sh
set -eu
bin=
while [ "$#" -gt 0 ]; do
	case $1 in
	--bin-dir) bin=$2; shift 2 ;;
	--bin-dir=*) bin=${1#*=}; shift ;;
	*) shift ;;
	esac
done
[ -n "$bin" ] || { echo "fake report installer: no --bin-dir" >&2; exit 2; }
mkdir -p "$bin"
install -m 0755 ./report "$bin/report"
EOF
chmod 755 "$fake/$fake_top/install.sh"
cat >"$fake/$fake_top/report" <<EOF
#!/bin/sh
printf 'report %s\n' "$report_version"
EOF
chmod 755 "$fake/$fake_top/report"
tar -czf "$rel/$fake_top.tar.gz" -C "$fake" "$fake_top"
(
	cd "$rel" || exit 1
	sha256sum -- "$fake_top.tar.gz" >SHA256SUMS
)

tools=$tmp/tools
"$installed" install report --from "$rel" --bin-dir "$tools" >/dev/null
[ -x "$tools/report" ] || fail "--from install did not install report"
[ "$("$tools/report")" = "report 0.3.0" ] || fail "--from installed report does not run"
"$installed" list --bin-dir "$tools" | grep $'^report\t' >/dev/null ||
	fail "list does not show the --from installed tool"
PATH=$tools:$PATH "$installed" doctor --bin-dir "$tools" >/dev/null
pass "--from smoke install, list and doctor"

printf '%d release checks passed\n' "$tests"
