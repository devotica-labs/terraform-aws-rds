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
	"tags": {"ManagedBy": "devotica-terraform", "Module": "terraform-aws-rds", "Environment": "prod"},
}

# Replaces each top-level key of base that extra names. object.union alone merges
# nested objects, so {"tags": {}} would keep every tag and a missing-tag case could
# never be built.
override(base, extra) := object.union(object.remove(base, object.keys(extra)), extra)

db(address, overrides) := {
	"address": address, "type": "aws_db_instance", "mode": "managed",
	"change": {"after": override(good_after, overrides)},
}

plan(overrides) := {"resource_changes": [db(addr, overrides)]}

replica(overrides) := db(replica_addr, override({"replicate_source_db": "example-prod-payments", "backup_retention_period": 0}, overrides))

# A plan where `unknown` (change.after_unknown) marks attributes known only at apply.
# Unknown attributes are absent from change.after, as in real plan JSON.
plan_unknown(address, after, unknown) := {"resource_changes": [{
	"address": address, "type": "aws_db_instance", "mode": "managed",
	"change": {"after": after, "after_unknown": unknown},
}]}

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
	sprintf("DENY: %v — missing required tag: ManagedBy.", [addr]) in deny with input as plan({"tags": {"Module": "terraform-aws-rds", "Environment": "prod"}})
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

# DENY 6 — Environment tag value
test_environment_production_denied if {
	sprintf("DENY: %v — tag Environment must be one of dev, stage, prod.", [addr]) in deny with input as plan({"tags": {"ManagedBy": "devotica-terraform", "Module": "terraform-aws-rds", "Environment": "production"}})
}

test_environment_missing_denied if {
	count([m | some m in deny; contains(m, "tag Environment")]) == 1 with input as plan({"tags": {"ManagedBy": "devotica-terraform", "Module": "terraform-aws-rds"}})
}

test_environment_allowed_values if {
	every env in ["dev", "stage", "prod"] {
		count(deny) == 0 with input as plan({"tags": {"ManagedBy": "devotica-terraform", "Module": "terraform-aws-rds", "Environment": env}})
	}
}

# String booleans — AWS provider 6.x can write flags as strings in plan JSON
test_string_true_flags_allowed if {
	count(deny) == 0 with input as plan({"storage_encrypted": "true", "deletion_protection": "true", "publicly_accessible": "false"})
}

test_string_false_storage_encrypted_denied if {
	count([m | some m in deny; contains(m, "storage_encrypted")]) == 1 with input as plan({"storage_encrypted": "false"})
}

test_string_false_deletion_protection_denied if {
	count([m | some m in deny; contains(m, "deletion_protection")]) == 1 with input as plan({"deletion_protection": "false"})
}

test_string_true_publicly_accessible_denied if {
	count([m | some m in deny; contains(m, "publicly_accessible")]) == 1 with input as plan({"publicly_accessible": "true"})
}

test_publicly_accessible_absent_denied if {
	after := object.remove(good_after, ["publicly_accessible"])
	count([m | some m in deny; contains(m, "publicly_accessible")]) == 1 with input as plan_unknown(addr, after, {})
}

# Values known only at apply (plan JSON: absent from after, true in after_unknown)
test_storage_encrypted_unknown_allowed if {
	after := object.remove(good_after, ["storage_encrypted"])
	count([m | some m in deny; contains(m, "storage_encrypted")]) == 0 with input as plan_unknown(addr, after, {"storage_encrypted": true})
}

test_deletion_protection_unknown_still_denied if {
	after := object.remove(good_after, ["deletion_protection"])
	count([m | some m in deny; contains(m, "deletion_protection")]) == 1 with input as plan_unknown(addr, after, {"deletion_protection": true})
}

test_backup_retention_unknown_allowed if {
	after := object.remove(good_after, ["backup_retention_period"])
	count([m | some m in deny; contains(m, "backup_retention_period")]) == 0 with input as plan_unknown(addr, after, {"backup_retention_period": true})
}

test_backup_retention_absent_not_unknown_denied if {
	after := object.remove(good_after, ["backup_retention_period"])
	count([m | some m in deny; contains(m, "backup_retention_period")]) == 1 with input as plan_unknown(addr, after, {"backup_retention_period": false})
}

test_replica_with_unknown_source_skips_backup_rule if {
	after := override(object.remove(good_after, ["replicate_source_db"]), {"backup_retention_period": 0})
	count([m | some m in deny; contains(m, "backup_retention_period")]) == 0 with input as plan_unknown(replica_addr, after, {"replicate_source_db": true})
}

test_publicly_accessible_unknown_allowed if {
	after := object.remove(good_after, ["publicly_accessible"])
	count([m | some m in deny; contains(m, "publicly_accessible")]) == 0 with input as plan_unknown(addr, after, {"publicly_accessible": true})
}

test_tags_map_unknown_allowed if {
	after := object.remove(good_after, ["tags"])
	count([m | some m in deny; contains(m, "tag")]) == 0 with input as plan_unknown(addr, after, {"tags": true})
}

test_single_tag_unknown_allowed if {
	after := override(good_after, {"tags": {"ManagedBy": "devotica-terraform", "Module": "terraform-aws-rds"}})
	count([m | some m in deny; contains(m, "tag Environment")]) == 0 with input as plan_unknown(addr, after, {"tags": {"Environment": true}})
}

test_tags_absent_not_unknown_denied if {
	after := object.remove(good_after, ["tags"])
	count([m | some m in deny; contains(m, "tag")]) == 3 with input as plan_unknown(addr, after, {"tags": false})
}
