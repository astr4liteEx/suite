# Knowledge and sources

Keep reusable finding text in `knowledgebase`, correlate it with an invented
scanner record, then read a source pack and a dated fact from `sources`. All
data is invented and every command is local.

`knowledgebase` owns KB content. `sources` owns source packs, observations,
facts, matching and provenance. Neither owns the inventory or the report.

## Author a type and an entry

```sh
: "${suite:?run from the suite checkout or set suite to its path}"
fixtures=$suite/docs/workflows/fixtures
work=$(mktemp -d)
cd "$work"
kb=(knowledgebase --data "$work/kb")
"${kb[@]}" type set "$fixtures/knowledgebase/http-header.yaml"
```

The fixture declares three fields and binds the `minimal` check set with
`inherit: false`, so the example stays offline and does not call prosecheck.
A type is data, not code. See
[knowledgebase's type authoring guide](https://github.com/astr4liteEx/knowledgebase/blob/main/docs/type-authoring.md).

```sh
change=$("${kb[@]}" entry add --type http-header \
  --title "Content Security Policy" \
  --field header=content-security-policy \
  --field value="default-src 'self'" \
  --field why="Limits script sources." --wait)
id=$(printf '%s' "$change" | jq -r .id)
"${kb[@]}" change diff "$id"
"${kb[@]}" change apply "$id"
"${kb[@]}" entry get content-security-policy
"${kb[@]}" render --type http-header --format markdown
```

`entry add` stages a change; `change apply` publishes it and writes nothing if
a required check failed. `entry get` and `render` read the local SQLite
database. `--data` keeps the example database in the scratch directory instead
of `$XDG_DATA_HOME/knowledgebase`.

The seeded `report-finding` type is the bridge to report. Its full check set
runs `prosecheck`; this workflow imports one already-published invented entry
instead of asking you to install those backends. The next section uses that
entry.

## Match an invented scanner record

```sh
"${kb[@]}" import "$fixtures/knowledgebase/report-finding.jsonl"
"${kb[@]}" match --key nessus.plugin_id --type report-finding --emit finding \
  --require-all "$fixtures/knowledgebase/results.jsonl"
```

The result is one `finding` record with the entry's title, severity, standing
description and remediation, and one target built from the invented
`nessus-result` host, port and protocol. `--require-all` makes an unknown key
an error, so a missing entry cannot silently drop a finding. The
`report-finding` entry carries the key `nessus.plugin_id=11219`; the scanner
record is otherwise unrelated to any real scan.

Pipe the record through `report scope match` into `report finding add`, as in
the [scan-to-report workflow](scan-to-report.md), after adding a scope row for
`192.0.2.10`. The full matching and table pipeline is in
[knowledgebase's pipeline guide](https://github.com/astr4liteEx/knowledgebase/blob/main/docs/pipeline.md).

## Validate a source pack and replay its fixture

```sh
sources pack validate "$fixtures/sources/acme-lifecycle/pack.yaml"
sources pack describe "$fixtures/sources/acme-lifecycle/pack.yaml" |
  jq '{kind, source_id, content_hash, fixtures}'
sources fetch --pack "$fixtures/sources/acme-lifecycle/pack.yaml" \
  --input product=widgetrouter --fixture widgetrouter |
  jq 'select(.kind == "sources-observation") | {predicate, value}'
```

Validation replays the fixture's request, response and expected observations
from local files, so it is deterministic and offline. The fetch prints the
source release, raw observation, source entity and normalized observations;
`eol_date` is `2027-06-30` and `support_status` is `end_of_life` for the
invented WidgetRouter. The pack's terms URL and homepage are text and are never
fetched. See
[sources packs](https://github.com/astr4liteEx/sources/blob/main/docs/packs.md)
and [fetching](https://github.com/astr4liteEx/sources/blob/main/docs/fetching.md).

A local install records the pack disabled and makes trust a separate decision;
it does not enable the source or contact it:

```sh
sources pack import "$fixtures/sources/acme-lifecycle/pack.yaml" --trust local
sources pack list --source acme-lifecycle
```

## Facts, matching and a query answer

The checked-in bundle is a portable invented store: one source definition and
release, one source entity, one inventory subject, one confirmed match and one
`eol_date` fact. Importing it lets the query run without a fetch, a service or
a clock. Use a separate `--data` directory so it cannot collide with the pack
install above:

```sh
sources --data "$work/sources-query" import \
  "$fixtures/sources/facts-bundle.jsonl"
sources --data "$work/sources-query" facts list --current
sources --data "$work/sources-query" match list --subject subj-inventory-0001
sources --data "$work/sources-query" query --offline \
  < "$fixtures/sources/query.jsonl"
```

The query names `x-subject_id: subj-inventory-0001` and answers
`status: matched` with the stored fact and match. `sources query --offline` is
a pure local filter: it never fetches, prompts or opens a network connection.
`assetcheck check --sources sources` uses exactly this boundary, and its
`--offline` answer is local by construction.

The statuses are distinct: `matched` has current facts, `stale` has facts past
their refresh interval, `offline` means local data is missing or would need a
refresh, `ambiguous` lists candidates, and `unmatched`, `not-covered` and
`unavailable` never mean "supported". The contract and the exit codes are in
[sources query](https://github.com/astr4liteEx/sources/blob/main/docs/query.md);
matching tiers and review decisions are in
[matching](https://github.com/astr4liteEx/sources/blob/main/docs/matching.md).

## Clean up

```sh
cd "$work"
rm -rf kb sources-query
```

The [workflow index](../workflows.md) links every tool's reference. The long
end-to-end chain is
[chainkit's workflow](https://github.com/astr4liteEx/chainkit/blob/main/docs/workflow.md).
