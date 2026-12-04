# Chapter 19 = chapter 14 as code: VPC flow logs on the trainee's own node network interfaces only (never a subnet or
# the shared default VPC). Log group tw-mile-<trainee>-c19-flowlogs (retention 1 day), a role trusted by
# vpc-flow-logs.amazonaws.com from this account only, an inline policy that may write only to that log group, and one
# flow log per interface attached to a running node of tw-mile-<trainee>-c17.
# The interface list is read at plan time. The VPC CNI attaches more interfaces as pods start, so a later
# `terraform plan` shows flow logs to add: that is the chapter's first look at "the world moved, the plan shows it".
# The join is `scripts/tf/tf.sh join <marker>`: the chapter-14 probe + scripts/aws/flowlog-join.py on this log group.

locals {
  prefix  = "tw-mile-${var.trainee}-"
  cluster = "${local.prefix}c17"
  lg      = "${local.prefix}c19-flowlogs"
}

data "aws_caller_identity" "current" {}

data "aws_instances" "nodes" {
  filter {
    name   = "tag:eks:cluster-name"
    values = [local.cluster]
  }
  instance_state_names = ["running"]
}

data "aws_network_interfaces" "nodes" {
  filter {
    name   = "attachment.instance-id"
    values = length(data.aws_instances.nodes.ids) > 0 ? data.aws_instances.nodes.ids : ["none"]
  }
}

resource "aws_cloudwatch_log_group" "flow" {
  name              = local.lg
  retention_in_days = 1
}

data "aws_iam_policy_document" "trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["vpc-flow-logs.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.current.account_id]
    }
  }
}

data "aws_iam_policy_document" "write" {
  statement {
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams"]
    resources = [aws_cloudwatch_log_group.flow.arn, "${aws_cloudwatch_log_group.flow.arn}:*"]
  }
  statement {
    actions   = ["logs:DescribeLogGroups"]
    resources = ["*"]
  }
}

resource "aws_iam_role" "flow" {
  name               = "${local.lg}-role"
  description        = "course chapter 19, mile-week4"
  assume_role_policy = data.aws_iam_policy_document.trust.json

  lifecycle {
    precondition {
      condition     = length(data.aws_instances.nodes.ids) > 0
      error_message = "No running node of ${local.cluster}: apply chapter 17 first."
    }
  }
}

resource "aws_iam_role_policy" "write" {
  name   = "write-own-log-group"
  role   = aws_iam_role.flow.id
  policy = data.aws_iam_policy_document.write.json
}

resource "aws_flow_log" "node" {
  for_each                 = toset(data.aws_network_interfaces.nodes.ids)
  eni_id                   = each.key
  traffic_type             = "ALL"
  log_destination_type     = "cloud-watch-logs"
  log_destination          = aws_cloudwatch_log_group.flow.arn
  iam_role_arn             = aws_iam_role.flow.arn
  max_aggregation_interval = 60
  tags                     = { Name = local.lg }
}

output "log_group" {
  value = aws_cloudwatch_log_group.flow.name
}

output "names" {
  value = [aws_cloudwatch_log_group.flow.name, aws_iam_role.flow.name]
}

output "interfaces" {
  value = sort(data.aws_network_interfaces.nodes.ids)
}
