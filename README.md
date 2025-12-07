# Solution - DevOps Pipeline & Infrastructure

Infraestructura y pipeline CI/CD para desplegar la aplicación Django en Kubernetes.

## Índice


## Inicio Rápido

### Prerrequisitos

- Docker 20.10+
- kubectl 1.28+
- Python 3.11+
- Terraform 1.5+ (solo si usas IaC)
- AWS CLI (solo si usas EKS)
- Jenkins 2.400+ (solo si usas CI/CD)

### Local con Minikube

```bash
minikube start
kubectl config use-context minikube

# Build y carga de imagen
docker build -f solution/Dockerfile -t devsu-demo-devops-python:latest .
minikube image load devsu-demo-devops-python:latest

# Deploy
kubectl apply -f solution/k8s/namespace.yaml
kubectl apply -f solution/k8s/secret.yaml
kubectl apply -f solution/k8s/configmap.yaml
kubectl apply -f solution/k8s/deployment.yaml.local
kubectl apply -f solution/k8s/service.yaml
```

### AWS EKS

```bash
# Verificar credenciales
aws sts get-caller-identity

# Desplegar infraestructura
cd solution/terraform/environments/dev
terraform init && terraform apply

# Configurar kubectl
export CLUSTER_NAME=$(terraform output -raw eks_cluster_name)
export AWS_REGION=$(terraform output -raw aws_region)
aws eks update-kubeconfig --name $CLUSTER_NAME --region $AWS_REGION

# Build y push a ECR
export ECR_REPO=$(terraform output -raw ecr_repository_url)
aws ecr get-login-password --region $AWS_REGION | docker login --username AWS --password-stdin $ECR_REPO
docker build -f ../../Dockerfile -t $ECR_REPO:latest ../../..
docker push $ECR_REPO:latest

# Deploy
kubectl apply -f ../../k8s/namespace.yaml
kubectl apply -f ../../k8s/secret.yaml
kubectl apply -f ../../k8s/dev/configmap.yaml
kubectl apply -f ../../k8s/dev/deployment.yaml
kubectl apply -f ../../k8s/service.yaml
kubectl apply -f ../../k8s/ingress.yaml
```

## Docker

### Build

```bash
docker build -f solution/Dockerfile -t devsu-demo-devops-python:latest .
```

### Características

- Multi-stage build (~150MB final)
- Usuario no-root (`appuser`, UID 1000)
- Health check en `/api/health/`
- Migraciones automáticas al iniciar
- Variables de entorno vía ConfigMap/Secret

### Variables de Entorno

| Variable | Descripción | Default |
|----------|-------------|---------|
| `DJANGO_SECRET_KEY` | Secret key de Django | (requerido) |
| `DEBUG` | Modo debug | `False` |
| `DATABASE_NAME` | Nombre de la base de datos | `db.sqlite3` |
| `ALLOWED_HOSTS` | Hosts permitidos | `*` |
| `DJANGO_LOG_LEVEL` | Nivel de logging | `INFO` |

## Kubernetes

### Deploy Manual

```bash
# 1. Namespace
kubectl apply -f k8s/namespace.yaml

# 2. ConfigMap y Secret (editar secret.yaml antes)
kubectl apply -f k8s/secret.yaml
kubectl apply -f k8s/configmap.yaml

# 3. Deploy
# Local
kubectl apply -f k8s/deployment.yaml.local

# Ambiente específico
kubectl apply -f k8s/dev/deployment.yaml
kubectl apply -f k8s/service.yaml
kubectl apply -f k8s/ingress.yaml

# 4. Verificar
kubectl get pods -n devsu-app
kubectl logs -f deployment/devsu-app -n devsu-app
```

### Recursos Incluidos

- **Deployment**: 2 réplicas, rolling updates
- **Service**: ClusterIP
- **Ingress**: HTTP/HTTPS (requiere Ingress Controller)
- **HPA**: Auto-escalado (CPU/memoria, 2-10 pods)
- **ConfigMap/Secret**: Variables de entorno
- **RBAC**: Roles y permisos
- **Network Policy**: Políticas de red
- **Pod Disruption Budget**: Disponibilidad durante updates
- **Limit Range / Resource Quota**: Límites por namespace

### Escalamiento

```bash
# Manual
kubectl scale deployment devsu-app --replicas=5 -n devsu-app

# Automático (HPA)
# CPU > 70%: escala arriba
# CPU < 30%: escala abajo
# Rango: 2-10 pods
```

## CI/CD Pipeline

El `Jenkinsfile` ejecuta estos stages:

1. **Checkout**: Código del repo
2. **Code Build**: Validación sintaxis Python
3. **Setup Environment**: venv + dependencias
4. **Unit Tests**: Tests de Django
5. **Static Analysis**: Pylint, Flake8, Bandit
6. **Code Coverage**: Mínimo 70%
7. **Docker Build**: Construcción de imagen
8. **Docker Push**: Push al registry (solo main/develop/master)
9. **Vulnerability Scan**: Trivy (opcional)
10. **Kubernetes Deployment**: Deploy automático

### Setup Jenkins

#### Plugins Requeridos

Pipeline, Docker Pipeline, Kubernetes, Credentials Binding, HTML Publisher, Cobertura, AnsiColor, Timestamps

#### Credenciales

**Docker Registry** (`docker-credentials`):
- Tipo: Username with password
- Username: Usuario Docker Hub o `AWS` para ECR
- Password: Token de acceso

**Kubernetes** (`kubeconfig-credentials`):
- Tipo: Secret file
- File: Contenido de `kubeconfig`

#### Variables Globales

En Jenkins > Manage Jenkins > Configure System > Global properties:

| Variable | Ejemplo | Descripción |
|----------|---------|-------------|
| `DOCKER_REGISTRY` | `docker.io` o `*.dkr.ecr.us-east-1.amazonaws.com` | Registry |
| `DOCKER_USERNAME` | `tu-usuario` | Usuario Docker Hub |
| `IMAGE_NAME` | `devsu-demo-devops-python` | Nombre imagen |
| `K8S_NAMESPACE` | `devsu-app` | Namespace K8s |
| `AWS_REGION` | `us-east-1` | Región AWS |
| `COVERAGE_THRESHOLD` | `70` | Cobertura mínima (%) |

#### Crear Pipeline

**Opción A: Pipeline desde SCM** (recomendado)
1. Nuevo item > Pipeline
2. Pipeline definition > "Pipeline script from SCM"
3. SCM: Git
4. Repository URL: URL del repo
5. Script Path: `solution/Jenkinsfile`

**Opción B: Multibranch Pipeline**
1. Nuevo item > Multibranch Pipeline
2. Configurar repo Git
3. El Jenkinsfile se detecta automáticamente

### Comportamiento por Branch

- **main/master/develop**: Todos los stages (incluye push y deployment)
- **feature/*, PRs**: Solo build, tests, análisis y build de imagen

### Deploy Automático por Ambiente

El pipeline selecciona manifiestos según el branch:

- **develop/dev**: `k8s/dev/` → Namespace: `devsu-app-dev`
- **int**: `k8s/int/` → Namespace: `devsu-app-int`
- **main/master**: `k8s/prod/` → Namespace: `devsu-app-prod`

### Diagrama: Conexión Jenkins → AWS EKS

```mermaid
graph TB
    subgraph Jenkins["Jenkins Server"]
        Pipeline["Jenkinsfile Pipeline"]
        Creds["Credentials Store<br/>aws-credentials"]
        DockerCreds["Docker Credentials<br/>docker-credentials"]
    end
    
    subgraph AWS["AWS Cloud"]
        AccessKey["AWS IAM<br/>Access Key ID<br/>Secret Access Key"]
        
        subgraph EKS["Amazon EKS"]
            Cluster["EKS Cluster<br/>devsu-env-eks-cluster"]
            Namespace["Namespace<br/>devsu-app-env"]
            Deployment["Deployment<br/>devsu-app"]
            Pods["Pods"]
        end
        
        Registry["ECR Registry<br/>Imagen Docker"]
    end
    
    Pipeline -->|"1. Usa credenciales"| Creds
    Creds -->|"2. Autentica"| AccessKey
    AccessKey -->|"3. AWS CLI"| Cluster
    AccessKey -->|"4. Login ECR"| Registry
    
    Pipeline -->|"5. Build & Push"| DockerCreds
    DockerCreds -->|"6. Push imagen"| Registry
    
    Pipeline -->|"7. aws eks update-kubeconfig"| Cluster
    Cluster -->|"8. kubectl apply"| Namespace
    Namespace -->|"9. Deploy"| Deployment
    Deployment -->|"10. Crea"| Pods
    
    Registry -->|"11. Pull imagen"| Pods
    
    style Jenkins fill:#2496ed,color:#fff
    style AWS fill:#ff9900,color:#fff
    style EKS fill:#7b2ff7,color:#fff
    style Registry fill:#7b2ff7,color:#fff
```



**Comandos clave en el pipeline:**

```bash
# Autenticación AWS
export AWS_ACCESS_KEY_ID=${AWS_ACCESS_KEY_ID}
export AWS_SECRET_ACCESS_KEY=${AWS_SECRET_ACCESS_KEY}
export AWS_DEFAULT_REGION=${AWS_REGION}

# Configurar kubectl para EKS
aws eks update-kubeconfig --name ${clusterName} --region ${AWS_REGION}

# Deploy
kubectl apply -f ${manifestsPath}/deployment.yaml
kubectl set image deployment/devsu-app devsu-app=${IMAGE_NAME} -n ${K8S_NAMESPACE}
```

## Terraform

### Arquitectura

Cada ambiente tiene VPC y cluster EKS aislados:

- **Dev**: VPC `devsu-dev-vpc` (10.0.0.0/16) + EKS `devsu-dev-eks-cluster`
- **Int**: VPC `devsu-int-vpc` (10.1.0.0/16) + EKS `devsu-int-eks-cluster`
- **Prod**: VPC `devsu-prod-vpc` (10.2.0.0/16) + EKS `devsu-prod-eks-cluster`

### Deploy

```bash
# Desarrollo
cd terraform/environments/dev
terraform init && terraform plan && terraform apply

# Integración
cd terraform/environments/int
terraform init && terraform plan && terraform apply

# Producción
cd terraform/environments/prod
terraform init && terraform plan && terraform apply
```


## Operaciones Comunes

### Health Check

```bash
curl http://localhost:8000/api/health/
kubectl get pods -n devsu-app
kubectl logs -f deployment/devsu-app -n devsu-app
```

### Rollback

```bash
# Historial
kubectl rollout history deployment/devsu-app -n devsu-app

# Rollback anterior
kubectl rollout undo deployment/devsu-app -n devsu-app

# Rollback específico
kubectl rollout undo deployment/devsu-app -n devsu-app --to-revision=2
```

### Limpiar

```bash
# Namespace completo
kubectl delete namespace devsu-app

# Recursos específicos
kubectl delete deployment devsu-app -n devsu-app
kubectl delete service devsu-app -n devsu-app

# Imágenes Docker
docker image prune -f
docker rmi devsu-demo-devops-python:latest

# Infraestructura
cd solution/terraform/environments/dev
terraform destroy
```

### Verificar Estado

```bash
# AWS
aws sts get-caller-identity
aws eks list-clusters --region us-east-1

# Terraform
cd solution/terraform/environments/dev
terraform state list
terraform show

# Kubernetes
kubectl cluster-info
kubectl get nodes
kubectl get events -n devsu-app --sort-by='.lastTimestamp'
kubectl top pods -n devsu-app  # requiere metrics-server
```

## Seguridad

### Imagen Docker
- Usuario no-root
- Multi-stage build (imagen mínima)
- Health checks
- Sin privilegios elevados

### Kubernetes
- Pod Security Standards
- Network Policies
- RBAC con mínimos privilegios
- Secrets para datos sensibles (no ConfigMaps)
- Resource limits y quotas

### Pipeline
- Análisis estático (Bandit)
- Escaneo de vulnerabilidades (Trivy)
- Credenciales seguras
- No expone secrets en logs
