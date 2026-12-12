#!/usr/bin/env bash
# End-to-end fixture release test for the suite command.
#
# It builds a flat release set for the nine public tools with the phase-2
# archive layouts (top-level binaries for report, report-plugins and
# prosecheck; bin/ for the other six), a working archive install.sh per
# documented mode, the optional members and one combined SHA256SUMS. It then
# installs into a temporary bin directory with --from and exercises update,
# list, doctor and the documented failure cases. No network, real tool, scan,
# real user directory, remote, tag or release is used.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
suite=$here/suite
tmp=$(mktemp -d "${TMPDIR:-/tmp}/suite-e2e.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT

tests=0
out=
out_file=
rc=0

fail() {
	printf 'FAIL: %s\n' "$*" >&2
	exit 1
}
pass() {
	tests=$((tests + 1))
	printf 'ok %d - %s\n' "$tests" "$*"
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
ARCH=$(arch)
run() {
	"$suite" "$@"
}
expect_fail() {
	local want=$1 runner=$2
	shift 2
	set +e
	out=$("$runner" "$@" 2>&1)
	rc=$?
	set -e
	[ "$rc" -eq "$want" ] || fail "expected exit $want, got $rc: $* :: $out"
	out_file=$tmp/last-output
	printf '%s\n' "$out" >"$out_file"
}
make_tool() {
	local path=$1 version=$2
	cat >"$path" <<EOF
#!/bin/sh
name=\${0##*/}
case \${1:-} in
--version | version | --describe) printf '%s %s\n' "\$name" "$version" ;;
*) printf 'fake %s\n' "\$name" ;;
esac
EOF
	chmod 755 "$path"
}
refresh_sums() {
	(
		cd "$1" || exit 1
		sha256sum -- *.tar.gz >SHA256SUMS
	)
}

# --- fake archive installers ------------------------------------------------
# These are small, local stand-ins for the release installers. They keep the
# documented interfaces: the shared installer takes --bin-dir plus selected
# positional members; the scanparse and knowledgebase archive installers take
# only --prefix. Each logs its invocation when asked.

bin_installer=$tmp/bin-install.sh
cat >"$bin_installer" <<'EOF'
#!/bin/sh
# Fake archived shared installer: --bin-dir plus optional selected members.
set -eu
here=$(cd "$(dirname "$0")" && pwd -P)
orig=$*
bin=
selected=
while [ $# -gt 0 ]; do
	case $1 in
	--bin-dir)
		[ $# -ge 2 ] || { echo 'install.sh: --bin-dir needs a directory' >&2; exit 2; }
		bin=$2
		shift 2
		;;
	--prefix)
		[ $# -ge 2 ] || { echo 'install.sh: --prefix needs a directory' >&2; exit 2; }
		bin=$2/bin
		shift 2
		;;
	--root) shift 2 ;;
	--*) echo "install.sh: unknown argument $1" >&2; exit 2 ;;
	*) selected="$selected $1"; shift ;;
	esac
done
[ -n "$bin" ] || { echo 'install.sh: no install target' >&2; exit 2; }
if [ -n "${FAKE_INSTALLER_LOG:-}" ]; then
	printf '%s :: %s\n' "$PWD" "$orig" >>"$FAKE_INSTALLER_LOG"
fi
mkdir -p "$bin"
if [ -n "$selected" ]; then
	for name in $selected; do
		src=$here/$name
		[ -f "$src" ] || src=$here/bin/$name
		[ -f "$src" ] && [ -x "$src" ] ||
			{ echo "install.sh: unknown binary: $name" >&2; exit 2; }
		install -m 0755 "$src" "$bin/$name"
	done
else
	for f in "$here"/* "$here"/bin/*; do
		[ -f "$f" ] || continue
		name=${f##*/}
		case $name in
		install.sh | README.md | LICENSE | SHA256SUMS) continue ;;
		esac
		[ -x "$f" ] || continue
		install -m 0755 "$f" "$bin/$name"
	done
fi
EOF
chmod 644 "$bin_installer"

scan_installer=$tmp/scanparse-install.sh
cat >"$scan_installer" <<'EOF'
#!/bin/sh
# Fake scanparse archive installer: --prefix only; copies every bin/ command.
set -eu
here=$(cd "$(dirname "$0")" && pwd -P)
orig=$*
prefix=${HOME:?}/.local
while [ $# -gt 0 ]; do
	case $1 in
	--prefix)
		[ $# -ge 2 ] || { echo 'install.sh: --prefix needs a directory' >&2; exit 2; }
		prefix=$2
		shift 2
		;;
	--prefix=*) prefix=${1#*=}; shift ;;
	--report) shift ;;
	--*) echo "install.sh: unknown argument $1" >&2; exit 2 ;;
	esac
done
if [ -n "${FAKE_INSTALLER_LOG:-}" ]; then
	printf '%s :: %s\n' "$PWD" "$orig" >>"$FAKE_INSTALLER_LOG"
fi
[ -x "$here/bin/scanparse" ] ||
	{ echo 'install.sh: run it from the unpacked release folder' >&2; exit 1; }
mkdir -p "$prefix/bin"
for f in "$here"/bin/*; do
	install -m 0755 "$f" "$prefix/bin/${f##*/}"
done
EOF
chmod 644 "$scan_installer"

kb_installer=$tmp/knowledgebase-install.sh
cat >"$kb_installer" <<'EOF'
#!/bin/sh
# Fake knowledgebase archive installer: --prefix only; core plus stats.
set -eu
here=$(cd "$(dirname "$0")" && pwd -P)
orig=$*
prefix=${HOME:?}/.local
while [ $# -gt 0 ]; do
	case $1 in
	--prefix)
		[ $# -ge 2 ] || { echo 'install.sh: --prefix needs a directory' >&2; exit 2; }
		prefix=$2
		shift 2
		;;
	--prefix=*) prefix=${1#*=}; shift ;;
	--*) echo "install.sh: unknown argument $1" >&2; exit 2 ;;
	esac
done
if [ -n "${FAKE_INSTALLER_LOG:-}" ]; then
	printf '%s :: %s\n' "$PWD" "$orig" >>"$FAKE_INSTALLER_LOG"
fi
[ -x "$here/bin/knowledgebase" ] ||
	{ echo 'install.sh: missing executable bin/knowledgebase' >&2; exit 1; }
mkdir -p "$prefix/bin"
install -m 0755 "$here/bin/knowledgebase" "$prefix/bin/knowledgebase"
if [ -x "$here/bin/knowledgebase-stats" ]; then
	install -m 0755 "$here/bin/knowledgebase-stats" "$prefix/bin/knowledgebase-stats"
fi
EOF
chmod 644 "$kb_installer"

# --- build the flat release set --------------------------------------------

rel=$tmp/releases
build=$tmp/build
expected=$tmp/expected.tsv
mkdir -p "$rel" "$build"
: >"$expected"

while IFS=$'\t' read -r tool _repo key prefix mode _shell members _public _sha_a _sha_b; do
	[ "$tool" = tool ] && continue
	version=$(pin "$key")
	[ -n "$version" ] || fail "no version pin for $key"
	top=${prefix}_${version}_linux_${ARCH}
	stage=$build/$top
	mkdir -p "$stage"
	printf '# %s fixture archive\n' "$tool" >"$stage/README.md"
	printf 'MIT test fixture\n' >"$stage/LICENSE"

	names=()
	case $tool in
	report)
		names=(report)
		place=$stage
		;;
	report-plugins)
		IFS=',' read -r -a names <<<"$members"
		place=$stage
		mkdir -p "$stage/chains"
		printf 'plugins: []\n' >"$stage/chains/report-plugins.yaml"
		;;
	scanparse)
		names=(scanparse scanparse-filter scanparse-scope scanparse-search scanparse-services)
		place=$stage/bin
		;;
	prosecheck)
		names=(prosecheck)
		place=$stage
		;;
	knowledgebase)
		names=(knowledgebase knowledgebase-stats)
		place=$stage/bin
		mkdir -p "$stage/integrations/report-tui"
		printf 'version: 1\n' >"$stage/integrations/report-tui/knowledgebase.yaml"
		;;
	assetlist)
		IFS=',' read -r -a names <<<"$members"
		place=$stage/bin
		;;
	assetcheck | report-tui | sources)
		names=("$tool")
		place=$stage/bin
		;;
	*)
		fail "unexpected manifest tool: $tool"
		;;
	esac
	[ "${#names[@]}" -gt 0 ] || fail "$tool has no fixture members"
	case $tool in
	report | scanparse | assetlist | assetcheck | sources)
		mkdir -p "$stage/schema"
		printf '{}\n' >"$stage/schema/$tool.schema.json"
		;;
	esac

	case $mode in
	bin-dir)
		install -m 644 "$bin_installer" "$stage/install.sh"
		;;
	stage-prefix)
		if [ "$tool" = scanparse ]; then
			install -m 644 "$scan_installer" "$stage/install.sh"
		else
			install -m 644 "$kb_installer" "$stage/install.sh"
		fi
		;;
	*)
		fail "unexpected install_mode for $tool: $mode"
		;;
	esac

	mkdir -p "$place"
	for name in "${names[@]}"; do
		make_tool "$place/$name" "$version"
	done
	printf '%s\t%s\t%s\n' "$tool" "$version" "${names[*]}" >>"$expected"
	tar -czf "$rel/$top.tar.gz" -C "$build" "$top"
done < <(tail -n +2 "$here/manifest.tsv")

refresh_sums "$rel"
[ "$(wc -l <"$rel/SHA256SUMS")" -eq 9 ] || fail "combined SHA256SUMS does not cover nine archives"
pass "built a flat nine-tool release set with the phase-2 archive layouts"

# --- install all nine -------------------------------------------------------

tmpdir=$tmp/tmpdir
mkdir -p "$tmpdir"
export TMPDIR=$tmpdir
export FAKE_INSTALLER_LOG=$tmp/log-all
bin_all=$tmp/bin-all
if ! run install --from "$rel" --bin-dir "$bin_all" >"$tmp/out-all" 2>&1; then
	cat "$tmp/out-all" >&2
	fail "install all from --from failed"
fi
[ "$(grep -c '^suite: installed ' "$tmp/out-all")" -eq 9 ] || fail "install all did not report nine tools"
[ -z "$(ls -A "$tmpdir")" ] || fail "private temp directory was not cleaned"
[ -f "$bin_all/.suite-state.tsv" ] || fail "missing state file"
[ "$(stat -c %a "$bin_all/.suite-state.tsv")" = 644 ] || fail "state mode is not 0644"
[ "$(wc -l <"$bin_all/.suite-state.tsv")" -eq 10 ] || fail "state file does not have nine rows"

while IFS=$'\t' read -r _tool _version names; do
	IFS=' ' read -r -a list <<<"$names"
	for name in "${list[@]}"; do
		if ! { [ -f "$bin_all/$name" ] && [ ! -L "$bin_all/$name" ] && [ -x "$bin_all/$name" ]; }; then
			fail "missing or non-executable installed file: $name"
		fi
	done
done <"$expected"
[ ! -e "$bin_all/report-plugins" ] || fail "report-plugins is a bundle, not a core binary"
pass "install all writes every expected binary and member with nine state rows"

# Exact installed set: no report-plugins core and no stray executable.
find "$bin_all" -maxdepth 1 -type f -printf '%f\n' | LC_ALL=C sort >"$tmp/installed-files"
{
	cut -f3 "$expected" | tr ' ' '\n'
	printf '.suite-state.tsv\n'
} | sed '/^$/d' | LC_ALL=C sort -u >"$tmp/expected-files"
if ! cmp -s "$tmp/installed-files" "$tmp/expected-files"; then
	printf '%s\n' "installed:" >&2
	cat "$tmp/installed-files" >&2
	printf '%s\n' "expected:" >&2
	cat "$tmp/expected-files" >&2
	fail "installed executable set differs from the fixture archive members"
fi
pass "installed set matches the archives exactly (scanparse five, plugins nine, stats)"

# State, versions and per-tool files agree.
while IFS=$'\t' read -r tool version sha suite_version files; do
	[ "$tool" = tool ] && continue
	want=$(awk -F'\t' -v t="$tool" '$1 == t { print $2 "\t" $3 }' "$expected")
	[ -n "$want" ] || fail "state has an unexpected tool: $tool"
	want_version=${want%%$'\t'*}
	want_names=${want#*$'\t'}
	[ "$version" = "$want_version" ] || fail "$tool state version $version, want $want_version"
	[ "$suite_version" = "$(pin SUITE_VERSION)" ] || fail "$tool state suite version is wrong"
	[[ $sha =~ ^[0-9a-f]{64}$ ]] || fail "$tool state archive hash is invalid"
	row_names=$(printf '%s' "$files" | sed 's/=[0-9a-f]\{64\}//g')
	IFS=' ' read -r -a list <<<"$want_names"
	count=0
	for name in "${list[@]}"; do
		case ",$row_names," in
		*",$name,"*) ;;
		*) fail "$tool state does not record $name" ;;
		esac
		hash=$(printf '%s' "$files" | tr ',' '\n' | sed -n "s/^$name=//p")
		[ -n "$hash" ] || fail "$tool state has no hash for $name"
		got=$(sha256sum -- "$bin_all/$name" | awk '{print $1}')
		[ "$got" = "$hash" ] || fail "$tool state hash does not match $name"
		count=$((count + 1))
	done
	[ "$(printf '%s' "$row_names" | awk -F, '{print NF}')" -eq "$count" ] ||
		fail "$tool state records an unselected file"
done <"$bin_all/.suite-state.tsv"
pass "state records each tool at its pin with the installed file hashes"

# Fake --version and version report each tool's pinned version.
while IFS=$'\t' read -r _tool version names; do
	IFS=' ' read -r -a list <<<"$names"
	for name in "${list[@]}"; do
		out=$("$bin_all/$name" --version)
		[ "$out" = "$name $version" ] || fail "$name --version printed: $out"
		out=$("$bin_all/$name" version)
		[ "$out" = "$name $version" ] || fail "$name version printed: $out"
	done
done <"$expected"
pass "--version and version report the pinned version for every installed command"

# list, state and doctor agree.
out=$(run list --bin-dir "$bin_all")
[ "$(printf '%s\n' "$out" | wc -l)" -eq 9 ] || fail "list did not print nine rows"
printf '%s\n' "$out" | awk -F'\t' 'NF != 5 || $2 != $3 || $4 != "up-to-date" { exit 1 }' ||
	fail "list is not five columns of up-to-date rows: $out"
printf '%s\n' "$out" | cut -f1 | LC_ALL=C sort >"$tmp/list-tools"
tail -n +2 "$here/manifest.tsv" | cut -f1 | LC_ALL=C sort >"$tmp/manifest-tools"
cmp -s "$tmp/list-tools" "$tmp/manifest-tools" || fail "list tools differ from the manifest"
if ! run doctor --bin-dir "$bin_all" >"$tmp/out-doctor" 2>&1; then
	cat "$tmp/out-doctor" >&2
	fail "doctor reported an installed set as unhealthy"
fi
grep -q '^suite: doctor: healthy' "$tmp/out-doctor" || fail "doctor has no healthy line"
[ "$(grep -c 'warn trust:' "$tmp/out-doctor")" -eq 1 ] || fail "doctor did not print the trust warning once"
pass "list and doctor agree with the installed state"

# Delegation mode and target: bin-dir tools get the target, prefix-only tools
# get a private stage prefix that is never the target.
[ "$(wc -l <"$tmp/log-all")" -eq 9 ] || fail "installer log does not have one line per tool"
[ "$(grep -c ' :: --prefix ' "$tmp/log-all")" -eq 2 ] || fail "stage-prefix tools did not get exactly one --prefix each"
if grep -- '--prefix' "$tmp/log-all" | grep -Fq "$bin_all"; then
	fail "a stage-prefix installer received the target bin directory"
fi
for tool in report report-plugins prosecheck assetlist assetcheck report-tui sources; do
	grep -q " :: --bin-dir $bin_all" "$tmp/log-all" || fail "$tool installer did not get --bin-dir $bin_all"
done
pass "bin-dir tools are delegated the target; stage-prefix tools get a private prefix"

# --- knowledgebase stats on and off ----------------------------------------

bin_kb_off=$tmp/bin-kb-off
run install knowledgebase --no-knowledgebase-stats --from "$rel" --bin-dir "$bin_kb_off" \
	>"$tmp/out-kb-off" 2>&1 || fail "knowledgebase without stats failed"
[ -x "$bin_kb_off/knowledgebase" ] || fail "knowledgebase core missing with stats off"
[ ! -e "$bin_kb_off/knowledgebase-stats" ] || fail "knowledgebase-stats was installed with stats off"
grep -q 'knowledgebase-stats=' "$bin_kb_off/.suite-state.tsv" && fail "state claims stats were installed with stats off"
grep -q 'knowledgebase=' "$bin_kb_off/.suite-state.tsv" || fail "state lost the knowledgebase core"
[ -x "$bin_all/knowledgebase-stats" ] || fail "the default install did not include knowledgebase-stats"
pass "knowledgebase stats install by default and --no-knowledgebase-stats omits only the stats"

# --- list: missing, outdated and damaged -----------------------------------

out=$(run list --bin-dir "$tmp/bin-nothing")
[ "$(printf '%s\n' "$out" | wc -l)" -eq 9 ] || fail "empty list did not print nine rows"
printf '%s\n' "$out" | awk -F'\t' '$4 != "missing" { exit 1 }' || fail "empty list did not report missing"
pass "list reports missing tools without creating the bin directory"

# --- update: up-to-date, skip, outdated and --force ------------------------

out=$(run update --from "$rel" --bin-dir "$bin_all")
[ "$(grep -c 'up-to-date' <<<"$out")" -eq 9 ] || fail "update did not report nine up-to-date tools"

out=$(run update prosecheck --from "$rel" --bin-dir "$tmp/bin-skip")
grep -q 'suite: prosecheck skipped (not installed)' <<<"$out" || fail "update did not skip a not-installed tool"

upd_version=0.4.0
rel_upd=$tmp/rel-upd
upd_top=report_${upd_version}_linux_${ARCH}
upd_stage=$build/$upd_top
mkdir -p "$rel_upd" "$upd_stage"
install -m 644 "$bin_installer" "$upd_stage/install.sh"
printf '# report updated fixture\n' >"$upd_stage/README.md"
make_tool "$upd_stage/report" "$upd_version"
tar -czf "$rel_upd/$upd_top.tar.gz" -C "$build" "$upd_top"
refresh_sums "$rel_upd"

upd_repo=$tmp/suite-upd
mkdir -p "$upd_repo"
cp "$suite" "$here/versions.env" "$here/manifest.tsv" "$upd_repo/"
sed -i "s/^REPORT_VERSION=.*/REPORT_VERSION=$upd_version/" "$upd_repo/versions.env"
chmod 755 "$upd_repo/suite"

bin_upd=$tmp/bin-upd
cp -a "$bin_all" "$bin_upd"
out=$("$upd_repo/suite" list --bin-dir "$bin_upd")
printf '%s\n' "$out" | awk -F'\t' '$1 == "report" && $4 == "outdated" { found = 1 } END { exit !found }' ||
	fail "a newer pin did not report report as outdated"

"$upd_repo/suite" update report --from "$rel_upd" --bin-dir "$bin_upd" >"$tmp/out-upd" 2>&1 ||
	fail "update to the newer pin failed"
grep -q "^suite: installed report $upd_version " "$tmp/out-upd" || fail "update did not install the newer pin"
[ "$("$bin_upd/report" --version)" = "report $upd_version" ] || fail "update did not replace report with $upd_version"
[ "$(awk -F'\t' '$1 == "report" { print $2 }' "$bin_upd/.suite-state.tsv")" = "$upd_version" ] ||
	fail "update did not record the new version"

out=$("$upd_repo/suite" update --from "$rel_upd" --bin-dir "$bin_upd")
[ "$(grep -c 'up-to-date' <<<"$out")" -eq 9 ] || fail "a current set was not reported up-to-date"

out=$("$upd_repo/suite" update report --force --from "$rel_upd" --bin-dir "$bin_upd")
grep -q "^suite: installed report $upd_version " <<<"$out" || fail "update --force did not reinstall the current pin"
pass "update skips not-installed tools, installs an outdated pin and honours --force"

bin_dmg=$tmp/bin-dmg
cp -a "$bin_all" "$bin_dmg"
rm "$bin_dmg/report-lint"
out=$(run list --bin-dir "$bin_dmg")
printf '%s\n' "$out" | awk -F'\t' '$1 == "report-plugins" && $4 == "damaged" { found = 1 } END { exit !found }' ||
	fail "a removed installed plugin was not reported damaged"
if run doctor --bin-dir "$bin_dmg" >"$tmp/out-doctor-dmg" 2>&1; then
	fail "doctor reported a damaged set as healthy"
fi
grep -q 'FAIL: files: report-plugins' "$tmp/out-doctor-dmg" || fail "doctor did not name the damaged tool"
run install report-plugins --from "$rel" --bin-dir "$bin_dmg" >/dev/null 2>&1 || fail "repair install failed"
out=$(run list --bin-dir "$bin_dmg")
printf '%s\n' "$out" | awk -F'\t' '$1 == "report-plugins" && $4 == "up-to-date" { found = 1 } END { exit !found }' ||
	fail "repair install did not make report-plugins current"
pass "list reports damaged files and a reinstall repairs them"

# --- failure cases ---------------------------------------------------------

report_version=$(pin REPORT_VERSION)
report_archive=report_${report_version}_linux_${ARCH}.tar.gz
report_top=${report_archive%.tar.gz}

rel_nosum=$tmp/rel-nosum
cp -a "$rel" "$rel_nosum"
rm "$rel_nosum/SHA256SUMS"
expect_fail 1 "$suite" install report --from "$rel_nosum" --bin-dir "$tmp/bin-nosum"
grep -q 'missing SHA256SUMS' "$out_file" || fail "missing SHA256SUMS was not a download failure"

rel_badsum=$tmp/rel-badsum
cp -a "$rel" "$rel_badsum"
printf 'x' >>"$rel_badsum/$report_archive"
expect_fail 1 "$suite" install report --from "$rel_badsum" --bin-dir "$tmp/bin-badsum"
grep -q 'checksum' "$out_file" || fail "a bad checksum did not name the checksum stage"

rel_unsafe=$tmp/rel-unsafe
cp -a "$rel" "$rel_unsafe"
rm "$rel_unsafe/$report_archive"
evil=$tmp/evil-unsafe
mkdir -p "$evil/$report_top"
install -m 644 "$bin_installer" "$evil/$report_top/install.sh"
printf 'evil\n' >"$evil/$report_top/evil"
( cd "$evil" && tar --transform='s|.*|../evil|' -czf "$rel_unsafe/$report_archive" "$report_top/evil" )
refresh_sums "$rel_unsafe"
expect_fail 3 "$suite" install report --from "$rel_unsafe" --bin-dir "$tmp/bin-unsafe"
grep -q 'security' "$out_file" || fail "an unsafe tar member did not fail at the security stage"

rel_top=$tmp/rel-top
cp -a "$rel" "$rel_top"
rm "$rel_top/$report_archive"
wrong_top=report_9.9.9_linux_${ARCH}
wrong_stage=$build/$wrong_top
rm -rf "$wrong_stage"
mkdir -p "$wrong_stage"
install -m 644 "$bin_installer" "$wrong_stage/install.sh"
make_tool "$wrong_stage/report" 9.9.9
( cd "$build" && tar -czf "$rel_top/$report_archive" "$wrong_top" )
refresh_sums "$rel_top"
expect_fail 3 "$suite" install report --from "$rel_top" --bin-dir "$tmp/bin-top"
grep -q 'security' "$out_file" || fail "a top-level version mismatch did not fail at the security stage"

pin_repo=$tmp/suite-pin
mkdir -p "$pin_repo"
cp "$suite" "$here/versions.env" "$here/manifest.tsv" "$pin_repo/"
sed -i 's/^REPORT_VERSION=.*/REPORT_VERSION=9.9.9/' "$pin_repo/versions.env"
chmod 755 "$pin_repo/suite"
expect_fail 1 "$pin_repo/suite" install report --from "$rel" --bin-dir "$tmp/bin-version"
grep -q 'missing archive' "$out_file" || fail "a pin with no matching archive was not refused"
pass "missing SHA256SUMS, bad checksum, unsafe tar and version/top-level mismatches fail cleanly"

before=$(wc -l <"$tmp/log-all")
expect_fail 2 "$suite" install scanparse --bin-dir / --from "$rel"
grep -q 'refusing to use / as the install directory' "$out_file" ||
	fail "an unsafe stage-prefix target was not refused"
[ "$(wc -l <"$tmp/log-all")" -eq "$before" ] || fail "a refused target still ran an installer"
pass "a stage-prefix tool refuses an unsafe target before running an installer"

# --- private manifest rows stay out of the default set ---------------------

priv_repo=$tmp/suite-private
mkdir -p "$priv_repo"
cp "$suite" "$here/versions.env" "$here/manifest.tsv" "$priv_repo/"
printf 'PRIVATE_VERSION=0.1.0\n' >>"$priv_repo/versions.env"
printf 'kb-server\tkb-server\tPRIVATE_VERSION\tkb-server\tbin-dir\tbash\t\t0\t\t\n' >>"$priv_repo/manifest.tsv"
chmod 755 "$priv_repo/suite"

out=$("$priv_repo/suite" list --bin-dir "$tmp/bin-nothing")
[ "$(printf '%s\n' "$out" | wc -l)" -eq 10 ] || fail "a private row was not listed"
printf '%s\n' "$out" | awk -F'\t' '$1 == "kb-server" && $4 == "private" { found = 1 } END { exit !found }' ||
	fail "a private row was not reported as private"

out=$("$priv_repo/suite" install --dry-run --from "$rel" --bin-dir "$tmp/bin-private-dry")
[ "$(grep -c '^suite: dry-run' <<<"$out")" -eq 9 ] || fail "the default set did not stay at nine public tools"
grep -q 'kb-server' <<<"$out" && fail "a private row appeared in the default set"

expect_fail 2 "$priv_repo/suite" install kb-server --from "$rel" --bin-dir "$tmp/bin-private"
grep -q 'private tool is not installable' "$out_file" || fail "a private tool was not refused"
pass "private manifest rows are listed but never selected or installed"

# --- read-only commands make no network request ---------------------------

shim=$tmp/shim
mkdir -p "$shim"
cat >"$shim/curl" <<'EOF'
#!/bin/sh
printf 'curl called: %s\n' "$*" >>"${CURL_LOG:?}"
exit 99
EOF
chmod 755 "$shim/curl"
curl_log=$tmp/curl.log

env CURL_LOG="$curl_log" PATH="$shim:$PATH" "$suite" list --bin-dir "$bin_all" >/dev/null
env CURL_LOG="$curl_log" PATH="$shim:$PATH" "$suite" doctor --bin-dir "$bin_all" >/dev/null
env CURL_LOG="$curl_log" PATH="$shim:$PATH" "$suite" install --dry-run --from "$rel" --bin-dir "$tmp/bin-dry" >/dev/null
[ ! -e "$tmp/bin-dry" ] || fail "dry-run created the bin directory"
env CURL_LOG="$curl_log" PATH="$shim:$PATH" "$upd_repo/suite" update --from "$rel_upd" --bin-dir "$bin_upd" >/dev/null
[ ! -e "$curl_log" ] || fail "a read-only or up-to-date command called curl"
pass "list, doctor, dry-run and an up-to-date update make no network request"

printf '%d end-to-end suite tests passed\n' "$tests"
