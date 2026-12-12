# Writing checks and plugins

Add one house-style rule to `prosecheck`, then write one small `report` filter
plugin. The examples are invented and run offline; the backend download and the
plugin's trust warning are named rather than hidden.

## One prosecheck check: a house-style rule

`prosecheck`'s four checks are pinned backends: `lint` (rumdl), `spell`
(Harper), `style` (Vale) and `secrets` (betterleaks). A team rule is a Vale
style folder that `prosecheck style` runs beside the shipped `report` style.

```sh
: "${suite:?run from the suite checkout or set suite to its path}"
fixtures=$suite/docs/workflows/fixtures
config=${XDG_CONFIG_HOME:-$HOME/.config}
mkdir -p "$config/prosecheck/styles/Acme"
cp "$fixtures/prosecheck/Acme/AcmeTerms.yml" \
  "$config/prosecheck/styles/Acme/AcmeTerms.yml"
```

The fixture replaces `customer`/`customers` with `client`/`clients` as a
warning. Point `prosecheck` at it:

```sh
prosecheck style --style report --style Acme "$fixtures/prosecheck/notes.md"
```

`--style` replaces the list of styles, so naming both keeps the shipped report
style and adds `Acme`. The problem's rule is `style/AcmeTerms`. Run the other
checks on the same file with `prosecheck all`, `prosecheck lint`,
`prosecheck spell` or `prosecheck secrets`; `prosecheck redact` masks secrets
instead of reporting them:

```sh
prosecheck all "$fixtures/prosecheck/notes.md"
prosecheck lint --diff "$fixtures/prosecheck/notes.md"
prosecheck redact --term Acme < "$fixtures/prosecheck/notes.md"
```

The style check needs the pinned Vale backend. This workflow never downloads
it. If `prosecheck style` exits 3 with a missing backend, run
`prosecheck setup` once (prosecheck's only network step) or point
`PROSECHECK_BACKENDS` at an installed pinned set; `prosecheck version --json`
shows what was found. The command and settings reference is
[prosecheck's README](https://github.com/astr4liteEx/prosecheck/blob/main/README.md).
A knowledgebase command check can also run `prosecheck` over staged entries;
see [knowledgebase checks](https://github.com/astr4liteEx/knowledgebase/blob/main/docs/checks.md).

## One report plugin: mark a finding

A report plugin is trusted code that runs as `report <command>` and also on its
own. The fixture is a Python filter with no report-folder parsing: it reads
JSON Lines, adds one `x-mark-example` string to each `finding` record and passes
every other record through. Copy it onto `PATH`:

```sh
mkdir -p "$work/bin"
install -m 0755 "$fixtures/plugins/report-mark-example" \
  "$work/bin/report-mark-example"
export PATH="$work/bin:$PATH"
report-mark-example --describe | jq .
report help mark-example
```

`--describe` is a single bounded JSON line with `summary`, `usage`, `input`,
`output`, `roles`, `requires` and the `x-mark-example` schema. `report help`
lists the plugin as an extension; `report <command>` runs it. The warning is
real: a plugin is not sandboxed, so install and run only code you trust. See
[report's plugin guide](https://github.com/astr4liteEx/report/blob/main/docs/plugin-guide.md)
and [plugin protocol](https://github.com/astr4liteEx/report/blob/main/docs/plugin-protocol.md).

Use the checked-in finding record, or take one from a report:

```sh
report mark-example < "$fixtures/plugins/finding.jsonl" > marked.jsonl
report new marked-report
report scope add --report marked-report --host 192.0.2.10
report finding add --report marked-report < marked.jsonl
report validate --report marked-report
```

The finding record carries `x-mark-example: "invented"` after the filter.
`report finding add` keeps the unknown frontmatter key, and `report validate`
checks it against the plugin's declared schema while the plugin is on `PATH`.
A real checker would read findings through
`report finding get --json --lines` and emit `problem` records with its own rule
names; it would not parse `report.yaml`, `scope.csv` or a finding file itself.

Filter rules: a non-finding record comes out byte-identical, an unknown member
survives a changed record, and a malformed line gives one stderr line with its
line number and exit 1 while the other records still come out. The fixture does
all three; `scripts/check.sh` runs it against `fixtures/plugins/finding.jsonl`.

## The released report-plugins surface

The stock plugins are separate commands installed by `report-plugins`:

| Command | Role |
| --- | --- |
| `report lint`, `report spag`, `report style`, `report secrets` | Checkers that emit `problem` records |
| `report check` | `report validate` plus the stock checkers, one exit code |
| `report redact` | Filter that masks secrets, client terms and hosts |
| `report screenshot` | Sink that adds an image from a file or the clipboard |
| `report render-md` | Renderer for an assembled report |
| `report plugins-setup` | Downloads pinned backends and installs report-tui chains |

```sh
report lint
report check
report screenshot F-001 --caption "Invented login bypass" --clipboard
report assemble | report render-md --out ../share --client "Acme Example"
report assemble | report redact --hosts | report render-md --out ../share-redacted
```

`report check` requires its four checkers, and the checkers require the
prosecheck backends; a missing one exits 3 or stops the gate rather than
silently skipping. `report plugins-setup` is the download step; this workflow
does not run it. Each command's flags, settings, rule names and exit codes are
in the [report-plugins README](https://github.com/astr4liteEx/report-plugins/blob/main/README.md).

## Clean up

```sh
rm -rf "$work/bin" "$work/marked-report" "$work/marked.jsonl"
rm -f "$config/prosecheck/styles/Acme/AcmeTerms.yml"
rmdir "$config/prosecheck/styles/Acme" 2>/dev/null || true
cd /
rm -rf "$work"
```

`$work` comes from the [workflow index](../workflows.md). The long
end-to-end reference is
[chainkit's workflow](https://github.com/astr4liteEx/chainkit/blob/main/docs/workflow.md).
