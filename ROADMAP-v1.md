# Road to v1.0

v1.0 means one thing: **every claim in the README is supportable without the
caveats in VERIFICATION.md.** Each item below closes a specific "Not
supportable" line in that ledger. Ordered by what most undermines trust today.

Plugin version and `CATALOG_VERSION` stay separate: the catalog moves to 1.0.0
only when Phase 2 is done, regardless of the plugin version.

## Phase 0 — Distribution (now, v0.2.x)

- [ ] Commit `packaging/agensi/` and the `dist/` ignore rule
- [ ] `packaging/agensi/build.sh` → upload `dist/aws-architecture-0.2.0.zip` to Agensi as a **free preview** listing linking back to this repo
- [ ] Confirm the GitHub Actions `tests` workflow has actually run green (VERIFICATION.md still says it never ran)
- [ ] Verify install from the GitHub remote: `/plugin marketplace add dpuig/aws-architecture-skills` (only a local-directory source has been tested)
- [x] Fix preflight install hint: Homebrew core no longer ships Terraform — use `brew install hashicorp/tap/terraform`

## Phase 1 — Make the gate able to pass (blocks v1.0)

The validator has **never returned exit 0 on any input.** Until it can, the
clean path is untested and "validated" is an unearned word.

- [x] **Stage 5 — output-contract completeness.** Implement the check in
      `output-contract.md`: every `required` control for the tier resolves to
      `satisfied | waived | failed`; any missing ID fails the gate. Red/green tests.
      Done 2026-12-06 (`check_contract.py`, `--matrix`). Follow-ups: match waivers
      to catalog `exceptions` entries; tier-0 "must be resolved" for `recommended`
      controls; schema well-formedness rules — see VERIFICATION.md.
- [ ] **Stage 3 — IAM Access Analyzer.** Execute the embedded Python for the first
      time against a sandbox account (read-only `ValidatePolicy` /
      `CheckNoNewAccess` — no apply). Record results in VERIFICATION.md.
      Decide the no-credentials behaviour explicitly (today: `skipped` → blocks).
- [ ] **Checkov and Trivy.** Install, run against all fixtures, pin versions in CI,
      map their findings to control IDs or document them as unmapped baseline.
- [ ] **First green run.** `tier0-compliant` exits 0 with the full toolchain.
      Add it to CI as a must-pass, alongside the must-fail fixtures.

## Phase 2 — Make the catalog defensible (blocks catalog 1.0.0)

- [ ] **Re-extract ~48 controls** anchored on `SEC*-BP*` / `REL*-BP*`: fetch each
      best-practice page, compare the requirement text, record diffs.
      (~22 SEC, ~26 REL.) Track per-control in the catalog, not in prose.
- [ ] Verify the 31 sources still marked `unverified`; fix the
      `SRC-AWS-MULTIREGION` registered URL.
- [ ] **Human sign-off** on all 96 controls — a named reviewer and date per domain file.
- [ ] Fixture coverage for the ~6 never-executed deny rules:
      `zt-net-014` (standalone ingress rule), `zt-wld-001`, `zt-dat-006`,
      `zd-dat-004`, `zt-idn-006` single-statement branch.

## Phase 3 — Harden what's shipped (v1.0 polish)

- [ ] Instantiate both Terraform modules in a fixture plan (exercise `count`,
      `for_each`, `validation` blocks, the `ecs-canary` N-1 arithmetic)
- [x] Fixture with child modules — the cross-module path in `render_diagram.py`
      is unexercised. Done 2026-12-06 (`child-modules` fixture); the path was
      broken, not just untested — see VERIFICATION.md
- [ ] Feed generated Mermaid to a real renderer (`@mermaid-js/mermaid-cli`) in CI
- [ ] Retrieval at realistic corpus size; tune BM25 `K1`/`B` or document defaults

## Phase 4 — Differentiation (post-1.0, potential paid tier)

`kb_source` is 0 of 96: the catalog restates public AWS docs. The curated
corpus is the part that is genuinely proprietary — and the natural paid
offering, shipped separately so the Apache-2.0 core stays free.

- [ ] Curated house positions for the highest-value controls (`kb://` namespace)
- [ ] Packaged corpus + index as a separate, versioned artifact (`KB_ROOT`)

## Release checklist (any version)

1. All suites pass; CI green on the tag
2. VERIFICATION.md re-measured — numbers regenerated, not edited by hand
3. Version bumped in `plugin.json` and `marketplace.json` (and `CATALOG_VERSION` if controls changed)
4. `packaging/agensi/build.sh` → upload the zip to the existing Agensi listing
