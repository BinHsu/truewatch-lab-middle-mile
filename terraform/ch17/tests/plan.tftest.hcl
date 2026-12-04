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

run "cluster_for_chapters_17_to_20" {
  command = plan

  assert {
    condition     = module.eks.cluster_name == "tw-mile-t01-c17"
    error_message = "cluster must be tw-mile-t01-c17"
  }
  assert {
    condition     = length(module.eks.names) == 10 && alltrue([for n in module.eks.names : startswith(n, "tw-mile-t01-c17-") || n == "tw-mile-t01-c17"])
    error_message = "roles x3, launch template, cluster, node group, ECR x4: every name starts with tw-mile-t01-c17"
  }
  assert {
    condition     = toset(keys(module.eks.ecr_repository_urls)) == toset(["flowports", "nfs", "probe", "app-java"])
    error_message = "four ECR repositories"
  }
  assert {
    condition     = module.eks.node_group.instance_types == tolist(["t4g.medium"]) && module.eks.node_group.scaling_config[0].desired_size == 2 && module.eks.node_group.ami_type == "AL2023_ARM_64_STANDARD"
    error_message = "2 x t4g.medium arm64"
  }
  assert {
    condition     = module.eks.ebs_csi_binding == { addon = "aws-ebs-csi-driver", service_account = "ebs-csi-controller-sa", role = "tw-mile-t01-c17-ebs-csi-role", policy = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy" }
    error_message = "EBS CSI add-on bound to ebs-csi-controller-sa through Pod Identity"
  }
}

# the module as the root, so its precondition can be expected; two zones offer the type but only one default subnet
run "refuses_one_subnet" {
  command = plan
  module {
    source = "../modules/eks-lab"
  }
  variables {
    chapter    = 17
    node_type  = "t4g.medium"
    node_count = 2
  }
  override_data {
    target = data.aws_availability_zones.ok
    values = { names = ["us-east-1a", "us-east-1b"] }
  }
  override_data {
    target = data.aws_ec2_instance_type_offerings.node
    values = { locations = ["us-east-1a", "us-east-1b"] }
  }
  override_data {
    target = data.aws_subnets.public
    values = { ids = ["subnet-a"] }
  }
  override_data {
    target = data.aws_iam_policy_document.trust_eks
    values = { json = "{}" }
  }
  override_data {
    target = data.aws_iam_policy_document.trust_ec2
    values = { json = "{}" }
  }
  expect_failures = [aws_eks_cluster.this]
}
