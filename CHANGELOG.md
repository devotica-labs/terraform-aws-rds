# Changelog

All notable changes to this module are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the module
follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

Releases are cut automatically by `release-please` on merge to `main`,
driven by Conventional Commit prefixes (`feat:` → minor, `fix:`/`docs:`/`chore:` → patch,
`feat!:` or `BREAKING CHANGE:` footer → major).

## [0.2.0](https://github.com/devotica-labs/terraform-aws-rds/compare/v0.1.1...v0.2.0) (2026-12-17)


### ⚠ BREAKING CHANGES

* callers that set create_parameter_group = false must also set parameter_group_name to an existing parameter group that enforces TLS; plan now fails instead of warning. tags must include Environment set to "dev", "stage" or "prod" ("production" becomes "prod", "example" becomes "dev"); a missing Environment tag fails plan.

### Features

* enforce TLS parameter group and Environment tag; accept KMS ARNs in any partition ([b5a7b20](https://github.com/devotica-labs/terraform-aws-rds/commit/b5a7b20f1e060d1d407855f612bfd9f889034f56))
* **rds:** enterprise-grade security hardening v1.1.0 ([171051b](https://github.com/devotica-labs/terraform-aws-rds/commit/171051bea82df8ca315e0b5acda88ac008e0121a))


### Bug Fixes

* copy tags to snapshots on replicas like the primary ([f4512ea](https://github.com/devotica-labs/terraform-aws-rds/commit/f4512ea9c8dd127868baabbda1066cfa742fe72d))
* make the RDS policy correct on real plan JSON; add the Environment rule ([8b573c4](https://github.com/devotica-labs/terraform-aws-rds/commit/8b573c4f40b91a59e0eb49ec83e39aa7c5c5bb54))


### Miscellaneous Chores

* release as 0.2.0 ([6c175f7](https://github.com/devotica-labs/terraform-aws-rds/commit/6c175f79d7204c0b1ab0dc8ec2bb0bdd7dab5c72))
* release as 0.2.0 ([e70cf55](https://github.com/devotica-labs/terraform-aws-rds/commit/e70cf55ed1ec71c1f10f680f0c277eec316a2b4d))
* release as 0.2.0 ([61d9464](https://github.com/devotica-labs/terraform-aws-rds/commit/61d946407780439195bce1c64ee3cac2901cce30))
* set release version ([007ae9a](https://github.com/devotica-labs/terraform-aws-rds/commit/007ae9ad8033acb29efc9989ff01a770ddc0f0c7))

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
