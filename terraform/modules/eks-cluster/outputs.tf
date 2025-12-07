# VPC outputs are now provided by the separate VPC module
# These outputs are kept for backward compatibility but reference the input variables
output "vpc_id" {
  description = "ID of the VPC"
  value       = var.vpc_id
}

output "vpc_cidr_block" {
  description = "CIDR block of the VPC"
  value       = var.vpc_cidr_block
}

output "private_subnet_ids" {
  description = "IDs of private subnets"
  value       = var.private_subnet_ids
}

output "public_subnet_ids" {
  description = "IDs of public subnets (not used by EKS, but kept for reference)"
  value       = []  # Public subnets are managed by VPC module
}

output "eks_cluster_name" {
  description = "Name of the EKS cluster"
  value       = module.eks.cluster_name
}

output "eks_cluster_endpoint" {
  description = "Endpoint for EKS control plane"
  value       = module.eks.cluster_endpoint
}

output "eks_cluster_version" {
  description = "Kubernetes version of the EKS cluster"
  value       = module.eks.cluster_version
}

output "eks_cluster_security_group_id" {
  description = "Security group ID attached to the EKS cluster"
  value       = module.eks.cluster_security_group_id
}

output "eks_node_security_group_id" {
  description = "Security group ID attached to the EKS node group"
  value       = module.eks.node_security_group_id
}

output "eks_oidc_provider_arn" {
  description = "ARN of the EKS OIDC provider"
  value       = module.eks.oidc_provider_arn
}

output "configure_kubectl" {
  description = "Command to configure kubectl for the EKS cluster"
  value       = "aws eks update-kubeconfig --name ${module.eks.cluster_name} --region ${var.aws_region}"
}

output "app_pod_iam_role_arn" {
  description = "ARN of the IAM role for application pods (IRSA)"
  value       = aws_iam_role.app_pod_role.arn
}
