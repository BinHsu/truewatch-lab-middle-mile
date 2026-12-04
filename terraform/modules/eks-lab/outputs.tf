output "cluster_name" {
  value = aws_eks_cluster.this.name
}

output "subnet_ids" {
  value = local.subnets
}

output "ecr_repository_urls" {
  value = { for k, r in aws_ecr_repository.lab : k => r.repository_url }
}

# every name this module gives, for the prefix check in the chapter tests
output "names" {
  value = concat(
    [aws_iam_role.cluster.name, aws_iam_role.node.name, aws_launch_template.node.name, aws_eks_cluster.this.name,
    aws_eks_node_group.ng1.node_group_name],
    [for r in aws_iam_role.ebs_csi : r.name],
    [for r in aws_ecr_repository.lab : r.name],
  )
}

output "tags" {
  value = local.tags
}

output "zones" {
  value = local.zones
}

# for the chapter tests (plan-time attributes only)
output "node_group" {
  value = aws_eks_node_group.ng1
}

output "ebs_csi_binding" {
  value = var.ebs_csi ? {
    addon           = aws_eks_addon.ebs_csi[0].addon_name
    service_account = one(aws_eks_addon.ebs_csi[0].pod_identity_association[*].service_account)
    role            = aws_iam_role.ebs_csi[0].name
    policy          = aws_iam_role_policy_attachment.ebs_csi[0].policy_arn
  } : null
}
