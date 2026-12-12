# ZT-DAT-006 — Encryption in transit is enforced.
#
# "Internal traffic is trusted" is the assumption Zero Trust exists to remove.
# A plaintext listener is permitted only when its sole action is a redirect to
# HTTPS — serving over HTTP is not the same as redirecting from it.
package main

import rego.v1

listener_types := {"aws_lb_listener", "aws_alb_listener"}

listeners contains l if {
	some l in resources
	l.type in listener_types
}

# An unset protocol is the provider's default for an Application Load
# Balancer: HTTP.
listener_protocol(l) := upper(p) if {
	p := object.get(l.change.after, "protocol", null)
	is_string(p)
} else := "HTTP" if {
	is_unknown(l, "protocol")
	unset_in_config(l, "protocol")
}

deny contains msg if {
	some l in listeners
	is_unknown(l, "protocol")
	not unset_in_config(l, "protocol")
	msg := unverified("ZT-DAT-006", l, "protocol")
}

deny contains msg if {
	some l in listeners
	listener_protocol(l) == "HTTP"
	not redirects_to_https(l)
	not actions_unknown(l)
	msg := sprintf(
		"ZT-DAT-006: %s serves plaintext HTTP. Terminate TLS, or make the listener's only action a redirect to HTTPS.",
		[l.address],
	)
}

deny contains msg if {
	some l in listeners
	listener_protocol(l) == "HTTP"
	not redirects_to_https(l)
	actions_unknown(l)
	msg := unverified("ZT-DAT-006", l, "default_action")
}

redirects_to_https(listener) if {
	some action in object.get(listener.change.after, "default_action", [])
	action.type == "redirect"
	some redirect in action.redirect
	upper(redirect.protocol) == "HTTPS"
}

actions_unknown(l) if is_unknown(l, "default_action")

actions_unknown(l) if {
	some action in object.get(unknown_of(l), "default_action", [])
	object.get(action, "type", false) == true
}

actions_unknown(l) if {
	some action in object.get(unknown_of(l), "default_action", [])
	part_unknown(object.get(action, "redirect", false))
}

# Policy names, as in the ELB documentation. Anything else is unverified
# rather than guessed.
tls_ok_policy := `^ELBSecurityPolicy-(TLS13-1-[23]|TLS-1-2|FS-1-2)-.+$`

tls_old_policy := `^ELBSecurityPolicy-((TLS13-1-[01]|TLS-1-[01]|FS-1-1)-.+|2016-08|2015-05|FS-2018-06)$`

deny contains msg if {
	some l in listeners
	listener_protocol(l) in {"HTTPS", "TLS"}
	policy := object.get(l.change.after, "ssl_policy", null)
	is_string(policy)
	regex.match(tls_old_policy, policy)
	msg := sprintf(
		"ZT-DAT-006: %s uses ssl_policy %s, which permits TLS 1.0 or 1.1. Require TLS 1.2 or above.",
		[l.address, policy],
	)
}

# Unset, the provider uses ELBSecurityPolicy-2016-08, which permits TLS 1.0.
deny contains msg if {
	some l in listeners
	listener_protocol(l) in {"HTTPS", "TLS"}
	is_unknown(l, "ssl_policy")
	unset_in_config(l, "ssl_policy")
	msg := sprintf(
		"ZT-DAT-006: %s does not set ssl_policy, and the default permits TLS 1.0. Require TLS 1.2 or above.",
		[l.address],
	)
}

deny contains msg if {
	some l in listeners
	listener_protocol(l) in {"HTTPS", "TLS"}
	is_unknown(l, "ssl_policy")
	not unset_in_config(l, "ssl_policy")
	msg := unverified("ZT-DAT-006", l, "ssl_policy")
}

deny contains msg if {
	some l in listeners
	listener_protocol(l) in {"HTTPS", "TLS"}
	not is_unknown(l, "ssl_policy")
	policy := object.get(l.change.after, "ssl_policy", null)
	not tls_policy_known(policy)
	msg := unverified_because("ZT-DAT-006", l, sprintf("ssl_policy %v is not a policy this check recognises", [policy]))
}

tls_policy_known(p) if {
	is_string(p)
	regex.match(tls_ok_policy, p)
}

tls_policy_known(p) if {
	is_string(p)
	regex.match(tls_old_policy, p)
}
