# VPC Module
# Using the official AWS VPC module - saves a lot of boilerplate
# This module creates a VPC with public and private subnets, NAT gateways, and flow logs

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

locals {
  # Common tags applied to all resources
  common_tags = merge(
    {
      Project     = "devsu-demo-devops"
      Environment = var.environment
      ManagedBy   = "Terraform"
      CreatedAt   = timestamp()
    },
    var.tags
  )
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.0"

  name = "devsu-${var.environment}-vpc"
  cidr = var.vpc_cidr  # Cada ambiente usa su propio CIDR (dev: 10.0.0.0/16, int: 10.1.0.0/16, prod: 10.2.0.0/16)

  azs             = var.availability_zones
  # Dividir subnets entre AZs para alta disponibilidad
  # Los subnets privados y públicos se crean dentro del CIDR del ambiente
  private_subnets = [for i, az in var.availability_zones : cidrsubnet(var.vpc_cidr, 8, i)]
  public_subnets  = [for i, az in var.availability_zones : cidrsubnet(var.vpc_cidr, 8, i + 10)]

  enable_nat_gateway   = true
  single_nat_gateway   = var.single_nat_gateway  # One NAT per AZ for better HA (costs more but worth it)
  enable_dns_hostnames = true
  enable_dns_support   = true

  # Enable flow logs for security monitoring
  enable_flow_log                      = var.enable_flow_logs
  create_flow_log_cloudwatch_log_group = var.enable_flow_logs
  create_flow_log_cloudwatch_iam_role  = var.enable_flow_logs
  flow_log_max_aggregation_interval    = 60

  public_subnet_tags = {
    "kubernetes.io/role/elb" = "1"
  }

  private_subnet_tags = {
    "kubernetes.io/role/internal-elb" = "1"
  }

  tags = merge(
    local.common_tags,
    {
      "Name" = "devsu-${var.environment}-vpc"
    }
  )
}

# Security Group for EKS Cluster
resource "aws_security_group" "eks_cluster_sg" {
  name        = "devsu-${var.environment}-eks-cluster-sg"
  description = "Security group for EKS cluster"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description = "HTTPS from VPC"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [module.vpc.vpc_cidr_block]
  }

  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(
    local.common_tags,
    {
      "Name" = "devsu-${var.environment}-eks-cluster-sg"
    }
  )
}
