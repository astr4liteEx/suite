# First report and TUI

Make a small report, check it, render it and open it in the terminal interface.
Use invented data only: one documentation address and a made-up finding.

## Install the tools

```sh
export PATH="${PREFIX:-$HOME/.local}/bin:$PATH"
./suite install report report-plugins report-tui
report version
report-tui --describe
```

`report version --json` prints the record schema versions and the report
format. `report-tui --describe` is the plugin description; `report-tui
--version` prints the build identity. The `report` and `report-tui` pages
linked from the [workflow index](../workflows.md) cover their commands.

## Create the report

```sh
work=$(mktemp -d)
cd "$work"
report new acme-external
cd acme-external
```

`report new` writes `report.yaml`, an empty `scope.csv`, `findings/` and
`pages/`. Add one agreed scope row and one finding:

```sh
report scope add --host 192.0.2.10 --port 443 --protocol tcp
report finding add --title "SQL injection in login" --severity high --target S-001
```

The new finding is `F-001`. Fill its required sections from stdin; the section
path is `sections.<key>`, not the frontmatter key:

```sh
printf 'The login form concatenates the user parameter into a SQL query.\n' |
  report finding set F-001 sections.description
printf 'Use parameterised queries.\n' |
  report finding set F-001 sections.remediation
printf 'Send a quote in the user field and observe the database error.\n' |
  report finding set F-001 sections.poc
```

Add a report-level page, then check the whole folder:

```sh
report page add --title "Executive summary"
printf 'This is an invented example report for the suite workflow.\n' |
  report page set P-001 body
report validate
report finding get F-001
```

`report validate` exits 0 with no output when the report is clean; the `get`
command shows the finding as readable text on a terminal, or as a record in a
pipe. `report assemble` prints the report record a renderer reads.

## Render it

```sh
report assemble | report render-md --out ../share --client "Acme Example"
```

`render-md` is a stock plugin from report-plugins. It writes `share/report.md`
with the finding and page. `report assemble` also emits warning `problem`
records for anything it could leave out; a renderer reads every record and
takes the `report` one.

The stock checkers (`report lint`, `report spag`, `report style`,
`report secrets` and `report check`) need the pinned prosecheck backends. Run
`prosecheck setup` once, or point `PROSECHECK_BACKENDS` at an existing set;
without a backend they exit 3 rather than inventing a result. The
[writing checks and plugins](write-checks-plugins.md) workflow explains that
surface.

## Open the TUI

From inside the report:

```sh
report-tui
# or, while report is on PATH:
report tui
```

The TUI discovers the report through `report ls --current`, reads it through
`report validate --records` and changes it through report, a plugin or the
editor. Press `?` for the keys. `REPORT_REPORT_DIR` or `--report` names a
report elsewhere. Configuration lives in
`$XDG_CONFIG_HOME/report-tui/config.yaml`; see
[report-tui's documentation](https://github.com/astr4liteEx/report-tui/blob/main/README.md).

## Clean up

```sh
cd "$work"
rm -rf acme-external share
```

A report folder is project data. Keep it out of a public repository, and do not
put a real client, engagement or evidence file in this example.

The long end-to-end reference is
[chainkit's workflow](https://github.com/astr4liteEx/chainkit/blob/main/docs/workflow.md);
the [workflow index](../workflows.md) lists each tool's own documentation.
