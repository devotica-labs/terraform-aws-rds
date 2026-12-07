package rds
import rego.v1

addr := "module.rds.aws_db_instance.this"

replica_addr := "module.rds.aws_db_instance.replica[0]"

good_after := {
	"storage_encrypted": true,
	"deletion_protection": true,
	"backup_retention_period": 7,
	"publicly_accessible": false,
	"replicate_source_db": null,
	"tags": {"ManagedBy": "devotica-terraform", "Module": "terraform-aws-rds"},
}

db(address, overrides) := {
	"address": address, "type": "aws_db_instance", "mode": "managed",
	"change": {"after": object.union(good_after, overrides)},
}

plan(overrides) := {"resource_changes": [db(addr, overrides)]}

replica(overrides) := db(replica_addr, object.union({"replicate_source_db": "devotica-prod-payments", "backup_retention_period": 0}, overrides))

test_compliant_plan_passes if {
	count(deny) == 0 with input as plan({})
}

test_compliant_primary_and_replica_pass if {
	count(deny) == 0 with input as {"resource_changes": [db(addr, {}), replica({})]}
}

test_other_resource_types_ignored if {
	count(deny) == 0 with input as {"resource_changes": [{"address": "module.rds.aws_db_parameter_group.this[0]", "type": "aws_db_parameter_group", "mode": "managed", "change": {"after": {"tags": {}}}}]}
}

test_deleted_instance_ignored if {
	count(deny) == 0 with input as {"resource_changes": [{"address": addr, "type": "aws_db_instance", "mode": "managed", "change": {"after": null}}]}
}

# DENY 1 — storage encryption
test_unencrypted_storage_denied if {
	sprintf("DENY: %v — storage_encrypted must be true (PCI-DSS 3.5, RBI CSF).", [addr]) in deny with input as plan({"storage_encrypted": false})
}

test_encryption_attribute_absent_denied if {
	count([m | some m in deny; contains(m, "storage_encrypted")]) == 1 with input as {"resource_changes": [{"address": addr, "type": "aws_db_instance", "mode": "managed", "change": {"after": object.remove(good_after, ["storage_encrypted"])}}]}
}

test_encrypted_storage_allowed if {
	count([m | some m in deny; contains(m, "storage_encrypted")]) == 0 with input as plan({})
}

# DENY 2 — deletion protection
test_deletion_protection_off_denied if {
	sprintf("DENY: %v — deletion_protection must be true for production databases.", [addr]) in deny with input as plan({"deletion_protection": false})
}

test_deletion_protection_on_allowed if {
	count([m | some m in deny; contains(m, "deletion_protection")]) == 0 with input as plan({})
}

# DENY 3 — backup retention (primaries only)
test_short_backup_retention_denied if {
	sprintf("DENY: %v — backup_retention_period must be >= 7 days (RBI data durability).", [addr]) in deny with input as plan({"backup_retention_period": 1})
}

test_empty_source_db_treated_as_primary if {
	count([m | some m in deny; contains(m, "backup_retention_period")]) == 1 with input as plan({"replicate_source_db": "", "backup_retention_period": 0})
}

test_backup_retention_seven_allowed if {
	count([m | some m in deny; contains(m, "backup_retention_period")]) == 0 with input as plan({"backup_retention_period": 7})
}

test_replica_without_backups_allowed if {
	count([m | some m in deny; contains(m, "backup_retention_period")]) == 0 with input as {"resource_changes": [replica({})]}
}

# DENY 4 — public access
test_publicly_accessible_denied if {
	sprintf("DENY: %v — publicly_accessible must be false.", [addr]) in deny with input as plan({"publicly_accessible": true})
}

test_public_replica_denied if {
	sprintf("DENY: %v — publicly_accessible must be false.", [replica_addr]) in deny with input as {"resource_changes": [replica({"publicly_accessible": true})]}
}

test_private_instance_allowed if {
	count([m | some m in deny; contains(m, "publicly_accessible")]) == 0 with input as plan({})
}

# DENY 5 — required tags
test_missing_managed_by_denied if {
	sprintf("DENY: %v — missing required tag: ManagedBy.", [addr]) in deny with input as plan({"tags": {"Module": "terraform-aws-rds"}})
}

test_missing_all_tags_denied if {
	count([m | some m in deny; contains(m, "missing required tag")]) == 2 with input as plan({"tags": {}})
}

test_tags_attribute_absent_denied if {
	count([m | some m in deny; contains(m, "missing required tag")]) == 2 with input as {"resource_changes": [{"address": addr, "type": "aws_db_instance", "mode": "managed", "change": {"after": object.remove(good_after, ["tags"])}}]}
}

test_required_tags_present_allowed if {
	count([m | some m in deny; contains(m, "missing required tag")]) == 0 with input as plan({})
}
