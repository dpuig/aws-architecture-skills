# ZT-DAT-005 — Access control is enforced at the resource.
#
# Resource policies fail open in a way identity policies do not: a bucket policy
# naming the wrong principal is silently world-readable. Encryption does nothing
# about a principal who is authorized and should not be.
package main

import rego.v1

resource_policy_types := {
	"aws_s3_bucket_policy",
	"aws_sqs_queue_policy",
	"aws_sns_topic_policy",
	"aws_kms_key",
	"aws_secretsmanager_secret_policy",
}

deny contains msg if {
	some r in resources
	r.type in resource_policy_types
	# Older OPA raises an error on invalid JSON instead of leaving it undefined.
	readable_json(policy_doc(r))
	doc := json.unmarshal(policy_doc(r))
	some stmt in statements(doc)
	stmt.Effect == "Allow"
	is_public_principal(stmt.Principal)
	not stmt.Condition
	msg := sprintf(
		"ZT-DAT-005: %s allows Principal '*' with no Condition. Scope to specific principals, or constrain with aws:PrincipalOrgID or aws:SourceVpce.",
		[r.address],
	)
}

policy_doc(r) := r.change.after.policy

# An unknown policy cannot be judged. aws_kms_key may leave `policy` unset,
# which gives AWS's default key policy: the account only, so not public.
deny contains msg if {
	some r in resources
	r.type in resource_policy_types
	is_unknown(r, "policy")
	not unset_in_config(r, "policy")
	msg := unverified("ZT-DAT-005", r, "policy")
}

deny contains msg if {
	some r in resources
	r.type in resource_policy_types
	not is_unknown(r, "policy")
	p := object.get(r.change.after, "policy", null)
	p != null
	not readable_json(p)
	msg := unverified_because("ZT-DAT-005", r, "policy is not readable JSON")
}

statements(doc) := s if {
	is_array(doc.Statement)
	s := doc.Statement
} else := [doc.Statement]

is_public_principal(p) if p == "*"

is_public_principal(p) if p.AWS == "*"

is_public_principal(p) if {
	is_array(p.AWS)
	"*" in p.AWS
}
