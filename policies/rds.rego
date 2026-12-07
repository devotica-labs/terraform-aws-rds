# Evaluate against `terraform show -json` plan output:
#   conftest test plan.json --policy policies --namespace rds
package rds
import rego.v1

required_tags := {"ManagedBy", "Module"}

db_instances := [rc |
	some rc in input.resource_changes
	rc.mode == "managed"
	rc.type == "aws_db_instance"
	rc.change.after != null
]

# Read replicas take their backups from the source. Plan JSON renders an unset
# replicate_source_db as null, and a refreshed primary can carry "".
is_replica(after) if {
	not object.get(after, "replicate_source_db", null) in {null, ""}
}

# DENY 1: storage_encrypted must be true
deny contains msg if {
	some db in db_instances
	object.get(db.change.after, "storage_encrypted", false) != true
	msg := sprintf(
		"DENY: %v — storage_encrypted must be true (PCI-DSS 3.5, RBI CSF).",
		[db.address],
	)
}

# DENY 2: deletion_protection must be true
deny contains msg if {
	some db in db_instances
	object.get(db.change.after, "deletion_protection", false) != true
	msg := sprintf(
		"DENY: %v — deletion_protection must be true for production databases.",
		[db.address],
	)
}

# DENY 3: backup_retention_period >= 7 (skip replicas)
deny contains msg if {
	some db in db_instances
	not is_replica(db.change.after)
	object.get(db.change.after, "backup_retention_period", 0) < 7
	msg := sprintf(
		"DENY: %v — backup_retention_period must be >= 7 days (RBI data durability).",
		[db.address],
	)
}

# DENY 4: publicly_accessible must be false
deny contains msg if {
	some db in db_instances
	object.get(db.change.after, "publicly_accessible", true) == true
	msg := sprintf(
		"DENY: %v — publicly_accessible must be false.",
		[db.address],
	)
}

# DENY 5: Required tags. object.get on tags too, so a plan with no tags
# attribute at all is denied rather than skipped.
deny contains msg if {
	some db in db_instances
	some tag in required_tags
	not object.get(object.get(db.change.after, "tags", {}), tag, null)
	msg := sprintf(
		"DENY: %v — missing required tag: %v.",
		[db.address, tag],
	)
}
