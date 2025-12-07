terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Remote state backend - uncomment for production/team use
  # Using S3 + DynamoDB for state locking prevents conflicts when multiple people run terraform
  # backend "s3" {
  #   bucket         = "devsu-terraform-state"
  #   key            = "dev/terraform.tfstate"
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
      Environment = "dev"
      ManagedBy   = "terraform"
    }
  }
}

# VPC Module for Development Environment
module "vpc" {
  source = "../../modules/vpc"

  # Environment configuration
  environment = "dev"
  
  # VPC Configuration - CIDR exclusivo para dev
  # Dev: 10.0.0.0/16 (no se solapa con int ni prod)
  # Esto asegura que cada ambiente tenga su propia red completamente separada
  vpc_cidr          = "10.0.0.0/16"
  availability_zones = var.availability_zones
  single_nat_gateway = true  # Cost optimization for dev
  enable_flow_logs  = true

  # Tags
  tags = var.tags
}

# EKS Cluster Module for Development Environment
module "eks_cluster" {
  source = "../../modules/eks-cluster"

  # Environment configuration
  environment = "dev"
  aws_region  = var.aws_region

  # VPC Configuration - use outputs from VPC module
  vpc_id             = module.vpc.vpc_id
  vpc_cidr_block     = module.vpc.vpc_cidr_block
  private_subnet_ids = module.vpc.private_subnet_ids

  # EKS Configuration - smaller cluster for dev
  eks_cluster_version    = var.eks_cluster_version
  eks_node_instance_types = ["t3.small"]  # Smaller instances for dev
  eks_node_min_size      = 1
  eks_node_desired_size  = 1
  eks_node_max_size      = 2
  eks_node_disk_size     = 20
  # AMI Type: usa AL2023 por defecto (AL2 dejó de publicarse el 26/11/2025)
  # Se puede cambiar con eks_node_ami_type si se necesita Bottlerocket o ARM

  # Features
  enable_cluster_autoscaler = false  # Disable autoscaler in dev to save costs

  # Tags
  tags = var.tags
}
