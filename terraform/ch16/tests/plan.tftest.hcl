# Offline: mocked AWS provider, no credentials, no AWS call. Run: scripts/tf/test/selftest.py (or terraform test).
mock_provider "aws" {
  override_data {
    target = module.eks.data.aws_availability_zones.ok
    values = { names = ["us-east-1a", "us-east-1b", "us-east-1c", "us-east-1e"] }
  }
  override_data {
    target = module.eks.data.aws_ec2_instance_type_offerings.node
    values = { locations = ["us-east-1e", "us-east-1b", "us-east-1a"] }
  }
  override_data {
    target = module.eks.data.aws_subnets.public
    values = { ids = ["subnet-b", "subnet-a"] }
  }
  override_data {
    target = module.eks.data.aws_iam_policy_document.trust_eks
    values = { json = "{}" }
  }
  override_data {
    target = module.eks.data.aws_iam_policy_document.trust_ec2
    values = { json = "{}" }
  }
  override_data {
    target = module.eks.data.aws_iam_policy_document.trust_pods
    values = { json = "{}" }
  }
}

variables {
  trainee = "t01"
}

run "empty_cluster" {
  command = plan

  assert {
    condition     = module.eks.cluster_name == "tw-mile-t01-c16"
    error_message = "cluster must be tw-mile-t01-c16"
  }
  assert {
    condition     = length(module.eks.names) == 5 && alltrue([for n in module.eks.names : startswith(n, "tw-mile-t01-c16")])
    error_message = "every name must start with tw-mile-t01-c16 (roles x2, launch template, cluster, node group)"
  }
  assert {
    condition     = module.eks.tags == { Owner = "t01", Purpose = "truewatch-lab-middle-mile", "tw-poc" = "mile-week4" }
    error_message = "tags must be Owner/Purpose/tw-poc=mile-week4"
  }
  assert {
    condition     = module.eks.subnet_ids == tolist(["subnet-a", "subnet-b"])
    error_message = "two default public subnets, sorted"
  }
  assert {
    condition     = module.eks.zones == tolist(["us-east-1a", "us-east-1b"])
    error_message = "zones: offered and available, first two by name (1c lacks the type)"
  }
}

run "refuses_bad_trainee" {
  command = plan
  variables { trainee = "T-01" }
  expect_failures = [var.trainee]
}
