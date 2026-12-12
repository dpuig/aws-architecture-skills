# ZT-WLD-001 — AWS-hosted workloads use instance or task roles.
#
# AWS delivers temporary credentials to the compute resource directly, so a
# static key in an environment block on AWS-hosted compute is never a technical
# necessity — and it has no expiry.
package main

import rego.v1

credential_keys := {"AWS_ACCESS_KEY_ID", "AWS_SECRET_ACCESS_KEY", "AWS_SESSION_TOKEN"}

# Lambda environment variables.
deny contains msg if {
	some fn in of_type("aws_lambda_function")
	some env in fn.change.after.environment
	some k, _ in env.variables
	k in credential_keys
	msg := sprintf(
		"ZT-WLD-001: %s sets %s in its environment. Use the Lambda execution role; the SDK discovers those credentials automatically.",
		[fn.address, k],
	)
}

# ECS container definitions are a JSON string.
# One unknown value makes the whole variables map unknown, names included.
deny contains msg if {
	some fn in of_type("aws_lambda_function")
	lambda_env_unknown(fn)
	msg := unverified("ZT-WLD-001", fn, "environment.variables")
}

lambda_env_unknown(fn) if {
	is_unknown(fn, "environment")
	not unset_in_config(fn, "environment")
}

lambda_env_unknown(fn) if {
	some env in object.get(unknown_of(fn), "environment", [])
	object.get(env, "variables", false) == true
}

deny contains msg if {
	some td in of_type("aws_ecs_task_definition")
	is_unknown(td, "container_definitions")
	msg := unverified("ZT-WLD-001", td, "container_definitions")
}

deny contains msg if {
	some td in of_type("aws_ecs_task_definition")
	# Older OPA raises an error on invalid JSON instead of leaving it undefined.
	readable_json(td.change.after.container_definitions)
	defs := json.unmarshal(td.change.after.container_definitions)
	some container in defs
	some env in container.environment
	env.name in credential_keys
	msg := sprintf(
		"ZT-WLD-001: %s sets %s in container '%s'. Use the ECS task role instead.",
		[td.address, env.name, container.name],
	)
}
