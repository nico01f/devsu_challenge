terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Remote state backend - uncomment for production/team use
  # backend "s3" {
  #   bucket         = "devsu-terraform-state"
  #   key            = "int/terraform.tfstate"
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
      Environment = "int"
      ManagedBy   = "terraform"
    }
  }
}

# VPC Module for Integration Environment
module "vpc" {
  source = "../../modules/vpc"

  # Environment configuration
  environment = "int"
  
  # VPC Configuration - CIDR exclusivo para int
  # Int: 10.1.0.0/16 (separado de dev: 10.0.0.0/16 y prod: 10.2.0.0/16)
  # Cada ambiente tiene su propia red para evitar conflictos y mejorar seguridad
  vpc_cidr           = "10.1.0.0/16"
  availability_zones = var.availability_zones
  single_nat_gateway = false  # Multi-AZ for HA
  enable_flow_logs  = true

  # Tags
  tags = var.tags
}

# EKS Cluster Module for Integration Environment
module "eks_cluster" {
  source = "../../modules/eks-cluster"

  # Environment configuration
  environment = "int"
  aws_region  = var.aws_region

  # VPC Configuration - use outputs from VPC module
  vpc_id             = module.vpc.vpc_id
  vpc_cidr_block     = module.vpc.vpc_cidr_block
  private_subnet_ids = module.vpc.private_subnet_ids

  # EKS Configuration - medium-sized cluster for integration
  eks_cluster_version    = var.eks_cluster_version
  eks_node_instance_types = ["t3.medium"]
  eks_node_min_size      = 2
  eks_node_desired_size  = 2
  eks_node_max_size      = 3
  eks_node_disk_size     = 30
  # AMI Type: usa AL2023 por defecto (AL2 dejó de publicarse el 26/11/2025)
  # Se puede cambiar con eks_node_ami_type si se necesita Bottlerocket o ARM

  # Features
  enable_cluster_autoscaler = true

  # Tags
  tags = var.tags
}
