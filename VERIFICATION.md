# Verification Ledger

What in this repository has actually been checked, and what has not.

Generated 2026-08-15 by measurement, not recollection. Re-measured for v0.3.0
on 2026-12-06: control, policy and rule counts, policy coverage, Stage 5, the
`tier0-compliant` run, CI and the Terraform modules. Re-measured for v0.3.1 on
2026-12-08: control, policy and rule counts (unchanged: 96, 17, 29), the three
suites, and CI. Re-measured for v0.3.2 on 2026-12-12 (the fail-open fix): 17 files,
now 53 deny rules, plus the plan-shape unit tests. Re-measure before relying on it; the commands are given
so you can.

**This file exists because the catalogs are meant to be defensible in review.
A defensible artifact has to be honest about its own gaps first.**

---

## Correction to earlier claims

| Claim made during development | Actual |
|---|---|
| "0 of 149 controls have `kb_source`" | **96 controls**, not 149. Arithmetic error. The `kb_source` figure of 0 was correct. |
| "19 executable policies" | **17 rule-bearing policy files** (+2 shared helper files with no rules), containing **29 individual deny rules**. |
| Stage 5 "PASS" in validator output | Stage 5 was **never implemented**. It previously reported PASS whenever `--catalog` pointed at any file. Fixed 2026-08-15 to report SKIP unconditionally. Implemented 2026-12-06 — see *Validator: what has actually run*. |
| "The plugin has never been installed" | Installed and verified 2026-08-16 — see below. Required a fix to `marketplace.json`. |
| Stage 2 parsed every conftest result | It did not. `successes` is an **int**, and the parser iterated it, raising `TypeError` and aborting the result loop. Failures in any namespace after the first with `successes > 0` were **silently dropped**. Fixed 2026-08-16. |

```sh
# recount controls
R=plugins/aws-architecture/skills
grep -hc '^### Z' $R/aws-zero-trust/references/{identity,network,workload-identity,data-protection,verification}.md \
                  $R/aws-zero-downtime/references/{topology,deployment,data-continuity,degradation}.md
```

---

## Packaging (added 2026-08-15)

Restructured into a Claude Code plugin under `plugins/aws-architecture/`.
Verified after the move:

| Check | Result |
|---|---|
| All three test suites | ✅ pass |
| `terraform fmt -check -recursive` | ✅ clean |
| Both JSON manifests parse | ✅ |
| Retrieval: index build, exact-token lookup, exit 2 with no corpus | ✅ |
| Terraform modules `validate` | ✅ |

**Install: verified 2026-08-16.** Added as a local directory marketplace and
installed on Claude Code 2.1.223; all three skills register and are listed.
The install initially **failed**: the plugin entry used a bare
`"source": "aws-architecture"` with `metadata.pluginRoot`, which that version
does not recognise as a path source ("this plugin uses a source type your
Claude Code version does not support"). Isolated by bisecting the two fields on
throwaway copies — the `./`-prefixed path is what matters, `pluginRoot` is
ignored. `marketplace.json` now uses `"source": "./plugins/aws-architecture"`.

**CI: verified 2026-12-06, again 2026-12-08.** The GitHub Actions `tests` workflow ran green on
PRs #1–#3, and on #5–#7. It had been failing on `main` since it was added: the retrieval smoke
test ran under `bash -e` and aborted on its own expected exit 2 (fixed in #1).

**Still not verified:** install has only been exercised from a local directory
source, not from a GitHub remote.

## Diagrams and Region placeholder (added 2026-08-16)

`scripts/render_diagram.py` renders the planned architecture as Mermaid and
ASCII from `plan.json`; `validate.sh` Stage 1b runs it and resolves the Region.

| Check | Result |
|---|---|
| Renders both formats from a real plan | ✅ |
| Mermaid `subgraph`/`end` balanced | ✅ asserted in tests |
| No dangling Mermaid edge endpoints | ✅ asserted in tests |
| Nested-block references resolved (ASG → launch template) | ✅ asserted in tests |
| Placeholder Region never rendered as a bare Region name | ✅ asserted in tests |
| `INTAKE-REGION` blocks the gate when unspecified | ✅ asserted in tests |
| `--allow-region-placeholder` downgrades to `recommended`, not `satisfied` | ✅ asserted in tests |
| Missing plan file exits 2 | ✅ asserted in tests |
| `count` / `for_each` addresses rendered | ✅ `multi-instance` fixture |
| Public subnet tier labelled from `map_public_ip_on_launch` | ✅ `multi-instance` fixture |
| Reference to one instance ≠ reference to a collection | ✅ `multi-instance` fixture |
| `each.key` / `count.index` not counted as unresolved | ✅ `multi-instance` fixture |
| Child-module resources placed through `var.*` and module outputs | ✅ `child-modules` fixture (added 2026-12-06) |
| Reference narrowing a module output (`out["a"]`) rendered as placement unknown, not spanning | ✅ `child-modules` fixture |
| ALB `subnets` and ECS `network_configuration` place their resource | ✅ `child-modules` fixture; demo plan |
| `x[each.key]` (key lost in plan.json) rendered as placement unknown, not spanning | ✅ `child-modules` fixture; mutation-tested |

Verified by construction during authoring: a fake Region *value* passes
`terraform validate` and fails `terraform plan` with "invalid AWS Region", which
is why the sentinel lives in the variable description and the planning value is
a real Region.

Two placement bugs were found and fixed by building that fixture, both of which
would have misreported failure domains in the diagram — the artifact readers
trust most:

| Bug | Effect |
|---|---|
| A resource referencing a `for_each` collection resolved to the first instance only | An ASG across two subnets drew as single-AZ |
| Terraform emits `x["a"].id`, `x["a"]` and `x` together; the union was taken | An instance pinned to one subnet drew as spanning the whole collection |

**Not verified:** the Mermaid output has never been fed to an actual Mermaid
renderer — the tests assert structural invariants (`subgraph`/`end` balance, no
dangling edge endpoints), not that Mermaid accepts it.

**Cross-module rendering, found and fixed 2026-12-06.** The first plan built
from the domain modules (the Agensi demo) drew every module-built subnet under
"VPC (no VPC in plan)", placed no ALB or ECS service in any subnet, and counted
66 in-plan references as "outside this plan". References inside a module are
relative and `var.*` was treated as a non-node, so nothing crossed a module
boundary; ALB `subnets` and ECS `network_configuration` were also never read as
placement. Fixed by rewriting references to absolute addresses. The fix exposed
an older over-claim: `x[each.key]` reaches plan.json as `x` plus `each.key`, and
was drawn as spanning the whole collection; it now renders as placement unknown.
Data-source references no longer count as "outside this plan". Still not
handled: an output expression that narrows a collection inside the module
(`values(aws_subnet.this)[0].id`) is indistinguishable in plan.json from the
whole collection, and the same holds for such an expression in the root module.

## Controls: 96 total

| Catalog | Controls | With a check | Enforced share |
|---|---|---|---|
| Zero Trust (ZT) | 53 | 12 | 23% |
| Zero Downtime (ZD) | 43 | 10 | 23% |
| **Total** | **96** | **22** | **23%** |

`kb_source` coverage: **0 of 96.** No curated house knowledge base exists. Every
control derives from public AWS documentation.

---

## How well-grounded is each control, really?

This is the section most likely to be skipped and most worth reading. Not all
`authority` anchors are equal.

| Grounding depth | Controls | What it means |
|---|---|---|
| **Page fetched and read in full** | ~35 | The anchor points at text I retrieved and extracted from. Strongest. |
| **Identifier verified, page not read** | ~48 | ⚠️ See below. |
| **Source confirmed by search only** | ~8 | The URL appears in search results. Existence confirmed; content never retrieved. |
| **Source never verified** | ~2 | Recorded from prior knowledge. |

*(Categories sum to ~93 of 96; a few controls carry compound or non-standard
anchor formatting. Treat these as close approximations, not exact counts.)*

### ⚠️ The "identifier verified, page not read" category

**Half the catalog is in this state.** Concretely, for anchors of the form
`SRC-AWS-WAF-SEC#SEC05-BP01` or `SRC-AWS-WAF-REL#REL11-BP05`:

- I fetched the **section index pages** that enumerate best-practice IDs and
  titles. Those IDs and titles are verified and correct.
- I did **not** fetch the individual best-practice pages.
- The requirement text under each control is therefore **my synthesis from the
  best-practice title plus general knowledge — not extraction from the AWS
  page the anchor cites.**

This matters in a specific way: a reviewer following `SRC-AWS-WAF-REL#REL05-BP03`
will find a real AWS page about limiting retry calls. It will probably support
the control. But I have not confirmed that it says what the control says, and it
may include conditions, exceptions, or specifics the control omits.

**Affected: ~22 controls anchored on `SEC*-BP*`, ~26 on `REL*-BP*`.**

Closing this is straightforward but not free: roughly 48 page fetches, one per
best-practice page, re-extracting each control against the real text.

### Which sources were genuinely read

Full text retrieved and extracted from:

| Source | Controls anchored | Notes |
|---|---|---|
| IAM security best practices | 14 | Full page, all anchors are real sections |
| VPC Lattice user guide | 5 | Four-layer defense model extracted verbatim |
| WAF Security Pillar *section* pages | 5 | `detection`, `protecting-data-at-rest`, `data-classification` |
| Multi-VPC whitepaper | 3 | IPAM and centralized egress |
| ALB target groups | 3 | Attribute defaults (300s, 0s) confirmed on-page |
| WAF Reliability `implement-change` | 2 | One-AZ-at-a-time rule extracted |
| Static stability (Builders' Library) | 1 | 66%-of-load-tested figure confirmed |
| Multi-Region Fundamentals | 1 | Data-reconciliation requirement extracted |
| Verified Access | 1 | Thin — overview only, no config detail |

---

## Sources: 38 registered

| State | Count |
|---|---|
| Fetched and read | 10 |
| Confirmed via search only | ~11 |
| Never verified | 31 rows still marked `unverified` |

Verification caught two real defects, which is the argument for finishing it:

1. **SRC-AWS-BLUEGREEN-WP** is AWS-labelled *historical* (last revised
   2021-09-29). It was demoted to rationale-only; no control anchors on it.
2. **SRC-AWS-MULTIREGION**'s registered URL was the **archived** whitepaper. The
   maintained version had moved to `prescriptive-guidance/`. It was anchoring a
   `required` control at the time.

### Known inaccuracy in the register

`SRC-AWS-MULTIREGION` resolves to `.../aws-multi-region-fundamentals/introduction.html`.
That page returned only a header on fetch; the page I actually read and
extracted from was `fundamental-2.html`. The control anchors on `#fundamental-2`,
so the citation is sound, but **the registered top-level URL has not itself been
successfully retrieved.**

---

## Policies: 17 files, 53 rules

**All 17 rule-bearing policy files fire** against the test fixtures — verified,
and the suites assert it.

**Individual rules are only partly exercised.** A file firing means at least one
of its rules fired, not all of them. Measured:

| Rule | Covered |
|---|---|
| `zt-net-014` standalone `aws_vpc_security_group_ingress_rule` | ✅ unit test (hand-written plan JSON) |
| `zt-wld-001` ECS task-definition credentials | ✅ unit test |
| `zt-dat-006` legacy TLS-1-0 `ssl_policy` | ✅ unit test |
| `zd-dat-004` unencrypted `aws_db_snapshot` | ✅ unit test |
| `zt-dat-002` DynamoDB and non-RDS stores | ✅ |
| `zd-top-011` all three sub-rules | ✅ explicitly asserted |
| `zt-idn-006` single-statement (non-array) policy document | ✅ unit test |
| `zt-net-003` routed via `aws_route`; via a NAT gateway; unrouted IGW stays silent | ✅ explicitly asserted |
| `zt-net-003` inline `route` on `aws_route_table` and `aws_default_route_table`; inline route to a transit gateway stays silent | ✅ explicitly asserted (added 2026-12-08; the branch had never fired, see below) |

**Values unknown until apply, fixed 2026-12-12.** Most rules read
`change.after`, where a value computed at apply is simply missing, so the rule
body was undefined and the rule stayed silent: an open security group, an
unencrypted volume or a wildcard IAM policy whose value depended on another new
resource passed. Each rule now also reads `after_unknown` and the plan's
`configuration`:

- an attribute left unset is judged by its AWS default (an unset `ssl_policy`,
  `health_check_type` or listener `protocol` fails where the default does);
- an attribute that is set but not known yet produces a deny message starting
  `"<ID> unverified:"`. Stage 2 files it as `skipped`, which blocks the gate; a
  bare `conftest test` still fails on it.

`tests/unit/plan_shapes_test.rego` in each skill holds one test per input
shape (good, bad, absent, null, unknown and set, unknown and unset, IPv4 and
IPv6, inline block and separate resource): 74 in aws-zero-trust, 20 in
aws-zero-downtime. On the previous policies 39 and 9 of them fail, and a
mutation run breaking one condition at a time (38 mutations) was caught every
time. The plan shapes were confirmed against real `terraform plan` output for
security-group ingress, Lambda environments, RDS and EBS encryption, KMS key
policies and listener settings; the rest are hand-written.

Two false alarms surfaced and were fixed with it: `zd-top-011` treated a
computed-but-unset `target_group_arns` as an attachment, and read an unknown
Route 53 `health_check_id` as missing.

Known limits: unknown ECS `container_definitions` and Lambda environment
variables are common, and now block as unverified until the values are known
or a person records a decision. ZT-DAT-002 still flags DynamoDB tables that
rely on AWS-owned keys, ZT-DAT-005 treats any `Condition` as private, and
`aws_iam_role` `inline_policy` blocks are not checked.

**The rules covered only by unit tests have not run against real plan JSON.** They
compile, and three rules in this repository already shipped compiling-but-never-
firing (a plan-time `after_unknown` bug, Rego treating `null` as truthy, and the
`zt-net-003` inline-route branch), so compilation is not evidence.

**`zt-net-003` inline routes, found and fixed 2026-12-08.** The branch read
`route[_].gateway_id`, but on `aws_route_table` and `aws_default_route_table`
`route` is an attribute that accepts block syntax, so plan JSON records it as a
single expression carrying only `references` (AWS provider 5.x). The branch
could never fire: a route table sending `0.0.0.0/0` to an IGW inline passed. It
now matches an inline route referencing an `aws_internet_gateway`, or a literal
`gateway_id`. Remaining gap: an inline route whose gateway ID comes through a
variable is not caught, because its references look the same as a
transit-gateway route's. Shipped in v0.3.1; v0.3.0 has the broken branch.

```sh
# reproduce
for s in plugins/aws-architecture/skills/*/tests/run.sh; do bash "$s"; done
```

---

## Validator: what has actually run

| Stage | Status |
|---|---|
| 0 Preflight | ✅ exercised |
| 1 Terraform validate + plan | ✅ exercised, catches real errors |
| 2 Conftest / OPA | ✅ exercised end-to-end, ID extraction verified |
| 2 Checkov | ❌ **never run** — not installed |
| 2 Trivy | ❌ **never run** — not installed |
| 3 IAM Access Analyzer | ❌ **never run** — no AWS CLI, no credentials. The embedded Python has never executed. |
| 4 Zero-downtime invariants | ✅ exercised, red/green asserted |
| 5 Output contract | ✅ implemented 2026-12-06 (`check_contract.py`), red/green asserted, mutation-tested |

**Stage 5, measured 2026-12-06.** Requires `--matrix <deliverable.md>`; without
it the stage is `skipped` and blocks. The mandatory set is parsed from the two
catalog indexes (96 controls): **68** controls at tier 0, **62** at tier 1,
**0** at tier 2 (`required` is advisory there, per `tier-model.md`). Every
mandatory ID must be `satisfied | waived | failed` in §5, or excluded in §6 for
`applies_when` not met / out of scope per brief. The pseudo-control
`CONTRACT-COMPLETENESS` carries the verdict.

| Asserted (solution-architect suite) | Count |
|---|---|
| Direct scenarios against `check_contract.py` (no terraform) | 15 scenarios, 59 assertions |
| End to end through `validate.sh` | 3 scenarios, 7 assertions |
| Mutations that must turn the suite red: `recommended` accepted, omission ignored, gate-contradiction check off | 3 of 3 caught |

Red cases, each asserting that **only** the edited control flips: omitted
control; `recommended` or `skipped` on a mandatory control; ID not in the
catalog; "below criticality threshold" or a non-legitimate exclusion reason;
listed both applied and not applied; waiver naming no satisfied compensating
control; matrix claiming `satisfied` where the gate reports `failed`/`skipped`.
Fail-closed cases: no matrix, missing file, empty catalog → `skipped`.

What Stage 5 does **not** verify:
- That a `satisfied` row is true. It never writes `satisfied` onto a control; it
  only rejects a `satisfied` the gate's own findings contradict. A control with
  no check claimed `satisfied` via a module is taken at its word.
- `applies_when` itself — prose judged at intake. Stage 5 checks only that an
  exclusion names a legitimate reason.
- That a waiver matches an `exceptions` entry on the control record. It checks
  only that the evidence names a compensating control that is `satisfied` and
  uncontradicted.
- The well-formedness rules in `control-record-schema.md` (authority marker,
  `kb_source`), the presence of all 8 deliverable sections, and the tier-0
  "must be resolved" rule for `recommended` controls.

With a complete matrix, Stage 5 now passes on `tier0-compliant`
(`PASS all 68 mandatory tier-0 controls resolved`). The gate still exits 1 there:
the remaining blockers are Checkov absent, no credentials for Stage 3, and five
conftest denials (`ZD-DAT-003`, `ZD-DEG-009`, `ZT-DAT-002`, `ZT-TEL-001`,
`ZT-WLD-005`) — the fixture is zero-downtime-compliant, not Zero Trust-compliant.
**The validator has still never returned exit 0 on any input**, but Stage 5 is
no longer a structural reason it cannot.

```sh
# reproduce (AWS config nulled so Stage 3 cannot pick up credentials)
AWS_CONFIG_FILE=/dev/null AWS_SHARED_CREDENTIALS_FILE=/dev/null \
  bash plugins/aws-architecture/skills/aws-solution-architect/tests/run.sh
```

---

## Terraform modules

Two modules, both pass `terraform validate` against the real AWS provider
schema — so resource types and argument names are correct.

**Both have been instantiated once, 2026-12-06,** in the Agensi demo
(`packaging/agensi/demo/terraform`): `private-tier` three times through
`for_each`, `ecs-canary` once at criticality 1. The plan succeeds and passes
conftest. No test suite asserts on that plan; it is a demo, not a fixture.

What that run did **not** exercise:

- The tier-0 branches of `ecs-canary`: the N-1 capacity arithmetic (at tier 1,
  `desired_count` is `baseline_count`, here 2) and the `target_group_health`
  block.
- The `private-tier` egress prefix-list rule (`count` is 0 when no prefix list
  is given).
- Any `validation` block rejecting a bad value. Valid values passed through them;
  none has been seen to fail.

---

## Retrieval

`kb_search.py` was tested against a **2-document** corpus. Exact-token matching
(`ZT-NET-014`, `0.0.0.0/0`) and domain filtering both verified.

Not tested: behaviour at realistic corpus size, BM25 parameter suitability
(`K1`/`B` are stock defaults, untuned against any corpus), phrase-boost false
positives, index rebuild on corpus change. Dense retrieval is documented as an
extension point and **is not implemented**.

---

## Summary: what you can and cannot say about this repository

**Supportable:**
- 96 controls, each citing a traceable upstream source ID.
- 22 controls enforced by an executable check.
- A validator whose Stage 1, 2, 4, and 5 demonstrably catch real defects, proven
  red/green against hand-written fixtures.
- That a deliverable omitting a mandatory control, or rendering one
  `recommended`, fails the gate (Stage 5).
- Three passing test suites.

**Not supportable without further work:**
- That every control's requirement text matches the AWS page it cites
  (~48 controls unconfirmed).
- That the catalog encodes anything proprietary (`kb_source` is 0 of 96).
- That a `satisfied` claim in the matrix is true where the gate has no check
  for it, or that a waiver matches a catalog `exceptions` entry (Stage 5 limits).
- That IAM analysis works (Stage 3 never executed).
- That every policy rule works against real plans (several are covered only by
  unit tests on hand-written plan JSON).
