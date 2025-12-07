terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Remote state backend - recommended for production
  # backend "s3" {
  #   bucket         = "devsu-terraform-state"
  #   key            = "prod/terraform.tfstate"
  #   region         = "us-east-1"
  #   encrypt        = true
  #   dynamodb_table = "terraform-state-lock"
  # }
}

# Configure AWS Provider
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "devsu-demo-devops"
      Environment = "prod"
      ManagedBy   = "Terraform"
    }
  }
}

# VPC Module for Production Environment
module "vpc" {
  source = "../../modules/vpc"

  # Environment configuration
  environment = "prod"
  
  # VPC Configuration - CIDR exclusivo para prod
  # Prod: 10.2.0.0/16 (separado de dev: 10.0.0.0/16 e int: 10.1.0.0/16)
  # Separación completa de redes por ambiente para máxima seguridad y aislamiento
  vpc_cidr           = "10.2.0.0/16"
  availability_zones = var.availability_zones
  single_nat_gateway = false  # Multi-AZ NAT for maximum HA
  enable_flow_logs  = true

  # Tags
  tags = var.tags
}

# EKS Cluster Module for Production Environment
module "eks_cluster" {
  source = "../../modules/eks-cluster"

  # Environment configuration
  environment = "prod"
  aws_region  = var.aws_region

  # VPC Configuration - use outputs from VPC module
  vpc_id             = module.vpc.vpc_id
  vpc_cidr_block     = module.vpc.vpc_cidr_block
  private_subnet_ids = module.vpc.private_subnet_ids

  # EKS Configuration - production-sized cluster
  eks_cluster_version    = var.eks_cluster_version
  eks_node_instance_types = ["t3.large"]
  eks_node_min_size      = 3
  eks_node_desired_size  = 3
  eks_node_max_size      = 10  # Allow scaling for high load
  eks_node_disk_size     = 50
  # AMI Type: usa AL2023 por defecto (AL2 dejó de publicarse el 26/11/2025)
  # Para prod podría considerar Bottlerocket para mejor seguridad
  # Se puede cambiar con eks_node_ami_type

  # Features
  enable_cluster_autoscaler = true

  # Tags
  tags = var.tags
}
