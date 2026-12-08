# Agensi listing: example session

Text for the listing's two example-session fields. Every figure is taken from
`result.md` in this folder, which is the unedited output of one real run.
If you re-run the demo, regenerate this file from the new run.

## The request (what the buyer types)

A customer-facing REST API on ECS Fargate behind an ALB, with an Aurora PostgreSQL database holding PII. Tier 1 criticality, us-east-1, two AZs minimum. Deploys happen weekly and must not cause downtime.

## The result (what your agent delivers)

## Summary

I designed the API and generated Terraform for it, then ran the validation gate. **The gate fails (exit 1).** All 29 policy rules pass. It fails because 33 controls that tier 1 makes mandatory have no automated check, and because two scanners and the IAM analysis could not run here.

| Metric | Result |
|---|---|
| Terraform plan | 72 resources, us-east-1, 2 AZs; never applied |
| Policy-as-code (Stage 2) | 29 rules, 0 violations |
| Controls satisfied, with evidence | 20 |
| Recommended only (no check exists) | 33 |
| Skipped (could not verify) | 1, ZT-IDN-009: no AWS credentials |
| Deliberately not applied, with reason | 10 |

## Architecture

Requests enter at CloudFront with AWS WAF (a per-IP rate limit and the common rule set) and reach an **internal** ALB through a CloudFront VPC origin. Nothing in the VPC has a public address. Fargate tasks deploy as a rolling canary with automatic rollback. Aurora PostgreSQL runs a writer and a reader in different AZs, encrypted with a customer-managed key, with TLS enforced and IAM database authentication, so the app holds no DB password. There is no NAT gateway: AWS APIs are reached through VPC endpoints.

The network has three private tiers (ingress, app, data), each with its own default-deny security group. Every rule references a peer security group or a managed prefix list, never a CIDR.

## Validation report

```
Stage 1  Terraform syntax and plan   PASS  (72 resources)
Stage 2  Policy-as-code              PASS  (29 rules, 0 violations)
         Checkov / Trivy             SKIP  not installed
Stage 3  IAM analysis                SKIP  no credentials: ZT-IDN-009 unverified
Stage 4  Zero-downtime invariants    PASS
Stage 5  Output contract             FAIL  33 mandatory controls only "recommended"
```

## What I could not verify

- **33 mandatory controls have no executable check**, so they can only be `recommended`, and the gate rejects that. Several are implemented anyway: VPC endpoints, peer-SG-only rules, a customer-managed key with rotation, WAF rate limiting, and 15-minute IAM DB tokens. Nothing verifies them. Closing this needs checks in the catalog, or a recorded waiver per control.
- **The brief gives no RPO, RTO or availability target**, so ZD-DAT-001 and ZD-TOP-012 are open. Backups are 14 days with point-in-time restore, but they aren't sized to an objective.
- **PII without a named regime.** If it falls under GDPR, HIPAA or PCI, this workload is tier 0, not tier 1. I flagged this and did not resolve it.

The full deliverable has the coverage matrix keyed by control ID, the reasons for every control not applied, and Mermaid and ASCII diagrams generated from `plan.json`.
