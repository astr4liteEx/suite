#!/usr/bin/env bash
# Offline tests for the suite command. Fake release archives and a combined
# SHA256SUMS live in a temporary --from directory; the tests never download.
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
suite=$here/suite
tmp=$(mktemp -d "${TMPDIR:-/tmp}/suite-tests.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT

tests=0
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
	local want=$1
	shift
	set +e
	out=$("$suite" "$@" 2>&1)
	rc=$?
	set -e
	[ "$rc" -eq "$want" ] || fail "expected exit $want, got $rc: $* :: $out"
	out_file=$tmp/last-output
	printf '%s\n' "$out" >"$out_file"
}
make_exec() {
	printf '#!/bin/sh\nprintf "%%s\\n" "%s"\n' "$2" >"$1"
	chmod 755 "$1"
}
top_name() {
	printf '%s_%s_linux_%s' "$1" "$2" "$ARCH"
}
refresh_sums() {
	(
		cd "$1" || exit 1
		sha256sum -- *.tar.gz >SHA256SUMS
	)
}

# --- fake release set -------------------------------------------------------

rel=$tmp/rel
build=$tmp/build
mkdir -p "$rel" "$build"

fake_installer=$tmp/fake-install.sh
cat >"$fake_installer" <<'EOF'
#!/bin/sh
# Fake archive installer: copy selected executable archive members to the
# requested bin directory. Logs the invocation when FAKE_INSTALLER_LOG is set.
set -eu
orig="$*"
bin=
prefix=
selected=
while [ $# -gt 0 ]; do
	case $1 in
	--bin-dir) bin=$2; shift 2 ;;
	--prefix) prefix=$2; shift 2 ;;
	--prefix=*) prefix=${1#*=}; shift ;;
	*) selected="$selected $1"; shift ;;
	esac
done
[ -n "$prefix" ] && bin=$prefix/bin
[ -n "$bin" ] || { echo "fake install.sh: no target" >&2; exit 2; }
if [ -n "${FAKE_INSTALLER_LOG:-}" ]; then
	printf '%s :: %s\n' "$PWD" "$orig" >>"$FAKE_INSTALLER_LOG"
fi
mkdir -p "$bin"
for f in ./* ./bin/*; do
	[ -f "$f" ] || continue
	name=${f##*/}
	case $name in install.sh | README.md | LICENSE | SHA256SUMS) continue ;; esac
	[ -x "$f" ] || continue
	if [ -n "$selected" ]; then
		case " $selected " in *" $name "*) ;; *) continue ;; esac
	fi
	install -m 0755 "$f" "$bin/$name"
done
EOF

# The nine tool names and versions come from the manifest the suite ships.
while IFS=$'\t' read -r tool _ key prefix _ _ members _ _ _; do
	[ "$tool" = tool ] && continue
	version=$(pin "$key")
	[ -n "$version" ] || fail "no pin for $key"
	top=$(top_name "$prefix" "$version")
	stage=$build/$top
	mkdir -p "$stage/bin"
	install -m 644 "$fake_installer" "$stage/install.sh"
	printf '%s\n' "# $tool test archive" >"$stage/README.md"
	printf '%s\n' "MIT test fixture" >"$stage/LICENSE"

	case $tool in
	report-plugins)
		IFS=',' read -r -a names <<<"$members"
		place=$stage
		;;
	*)
		names=("$tool")
		if [ -n "$members" ]; then
			IFS=',' read -r -a extra <<<"$members"
			names+=("${extra[@]}")
		fi
		case $tool in
		report | prosecheck) place=$stage ;;
		*) place=$stage/bin ;;
		esac
		;;
	esac

	for name in "${names[@]}"; do
		make_exec "$place/$name" "$tool $name fixture $version"
	done
	# scanparse archives also carry starter extension scripts; the suite's
	# manifest members are empty, so stage-prefix must copy only the core tool.
	if [ "$tool" = scanparse ]; then
		make_exec "$stage/bin/scanparse-filter" "scanparse filter extension $version"
	fi
	if [ "$tool" = knowledgebase ]; then
		make_exec "$stage/bin/knowledgebase-stats" "knowledgebase stats fixture $version"
	fi

	tar -czf "$rel/$top.tar.gz" -C "$build" "$top"
done <"$here/manifest.tsv"
refresh_sums "$rel"

# Expected installed names for a full install (the nine pinned tools).
all_names=(
	report
	report-check report-lint report-plugins-setup report-redact
	report-render-md report-screenshot report-secrets report-spag report-style
	scanparse
	prosecheck
	knowledgebase knowledgebase-stats
	assetlist assetlist-tui
	assetcheck
	report-tui
	sources
)

# --- install all ------------------------------------------------------------

mkdir -p "$tmp/tmpdir"
bin_all=$tmp/bin-all
if ! TMPDIR=$tmp/tmpdir FAKE_INSTALLER_LOG=$tmp/log-all \
	run install --from "$rel" --bin-dir "$bin_all" >"$tmp/out-all" 2>&1; then
	cat "$tmp/out-all" >&2
	fail "install all failed"
fi
[ "$(grep -c '^suite: installed ' "$tmp/out-all")" -eq 9 ] || fail "install all did not report nine tools"
for name in "${all_names[@]}"; do
	[ -x "$bin_all/$name" ] || fail "missing installed $name"
done
[ -f "$bin_all/.suite-state.tsv" ] || fail "missing state file"
[ "$(stat -c %a "$bin_all/.suite-state.tsv")" = 644 ] || fail "state mode is not 0644"
[ "$(wc -l <"$bin_all/.suite-state.tsv")" -eq 10 ] || fail "state file does not have nine rows"
[ -z "$(ls -A "$tmp/tmpdir")" ] || fail "temp directory was not cleaned"
pass "install all from --from writes every selected file and state"

# --- list -------------------------------------------------------------------

out=$(run list --bin-dir "$bin_all")
[ "$(printf '%s\n' "$out" | wc -l)" -eq 9 ] || fail "list did not print nine rows"
if printf '%s\n' "$out" | awk -F'\t' 'NF != 5 || $4 != "up-to-date" { exit 1 }'; then :; else
	fail "list is not five columns of up-to-date rows: $out"
fi
pass "list reports every installed tool up-to-date"

# --- install one ------------------------------------------------------------

bin_one=$tmp/bin-one
run install scanparse --from "$rel" --bin-dir "$bin_one" >"$tmp/out-one" 2>&1 || fail "install scanparse failed"
[ -x "$bin_one/scanparse" ] || fail "scanparse was not installed"
[ ! -e "$bin_one/scanparse-filter" ] || fail "stage-prefix copied an unselected extension"
[ "$(wc -l <"$bin_one/.suite-state.tsv")" -eq 2 ] || fail "single-tool state is wrong"
out=$(run list --bin-dir "$bin_one")
printf '%s\n' "$out" | awk -F'\t' '$1 == "scanparse" && $4 == "up-to-date" { found = 1 } END { exit !found }' ||
	fail "scanparse is not up-to-date"
printf '%s\n' "$out" | awk -F'\t' '$1 == "report" && $4 == "missing" { found = 1 } END { exit !found }' ||
	fail "report should be missing"
pass "install one tool selects only that tool; list shows missing for the rest"

# --- stage-prefix knowledgebase --------------------------------------------

bin_kb=$tmp/bin-kb
FAKE_INSTALLER_LOG=$tmp/log-kb run install knowledgebase --from "$rel" --bin-dir "$bin_kb" >"$tmp/out-kb" 2>&1 ||
	fail "install knowledgebase failed"
[ -x "$bin_kb/knowledgebase" ] || fail "knowledgebase core missing"
[ -x "$bin_kb/knowledgebase-stats" ] || fail "knowledgebase-stats member missing"
grep -q ' :: --prefix ' "$tmp/log-kb" || fail "knowledgebase installer did not get --prefix"
grep -q '^suite: installed knowledgebase ' "$tmp/out-kb" || fail "knowledgebase success line missing"
pass "stage-prefix delegation installs the core tool and selected member"

# --- dry-run writes nothing and lists and dry-run never call curl ----------

shim=$tmp/shim
mkdir -p "$shim"
cat >"$shim/curl" <<'EOF'
#!/bin/sh
printf 'curl called: %s\n' "$*" >>"${CURL_LOG:?}"
exit 99
EOF
chmod 755 "$shim/curl"
curl_log=$tmp/curl.log
bin_dry=$tmp/bin-dry
CURL_LOG=$curl_log PATH="$shim:$PATH" run install --from "$rel" --bin-dir "$bin_dry" --dry-run >"$tmp/out-dry" 2>&1 ||
	fail "dry-run failed"
[ ! -e "$bin_dry" ] || fail "dry-run created the bin directory"
grep -q 'dry-run report 0.3.0 report_0.3.0' "$tmp/out-dry" || fail "dry-run did not print the report plan"
grep -q -- '--bin-dir ' "$tmp/out-dry" || fail "dry-run did not print the installer invocation"
[ ! -e "$curl_log" ] || fail "dry-run called curl"
bin_dry_remote=$tmp/bin-dry-remote
CURL_LOG=$curl_log PATH="$shim:$PATH" run install --bin-dir "$bin_dry_remote" --dry-run >/dev/null 2>&1 ||
	fail "remote dry-run failed"
[ ! -e "$bin_dry_remote" ] || fail "remote dry-run created the bin directory"
CURL_LOG=$curl_log PATH="$shim:$PATH" run list --bin-dir "$bin_all" >/dev/null 2>&1 ||
	fail "list failed with a network-blocking curl"
[ ! -e "$curl_log" ] || fail "list or dry-run called curl"
pass "dry-run writes nothing and list/dry-run make no network call"

# --- failure cases ----------------------------------------------------------

rel_bad=$tmp/rel-badsum
cp -a "$rel" "$rel_bad"
printf 'x' >>"$rel_bad/report_0.3.0_linux_${ARCH}.tar.gz"
expect_fail 1 install report --from "$rel_bad" --bin-dir "$tmp/bin-badsum"
grep -q 'checksum' "$out_file" || fail "checksum mismatch did not name the checksum stage"

rel_nosum=$tmp/rel-nosum
cp -a "$rel" "$rel_nosum"
rm "$rel_nosum/SHA256SUMS"
expect_fail 1 install report --from "$rel_nosum" --bin-dir "$tmp/bin-nosum"
grep -q 'missing SHA256SUMS' "$out_file" || fail "missing SHA256SUMS was not a download failure"

rel_noarchive=$tmp/rel-noarchive
cp -a "$rel" "$rel_noarchive"
rm "$rel_noarchive/report_0.3.0_linux_${ARCH}.tar.gz"
expect_fail 1 install report --from "$rel_noarchive" --bin-dir "$tmp/bin-noarchive"
grep -q 'missing archive' "$out_file" || fail "missing archive was not reported"
pass "checksum mismatch, missing SHA256SUMS and missing archive fail cleanly"

rel_unsafe=$tmp/rel-unsafe
cp -a "$rel" "$rel_unsafe"
rm "$rel_unsafe/report_0.3.0_linux_${ARCH}.tar.gz"
evil=$tmp/evil
top=$(top_name report 0.3.0)
mkdir -p "$evil/$top"
install -m 644 "$fake_installer" "$evil/$top/install.sh"
printf 'evil\n' >"$evil/$top/evil"
( cd "$evil" && tar --transform='s|.*|../evil|' -czf "$rel_unsafe/report_0.3.0_linux_${ARCH}.tar.gz" "$top/evil" )
refresh_sums "$rel_unsafe"
expect_fail 3 install report --from "$rel_unsafe" --bin-dir "$tmp/bin-unsafe"
grep -q 'security' "$out_file" || fail "unsafe tar member did not fail at the security stage"

rel_link=$tmp/rel-link
cp -a "$rel" "$rel_link"
rm "$rel_link/report_0.3.0_linux_${ARCH}.tar.gz"
mkdir -p "$evil/link/$top"
install -m 644 "$fake_installer" "$evil/link/$top/install.sh"
ln -s /etc/passwd "$evil/link/$top/link"
( cd "$evil/link" && tar -czf "$rel_link/report_0.3.0_linux_${ARCH}.tar.gz" "$top" )
refresh_sums "$rel_link"
expect_fail 3 install report --from "$rel_link" --bin-dir "$tmp/bin-link"
grep -q 'security' "$out_file" || fail "symlink tar member did not fail at the security stage"
pass "unsafe tar paths and symlink members are refused"

rel_top=$tmp/rel-top
cp -a "$rel" "$rel_top"
rm "$rel_top/report_0.3.0_linux_${ARCH}.tar.gz"
wrong=$build/report_9.9.9_linux_${ARCH}
rm -rf "$wrong"
mkdir -p "$wrong"
install -m 644 "$fake_installer" "$wrong/install.sh"
make_exec "$wrong/report" "report wrong top"
( cd "$build" && tar -czf "$rel_top/report_0.3.0_linux_${ARCH}.tar.gz" "report_9.9.9_linux_${ARCH}" )
refresh_sums "$rel_top"
expect_fail 3 install report --from "$rel_top" --bin-dir "$tmp/bin-top"
grep -q 'security' "$out_file" || fail "top-level mismatch did not fail at the security stage"
pass "archive top-level/version mismatch is refused"

# A manifest pin that has no archive in --from is a data failure, not adoption.
bad_repo=$tmp/bad-repo
mkdir -p "$bad_repo"
cp "$suite" "$here/versions.env" "$here/manifest.tsv" "$bad_repo/"
sed -i 's/^REPORT_VERSION=.*/REPORT_VERSION=9.9.9/' "$bad_repo/versions.env"
chmod 755 "$bad_repo/suite"
set +e
"$bad_repo/suite" install report --from "$rel" --bin-dir "$tmp/bin-version" >"$tmp/version.out" 2>&1
rc=$?
set -e
[ "$rc" -eq 1 ] || fail "a manifest version with no archive exited $rc"
grep -q 'missing archive' "$tmp/version.out" || fail "a manifest version with no archive was not refused"
pass "a --from archive whose version differs from the pin is refused"

# --- optional manifest checksum pins --------------------------------------

report_sha=$(sha256sum -- "$rel/report_0.3.0_linux_${ARCH}.tar.gz" | awk '{print $1}')
pin_repo=$tmp/pin-repo
mkdir -p "$pin_repo"
cp "$suite" "$here/versions.env" "$here/manifest.tsv" "$pin_repo/"
awk -F'\t' -v OFS='\t' -v sha="$report_sha" '$1 == "report" { $9 = sha } { print }' \
	"$here/manifest.tsv" >"$pin_repo/manifest.tsv"
chmod 755 "$pin_repo/suite"
"$pin_repo/suite" install report --from "$rel" --bin-dir "$tmp/bin-pin" >/dev/null 2>&1 ||
	fail "a matching manifest checksum pin was rejected"
[ -x "$tmp/bin-pin/report" ] || fail "pinned install did not install report"

bad_pin=$tmp/bad-pin-repo
mkdir -p "$bad_pin"
cp "$suite" "$here/versions.env" "$here/manifest.tsv" "$bad_pin/"
awk -F'\t' -v OFS='\t' -v sha="$(printf '0%.0s' {1..64})" '$1 == "report" { $9 = sha } { print }' \
	"$here/manifest.tsv" >"$bad_pin/manifest.tsv"
chmod 755 "$bad_pin/suite"
set +e
"$bad_pin/suite" install report --from "$rel" --bin-dir "$tmp/bin-badpin" >"$tmp/badpin.out" 2>&1
rc=$?
set -e
[ "$rc" -eq 1 ] || fail "a disagreeing manifest checksum pin exited $rc"
grep -q 'checksum' "$tmp/badpin.out" || fail "a disagreeing pin did not name the checksum stage"
pass "optional manifest checksum pins are enforced on match and mismatch"

# --- bin-dir delegation and selection -------------------------------------

bin_args=$tmp/bin-args
FAKE_INSTALLER_LOG=$tmp/log-args run install report report-plugins assetlist --from "$rel" --bin-dir "$bin_args" \
	>"$tmp/out-args" 2>&1 || fail "install with delegation failed"
grep -q " :: --bin-dir $bin_args$" "$tmp/log-args" || fail "report installer did not get the absolute --bin-dir"
grep -q 'report-check report-lint' "$tmp/log-args" || fail "report-plugins members were not passed positionally"
grep -q 'assetlist assetlist-tui' "$tmp/log-args" || fail "assetlist members were not passed positionally"
pass "bin-dir installers are delegated to with --bin-dir and members"

# --- prefix, relative target and mutexes ----------------------------------

run install report --prefix "$tmp/prefix" --from "$rel" >/dev/null 2>&1 || fail "--prefix install failed"
[ -x "$tmp/prefix/bin/report" ] || fail "--prefix did not install below DIR/bin"

(
	cd "$tmp" || exit 1
	"$suite" install report --from "$rel" --bin-dir rel-bin >/dev/null 2>&1
) || fail "relative --bin-dir install failed"
[ -x "$tmp/rel-bin/report" ] || fail "relative --bin-dir resolved from the wrong directory"

expect_fail 2 install --bin-dir "$tmp/x" --prefix "$tmp/y" --from "$rel"
expect_fail 2 install --from "$rel" --base-url https://example.test
expect_fail 3 install report --dry-run --bin-dir "$tmp/x" --base-url http://example.test
expect_fail 2 install nope --from "$rel" --bin-dir "$tmp/x"
expect_fail 2 install report report --from "$rel" --bin-dir "$tmp/x"
expect_fail 2 install --bogus --from "$rel"
pass "prefix, relative targets and option/tool validation behave"

# --- force and skip --------------------------------------------------------

rel_force=$tmp/rel-force
cp -a "$rel" "$rel_force"
rm "$rel_force/report_0.3.0_linux_${ARCH}.tar.gz"
make_exec "$build/report_0.3.0_linux_${ARCH}/report" "report v2 fixture 0.3.0"
( cd "$build" && tar -czf "$rel_force/report_0.3.0_linux_${ARCH}.tar.gz" "report_0.3.0_linux_${ARCH}" )
refresh_sums "$rel_force"

bin_force=$tmp/bin-force
run install report --from "$rel" --bin-dir "$bin_force" >/dev/null 2>&1 || fail "force baseline install failed"
grep -q 'report report fixture' "$bin_force/report" || fail "baseline fixture content is wrong"
out=$(run install report --from "$rel_force" --bin-dir "$bin_force")
grep -q 'up-to-date' <<<"$out" || fail "a current install was not skipped"
grep -q 'report report fixture' "$bin_force/report" || fail "skip rewrote the installed file"
out=$(run install report --force --from "$rel_force" --bin-dir "$bin_force")
grep -q 'installed' <<<"$out" || fail "--force did not reinstall"
grep -q 'report v2' "$bin_force/report" || fail "--force did not replace the file"
pass "current installs skip unless --force"

# --- damaged and outdated state -------------------------------------------

bin_dmg=$tmp/bin-dmg
run install report --from "$rel" --bin-dir "$bin_dmg" >/dev/null 2>&1 || fail "damaged baseline install failed"
rm "$bin_dmg/report"
out=$(run list --bin-dir "$bin_dmg")
printf '%s\n' "$out" | awk -F'\t' '$1 == "report" && $4 == "damaged" { found = 1 } END { exit !found }' ||
	fail "a removed installed file was not reported damaged"
run install report --from "$rel" --bin-dir "$bin_dmg" >/dev/null 2>&1 || fail "repair install failed"
sed -i 's/^report\t0.3.0\t/report\t9.9.9\t/' "$bin_dmg/.suite-state.tsv"
out=$(run list --bin-dir "$bin_dmg")
printf '%s\n' "$out" | awk -F'\t' '$1 == "report" && $4 == "outdated" { found = 1 } END { exit !found }' ||
	fail "a differing state version was not reported outdated"
pass "list reports damaged and outdated state"

# --- read-only list with nothing installed and a symlinked --from --------

out=$(run list --bin-dir "$tmp/empty-bin")
[ "$(printf '%s\n' "$out" | wc -l)" -eq 9 ] || fail "empty list did not print nine rows"
printf '%s\n' "$out" | awk -F'\t' '$4 != "missing" { exit 1 }' || fail "empty list did not report missing"
ln -s "$rel" "$tmp/rel-symlink"
expect_fail 3 install report --from "$tmp/rel-symlink" --bin-dir "$tmp/bin-symlink"
grep -q 'security' "$out_file" || fail "a symlinked --from directory was not refused"
pass "read-only list works with nothing installed; symlinked --from is refused"

# --- version, help and manifest validation --------------------------------

out=$(run --version)
[ "$out" = "suite $(pin SUITE_VERSION)" ] || fail "--version printed: $out"
out=$(run --help)
grep -q '^Usage:' <<<"$out" || fail "--help has no usage text"

bad_manifest=$tmp/bad-manifest
mkdir -p "$bad_manifest"
cp "$suite" "$here/versions.env" "$here/manifest.tsv" "$bad_manifest/"
sed -i 's/\tbin-dir\t/\tnonsense\t/' "$bad_manifest/manifest.tsv"
chmod 755 "$bad_manifest/suite"
set +e
"$bad_manifest/suite" install --from "$rel" --bin-dir "$tmp/x" >"$tmp/bad-manifest.out" 2>&1
rc=$?
set -e
[ "$rc" -eq 2 ] || fail "invalid install_mode exited $rc"
grep -q 'manifest' "$tmp/bad-manifest.out" || fail "invalid install_mode did not name the manifest stage"
pass "--version, --help and manifest validation work"

printf '%d suite tests passed\n' "$tests"
