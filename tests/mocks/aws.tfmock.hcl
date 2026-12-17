# Mock values for the aws provider in unit tests.
#
# aws_db_subnet_group, aws_security_group and aws_vpc_security_group_ingress_rule
# are not managed by this module (the caller supplies the subnet group and
# security groups); their mocks are kept so callers composing this module in
# wider tests can reuse the file.

mock_resource "aws_db_subnet_group" {
  defaults = { id = "mock-subnet-group", name = "mock-subnet-group" }
}
mock_resource "aws_db_parameter_group" {
  defaults = {
    id  = "mock-pg"
    arn = "arn:aws:rds:xx-example-1:111122223333:pg:mock-pg"
  }
}
mock_resource "aws_db_instance" {
  defaults = {
    id                    = "mock-db"
    arn                   = "arn:aws:rds:xx-example-1:111122223333:db:mock-db"
    address               = "mock-db.c1234567890.xx-example-1.rds.amazonaws.com"
    endpoint              = "mock-db.c1234567890.xx-example-1.rds.amazonaws.com:5432"
    hosted_zone_id        = "ZEXAMPLE0000000"
    resource_id           = "db-MOCKMOCKMOCKMOCK"
    status                = "available"
    engine_version_actual = "16.4"
  }
}
mock_resource "aws_security_group" {
  defaults = { id = "sg-0mock00000000000b" }
}
mock_resource "aws_vpc_security_group_ingress_rule" {
  defaults = { id = "sgr-0mock000000000003" }
}
mock_resource "aws_iam_role" {
  defaults = {
    id  = "mock-monitoring-role"
    arn = "arn:aws:iam::111122223333:role/mock-monitoring-role"
  }
}
mock_resource "aws_iam_role_policy_attachment" {
  defaults = { id = "mock-attachment" }
}
mock_data "aws_partition" {
  defaults = { partition = "aws" }
}
mock_data "aws_iam_policy_document" {
  defaults = {
    json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
  }
}
