# Scan to assets to report

Read an invented nmap XML export, import it as an inventory, assess and verify
the components, then write a report finding. The scan is a hand-written file;
no scanner, network or real target is involved.

## Read the scan

```sh
: "${suite:?run from the suite checkout or set suite to its path}"
fixtures=$suite/docs/workflows/fixtures
work=$(mktemp -d)
cd "$work"
cp "$fixtures/scan.nmap.xml" .
```

Pin the scanner rather than relying on detection, so the example stays
explicit:

```sh
scanparse assets --scanner nmap scan.nmap.xml
scanparse results --scanner nmap scan.nmap.xml
```

`assets` emits one `host`, its OS `component` and the open 443 `service`.
`results` emits one `observation` for the invented NSE script. `--scanner nmap`
is optional for this file (the `nmaprun` root is detected), but it documents
which parser is used. `scanparse` never writes findings or an inventory.

The scanner-pack surface is local and offline:

```sh
scanparse scanners list
scanparse scanners validate ./acme/pack.yaml
scanparse scanners install ./acme/pack.yaml --trust local --enable
scanparse results --scanner acme acme-export.xml
scanparse scanners remove acme
```

The paths above are placeholders for an invented pack you author, not files in
this workflow. A pack is data, or a trusted executable adapter bounded but not
sandboxed; install and enable only code you trust. `--scanner` on a JSON Lines
record stream is a usage error. See
[scanparse's scanner documentation](https://github.com/astr4liteEx/scanparse/blob/main/docs/scanners.md).

## Import the inventory

```sh
assetlist --file assetlist.jsonl init
{ scanparse assets --scanner nmap scan.nmap.xml
  scanparse results --scanner nmap scan.nmap.xml
} | assetlist --file assetlist.jsonl import --scan scan.nmap.xml
assetlist --file assetlist.jsonl component get --todo
```

Naming the same `--scan` joins the asset stage and the results stage as one
scan. Import appends sightings and creates the asset and components; the OS
component starts unverified. Add one hand-made software component so the example
also exercises a software row:

```sh
assetlist --file assetlist.jsonl component add --type software --asset A-001 \
  --product nginx --version 1.24.0 --cpe cpe:/a:nginx:nginx
```

A hand-added component is verified by default. A scan-created one is not.
`component get` prints the component view and then its related observations,
so select the component records before collecting IDs:

```sh
ids=$(assetlist --file assetlist.jsonl component get |
  jq -r 'select(.kind == "inventory-component" and .verification.state == "unverified") | .id')
assetlist --file assetlist.jsonl component verify $ids --note "checked the invented OS page"
```

The import rules, matching and coverage flags are in
[assetlist's import documentation](https://github.com/astr4liteEx/assetlist/blob/main/docs/import.md).

## Assess and summarise

```sh
assetlist --file assetlist.jsonl component get |
  assetcheck check --at 2026-12-11T12:00:00Z |
  assetlist --file assetlist.jsonl import
assetlist --file assetlist.jsonl component get |
  assetcheck check --at 2026-12-11T12:00:00Z |
  assetlist --file assetlist.jsonl import
assetlist --file assetlist.jsonl summary
```

`assetcheck check` is a filter: it replaces each component with one
`assetcycle-assessment`, passes other records through, and calls no source
because `--sources` and `--vulnx` are absent. `--at` fixes the evaluation time.
The second check is deliberate: verification is a decision, not evidence, so
the assessment is stable and the second import adds no duplicate.

`summary` prints one `inventory-summary` row per verified product and version.
Here the CVEs say `not checked` and the EoL date is empty, because no
lifecycle or vulnerability source was asked. See
[assetcheck's command documentation](https://github.com/astr4liteEx/assetcheck/blob/main/docs/commands.md)
and [assetlist's summary documentation](https://github.com/astr4liteEx/assetlist/blob/main/docs/summary.md).

## Write the finding

```sh
report new report
report scope add --report report --host 192.0.2.10 --port 443 --protocol tcp
report finding add --report report \
  --title "Outdated software on web01" --severity medium --target S-001
printf 'The summary marks nginx 1.24.0 for review; the support answer is unknown.\n' |
  report finding set --report report F-001 sections.description
printf 'Confirm the supported release with the owner, then upgrade.\n' |
  report finding set --report report F-001 sections.remediation
printf 'See the assetlist summary record for nginx 1.24.0.\n' |
  report finding set --report report F-001 sections.poc
report validate --report report
```

The report owns the finding and scope; the inventory and its `assetlist.jsonl`
remain project data. `report finding add` refuses a target without a scope ID,
which is why the scope row is added first.

To emit the six-column table finding from the verified summary instead, add the
four seeded `report-finding` entries described in
[knowledgebase's pipeline guide](https://github.com/astr4liteEx/knowledgebase/blob/main/docs/pipeline.md),
then run:

```sh
assetlist --file assetlist.jsonl summary |
  knowledgebase match --type report-finding --emit table-rows --require-all |
  report finding table |
  report scope match --report report |
  report finding add --report report
```

Without those entries, `--require-all` exits 1 and the report is left
unchanged. `report finding table` writes the **Outdated and unsupported**
section and its targets; a later refresh can replace that section alone. The
maintenance workflow for those rows is in
[knowledgebase's pipeline guide](https://github.com/astr4liteEx/knowledgebase/blob/main/docs/pipeline.md).

## Clean up

```sh
cd "$work"
rm -rf scan.nmap.xml assetlist.jsonl report
```

The [workflow index](../workflows.md) links every tool's reference. The long
version of this chain is
[chainkit's workflow](https://github.com/astr4liteEx/chainkit/blob/main/docs/workflow.md).
