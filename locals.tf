locals {
  # Module tags are merged last so var.tags cannot override them.
  common_tags = merge(
    var.tags,
    {
      ManagedBy = "devotica-terraform"
      Module    = "terraform-aws-rds"
    }
  )

  # Engine-aware defaults for ports the caller didn't override.
  default_port = (
    var.engine == "postgres" ? 5432 :
    var.engine == "mysql" ? 3306 :
    var.engine == "mariadb" ? 3306 :
    3306
  )
  effective_port = var.port != 0 ? var.port : local.default_port

  # KMS key reuse — the master-secret and PI keys default to the workload key.
  effective_master_secret_kms_key_arn   = var.master_user_secret_kms_key_arn != "" ? var.master_user_secret_kms_key_arn : var.kms_key_arn
  effective_performance_insights_kms_id = var.performance_insights_kms_key_arn != "" ? var.performance_insights_kms_key_arn : var.kms_key_arn

  # Parameter group family: caller-supplied, or derived from engine +
  # engine_version (postgres16, postgres9.6, mysql8.0, mariadb10.11).
  engine_version_parts = split(".", var.engine_version)
  derived_parameter_group_family = (
    var.engine == "postgres" && try(tonumber(local.engine_version_parts[0]) >= 10, false)
    ? "postgres${local.engine_version_parts[0]}"
    : "${var.engine}${local.engine_version_parts[0]}.${try(local.engine_version_parts[1], "0")}"
  )
  effective_parameter_group_family = var.parameter_group_family != "" ? var.parameter_group_family : local.derived_parameter_group_family

  # TLS enforcement parameter. rds.force_ssl exists only in the PostgreSQL
  # (and SQL Server) families; MySQL and MariaDB enforce TLS with
  # require_secure_transport, and AWS rejects rds.force_ssl in those families.
  tls_parameter = (
    var.engine == "postgres"
    ? { name = "rds.force_ssl", value = "1" }
    : { name = "require_secure_transport", value = "1" }
  )

  # Caller parameters (legacy var.parameters + var.extra_parameters). The TLS
  # parameter is owned by the module, so any caller entry for it is dropped
  # here (a precondition on the parameter group refuses values other than 1).
  caller_parameters     = concat(var.parameters, var.extra_parameters)
  additional_parameters = [for p in local.caller_parameters : p if p.name != local.tls_parameter.name]

  # Parameter group attached to the primary and every replica. The validation on
  # var.parameter_group_name refuses the AWS default group (no TLS enforcement).
  effective_parameter_group_name = var.create_parameter_group ? aws_db_parameter_group.this[0].name : var.parameter_group_name

  # Enhanced monitoring requires an IAM role with the AWS-managed
  # AmazonRDSEnhancedMonitoringRole policy. Only create when on.
  enhanced_monitoring_on = var.monitoring_interval > 0

  # When destroying, identify the final snapshot so a re-create can find it.
  final_snapshot_identifier = "${var.final_snapshot_identifier_prefix}-${var.identifier}-${random_id.final_snapshot_suffix.hex}"
}
