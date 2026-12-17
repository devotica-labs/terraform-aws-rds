# Integration tests — apply + assert + destroy.
# Requires real AWS credentials AND pre-existing networking (subnet group + SG).
# Triggered via workflow_dispatch on integration.yml.
#
# The region comes from the AWS_REGION environment variable. kms_key_arn,
# db_subnet_group_name and vpc_security_group_ids come from TF_VAR_*
# (integration.yml); they are deliberately not set here, because file-level
# values override TF_VAR_*. The master password is AWS-managed by default, so
# nothing has to be generated.
#
# Run manually:
#   AWS_REGION=<region> TF_VAR_kms_key_arn=<kms-key-arn> \
#   TF_VAR_db_subnet_group_name=<subnet-group> \
#   TF_VAR_vpc_security_group_ids='["<sg-id>"]' \
#   terraform test -filter=tests/integration.tftest.hcl

provider "aws" {}

variables {
  identifier     = "integ-test-rds"
  engine         = "postgres"
  engine_version = "16.4"
  instance_class = "db.t4g.micro"

  allocated_storage     = 20
  max_allocated_storage = 50

  # Faster destroy for the integration test
  skip_final_snapshot = true

  # The test database is ephemeral: deletion protection would block the final destroy.
  deletion_protection = false

  tags = { Environment = "dev", Ephemeral = "true" }
}

run "apply_and_assert" {
  command = apply

  assert {
    condition     = aws_db_instance.this.arn != ""
    error_message = "DB instance ARN must be set after apply."
  }
  assert {
    condition     = aws_db_instance.this.storage_encrypted == true
    error_message = "Storage must be encrypted."
  }
  assert {
    condition     = aws_db_instance.this.iam_database_authentication_enabled == true
    error_message = "IAM database auth must be on."
  }
  assert {
    condition     = aws_db_instance.this.deletion_protection == false
    error_message = "deletion_protection must be wired through (the ephemeral test database sets it to false)."
  }
}
