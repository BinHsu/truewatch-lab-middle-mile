variable "trainee" {
  type        = string
  description = "Trainee name: lowercase letters and digits. Every name starts with tw-mile-<trainee>-."
  validation {
    condition     = can(regex("^[a-z0-9]+$", var.trainee))
    error_message = "trainee must be lowercase letters and digits."
  }
}

variable "chapter" {
  type        = number
  description = "Week-4 chapter whose cluster this is: 16 (empty cluster) or 17 (kept for chapters 17-20)."
  validation {
    condition     = contains([16, 17], var.chapter)
    error_message = "chapter must be 16 or 17 (chapters 18-20 reuse the chapter-17 cluster)."
  }
}

variable "tw_poc" {
  type        = string
  description = "Value of the tw-poc tag."
  default     = "mile-week4"
}

variable "k8s_version" {
  type        = string
  description = "EKS Kubernetes version (1.35: standard support until 2027-03-27)."
  default     = "1.35"
}

variable "node_type" {
  type        = string
  description = "Graviton (arm64) instance type: the vendor binaries are pinned for arm64."
  validation {
    condition     = can(regex("^[a-z][0-9]+g[a-z]*\\.", var.node_type))
    error_message = "node_type must be a Graviton (arm64) type such as t4g.small or t4g.medium."
  }
}

variable "node_count" {
  type        = number
  description = "Nodes in the one managed node group (min = max = desired)."
  validation {
    condition     = var.node_count >= 1 && var.node_count <= 2
    error_message = "node_count must be 1 or 2 (the smallest node group that runs the lab)."
  }
}

variable "ami_type" {
  type    = string
  default = "AL2023_ARM_64_STANDARD"
}

variable "exclude_zone_ids" {
  type        = list(string)
  description = "Zone ids EKS cannot use for the control plane."
  default     = ["use1-az3"]
}

variable "ebs_csi" {
  type        = bool
  description = "Chapter 17: EBS CSI role (Pod Identity) and the two add-ons."
  default     = false
}

variable "ecr_repos" {
  type        = list(string)
  description = "Chapter 17: one ECR repository <cluster>-<name> per lab image."
  default     = []
}
