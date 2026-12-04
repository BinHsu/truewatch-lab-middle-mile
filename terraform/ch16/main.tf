# Chapter 16 = chapter 11 as code: an empty EKS cluster tw-mile-<trainee>-c16 with one t4g.small node, then
# `terraform destroy` and scripts/aws/verify-empty.sh. Run through scripts/tf/tf.sh (state, kubeconfig, timings).
module "eks" {
  source     = "../modules/eks-lab"
  trainee    = var.trainee
  chapter    = 16
  node_type  = "t4g.small"
  node_count = 1
}

output "cluster_name" {
  value = module.eks.cluster_name
}

output "names" {
  value = module.eks.names
}
