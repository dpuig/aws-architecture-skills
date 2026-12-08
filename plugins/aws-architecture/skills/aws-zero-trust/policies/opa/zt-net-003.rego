# ZT-NET-003 — Internet egress is centralized and inspected.
#
# Workload VPCs must not route traffic through an internet gateway of their own;
# egress belongs in the shared inspection VPC. A routed IGW in a workload VPC is
# an uninspected exfiltration path.
#
# An IGW that nothing routes to carries no traffic. AWS requires exactly that for
# CloudFront VPC origins: an IGW attached to the VPC, with no route to it. That
# is the origin-protection pattern ZT-NET-014 recommends, so an unrouted IGW is
# not a violation. "Routed" is judged conservatively from the configuration: any
# aws_route with a gateway_id, any inline route referencing an IGW, or any NAT
# gateway makes every IGW in the plan count as routed. For aws_route,
# indirection cannot hide a route, at the cost of also counting virtual private
# gateway routes; for inline routes, see the limit noted below.
package main

import rego.v1

deny contains msg if {
	some igw in of_type("aws_internet_gateway")
	tier_of(igw) != "egress"
	some why in igw_routed
	msg := sprintf(
		"ZT-NET-003: %s is an internet gateway not tagged Tier=egress, and %s. Route egress through the shared inspection VPC, or tag this resource as the egress tier.",
		[igw.address, why],
	)
}

# Every managed-resource block in the configuration, at any module depth.
config_resources contains r if {
	walk(input.configuration, [_, r])
	is_object(r)
	r.mode == "managed"
	is_string(r.type)
}

igw_routed contains sprintf("%s routes via a gateway_id", [r.address]) if {
	some r in config_resources
	r.type == "aws_route"
	r.expressions.gateway_id
}

# Inline routes. `route` on these two types is an attribute that accepts block
# syntax, so the configuration records it as ONE expression: the per-field
# gateway_id is gone and only its references survive (verified against plan JSON,
# AWS provider 5.x). A literal route list appears as constant_value. The
# block-list shape is kept in case another provider version emits it. Unlike
# aws_route, an inline route whose gateway ID comes through a variable is not
# caught: its references cannot be told apart from a TGW or endpoint route.
inline_route_types := {"aws_route_table", "aws_default_route_table"}

igw_routed contains sprintf("%s has an inline route via a gateway_id", [r.address]) if {
	some r in config_resources
	r.type in inline_route_types
	some ref in r.expressions.route.references
	contains(ref, "aws_internet_gateway.")
}

igw_routed contains sprintf("%s has an inline route via a gateway_id", [r.address]) if {
	some r in config_resources
	r.type in inline_route_types
	some route in r.expressions.route.constant_value
	route.gateway_id != ""
}

igw_routed contains sprintf("%s has an inline route via a gateway_id", [r.address]) if {
	some r in config_resources
	r.type in inline_route_types
	is_array(r.expressions.route)
	some route in r.expressions.route
	route.gateway_id
}

igw_routed contains sprintf("%s implies a route to it", [nat.address]) if {
	some nat in of_type("aws_nat_gateway")
}
