variable "environment" {
  description = "Environment name (dev, int, prod)"
  type        = string

  validation {
    condition     = contains(["dev", "int", "prod"], var.environment)
    error_message = "Environment must be one of: dev, int, prod."
  }
}

variable "vpc_cidr" {
  description = "CIDR block for VPC - cada ambiente debe tener un CIDR único y no solapado"
  type        = string
  default     = "10.0.0.0/16"
  # CIDRs recomendados por ambiente:
  # - dev:  10.0.0.0/16
  # - int:  10.1.0.0/16
  # - prod: 10.2.0.0/16
  # Esto asegura que cada ambiente tenga su propia red completamente separada

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "VPC CIDR must be a valid CIDR block (e.g., 10.0.0.0/16)."
  }
}

variable "availability_zones" {
  description = "List of availability zones"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]

  validation {
    condition     = length(var.availability_zones) >= 1 && length(var.availability_zones) <= 6
    error_message = "Must specify between 1 and 6 availability zones."
  }

  validation {
    condition = alltrue([
      for az in var.availability_zones : can(regex("^[a-z][a-z0-9-]+-[0-9][a-z]$", az))
    ])
    error_message = "All availability zones must be valid AWS AZ format (e.g., us-east-1a)."
  }
}

variable "single_nat_gateway" {
  description = "Use single NAT gateway (cost optimization) or one per AZ (high availability)"
  type        = bool
  default     = false
}

variable "enable_flow_logs" {
  description = "Enable VPC Flow Logs for security monitoring"
  type        = bool
  default     = true
}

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
}
