#!/usr/bin/env python3
"""Offline checks for docs/workflows and its invented fixtures.

It validates documentation coverage, JSON and JSON Lines fixtures, the scan
XML, the source bundle header counts, and runs the example report plugin
against its fixture. It never runs a tool that is not installed and never
contacts a network. YAML is parsed only when PyYAML is available.
"""

import json
import os
import pathlib
import re
import subprocess
import sys
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parent.parent
FIXTURES = ROOT / "docs" / "workflows" / "fixtures"
PLUGIN = FIXTURES / "plugins" / "report-mark-example"
CHAINKIT = "https://github.com/astr4liteEx/chainkit/blob/main/docs/workflow.md"

REQUIRED = [
    ROOT / "docs" / "workflows.md",
    ROOT / "docs" / "workflows" / "first-report.md",
    ROOT / "docs" / "workflows" / "scan-to-report.md",
    ROOT / "docs" / "workflows" / "knowledge-sources.md",
    ROOT / "docs" / "workflows" / "write-checks-plugins.md",
    FIXTURES / "scan.nmap.xml",
    FIXTURES / "knowledgebase" / "http-header.yaml",
    FIXTURES / "knowledgebase" / "report-finding.jsonl",
    FIXTURES / "knowledgebase" / "results.jsonl",
    FIXTURES / "sources" / "acme-lifecycle" / "pack.yaml",
    FIXTURES / "sources" / "facts-bundle.jsonl",
    FIXTURES / "sources" / "query.jsonl",
    FIXTURES / "prosecheck" / "Acme" / "AcmeTerms.yml",
    FIXTURES / "prosecheck" / "notes.md",
    FIXTURES / "plugins" / "finding.jsonl",
    PLUGIN,
]

problems = []


def problem(message):
    problems.append(message)


def check_present():
    for path in REQUIRED:
        if not path.is_file() or path.stat().st_size == 0:
            problem(f"missing or empty {path.relative_to(ROOT)}")


def check_index():
    index = (ROOT / "docs" / "workflows.md").read_text(encoding="utf-8")
    for name in ("first-report", "scan-to-report", "knowledge-sources",
                 "write-checks-plugins"):
        if f"workflows/{name}.md" not in index:
            problem(f"docs/workflows.md does not link workflows/{name}.md")
    if "chainkit" not in index or "docs/workflow.md" not in index:
        problem("docs/workflows.md does not link the chainkit workflow")

    for name in ("first-report", "scan-to-report", "knowledge-sources",
                 "write-checks-plugins"):
        page = ROOT / "docs" / "workflows" / f"{name}.md"
        text = page.read_text(encoding="utf-8")
        if CHAINKIT not in text:
            problem(f"{page.relative_to(ROOT)} does not link chainkit's workflow")
        if "astr4liteEx" not in text:
            problem(f"{page.relative_to(ROOT)} links no tool documentation")


def check_fenced_json():
    for page in sorted((ROOT / "docs").rglob("*.md")):
        if ".git" in page.parts:
            continue
        text = page.read_text(encoding="utf-8")
        for number, block in enumerate(
                re.findall(r"```json\n(.*?)```", text, re.S), 1):
            try:
                json.loads(block)
            except json.JSONDecodeError as error:
                problem(f"{page.relative_to(ROOT)} json block {number}: {error}")


def check_json_fixtures():
    for path in sorted(FIXTURES.rglob("*")):
        if not path.is_file():
            continue
        if path.suffix == ".json":
            try:
                json.loads(path.read_text(encoding="utf-8"))
            except json.JSONDecodeError as error:
                problem(f"{path.relative_to(ROOT)}: {error}")
        elif path.suffix == ".jsonl":
            for number, line in enumerate(
                    path.read_text(encoding="utf-8").splitlines(), 1):
                if not line.strip():
                    continue
                try:
                    json.loads(line)
                except json.JSONDecodeError as error:
                    problem(f"{path.relative_to(ROOT)}:{number}: {error}")


def check_scan_xml():
    path = FIXTURES / "scan.nmap.xml"
    try:
        root = ET.parse(path).getroot()
    except ET.ParseError as error:
        problem(f"{path.relative_to(ROOT)}: {error}")
        return
    if root.tag != "nmaprun":
        problem(f"{path.relative_to(ROOT)}: root is {root.tag}, want nmaprun")
    for address in root.findall(".//address"):
        value = address.get("addr", "")
        if not (value.startswith("192.0.2.") or value.startswith("198.51.100.")
                or value.startswith("203.0.113.")):
            problem(f"{path.relative_to(ROOT)}: non-documentation address {value}")
    for hostname in root.findall(".//hostname"):
        name = hostname.get("name", "")
        if not name.endswith(".example.test"):
            problem(f"{path.relative_to(ROOT)}: non-example hostname {name}")


def check_bundle():
    path = FIXTURES / "sources" / "facts-bundle.jsonl"
    records = [json.loads(line) for line in
               path.read_text(encoding="utf-8").splitlines() if line.strip()]
    if not records or records[0].get("kind") != "sources-bundle":
        problem(f"{path.relative_to(ROOT)}: first record is not sources-bundle")
        return
    header = records[0]
    counts = {}
    for record in records[1:]:
        kind = record.get("kind")
        counts[kind] = counts.get(kind, 0) + 1
    if header.get("counts") != counts:
        problem(f"{path.relative_to(ROOT)}: header counts {header.get('counts')} "
                f"do not match {counts}")
    if not any(record.get("kind") == "sources-fact" for record in records[1:]):
        problem(f"{path.relative_to(ROOT)}: bundle has no sources-fact")


def check_kb_export():
    path = FIXTURES / "knowledgebase" / "report-finding.jsonl"
    records = [json.loads(line) for line in
               path.read_text(encoding="utf-8").splitlines() if line.strip()]
    if not records or records[0].get("kind") != "kb-export":
        problem(f"{path.relative_to(ROOT)}: first record is not kb-export")
        return
    counts = records[0].get("counts", {})
    if counts.get("entries") != len(records) - 1:
        problem(f"{path.relative_to(ROOT)}: header entry count is wrong")
    if records[0].get("counts", {}).get("types", 0) != 0:
        problem(f"{path.relative_to(ROOT)}: the export should add no types")


def check_yaml():
    try:
        import yaml  # noqa: PLC0415
    except ImportError:
        print("== workflow YAML (PyYAML not installed, structural checks only)")
    else:
        for path in sorted(FIXTURES.rglob("*.yaml")):
            try:
                yaml.safe_load(path.read_text(encoding="utf-8"))
            except yaml.YAMLError as error:
                problem(f"{path.relative_to(ROOT)}: {error}")
    pack = (FIXTURES / "sources" / "acme-lifecycle" / "pack.yaml").read_text(
        encoding="utf-8")
    for needle in ("schema_version: 1", "id: acme-lifecycle", "fixtures:"):
        if needle not in pack:
            problem(f"source pack is missing {needle!r}")
    for name in ("request.json", "response.json", "observations.jsonl"):
        if not (FIXTURES / "sources" / "acme-lifecycle" / name).is_file():
            problem(f"source pack fixture is missing {name}")
    header = (FIXTURES / "knowledgebase" / "http-header.yaml").read_text(
        encoding="utf-8")
    for needle in ("name: http-header", "inherit: false", "set: minimal"):
        if needle not in header:
            problem(f"knowledgebase type is missing {needle!r}")


def check_plugin():
    if not os.access(PLUGIN, os.X_OK):
        problem(f"{PLUGIN.relative_to(ROOT)} is not executable")
        return

    def run(args, stdin):
        return subprocess.run(
            [str(PLUGIN), *args], input=stdin, text=True,
            capture_output=True, check=False)

    described = run(["--describe"], "")
    if described.returncode != 0:
        problem(f"plugin --describe exited {described.returncode}")
    else:
        try:
            description = json.loads(described.stdout)
        except json.JSONDecodeError as error:
            problem(f"plugin --describe is not JSON: {error}")
        else:
            for key in ("summary", "usage", "version", "input", "output",
                        "roles", "requires", "schemas"):
                if key not in description:
                    problem(f"plugin --describe is missing {key}")
            if description.get("output") != "records":
                problem("plugin --describe output is not records")

    finding = (FIXTURES / "plugins" / "finding.jsonl").read_text(
        encoding="utf-8")
    result = run([], finding)
    if result.returncode != 0:
        problem(f"plugin failed on its finding fixture: {result.stderr}")
    else:
        for line in result.stdout.splitlines():
            record = json.loads(line)
            if record.get("kind") != "finding":
                problem("plugin did not emit the finding record")
            elif record.get("x-mark-example") != "invented":
                problem("plugin did not add x-mark-example")

    other = ('{"kind":"problem","schema_version":1,"path":"-","line":1,'
             '"rule":"example","level":"warning","message":"invented",'
             '"command":"example"}\n')
    passed = run([], other)
    if passed.stdout != other:
        problem("plugin did not pass a non-finding record through byte for byte")

    broken = run([], "not a record\n")
    if broken.returncode != 1 or "stdin:1" not in broken.stderr:
        problem("plugin did not report a malformed line with exit 1")


def main():
    check_present()
    check_index()
    check_fenced_json()
    check_json_fixtures()
    check_scan_xml()
    check_bundle()
    check_kb_export()
    check_yaml()
    check_plugin()
    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 1
    print("workflow docs and fixtures passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
