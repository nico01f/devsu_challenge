# Solution - DevOps Pipeline & Infrastructure

Infraestructura y pipeline CI/CD para desplegar la aplicación Django en Kubernetes.


# Inicio rapido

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

La solución incluye los siguientes recursos de Kubernetes para un despliegue productivo:

#### Estructura de Archivos

```
k8s/
├── namespace.yaml             
├── secret.yaml                
├── configmap.yaml             
├── deployment.yaml            
├── deployment.yaml.local      
├── service.yaml               
├── ingress.yaml               
├── hpa.yaml                   
├── rbac.yaml                  
├── service_account.yaml       
├── network_policy.yaml        
├── pdb.yaml                   
├── pod_security_standards.yaml
├── limit_range.yaml           
├── resource_quota.yaml        
├── affinity.yaml              
└── {dev,int,prod}/            
    ├── namespace.yaml
    ├── configmap.yaml
    ├── deployment.yaml
    ├── hpa.yaml
    ├── rbac.yaml
    ├── service_account.yaml
    ├── limit_range.yaml
    └── resource_quota.yaml
```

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

El `Jenkinsfile` ejecuta los tests indicados, pero no fue implemetado en un ambeinte real, debido que se enfocó en hacer la ifnra que es lo mas grande, y el jenkins file se ha creado solo para demostrar conocimiento.

### Setup Jenkins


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

### Outputs Importantes

Después de aplicar Terraform, puedes obtener información importante:

```bash
# Obtener nombre del cluster EKS
terraform output eks_cluster_name

# Obtener URL del repositorio ECR
terraform output ecr_repository_url

# Obtener región AWS
terraform output aws_region

# Obtener VPC ID
terraform output vpc_id
```

## Diagramas

### Arquitectura Completa

```mermaid
graph TB
    subgraph Developer["👨‍💻 Developer"]
        Code["Código Fuente<br/>Git Repository"]
    end
    
    subgraph CI_CD["🔄 CI/CD Pipeline (Jenkins)"]
        Checkout["1. Checkout"]
        Build["2. Code Build"]
        Test["3. Unit Tests"]
        Analysis["4. Static Analysis"]
        Coverage["5. Code Coverage"]
        DockerBuild["6. Docker Build"]
        DockerPush["7. Docker Push"]
        Scan["8. Vulnerability Scan"]
        Deploy["9. K8s Deploy"]
    end
    
    subgraph AWS["☁️ AWS Cloud"]
        subgraph ECR["ECR Registry"]
            Image["Docker Image<br/>devsu-demo-devops-python"]
        end
        
        subgraph EKS["Amazon EKS"]
            subgraph Cluster["EKS Cluster"]
                subgraph Namespace["Namespace: devsu-app"]
                    Ingress["Ingress<br/>nginx"]
                    Service["Service<br/>ClusterIP"]
                    HPA["HPA<br/>Auto-scaling"]
                    Deployment["Deployment<br/>2+ replicas"]
                    Pod1["Pod 1<br/>Django App"]
                    Pod2["Pod 2<br/>Django App"]
                    PodN["Pod N<br/>Django App"]
                end
            end
        end
        
        subgraph VPC["VPC"]
            Subnets["Private Subnets"]
            NAT["NAT Gateway"]
        end
    end
    
    subgraph Users["👥 End Users"]
        Browser["Navegador Web"]
    end
    
    Code -->|"git push"| Checkout
    Checkout --> Build
    Build --> Test
    Test --> Analysis
    Analysis --> Coverage
    Coverage --> DockerBuild
    DockerBuild --> DockerPush
    DockerPush --> Image
    DockerPush --> Scan
    Scan --> Deploy
    Deploy --> Cluster
    
    Image -->|"Pull"| Pod1
    Image -->|"Pull"| Pod2
    Image -->|"Pull"| PodN
    
    Deployment --> Pod1
    Deployment --> Pod2
    Deployment --> PodN
    HPA --> Deployment
    Service --> Pod1
    Service --> Pod2
    Service --> PodN
    Ingress --> Service
    
    Browser -->|"HTTPS"| Ingress
    
    Cluster --> VPC
    VPC --> NAT
    
    style Developer fill:#4a90e2,color:#fff
    style CI_CD fill:#2496ed,color:#fff
    style AWS fill:#ff9900,color:#fff
    style EKS fill:#7b2ff7,color:#fff
    style Users fill:#2ecc71,color:#fff
```

### Flujo del Pipeline CI/CD

```mermaid
flowchart TD
    Start([Inicio: Git Push]) --> Checkout[Checkout Code]
    Checkout --> CodeBuild{Code Build<br/>Validación Sintaxis}
    CodeBuild -->|Error| Fail1[❌ Pipeline Falla]
    CodeBuild -->|OK| SetupEnv[Setup Environment<br/>venv + dependencias]
    SetupEnv --> UnitTests{Unit Tests<br/>Django Tests}
    UnitTests -->|Falla| Fail2[❌ Pipeline Falla]
    UnitTests -->|Pasa| StaticAnalysis[Static Analysis<br/>Pylint, Flake8, Bandit]
    StaticAnalysis --> Coverage{Code Coverage<br/>Mínimo 70%}
    Coverage -->|Bajo| Fail3[❌ Pipeline Falla]
    Coverage -->|OK| DockerBuild[Docker Build<br/>Construir Imagen]
    DockerBuild --> BranchCheck{Branch?}
    BranchCheck -->|main/develop/master| DockerPush[Docker Push<br/>ECR/Docker Hub]
    BranchCheck -->|feature/PR| SkipPush[⏭️ Skip Push]
    DockerPush --> VulnScan[Vulnerability Scan<br/>Trivy]
    SkipPush --> End1[✅ Pipeline Completo<br/>Sin Deploy]
    VulnScan --> K8sDeploy{Kubernetes Deploy<br/>EKS}
    K8sDeploy -->|Error| Fail4[❌ Deploy Falla]
    K8sDeploy -->|OK| Success[✅ Deploy Exitoso]
    Success --> End2([Fin])
    Fail1 --> End3([Fin con Error])
    Fail2 --> End3
    Fail3 --> End3
    Fail4 --> End3
    End1 --> End2
    
    style Start fill:#4a90e2,color:#fff
    style Success fill:#2ecc71,color:#fff
    style Fail1 fill:#e74c3c,color:#fff
    style Fail2 fill:#e74c3c,color:#fff
    style Fail3 fill:#e74c3c,color:#fff
    style Fail4 fill:#e74c3c,color:#fff
```

### Infraestructura AWS

```mermaid
graph TB
    subgraph Internet["🌐 Internet"]
        Users["Usuarios"]
    end
    
    subgraph AWS["☁️ AWS Account"]
        subgraph Region["Region: us-east-1"]
            subgraph VPC["VPC: devsu-{env}-vpc<br/>CIDR: 10.{env}.0.0/16"]
                subgraph PublicSubnets["Public Subnets<br/>AZ-a, AZ-b"]
                    IGW["Internet Gateway"]
                    NAT["NAT Gateway"]
                end
                
                subgraph PrivateSubnets["Private Subnets<br/>AZ-a, AZ-b"]
                    subgraph EKS["EKS Cluster<br/>devsu-{env}-eks-cluster"]
                        ControlPlane["Control Plane<br/>Managed by AWS"]
                        
                        subgraph NodeGroup["Node Group"]
                            Node1["Worker Node 1<br/>t3.small"]
                            Node2["Worker Node 2<br/>t3.small"]
                        end
                        
                        subgraph K8sResources["K8s Resources"]
                            Ingress["Ingress Controller<br/>nginx"]
                            AppDeployment["Deployment<br/>devsu-app"]
                            AppService["Service"]
                        end
                    end
                end
                
                subgraph ECR["ECR Registry"]
                    Repo["Repository<br/>devsu-demo-devops-python"]
                end
            end
        end
    end
    
    subgraph Jenkins["🔄 Jenkins Server"]
        Pipeline["Jenkins Pipeline"]
    end
    
    Users -->|"HTTPS"| IGW
    IGW --> Ingress
    Ingress --> AppService
    AppService --> AppDeployment
    AppDeployment --> Node1
    AppDeployment --> Node2
    
    Pipeline -->|"1. Build & Push"| Repo
    Pipeline -->|"2. Deploy"| ControlPlane
    ControlPlane --> NodeGroup
    
    Node1 -->|"Pull Image"| Repo
    Node2 -->|"Pull Image"| Repo
    
    NodeGroup --> NAT
    NAT --> IGW
    
    style AWS fill:#ff9900,color:#fff
    style VPC fill:#7b2ff7,color:#fff
    style EKS fill:#7b2ff7,color:#fff
    style Jenkins fill:#2496ed,color:#fff
    style Internet fill:#2ecc71,color:#fff
```



### AWS Certificate Manager (ACM) con ALB

Si usas AWS Application Load Balancer Controller:

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: devsu-app-ingress
  namespace: devsu-app
  annotations:
    alb.ingress.kubernetes.io/certificate-arn: "arn:aws:acm:us-east-1:123456789:certificate/abc123"
    alb.ingress.kubernetes.io/listen-ports: '[{"HTTP": 80}, {"HTTPS": 443}]'
    alb.ingress.kubernetes.io/ssl-redirect: "443"
spec:
  ingressClassName: alb
  rules:
  - host: devsu-app.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: devsu-app-service
            port:
              number: 80
```

**Obtener certificado en ACM:**

```bash
# Solicitar certificado público en ACM
aws acm request-certificate \
  --domain-name devsu-app.example.com \
  --validation-method DNS \
  --region us-east-1

# Obtener ARN del certificado
aws acm list-certificates --region us-east-1
```

### Opción 3: Certificado Auto-firmado (Solo Desarrollo)

```bash
# Generar certificado auto-firmado
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout tls.key -out tls.crt \
  -subj "/CN=devsu-app.local"

# Crear secret en Kubernetes
kubectl create secret tls devsu-app-tls \
  --cert=tls.crt --key=tls.key \
  -n devsu-app
```

Luego configura el Ingress para usar este secret.

## DNS y Acceso Público

### Configuración de DNS

Para hacer la aplicación accesible públicamente, necesitas:

1. **Obtener la IP del Load Balancer:**

```bash
# Para Ingress con nginx
kubectl get ingress devsu-app-ingress -n devsu-app

# Para ALB (AWS)
kubectl get ingress devsu-app-ingress -n devsu-app -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
```

2. **Configurar registro DNS:**

**Opción A: Registro A (IPv4)**
```
devsu-app.example.com  A  34.123.45.67
```

**Opción B: CNAME (si usas ALB)**
```
devsu-app.example.com  CNAME  k8s-devsuapp-xxxxx.us-east-1.elb.amazonaws.com
```

3. **Verificar DNS:**

```bash
# Verificar resolución DNS
nslookup devsu-app.example.com
dig devsu-app.example.com

# Verificar conectividad
curl -I https://devsu-app.example.com/api/health/
```

### Configuración en Terraform (Opcional)

Puedes agregar Route53 en Terraform para automatizar DNS:

```hcl
# terraform/modules/dns/main.tf
resource "aws_route53_zone" "main" {
  name = var.domain_name
}

resource "aws_route53_record" "app" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "devsu-app.${var.domain_name}"
  type    = "A"
  
  alias {
    name                   = var.alb_dns_name
    zone_id                = var.alb_zone_id
    evaluate_target_health = true
  }
}
```

### Acceso Local (Minikube)

Para desarrollo local con Minikube:

```bash
# Habilitar ingress addon
minikube addons enable ingress

# Obtener IP de minikube
minikube ip

# Agregar a /etc/hosts (Linux/Mac) o C:\Windows\System32\drivers\etc\hosts (Windows)
echo "$(minikube ip) devsu-app.local" | sudo tee -a /etc/hosts

# Acceder
curl http://devsu-app.local/api/health/
```

### Verificación de Acceso

```bash
# Health check público
curl https://devsu-app.example.com/api/health/

# Crear usuario
curl -X POST https://devsu-app.example.com/api/users/ \
  -H "Content-Type: application/json" \
  -d '{"name": "Test User", "dni": "12345678"}'

# Listar usuarios
curl https://devsu-app.example.com/api/users/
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
