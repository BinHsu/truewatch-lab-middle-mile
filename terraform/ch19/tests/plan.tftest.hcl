# Offline: mocked AWS provider, no credentials, no AWS call.
mock_provider "aws" {
  override_data {
    target = data.aws_caller_identity.current
    values = { account_id = "111122223333" }
  }
  override_data {
    target = data.aws_instances.nodes
    values = { ids = ["i-n1", "i-n2"] }
  }
  override_data {
    target = data.aws_network_interfaces.nodes
    values = { ids = ["eni-3", "eni-1", "eni-2"] }
  }
  override_data {
    target = data.aws_iam_policy_document.trust
    values = { json = "{}" }
  }
  override_data {
    target = data.aws_iam_policy_document.write
    values = { json = "{}" }
  }
}

variables {
  trainee = "t01"
}

run "flow_logs_on_node_interfaces" {
  command = plan

  assert {
    condition     = toset(keys(aws_flow_log.node)) == toset(["eni-1", "eni-2", "eni-3"])
    error_message = "one flow log per node interface, nothing else"
  }
  assert {
    condition     = alltrue([for f in aws_flow_log.node : f.traffic_type == "ALL" && f.max_aggregation_interval == 60 && f.log_destination_type == "cloud-watch-logs" && f.vpc_id == null && f.subnet_id == null])
    error_message = "ALL traffic, 60 s, into CloudWatch Logs, on interfaces only (never a VPC or subnet)"
  }
  assert {
    condition     = output.names == ["tw-mile-t01-c19-flowlogs", "tw-mile-t01-c19-flowlogs-role"] && aws_cloudwatch_log_group.flow.retention_in_days == 1
    error_message = "log group tw-mile-t01-c19-flowlogs (1 day) and its role"
  }
  assert {
    condition     = jsonencode(flatten([for f in data.aws_instances.nodes.filter : tolist(f.values) if f.name == "tag:eks:cluster-name"])) == jsonencode(["tw-mile-t01-c17"])
    error_message = "nodes found by the cluster tag of tw-mile-t01-c17"
  }
}

run "refuses_without_nodes" {
  command = plan
  override_data {
    target = data.aws_instances.nodes
    values = { ids = [] }
  }
  override_data {
    target = data.aws_network_interfaces.nodes
    values = { ids = [] }
  }
  expect_failures = [aws_iam_role.flow]
}
