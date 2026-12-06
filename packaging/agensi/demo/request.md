# Demo request

Brief given to the `aws-solution-architect` skill, verbatim:

> A customer-facing REST API on ECS Fargate behind an ALB, with an Aurora PostgreSQL database holding PII. Tier 1 criticality, us-east-1, two AZs minimum. Deploys happen weekly and must not cause downtime.

Run: preflight, generate the Terraform, run `validate.sh --matrix`, produce the full deliverable. The result is in `result.md`, unedited; the Terraform is in `terraform/`.
