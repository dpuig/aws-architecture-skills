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

# --- ZT-NET-014 ----------------------------------------------------------------

sg(ingress) := res("aws_security_group", "web", {"ingress": ingress, "tags": {}}, {})

rule_in(attr, cidr) := {"from_port": 443, "to_port": 443, "protocol": "tcp", attr: [cidr]}

test_net014_inline_ipv4_open_fails if failed("ZT-NET-014", bare([sg([rule_in("cidr_blocks", "0.0.0.0/0")])]))

test_net014_inline_ipv6_open_fails if failed("ZT-NET-014", bare([sg([rule_in("ipv6_cidr_blocks", "::/0")])]))

test_net014_inline_private_silent if silent("ZT-NET-014", bare([sg([rule_in("cidr_blocks", "10.0.0.0/8")])]))

test_net014_inline_edge_silent if {
	r := res("aws_security_group", "web", {"ingress": [rule_in("cidr_blocks", "0.0.0.0/0")], "tags": {"Tier": "edge"}}, {})
	silent("ZT-NET-014", bare([r]))
}

test_net014_ingress_unknown_and_set_unverified if {
	r := res("aws_security_group", "web", {}, {"ingress": true})
	unverified_by("ZT-NET-014", plan([r], [cfg("aws_security_group", "web", {"ingress": set_expr})]))
}

test_net014_ingress_unknown_and_unset_silent if {
	r := res("aws_security_group", "web", {}, {"ingress": true})
	silent("ZT-NET-014", plan([r], [cfg("aws_security_group", "web", {"vpc_id": set_expr})]))
}

test_net014_ingress_unknown_without_configuration_unverified if {
	r := res("aws_security_group", "web", {}, {"ingress": true})
	unverified_by("ZT-NET-014", bare([r]))
}

test_net014_ingress_unset_inside_module_silent if {
	r := object.union(res("aws_security_group", "web", {}, {"ingress": true}), {"address": "module.net.aws_security_group.web", "module_address": "module.net"})
	i := {
		"resource_changes": [r],
		"configuration": {"root_module": {"module_calls": {"net": {"module": {"resources": [cfg("aws_security_group", "web", {})]}}}}},
	}
	silent("ZT-NET-014", i)
}

test_net014_rule_cidr_unknown_unverified if {
	r := res("aws_security_group", "web", {"ingress": [{"from_port": 443, "cidr_blocks": []}], "tags": {}}, {"ingress": [{"cidr_blocks": true}]})
	unverified_by("ZT-NET-014", bare([r]))
}

ingress_rule(after, unknown) := res("aws_vpc_security_group_ingress_rule", "r", object.union({"tags": {}}, after), unknown)

test_net014_rule_resource_ipv4_fails if failed("ZT-NET-014", bare([ingress_rule({"cidr_ipv4": "0.0.0.0/0"}, {})]))

test_net014_rule_resource_ipv6_fails if failed("ZT-NET-014", bare([ingress_rule({"cidr_ipv6": "::/0"}, {})]))

test_net014_rule_resource_private_silent if silent("ZT-NET-014", bare([ingress_rule({"cidr_ipv4": "10.0.0.0/8", "cidr_ipv6": null}, {})]))

test_net014_rule_resource_unknown_unverified if unverified_by("ZT-NET-014", bare([ingress_rule({}, {"cidr_ipv4": true})]))

legacy(after, unknown) := res("aws_security_group_rule", "r", after, unknown)

test_net014_legacy_ipv4_fails if failed("ZT-NET-014", bare([legacy({"type": "ingress", "cidr_blocks": ["0.0.0.0/0"]}, {})]))

test_net014_legacy_ipv6_fails if failed("ZT-NET-014", bare([legacy({"type": "ingress", "ipv6_cidr_blocks": ["::/0"]}, {})]))

test_net014_legacy_egress_silent if silent("ZT-NET-014", bare([legacy({"type": "egress", "cidr_blocks": ["0.0.0.0/0"]}, {})]))

test_net014_legacy_type_unknown_counts_as_ingress if failed("ZT-NET-014", bare([legacy({"cidr_blocks": ["0.0.0.0/0"]}, {"type": true})]))

test_net014_legacy_unknown_unverified if unverified_by("ZT-NET-014", bare([legacy({"type": "ingress"}, {"cidr_blocks": true})]))

test_net014_unchanged_resource_silent if {
	r := object.union(sg([rule_in("cidr_blocks", "0.0.0.0/0")]), {"change": {"actions": ["no-op"]}})
	silent("ZT-NET-014", bare([r]))
}

# --- ZT-DAT-002 ----------------------------------------------------------------

db(after, unknown) := res("aws_db_instance", "db", after, unknown)

test_dat002_true_silent if silent("ZT-DAT-002", bare([db({"storage_encrypted": true}, {})]))

test_dat002_false_fails if failed("ZT-DAT-002", bare([db({"storage_encrypted": false}, {})]))

test_dat002_null_fails if failed("ZT-DAT-002", bare([db({"storage_encrypted": null}, {})]))

test_dat002_absent_fails if failed("ZT-DAT-002", bare([db({}, {})]))

test_dat002_unknown_and_set_unverified if {
	unverified_by("ZT-DAT-002", plan([db({}, {"storage_encrypted": true})], [cfg("aws_db_instance", "db", {"storage_encrypted": set_expr})]))
}

test_dat002_unknown_and_unset_fails if {
	failed("ZT-DAT-002", plan([res("aws_ebs_volume", "v", {}, {"encrypted": true})], [cfg("aws_ebs_volume", "v", {"size": set_expr})]))
}

test_dat002_unknown_without_configuration_unverified if unverified_by("ZT-DAT-002", bare([db({}, {"storage_encrypted": true})]))

test_dat002_whole_change_unknown_unverified if unverified_by("ZT-DAT-002", bare([db({}, true)]))

# --- ZT-IDN-006 ----------------------------------------------------------------

iam(stmt) := res("aws_iam_policy", "p", {"policy": json.marshal({"Version": "2012-10-17", "Statement": stmt})}, {})

allow(action, resource) := {"Effect": "Allow", "Action": action, "Resource": resource}

test_idn006_star_on_star_fails if failed("ZT-IDN-006", bare([iam([allow("*", "*")])]))

test_idn006_service_star_on_star_fails if failed("ZT-IDN-006", bare([iam([allow("s3:*", "*")])]))

test_idn006_service_star_in_list_fails if failed("ZT-IDN-006", bare([iam([allow(["s3:GetObject", "iam:*"], ["*"])])]))

test_idn006_single_statement_object_fails if failed("ZT-IDN-006", bare([iam(allow("*", "*"))]))

test_idn006_not_action_fails if failed("ZT-IDN-006", bare([iam([{"Effect": "Allow", "NotAction": "iam:*", "Resource": "*"}])]))

test_idn006_not_resource_fails if failed("ZT-IDN-006", bare([iam([{"Effect": "Allow", "Action": "*", "NotResource": "arn:aws:s3:::x"}])]))

test_idn006_prefix_action_silent if silent("ZT-IDN-006", bare([iam([allow("s3:Get*", "*")])]))

test_idn006_specific_resource_silent if silent("ZT-IDN-006", bare([iam([allow("*", "arn:aws:s3:::x")])]))

test_idn006_deny_silent if silent("ZT-IDN-006", bare([iam([{"Effect": "Deny", "Action": "*", "Resource": "*"}])]))

test_idn006_unknown_unverified if unverified_by("ZT-IDN-006", bare([res("aws_iam_policy", "p", {}, {"policy": true})]))

test_idn006_unreadable_unverified if unverified_by("ZT-IDN-006", bare([res("aws_iam_policy", "p", {"policy": "{not json"}, {})]))

# --- ZT-DAT-005 ----------------------------------------------------------------

public_doc := json.marshal({"Statement": [{"Effect": "Allow", "Principal": "*", "Action": "s3:GetObject", "Resource": "*"}]})

test_dat005_public_fails if failed("ZT-DAT-005", bare([res("aws_s3_bucket_policy", "b", {"policy": public_doc}, {})]))

test_dat005_unknown_unverified if unverified_by("ZT-DAT-005", bare([res("aws_s3_bucket_policy", "b", {}, {"policy": true})]))

test_dat005_kms_default_policy_silent if {
	silent("ZT-DAT-005", plan([res("aws_kms_key", "k", {}, {"policy": true})], [cfg("aws_kms_key", "k", {})]))
}

test_dat005_kms_set_but_unknown_unverified if {
	unverified_by("ZT-DAT-005", plan([res("aws_kms_key", "k", {}, {"policy": true})], [cfg("aws_kms_key", "k", {"policy": set_expr})]))
}

test_dat005_unreadable_unverified if unverified_by("ZT-DAT-005", bare([res("aws_sqs_queue_policy", "q", {"policy": "nope"}, {})]))

# --- ZT-DAT-006 ----------------------------------------------------------------

fixed := [{"type": "fixed-response", "redirect": []}]

to_https := [{"type": "redirect", "redirect": [{"protocol": "HTTPS"}]}]

listener(after, unknown) := res("aws_lb_listener", "l", after, unknown)

test_dat006_http_fails if failed("ZT-DAT-006", bare([listener({"protocol": "HTTP", "default_action": fixed}, {})]))

test_dat006_alb_listener_alias_fails if {
	failed("ZT-DAT-006", bare([res("aws_alb_listener", "l", {"protocol": "HTTP", "default_action": fixed}, {})]))
}

test_dat006_http_redirect_silent if silent("ZT-DAT-006", bare([listener({"protocol": "HTTP", "default_action": to_https}, {})]))

test_dat006_http_actions_unknown_unverified if unverified_by("ZT-DAT-006", bare([listener({"protocol": "HTTP"}, {"default_action": true})]))

test_dat006_protocol_unset_is_http if {
	failed("ZT-DAT-006", plan([listener({"default_action": fixed}, {"protocol": true})], [cfg("aws_lb_listener", "l", {"port": set_expr})]))
}

test_dat006_protocol_unknown_unverified if {
	unverified_by("ZT-DAT-006", plan([listener({"default_action": fixed}, {"protocol": true})], [cfg("aws_lb_listener", "l", {"protocol": set_expr})]))
}

test_dat006_default_2016_policy_fails if failed("ZT-DAT-006", bare([listener({"protocol": "HTTPS", "ssl_policy": "ELBSecurityPolicy-2016-08"}, {})]))

test_dat006_tls10_policy_fails if failed("ZT-DAT-006", bare([listener({"protocol": "HTTPS", "ssl_policy": "ELBSecurityPolicy-TLS-1-0-2015-04"}, {})]))

test_dat006_tls11_policy_fails if failed("ZT-DAT-006", bare([listener({"protocol": "TLS", "ssl_policy": "ELBSecurityPolicy-TLS-1-1-2017-01"}, {})]))

test_dat006_tls12_policy_silent if silent("ZT-DAT-006", bare([listener({"protocol": "HTTPS", "ssl_policy": "ELBSecurityPolicy-TLS13-1-2-2021-06"}, {})]))

test_dat006_ssl_unset_fails if {
	failed("ZT-DAT-006", plan([listener({"protocol": "HTTPS"}, {"ssl_policy": true})], [cfg("aws_lb_listener", "l", {"protocol": set_expr})]))
}

test_dat006_ssl_unknown_unverified if {
	unverified_by("ZT-DAT-006", plan([listener({"protocol": "HTTPS"}, {"ssl_policy": true})], [cfg("aws_lb_listener", "l", {"ssl_policy": set_expr})]))
}

test_dat006_ssl_unrecognised_unverified if unverified_by("ZT-DAT-006", bare([listener({"protocol": "HTTPS", "ssl_policy": "MyPolicy"}, {})]))

test_dat006_tcp_silent if silent("ZT-DAT-006", bare([listener({"protocol": "TCP"}, {})]))

# --- ZT-WLD-001 ----------------------------------------------------------------

lambda(after, unknown) := res("aws_lambda_function", "f", after, unknown)

test_wld001_lambda_key_fails if failed("ZT-WLD-001", bare([lambda({"environment": [{"variables": {"AWS_ACCESS_KEY_ID": "x"}}]}, {})]))

test_wld001_lambda_variables_unknown_unverified if {
	unverified_by("ZT-WLD-001", bare([lambda({"environment": [{}]}, {"environment": [{"variables": true}]})]))
}

test_wld001_lambda_environment_unset_silent if {
	silent("ZT-WLD-001", plan([lambda({}, {"environment": true})], [cfg("aws_lambda_function", "f", {"runtime": set_expr})]))
}

test_wld001_lambda_clean_silent if silent("ZT-WLD-001", bare([lambda({"environment": [{"variables": {"QUEUE": "x"}}]}, {})]))

test_wld001_ecs_unknown_unverified if {
	unverified_by("ZT-WLD-001", bare([res("aws_ecs_task_definition", "t", {}, {"container_definitions": true})]))
}

test_wld001_ecs_key_fails if {
	defs := json.marshal([{"name": "app", "environment": [{"name": "AWS_SECRET_ACCESS_KEY", "value": "x"}]}])
	failed("ZT-WLD-001", bare([res("aws_ecs_task_definition", "t", {"container_definitions": defs}, {})]))
}

# --- ZT-WLD-005 ----------------------------------------------------------------

test_wld005_literal_fails if failed("ZT-WLD-005", bare([db({"password": "hunter2", "storage_encrypted": true}, {})]))

test_wld005_unknown_unverified if unverified_by("ZT-WLD-005", bare([db({"storage_encrypted": true}, {"password": true})]))

test_wld005_null_silent if silent("ZT-WLD-005", bare([db({"password": null, "storage_encrypted": true}, {})]))

# --- ZT-NET-015 ----------------------------------------------------------------

subnet(after, unknown) := res("aws_subnet", "s", object.union({"tags": {}}, after), unknown)

test_net015_true_fails if failed("ZT-NET-015", bare([subnet({"map_public_ip_on_launch": true}, {})]))

test_net015_false_silent if silent("ZT-NET-015", bare([subnet({"map_public_ip_on_launch": false}, {})]))

test_net015_unknown_and_set_unverified if {
	unverified_by("ZT-NET-015", plan([subnet({}, {"map_public_ip_on_launch": true})], [cfg("aws_subnet", "s", {"map_public_ip_on_launch": set_expr})]))
}

test_net015_unknown_and_unset_silent if {
	silent("ZT-NET-015", plan([subnet({}, {"map_public_ip_on_launch": true})], [cfg("aws_subnet", "s", {})]))
}

# --- ZT-NET-016 ----------------------------------------------------------------

test_net016_ingress_unknown_unverified if {
	r := res("aws_security_group", "web", {}, {"ingress": true})
	unverified_by("ZT-NET-016", plan([r], [cfg("aws_security_group", "web", {"ingress": set_expr})]))
}

# --- ZT-TEL-001 ----------------------------------------------------------------

with_action(r, actions) := object.union(r, {"change": {"actions": actions}})

vpc := res("aws_vpc", "v", {}, {})

flow_log := res("aws_flow_log", "f", {}, {})

test_tel001_new_vpc_without_flow_log_fails if failed("ZT-TEL-001", bare([vpc]))

test_tel001_edited_vpc_with_unchanged_flow_log_silent if {
	silent("ZT-TEL-001", bare([with_action(vpc, ["update"]), with_action(flow_log, ["no-op"])]))
}

test_tel001_flow_log_being_deleted_fails if failed("ZT-TEL-001", bare([vpc, with_action(flow_log, ["delete"])]))
