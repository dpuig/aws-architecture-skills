# Fixture deliverable: complete tier-0 coverage matrix

Synthetic. Evidence cells are placeholders; Stage 5 checks completeness,
not the truth of each claim. Rows marked `failed` mirror what Stage 2
reports against tests/reference-architectures/tier0-compliant, so the
matrix does not contradict the gate.

## 5. Control coverage matrix

| Control | Title | Tier | State | Evidence | Authority | KB source |
|---|---|---|---|---|---|---|
| ZD-DAT-003 | Backups are automated and retained | required | `failed` | conftest deny (Stage 2) | SRC-FIXTURE | — |
| ZT-DAT-002 | Encryption at rest is enforced, not merely enabled | required | `failed` | conftest deny (Stage 2) | SRC-FIXTURE | — |
| ZT-TEL-001 | Service and application logging is configured | required | `failed` | conftest deny (Stage 2) | SRC-FIXTURE | — |
| ZT-WLD-005 | Secrets are stored in a managed secret store | required | `failed` | conftest deny (Stage 2) | SRC-FIXTURE | — |
| ZD-TOP-003 | Static stability: capacity pre-provisioned for N-1 | required | `waived` | exception: capacity reservation deferred; compensating ZD-TOP-004 | SRC-FIXTURE | — |
| ZD-TOP-007 | Cell-based partitioning is evaluated and decided | recommended | `recommended` | no check defined | SRC-FIXTURE | — |
| ZT-NET-016 | Every security group rule carries a description | recommended | `recommended` | no check defined | SRC-FIXTURE | — |
| ZD-DAT-001 | Recovery objectives are defined | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-DAT-002 | Databases are Multi-AZ | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-DAT-004 | Backups are encrypted and access-controlled | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-DAT-005 | Recovery is periodically tested | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-DAT-006 | Schema changes follow expand/contract | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-DAT-007 | Replication lag is monitored against RPO | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-DAT-008 | All data needing backup is identified | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-DEG-001 | Target groups declare draining and health thresholds | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-DEG-002 | Client timeouts are set | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-DEG-003 | Retries are limited and use backoff with jitter | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-DEG-004 | Requests are throttled | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-DEG-006 | Fail fast; queues are bounded | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-DEP-001 | Deployments are automated | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-DEP-002 | Every deployment declares a rollback path | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-DEP-003 | Infrastructure is immutable | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-DEP-004 | Functional testing gates the pipeline | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-DEP-007 | Exposure is progressive and tier-appropriate | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-DEP-008 | Deployments touch one AZ at a time | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-DEP-009 | Promotion between stages is health-gated | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-DEP-011 | Deployment requires no maintenance window | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-TOP-001 | Workload spans multiple Availability Zones | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-TOP-002 | Single-location components have automated recovery | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-TOP-004 | Auto Scaling minimum survives loss of one AZ | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-TOP-005 | Recovery relies on the data plane, not the control plane | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-TOP-008 | Zonal impairment is detectable | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-TOP-010 | Multi-Region posture is explicit | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-TOP-011 | Failover targets healthy resources automatically | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZD-TOP-012 | An availability target is stated and architected to | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-DAT-001 | Data is classified before it is stored | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-DAT-003 | Key management is deliberate | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-DAT-005 | Access control is enforced at the resource | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-DAT-006 | Encryption in transit is enforced | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-DAT-007 | Certificates are centrally managed | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-IDN-001 | Human access uses federated temporary credentials | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-IDN-002 | A centralized identity provider is authoritative | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-IDN-003 | Phishing-resistant MFA where IAM users remain | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-IDN-004 | Root user credentials are protected and unused | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-IDN-005 | No long-term access keys without a recorded use case | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-IDN-006 | Policies grant least privilege | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-IDN-009 | Public and cross-account access is analyzed | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-IDN-010 | Organization-wide permission guardrails exist | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-IDN-012 | An emergency access path is defined and tested | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-IDN-013 | Access follows identity lifecycle | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-NET-001 | Network layers defined by trust boundary | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-NET-003 | Internet egress centralized and inspected | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-NET-004 | Traffic between layers explicitly authorized | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-NET-009 | Application access evaluated per request | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-NET-010 | AWS service access via VPC endpoints | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-NET-013 | Network protection applied by automation | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-NET-014 | Private-tier subnets deny unrestricted ingress | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-NET-015 | Subnets do not auto-assign public IPs | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-NET-021 | Non-HTTP public exposure is firewall-inspected | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-TEL-002 | Logs land in a standardized, tamper-resistant location | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-TEL-003 | Security alerts are correlated and enriched | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-TEL-005 | Configuration change is detected, not assumed | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-TEL-006 | Authorization decisions are observable | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-WLD-001 | AWS-hosted workloads use instance or task roles | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-WLD-002 | External workloads use certificate-based federation | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-WLD-003 | CI/CD authenticates via OIDC, not stored keys | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-WLD-004 | Each workload has its own identity | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |
| ZT-WLD-007 | Workload credentials are short-lived | required | `satisfied` | fixture evidence | SRC-FIXTURE | — |

## 6. Controls not applied

| Control | Reason | Detail |
|---|---|---|
| ZT-NET-002 | `applies_when` not met | Single VPC, single account |
| ZT-WLD-008 | `applies_when` not met | No container orchestrator with pods (ECS on EC2 only) |

## 7. Validation report

none
