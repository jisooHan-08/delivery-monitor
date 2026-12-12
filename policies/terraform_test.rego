package terraform

import rego.v1

# Test fixture generator
make_plan(keypair, offering, expunge) := {
	"resource_changes": [
		{
			"address": "cloudstack_instance.servers[\"app1\"]",
			"mode": "managed",
			"type": "cloudstack_instance",
			"change": {
				"actions": ["create"],
				"after": {
					"keypair": keypair,
					"service_offering": offering,
					"expunge": expunge,
				},
			},
		},
	],
}

small := "aef579fb-925b-4ef3-afa4-1aa72a3903ba"

medium := "4ef06575-4528-437c-a104-1efafeac3766"

# Test 01: Valid Small instance
test_valid_small_instance if {
	plan := make_plan("delivery-monitor-deploy", small, true)

	allow with input as plan
}

# Test 02: Valid Medium instance
test_valid_medium_instance if {
	plan := make_plan("delivery-monitor-deploy", medium, true)

	allow with input as plan
}

# Test 03: Missing SSH keypair
test_missing_keypair if {
	plan := make_plan("", small, true)

	violations := deny with input as plan

	count(violations) == 1
	some msg in violations
	startswith(msg, "P01:")
	not allow with input as plan
}

# Test 04: Null SSH keypair
test_null_keypair if {
	plan := make_plan(null, small, true)

	violations := deny with input as plan

	count(violations) == 1
	some msg in violations
	startswith(msg, "P01:")
	not allow with input as plan
}

# Test 05: Unapproved service offering
test_unapproved_offering if {
	plan := make_plan(
		"delivery-monitor-deploy",
		"unapproved-large-instance",
		true,
	)

	violations := deny with input as plan

	count(violations) == 1
	some msg in violations
	startswith(msg, "P02:")
	not allow with input as plan
}

# Test 06: Expunge disabled
test_expunge_disabled if {
	plan := make_plan("delivery-monitor-deploy", small, false)

	violations := deny with input as plan

	count(violations) == 1
	some msg in violations
	startswith(msg, "P03:")
	not allow with input as plan
}

# Test 07: Multiple policy violations
test_multiple_violations if {
	plan := make_plan("", "unapproved-instance", false)

	violations := deny with input as plan

	count(violations) == 3
	not allow with input as plan
}

# Test 08: Empty input must not pass
test_empty_plan if {
	plan := {"resource_changes": []}

	violations := deny with input as plan

	count(violations) == 1
	"P00: No managed VM resources found" in violations
	not allow with input as plan
}
