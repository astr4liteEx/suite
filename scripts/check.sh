#!/bin/sh
# check.sh is the repository gate: required files, docs links, ShellCheck and
# the offline test suite. It uses no network.
set -eu
cd "$(dirname "$0")/.." || exit 1

fail() {
	printf 'FAIL: %s\n' "$*" >&2
	exit 1
}

echo "== required files"
for file in LICENSE README.md AGENTS.md versions.env manifest.tsv suite \
	install.sh scripts/release.sh tests/run.sh tests/e2e-release.sh \
	tests/release.sh scripts/check.sh scripts/check-workflows.py \
	docs/release.md docs/workflows.md docs/workflows/first-report.md \
	docs/workflows/scan-to-report.md docs/workflows/knowledge-sources.md \
	docs/workflows/write-checks-plugins.md \
	.github/workflows/ci.yml .github/workflows/release.yml; do
	[ -s "$file" ] || fail "missing or empty $file"
done
[ -x suite ] || fail "suite is not executable"
[ -x install.sh ] || fail "install.sh is not executable"
[ -x scripts/release.sh ] || fail "scripts/release.sh is not executable"

echo "== documentation links"
PYTHONDONTWRITEBYTECODE=1 python3 -I - <<'PY'
import pathlib
import re
import sys

root = pathlib.Path(".").resolve()
pages = sorted(path for path in root.rglob("*.md") if ".git" not in path.parts)
problems = []
for path in pages:
    for target in re.findall(r"\]\(([^)]+)\)", path.read_text(encoding="utf-8")):
        target = target.split("#", 1)[0].strip()
        if not target or "://" in target or target.startswith(("mailto:", "#")):
            continue
        if target.startswith("<") and target.endswith(">"):
            target = target[1:-1]
        resolved = (path.parent / target).resolve()
        try:
            resolved.relative_to(root)
        except ValueError:
            # A link to ../AGENTS.md exists in the main checkout, not in the
            # repository itself; it is deliberately outside this gate.
            continue
        if not resolved.exists():
            problems.append(f"{path.relative_to(root)}: missing link target {target}")
if problems:
    print("\n".join(problems), file=sys.stderr)
    sys.exit(1)
PY

echo "== workflow docs and fixtures"
PYTHONDONTWRITEBYTECODE=1 python3 -I scripts/check-workflows.py

if command -v shellcheck >/dev/null 2>&1; then
	echo "== shellcheck"
	shellcheck suite install.sh scripts/release.sh tests/run.sh \
		tests/e2e-release.sh tests/release.sh scripts/check.sh
else
	echo "== shellcheck (not installed, skipped)"
fi

echo "== tests"
bash tests/run.sh

echo "== end-to-end release tests"
bash tests/e2e-release.sh

echo "== suite release path"
bash tests/release.sh

echo "all checks passed"
