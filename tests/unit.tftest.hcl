# Plan-only unit tests — no AWS credentials required.
#
# Mock values for the aws provider live in tests/mocks/aws.tfmock.hcl.

mock_provider "aws" {
  source = "./tests/mocks"
}

mock_provider "random" {}

variables {
  identifier             = "unit-test-db"
  engine                 = "postgres"
  engine_version         = "16.4"
  parameter_group_family = "postgres16"
  instance_class         = "db.t4g.medium"
  kms_key_arn            = "arn:aws:kms:xx-example-1:111122223333:key/12345678-1234-1234-1234-123456789012"
  db_subnet_group_name   = "test-subnet-group"
  vpc_security_group_ids = ["sg-1234567890abcdef0"]
  tags                   = { Environment = "dev" }
}

run "instance_planned" {
  command = plan
  assert {
    condition     = aws_db_instance.this.identifier == "unit-test-db"
    error_message = "DB identifier must match var.identifier."
  }
}

run "storage_always_encrypted" {
  command = plan
  assert {
    condition     = aws_db_instance.this.storage_encrypted == true
    error_message = "storage_encrypted must always be true — the module forces it."
  }
  assert {
    condition     = aws_db_instance.this.kms_key_id != ""
    error_message = "kms_key_id must be wired through."
  }
}

run "deletion_protection_default_on" {
  command = plan
  assert {
    condition     = aws_db_instance.this.deletion_protection == true
    error_message = "deletion_protection must default to true."
  }
}

run "iam_db_auth_default_on" {
  command = plan
  assert {
    condition     = aws_db_instance.this.iam_database_authentication_enabled == true
    error_message = "iam_database_authentication_enabled must default to true."
  }
}

run "multi_az_default_on" {
  command = plan
  assert {
    condition     = aws_db_instance.this.multi_az == true
    error_message = "multi_az must default to true (HA in fintech is non-negotiable)."
  }
}

run "publicly_accessible_always_false" {
  command = plan
  assert {
    condition     = aws_db_instance.this.publicly_accessible == false
    error_message = "publicly_accessible must always be false — the module refuses true."
  }
}

run "managed_master_password_default_on" {
  command = plan
  variables {
    manage_master_user_password = true
  }
  assert {
    condition     = aws_db_instance.this.manage_master_user_password == true
    error_message = "manage_master_user_password must propagate to the resource."
  }
}

run "default_port_postgres" {
  command = plan
  assert {
    condition     = aws_db_instance.this.port == 5432
    error_message = "Postgres engine must default to port 5432."
  }
}

run "default_port_mysql" {
  command = plan
  variables {
    engine                 = "mysql"
    engine_version         = "8.0.39"
    parameter_group_family = "mysql8.0"
  }
  assert {
    condition     = aws_db_instance.this.port == 3306
    error_message = "MySQL engine must default to port 3306."
  }
}

run "explicit_port_overrides_engine_default" {
  command = plan
  variables {
    port = 6543
  }
  assert {
    condition     = aws_db_instance.this.port == 6543
    error_message = "Explicit var.port must override engine default."
  }
}

run "enhanced_monitoring_role_created_when_interval_gt_0" {
  command = plan
  variables {
    monitoring_interval = 60
  }
  assert {
    condition     = length(aws_iam_role.enhanced_monitoring) == 1
    error_message = "Enhanced monitoring role must be created when monitoring_interval > 0."
  }
}

run "enhanced_monitoring_role_absent_when_interval_0" {
  command = plan
  assert {
    condition     = length(aws_iam_role.enhanced_monitoring) == 0
    error_message = "Enhanced monitoring role must NOT exist when monitoring_interval = 0."
  }
}

# v1.1.0: the managed parameter group is created by default (TLS enforcement),
# so the "no custom group" case is now the explicit bring-your-own path.
run "custom_parameter_group_only_when_family_and_params" {
  command = plan
  variables {
    create_parameter_group = false
    parameter_group_name   = "existing-tls-pg"
  }
  assert {
    condition     = length(aws_db_parameter_group.this) == 0
    error_message = "No managed parameter group when create_parameter_group = false."
  }
  assert {
    condition     = aws_db_instance.this.parameter_group_name == "existing-tls-pg"
    error_message = "The caller's parameter_group_name must be attached."
  }
}

run "custom_parameter_group_created_when_both_present" {
  command = plan
  variables {
    parameter_group_family = "postgres16"
    parameters = [
      { name = "log_connections", value = "1" }
    ]
  }
  assert {
    condition     = length(aws_db_parameter_group.this) == 1
    error_message = "Custom parameter group must be created when family + params both set."
  }
}

run "tags_merged_with_defaults" {
  command = plan
  assert {
    condition     = aws_db_instance.this.tags["ManagedBy"] == "devotica-terraform"
    error_message = "Module-default tag ManagedBy must be merged."
  }
  assert {
    condition     = aws_db_instance.this.tags["Module"] == "terraform-aws-rds"
    error_message = "Module-default tag Module must be terraform-aws-rds."
  }
}

run "parameter_group_created_by_default" {
  command = plan
  assert {
    condition     = length(aws_db_parameter_group.this) == 1
    error_message = "Parameter group must be created by default."
  }
}

run "force_ssl_is_set" {
  command = plan
  assert {
    condition = anytrue([
      for p in aws_db_parameter_group.this[0].parameter :
      p.name == "rds.force_ssl" && p.value == "1"
    ])
    error_message = "rds.force_ssl must be set to 1 in the parameter group."
  }
}

run "module_tags_cannot_be_overridden" {
  command = plan
  variables {
    tags = {
      Environment = "dev"
      ManagedBy   = "attacker"
      Module      = "attacker"
      custom      = "my-value"
    }
  }
  assert {
    condition     = aws_db_instance.this.tags["ManagedBy"] == "devotica-terraform"
    error_message = "ManagedBy tag must not be overridable by var.tags."
  }
  assert {
    condition     = aws_db_instance.this.tags["Module"] == "terraform-aws-rds"
    error_message = "Module tag must not be overridable by var.tags."
  }
  assert {
    condition     = aws_db_instance.this.tags["custom"] == "my-value"
    error_message = "Custom caller tags must pass through."
  }
}

run "read_replica_count" {
  command = plan
  variables {
    replica_count = 2
  }
  assert {
    condition     = length(aws_db_instance.replica) == 2
    error_message = "Two read replicas must be planned when replica_count = 2."
  }
}

# TLS: without a managed or named parameter group the instance would use the AWS
# default group (no TLS enforcement); the parameter_group_name validation refuses it.
run "reject_default_parameter_group" {
  command = plan
  variables {
    create_parameter_group = false
    parameter_group_name   = null
  }
  expect_failures = [var.parameter_group_name]
}

run "reject_blank_parameter_group_name" {
  command = plan
  variables {
    create_parameter_group = false
    parameter_group_name   = "  "
  }
  expect_failures = [var.parameter_group_name]
}

# ---------------------------------------------------------------------------
# Additional coverage for the v1.1.0 parameter group + replica behaviour.
# ---------------------------------------------------------------------------

run "mysql_enforces_require_secure_transport" {
  command = plan
  variables {
    engine                 = "mysql"
    engine_version         = "8.0.39"
    parameter_group_family = ""
  }
  assert {
    condition     = aws_db_parameter_group.this[0].family == "mysql8.0"
    error_message = "Family must be derived from engine + engine_version when parameter_group_family is empty."
  }
  assert {
    condition = anytrue([
      for p in aws_db_parameter_group.this[0].parameter :
      p.name == "require_secure_transport" && p.value == "1"
    ])
    error_message = "MySQL must enforce TLS with require_secure_transport = 1."
  }
  assert {
    condition     = alltrue([for p in aws_db_parameter_group.this[0].parameter : p.name != "rds.force_ssl"])
    error_message = "rds.force_ssl does not exist in the MySQL family and must not be set."
  }
}

run "postgres_family_derived_from_engine_version" {
  command = plan
  variables {
    parameter_group_family = ""
  }
  assert {
    condition     = aws_db_parameter_group.this[0].family == "postgres16"
    error_message = "Postgres 16.4 must derive the postgres16 family."
  }
}

run "caller_parameters_merged_with_tls_parameter" {
  command = plan
  variables {
    parameters       = [{ name = "log_connections", value = "1" }]
    extra_parameters = [{ name = "shared_preload_libraries", value = "pg_stat_statements" }]
  }
  assert {
    condition     = length(aws_db_parameter_group.this[0].parameter) == 3
    error_message = "TLS parameter + parameters + extra_parameters must all be in the group."
  }
  assert {
    condition = anytrue([
      for p in aws_db_parameter_group.this[0].parameter :
      p.name == "shared_preload_libraries" && p.apply_method == "pending-reboot"
    ])
    error_message = "extra_parameters must default apply_method to pending-reboot."
  }
}

run "caller_cannot_disable_force_ssl" {
  command = plan
  variables {
    extra_parameters = [{ name = "rds.force_ssl", value = "0" }]
  }
  expect_failures = [aws_db_parameter_group.this]
}

run "replicas_inherit_primary_settings" {
  command = plan
  variables {
    replica_count              = 2
    replica_instance_class     = "db.t4g.large"
    replica_availability_zones = ["example-az-a", "example-az-b"]
  }
  assert {
    condition     = aws_db_instance.replica[0].identifier == "unit-test-db-replica-1" && aws_db_instance.replica[1].identifier == "unit-test-db-replica-2"
    error_message = "Replica identifiers must be <identifier>-replica-N."
  }
  assert {
    condition     = alltrue([for r in aws_db_instance.replica : r.replicate_source_db == "unit-test-db"])
    error_message = "Replicas must replicate from the primary."
  }
  assert {
    condition     = alltrue([for r in aws_db_instance.replica : r.storage_encrypted && r.kms_key_id == var.kms_key_arn && r.publicly_accessible == false])
    error_message = "Replicas must be encrypted with the workload key and private."
  }
  assert {
    condition     = aws_db_instance.replica[1].availability_zone == "example-az-b" && aws_db_instance.replica[0].instance_class == "db.t4g.large"
    error_message = "Replica AZs and instance class must come from the replica_* inputs."
  }
  assert {
    condition     = alltrue([for r in aws_db_instance.replica : r.tags["Role"] == "replica" && r.tags["ManagedBy"] == "devotica-terraform"])
    error_message = "Replicas must carry the module tags plus Role = replica."
  }
}

run "replica_az_count_must_match" {
  command = plan
  variables {
    replica_count              = 2
    replica_availability_zones = ["example-az-a"]
  }
  expect_failures = [var.replica_availability_zones]
}

run "replica_count_upper_bound" {
  command = plan
  variables {
    replica_count = 6
  }
  expect_failures = [var.replica_count]
}

# ---------------------------------------------------------------------------
# kms_key_arn — any AWS partition
# ---------------------------------------------------------------------------
run "kms_key_arn_aws_partition_allowed" {
  command = plan
  assert {
    condition     = aws_db_instance.this.kms_key_id == var.kms_key_arn
    error_message = "An arn:aws:kms: key must be accepted."
  }
}

run "kms_key_arn_gov_partition_allowed" {
  command = plan
  variables {
    kms_key_arn = "arn:aws-us-gov:kms:xx-example-1:111122223333:key/12345678-1234-1234-1234-123456789012"
  }
  assert {
    condition     = aws_db_instance.this.kms_key_id == "arn:aws-us-gov:kms:xx-example-1:111122223333:key/12345678-1234-1234-1234-123456789012"
    error_message = "An arn:aws-us-gov:kms: key must be accepted."
  }
}

run "kms_key_arn_cn_partition_allowed" {
  command = plan
  variables {
    kms_key_arn = "arn:aws-cn:kms:xx-example-1:111122223333:key/12345678-1234-1234-1234-123456789012"
  }
  assert {
    condition     = aws_db_instance.this.kms_key_id == "arn:aws-cn:kms:xx-example-1:111122223333:key/12345678-1234-1234-1234-123456789012"
    error_message = "An arn:aws-cn:kms: key must be accepted."
  }
}

run "reject_kms_key_arn_other_service" {
  command = plan
  variables {
    kms_key_arn = "arn:aws:iam::111122223333:role/example-role"
  }
  expect_failures = [var.kms_key_arn]
}

run "reject_kms_key_arn_bare_key_id" {
  command = plan
  variables {
    kms_key_arn = "12345678-1234-1234-1234-123456789012"
  }
  expect_failures = [var.kms_key_arn]
}

# ---------------------------------------------------------------------------
# Environment tag — validation on var.tags
# ---------------------------------------------------------------------------
run "reject_environment_production" {
  command = plan
  variables {
    tags = { Environment = "production" }
  }
  expect_failures = [var.tags]
}

run "reject_missing_environment_tag" {
  command = plan
  variables {
    tags = { Project = "example" }
  }
  expect_failures = [var.tags]
}

run "environment_dev_allowed" {
  command = plan
  variables {
    tags = { Environment = "dev" }
  }
  assert {
    condition     = aws_db_instance.this.tags["Environment"] == "dev"
    error_message = "Environment = dev must be accepted and applied."
  }
}

run "environment_stage_allowed" {
  command = plan
  variables {
    tags = { Environment = "stage" }
  }
  assert {
    condition     = aws_db_instance.this.tags["Environment"] == "stage"
    error_message = "Environment = stage must be accepted and applied."
  }
}

run "environment_prod_allowed" {
  command = plan
  variables {
    tags = { Environment = "prod" }
  }
  assert {
    condition     = aws_db_instance.this.tags["Environment"] == "prod"
    error_message = "Environment = prod must be accepted and applied."
  }
}

# ---------------------------------------------------------------------------
# Replicas copy tags to snapshots exactly like the primary (var.copy_tags_to_snapshot)
# ---------------------------------------------------------------------------
run "replica_copy_tags_to_snapshot_matches_primary_default" {
  command = plan
  variables {
    replica_count = 1
  }
  assert {
    condition     = aws_db_instance.replica[0].copy_tags_to_snapshot == aws_db_instance.this.copy_tags_to_snapshot && aws_db_instance.this.copy_tags_to_snapshot == true
    error_message = "A replica must copy tags to snapshots like the primary (default true)."
  }
}

run "replica_copy_tags_to_snapshot_matches_primary_when_off" {
  command = plan
  variables {
    replica_count         = 1
    copy_tags_to_snapshot = false
  }
  assert {
    condition     = aws_db_instance.replica[0].copy_tags_to_snapshot == aws_db_instance.this.copy_tags_to_snapshot && aws_db_instance.this.copy_tags_to_snapshot == false
    error_message = "A replica must follow copy_tags_to_snapshot = false like the primary."
  }
}
