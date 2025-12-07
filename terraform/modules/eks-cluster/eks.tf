# EKS Cluster Module
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 19.0"

  cluster_name    = local.cluster_name
  cluster_version = var.eks_cluster_version

  vpc_id                         = var.vpc_id
  subnet_ids                     = var.private_subnet_ids
  cluster_endpoint_public_access = true
  cluster_endpoint_private_access = true

  # Enable cluster logging
  cluster_enabled_log_types = [
    "api",
    "audit",
    "authenticator",
    "controllerManager",
    "scheduler"
  ]

  # Cluster security group
  cluster_security_group_additional_rules = {
    ingress_from_self = {
      description = "Allow ingress from self"
      protocol    = "-1"
      from_port   = 0
      to_port     = 0
      type        = "ingress"
      self        = true
    }
  }

  # EKS Managed Node Groups
  # Using managed node groups for simplicity - could use Fargate or self-managed nodes
  # IMPORTANT: AL2 (Amazon Linux 2) AMIs dejaron de publicarse el 26/11/2025
  # Ahora usamos AL2023 que es el reemplazo recomendado
  eks_managed_node_groups = {
    main = {
      name            = local.node_group_name
      instance_types  = var.eks_node_instance_types
      min_size        = var.eks_node_min_size
      max_size        = var.eks_node_max_size
      desired_size    = var.eks_node_desired_size
      disk_size       = var.eks_node_disk_size
      disk_type       = "gp3"  # GP3 is cheaper and faster than GP2
      capacity_type   = "ON_DEMAND"  # Could use SPOT for cost savings, but less reliable
      
      # AMI Type: AL2023 reemplaza a AL2 (que dejó de publicarse)
      # AL2023_x86_64_STANDARD para instancias x86_64
      # Alternativa: AL2023_ARM_64_STANDARD para ARM (Graviton)
      # O usar Bottlerocket: BOTTLEROCKET_x86_64 o BOTTLEROCKET_ARM_64
      ami_type = var.eks_node_ami_type

      # Enable detailed monitoring
      enable_monitoring = true

      # Node group labels
      labels = {
        Environment = var.environment
        NodeGroup   = "main"
      }

      # Taints (optional)
      # taints = []

      # Launch template
      create_launch_template = true
      launch_template_name  = "devsu-${var.environment}-node-group-lt"

      # IAM role for node group
      # These policies allow nodes to pull images from ECR and use SSM for debugging
      iam_role_additional_policies = {
        AmazonEC2ContainerRegistryReadOnly = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
        AmazonSSMManagedInstanceCore        = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"  # Useful for troubleshooting
      }

      # User data for node initialization
      pre_bootstrap_user_data = <<-EOT
        echo 'Node group initialization'
      EOT

      # Using static tags to avoid for_each issues
      tags = {
        Name        = local.node_group_name
        Project     = var.project_name
        Environment = var.environment
        ManagedBy   = "Terraform"
        NodeGroup   = "main"
      }
    }
  }

  # IRSA (IAM Roles for Service Accounts)
  enable_irsa = true

  # Cluster addons
  cluster_addons = merge(
    {
      coredns = {
        most_recent = true
      }
      kube-proxy = {
        most_recent = true
      }
      vpc-cni = {
        most_recent = true
      }
    },
    # EBS CSI Driver - opcional porque a veces falla por timeout
    # Dejamos que el módulo EKS cree el IAM role automáticamente para evitar dependencias circulares
    # Si necesitas el role explícito, puedes crearlo después y actualizar el addon
    var.enable_ebs_csi_driver ? {
      aws-ebs-csi-driver = {
        most_recent = true
        # No especificamos service_account_role_arn para que el módulo lo cree automáticamente
        # Esto evita el ciclo de dependencias
      }
    } : {}
  )

  # Using static tags to avoid for_each issues with dynamic values
  tags = {
    Name      = local.cluster_name
    Project   = var.project_name
    Environment = var.environment
    ManagedBy = "Terraform"
  }
}

# Cluster Autoscaler IAM Role (if enabled)
resource "aws_iam_role" "cluster_autoscaler" {
  count = var.enable_cluster_autoscaler ? 1 : 0

  name = "devsu-${var.environment}-cluster-autoscaler-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Federated = module.eks.oidc_provider_arn
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "${replace(module.eks.oidc_provider_arn, "/^(.*provider/)/", "")}:sub" = "system:serviceaccount:kube-system:cluster-autoscaler"
            "${replace(module.eks.oidc_provider_arn, "/^(.*provider/)/", "")}:aud" = "sts.amazonaws.com"
          }
        }
      }
    ]
  })

  tags = merge(
    local.common_tags,
    {
      Name = "devsu-${var.environment}-cluster-autoscaler-role"
    }
  )
}

resource "aws_iam_role_policy" "cluster_autoscaler" {
  count = var.enable_cluster_autoscaler ? 1 : 0

  name = "devsu-${var.environment}-cluster-autoscaler-policy"
  role = aws_iam_role.cluster_autoscaler[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "autoscaling:DescribeAutoScalingGroups",
          "autoscaling:DescribeAutoScalingInstances",
          "autoscaling:DescribeLaunchConfigurations",
          "autoscaling:DescribeScalingActivities",
          "autoscaling:DescribeTags",
          "ec2:DescribeInstanceTypes",
          "ec2:DescribeLaunchTemplateVersions"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "autoscaling:SetDesiredCapacity",
          "autoscaling:TerminateInstanceInAutoScalingGroup",
          "ec2:DescribeInstanceTypes",
          "ec2:DescribeLaunchTemplateVersions"
        ]
        Resource = "*"
        Condition = {
          StringEquals = {
            "autoscaling:ResourceTag/k8s.io/cluster-autoscaler/${module.eks.cluster_name}" = "owned"
          }
        }
      }
    ]
  })
}
