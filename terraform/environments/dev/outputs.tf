output "vpc_id" {
  description = "ID of the VPC"
  value       = module.vpc.vpc_id
}

output "vpc_cidr_block" {
  description = "CIDR block of the VPC"
  value       = module.vpc.vpc_cidr_block
}

output "eks_cluster_name" {
  description = "Name of the EKS cluster"
  value       = module.eks_cluster.eks_cluster_name
}

output "eks_cluster_endpoint" {
  description = "Endpoint for EKS control plane"
  value       = module.eks_cluster.eks_cluster_endpoint
}

output "configure_kubectl" {
  description = "Command to configure kubectl for the EKS cluster"
  value       = module.eks_cluster.configure_kubectl
}

output "app_pod_iam_role_arn" {
  description = "ARN of the IAM role for application pods (IRSA)"
  value       = module.eks_cluster.app_pod_iam_role_arn
}
