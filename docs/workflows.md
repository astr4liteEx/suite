# Example workflows

These pages show the nine public commands working together on small, invented
projects. They are learning material, not a second reference: each tool's own
documentation and `chainkit/docs/workflow.md` remain the deep specification.

Every example uses:

- invented hosts and addresses from the documentation ranges (`192.0.2.0/24`,
  `198.51.100.0/24`, `203.0.113.0/24`, `2001:db8::/32`) and `example.test`
  names;
- invented products and prose;
- local files under a scratch directory;
- released commands only, with no private adapters and no client material.

The examples do not run a real scan, contact a source, or need a network. The
`sources` page replays a checked-in pack fixture; `prosecheck` needs its
pinned backends installed before it can run a check, and says so where that
matters. A page that uses a command not installed yet names the missing tool
instead of pretending it ran.

## The workflows

| Workflow | Starts with | Ends with |
| --- | --- | --- |
| [First report and TUI](workflows/first-report.md) | `report new` | a validated report, a Markdown render and the TUI |
| [Scan to assets to report](workflows/scan-to-report.md) | an invented nmap XML file | an inventory, assessments and a report finding |
| [Knowledge and sources](workflows/knowledge-sources.md) | a typed knowledge base | matched findings and a source-backed query answer |
| [Writing checks and plugins](workflows/write-checks-plugins.md) | a house-style rule | a prosecheck style and a report filter plugin |

## Conventions

Set up a scratch directory and a bin directory once:

```sh
export PATH="${PREFIX:-$HOME/.local}/bin:$PATH"
suite=$PWD          # the suite checkout, before changing directory
work=$(mktemp -d)
cd "$work"
```

The fixture files live under `docs/workflows/fixtures/` in the suite checkout.
Copy them into the scratch directory when a page says so; do not edit them in
place. Delete the scratch directory when you are done. A report folder and an
`assetlist.jsonl` are project data: keep them out of a public repository and
never commit a real scan, inventory or report.

If a tool is not installed, run `./suite install` from the suite checkout (or
the archive installer for that tool) and check `suite list`. The pages use the
following command surfaces; the linked tool documentation is the authority for
flags, records and exit codes.

| Tool | Documentation |
| --- | --- |
| `report` | [report README](https://github.com/astr4liteEx/report/blob/main/README.md) and [report format](https://github.com/astr4liteEx/report/blob/main/docs/report-format.md) |
| `report-tui` | [report-tui README](https://github.com/astr4liteEx/report-tui/blob/main/README.md) and [configuration](https://github.com/astr4liteEx/report-tui/blob/main/docs/config.md) |
| `report-plugins` | [report-plugins README](https://github.com/astr4liteEx/report-plugins/blob/main/README.md) |
| `scanparse` | [scanparse README](https://github.com/astr4liteEx/scanparse/blob/main/README.md) and [scanner packs](https://github.com/astr4liteEx/scanparse/blob/main/docs/scanners.md) |
| `assetlist` | [assetlist README](https://github.com/astr4liteEx/assetlist/blob/main/README.md), [import](https://github.com/astr4liteEx/assetlist/blob/main/docs/import.md) and [summary](https://github.com/astr4liteEx/assetlist/blob/main/docs/summary.md) |
| `assetcheck` | [assetcheck README](https://github.com/astr4liteEx/assetcheck/blob/main/README.md) and [commands](https://github.com/astr4liteEx/assetcheck/blob/main/docs/commands.md) |
| `knowledgebase` | [knowledgebase README](https://github.com/astr4liteEx/knowledgebase/blob/main/README.md), [type authoring](https://github.com/astr4liteEx/knowledgebase/blob/main/docs/type-authoring.md) and [pipeline](https://github.com/astr4liteEx/knowledgebase/blob/main/docs/pipeline.md) |
| `sources` | [sources README](https://github.com/astr4liteEx/sources/blob/main/README.md), [packs](https://github.com/astr4liteEx/sources/blob/main/docs/packs.md), [fetching](https://github.com/astr4liteEx/sources/blob/main/docs/fetching.md) and [query](https://github.com/astr4liteEx/sources/blob/main/docs/query.md) |
| `prosecheck` | [prosecheck README](https://github.com/astr4liteEx/prosecheck/blob/main/README.md) |
| `chainkit` | [chainkit workflow](https://github.com/astr4liteEx/chainkit/blob/main/docs/workflow.md) (library; not installed by `suite`) |

## The deep end-to-end reference

[chainkit's workflow](https://github.com/astr4liteEx/chainkit/blob/main/docs/workflow.md)
is the long version: one project from an agreed scope and scan to a validated
report whose tables refresh without touching hand-written text, with the
record rules, conventions and offline chain test behind it. These pages are
the shorter on-ramp to the same commands.

## Fixtures

`docs/workflows/fixtures/` holds the invented inputs:

| Path | Used by |
| --- | --- |
| `scan.nmap.xml` | scan-to-report |
| `knowledgebase/http-header.yaml`, `report-finding.jsonl`, `results.jsonl` | knowledge-sources |
| `sources/acme-lifecycle/` (pack and fixture files), `facts-bundle.jsonl`, `query.jsonl` | knowledge-sources |
| `prosecheck/Acme/AcmeTerms.yml`, `prosecheck/notes.md` | write-checks-plugins |
| `plugins/report-mark-example`, `plugins/finding.jsonl` | write-checks-plugins |

`scripts/check.sh` validates every relative documentation link, parses the
JSON and JSON Lines fixtures, checks the bundle header counts and XML root,
and runs the example report plugin against its fixture. It does not run a
missing tool or contact a network.
