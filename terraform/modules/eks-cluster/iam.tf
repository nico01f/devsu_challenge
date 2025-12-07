# Additional IAM roles and policies for the application

# IAM role for application pods (IRSA example)
# This role will be used by pods to access AWS services like Secrets Manager
# Note: The OIDC provider ARN is only available after the EKS cluster is created
resource "aws_iam_role" "app_pod_role" {
  name = "devsu-${var.environment}-app-pod-role"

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
            # Extract the OIDC provider ID from the ARN for the condition
            "${replace(module.eks.oidc_provider_arn, "/^(.*provider/)/", "")}:sub" = "system:serviceaccount:devsu-app:devsu-app-sa"
            "${replace(module.eks.oidc_provider_arn, "/^(.*provider/)/", "")}:aud" = "sts.amazonaws.com"
          }
        }
      }
    ]
  })


  tags = merge(
    local.common_tags,
    {
      Name = "devsu-${var.environment}-app-pod-role"
    }
  )
}

# Policy for accessing AWS Secrets Manager
resource "aws_iam_role_policy" "app_secrets_manager" {
  name = "devsu-${var.environment}-secrets-manager-policy"
  role = aws_iam_role.app_pod_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "secretsmanager:GetSecretValue",
          "secretsmanager:DescribeSecret"
        ]
        Resource = "arn:aws:secretsmanager:${var.aws_region}:*:secret:devsu-app/*"
      },
      {
        Effect = "Allow"
        Action = [
          "kms:Decrypt"
        ]
        Resource = "*"
        Condition = {
          StringEquals = {
            "kms:ViaService" = "secretsmanager.${var.aws_region}.amazonaws.com"
          }
        }
      }
    ]
  })
}

# Policy for accessing Parameter Store
resource "aws_iam_role_policy" "app_parameter_store" {
  name = "devsu-${var.environment}-parameter-store-policy"
  role = aws_iam_role.app_pod_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ssm:GetParameter",
          "ssm:GetParameters",
          "ssm:GetParametersByPath"
        ]
        Resource = "arn:aws:ssm:${var.aws_region}:*:parameter/devsu-app/*"
      }
    ]
  })
}

# CloudWatch Logs policy for application
resource "aws_iam_role_policy" "app_cloudwatch_logs" {
  name = "devsu-${var.environment}-cloudwatch-logs-policy"
  role = aws_iam_role.app_pod_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents",
          "logs:DescribeLogStreams"
        ]
        Resource = "arn:aws:logs:${var.aws_region}:*:log-group:/aws/eks/${module.eks.cluster_name}/*"
      }
    ]
  })
}

# IAM Role for EBS CSI Driver (opcional - comentado para evitar dependencias circulares)
# El módulo EKS creará este role automáticamente cuando se habilite el addon aws-ebs-csi-driver
# Si necesitas un role explícito con más control, puedes descomentar esto y actualizar el addon después
# 
# resource "aws_iam_role" "ebs_csi_driver" {
#   count = var.enable_ebs_csi_driver ? 1 : 0
#   
#   name = "devsu-${var.environment}-ebs-csi-driver-role"
# 
#   depends_on = [module.eks]
# 
#   assume_role_policy = jsonencode({
#     Version = "2012-10-17"
#     Statement = [
#       {
#         Effect = "Allow"
#         Principal = {
#           Federated = module.eks.oidc_provider_arn
#         }
#         Action = "sts:AssumeRoleWithWebIdentity"
#         Condition = {
#           StringEquals = {
#             "${replace(module.eks.oidc_provider_arn, "/^(.*provider/)/", "")}:sub" = "system:serviceaccount:kube-system:ebs-csi-controller-sa"
#             "${replace(module.eks.oidc_provider_arn, "/^(.*provider/)/", "")}:aud" = "sts.amazonaws.com"
#           }
#         }
#       }
#     ]
#   })
# 
#   tags = merge(
#     local.common_tags,
#     {
#       Name = "devsu-${var.environment}-ebs-csi-driver-role"
#     }
#   )
# }
# 
# resource "aws_iam_role_policy_attachment" "ebs_csi_driver" {
#   count = var.enable_ebs_csi_driver ? 1 : 0
#   
#   role       = aws_iam_role.ebs_csi_driver[0].name
#   policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
# }
