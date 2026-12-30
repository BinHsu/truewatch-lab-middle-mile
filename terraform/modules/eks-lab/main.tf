# Week 4: the chapter-11/12 AWS layer of scripts/aws/eks-updown.sh, as Terraform. Same pieces, same names (with the
# week-4 chapter number), same tags: IAM roles for the cluster and the nodes, a launch template (20 GiB gp3 root, IMDSv2,
# tags copied onto the instance, its volume and its interface), the EKS cluster in the account's DEFAULT VPC public
# subnets (no VPC, NAT gateway, Elastic IP or load balancer is created), one managed node group of arm64 (Graviton)
# nodes; with ebs_csi = true also the EBS CSI role handed over through EKS Pod Identity, the two add-ons, and one ECR
# repository per image. EKS itself still adds the cluster security group, its ENIs, the Auto Scaling group and the
# instance profile, and removes them when the cluster and node group go: Terraform does not know about them, which is
# why scripts/aws/verify-empty.sh is still run after `terraform destroy`.

locals {
  prefix  = "tw-mile-${var.trainee}-"
  cluster = "${local.prefix}c${var.chapter}"
  tags = {
    Owner    = var.trainee
    Purpose  = "truewatch-lab-middle-mile"
    "tw-poc" = var.tw_poc
  }

  # zones that offer the node type, minus the excluded zone ids (use1-az3 cannot host EKS); first two by name
  offered    = toset(data.aws_ec2_instance_type_offerings.node.locations)
  candidates = sort([for z in data.aws_availability_zones.ok.names : z if contains(local.offered, z)])
  zones      = slice(local.candidates, 0, min(2, length(local.candidates)))
  subnets    = sort(data.aws_subnets.public.ids)
}

data "aws_vpc" "default" {
  default = true
}

data "aws_availability_zones" "ok" {
  state            = "available"
  exclude_zone_ids = var.exclude_zone_ids
}

data "aws_ec2_instance_type_offerings" "node" {
  location_type = "availability-zone"
  filter {
    name   = "instance-type"
    values = [var.node_type]
  }
}

# the default subnet of each chosen zone; default subnets give a public IPv4 on launch
data "aws_subnets" "public" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
  filter {
    name   = "default-for-az"
    values = ["true"]
  }
  filter {
    name   = "map-public-ip-on-launch"
    values = ["true"]
  }
  filter {
    name   = "availability-zone"
    values = local.zones
  }
}

# ---- IAM roles (aws managed policies only, as in week 3)
data "aws_iam_policy_document" "trust_eks" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["eks.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "trust_ec2" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "trust_pods" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]
    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "cluster" {
  name               = "${local.cluster}-cluster-role"
  description        = "course chapter ${var.chapter}, ${var.tw_poc}"
  assume_role_policy = data.aws_iam_policy_document.trust_eks.json
  tags               = local.tags
}

resource "aws_iam_role_policy_attachment" "cluster" {
  role       = aws_iam_role.cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

resource "aws_iam_role" "node" {
  name               = "${local.cluster}-node-role"
  description        = "course chapter ${var.chapter}, ${var.tw_poc}"
  assume_role_policy = data.aws_iam_policy_document.trust_ec2.json
  tags               = local.tags
}

resource "aws_iam_role_policy_attachment" "node" {
  for_each   = toset(["AmazonEKSWorkerNodePolicy", "AmazonEKS_CNI_Policy", "AmazonEC2ContainerRegistryReadOnly"])
  role       = aws_iam_role.node.name
  policy_arn = "arn:aws:iam::aws:policy/${each.key}"
}

resource "aws_iam_role" "ebs_csi" {
  count              = var.ebs_csi ? 1 : 0
  name               = "${local.cluster}-ebs-csi-role"
  description        = "course chapter ${var.chapter}, ${var.tw_poc}"
  assume_role_policy = data.aws_iam_policy_document.trust_pods.json
  tags               = local.tags
}

resource "aws_iam_role_policy_attachment" "ebs_csi" {
  count      = var.ebs_csi ? 1 : 0
  role       = aws_iam_role.ebs_csi[0].name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
}

# ---- launch template: root volume, IMDSv2, tags onto what the node group launches (default_tags do not reach them)
resource "aws_launch_template" "node" {
  name = "${local.cluster}-lt"
  tags = local.tags

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size           = 20
      volume_type           = "gp3"
      delete_on_termination = true
    }
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  dynamic "tag_specifications" {
    for_each = toset(["instance", "volume", "network-interface"])
    content {
      resource_type = tag_specifications.key
      tags          = merge(local.tags, { Name = "${local.cluster}-node" })
    }
  }
}

# ---- the cluster and its node group
resource "aws_eks_cluster" "this" {
  name     = local.cluster
  version  = var.k8s_version
  role_arn = aws_iam_role.cluster.arn
  tags     = local.tags

  vpc_config {
    subnet_ids              = local.subnets
    endpoint_public_access  = true
    endpoint_private_access = false
  }

  # the identity that runs terraform apply gets cluster-admin through an access entry; no aws-auth ConfigMap
  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = true
  }

  upgrade_policy {
    support_type = "STANDARD"
  }

  lifecycle {
    precondition {
      condition     = length(local.subnets) == 2
      error_message = "Need 2 default public subnets in zones offering ${var.node_type} (excluding ${join(",", var.exclude_zone_ids)}); this chapter does not create a VPC."
    }
  }

  depends_on = [aws_iam_role_policy_attachment.cluster]
}

resource "aws_eks_node_group" "ng1" {
  cluster_name    = aws_eks_cluster.this.name
  node_group_name = "${local.cluster}-ng1"
  node_role_arn   = aws_iam_role.node.arn
  subnet_ids      = local.subnets
  instance_types  = [var.node_type]
  ami_type        = var.ami_type
  capacity_type   = "ON_DEMAND"
  tags            = local.tags

  scaling_config {
    min_size     = var.node_count
    max_size     = var.node_count
    desired_size = var.node_count
  }

  launch_template {
    id      = aws_launch_template.node.id
    version = aws_launch_template.node.latest_version
  }

  depends_on = [aws_iam_role_policy_attachment.node]
}

# ---- chapter 17: EBS CSI driver through EKS Pod Identity (no OIDC provider), after the nodes run
resource "aws_eks_addon" "pod_identity_agent" {
  count        = var.ebs_csi ? 1 : 0
  cluster_name = aws_eks_cluster.this.name
  addon_name   = "eks-pod-identity-agent"
  tags         = local.tags
  depends_on   = [aws_eks_node_group.ng1]
}

resource "aws_eks_addon" "ebs_csi" {
  count        = var.ebs_csi ? 1 : 0
  cluster_name = aws_eks_cluster.this.name
  addon_name   = "aws-ebs-csi-driver"
  tags         = local.tags

  pod_identity_association {
    role_arn        = aws_iam_role.ebs_csi[0].arn
    service_account = "ebs-csi-controller-sa"
  }

  depends_on = [aws_eks_addon.pod_identity_agent, aws_iam_role_policy_attachment.ebs_csi]
}

# ---- ECR: one repository per lab image; force_delete = the week-3 `delete-repository --force` (images go too)
resource "aws_ecr_repository" "lab" {
  for_each             = toset(var.ecr_repos)
  name                 = "${local.cluster}-${each.key}"
  image_tag_mutability = "MUTABLE"
  force_delete         = true
  tags                 = local.tags

  image_scanning_configuration {
    scan_on_push = false
  }
}
