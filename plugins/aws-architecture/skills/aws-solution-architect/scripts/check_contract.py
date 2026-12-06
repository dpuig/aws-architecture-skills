#!/usr/bin/env python3
"""Validator Stage 5: output-contract completeness.

    check_contract.py --matrix DELIVERABLE.md --tier N
                      [--findings FINDINGS.jsonl] [--catalog INDEX.md ...]

Reads the deliverable's §5 control coverage matrix and §6 controls-not-applied
table (references/output-contract.md) and asserts that every control the
catalog makes *mandatory* for the tier is resolved. Emits findings as JSON
lines on stdout, in the shape validate.sh's report assembly reads.

Mandatory, per references/tier-model.md: catalog `tier: required`, the tier in
the control's criticality list, and criticality 0 or 1. At criticality 2 a
required control is advisory, so the mandatory set there is empty.

A mandatory control is resolved when it is
  - in §5 as `satisfied`, `waived` or `failed`, or
  - in §6 because `applies_when` is not met, or it is out of scope per brief.

What this stage does NOT do: it never writes `satisfied` onto a real control.
It checks that the matrix is complete and does not contradict the gate — not
that a claimed `satisfied` is true. A satisfied row produces no finding.

Exit codes: 0 findings written (whatever they say), 2 harness error.
"""

import argparse
import json
import re
import sys
from pathlib import Path

PSEUDO = "CONTRACT-COMPLETENESS"
ID = re.compile(r"\b(Z[TD]-[A-Z]{3}-\d{3})\b")
STATES = {"satisfied", "recommended", "waived", "failed", "skipped"}
RESOLVED = {"satisfied", "waived", "failed"}
# The validator's own findings that make a claimed `satisfied` a contradiction.
UNVERIFIED = {"failed", "skipped"}


def emit(control_id, state, detail):
    print(json.dumps({"stage": "5", "control_id": control_id,
                      "state": state, "detail": detail}))


def default_catalogs():
    skills = Path(__file__).resolve().parents[2]
    return [skills / "aws-zero-trust/references/control-catalog.md",
            skills / "aws-zero-downtime/references/control-catalog.md"]


def load_catalog(paths):
    """Parse the index tables: | ID | Title | Tier | Crit | Check |."""
    row = re.compile(r"^\|\s*(Z[TD]-[A-Z]{3}-\d{3})\s*\|[^|]*\|\s*(\w+)\s*\|\s*([\d,\s]+)\|")
    catalog = {}
    for p in paths:
        for line in Path(p).read_text().splitlines():
            m = row.match(line)
            if m:
                crit = {int(x) for x in m[3].replace(" ", "").split(",") if x}
                catalog[m[1]] = (m[2], crit)
    return catalog


def cells(line):
    s = line.strip()
    if s.startswith("|"):
        s = s[1:]
    if s.endswith("|"):
        s = s[:-1]
    return [c.strip() for c in s.split("|")]


def clean(cell):
    return cell.replace("`", "").strip().lower()


def parse_deliverable(text):
    """Return (matrix_rows, not_applied_rows, found_matrix_section).

    Sections are found by heading text, not number, and end at the next heading
    of the same or higher level, so subsections under §5 stay inside it. Columns
    are found by header name, so column order is not part of the contract.
    """
    matrix, not_applied = [], []
    section, level = None, 0
    found = False
    header = None
    for line in text.splitlines():
        h = re.match(r"^(#{1,6})\s+(.*)", line)
        if h:
            lvl, title = len(h[1]), h[2].lower()
            if "control coverage matrix" in title:
                section, level, found = "matrix", lvl, True
            elif "controls not applied" in title:
                section, level = "not_applied", lvl
            elif section and lvl <= level:
                section = None
            header = None
            continue
        if not line.lstrip().startswith("|"):
            header = None
            continue
        if section is None:
            continue
        row = cells(line)
        if header is None:
            header = [clean(c) for c in row]
            continue
        if all(re.fullmatch(r":?-+:?", c) for c in row if c):
            continue
        rec = dict(zip(header, row))
        m = ID.fullmatch(rec.get("control", "").replace("`", "").strip())
        if not m:
            continue
        if section == "matrix" and "state" in header:
            matrix.append((m[1], clean(rec.get("state", "")), rec.get("evidence", "")))
        elif section == "not_applied" and "reason" in header:
            not_applied.append((m[1], clean(rec.get("reason", ""))))
    return matrix, not_applied, found


def load_gate(path):
    gate = {}
    if not path or not Path(path).is_file():
        return gate
    for line in Path(path).read_text().splitlines():
        line = line.strip()
        if not line:
            continue
        f = json.loads(line)
        if f.get("stage") == "5":
            continue
        gate.setdefault(f["control_id"], set()).add(f["state"])
    return gate


def exclusion_ok(reason):
    if "applies_when" in reason and "not met" in reason:
        return True
    return "out of scope" in reason


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--matrix", required=True)
    ap.add_argument("--tier", required=True, type=int, choices=(0, 1, 2))
    ap.add_argument("--findings")
    ap.add_argument("--catalog", action="append")
    a = ap.parse_args()

    try:
        catalog = load_catalog(a.catalog or default_catalogs())
    except OSError as exc:
        emit(PSEUDO, "skipped", f"control catalog unreadable: {exc}")
        return 0
    if not catalog:
        # An empty required set would make completeness vacuously true.
        emit(PSEUDO, "skipped", "no controls parsed from the catalog; completeness unverifiable")
        return 0

    path = Path(a.matrix)
    if not path.is_file():
        emit(PSEUDO, "skipped", f"coverage matrix not found: {a.matrix}")
        return 0

    matrix, not_applied, found = parse_deliverable(path.read_text())
    gate = load_gate(a.findings)
    mandatory = {cid for cid, (tier, crit) in catalog.items()
                 if tier == "required" and a.tier in crit and a.tier in (0, 1)}

    problems = {"failed": [], "skipped": []}

    def problem(cid, state, detail):
        problems[state].append(cid)
        emit(cid, state, detail)

    if not found:
        problems["failed"].append("no 'Control coverage matrix' section")

    rows = {}
    for cid, state, evidence in matrix:
        rows.setdefault(cid, []).append((state, evidence))
    excluded = {}
    for cid, reason in not_applied:
        excluded.setdefault(cid, []).append(reason)

    # IDs the catalog does not define: invented, or reserved and unauthored.
    for cid in sorted(set(rows) | set(excluded)):
        if cid not in catalog:
            problem(cid, "failed", f"{cid} is not a control in the catalog")

    # A `satisfied` row contradicted by the gate's own findings. Applies to
    # every row, mandatory or not: the matrix may not overstate the gate.
    contradicted = set()
    for cid, entries in rows.items():
        if cid in catalog and any(s == "satisfied" for s, _ in entries):
            bad = gate.get(cid, set()) & UNVERIFIED
            if bad:
                contradicted.add(cid)
                problem(cid, "failed",
                        f"matrix claims satisfied; the validator reports {'/'.join(sorted(bad))}")

    for cid in sorted(mandatory):
        entries, reasons = rows.get(cid, []), excluded.get(cid, [])
        if entries and reasons:
            problem(cid, "failed", "listed both in the coverage matrix and as not applied")
            continue
        if len(entries) > 1 or len(reasons) > 1:
            problem(cid, "failed", "listed more than once; its state is ambiguous")
            continue
        if reasons:
            r = reasons[0]
            if "below criticality" in r:
                problem(cid, "failed",
                        f"excluded as below criticality threshold, but the catalog makes it mandatory at tier {a.tier}")
            elif exclusion_ok(r):
                emit(cid, "not_applicable", f"not applied: {r}")
            else:
                problem(cid, "failed",
                        f"excluded for '{r}', which is not a legitimate reason "
                        "(applies_when not met, or out of scope per brief)")
            continue
        if not entries:
            problem(cid, "failed",
                    f"mandatory at tier {a.tier} but absent from the coverage matrix and the not-applied list")
            continue
        state, evidence = entries[0]
        if state not in STATES:
            problem(cid, "skipped", f"unrecognised matrix state '{state}'")
        elif state == "skipped":
            problem(cid, "skipped", "matrix reports skipped: the control's state is unknown")
        elif state == "recommended":
            problem(cid, "failed",
                    f"mandatory at tier {a.tier} but rendered recommended; it must be satisfied or waived")
        elif state == "failed":
            # Resolved, so the contract is complete — but a failed mandatory
            # control fails the deliverable (tier-model.md).
            emit(cid, "failed", "matrix reports failed")
        elif state == "waived":
            comp = [c for c in ID.findall(evidence) if c != cid]
            ok = [c for c in comp
                  if any(s == "satisfied" for s, _ in rows.get(c, []))
                  and c not in contradicted]
            if ok:
                emit(cid, "waived", f"waived; compensating control {', '.join(ok)} satisfied")
            else:
                problem(cid, "failed",
                        "waived without a satisfied compensating control named in its evidence"
                        + (f" ({', '.join(comp)} not satisfied)" if comp else ""))

    if problems["failed"]:
        emit(PSEUDO, "failed",
             f"{len(problems['failed'])} problem(s): {', '.join(problems['failed'])}")
    elif problems["skipped"]:
        emit(PSEUDO, "skipped",
             f"{len(problems['skipped'])} control(s) unverified: {', '.join(problems['skipped'])}")
    else:
        emit(PSEUDO, "satisfied",
             f"all {len(mandatory)} mandatory tier-{a.tier} controls resolved")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except SystemExit:
        raise
    except Exception as exc:  # harness error, never a silent pass
        print(f"check_contract.py: {exc}", file=sys.stderr)
        sys.exit(2)
