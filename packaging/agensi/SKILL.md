---
name: aws-architecture
description: >
  Turns a solution concept into a validated AWS architecture — Terraform plus a
  traceable control-coverage matrix — backed by a 96-control Zero Trust and
  zero-downtime catalog and a validation gate that fails closed on anything it
  could not verify. Use whenever the user describes an AWS system to design,
  build, or review; asks for an architecture, landing zone, network design, or
  Terraform for AWS; or asks whether a design is secure, resilient, or
  production-ready.
---

# AWS Architecture (Zero Trust / Zero Downtime) — PREVIEW

> **Preview release (v0.3.1, pre-review).** The control catalog has not had
> human sign-off, and about half its controls cite AWS pages whose full text was
> not re-checked during authoring. Validator Stage 3 (IAM Access Analyzer) has
> never run, so **the validator has never returned a clean exit on any input.**
> Stage 5 checks that every mandatory control is resolved in the coverage
> matrix; it does not check that a claimed `satisfied` is true. Treat output as a
> well-grounded draft for human review, never as a compliance attestation.
> Read `VERIFICATION.md` in this folder for the full, measured account.
>
> Source, issues and updates: https://github.com/dpuig/aws-architecture-skills
> Licence: Apache-2.0. Not affiliated with or endorsed by Amazon Web Services.

## What is in this folder

| Path | Role |
|---|---|
| `skills/aws-solution-architect/` | Orchestrator — intake, control selection, generation, validate, repair. **Start here.** |
| `skills/aws-zero-trust/` | 53 controls, 12 OPA policies, 1 Terraform module |
| `skills/aws-zero-downtime/` | 43 controls, 5 OPA policies, 1 Terraform module |
| `scripts/preflight.sh` | Toolchain check — run before designing |
| `VERIFICATION.md` | What has and has not been verified |

All paths below are relative to the folder containing this file.

## How to run it

1. **Preflight first, every session.** Run `bash scripts/preflight.sh --json`
   and report the result to the user before designing anything:
   - `status: ok` → continue silently.
   - `status: degraded` → name each missing optional tool, what it would have
     verified, and its install command; then continue.
   - `status: fail` → a required tool is missing. Stop, give the install
     commands, and only continue if the user accepts unvalidated advice.
2. **Then follow `skills/aws-solution-architect/SKILL.md` exactly.** It loads
   the domain catalogs from `skills/aws-zero-trust/` and
   `skills/aws-zero-downtime/` on demand — read only the domain files the
   brief touches.
3. Draft the deliverable's control coverage matrix (§5) and controls-not-applied
   table (§6), then validate with
   `bash skills/aws-solution-architect/scripts/validate.sh <terraform-dir> --tier <0-2> --matrix <deliverable.md>`.
   It emits JSON keyed by control ID; repair and re-run until clean or until
   5 iterations, then report. Without `--matrix`, Stage 5 blocks the gate.

## What the user needs installed locally

| Tool | Required | Install (macOS) | Used for |
|---|---|---|---|
| `python3` | yes | preinstalled / `brew install python` | reports, retrieval, diagrams |
| `terraform` ≥ 1.9 | yes | `brew install hashicorp/tap/terraform` | validate, plan, plan JSON |
| `conftest` | yes | `brew install conftest` | the 17 OPA policies |
| `checkov` | no | `pip install checkov` | baseline coverage |
| `trivy` | no | `brew install trivy` | baseline coverage |
| `aws` CLI | no | `brew install awscli` | IAM Access Analyzer (Stage 3) |

A missing optional tool makes affected controls report `skipped`, and a
skipped check **blocks the gate exactly like a failure**. That is deliberate.

Optional: a curated knowledge base for retrieval, pointed to by `KB_ROOT`.
Without one, claims outside the catalog are marked `UNGROUNDED` rather than
answered from model recall.

## Non-negotiables (summary — the orchestrator has the full list)

- Never report a control `satisfied` without a module reference or a passing
  check. A skipped check is not a passing one.
- Never hand-draw the primary diagram; it is generated from the validated plan.
- Never pick a Region silently; use the labelled placeholder and keep the gate shut.
- **Never apply generated Terraform.** `terraform plan` runs with
  `-backend=false` and no credentials. Applying is a human decision.
