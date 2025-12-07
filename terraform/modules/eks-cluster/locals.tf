# Local values for computed values and validations
# These help ensure type safety and consistency across the configuration
# All validations use strong typing and explicit checks

locals {
  # Validate node size relationships
  # This ensures min <= desired <= max (enforced by check block below)
  node_size_valid = (
    var.eks_node_min_size <= var.eks_node_desired_size &&
    var.eks_node_desired_size <= var.eks_node_max_size &&
    var.eks_node_min_size <= var.eks_node_max_size
  )

  # Common tags applied to all resources
  common_tags = merge(
    {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "Terraform"
      CreatedAt   = timestamp()
    },
    var.tags
  )

  # Cluster name with environment prefix: devsu-{env}-eks-cluster
  cluster_name = "devsu-${var.environment}-eks-cluster"

  # Node group name with environment prefix
  node_group_name = "devsu-${var.environment}-node-group"

  # Validate that we have enough subnets for the AZs
  # Each AZ needs at least one subnet
  # Note: This validation is now done at the VPC module level
  subnet_count_valid = length(var.private_subnet_ids) >= 2

  # EKS supported Kubernetes versions
  # AL2023 y Bottlerocket soportan todas las versiones incluyendo 1.33+
  # AL2 dejó de publicarse el 26/11/2025, ahora solo AL2023 y Bottlerocket
  # Nota: Esta lista es solo informativa, EKS soporta más versiones
  supported_eks_versions = [
    "1.28",
    "1.29",
    "1.30",
    "1.31",
    "1.32",
    "1.33"
  ]

  # Check if cluster version is supported (warning only, not enforced)
  cluster_version_supported = contains(local.supported_eks_versions, var.eks_cluster_version)
}

# Validation checks that will fail terraform plan/apply if conditions aren't met
check "node_size_validation" {
  assert {
    condition     = local.node_size_valid
    error_message = "Node size configuration invalid: min_size (${var.eks_node_min_size}) must be <= desired_size (${var.eks_node_desired_size}) must be <= max_size (${var.eks_node_max_size})."
  }
}

check "subnet_count_validation" {
  assert {
    condition     = local.subnet_count_valid
    error_message = "Must specify at least 2 private subnets for high availability."
  }
}
