# ZT-IDN-006 — Policies grant least privilege.
#
# The test is deliberately crude: a wildcard action AND a wildcard resource in
# the same Allow statement. That pattern is unambiguous, and catching it in the
# plan is worth more than a sophisticated analysis nobody runs.
#
# A wildcard action is "*" or a whole service ("s3:*"). NotAction and
# NotResource in an Allow grant everything not listed, so they count as
# wildcards too.
package main

import rego.v1

policy_bearing_types := {
	"aws_iam_policy",
	"aws_iam_role_policy",
	"aws_iam_user_policy",
	"aws_iam_group_policy",
}

deny contains msg if {
	some r in resources
	r.type in policy_bearing_types
	# Older OPA raises an error on invalid JSON instead of leaving it undefined.
	readable_json(r.change.after.policy)
	doc := json.unmarshal(r.change.after.policy)
	some stmt in statements(doc)
	stmt.Effect == "Allow"
	wide_action(stmt)
	wide_resource(stmt)
	msg := sprintf(
		"ZT-IDN-006: %s allows a wildcard action on Resource '*'. Scope to specific actions and resource ARNs; use Access Analyzer policy generation from CloudTrail activity to find the real set.",
		[r.address],
	)
}

# One unknown inside jsonencode(...) makes the whole policy unknown; policies
# that name ARNs created in the same plan usually are.
deny contains msg if {
	some r in resources
	r.type in policy_bearing_types
	is_unknown(r, "policy")
	msg := unverified("ZT-IDN-006", r, "policy")
}

deny contains msg if {
	some r in resources
	r.type in policy_bearing_types
	not is_unknown(r, "policy")
	not readable_json(object.get(r.change.after, "policy", null))
	msg := unverified_because("ZT-IDN-006", r, "policy is not readable JSON")
}

# Statement may be a single object or a list.
statements(doc) := s if {
	is_array(doc.Statement)
	s := doc.Statement
} else := [doc.Statement]

wide_action(stmt) if wildcard_action(stmt.Action)

wide_action(stmt) if object.get(stmt, "NotAction", null) != null

wide_resource(stmt) if has_wildcard(stmt.Resource)

wide_resource(stmt) if object.get(stmt, "NotResource", null) != null

wildcard_action(v) if {
	is_string(v)
	service_wildcard(v)
}

wildcard_action(v) if {
	is_array(v)
	some a in v
	is_string(a)
	service_wildcard(a)
}

service_wildcard(a) if a == "*"

service_wildcard(a) if endswith(a, ":*")

has_wildcard(v) if v == "*"

has_wildcard(v) if {
	is_array(v)
	"*" in v
}
