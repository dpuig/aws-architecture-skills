# ZT-NET-014 — Private-tier subnets deny unrestricted ingress.
#
# Covers the inline `ingress` block on aws_security_group, the standalone
# aws_vpc_security_group_ingress_rule, and the legacy aws_security_group_rule,
# for IPv4 and IPv6 alike. Upstream Checkov rules CKV_AWS_24/25 catch only ports
# 22 and 3389; this asserts the general case.
#
# aws_security_group_rule cannot carry tags, so it cannot be marked Tier=edge:
# an open legacy rule always fails. Use aws_vpc_security_group_ingress_rule.
package main

import rego.v1

open_cidr := {"0.0.0.0/0", "::/0"}

inline_cidr_attrs := ["cidr_blocks", "ipv6_cidr_blocks"]

rule_cidr_attrs := ["cidr_ipv4", "cidr_ipv6"]

deny contains msg if {
	some sg in of_type("aws_security_group")
	tier_of(sg) != "edge"
	some ingress in object.get(sg.change.after, "ingress", [])
	some attr in inline_cidr_attrs
	some cidr in object.get(ingress, attr, [])
	cidr in open_cidr
	msg := sprintf(
		"ZT-NET-014: %s allows ingress from %s on port %v. Reference a peer security group ID instead, or designate this an edge tier (Tier=edge).",
		[sg.address, cidr, ingress.from_port],
	)
}

deny contains msg if {
	some sg in of_type("aws_security_group")
	tier_of(sg) != "edge"
	ingress_unknown(sg)
	msg := unverified("ZT-NET-014", sg, "ingress")
}

# The whole ingress list, unless the configuration never sets it.
ingress_unknown(sg) if {
	is_unknown(sg, "ingress")
	not unset_in_config(sg, "ingress")
}

# A CIDR list inside one rule.
ingress_unknown(sg) if {
	some rule in object.get(unknown_of(sg), "ingress", [])
	some attr in inline_cidr_attrs
	part_unknown(object.get(rule, attr, false))
}

deny contains msg if {
	some rule in of_type("aws_vpc_security_group_ingress_rule")
	tier_of(rule) != "edge"
	some attr in rule_cidr_attrs
	cidr := object.get(rule.change.after, attr, null)
	cidr in open_cidr
	msg := sprintf(
		"ZT-NET-014: %s allows ingress from %s. Reference a peer security group ID instead, or designate this an edge tier.",
		[rule.address, cidr],
	)
}

deny contains msg if {
	some rule in of_type("aws_vpc_security_group_ingress_rule")
	tier_of(rule) != "edge"
	some attr in rule_cidr_attrs
	is_unknown(rule, attr)
	msg := unverified("ZT-NET-014", rule, attr)
}

deny contains msg if {
	some rule in of_type("aws_security_group_rule")
	legacy_ingress(rule)
	some attr in inline_cidr_attrs
	some cidr in object.get(rule.change.after, attr, [])
	cidr in open_cidr
	msg := sprintf(
		"ZT-NET-014: %s allows ingress from %s. Reference a peer security group ID instead; to mark an edge tier, use a tagged aws_vpc_security_group_ingress_rule.",
		[rule.address, cidr],
	)
}

deny contains msg if {
	some rule in of_type("aws_security_group_rule")
	legacy_ingress(rule)
	some attr in inline_cidr_attrs
	part_unknown(object.get(unknown_of(rule), attr, false))
	msg := unverified("ZT-NET-014", rule, attr)
}

legacy_ingress(rule) if rule.change.after.type == "ingress"

legacy_ingress(rule) if is_unknown(rule, "type")
