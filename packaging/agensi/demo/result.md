# Customer API on ECS Fargate and Aurora PostgreSQL

## 1. Header

```
Catalog version:        0.1.0 (pre-review: no control has human sign-off)
Generated:              2026-12-06
Criticality tier:       1
Region:                 us-east-1
Validator:              FAIL (not converged: no design change can clear the remaining blockers, see §7)
Degraded preconditions: checkov and trivy not installed (Stage 2 baseline unverified);
                        no AWS credentials (Stage 3 IAM Access Analyzer did not run);
                        KB_ROOT unset (no curated retrieval corpus; claims outside the catalog are UNGROUNDED)
```

## 2. Intake summary

```yaml
name: "Customer-facing REST API"
description: >
  A customer-facing REST API on ECS Fargate behind an ALB, with an Aurora
  PostgreSQL database holding PII. Tier 1 criticality, us-east-1, two AZs
  minimum. Deploys happen weekly and must not cause downtime.
date: 2026-12-06
criticality: 1
criticality_reason: "Stated in the brief. See A2: PII under a named regime would make this tier 0."
data_classification: internal-pii
compliance_regimes: []            # A2
account_model: single-account     # A3
regions: [us-east-1]
will_be_applied: false
compute: [ecs-fargate]
datastores: [aurora]
exposure: public-internet
consumers: [third-party]          # A1
protocols: [https]
rpo: null                         # A4
rto: null                         # A4
release_frequency: weekly
maintenance_window: null          # treated as zero-downtime required
```

### Assumptions

The brief did not settle these. Each one is a premise the design rests on; challenge any of them and the affected controls change.

| # | Field | Value used | Why it matters |
|---|---|---|---|
| A1 | `exposure`, `consumers` | Public internet, consumed by customers' applications | Public exposure is served through CloudFront with WAF; the ALB is internal |
| A2 | `compliance_regimes` | None named | PII under a named regime (GDPR, HIPAA, PCI) meets the tier-0 test in `tier-model.md`. The brief says tier 1; this conflict is surfaced, not resolved |
| A3 | `account_model` | Single account | Org-level guardrails (ZT-IDN-010) and IP planning (ZT-NET-002) are excluded on this basis |
| A4 | `rpo`, `rto` | Not stated | Required at tier 1. Backups are 14 days with point-in-time restore, but no objective is architected to (ZD-DAT-001) |
| A5 | Availability target | Not stated | ZD-TOP-012 cannot be met without one |
| A6 | Account ID, hostname | `111122223333`, `api.example.com` | Planning placeholders in `variables.tf`; replace before any apply |
| A7 | Outbound internet | The API calls no third-party services | No NAT gateway; AWS APIs through VPC endpoints. A third-party dependency needs an inspected egress path (ZT-NET-003) |
| A8 | CI/CD | Not named | Pipeline controls (ZD-DEP-001, -004, -009, ZT-WLD-003) stay advice |

## 3. Architecture

Requests enter at **CloudFront** with an **AWS WAF** web ACL (per-IP rate limit, AWS common rule set), and reach an **internal Application Load Balancer** through a **CloudFront VPC origin**. Nothing in the VPC has a public address. The ALB forwards HTTPS to **ECS Fargate** tasks running the API, deployed with a canary-shaped rolling update and automatic circuit-breaker rollback (module `ecs-canary`). Tasks authenticate to **Aurora PostgreSQL** with IAM database authentication, so the application holds no database password. Aurora runs a writer and a reader in different AZs, encrypted with a customer-managed KMS key, with TLS enforced (`rds.force_ssl=1`). There is no NAT gateway: image pulls, logs and key operations go through VPC endpoints.

**Trust boundaries.** Three private tiers, each built by the `private-tier` module with its own default-deny security group:

| Tier | Subnets | Holds | Ingress allowed from |
|---|---|---|---|
| ingress | 10.40.0.0/24, 10.40.1.0/24 | Internal ALB | CloudFront origin-facing prefix list, TCP 443 |
| app | 10.40.10.0/24, 10.40.11.0/24 | Fargate tasks, interface endpoints | ingress tier SG, TCP 8443 |
| data | 10.40.20.0/24, 10.40.21.0/24 | Aurora instances | app tier SG, TCP 5432 |

Every rule references a peer security group or a managed prefix list, never a CIDR, and every rule is described.

**Failure domains.** Two AZs, us-east-1a and us-east-1b. Each tier has one subnet and one route table per AZ, so one AZ can be evacuated without touching the other. The ECS service runs at least 2 tasks (autoscaling 2 to 8 on CPU) with cross-zone load balancing. Aurora fails over to the reader in the other AZ. The Aurora writer is the one component confined to a single AZ at any moment; its recovery is Aurora's managed failover, not something this plan tests (ZD-TOP-002).

**The internet gateway.** CloudFront VPC origins require an internet gateway attached to the VPC, even though it carries no traffic and no route table points at it. AWS documents this: "You need to add an internet gateway to the VPC that has your VPC origin resources." It is tagged `Tier=edge` and nothing routes to it, which is what ZT-NET-003 checks: an unrouted IGW carries no egress. There is no NAT gateway.

### Architecture diagram (generated)

Generated by `render_diagram.py` from `plan.json`, unedited.

The ALB, the ECS service and the interface endpoints span both AZs of their tier, which is why each subnet reads "no resources placed here": nothing is pinned to a single subnet. Under *Placement unknown at plan time*:

- **Aurora instances.** Each names its AZ, but reaches the VPC only through the cluster's subnet group, which the plan does not link to the instance.
- **Route-table associations.** Each is indexed by `each.key` inside the `private-tier` module, and plan.json keeps the collection but not the key, so which subnet each one attaches to is not recoverable from the plan. They are left unplaced rather than drawn across both AZs.

```mermaid
flowchart TB
  subgraph reg["Region: us-east-1"]
    subgraph n_aws_vpc_main["VPC aws_vpc.main - 10.40.0.0/16"]
      subgraph n_aws_vpc_mainus_east_1a["AZ us-east-1a"]
        subgraph n_module_tier_app_aws_subnet_this_a["subnet module.tier('app').aws_subnet.this('a') (private) 10.40.10.0/24"]
          n_module_tier_app_aws_subnet_this_a_empty_0["(no resources placed here)"]
        end
        subgraph n_module_tier_data_aws_subnet_this_a["subnet module.tier('data').aws_subnet.this('a') (private) 10.40.20.0/24"]
          n_module_tier_data_aws_subnet_this_a_empty_1["(no resources placed here)"]
        end
        subgraph n_module_tier_ingress_aws_subnet_this_a["subnet module.tier('ingress').aws_subnet.this('a') (private) 10.40.0.0/24"]
          n_module_tier_ingress_aws_subnet_this_a_empty_2["(no resources placed here)"]
        end
      end
      subgraph n_aws_vpc_mainus_east_1b["AZ us-east-1b"]
        subgraph n_module_tier_app_aws_subnet_this_b["subnet module.tier('app').aws_subnet.this('b') (private) 10.40.11.0/24"]
          n_module_tier_app_aws_subnet_this_b_empty_3["(no resources placed here)"]
        end
        subgraph n_module_tier_data_aws_subnet_this_b["subnet module.tier('data').aws_subnet.this('b') (private) 10.40.21.0/24"]
          n_module_tier_data_aws_subnet_this_b_empty_4["(no resources placed here)"]
        end
        subgraph n_module_tier_ingress_aws_subnet_this_b["subnet module.tier('ingress').aws_subnet.this('b') (private) 10.40.1.0/24"]
          n_module_tier_ingress_aws_subnet_this_b_empty_5["(no resources placed here)"]
        end
      end
      subgraph n_aws_vpc_main_span["Spans AZs"]
        n_aws_db_subnet_group_db_6["aws_db_subnet_group.db -> us-east-1a, us-east-1b"]
        n_aws_lb_api_7["aws_lb.api  (application, internal) -> us-east-1a, us-east-1b"]
        n_aws_vpc_endpoint_interface_ecr_api_8["aws_vpc_endpoint.interface('ecr.api') -> us-east-1a, us-east-1b"]
        n_aws_vpc_endpoint_interface_ecr_dkr_9["aws_vpc_endpoint.interface('ecr.dkr') -> us-east-1a, us-east-1b"]
        n_aws_vpc_endpoint_interface_kms_10["aws_vpc_endpoint.interface('kms') -> us-east-1a, us-east-1b"]
        n_aws_vpc_endpoint_interface_logs_11["aws_vpc_endpoint.interface('logs') -> us-east-1a, us-east-1b"]
        n_module_api_service_aws_ecs_service_this_12["module.api_service.aws_ecs_service.this  (desired count 2) -> us-east-1a, us-east-1b"]
      end
      subgraph n_aws_vpc_main_scoped["VPC-scoped"]
        n_aws_flow_log_vpc_13["aws_flow_log.vpc"]
        n_aws_internet_gateway_vpc_origin_14["aws_internet_gateway.vpc_origin"]
        n_aws_security_group_endpoints_15["aws_security_group.endpoints"]
        n_aws_vpc_endpoint_s3_16["aws_vpc_endpoint.s3"]
        n_module_api_service_aws_lb_target_group_this_17["module.api_service.aws_lb_target_group.this  (HTTPS:8443)"]
        n_module_tier_app_aws_route_table_this_a_18["module.tier('app').aws_route_table.this('a')"]
        n_module_tier_app_aws_route_table_this_b_19["module.tier('app').aws_route_table.this('b')"]
        n_module_tier_app_aws_security_group_this_20["module.tier('app').aws_security_group.this"]
        n_module_tier_data_aws_route_table_this_a_21["module.tier('data').aws_route_table.this('a')"]
        n_module_tier_data_aws_route_table_this_b_22["module.tier('data').aws_route_table.this('b')"]
        n_module_tier_data_aws_security_group_this_23["module.tier('data').aws_security_group.this"]
        n_module_tier_ingress_aws_route_table_this_a_24["module.tier('ingress').aws_route_table.this('a')"]
        n_module_tier_ingress_aws_route_table_this_b_25["module.tier('ingress').aws_route_table.this('b')"]
        n_module_tier_ingress_aws_security_group_this_26["module.tier('ingress').aws_security_group.this"]
      end
    end
    subgraph regional["Regional / not VPC-bound"]
      n_aws_acm_certificate_api_27["aws_acm_certificate.api"]
      n_aws_appautoscaling_policy_api_cpu_28["aws_appautoscaling_policy.api_cpu"]
      n_aws_appautoscaling_target_api_29["aws_appautoscaling_target.api"]
      n_aws_cloudfront_distribution_api_30["aws_cloudfront_distribution.api"]
      n_aws_cloudfront_vpc_origin_alb_31["aws_cloudfront_vpc_origin.alb"]
      n_aws_cloudwatch_log_group_app_32["aws_cloudwatch_log_group.app"]
      n_aws_cloudwatch_log_group_flow_33["aws_cloudwatch_log_group.flow"]
      n_aws_ecr_repository_app_34["aws_ecr_repository.app"]
      n_aws_ecs_cluster_main_35["aws_ecs_cluster.main"]
      n_aws_ecs_task_definition_api_36["aws_ecs_task_definition.api"]
      n_aws_iam_role_execution_37["aws_iam_role.execution"]
      n_aws_iam_role_flow_logs_38["aws_iam_role.flow_logs"]
      n_aws_iam_role_task_39["aws_iam_role.task"]
      n_aws_iam_role_policy_execution_40["aws_iam_role_policy.execution"]
      n_aws_iam_role_policy_flow_logs_41["aws_iam_role_policy.flow_logs"]
      n_aws_iam_role_policy_task_42["aws_iam_role_policy.task"]
      n_aws_kms_key_data_43["aws_kms_key.data"]
      n_aws_lb_listener_https_44["aws_lb_listener.https"]
      n_aws_rds_cluster_db_45["aws_rds_cluster.db  (aurora-postgresql, multi-AZ)"]
      n_aws_rds_cluster_parameter_group_db_46["aws_rds_cluster_parameter_group.db"]
      n_aws_s3_bucket_alb_logs_47["aws_s3_bucket.alb_logs"]
      n_aws_s3_bucket_lifecycle_configuration_alb_logs_48["aws_s3_bucket_lifecycle_configuration.alb_logs"]
      n_aws_s3_bucket_ownership_controls_alb_logs_49["aws_s3_bucket_ownership_controls.alb_logs"]
      n_aws_s3_bucket_policy_alb_logs_50["aws_s3_bucket_policy.alb_logs"]
      n_aws_s3_bucket_public_access_block_alb_logs_51["aws_s3_bucket_public_access_block.alb_logs"]
      n_aws_s3_bucket_server_side_encryption_configuration_alb_logs_52["aws_s3_bucket_server_side_encryption_configuration.alb_logs"]
      n_aws_s3_bucket_versioning_alb_logs_53["aws_s3_bucket_versioning.alb_logs"]
      n_aws_vpc_security_group_egress_rule_alb_to_app_54["aws_vpc_security_group_egress_rule.alb_to_app"]
      n_aws_vpc_security_group_egress_rule_app_to_db_55["aws_vpc_security_group_egress_rule.app_to_db"]
      n_aws_vpc_security_group_egress_rule_app_to_endpoints_56["aws_vpc_security_group_egress_rule.app_to_endpoints"]
      n_aws_vpc_security_group_egress_rule_app_to_s3_57["aws_vpc_security_group_egress_rule.app_to_s3"]
      n_aws_vpc_security_group_ingress_rule_alb_from_cloudfront_58["aws_vpc_security_group_ingress_rule.alb_from_cloudfront"]
      n_aws_vpc_security_group_ingress_rule_app_from_alb_59["aws_vpc_security_group_ingress_rule.app_from_alb"]
      n_aws_vpc_security_group_ingress_rule_db_from_app_60["aws_vpc_security_group_ingress_rule.db_from_app"]
      n_aws_vpc_security_group_ingress_rule_endpoints_from_app_61["aws_vpc_security_group_ingress_rule.endpoints_from_app"]
      n_aws_wafv2_web_acl_api_62["aws_wafv2_web_acl.api"]
    end
  end
  subgraph unknown["(!) Placement unknown at plan time"]
    n_aws_rds_cluster_instance_db_a_63["aws_rds_cluster_instance.db('a')"]
    n_aws_rds_cluster_instance_db_b_64["aws_rds_cluster_instance.db('b')"]
    n_module_tier_app_aws_route_table_association_this_a_65["module.tier('app').aws_route_table_association.this('a')"]
    n_module_tier_app_aws_route_table_association_this_b_66["module.tier('app').aws_route_table_association.this('b')"]
    n_module_tier_data_aws_route_table_association_this_a_67["module.tier('data').aws_route_table_association.this('a')"]
    n_module_tier_data_aws_route_table_association_this_b_68["module.tier('data').aws_route_table_association.this('b')"]
    n_module_tier_ingress_aws_route_table_association_this_a_69["module.tier('ingress').aws_route_table_association.this('a')"]
    n_module_tier_ingress_aws_route_table_association_this_b_70["module.tier('ingress').aws_route_table_association.this('b')"]
  end
  n_aws_appautoscaling_policy_api_cpu_28 -->|resource_id| n_aws_appautoscaling_target_api_29
  n_aws_appautoscaling_policy_api_cpu_28 -->|scalable_dimension| n_aws_appautoscaling_target_api_29
  n_aws_appautoscaling_policy_api_cpu_28 -->|service_namespace| n_aws_appautoscaling_target_api_29
  n_aws_appautoscaling_target_api_29 -->|resource_id| n_aws_ecs_cluster_main_35
  n_aws_appautoscaling_target_api_29 -->|resource_id| n_module_api_service_aws_ecs_service_this_12
  n_aws_cloudfront_distribution_api_30 -->|origin| n_aws_lb_api_7
  n_aws_cloudfront_distribution_api_30 -->|origin| n_aws_cloudfront_vpc_origin_alb_31
  n_aws_cloudfront_distribution_api_30 -->|viewer_certificate| n_aws_acm_certificate_api_27
  n_aws_cloudfront_distribution_api_30 -->|web_acl_id| n_aws_wafv2_web_acl_api_62
  n_aws_cloudfront_vpc_origin_alb_31 -->|vpc_origin_endpoint_config| n_aws_lb_api_7
  n_aws_cloudwatch_log_group_app_32 -->|kms_key_id| n_aws_kms_key_data_43
  n_aws_cloudwatch_log_group_flow_33 -->|kms_key_id| n_aws_kms_key_data_43
  n_aws_ecr_repository_app_34 -->|encryption_configuration| n_aws_kms_key_data_43
  n_aws_ecs_task_definition_api_36 -->|container_definitions| n_aws_ecr_repository_app_34
  n_aws_ecs_task_definition_api_36 -->|container_definitions| n_aws_rds_cluster_db_45
  n_aws_ecs_task_definition_api_36 -->|container_definitions| n_aws_cloudwatch_log_group_app_32
  n_aws_ecs_task_definition_api_36 -->|execution_role_arn| n_aws_iam_role_execution_37
  n_aws_ecs_task_definition_api_36 -->|task_role_arn| n_aws_iam_role_task_39
  n_aws_flow_log_vpc_13 -->|iam_role_arn| n_aws_iam_role_flow_logs_38
  n_aws_flow_log_vpc_13 -->|log_destination| n_aws_cloudwatch_log_group_flow_33
  n_aws_iam_role_policy_execution_40 -->|policy| n_aws_ecr_repository_app_34
  n_aws_iam_role_policy_execution_40 -->|policy| n_aws_cloudwatch_log_group_app_32
  n_aws_iam_role_policy_execution_40 -->|role| n_aws_iam_role_execution_37
  n_aws_iam_role_policy_flow_logs_41 -->|policy| n_aws_cloudwatch_log_group_flow_33
  n_aws_iam_role_policy_flow_logs_41 -->|role| n_aws_iam_role_flow_logs_38
  n_aws_iam_role_policy_task_42 -->|role| n_aws_iam_role_task_39
  n_aws_lb_api_7 -->|access_logs| n_aws_s3_bucket_alb_logs_47
  n_aws_lb_api_7 -->|security_groups| n_module_tier_ingress_aws_security_group_this_26
  n_aws_lb_listener_https_44 -->|certificate_arn| n_aws_acm_certificate_api_27
  n_aws_lb_listener_https_44 -->|default_action| n_module_api_service_aws_lb_target_group_this_17
  n_aws_lb_listener_https_44 -->|load_balancer_arn| n_aws_lb_api_7
  n_aws_rds_cluster_db_45 -->|db_cluster_parameter_group_name| n_aws_rds_cluster_parameter_group_db_46
  n_aws_rds_cluster_db_45 -->|db_subnet_group_name| n_aws_db_subnet_group_db_6
  n_aws_rds_cluster_db_45 -->|kms_key_id| n_aws_kms_key_data_43
  n_aws_rds_cluster_db_45 -->|master_user_secret_kms_key_id| n_aws_kms_key_data_43
  n_aws_rds_cluster_db_45 -->|vpc_security_group_ids| n_module_tier_data_aws_security_group_this_23
  n_aws_rds_cluster_instance_db_a_63 -->|cluster_identifier| n_aws_rds_cluster_db_45
  n_aws_rds_cluster_instance_db_a_63 -->|engine| n_aws_rds_cluster_db_45
  n_aws_rds_cluster_instance_db_a_63 -->|engine_version| n_aws_rds_cluster_db_45
  n_aws_rds_cluster_instance_db_a_63 -->|performance_insights_kms_key_id| n_aws_kms_key_data_43
  n_aws_rds_cluster_instance_db_b_64 -->|cluster_identifier| n_aws_rds_cluster_db_45
  n_aws_rds_cluster_instance_db_b_64 -->|engine| n_aws_rds_cluster_db_45
  n_aws_rds_cluster_instance_db_b_64 -->|engine_version| n_aws_rds_cluster_db_45
  n_aws_rds_cluster_instance_db_b_64 -->|performance_insights_kms_key_id| n_aws_kms_key_data_43
  n_aws_s3_bucket_lifecycle_configuration_alb_logs_48 -->|bucket| n_aws_s3_bucket_alb_logs_47
  n_aws_s3_bucket_ownership_controls_alb_logs_49 -->|bucket| n_aws_s3_bucket_alb_logs_47
  n_aws_s3_bucket_policy_alb_logs_50 -->|bucket| n_aws_s3_bucket_alb_logs_47
  n_aws_s3_bucket_policy_alb_logs_50 -->|policy| n_aws_s3_bucket_alb_logs_47
  n_aws_s3_bucket_public_access_block_alb_logs_51 -->|bucket| n_aws_s3_bucket_alb_logs_47
  n_aws_s3_bucket_server_side_encryption_configuration_alb_logs_52 -->|bucket| n_aws_s3_bucket_alb_logs_47
  n_aws_s3_bucket_versioning_alb_logs_53 -->|bucket| n_aws_s3_bucket_alb_logs_47
  n_aws_vpc_endpoint_interface_ecr_api_8 -->|security_group_ids| n_aws_security_group_endpoints_15
  n_aws_vpc_endpoint_interface_ecr_dkr_9 -->|security_group_ids| n_aws_security_group_endpoints_15
  n_aws_vpc_endpoint_interface_kms_10 -->|security_group_ids| n_aws_security_group_endpoints_15
  n_aws_vpc_endpoint_interface_logs_11 -->|security_group_ids| n_aws_security_group_endpoints_15
  n_aws_vpc_endpoint_s3_16 -->|route_table_ids| n_module_tier_app_aws_route_table_this_a_18
  n_aws_vpc_endpoint_s3_16 -->|route_table_ids| n_module_tier_app_aws_route_table_this_b_19
  n_aws_vpc_security_group_egress_rule_alb_to_app_54 -->|referenced_security_group_id| n_module_tier_app_aws_security_group_this_20
  n_aws_vpc_security_group_egress_rule_alb_to_app_54 -->|security_group_id| n_module_tier_ingress_aws_security_group_this_26
  n_aws_vpc_security_group_egress_rule_app_to_db_55 -->|referenced_security_group_id| n_module_tier_data_aws_security_group_this_23
  n_aws_vpc_security_group_egress_rule_app_to_db_55 -->|security_group_id| n_module_tier_app_aws_security_group_this_20
  n_aws_vpc_security_group_egress_rule_app_to_endpoints_56 -->|referenced_security_group_id| n_aws_security_group_endpoints_15
  n_aws_vpc_security_group_egress_rule_app_to_endpoints_56 -->|security_group_id| n_module_tier_app_aws_security_group_this_20
  n_aws_vpc_security_group_egress_rule_app_to_s3_57 -->|prefix_list_id| n_aws_vpc_endpoint_s3_16
  n_aws_vpc_security_group_egress_rule_app_to_s3_57 -->|security_group_id| n_module_tier_app_aws_security_group_this_20
  n_aws_vpc_security_group_ingress_rule_alb_from_cloudfront_58 -->|security_group_id| n_module_tier_ingress_aws_security_group_this_26
  n_aws_vpc_security_group_ingress_rule_app_from_alb_59 -->|referenced_security_group_id| n_module_tier_ingress_aws_security_group_this_26
  n_aws_vpc_security_group_ingress_rule_app_from_alb_59 -->|security_group_id| n_module_tier_app_aws_security_group_this_20
  n_aws_vpc_security_group_ingress_rule_db_from_app_60 -->|referenced_security_group_id| n_module_tier_app_aws_security_group_this_20
  n_aws_vpc_security_group_ingress_rule_db_from_app_60 -->|security_group_id| n_module_tier_data_aws_security_group_this_23
  n_aws_vpc_security_group_ingress_rule_endpoints_from_app_61 -->|referenced_security_group_id| n_module_tier_app_aws_security_group_this_20
  n_aws_vpc_security_group_ingress_rule_endpoints_from_app_61 -->|security_group_id| n_aws_security_group_endpoints_15
  n_module_api_service_aws_ecs_service_this_12 -->|cluster| n_aws_ecs_cluster_main_35
  n_module_api_service_aws_ecs_service_this_12 -->|load_balancer| n_module_api_service_aws_lb_target_group_this_17
  n_module_api_service_aws_ecs_service_this_12 -->|network_configuration| n_module_tier_app_aws_security_group_this_20
  n_module_api_service_aws_ecs_service_this_12 -->|task_definition| n_aws_ecs_task_definition_api_36
  classDef res fill:#eef4ff,stroke:#5b7fbd,color:#12263f;
  classDef unk fill:#fff4e5,stroke:#c47f17,color:#4a3208,stroke-dasharray:4 3;
  classDef empty fill:#f6f6f6,stroke:#bbbbbb,color:#666666,stroke-dasharray:2 2;
  class n_aws_db_subnet_group_db_6,n_aws_lb_api_7,n_aws_vpc_endpoint_interface_ecr_api_8,n_aws_vpc_endpoint_interface_ecr_dkr_9,n_aws_vpc_endpoint_interface_kms_10,n_aws_vpc_endpoint_interface_logs_11,n_module_api_service_aws_ecs_service_this_12,n_aws_flow_log_vpc_13,n_aws_internet_gateway_vpc_origin_14,n_aws_security_group_endpoints_15,n_aws_vpc_endpoint_s3_16,n_module_api_service_aws_lb_target_group_this_17,n_module_tier_app_aws_route_table_this_a_18,n_module_tier_app_aws_route_table_this_b_19,n_module_tier_app_aws_security_group_this_20,n_module_tier_data_aws_route_table_this_a_21,n_module_tier_data_aws_route_table_this_b_22,n_module_tier_data_aws_security_group_this_23,n_module_tier_ingress_aws_route_table_this_a_24,n_module_tier_ingress_aws_route_table_this_b_25,n_module_tier_ingress_aws_security_group_this_26,n_aws_acm_certificate_api_27,n_aws_appautoscaling_policy_api_cpu_28,n_aws_appautoscaling_target_api_29,n_aws_cloudfront_distribution_api_30,n_aws_cloudfront_vpc_origin_alb_31,n_aws_cloudwatch_log_group_app_32,n_aws_cloudwatch_log_group_flow_33,n_aws_ecr_repository_app_34,n_aws_ecs_cluster_main_35,n_aws_ecs_task_definition_api_36,n_aws_iam_role_execution_37,n_aws_iam_role_flow_logs_38,n_aws_iam_role_task_39,n_aws_iam_role_policy_execution_40,n_aws_iam_role_policy_flow_logs_41,n_aws_iam_role_policy_task_42,n_aws_kms_key_data_43,n_aws_lb_listener_https_44,n_aws_rds_cluster_db_45,n_aws_rds_cluster_parameter_group_db_46,n_aws_s3_bucket_alb_logs_47,n_aws_s3_bucket_lifecycle_configuration_alb_logs_48,n_aws_s3_bucket_ownership_controls_alb_logs_49,n_aws_s3_bucket_policy_alb_logs_50,n_aws_s3_bucket_public_access_block_alb_logs_51,n_aws_s3_bucket_server_side_encryption_configuration_alb_logs_52,n_aws_s3_bucket_versioning_alb_logs_53,n_aws_vpc_security_group_egress_rule_alb_to_app_54,n_aws_vpc_security_group_egress_rule_app_to_db_55,n_aws_vpc_security_group_egress_rule_app_to_endpoints_56,n_aws_vpc_security_group_egress_rule_app_to_s3_57,n_aws_vpc_security_group_ingress_rule_alb_from_cloudfront_58,n_aws_vpc_security_group_ingress_rule_app_from_alb_59,n_aws_vpc_security_group_ingress_rule_db_from_app_60,n_aws_vpc_security_group_ingress_rule_endpoints_from_app_61,n_aws_wafv2_web_acl_api_62 res;
  class n_aws_rds_cluster_instance_db_a_63,n_aws_rds_cluster_instance_db_b_64,n_module_tier_app_aws_route_table_association_this_a_65,n_module_tier_app_aws_route_table_association_this_b_66,n_module_tier_data_aws_route_table_association_this_a_67,n_module_tier_data_aws_route_table_association_this_b_68,n_module_tier_ingress_aws_route_table_association_this_a_69,n_module_tier_ingress_aws_route_table_association_this_b_70 unk;
  class n_module_tier_app_aws_subnet_this_a_empty_0,n_module_tier_data_aws_subnet_this_a_empty_1,n_module_tier_ingress_aws_subnet_this_a_empty_2,n_module_tier_app_aws_subnet_this_b_empty_3,n_module_tier_data_aws_subnet_this_b_empty_4,n_module_tier_ingress_aws_subnet_this_b_empty_5 empty;
```

```
Region: us-east-1
========================================
  (default of var.aws_region)

VPC aws_vpc.main  10.40.0.0/16
  +- AZ us-east-1a
  |  +- subnet module.tier["app"].aws_subnet.this["a"]  private  10.40.10.0/24
  |  |    (no resources placed here)
  |  +- subnet module.tier["data"].aws_subnet.this["a"]  private  10.40.20.0/24
  |  |    (no resources placed here)
  |  +- subnet module.tier["ingress"].aws_subnet.this["a"]  private  10.40.0.0/24
  |  |    (no resources placed here)
  +- AZ us-east-1b
  |  +- subnet module.tier["app"].aws_subnet.this["b"]  private  10.40.11.0/24
  |  |    (no resources placed here)
  |  +- subnet module.tier["data"].aws_subnet.this["b"]  private  10.40.21.0/24
  |  |    (no resources placed here)
  |  +- subnet module.tier["ingress"].aws_subnet.this["b"]  private  10.40.1.0/24
  |  |    (no resources placed here)
  +- spans AZs us-east-1a, us-east-1b
  |    - aws_db_subnet_group.db
  +- spans AZs us-east-1a, us-east-1b
  |    - aws_lb.api  [application, internal]
  +- spans AZs us-east-1a, us-east-1b
  |    - aws_vpc_endpoint.interface["ecr.api"]
  +- spans AZs us-east-1a, us-east-1b
  |    - aws_vpc_endpoint.interface["ecr.dkr"]
  +- spans AZs us-east-1a, us-east-1b
  |    - aws_vpc_endpoint.interface["kms"]
  +- spans AZs us-east-1a, us-east-1b
  |    - aws_vpc_endpoint.interface["logs"]
  +- spans AZs us-east-1a, us-east-1b
  |    - module.api_service.aws_ecs_service.this  [desired count 2]
  +- VPC-scoped
  |    - aws_flow_log.vpc
  |    - aws_internet_gateway.vpc_origin
  |    - aws_security_group.endpoints
  |    - aws_vpc_endpoint.s3
  |    - module.api_service.aws_lb_target_group.this  [HTTPS:8443]
  |    - module.tier["app"].aws_route_table.this["a"]
  |    - module.tier["app"].aws_route_table.this["b"]
  |    - module.tier["app"].aws_security_group.this
  |    - module.tier["data"].aws_route_table.this["a"]
  |    - module.tier["data"].aws_route_table.this["b"]
  |    - module.tier["data"].aws_security_group.this
  |    - module.tier["ingress"].aws_route_table.this["a"]
  |    - module.tier["ingress"].aws_route_table.this["b"]
  |    - module.tier["ingress"].aws_security_group.this

Regional / not VPC-bound
  - aws_acm_certificate.api
  - aws_appautoscaling_policy.api_cpu
  - aws_appautoscaling_target.api
  - aws_cloudfront_distribution.api
  - aws_cloudfront_vpc_origin.alb
  - aws_cloudwatch_log_group.app
  - aws_cloudwatch_log_group.flow
  - aws_ecr_repository.app
  - aws_ecs_cluster.main
  - aws_ecs_task_definition.api
  - aws_iam_role.execution
  - aws_iam_role.flow_logs
  - aws_iam_role.task
  - aws_iam_role_policy.execution
  - aws_iam_role_policy.flow_logs
  - aws_iam_role_policy.task
  - aws_kms_key.data
  - aws_lb_listener.https
  - aws_rds_cluster.db  [aurora-postgresql, multi-AZ]
  - aws_rds_cluster_parameter_group.db
  - aws_s3_bucket.alb_logs
  - aws_s3_bucket_lifecycle_configuration.alb_logs
  - aws_s3_bucket_ownership_controls.alb_logs
  - aws_s3_bucket_policy.alb_logs
  - aws_s3_bucket_public_access_block.alb_logs
  - aws_s3_bucket_server_side_encryption_configuration.alb_logs
  - aws_s3_bucket_versioning.alb_logs
  - aws_vpc_security_group_egress_rule.alb_to_app
  - aws_vpc_security_group_egress_rule.app_to_db
  - aws_vpc_security_group_egress_rule.app_to_endpoints
  - aws_vpc_security_group_egress_rule.app_to_s3
  - aws_vpc_security_group_ingress_rule.alb_from_cloudfront
  - aws_vpc_security_group_ingress_rule.app_from_alb
  - aws_vpc_security_group_ingress_rule.db_from_app
  - aws_vpc_security_group_ingress_rule.endpoints_from_app
  - aws_wafv2_web_acl.api

!! Placement unknown at plan time
   These declare a subnet, AZ, or VPC whose value is not known
   until apply. They are NOT drawn inside a boundary above.
  - aws_rds_cluster_instance.db["a"]
  - aws_rds_cluster_instance.db["b"]
  - module.tier["app"].aws_route_table_association.this["a"]
  - module.tier["app"].aws_route_table_association.this["b"]
  - module.tier["data"].aws_route_table_association.this["a"]
  - module.tier["data"].aws_route_table_association.this["b"]
  - module.tier["ingress"].aws_route_table_association.this["a"]
  - module.tier["ingress"].aws_route_table_association.this["b"]

References (non-containment)
  aws_appautoscaling_policy.api_cpu  --resource_id-->  aws_appautoscaling_target.api
  aws_appautoscaling_policy.api_cpu  --scalable_dimension-->  aws_appautoscaling_target.api
  aws_appautoscaling_policy.api_cpu  --service_namespace-->  aws_appautoscaling_target.api
  aws_appautoscaling_target.api  --resource_id-->  aws_ecs_cluster.main
  aws_appautoscaling_target.api  --resource_id-->  module.api_service.aws_ecs_service.this
  aws_cloudfront_distribution.api  --origin-->  aws_lb.api
  aws_cloudfront_distribution.api  --origin-->  aws_cloudfront_vpc_origin.alb
  aws_cloudfront_distribution.api  --viewer_certificate-->  aws_acm_certificate.api
  aws_cloudfront_distribution.api  --web_acl_id-->  aws_wafv2_web_acl.api
  aws_cloudfront_vpc_origin.alb  --vpc_origin_endpoint_config-->  aws_lb.api
  aws_cloudwatch_log_group.app  --kms_key_id-->  aws_kms_key.data
  aws_cloudwatch_log_group.flow  --kms_key_id-->  aws_kms_key.data
  aws_ecr_repository.app  --encryption_configuration-->  aws_kms_key.data
  aws_ecs_task_definition.api  --container_definitions-->  aws_ecr_repository.app
  aws_ecs_task_definition.api  --container_definitions-->  aws_rds_cluster.db
  aws_ecs_task_definition.api  --container_definitions-->  aws_cloudwatch_log_group.app
  aws_ecs_task_definition.api  --execution_role_arn-->  aws_iam_role.execution
  aws_ecs_task_definition.api  --task_role_arn-->  aws_iam_role.task
  aws_flow_log.vpc  --iam_role_arn-->  aws_iam_role.flow_logs
  aws_flow_log.vpc  --log_destination-->  aws_cloudwatch_log_group.flow
  aws_iam_role_policy.execution  --policy-->  aws_ecr_repository.app
  aws_iam_role_policy.execution  --policy-->  aws_cloudwatch_log_group.app
  aws_iam_role_policy.execution  --role-->  aws_iam_role.execution
  aws_iam_role_policy.flow_logs  --policy-->  aws_cloudwatch_log_group.flow
  aws_iam_role_policy.flow_logs  --role-->  aws_iam_role.flow_logs
  aws_iam_role_policy.task  --role-->  aws_iam_role.task
  aws_lb.api  --access_logs-->  aws_s3_bucket.alb_logs
  aws_lb.api  --security_groups-->  module.tier["ingress"].aws_security_group.this
  aws_lb_listener.https  --certificate_arn-->  aws_acm_certificate.api
  aws_lb_listener.https  --default_action-->  module.api_service.aws_lb_target_group.this
  aws_lb_listener.https  --load_balancer_arn-->  aws_lb.api
  aws_rds_cluster.db  --db_cluster_parameter_group_name-->  aws_rds_cluster_parameter_group.db
  aws_rds_cluster.db  --db_subnet_group_name-->  aws_db_subnet_group.db
  aws_rds_cluster.db  --kms_key_id-->  aws_kms_key.data
  aws_rds_cluster.db  --master_user_secret_kms_key_id-->  aws_kms_key.data
  aws_rds_cluster.db  --vpc_security_group_ids-->  module.tier["data"].aws_security_group.this
  aws_rds_cluster_instance.db["a"]  --cluster_identifier-->  aws_rds_cluster.db
  aws_rds_cluster_instance.db["a"]  --engine-->  aws_rds_cluster.db
  aws_rds_cluster_instance.db["a"]  --engine_version-->  aws_rds_cluster.db
  aws_rds_cluster_instance.db["a"]  --performance_insights_kms_key_id-->  aws_kms_key.data
  aws_rds_cluster_instance.db["b"]  --cluster_identifier-->  aws_rds_cluster.db
  aws_rds_cluster_instance.db["b"]  --engine-->  aws_rds_cluster.db
  aws_rds_cluster_instance.db["b"]  --engine_version-->  aws_rds_cluster.db
  aws_rds_cluster_instance.db["b"]  --performance_insights_kms_key_id-->  aws_kms_key.data
  aws_s3_bucket_lifecycle_configuration.alb_logs  --bucket-->  aws_s3_bucket.alb_logs
  aws_s3_bucket_ownership_controls.alb_logs  --bucket-->  aws_s3_bucket.alb_logs
  aws_s3_bucket_policy.alb_logs  --bucket-->  aws_s3_bucket.alb_logs
  aws_s3_bucket_policy.alb_logs  --policy-->  aws_s3_bucket.alb_logs
  aws_s3_bucket_public_access_block.alb_logs  --bucket-->  aws_s3_bucket.alb_logs
  aws_s3_bucket_server_side_encryption_configuration.alb_logs  --bucket-->  aws_s3_bucket.alb_logs
  aws_s3_bucket_versioning.alb_logs  --bucket-->  aws_s3_bucket.alb_logs
  aws_vpc_endpoint.interface["ecr.api"]  --security_group_ids-->  aws_security_group.endpoints
  aws_vpc_endpoint.interface["ecr.dkr"]  --security_group_ids-->  aws_security_group.endpoints
  aws_vpc_endpoint.interface["kms"]  --security_group_ids-->  aws_security_group.endpoints
  aws_vpc_endpoint.interface["logs"]  --security_group_ids-->  aws_security_group.endpoints
  aws_vpc_endpoint.s3  --route_table_ids-->  module.tier["app"].aws_route_table.this["a"]
  aws_vpc_endpoint.s3  --route_table_ids-->  module.tier["app"].aws_route_table.this["b"]
  aws_vpc_security_group_egress_rule.alb_to_app  --referenced_security_group_id-->  module.tier["app"].aws_security_group.this
  aws_vpc_security_group_egress_rule.alb_to_app  --security_group_id-->  module.tier["ingress"].aws_security_group.this
  aws_vpc_security_group_egress_rule.app_to_db  --referenced_security_group_id-->  module.tier["data"].aws_security_group.this
  aws_vpc_security_group_egress_rule.app_to_db  --security_group_id-->  module.tier["app"].aws_security_group.this
  aws_vpc_security_group_egress_rule.app_to_endpoints  --referenced_security_group_id-->  aws_security_group.endpoints
  aws_vpc_security_group_egress_rule.app_to_endpoints  --security_group_id-->  module.tier["app"].aws_security_group.this
  aws_vpc_security_group_egress_rule.app_to_s3  --prefix_list_id-->  aws_vpc_endpoint.s3
  aws_vpc_security_group_egress_rule.app_to_s3  --security_group_id-->  module.tier["app"].aws_security_group.this
  aws_vpc_security_group_ingress_rule.alb_from_cloudfront  --security_group_id-->  module.tier["ingress"].aws_security_group.this
  aws_vpc_security_group_ingress_rule.app_from_alb  --referenced_security_group_id-->  module.tier["ingress"].aws_security_group.this
  aws_vpc_security_group_ingress_rule.app_from_alb  --security_group_id-->  module.tier["app"].aws_security_group.this
  aws_vpc_security_group_ingress_rule.db_from_app  --referenced_security_group_id-->  module.tier["app"].aws_security_group.this
  aws_vpc_security_group_ingress_rule.db_from_app  --security_group_id-->  module.tier["data"].aws_security_group.this
  aws_vpc_security_group_ingress_rule.endpoints_from_app  --referenced_security_group_id-->  module.tier["app"].aws_security_group.this
  aws_vpc_security_group_ingress_rule.endpoints_from_app  --security_group_id-->  aws_security_group.endpoints
  module.api_service.aws_ecs_service.this  --cluster-->  aws_ecs_cluster.main
  module.api_service.aws_ecs_service.this  --load_balancer-->  module.api_service.aws_lb_target_group.this
  module.api_service.aws_ecs_service.this  --network_configuration-->  module.tier["app"].aws_security_group.this
  module.api_service.aws_ecs_service.this  --task_definition-->  aws_ecs_task_definition.api

-- Provenance --------------------------------------------------------
Derived from plan.json. Resources in plan: 72.
Nothing in this diagram is inferred; placement comes from explicit plan
references only.
Unplaced (unknown at plan time): 8.
```

## 4. Terraform

Source: `terraform/main.tf`, `terraform/variables.tf`. Plans with mock credentials and no backend; it has never been applied.

### Composed from vetted modules
- `module "tier"` ×3 (ingress, app, data) ← `aws-zero-trust/assets/terraform/modules/network/private-tier/`
- `module "api_service"` ← `aws-zero-downtime/assets/terraform/modules/deployment/ecs-canary/`

### Hand-written (no module fit)
- VPC, flow log, internet gateway (VPC origin requirement): no network-foundation module exists
- Security group rules between tiers: the module deliberately opens no ingress; callers attach peer rules
- VPC endpoints and their security group: no endpoint module exists
- KMS key and CloudWatch log groups: no encryption or logging module exists
- ALB access-log bucket and its policy: no log-bucket module exists
- IAM roles and policies (task, execution, flow logs): no workload-identity module exists
- ECR repository, ECS cluster, task definition, service autoscaling: `ecs-canary` covers only the service and target group
- ALB, HTTPS listener, ACM certificate: no load-balancer module exists
- WAF web ACL, CloudFront VPC origin and distribution: no edge module exists
- Aurora cluster, instances, subnet group, parameter group: no database module exists

Most of the plan is hand-written. That is the signal the output contract describes: the module library covers subnets and the ECS service and little else, and it needs extending before generated designs carry module-level assurance.

## 5. Control coverage matrix

Tier-1 mandatory controls (62), plus ZT-NET-016, which a policy evaluated. Sorted with the attention items first. Controls the catalog makes advisory at tier 1 are not listed individually.

| Control | Title | Tier | State | Evidence | Authority | KB source |
|---|---|---|---|---|---|---|
| ZT-IDN-009 | Public and cross-account access is analyzed | required | `skipped` | Stage 3 (IAM Access Analyzer) did not run: no AWS credentials. S3 bucket policy grants the ELB log-delivery account | SRC-AWS-IAM-BP#bp-preview-access | — |
| ZD-DAT-001 | Recovery objectives are defined | required | `recommended` | no check defined; RPO/RTO not stated in the brief | SRC-AWS-WAF-REL#REL13-BP01 | — |
| ZD-DAT-005 | Recovery is periodically tested | required | `recommended` | no check defined; restore testing is a process | SRC-AWS-WAF-REL#REL09-BP04 | — |
| ZD-DAT-006 | Schema changes follow expand/contract | required | `recommended` | no check defined; migration practice outside the plan | SRC-FOWLER-EVODB | — |
| ZD-DAT-008 | All data needing backup is identified | required | `recommended` | no check defined | SRC-AWS-WAF-REL#REL09-BP01 | — |
| ZD-DEG-002 | Client timeouts are set | required | `recommended` | no check defined; client timeouts live in application code | SRC-AWS-WAF-REL#REL05-BP05 | — |
| ZD-DEG-003 | Retries are limited and use backoff with jitter | required | `recommended` | no check defined; retry policy lives in application code | SRC-AWS-RETRIES | — |
| ZD-DEG-004 | Requests are throttled | required | `recommended` | implemented: WAF rate-based rule, 2000 req/5 min per IP; no check defined | SRC-AWS-WAF-REL#REL05-BP02 | — |
| ZD-DEP-001 | Deployments are automated | required | `recommended` | no check defined; pipeline not in the plan | SRC-AWS-WAF-REL#REL08-BP05 | — |
| ZD-DEP-004 | Functional testing gates the pipeline | required | `recommended` | no check defined; pipeline not in the plan | SRC-AWS-WAF-REL#REL08-BP02 | — |
| ZD-DEP-007 | Exposure is progressive and tier-appropriate | required | `recommended` | canary shape via `deployment_minimum_healthy_percent = 100`; no check defined | SRC-AWS-DPRA | — |
| ZD-DEP-009 | Promotion between stages is health-gated | required | `recommended` | no check defined; stages not in the plan | SRC-AWS-DPRA | — |
| ZD-DEP-011 | Deployment requires no maintenance window | required | `recommended` | rolling canary needs no window; no check defined | SRC-AWS-DPRA | — |
| ZD-TOP-002 | Single-location components have automated recovery | required | `recommended` | Aurora writer is single-AZ with managed failover; no check defined | SRC-AWS-WAF-REL#REL10-BP02 | — |
| ZD-TOP-012 | An availability target is stated and architected to | required | `recommended` | no check defined; availability target not stated in the brief | SRC-AWS-WAF-REL#REL11-BP07 | — |
| ZT-DAT-001 | Data is classified before it is stored | required | `recommended` | `DataClass=internal-pii` default tag; no check defined | SRC-AWS-WAF-SEC#data-classification | — |
| ZT-DAT-003 | Key management is deliberate | required | `recommended` | implemented: customer-managed key with rotation; no check defined | SRC-AWS-WAF-SEC#SEC08-BP01 | — |
| ZT-DAT-007 | Certificates are centrally managed | required | `recommended` | ACM certificate on CloudFront and ALB; no check defined | SRC-AWS-WAF-SEC#SEC09-BP01 | — |
| ZT-IDN-001 | Human access uses federated temporary credentials | required | `recommended` | no check defined; operator access model not in the brief | SRC-AWS-IAM-BP#bp-users-federation-idp | — |
| ZT-IDN-002 | A centralized identity provider is authoritative | required | `recommended` | no check defined; identity provider outside this workload | SRC-AWS-IAM-BP#bp-users-federation-idp | — |
| ZT-IDN-003 | Phishing-resistant MFA where IAM users remain | required | `recommended` | no check defined; account-level, outside the plan | SRC-AWS-IAM-BP#enable-mfa-for-privileged-users | — |
| ZT-IDN-004 | Root user credentials are protected and unused | required | `recommended` | no check defined; account-level, outside the plan | SRC-AWS-IAM-BP#lock-away-credentials | — |
| ZT-IDN-012 | An emergency access path is defined and tested | required | `recommended` | no check defined; break-glass path is an account process | SRC-AWS-WAF-SEC#SEC03-BP03 | — |
| ZT-IDN-013 | Access follows identity lifecycle | required | `recommended` | no check defined; joiner/mover/leaver process outside the plan | SRC-AWS-WAF-SEC#SEC03-BP06 | — |
| ZT-NET-004 | Traffic between network layers is explicitly authorized | required | `recommended` | implemented as peer-SG rules only; no check defined | SRC-AWS-WAF-SEC#SEC05-BP02 | — |
| ZT-NET-009 | Application access is evaluated per request, not per session | required | `recommended` | no check defined; per-request authorization belongs in the API, not the plan | SRC-AWS-VERIFIED-ACCESS#feature-overview | — |
| ZT-NET-010 | AWS service access uses VPC endpoints rather than internet egress | required | `recommended` | implemented: interface endpoints ecr.api, ecr.dkr, logs, kms + S3 gateway; no check defined | SRC-AWS-MULTIVPC#welcome | — |
| ZT-NET-013 | Network protection is applied by automation, not by hand | required | `recommended` | implemented as Terraform; no check defined for drift-free application | SRC-AWS-WAF-SEC#SEC05-BP04 | — |
| ZT-TEL-002 | Logs land in a standardized, tamper-resistant location | required | `recommended` | no check defined; central log archive is account-level | SRC-AWS-WAF-SEC#SEC04-BP02 | — |
| ZT-TEL-003 | Security alerts are correlated and enriched | required | `recommended` | no check defined; alert correlation is account-level | SRC-AWS-WAF-SEC#SEC04-BP03 | — |
| ZT-TEL-005 | Configuration change is detected, not assumed | required | `recommended` | no check defined; drift detection not in the plan | SRC-AWS-WAF-SEC#detection | — |
| ZT-TEL-006 | Authorization decisions are observable | required | `recommended` | no check defined; resource-policy decisions not logged by this plan | SRC-AWS-LATTICE#vpc-service-network-features | — |
| ZT-WLD-003 | CI/CD authenticates via OIDC, not stored keys | required | `recommended` | no check defined; CI system not named in the brief | SRC-AWS-IAM-BP#bp-workloads-use-roles | — |
| ZT-WLD-007 | Workload credentials are short-lived | required | `recommended` | implemented: IAM DB auth tokens (15 min); no check defined | SRC-AWS-IAM-BP#bp-workloads-use-roles | — |
| ZD-DAT-002 | Databases are Multi-AZ | required | `satisfied` | Stage 4: Aurora cluster, instances in 2 AZs | SRC-AWS-WAF-REL#REL10-BP01 | — |
| ZD-DAT-003 | Backups are automated and retained | required | `satisfied` | `zd-dat-003.rego` pass; 14-day automated backups | SRC-AWS-WAF-REL#REL09-BP03 | — |
| ZD-DAT-004 | Backups are encrypted and access-controlled | required | `satisfied` | `zd-dat-004.rego` pass; snapshots encrypted with the CMK | SRC-AWS-WAF-REL#REL09-BP02 | — |
| ZD-DEG-001 | Target groups declare draining and health thresholds | required | `satisfied` | Stage 4: draining and health thresholds; module `deployment/ecs-canary` | SRC-AWS-ALB-TG#target-group-attributes | — |
| ZD-DEP-002 | Every deployment declares a rollback path | required | `satisfied` | Stage 4: ECS circuit-breaker rollback; module `deployment/ecs-canary` | SRC-AWS-DPRA | — |
| ZD-DEP-003 | Infrastructure is immutable | required | `satisfied` | `zd-dep-003.rego` pass; module `deployment/ecs-canary`; immutable ECR tags | SRC-AWS-WAF-REL#REL08-BP04 | — |
| ZD-TOP-001 | Workload spans multiple Availability Zones | required | `satisfied` | Stage 4: 2 AZs, tier 1 requires 2 | SRC-AWS-FIB#abstract-and-introduction | — |
| ZD-TOP-011 | Failover targets healthy resources automatically | required | `satisfied` | `zd-top-011.rego` pass; module `deployment/ecs-canary` | SRC-AWS-WAF-REL#REL11-BP02 | — |
| ZT-DAT-002 | Encryption at rest is enforced, not merely enabled | required | `satisfied` | `zt-dat-002.rego` pass; Aurora, ECR, log groups on a CMK | SRC-AWS-WAF-SEC#SEC08-BP02 | — |
| ZT-DAT-005 | Access control is enforced at the resource | required | `satisfied` | `zt-dat-005.rego` pass | SRC-AWS-WAF-SEC#SEC08-BP04 | — |
| ZT-DAT-006 | Encryption in transit is enforced | required | `satisfied` | `zt-dat-006.rego` pass; `rds.force_ssl=1`, HTTPS-only listener and viewer policy | SRC-AWS-WAF-SEC#SEC09-BP02 | — |
| ZT-IDN-006 | Policies grant least privilege | required | `satisfied` | `zt-idn-006.rego` pass; only `ecr:GetAuthorizationToken` uses `*` (no resource-level support) | SRC-AWS-IAM-BP#grant-least-privilege | — |
| ZT-NET-001 | Network layers are defined by trust boundary, not by convenience | required | `satisfied` | module `network/private-tier` ×3 (ingress, app, data tiers) | SRC-AWS-WAF-SEC#SEC05-BP01 | — |
| ZT-NET-003 | Internet egress is centralized and inspected | required | `satisfied` | `zt-net-003.rego` pass; the only IGW is the unrouted one CloudFront VPC origins require, and there is no NAT gateway | SRC-AWS-MULTIVPC#welcome | — |
| ZT-NET-014 | Private-tier subnets deny unrestricted ingress | required | `satisfied` | `zt-net-014.rego` pass; module `network/private-tier` | SRC-AWS-WAF-SEC#SEC05-BP02 | — |
| ZT-NET-015 | Subnets do not auto-assign public IP addresses | required | `satisfied` | `zt-net-015.rego` pass; module `network/private-tier` | SRC-AWS-WAF-SEC#SEC05-BP01 | — |
| ZT-NET-016 | Every security group rule carries a description | recommended | `satisfied` | `zt-net-016.rego` pass | SRC-AWS-WAF-SEC#SEC05-BP04 | — |
| ZT-TEL-001 | Service and application logging is configured | required | `satisfied` | `zt-tel-001.rego` pass; VPC flow logs, ALB access logs, container logs | SRC-AWS-WAF-SEC#SEC04-BP01 | — |
| ZT-WLD-001 | AWS-hosted workloads use instance or task roles | required | `satisfied` | `zt-wld-001.rego` pass; task and execution roles | SRC-AWS-IAM-BP#bp-workloads-use-roles | — |
| ZT-WLD-005 | Secrets are stored in a managed secret store | required | `satisfied` | `zt-wld-005.rego` pass; Aurora master secret managed in Secrets Manager, app uses IAM auth | SRC-AWS-WAF-SEC#SEC02-BP03 | — |

## 6. Controls not applied

| Control | Reason | Detail |
|---|---|---|
| ZT-IDN-005 | `applies_when` not met | No IAM user in the plan |
| ZT-IDN-010 | `applies_when` not met | `account_model` assumed single-account (assumption A3) |
| ZT-NET-002 | `applies_when` not met | Single VPC, assumed single account |
| ZT-NET-021 | `applies_when` not met | No NLB and no non-HTTP listener |
| ZT-WLD-002 | `applies_when` not met | No workload outside AWS calls AWS APIs |
| ZT-WLD-004 | `applies_when` not met | One workload in the account |
| ZT-WLD-008 | `applies_when` not met | Fargate runs one task per isolation boundary |
| ZD-TOP-004 | `applies_when` not met | No Auto Scaling group; ECS service autoscaling, min 2 |
| ZD-DEG-006 | `applies_when` not met | No queue or buffer in the request path |
| ZD-DEG-009 | Below criticality threshold | Control is tier-0 only; workload is tier 1. `zd-deg-009.rego` evaluated at tier 1 and did not fire |

## 7. Validation report

```
Stage 0  Preflight                        PASS   (checkov, trivy not installed)
Stage 1  Terraform syntax and plan        PASS   (72 resources)
Stage 1b Region and diagram               PASS   (us-east-1; 2 diagrams written)
Stage 2  Policy-as-code                   PASS   (29 rules, 0 violations; evaluated at criticality 1)
         Checkov                          SKIP   ⚠ not installed: baseline coverage unverified
         Trivy                            SKIP   ⚠ not installed
Stage 3  IAM analysis                     SKIP   ⚠ no credentials: ZT-IDN-009 unverified
Stage 4  Zero-downtime invariants         PASS   (ZD-TOP-001, ZD-DAT-002, ZD-DEG-001, ZD-DEP-002 satisfied)
Stage 5  Output contract                  FAIL   (33 problem(s): ZD-DAT-001, ZD-DAT-005, ZD-DAT-006, ZD-DAT-008, ZD-DEG-002, ZD-DEG-003, ZD-DEG-004, ZD-DEP-001, ZD-DEP-004, ZD-DEP-007, ZD-DEP-009, ZD-DEP-011, ZD-TOP-002, ZD-TOP-012, ZT-DAT-001, ZT-DAT-003, ZT-DAT-007, ZT-IDN-001, ZT-IDN-002, ZT-IDN-003, ZT-IDN-004, ZT-IDN-012, ZT-IDN-013, ZT-NET-004, ZT-NET-009, ZT-NET-010, ZT-NET-013, ZT-TEL-002, ZT-TEL-003, ZT-TEL-005, ZT-TEL-006, ZT-WLD-003, ZT-WLD-007)
```

Every policy passed. Overall: **exit 1**, for the reasons below.

### Diagnosis

The gate cannot be brought clean by changing this design. Every blocker falls into one of two groups, and neither is a defect in the architecture:

1. **33 mandatory controls have no check** (`recommended` in §5). The catalog defines them as `required` at tier 1 but gives them no executable check and no module, so by the schema they can only ever be `recommended`, and Stage 5 rejects `recommended` on a mandatory control. Several are implemented here anyway (VPC endpoints, peer-SG rules, CMK with rotation, WAF rate limiting, IAM-auth short-lived credentials), and the evidence column says so, but nothing verifies them. Closing this needs checks or modules in the catalog, or a recorded waiver per control.
2. **Degraded toolchain.** Checkov and Trivy are absent, and Stage 3 has no credentials, so ZT-IDN-009 (the S3 bucket policy grants the ELB log-delivery account) is `skipped`.

### Raw validator output

`validation.json` from this run, unedited. Reproduce with:

```sh
validate.sh packaging/agensi/demo/terraform --tier 1 --matrix packaging/agensi/demo/result.md
```

<details>
<summary>validation.json</summary>

```json
{
  "tier": 1,
  "summary": {
    "skipped": 2,
    "failed": 34,
    "satisfied": 5,
    "not_applicable": 9
  },
  "blocking": [
    "*",
    "CONTRACT-COMPLETENESS",
    "ZD-DAT-001",
    "ZD-DAT-005",
    "ZD-DAT-006",
    "ZD-DAT-008",
    "ZD-DEG-002",
    "ZD-DEG-003",
    "ZD-DEG-004",
    "ZD-DEP-001",
    "ZD-DEP-004",
    "ZD-DEP-007",
    "ZD-DEP-009",
    "ZD-DEP-011",
    "ZD-TOP-002",
    "ZD-TOP-012",
    "ZT-DAT-001",
    "ZT-DAT-003",
    "ZT-DAT-007",
    "ZT-IDN-001",
    "ZT-IDN-002",
    "ZT-IDN-003",
    "ZT-IDN-004",
    "ZT-IDN-009",
    "ZT-IDN-012",
    "ZT-IDN-013",
    "ZT-NET-004",
    "ZT-NET-009",
    "ZT-NET-010",
    "ZT-NET-013",
    "ZT-TEL-002",
    "ZT-TEL-003",
    "ZT-TEL-005",
    "ZT-TEL-006",
    "ZT-WLD-003",
    "ZT-WLD-007"
  ],
  "clean": false,
  "controls": {
    "*": {
      "state": "skipped",
      "evidence": [
        {
          "stage": "2",
          "detail": "checkov not installed \u2014 baseline coverage unverified"
        },
        {
          "stage": "3",
          "detail": "no credentials for Access Analyzer"
        }
      ]
    },
    "CONTRACT-COMPLETENESS": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "33 problem(s): ZD-DAT-001, ZD-DAT-005, ZD-DAT-006, ZD-DAT-008, ZD-DEG-002, ZD-DEG-003, ZD-DEG-004, ZD-DEP-001, ZD-DEP-004, ZD-DEP-007, ZD-DEP-009, ZD-DEP-011, ZD-TOP-002, ZD-TOP-012, ZT-DAT-001, ZT-DAT-003, ZT-DAT-007, ZT-IDN-001, ZT-IDN-002, ZT-IDN-003, ZT-IDN-004, ZT-IDN-012, ZT-IDN-013, ZT-NET-004, ZT-NET-009, ZT-NET-010, ZT-NET-013, ZT-TEL-002, ZT-TEL-003, ZT-TEL-005, ZT-TEL-006, ZT-WLD-003, ZT-WLD-007"
        }
      ]
    },
    "INTAKE-REGION": {
      "state": "satisfied",
      "evidence": [
        {
          "stage": "1b",
          "detail": "Region us-east-1 (default of var.aws_region)"
        }
      ]
    },
    "ZD-DAT-001": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZD-DAT-002": {
      "state": "satisfied",
      "evidence": [
        {
          "stage": "4",
          "detail": "aws_rds_cluster.db: Multi-AZ"
        }
      ]
    },
    "ZD-DAT-005": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZD-DAT-006": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZD-DAT-008": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZD-DEG-001": {
      "state": "satisfied",
      "evidence": [
        {
          "stage": "4",
          "detail": "module.api_service.aws_lb_target_group.this: draining and health thresholds set"
        }
      ]
    },
    "ZD-DEG-002": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZD-DEG-003": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZD-DEG-004": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZD-DEG-006": {
      "state": "not_applicable",
      "evidence": [
        {
          "stage": "5",
          "detail": "not applied: applies_when not met"
        }
      ]
    },
    "ZD-DEP-001": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZD-DEP-002": {
      "state": "satisfied",
      "evidence": [
        {
          "stage": "4",
          "detail": "module.api_service.aws_ecs_service.this: circuit breaker rollback enabled"
        }
      ]
    },
    "ZD-DEP-004": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZD-DEP-007": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZD-DEP-009": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZD-DEP-011": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZD-TOP-001": {
      "state": "satisfied",
      "evidence": [
        {
          "stage": "4",
          "detail": "2 AZs across 6 subnets"
        }
      ]
    },
    "ZD-TOP-002": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZD-TOP-004": {
      "state": "not_applicable",
      "evidence": [
        {
          "stage": "5",
          "detail": "not applied: applies_when not met"
        }
      ]
    },
    "ZD-TOP-012": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-DAT-001": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-DAT-003": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-DAT-007": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-IDN-001": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-IDN-002": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-IDN-003": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-IDN-004": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-IDN-005": {
      "state": "not_applicable",
      "evidence": [
        {
          "stage": "5",
          "detail": "not applied: applies_when not met"
        }
      ]
    },
    "ZT-IDN-009": {
      "state": "skipped",
      "evidence": [
        {
          "stage": "5",
          "detail": "matrix reports skipped: the control's state is unknown"
        }
      ]
    },
    "ZT-IDN-010": {
      "state": "not_applicable",
      "evidence": [
        {
          "stage": "5",
          "detail": "not applied: applies_when not met"
        }
      ]
    },
    "ZT-IDN-012": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-IDN-013": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-NET-002": {
      "state": "not_applicable",
      "evidence": [
        {
          "stage": "5",
          "detail": "not applied: applies_when not met"
        }
      ]
    },
    "ZT-NET-004": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-NET-009": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-NET-010": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-NET-013": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-NET-021": {
      "state": "not_applicable",
      "evidence": [
        {
          "stage": "5",
          "detail": "not applied: applies_when not met"
        }
      ]
    },
    "ZT-TEL-002": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-TEL-003": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-TEL-005": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-TEL-006": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-WLD-002": {
      "state": "not_applicable",
      "evidence": [
        {
          "stage": "5",
          "detail": "not applied: applies_when not met"
        }
      ]
    },
    "ZT-WLD-003": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-WLD-004": {
      "state": "not_applicable",
      "evidence": [
        {
          "stage": "5",
          "detail": "not applied: applies_when not met"
        }
      ]
    },
    "ZT-WLD-007": {
      "state": "failed",
      "evidence": [
        {
          "stage": "5",
          "detail": "mandatory at tier 1 but rendered recommended; it must be satisfied or waived"
        }
      ]
    },
    "ZT-WLD-008": {
      "state": "not_applicable",
      "evidence": [
        {
          "stage": "5",
          "detail": "not applied: applies_when not met"
        }
      ]
    }
  }
}
```

</details>

## 8. Grounding summary

```
Controls applied:              54   (53 mandatory + ZT-NET-016)
Backed by catalog control:     54
Of which curated (kb_source):   0   ⚠
Retrieved snippets cited:       0   (no corpus: KB_ROOT unset)
UNGROUNDED claims:              6
```

`kb_source` is 0 of 54: every control here restates public AWS guidance. Nothing in this deliverable reflects curated house judgment.

UNGROUNDED claims, each also marked where it is used:

1. CloudFront VPC origins require an internet gateway on the VPC (§3). Checked against the AWS CloudFront developer guide during this run, but not a catalog control or retrieved snippet.
2. ALB access logs support SSE-S3 only, not SSE-KMS (`main.tf`, the log bucket).
3. `127311923021` is the Elastic Load Balancing log-delivery account for us-east-1 (`variables.tf`).
4. `pl-3b927c52` is the `com.amazonaws.global.cloudfront.origin-facing` prefix list in us-east-1 (`variables.tf`). Verify before applying.
5. Fargate runs each task in its own isolation boundary, which is the basis for excluding ZT-WLD-008 (§6).
6. IAM database authentication tokens are valid for 15 minutes (ZT-WLD-007 evidence).
