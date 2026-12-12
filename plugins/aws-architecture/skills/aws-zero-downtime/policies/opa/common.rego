# Shared helpers for ZD policies. Conftest merges all files in this package.
#
# Scope note: this directory holds only resource-shape assertions. The
# architectural invariants — AZ spread, capacity surviving N-1, Multi-AZ by tier
# — live in validate.sh Stage 4 because they need the criticality tier and must
# reason across resources. Implementing them here as well would create two
# sources of truth that drift.
package main

import rego.v1

resources contains r if {
	some r in input.resource_changes
	r.change.actions != ["delete"]
	r.change.actions != ["no-op"]
}

of_type(t) := [r | some r in resources; r.type == t]

# Workload criticality, from conftest --data (validate.sh writes it). Absent or
# malformed means 0: the strictest tier, so a missing input cannot relax a check.
workload_criticality := data.criticality if {
	is_number(data.criticality)
} else := 0

# --- Plan values that may not be known yet ----------------------------------
# Keep this block identical in aws-zero-trust and aws-zero-downtime: each suite
# loads only its own directory, and validate.sh loads both. tests/run.sh checks.
#
# A value unknown until apply is missing from change.after and true in
# change.after_unknown. A rule that reads only `after` sees nothing and stays
# silent, which reads as a pass. Each rule handles three cases instead: known,
# unset, and unknown. Unknown becomes a deny that starts "<ID> unverified:";
# validate.sh files it as `skipped`, and a bare conftest run fails on it.

unknown_of(r) := object.get(r.change, "after_unknown", {})

# The whole attribute is unknown until apply.
is_unknown(r, _) if unknown_of(r) == true

is_unknown(r, attr) if object.get(unknown_of(r), attr, false) == true

# Unknown anywhere inside an after_unknown value: the value itself, or any
# flag in its lists and objects.
part_unknown(v) if {
	walk(v, [_, x])
	x == true
}

# The resource's block in `configuration`, found through its module path.
# Undefined when the plan has no configuration, which no rule reads as "unset".
config_of(r) := c if {
	names := [m[1] | some m in regex.find_all_string_submatch_n(`module\.([^.\[]+)`, object.get(r, "module_address", ""), -1)]
	path := [x | some n in names; some x in ["module_calls", n, "module"]]
	module := object.get(input.configuration.root_module, path, {})
	some c in object.get(module, "resources", [])
	c.mode == "managed"
	c.type == r.type
	c.name == r.name
}

# An unknown attribute that the configuration never sets was left to the
# provider's default. This holds for attributes and for aws_security_group's
# ingress, where Terraform keeps a placeholder rule even for a dynamic block
# with an unknown for_each. It does not hold for other blocks: a `dynamic`
# block leaves no expression in configuration.
unset_in_config(r, attr) if {
	c := config_of(r)
	not object.get(object.get(c, "expressions", {}), attr, false)
}

# A policy or definitions string that parses as JSON.
readable_json(s) if {
	is_string(s)
	json.is_valid(s)
}

unverified(id, r, attr) := sprintf(
	"%s unverified: %s: %s is not known until apply, so this check cannot run. Make the value known at plan time, or have a person review it and record the decision.",
	[id, r.address, attr],
)

# For a value that is known but cannot be judged.
unverified_because(id, r, reason) := sprintf(
	"%s unverified: %s: %s, so this check cannot run. Have a person review it and record the decision.",
	[id, r.address, reason],
)
