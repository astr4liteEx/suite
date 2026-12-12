#!/bin/sh
# install.sh: install the suite command from an extracted release archive.
#
# The archive keeps suite, versions.env and manifest.tsv beside this script.
# The installed command goes to <bin>/suite and its data to <bin>/.suite, so a
# shared bin directory needs no second prefix. No sudo, no PATH edit and no
# network access.
set -eu

script_dir=$(cd "$(dirname "$0")" && pwd -P)
bin_dir=
prefix_dir=
show_help=0

usage() {
	cat <<'EOF'
Usage: install.sh [--bin-dir DIR | --prefix DIR] [--help]

Install the suite command from this release archive. Commands go to DIR for
--bin-dir, or to DIR/bin for --prefix. The default is
${PREFIX:-$HOME/.local}/bin. The pinned versions.env and manifest.tsv are
stored in <bin>/.suite beside the installed command.

No sudo, no PATH edit, no network access.
EOF
}

die() {
	printf 'install.sh: %s\n' "$*" >&2
	exit 1
}

while [ "$#" -gt 0 ]; do
	case $1 in
	--bin-dir)
		[ "$#" -ge 2 ] || die "missing value for --bin-dir"
		bin_dir=$2
		shift 2
		;;
	--prefix)
		[ "$#" -ge 2 ] || die "missing value for --prefix"
		prefix_dir=$2
		shift 2
		;;
	--bin-dir=*)
		bin_dir=${1#*=}
		[ -n "$bin_dir" ] || die "missing value for --bin-dir"
		shift
		;;
	--prefix=*)
		prefix_dir=${1#*=}
		[ -n "$prefix_dir" ] || die "missing value for --prefix"
		shift
		;;
	--help | -h)
		show_help=1
		shift
		;;
	*) die "unknown option: $1" ;;
	esac
done

if [ "$show_help" = 1 ]; then
	usage
	exit 0
fi
if [ -n "$bin_dir" ] && [ -n "$prefix_dir" ]; then
	die "--bin-dir and --prefix are mutually exclusive"
fi
if [ -n "$bin_dir" ]; then
	target=$bin_dir
elif [ -n "$prefix_dir" ]; then
	target=$prefix_dir/bin
else
	target=${PREFIX:-"$HOME/.local"}/bin
fi
[ -n "$target" ] || die "empty install directory"
[ "$target" != / ] || die "refusing to install into /"

for file in suite versions.env manifest.tsv; do
	[ -f "$script_dir/$file" ] || die "archive is missing $file"
done

mkdir -p "$target" || die "cannot create $target"
[ -d "$target" ] || die "not a directory: $target"
[ -w "$target" ] || die "not writable: $target"
mkdir -p "$target/.suite" || die "cannot create $target/.suite"

tmp_suite=$target/.suite/suite.tmp.$$
tmp_versions=$target/.suite/versions.env.tmp.$$
tmp_manifest=$target/.suite/manifest.tsv.tmp.$$
cleanup() {
	rm -f -- "$tmp_suite" "$tmp_versions" "$tmp_manifest"
}
trap cleanup EXIT HUP INT TERM

install -m 0755 "$script_dir/suite" "$tmp_suite" || die "cannot install suite"
install -m 0644 "$script_dir/versions.env" "$tmp_versions" || die "cannot install versions.env"
install -m 0644 "$script_dir/manifest.tsv" "$tmp_manifest" || die "cannot install manifest.tsv"
mv -f -- "$tmp_suite" "$target/suite" || die "cannot replace $target/suite"
mv -f -- "$tmp_versions" "$target/.suite/versions.env" || die "cannot replace $target/.suite/versions.env"
mv -f -- "$tmp_manifest" "$target/.suite/manifest.tsv" || die "cannot replace $target/.suite/manifest.tsv"

printf 'installed suite in %s\n' "$target"
case ":$PATH:" in
*":$target:"*) ;;
*) printf 'note: %s is not on PATH (add it yourself; this installer never edits PATH)\n' "$target" ;;
esac
