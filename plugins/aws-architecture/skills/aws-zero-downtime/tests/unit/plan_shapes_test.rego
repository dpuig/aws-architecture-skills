# Unit tests for every input shape a policy can meet in plan JSON: good, bad,
# absent, null, unknown until apply (set in configuration or not), and each
# equivalent way to write the violation. Run by tests/run.sh with
# `conftest verify --policy policies/opa --policy tests/unit`.
#
# Each test asserts on the message prefix, "<ID>: " for a failure and
# "<ID> unverified:" for a value that could not be judged, so a rule cannot
# pass by another rule in the same file firing.
package main

import rego.v1

# --- builders ----------------------------------------------------------------

res(type, name, after, unknown) := {
	"address": sprintf("%s.%s", [type, name]),
	"mode": "managed",
	"type": type,
	"name": name,
	"change": {"actions": ["create"], "after": after, "after_unknown": unknown},
}

cfg(type, name, exprs) := {
	"address": sprintf("%s.%s", [type, name]),
	"mode": "managed",
	"type": type,
	"name": name,
	"expressions": exprs,
}

# A plan with configuration for its root module.
plan(changes, config) := {
	"resource_changes": changes,
	"configuration": {"root_module": {"resources": config}},
}

# A plan with no configuration section, as in a hand-written input.
bare(changes) := {"resource_changes": changes}

set_expr := {"constant_value": "x"}

failed(id, i) if {
	some m in deny with input as i
	startswith(m, sprintf("%s: ", [id]))
}

# Unverified, and not also failed: an unknown value must not read as a
# violation either.
unverified_by(id, i) if {
	some m in deny with input as i
	startswith(m, sprintf("%s unverified:", [id]))
	not failed(id, i)
}

silent(id, i) if {
	not any_message(id, i)
}

any_message(id, i) if {
	some m in deny with input as i
	startswith(m, id)
}

# --- ZD-DAT-004 ----------------------------------------------------------------

snap(after, unknown) := res("aws_db_snapshot", "s", after, unknown)

test_dat004_snapshot_unknown_unverified if unverified_by("ZD-DAT-004", bare([snap({}, {"encrypted": true})]))

test_dat004_snapshot_false_fails if failed("ZD-DAT-004", bare([snap({"encrypted": false}, {})]))

test_dat004_snapshot_true_silent if silent("ZD-DAT-004", bare([snap({"encrypted": true}, {})]))

# --- ZD-DEP-003 ----------------------------------------------------------------

asg(after, unknown) := res("aws_autoscaling_group", "a", after, unknown)

test_dep003_latest_alias_fails if failed("ZD-DEP-003", bare([asg({"launch_template": [{"version": "$Latest"}]}, {})]))

test_dep003_version_from_latest_version_silent if {
	c := cfg("aws_autoscaling_group", "a", {"launch_template": [{"version": {"references": ["aws_launch_template.lt.latest_version", "aws_launch_template.lt"]}}]})
	silent("ZD-DEP-003", plan([asg({"launch_template": [{}]}, {"launch_template": [{"version": true}]})], [c]))
}

test_dep003_version_from_elsewhere_unverified if {
	c := cfg("aws_autoscaling_group", "a", {"launch_template": [{"version": {"references": ["var.version"]}}]})
	unverified_by("ZD-DEP-003", plan([asg({"launch_template": [{}]}, {"launch_template": [{"version": true}]})], [c]))
}

test_dep003_version_unknown_without_configuration_unverified if {
	unverified_by("ZD-DEP-003", bare([asg({"launch_template": [{}]}, {"launch_template": [{"version": true}]})]))
}

# Unset, AWS uses "$Default", which only moves when someone sets it.
test_dep003_version_unset_silent if {
	c := cfg("aws_autoscaling_group", "a", {"launch_template": [{"id": {"references": ["aws_launch_template.lt.id", "aws_launch_template.lt"]}}]})
	silent("ZD-DEP-003", plan([asg({"launch_template": [{}]}, {"launch_template": [{"id": true, "version": true}]})], [c]))
}

test_dep003_container_definitions_unknown_unverified if {
	unverified_by("ZD-DEP-003", bare([res("aws_ecs_task_definition", "t", {}, {"container_definitions": true})]))
}

test_dep003_latest_image_fails if {
	defs := json.marshal([{"name": "app", "image": "nginx:latest"}])
	failed("ZD-DEP-003", bare([res("aws_ecs_task_definition", "t", {"container_definitions": defs}, {})]))
}

# --- ZD-TOP-011 ----------------------------------------------------------------

attached(after, unknown) := asg(object.union({"target_group_arns": ["arn"]}, after), unknown)

test_top011_health_check_elb_silent if silent("ZD-TOP-011", bare([attached({"health_check_type": "ELB"}, {})]))

test_top011_health_check_ec2_fails if failed("ZD-TOP-011", bare([attached({"health_check_type": "EC2"}, {})]))

test_top011_health_check_unset_is_ec2 if {
	failed("ZD-TOP-011", plan([attached({}, {"health_check_type": true})], [cfg("aws_autoscaling_group", "a", {})]))
}

test_top011_health_check_unknown_unverified if {
	c := cfg("aws_autoscaling_group", "a", {"health_check_type": set_expr})
	unverified_by("ZD-TOP-011", plan([attached({}, {"health_check_type": true})], [c]))
}

# target_group_arns is computed, so an ASG with no target group also shows it unknown.
test_top011_target_groups_unset_silent if {
	silent("ZD-TOP-011", plan([asg({}, {"target_group_arns": true, "health_check_type": true})], [cfg("aws_autoscaling_group", "a", {})]))
}

test_top011_target_groups_unknown_and_set_fails if {
	c := cfg("aws_autoscaling_group", "a", {"target_group_arns": set_expr})
	failed("ZD-TOP-011", plan([asg({}, {"target_group_arns": true, "health_check_type": true})], [c]))
}

test_top011_target_groups_unknown_without_configuration_fails if {
	failed("ZD-TOP-011", bare([asg({"health_check_type": "EC2"}, {"target_group_arns": true})]))
}

test_top011_cross_zone_unknown_unverified if {
	c := cfg("aws_lb_target_group", "tg", {"load_balancing_cross_zone_enabled": set_expr})
	unverified_by("ZD-TOP-011", plan([res("aws_lb_target_group", "tg", {}, {"load_balancing_cross_zone_enabled": true})], [c]))
}

failover := [{"type": "PRIMARY"}]

test_top011_failover_without_health_check_fails if {
	failed("ZD-TOP-011", bare([res("aws_route53_record", "r", {"failover_routing_policy": failover, "health_check_id": null}, {})]))
}

test_top011_failover_health_check_unknown_silent if {
	silent("ZD-TOP-011", bare([res("aws_route53_record", "r", {"failover_routing_policy": failover}, {"health_check_id": true})]))
}
