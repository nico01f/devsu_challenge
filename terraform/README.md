# Terraform Infrastructure

This directory contains the Terraform configuration for deploying EKS clusters across multiple environments.

## Structure

```
terraform/
├── modules/
│   ├── vpc/                  # Reusable VPC module (separated by environment)
│   │   ├── main.tf
│   │   ├── variables.tf
│   │   └── outputs.tf
│   └── eks-cluster/          # Reusable EKS cluster module
│       ├── main.tf
│       ├── variables.tf
│       ├── outputs.tf
│       ├── eks.tf
│       ├── iam.tf
│       └── locals.tf
└── environments/
    ├── dev/                  # Development environment
    │   ├── main.tf           # Invokes vpc and eks-cluster modules
    │   ├── variables.tf
    │   ├── outputs.tf
    │   └── terraform.tfvars
    ├── int/                  # Integration environment
    │   └── ...
    └── prod/                 # Production environment
        └── ...
```

## Architecture

Each environment has its own **separate VPC** and **EKS cluster**:

- **Dev**: VPC `devsu-dev-vpc` (10.0.0.0/16) + EKS `devsu-dev-eks-cluster`
- **Int**: VPC `devsu-int-vpc` (10.1.0.0/16) + EKS `devsu-int-eks-cluster`
- **Prod**: VPC `devsu-prod-vpc` (10.2.0.0/16) + EKS `devsu-prod-eks-cluster`

This separation provides:
- Complete isolation between environments
- Independent scaling and configuration
- Different CIDR blocks to avoid conflicts
- Environment-specific VPC settings (NAT Gateway, Flow Logs, etc.)

## Usage

### Deploy to Development

```bash
cd environments/dev
terraform init
terraform plan
terraform apply
```

### Deploy to Integration

```bash
cd environments/int
terraform init
terraform plan
terraform apply
```

### Deploy to Production

```bash
cd environments/prod
terraform init
terraform plan
terraform apply
```

## Naming Convention

All resources follow the pattern: `devsu-{env}-{resource}`

Examples:
- `devsu-dev-eks-cluster`
- `devsu-int-vpc`
- `devsu-prod-app-pod-role`

## Remote State (Optional)

To use remote state with S3 backend, see `backend.tf.example` for configuration.

Copy it to `backend.tf` in each environment directory and uncomment the backend block.
