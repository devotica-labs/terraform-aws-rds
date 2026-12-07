# Changelog

All notable changes to this module are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the module
follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

Releases are cut automatically by `release-please` on merge to `main`,
driven by Conventional Commit prefixes (`feat:` → minor, `fix:`/`docs:`/`chore:` → patch,
`feat!:` or `BREAKING CHANGE:` footer → major).

## [1.1.0](https://github.com/devotica-labs/terraform-aws-rds/compare/v0.1.1...v1.1.0) (2026-12-07)


### Features

* **rds:** enterprise-grade security hardening v1.1.0 ([171051b](https://github.com/devotica-labs/terraform-aws-rds/commit/171051bea82df8ca315e0b5acda88ac008e0121a))


### Miscellaneous Chores

* set release version ([007ae9a](https://github.com/devotica-labs/terraform-aws-rds/commit/007ae9ad8033acb29efc9989ff01a770ddc0f0c7))

## [1.1.0] - 2026-12-07

### Added (Kumar Abhinav review — Priority Fix)
- **TLS enforcement**: The `aws_db_parameter_group` resource is now created by
  default and locks TLS on: `rds.force_ssl=1` for PostgreSQL and
  `require_secure_transport=1` for MySQL / MariaDB (`rds.force_ssl` does not
  exist in those families and AWS rejects it). Disable with
  `create_parameter_group = false` and supply your own via
  `parameter_group_name`. `check "tls_enforcement"` fires if neither is set.
  A precondition refuses any caller parameter that sets the TLS parameter to a
  value other than 1.
- New `extra_parameters` input (apply_method defaults to `pending-reboot`).
  The existing `parameters` input is kept and merged into the same group.
- `parameter_group_family` now defaults to a family derived from `engine` +
  `engine_version` (e.g. `postgres16`, `mysql8.0`, `mariadb10.11`) when left
  empty; an explicit value still wins.
- **Read replicas**: New `replica_count` variable (default 0, max 5) creates
  `aws_db_instance.replica[*]`, plus `replica_instance_class` and
  `replica_availability_zones`. Each replica inherits encryption (same KMS key),
  the parameter group, the subnet group, security groups, enhanced monitoring
  and Performance Insights settings from the primary's inputs. New outputs
  `replica_instance_ids` and `replica_endpoints`.
- **OPA policy**: Added `policies/rds.rego` enforcing encryption,
  deletion protection, backup retention (primaries only), no public access,
  and tags, with tests in `policies/rds_test.rego`. The policy is not yet wired
  into CI; the shared conftest job loads only the central policy pack.

### Changed
- Provider version updated to `>= 6.44, < 7.0`.
- Terraform version updated to `>= 1.11.0`. CI raised to 1.11.4. Examples
  aligned to the same constraints.
- Tag merge order fixed: `ManagedBy = "devotica-terraform"` and `Module`
  cannot be overridden by `var.tags`.
- **Upgrade impact**: the managed parameter group uses `name_prefix =
  "<identifier>-pg-"` (previously the fixed name `<identifier>-pg`) so
  `create_before_destroy` can build a replacement group, for example on a
  family change during a major version upgrade, before the old one is
  removed. Instances that had no custom group now get the managed group;
  instances that had one get a replacement group. The new TLS parameter uses
  `pending-reboot`, so it takes effect at the next reboot.
- `parameter_group_name` output now also reports a caller-supplied group.

### Notes on the replica implementation
- The module manages no `aws_db_subnet_group` or `aws_security_group`
  resources, so replicas use the caller-supplied `db_subnet_group_name` and
  `vpc_security_group_ids`, not module-created resources.
- There are no `storage_encrypted` or `kms_key_id` inputs: replicas set
  `storage_encrypted = true` (the module never creates plaintext storage) and
  `kms_key_id = var.kms_key_arn`, the same as the primary.
- Replicas set `backup_retention_period = 0` and `skip_final_snapshot = true`;
  the source instance is the backup system of record.
- Replica identifiers are `<identifier>-replica-N`. `identifier` must be 53
  characters or fewer when `replica_count > 0` to stay within the RDS
  63-character limit.

### Tests
- Added mock provider source file (`tests/mocks/aws.tfmock.hcl`).
- Added tests: `parameter_group_created_by_default`, `force_ssl_is_set`,
  `module_tags_cannot_be_overridden`, `read_replica_count`,
  `tls_enforcement_check_fires_without_pg`, `mysql_enforces_require_secure_transport`,
  `postgres_family_derived_from_engine_version`,
  `caller_parameters_merged_with_tls_parameter`, `caller_cannot_disable_force_ssl`,
  `replicas_inherit_primary_settings`, `replica_az_count_must_match`,
  `replica_count_upper_bound`.
- `custom_parameter_group_only_when_family_and_params` now covers the
  bring-your-own path (`create_parameter_group = false`), because a group is
  created by default. `tags_merged_with_defaults` expects the new `ManagedBy`
  value. `default_port_mysql` sets the matching `mysql8.0` family.

## [0.1.1](https://github.com/devotica-labs/terraform-aws-rds/compare/v0.1.0...v0.1.1) (2026-06-17)


### Bug Fixes

* **release:** replace dead CycloneDX action with anchore/sbom-action ([#6](https://github.com/devotica-labs/terraform-aws-rds/issues/6)) ([a5cc012](https://github.com/devotica-labs/terraform-aws-rds/commit/a5cc012cb254efbfeb445dcf0f1ad7fdf45f95be))

## 0.1.0 (2026-06-15)


### Features

* initial terraform-aws-rds module ([836756e](https://github.com/devotica-labs/terraform-aws-rds/commit/836756ec75b36cde5cda16ce77e613cfc09b1a99))


### Bug Fixes

* **tflint:** reference var.publicly_accessible in aws_db_instance ([6d04ed4](https://github.com/devotica-labs/terraform-aws-rds/commit/6d04ed4fa9b1ceb86e1d336b71a79a2a55024ff0))

## [Unreleased]

### Added
- Initial module scaffold.
- Single `aws_db_instance` with fintech-safe defaults: storage_encrypted
  forced true with required kms_key_arn, deletion_protection on, multi-AZ
  on, IAM database authentication on, Performance Insights on, backup
  retention floor 7 days, publicly_accessible refused at validation.
- Modern AWS-managed master password via `manage_master_user_password = true`
  (default). RDS provisions the secret in AWS Secrets Manager with automatic
  rotation, encrypted with the workload KMS key by default.
- Engine variable supports `postgres` (default 16.4), `mysql`, `mariadb`.
  Port defaults to the engine-appropriate value (5432 / 3306).
- Custom parameter group (`var.parameter_group_family` + `var.parameters`)
  is opt-in — module skips it when either input is absent and uses the
  AWS default group.
- Enhanced monitoring IAM role (`monitoring.rds.amazonaws.com` assume)
  created only when `monitoring_interval > 0`.
- Final-snapshot identifier carries a random suffix so back-to-back
  destroy/apply cycles don't collide on snapshot names.
- `examples/basic` (single Postgres on t4g.medium with module defaults)
  and `examples/complete` (prod-style: m7g.large, gp3 + IOPS,
  35-day backup retention, custom parameter group with `pg_stat_statements`,
  enhanced monitoring + CloudWatch log exports).
- `tests/unit.tftest.hcl` (15 assertions, mock_provider, plan-only),
  `tests/contract.tftest.hcl` (6 output-surface contracts), and
  `tests/integration.tftest.hcl` (apply + assert + destroy on workflow_dispatch).
