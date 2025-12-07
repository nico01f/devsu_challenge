#!/usr/bin/env groovy
/**
 * Jenkinsfile para CI/CD Pipeline
 * 
 * Este pipeline implementa los siguientes pasos:
 * 1. Code Build
 * 2. Unit Tests
 * 3. Static Code Analysis
 * 4. Code Coverage
 * 5. Docker Build & Push
 * 6. Vulnerability Scan (opcional)
 * 7. Kubernetes Deployment
 * 
 * Variables de entorno requeridas:
 * - DOCKER_REGISTRY: Registry de Docker (docker.io, ECR, etc.)
 * - DOCKER_USERNAME: Usuario de Docker (para Docker Hub)
 * - DOCKER_PASSWORD: Password de Docker (almacenado en Jenkins Credentials)
 * - KUBECONFIG: Configuración de Kubernetes (almacenado en Jenkins Credentials)
 * - K8S_NAMESPACE: Namespace de Kubernetes donde desplegar
 * - IMAGE_NAME: Nombre de la imagen Docker (default: devsu-demo-devops-python)
 * - AWS_REGION: Región de AWS (si se usa ECR)
 * 
 * Credentials requeridas en Jenkins:
 * - docker-credentials: Username/Password para Docker Hub o ECR
 * - aws-credentials: AWS Access Key ID y Secret Access Key para acceso a EKS
 */

pipeline {
    agent any
    
    options {
        // Mantener solo los últimos 10 builds
        buildDiscarder(logRotator(numToKeepStr: '10'))
        // Timeout de 30 minutos para todo el pipeline
        timeout(time: 30, unit: 'MINUTES')
        // Timestamps en los logs
        timestamps()
        // AnsiColor para mejor visualización en consola
        ansiColor('xterm')
    }
    
    environment {
        // Variables de configuración
        PROJECT_ROOT = "${WORKSPACE}"
        SOLUTION_DIR = "${WORKSPACE}/solution"
        APP_DIR = "${WORKSPACE}/devsu-demo-devops-python"
        
        // Docker configuration
        DOCKER_REGISTRY = "${env.DOCKER_REGISTRY ?: 'docker.io'}"
        DOCKER_USERNAME = "${env.DOCKER_USERNAME ?: ''}"
        IMAGE_NAME = "${env.IMAGE_NAME ?: 'devsu-demo-devops-python'}"
        IMAGE_TAG = "${env.BUILD_NUMBER ?: 'latest'}"
        
        // Kubernetes configuration
        K8S_NAMESPACE = "${env.K8S_NAMESPACE ?: 'devsu-app'}"
        K8S_MANIFESTS_DIR = "${SOLUTION_DIR}/k8s"
        
        // AWS configuration
        AWS_REGION = "${env.AWS_REGION ?: 'us-east-1'}"
        
        // Python virtual environment
        VENV_PATH = "${WORKSPACE}/venv"
        
        // Coverage threshold (mínimo 70%)
        COVERAGE_THRESHOLD = "${env.COVERAGE_THRESHOLD ?: '70'}"
    }
    
    stages {
        stage('Checkout') {
            steps {
                script {
                    echo "Checking out code from ${env.GIT_BRANCH ?: 'main'}"
                }
                checkout scm
                
                script {
                    echo "Code checked out successfully"
                    sh 'git log -1 --oneline'
                }
            }
        }
        
        stage('Code Build') {
            steps {
                script {
                    echo "🔨 Building application..."
                }
                
                dir("${APP_DIR}") {
                    script {
                        // Verificar que el código Python es válido
                        sh '''
                            python3 -m py_compile manage.py
                            find . -name "*.py" -exec python3 -m py_compile {} \;
                        '''
                        echo "✅ Code build successful - all Python files are valid"
                    }
                }
            }
        }
        
        stage('Setup Environment') {
            steps {
                script {
                    echo "📦 Setting up Python virtual environment..."
                }
                
                sh '''
                    python3 -m venv ${VENV_PATH}
                    source ${VENV_PATH}/bin/activate
                    pip install --upgrade pip setuptools wheel
                    pip install -r ${APP_DIR}/requirements.txt
                    pip install -r ${SOLUTION_DIR}/requirements-dev.txt
                '''
                
                script {
                    echo "✅ Environment setup complete"
                }
            }
        }
        
        stage('Unit Tests') {
            steps {
                script {
                    echo "🧪 Running unit tests..."
                }
                
                dir("${APP_DIR}") {
                    sh '''
                        source ${VENV_PATH}/bin/activate
                        python manage.py test --verbosity=2 --no-input
                    '''
                }
                
                script {
                    echo "✅ Unit tests passed"
                }
            }
        }
        
        stage('Static Code Analysis') {
            parallel {
                stage('Pylint') {
                    steps {
                        script {
                            echo "🔍 Running Pylint analysis..."
                        }
                        
                        dir("${APP_DIR}") {
                            sh '''
                                source ${VENV_PATH}/bin/activate
                                pylint api/ demo/ --output-format=text --reports=yes || true
                            '''
                        }
                    }
                }
                
                stage('Flake8') {
                    steps {
                        script {
                            echo "🔍 Running Flake8 analysis..."
                        }
                        
                        dir("${APP_DIR}") {
                            sh '''
                                source ${VENV_PATH}/bin/activate
                                flake8 api/ demo/ --max-line-length=120 --exclude=migrations,__pycache__ || true
                            '''
                        }
                    }
                }
                
                stage('Bandit Security Scan') {
                    steps {
                        script {
                            echo "🔒 Running Bandit security scan..."
                        }
                        
                        dir("${APP_DIR}") {
                            sh '''
                                source ${VENV_PATH}/bin/activate
                                bandit -r api/ demo/ -f json -o bandit-report.json || true
                                bandit -r api/ demo/ -f txt || true
                            '''
                        }
                    }
                }
            }
            
            post {
                always {
                    script {
                        echo "📊 Static code analysis completed"
                        // Publicar reportes si existen
                        publishHTML([
                            reportDir: "${APP_DIR}",
                            reportFiles: 'bandit-report.json',
                            reportName: 'Bandit Security Report',
                            allowMissing: true
                        ])
                    }
                }
            }
        }
        
        stage('Code Coverage') {
            steps {
                script {
                    echo "📈 Running code coverage analysis..."
                }
                
                dir("${APP_DIR}") {
                    sh '''
                        source ${VENV_PATH}/bin/activate
                        coverage run --source='.' manage.py test --verbosity=2 --no-input
                        coverage report -m
                        coverage xml -o coverage.xml
                        coverage html -d htmlcov
                    '''
                }
                
                script {
                    // Leer el porcentaje de cobertura
                    def coverageReport = readFile("${APP_DIR}/coverage.xml")
                    def matcher = coverageReport =~ /line-rate="([0-9.]+)"/
                    if (matcher.find()) {
                        def coveragePercent = (matcher.group(1).toFloat() * 100).toInteger()
                        echo "📊 Code Coverage: ${coveragePercent}%"
                        
                        if (coveragePercent < Integer.parseInt(COVERAGE_THRESHOLD)) {
                            error("❌ Code coverage (${coveragePercent}%) is below threshold (${COVERAGE_THRESHOLD}%)")
                        }
                    }
                }
            }
            
            post {
                always {
                    // Publicar reporte de cobertura
                    publishCoverage adapters: [
                        coberturaAdapter("${APP_DIR}/coverage.xml")
                    ], sourceFileResolver: sourceFiles('STORE_LAST_BUILD')
                    
                    // Publicar HTML report
                    publishHTML([
                        reportDir: "${APP_DIR}/htmlcov",
                        reportFiles: 'index.html',
                        reportName: 'Coverage Report',
                        allowMissing: true
                    ])
                }
            }
        }
        
        stage('Docker Build') {
            steps {
                script {
                    echo "🐳 Building Docker image..."
                }
                
                script {
                    def imageTag = "${DOCKER_REGISTRY}"
                    if (DOCKER_USERNAME) {
                        imageTag += "/${DOCKER_USERNAME}"
                    }
                    imageTag += "/${IMAGE_NAME}:${IMAGE_TAG}"
                    
                    env.FULL_IMAGE_NAME = imageTag
                    echo "📦 Image will be tagged as: ${env.FULL_IMAGE_NAME}"
                }
                
                dir("${PROJECT_ROOT}") {
                    script {
                        // Build de la imagen
                        sh """
                            docker build \
                                -f ${SOLUTION_DIR}/Dockerfile \
                                -t ${env.FULL_IMAGE_NAME} \
                                --build-arg DEBIAN_FRONTEND=noninteractive \
                                .
                        """
                        
                        echo "✅ Docker image built successfully: ${env.FULL_IMAGE_NAME}"
                    }
                }
            }
        }
        
        stage('Docker Push') {
            when {
                anyOf {
                    branch 'main'
                    branch 'develop'
                    branch 'master'
                }
            }
            
            steps {
                script {
                    echo "📤 Pushing Docker image to registry..."
                }
                
                script {
                    withCredentials([usernamePassword(
                        credentialsId: 'docker-credentials',
                        usernameVariable: 'DOCKER_USER',
                        passwordVariable: 'DOCKER_PASS'
                    )]) {
                        if (DOCKER_REGISTRY.contains('amazonaws.com')) {
                            // AWS ECR
                            echo "🔐 Logging in to AWS ECR..."
                            sh """
                                aws ecr get-login-password --region ${AWS_REGION} | \
                                docker login --username AWS --password-stdin ${DOCKER_REGISTRY}
                            """
                        } else {
                            // Docker Hub u otro registry
                            echo "🔐 Logging in to Docker registry..."
                            sh """
                                echo \${DOCKER_PASS} | docker login ${DOCKER_REGISTRY} -u \${DOCKER_USER} --password-stdin
                            """
                        }
                        
                        // Push de la imagen
                        sh """
                            docker push ${env.FULL_IMAGE_NAME}
                        """
                        
                        echo "✅ Docker image pushed successfully: ${env.FULL_IMAGE_NAME}"
                    }
                }
            }
        }
        
        stage('Vulnerability Scan') {
            steps {
                script {
                    echo "🔒 Running vulnerability scan on Docker image..."
                }
                
                script {
                    // Intentar usar Trivy si está disponible
                    def trivyAvailable = sh(
                        script: 'which trivy || echo "not-found"',
                        returnStdout: true
                    ).trim()
                    
                    if (trivyAvailable != 'not-found') {
                        echo "🔍 Using Trivy for vulnerability scanning..."
                        sh """
                            trivy image --exit-code 0 --severity HIGH,CRITICAL --format table ${env.FULL_IMAGE_NAME} || true
                            trivy image --exit-code 0 --severity HIGH,CRITICAL --format json -o trivy-report.json ${env.FULL_IMAGE_NAME} || true
                        """
                    } else {
                        echo "⚠️  Trivy not available, skipping vulnerability scan"
                        echo "💡 Install Trivy for vulnerability scanning: https://github.com/aquasecurity/trivy"
                    }
                }
            }
            
            post {
                always {
                    script {
                        // Publicar reporte de Trivy si existe
                        if (fileExists("trivy-report.json")) {
                            publishHTML([
                                reportDir: "${WORKSPACE}",
                                reportFiles: 'trivy-report.json',
                                reportName: 'Vulnerability Scan Report',
                                allowMissing: true
                            ])
                        }
                    }
                }
            }
        }
        
        stage('Kubernetes Deployment') {
            when {
                anyOf {
                    branch 'main'
                    branch 'develop'
                    branch 'master'
                }
            }
            
            steps {
                script {
                    echo "Deploying to Kubernetes..."
                }
                
                script {
                    // Determinar ambiente, cluster y manifiestos según el branch
                    def environment = 'dev'
                    def clusterName = 'devsu-dev-eks-cluster'
                    def manifestsPath = "${K8S_MANIFESTS_DIR}/dev"
                    
                    if (env.GIT_BRANCH == 'main' || env.GIT_BRANCH == 'master') {
                        environment = 'prod'
                        clusterName = 'devsu-prod-eks-cluster'
                        manifestsPath = "${K8S_MANIFESTS_DIR}/prod"
                        env.K8S_NAMESPACE = 'devsu-app-prod'
                    } else if (env.GIT_BRANCH.contains('int')) {
                        environment = 'int'
                        clusterName = 'devsu-int-eks-cluster'
                        manifestsPath = "${K8S_MANIFESTS_DIR}/int"
                        env.K8S_NAMESPACE = 'devsu-app-int'
                    } else {
                        // develop o dev
                        env.K8S_NAMESPACE = 'devsu-app-dev'
                    }
                    
                    echo "Environment: ${environment}"
                    echo "EKS Cluster: ${clusterName}"
                    echo "Namespace: ${env.K8S_NAMESPACE}"
                    echo "Manifests: ${manifestsPath}"
                    
                    // Conectar a AWS EKS usando credenciales
                    withCredentials([
                        usernamePassword(
                            credentialsId: 'aws-credentials',
                            usernameVariable: 'AWS_ACCESS_KEY_ID',
                            passwordVariable: 'AWS_SECRET_ACCESS_KEY'
                        )
                    ]) {
                        // Configurar AWS CLI y kubectl para EKS
                        sh """
                            # Configurar AWS CLI
                            export AWS_ACCESS_KEY_ID=\${AWS_ACCESS_KEY_ID}
                            export AWS_SECRET_ACCESS_KEY=\${AWS_SECRET_ACCESS_KEY}
                            export AWS_DEFAULT_REGION=${AWS_REGION}
                            
                            # Verificar credenciales
                            aws sts get-caller-identity
                            
                            # Configurar kubectl para EKS
                            aws eks update-kubeconfig --name ${clusterName} --region ${AWS_REGION}
                            
                            # Verificar conexión
                            kubectl version --client
                            kubectl cluster-info
                            kubectl get nodes
                        """
                        
                        // Desplegar aplicación
                        sh """
                            export AWS_ACCESS_KEY_ID=\${AWS_ACCESS_KEY_ID}
                            export AWS_SECRET_ACCESS_KEY=\${AWS_SECRET_ACCESS_KEY}
                            export AWS_DEFAULT_REGION=${AWS_REGION}
                            
                            # Aplicar namespace
                            if [ -f ${manifestsPath}/namespace.yaml ]; then
                                kubectl apply -f ${manifestsPath}/namespace.yaml
                            elif [ -f ${K8S_MANIFESTS_DIR}/namespace.yaml ]; then
                                kubectl apply -f ${K8S_MANIFESTS_DIR}/namespace.yaml
                            fi
                            
                            # Aplicar ConfigMap
                            if [ -f ${manifestsPath}/configmap.yaml ]; then
                                kubectl apply -f ${manifestsPath}/configmap.yaml
                            elif [ -f ${K8S_MANIFESTS_DIR}/configmap.yaml ]; then
                                kubectl apply -f ${K8S_MANIFESTS_DIR}/configmap.yaml
                            fi
                            
                            # Aplicar Secret
                            if [ -f ${K8S_MANIFESTS_DIR}/secret.yaml ]; then
                                kubectl apply -f ${K8S_MANIFESTS_DIR}/secret.yaml
                            fi
                            
                            # Actualizar imagen en deployment y aplicar
                            if [ -f ${manifestsPath}/deployment.yaml ]; then
                                kubectl apply -f ${manifestsPath}/deployment.yaml
                                kubectl set image deployment/devsu-app devsu-app=${env.FULL_IMAGE_NAME} -n ${env.K8S_NAMESPACE} || true
                            elif [ -f ${K8S_MANIFESTS_DIR}/deployment.yaml ]; then
                                kubectl apply -f ${K8S_MANIFESTS_DIR}/deployment.yaml
                                kubectl set image deployment/devsu-app devsu-app=${env.FULL_IMAGE_NAME} -n ${env.K8S_NAMESPACE} || true
                            fi
                            
                            # Aplicar Service
                            if [ -f ${K8S_MANIFESTS_DIR}/service.yaml ]; then
                                kubectl apply -f ${K8S_MANIFESTS_DIR}/service.yaml
                            fi
                            
                            # Aplicar Ingress
                            if [ -f ${K8S_MANIFESTS_DIR}/ingress.yaml ]; then
                                kubectl apply -f ${K8S_MANIFESTS_DIR}/ingress.yaml
                            fi
                            
                            # Aplicar HPA
                            if [ -f ${manifestsPath}/hpa.yaml ]; then
                                kubectl apply -f ${manifestsPath}/hpa.yaml
                            elif [ -f ${K8S_MANIFESTS_DIR}/hpa.yaml ]; then
                                kubectl apply -f ${K8S_MANIFESTS_DIR}/hpa.yaml
                            fi
                            
                            # Esperar a que el deployment esté listo
                            kubectl rollout status deployment/devsu-app -n ${env.K8S_NAMESPACE} --timeout=5m
                            
                            # Mostrar estado del deployment
                            kubectl get pods -n ${env.K8S_NAMESPACE} -l app=devsu-app
                            kubectl get svc -n ${env.K8S_NAMESPACE}
                        """
                        
                        echo "Kubernetes deployment completed successfully"
                        echo "Cluster: ${clusterName}"
                        echo "Namespace: ${env.K8S_NAMESPACE}"
                        echo "Image: ${env.FULL_IMAGE_NAME}"
                    }
                }
            }
        }
    }
    
    post {
        always {
            script {
                echo "🧹 Cleaning up..."
                // Limpiar imágenes Docker locales para ahorrar espacio
                sh """
                    docker image prune -f || true
                """
            }
        }
        
        success {
            script {
                echo "✅ Pipeline completed successfully!"
                echo "📦 Image: ${env.FULL_IMAGE_NAME ?: 'N/A'}"
                echo "☸️  Namespace: ${env.K8S_NAMESPACE ?: 'N/A'}"
            }
        }
        
        failure {
            script {
                echo "❌ Pipeline failed!"
                // Enviar notificaciones si es necesario
            }
        }
        
        unstable {
            script {
                echo "⚠️  Pipeline completed with warnings"
            }
        }
    }
}
