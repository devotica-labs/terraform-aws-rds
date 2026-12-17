# Evaluate against `terraform show -json` plan output:
#   conftest test plan.json --policy policies --namespace rds
package rds
import rego.v1

required_tags := {"ManagedBy", "Module"}

# Matches the validation on var.tags in variables.tf.
allowed_environments := {"dev", "stage", "prod"}

db_instances := [rc |
	some rc in input.resource_changes
	rc.mode == "managed"
	rc.type == "aws_db_instance"
	rc.change.after != null
]

# A value only known at apply is left out of change.after and marked true in
# change.after_unknown. A missing or null attribute that is NOT marked unknown is
# genuinely unset.
unknown(db, key) if object.get(object.get(db.change, "after_unknown", {}), key, false) == true

# Any unknown tag value makes the whole tags map unknown in plan JSON; a single tag
# can also be marked unknown on its own.
tag_unknown(db, _) if unknown(db, "tags")

tag_unknown(db, tag) if {
	tags_unknown := object.get(object.get(db.change, "after_unknown", {}), "tags", {})
	is_object(tags_unknown)
	object.get(tags_unknown, tag, false) == true
}

# AWS provider 6.x can report boolean flags as strings in plan JSON. Accept both forms.
flag_true(after, key) if object.get(after, key, null) in {true, "true"}

flag_false(after, key) if object.get(after, key, null) in {false, "false"}

# A tag counts as set only when it is a non-empty string. `not object.get(..., null)`
# would never fire: null is a value in Rego, not false.
tag_set(after, tag) if {
	value := object.get(object.get(after, "tags", {}), tag, null)
	is_string(value)
	value != ""
}

# Read replicas take their backups from the source. Plan JSON renders an unset
# replicate_source_db as null, and a refreshed primary can carry "". The module only
# sets replicate_source_db on replicas, so an unknown value is a replica too.
is_replica(db) if {
	not object.get(db.change.after, "replicate_source_db", null) in {null, ""}
}

is_replica(db) if unknown(db, "replicate_source_db")

# DENY 1: storage_encrypted must be true. The module hardcodes true, so an unknown
# value is not denied.
deny contains msg if {
	some db in db_instances
	not flag_true(db.change.after, "storage_encrypted")
	not unknown(db, "storage_encrypted")
	msg := sprintf(
		"DENY: %v — storage_encrypted must be true (PCI-DSS 3.5, RBI CSF).",
		[db.address],
	)
}

# DENY 2: deletion_protection must be true. Callers may set it to false and nothing
# in the module enforces it at apply, so an unknown value is still denied.
deny contains msg if {
	some db in db_instances
	not flag_true(db.change.after, "deletion_protection")
	msg := sprintf(
		"DENY: %v — deletion_protection must be true for production databases.",
		[db.address],
	)
}

# DENY 3: backup_retention_period >= 7 (skip replicas). The variable validation
# (7-35) enforces it at apply, so an unknown value is not denied.
deny contains msg if {
	some db in db_instances
	not is_replica(db)
	not unknown(db, "backup_retention_period")
	object.get(db.change.after, "backup_retention_period", 0) < 7
	msg := sprintf(
		"DENY: %v — backup_retention_period must be >= 7 days (RBI data durability).",
		[db.address],
	)
}

# DENY 4: publicly_accessible must be false. The variable validation refuses true and
# replicas hardcode false, so an unknown value is not denied; absent is denied.
deny contains msg if {
	some db in db_instances
	not flag_false(db.change.after, "publicly_accessible")
	not unknown(db, "publicly_accessible")
	msg := sprintf(
		"DENY: %v — publicly_accessible must be false.",
		[db.address],
	)
}

# DENY 5: Required tags. ManagedBy and Module are module constants, so a tag that is
# only known at apply counts as set.
deny contains msg if {
	some db in db_instances
	some tag in required_tags
	not tag_set(db.change.after, tag)
	not tag_unknown(db, tag)
	msg := sprintf(
		"DENY: %v — missing required tag: %v.",
		[db.address, tag],
	)
}

# DENY 6: Environment tag must be dev, stage or prod. The var.tags validation checks
# the value at apply, so an unknown value is not denied.
deny contains msg if {
	some db in db_instances
	not object.get(object.get(db.change.after, "tags", {}), "Environment", null) in allowed_environments
	not tag_unknown(db, "Environment")
	msg := sprintf(
		"DENY: %v — tag Environment must be one of dev, stage, prod.",
		[db.address],
	)
}
