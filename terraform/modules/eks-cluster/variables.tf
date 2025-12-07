variable "aws_region" {
  description = "AWS region for resources"
  type        = string

  validation {
    condition = can(regex("^[a-z][a-z0-9-]+$", var.aws_region))
    error_message = "AWS region must be a valid region identifier (e.g., us-east-1, eu-west-1)."
  }
}

variable "environment" {
  description = "Environment name (dev, int, prod)"
  type        = string

  validation {
    condition     = contains(["dev", "int", "prod"], var.environment)
    error_message = "Environment must be one of: dev, int, prod."
  }
}

variable "project_name" {
  description = "Project name for resource naming"
  type        = string
  default     = "devsu-app"

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.project_name)) && length(var.project_name) >= 3 && length(var.project_name) <= 32
    error_message = "Project name must be 3-32 characters, lowercase alphanumeric and hyphens only."
  }
}

# VPC Variables
# VPC Configuration - VPC is created separately using the vpc module
variable "vpc_id" {
  description = "ID of the VPC where EKS cluster will be deployed"
  type        = string

  validation {
    condition     = can(regex("^vpc-", var.vpc_id))
    error_message = "VPC ID must be a valid AWS VPC ID (starting with 'vpc-')."
  }
}

variable "vpc_cidr_block" {
  description = "CIDR block of the VPC (used for security group rules)"
  type        = string

  validation {
    condition     = can(cidrhost(var.vpc_cidr_block, 0))
    error_message = "VPC CIDR block must be a valid CIDR block (e.g., 10.0.0.0/16)."
  }
}

variable "private_subnet_ids" {
  description = "List of private subnet IDs for EKS cluster"
  type        = list(string)

  validation {
    condition     = length(var.private_subnet_ids) >= 2
    error_message = "Must specify at least 2 private subnets for high availability."
  }

  validation {
    condition = alltrue([
      for subnet_id in var.private_subnet_ids : can(regex("^subnet-", subnet_id))
    ])
    error_message = "All subnet IDs must be valid AWS subnet IDs (starting with 'subnet-')."
  }
}

# Note: EKS module creates its own security group automatically
# The security group created by VPC module can be used for other resources if needed

# EKS Variables
variable "eks_cluster_version" {
  description = "Kubernetes version for EKS cluster. AL2023 y Bottlerocket soportan 1.33+ (AL2 ya no está disponible desde 26/11/2025)"
  type        = string
  default     = "1.28"

  validation {
    condition     = can(regex("^1\\.([2][0-9]|[3][0-9])$", var.eks_cluster_version))
    error_message = "EKS cluster version must be a valid Kubernetes version (1.20-1.39)."
  }
}

variable "eks_node_instance_types" {
  description = "EC2 instance types for EKS node groups"
  type        = list(string)
  default     = ["t3.medium"]

  validation {
    condition     = length(var.eks_node_instance_types) > 0 && length(var.eks_node_instance_types) <= 20
    error_message = "Must specify at least 1 and at most 20 instance types."
  }

  validation {
    condition = alltrue([
      for it in var.eks_node_instance_types : can(regex("^[a-z][0-9]+\\.[a-z0-9]+$", it))
    ])
    error_message = "All instance types must be valid EC2 instance type format (e.g., t3.medium, m5.large)."
  }
}

variable "eks_node_desired_size" {
  description = "Desired number of nodes in EKS node group"
  type        = number
  default     = 2

  validation {
    condition     = var.eks_node_desired_size >= 0 && var.eks_node_desired_size <= 100
    error_message = "Desired node size must be between 0 and 100."
  }
}

variable "eks_node_min_size" {
  description = "Minimum number of nodes in EKS node group"
  type        = number
  default     = 1

  validation {
    condition     = var.eks_node_min_size >= 0 && var.eks_node_min_size <= 100
    error_message = "Minimum node size must be between 0 and 100."
  }
}

variable "eks_node_max_size" {
  description = "Maximum number of nodes in EKS node group"
  type        = number
  default     = 4

  validation {
    condition     = var.eks_node_max_size >= 1 && var.eks_node_max_size <= 100
    error_message = "Maximum node size must be between 1 and 100."
  }
}

variable "eks_node_disk_size" {
  description = "Disk size in GB for EKS nodes"
  type        = number
  default     = 20

  validation {
    condition     = var.eks_node_disk_size >= 20 && var.eks_node_disk_size <= 16384
    error_message = "Disk size must be between 20 GB and 16384 GB (16 TB)."
  }
}

variable "eks_node_ami_type" {
  description = "AMI type for EKS node groups. AL2 dejó de publicarse el 26/11/2025. Usar AL2023 o Bottlerocket."
  type        = string
  default     = "AL2023_x86_64_STANDARD"
  
  # Opciones válidas:
  # - AL2023_x86_64_STANDARD: Amazon Linux 2023 para x86_64 (recomendado)
  # - AL2023_ARM_64_STANDARD: Amazon Linux 2023 para ARM64 (Graviton)
  # - BOTTLEROCKET_x86_64: Bottlerocket para x86_64
  # - BOTTLEROCKET_ARM_64: Bottlerocket para ARM64
  
  validation {
    condition = contains([
      "AL2023_x86_64_STANDARD",
      "AL2023_ARM_64_STANDARD", 
      "BOTTLEROCKET_x86_64",
      "BOTTLEROCKET_ARM_64"
    ], var.eks_node_ami_type)
    error_message = "AMI type must be one of: AL2023_x86_64_STANDARD, AL2023_ARM_64_STANDARD, BOTTLEROCKET_x86_64, or BOTTLEROCKET_ARM_64. AL2 ya no está disponible."
  }
}

variable "enable_cluster_autoscaler" {
  description = "Enable cluster autoscaler"
  type        = bool
  default     = true
}

variable "enable_ebs_csi_driver" {
  description = "Enable EBS CSI driver addon. Si está deshabilitado, no se instalará el addon (útil si falla por timeout)"
  type        = bool
  default     = true
}

# Tags
variable "tags" {
  description = "Additional tags for resources"
  type        = map(string)
  default     = {}

  validation {
    condition = alltrue([
      for key, value in var.tags : length(key) <= 128 && length(value) <= 256
    ])
    error_message = "Tag keys must be <= 128 characters and tag values must be <= 256 characters."
  }

  validation {
    condition = alltrue([
      for key in keys(var.tags) : can(regex("^[a-zA-Z0-9_.:/=+-@]+$", key))
    ])
    error_message = "Tag keys can only contain alphanumeric characters, spaces, and these characters: _.:/=+-@"
  }
}
