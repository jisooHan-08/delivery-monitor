package terraform

import rego.v1

# Approved CloudStack service offerings
allowed_offerings := {
	"aef579fb-925b-4ef3-afa4-1aa72a3903ba",
	"4ef06575-4528-437c-a104-1efafeac3766",
}

# Select managed VM resources that will exist after apply
vm_resources contains resource if {
	some resource in input.resource_changes
	resource.type == "cloudstack_instance"
	resource.mode == "managed"
	resource.change.after != null
}

# P01: SSH keypair must be configured
deny contains msg if {
	some resource in vm_resources
	keypair := object.get(resource.change.after, "keypair", "")
	not valid_keypair(keypair)

	msg := sprintf(
		"P01: %s - SSH keypair is required",
		[resource.address],
	)
}

valid_keypair(value) if {
	is_string(value)
	trim_space(value) != ""
}

# P02: Only approved service offerings are allowed
deny contains msg if {
	some resource in vm_resources
	offering := object.get(
		resource.change.after,
		"service_offering",
		"",
	)
	not offering in allowed_offerings

	msg := sprintf(
		"P02: %s - Unapproved service offering",
		[resource.address],
	)
}

# P03: Expunge must be enabled
deny contains msg if {
	some resource in vm_resources
	object.get(resource.change.after, "expunge", false) != true

	msg := sprintf(
		"P03: %s - Expunge must be enabled",
		[resource.address],
	)
}

# Prevent an empty VM input from passing silently
deny contains "P00: No managed VM resources found" if {
	count(vm_resources) == 0
}

# Final policy decision
default allow := false

allow if {
	count(deny) == 0
}
