# Solution - DevOps Pipeline & Infrastructure

Este directorio contiene toda la infraestructura, configuración y pipelines para el despliegue de la aplicación Django en Kubernetes.

## 📑 Índice

- [Estructura del Proyecto](#-estructura-del-proyecto)
- [Inicio Rápido](#-inicio-rápido)
- [Docker](#-docker)
- [Kubernetes](#️-kubernetes)
- [CI/CD Pipeline (Jenkins)](#-cicd-pipeline-jenkins)
- [Infraestructura como Código (Terraform)](#️-infraestructura-como-código-terraform)
- [Operaciones Comunes](#️-operaciones-comunes)
- [Seguridad](#-seguridad)
- [Monitoreo y Health Checks](#-monitoreo-y-health-checks)
- [Troubleshooting](#-troubleshooting)
- [Notas Adicionales](#-notas-adicionales)

## 📁 Estructura del Proyecto

```
solution/
├── README.md                    # Este archivo
├── Dockerfile                   # Imagen Docker multi-stage para la aplicación
├── Jenkinsfile                  # Pipeline CI/CD completo
├── requirements-dev.txt         # Dependencias de desarrollo (testing, linting, etc.)
│
├── k8s/                         # Manifiestos de Kubernetes
│   ├── namespace.yaml           # Namespace principal
│   ├── configmap.yaml           # ConfigMap con variables de entorno
│   ├── secret.yaml              # Secret con credenciales sensibles
│   ├── deployment.yaml          # Deployment principal
│   ├── deployment.yaml.local    # Deployment para entorno local (minikube/kind)
│   ├── service.yaml             # Service para exponer la aplicación
│   ├── ingress.yaml             # Ingress para routing HTTP/HTTPS
│   ├── hpa.yaml                 # Horizontal Pod Autoscaler
│   ├── rbac.yaml                # Roles y permisos RBAC
│   ├── service_account.yaml     # Service Account para pods
│   ├── network_policy.yaml      # Network policies de seguridad
│   ├── pdb.yaml                 # Pod Disruption Budget
│   ├── limit_range.yaml         # Límites de recursos por namespace
│   ├── resource_quota.yaml      # Cuotas de recursos
│   ├── affinity.yaml            # Reglas de afinidad de pods
│   ├── pod_security_standards.yaml # Estándares de seguridad de pods
│   │
│   ├── dev/                     # Configuración para ambiente DEV
│   │   ├── namespace.yaml
│   │   ├── configmap.yaml
│   │   ├── deployment.yaml
│   │   ├── hpa.yaml
│   │   ├── rbac.yaml
│   │   ├── service_account.yaml
│   │   ├── limit_range.yaml
│   │   └── resource_quota.yaml
│   │
│   ├── int/                     # Configuración para ambiente INTEGRACIÓN
│   │   └── ... (misma estructura que dev/)
│   │
│   └── prod/                    # Configuración para ambiente PRODUCCIÓN
│       └── ... (misma estructura que dev/)
│
└── terraform/                   # Infraestructura como Código (IaC)
    ├── README.md                # Documentación de Terraform
    ├── backend.tf.example        # Ejemplo de configuración de backend
    ├── modules/                  # Módulos reutilizables
    │   ├── vpc/                  # Módulo de VPC
    │   └── eks-cluster/          # Módulo de cluster EKS
    └── environments/             # Configuración por ambiente
        ├── dev/                  # Ambiente de desarrollo
        ├── int/                  # Ambiente de integración
        └── prod/                 # Ambiente de producción
```

## 🚀 Inicio Rápido

### Prerrequisitos

- **Docker** 20.10+
- **kubectl** 1.28+
- **Python** 3.11+
- **Terraform** 1.5+ (opcional, solo para IaC)
- **AWS CLI** (opcional, solo para EKS)
- **Jenkins** 2.400+ (opcional, para CI/CD)

### Setup Local con Minikube

```bash
# 1. Iniciar minikube
minikube start

# 2. Configurar kubectl
kubectl config use-context minikube

# 3. Construir la imagen Docker
docker build -f solution/Dockerfile -t devsu-demo-devops-python:latest .

# 4. Cargar la imagen en minikube
minikube image load devsu-demo-devops-python:latest

# 5. Desplegar la aplicación
kubectl apply -f solution/k8s/namespace.yaml
kubectl apply -f solution/k8s/secret.yaml
kubectl apply -f solution/k8s/configmap.yaml
kubectl apply -f solution/k8s/deployment.yaml.local
kubectl apply -f solution/k8s/service.yaml
```

### Setup en AWS EKS

```bash
# 1. Verificar credenciales de AWS
aws sts get-caller-identity

# 2. Desplegar infraestructura con Terraform
cd solution/terraform/environments/dev
terraform init
terraform plan
terraform apply

# 3. Obtener el nombre del cluster desde Terraform
export CLUSTER_NAME=$(terraform output -raw eks_cluster_name)
export AWS_REGION=$(terraform output -raw aws_region)

# 4. Configurar kubectl para EKS
aws eks update-kubeconfig --name $CLUSTER_NAME --region $AWS_REGION

# 5. Construir y subir la imagen a ECR
export ECR_REPO=$(terraform output -raw ecr_repository_url)
aws ecr get-login-password --region $AWS_REGION | docker login --username AWS --password-stdin $ECR_REPO
docker build -f ../../Dockerfile -t $ECR_REPO:latest ../../..
docker push $ECR_REPO:latest

# 6. Desplegar la aplicación
kubectl apply -f ../../k8s/namespace.yaml
kubectl apply -f ../../k8s/secret.yaml
kubectl apply -f ../../k8s/dev/configmap.yaml
kubectl apply -f ../../k8s/dev/deployment.yaml
kubectl apply -f ../../k8s/service.yaml
kubectl apply -f ../../k8s/ingress.yaml
```

## 📦 Docker

### Construir la Imagen

```bash
# Desde el directorio raíz del proyecto (devsu/)
docker build -f solution/Dockerfile -t devsu-demo-devops-python:latest .
```

### Características de la Imagen

- **Multi-stage build**: Imagen final optimizada (~150MB)
- **Usuario no-root**: Ejecuta como usuario `appuser` (UID 1000)
- **Health check**: Endpoint `/api/health/` para monitoreo
- **Variables de entorno**: Configurables via ConfigMap/Secret
- **Migraciones automáticas**: Se ejecutan al iniciar el contenedor

### Variables de Entorno

| Variable | Descripción | Default |
|----------|-------------|---------|
| `DJANGO_SECRET_KEY` | Secret key de Django | (requerido) |
| `DEBUG` | Modo debug | `False` |
| `DATABASE_NAME` | Nombre de la base de datos | `db.sqlite3` |
| `ALLOWED_HOSTS` | Hosts permitidos | `*` |
| `DJANGO_LOG_LEVEL` | Nivel de logging | `INFO` |

## ☸️ Kubernetes

### Despliegue Manual

#### 1. Crear Namespace

```bash
kubectl apply -f k8s/namespace.yaml
```

#### 2. Crear ConfigMap y Secret

```bash
# Editar secret.yaml con tus valores antes de aplicar
kubectl apply -f k8s/secret.yaml
kubectl apply -f k8s/configmap.yaml
```

#### 3. Desplegar la Aplicación

```bash
# Para ambiente local
kubectl apply -f k8s/deployment.yaml.local

# Para ambiente específico (dev/int/prod)
kubectl apply -f k8s/dev/deployment.yaml
kubectl apply -f k8s/service.yaml
kubectl apply -f k8s/ingress.yaml
```

#### 4. Verificar el Despliegue

```bash
# Ver pods
kubectl get pods -n devsu-app

# Ver logs
kubectl logs -f deployment/devsu-app -n devsu-app

# Verificar health
kubectl get endpoints -n devsu-app
```

### Recursos de Kubernetes Incluidos

- **Deployment**: 2 réplicas con rolling updates
- **Service**: ClusterIP para acceso interno
- **Ingress**: Routing HTTP/HTTPS (requiere Ingress Controller)
- **HPA**: Auto-escalado basado en CPU/memoria
- **ConfigMap**: Variables de entorno no sensibles
- **Secret**: Credenciales y datos sensibles
- **RBAC**: Roles y permisos para Service Account
- **Network Policy**: Políticas de red para seguridad
- **Pod Disruption Budget**: Garantiza disponibilidad durante updates
- **Limit Range**: Límites de recursos por namespace
- **Resource Quota**: Cuotas de recursos por namespace

### Escalamiento

```bash
# Escalamiento manual
kubectl scale deployment devsu-app --replicas=5 -n devsu-app

# El HPA escala automáticamente según:
# - CPU > 70%: escala hacia arriba
# - CPU < 30%: escala hacia abajo
# - Min: 2 pods, Max: 10 pods
```

## 🔄 CI/CD Pipeline (Jenkins)

### Configuración del Pipeline

El `Jenkinsfile` implementa un pipeline completo con los siguientes stages:

1. **Checkout**: Obtiene el código del repositorio
2. **Code Build**: Valida la sintaxis del código Python
3. **Setup Environment**: Crea venv e instala dependencias
4. **Unit Tests**: Ejecuta tests unitarios de Django
5. **Static Code Analysis**: 
   - Pylint (calidad de código)
   - Flake8 (estilo de código)
   - Bandit (análisis de seguridad)
6. **Code Coverage**: Genera reporte de cobertura (mínimo 70%)
7. **Docker Build**: Construye la imagen Docker
8. **Docker Push**: Hace push al registry (solo en main/develop/master)
9. **Vulnerability Scan**: Escanea la imagen con Trivy (opcional)
10. **Kubernetes Deployment**: Despliega en Kubernetes

### Setup en Jenkins

#### 1. Instalar Plugins Requeridos

- Pipeline
- Docker Pipeline
- Kubernetes
- Credentials Binding
- HTML Publisher
- Cobertura
- AnsiColor
- Timestamps

#### 2. Configurar Credenciales

**Docker Registry** (ID: `docker-credentials`):
- Tipo: Username with password
- Username: Tu usuario de Docker Hub o `AWS` para ECR
- Password: Token de acceso

**Kubernetes** (ID: `kubeconfig-credentials`):
- Tipo: Secret file
- File: Contenido del archivo `kubeconfig`

#### 3. Configurar Variables de Entorno

En Jenkins > Manage Jenkins > Configure System > Global properties:

| Variable | Valor Ejemplo | Descripción |
|----------|---------------|-------------|
| `DOCKER_REGISTRY` | `docker.io` o `730335471637.dkr.ecr.us-east-1.amazonaws.com` | Registry de Docker |
| `DOCKER_USERNAME` | `tu-usuario` | Usuario de Docker Hub |
| `IMAGE_NAME` | `devsu-demo-devops-python` | Nombre de la imagen |
| `K8S_NAMESPACE` | `devsu-app` | Namespace de Kubernetes |
| `AWS_REGION` | `us-east-1` | Región de AWS (si usa ECR) |
| `COVERAGE_THRESHOLD` | `70` | Umbral mínimo de cobertura (%) |

#### 4. Crear el Pipeline Job

**Opción A: Pipeline desde SCM (Recomendado)**

1. Crear nuevo item > Pipeline
2. Pipeline definition > "Pipeline script from SCM"
3. SCM: Git
4. Repository URL: URL del repositorio
5. Script Path: `solution/Jenkinsfile`

**Opción B: Multibranch Pipeline**

1. Crear nuevo item > Multibranch Pipeline
2. Configurar repositorio Git
3. El Jenkinsfile se detecta automáticamente

### Comportamiento por Branch

- **main/master/develop**: Ejecuta todos los stages incluyendo push y deployment
- **feature/*, pull requests**: Solo build, tests, análisis y build de imagen (sin push ni deployment)

### Despliegue Automático por Ambiente

El pipeline selecciona automáticamente los manifiestos según el branch:

- **develop/dev**: Usa `k8s/dev/` → Namespace: `devsu-app-dev`
- **int**: Usa `k8s/int/` → Namespace: `devsu-app-int`
- **main/master**: Usa `k8s/prod/` → Namespace: `devsu-app-prod`

## 🏗️ Infraestructura como Código (Terraform)

### Arquitectura

Cada ambiente tiene su propia VPC y cluster EKS completamente aislados:

- **Dev**: VPC `devsu-dev-vpc` (10.0.0.0/16) + EKS `devsu-dev-eks-cluster`
- **Int**: VPC `devsu-int-vpc` (10.1.0.0/16) + EKS `devsu-int-eks-cluster`
- **Prod**: VPC `devsu-prod-vpc` (10.2.0.0/16) + EKS `devsu-prod-eks-cluster`

### Desplegar Infraestructura

```bash
# Desarrollo
cd terraform/environments/dev
terraform init
terraform plan
terraform apply

# Integración
cd terraform/environments/int
terraform init
terraform plan
terraform apply

# Producción
cd terraform/environments/prod
terraform init
terraform plan
terraform apply
```

### Ver Documentación Completa

Ver [terraform/README.md](terraform/README.md) para documentación detallada de Terraform.

## 🛠️ Operaciones Comunes

### Construir Imagen Docker

```bash
# Desde el directorio raíz del proyecto
docker build -f solution/Dockerfile -t devsu-demo-devops-python:latest .
```

### Verificar Estado de la Aplicación

```bash
# Health check endpoint
curl http://localhost:8000/api/health/

# En Kubernetes
kubectl get pods -n devsu-app
kubectl logs -f deployment/devsu-app -n devsu-app
kubectl get events -n devsu-app --sort-by='.lastTimestamp'
```

### Rollback de Deployment

```bash
# Ver historial de deployments
kubectl rollout history deployment/devsu-app -n devsu-app

# Rollback a versión anterior
kubectl rollout undo deployment/devsu-app -n devsu-app

# Rollback a versión específica
kubectl rollout undo deployment/devsu-app -n devsu-app --to-revision=2
```

### Limpiar Recursos

```bash
# Eliminar namespace (elimina todos los recursos dentro)
kubectl delete namespace devsu-app

# Eliminar recursos específicos
kubectl delete deployment devsu-app -n devsu-app
kubectl delete service devsu-app -n devsu-app

# Limpiar imágenes Docker locales
docker image prune -f
docker rmi devsu-demo-devops-python:latest

# Destruir infraestructura con Terraform
cd solution/terraform/environments/dev
terraform destroy
```

### Verificar Estado de Infraestructura

```bash
# Verificar credenciales AWS
aws sts get-caller-identity

# Ver estado de Terraform
cd solution/terraform/environments/dev
terraform state list
terraform show

# Ver clusters EKS
aws eks list-clusters --region us-east-1

# Verificar conexión a Kubernetes
kubectl cluster-info
kubectl get nodes
```

## 🔒 Seguridad

### Buenas Prácticas Implementadas

1. **Imagen Docker**:
   - Usuario no-root
   - Multi-stage build (imagen mínima)
   - Health checks
   - Sin privilegios elevados

2. **Kubernetes**:
   - Pod Security Standards
   - Network Policies
   - RBAC con mínimos privilegios
   - Secrets en lugar de ConfigMaps para datos sensibles
   - Resource limits y quotas

3. **Pipeline**:
   - Análisis estático de código (Bandit)
   - Escaneo de vulnerabilidades (Trivy)
   - Credenciales almacenadas de forma segura
   - No expone secrets en logs

## 📊 Monitoreo y Health Checks

### Health Check Endpoint

La aplicación expone un endpoint de health check:

```bash
curl http://localhost:8000/api/health/
```

### Verificar Estado en Kubernetes

```bash
# Ver estado de pods
kubectl get pods -n devsu-app

# Ver eventos
kubectl get events -n devsu-app --sort-by='.lastTimestamp'

# Ver logs
kubectl logs -f deployment/devsu-app -n devsu-app

# Ver métricas (requiere metrics-server)
kubectl top pods -n devsu-app
```
