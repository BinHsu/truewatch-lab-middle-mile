# Chapter 17 = chapter 12 as code: cluster tw-mile-<trainee>-c17 with 2 x t4g.medium, the EBS CSI driver through Pod
# Identity and four ECR repositories. Kept for chapters 17-20; destroyed at the end of chapter 20 (after chapters 19
# and 18 are destroyed and the in-cluster stack is gone, which scripts/tf/tf.sh enforces).
module "eks" {
  source     = "../modules/eks-lab"
  trainee    = var.trainee
  chapter    = 17
  node_type  = "t4g.medium"
  node_count = 2
  ebs_csi    = true
  ecr_repos  = ["flowports", "nfs", "probe", "app-java"]
}

output "cluster_name" {
  value = module.eks.cluster_name
}

output "names" {
  value = module.eks.names
}

output "ecr_repository_urls" {
  value = module.eks.ecr_repository_urls
}
