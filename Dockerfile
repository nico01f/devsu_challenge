# Dockerfile para la app Django
# 
# Importante: hay que buildear desde el directorio padre (devsu/)
# Ejemplo: docker build -f solution/Dockerfile -t devsu-demo-devops-python:latest .
#
# Uso multi-stage para que la imagen final sea más chica
# El builder tiene las herramientas de compilación que no necesitamos en runtime
# Stage 1: Build dependencies
FROM python:3.11-slim as builder

# Evitar prompts interactivos durante la instalación
ARG DEBIAN_FRONTEND=noninteractive

# Instalar dependencias del sistema para compilar paquetes Python
# libpq-dev lo dejo por si después cambio a PostgreSQL (por ahora SQLite funciona bien)
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    libpq-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Copiar requirements primero para mejor cache de layers
# Esto hace que rebuilds sean más rápidos si no cambian las dependencias
COPY devsu-demo-devops-python/requirements.txt /app/requirements.txt
RUN pip install --no-cache-dir --user -r requirements.txt

# Stage 2: Imagen de runtime - más liviana, solo lo necesario para correr la app
# Probé con alpine pero daba problemas con algunas dependencias, así que me quedé con slim
FROM python:3.11-slim

# Variables de entorno para Python
# PYTHONUNBUFFERED hace que los logs aparezcan inmediatamente (útil para debug)
# El PYTHONPATH lo agregué después de tener problemas con las dependencias en K8s
ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PATH=/home/appuser/.local/bin:$PATH \
    PYTHONPATH=/home/appuser/.local/lib/python3.11/site-packages:$PYTHONPATH

# Crear usuario no-root por seguridad
# Uso UID 1000 que es estándar, algunos usan otros números pero este funciona bien
RUN groupadd -r appuser && useradd -r -g appuser appuser

# Dependencias de runtime
# libpq5 lo dejo por si cambio a PostgreSQL después, aunque ahora uso SQLite
# Probé sin esto pero algunas dependencias lo necesitan
RUN apt-get update && apt-get install -y --no-install-recommends \
    libpq5 \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Copiar dependencias Python del builder y arreglar ownership
# Tuve que hacer esto porque las dependencias se instalaban como root
COPY --from=builder /root/.local /home/appuser/.local
RUN chown -R appuser:appuser /home/appuser/.local

# Copiar código de la app con ownership correcto
COPY --chown=appuser:appuser devsu-demo-devops-python/ /app/

# Crear directorio para SQLite (se monta como volume en K8s)
# TODO: cambiar a PostgreSQL en producción y usar volumen persistente
RUN mkdir -p /app/data && chown -R appuser:appuser /app

# Cambiar a usuario no-root antes de ejecutar nada
USER appuser

EXPOSE 8000

# Health check usando el endpoint /api/health/ que creé
# El start-period de 40s es para dar tiempo a las migraciones en el primer start
# Probé con menos tiempo pero a veces fallaba
HEALTHCHECK --interval=30s --timeout=10s --start-period=40s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://localhost:8000/api/health/')" || exit 1

# Alternativa que probé (usar curl):
# HEALTHCHECK --interval=30s --timeout=10s --start-period=40s --retries=3 \
#     CMD curl -f http://localhost:8000/api/health/ || exit 1
# Pero requiere instalar curl y el python es más simple

# Ejecutar migraciones primero, luego arrancar gunicorn
# Uso 2 workers como punto de partida - ajustar según carga
# TODO: hacer el número de workers configurable via env var
# El export PATH es necesario porque a veces no se respeta el PATH del ENV
# Tuve problemas con esto en K8s, por eso lo pongo explícito
CMD ["sh", "-c", "export PATH=/home/appuser/.local/bin:$PATH && python manage.py migrate && gunicorn demo.wsgi:application --bind 0.0.0.0:8000 --workers 2 --timeout 120"]

# Alternativa que probé (usar uvicorn para async):
# CMD ["sh", "-c", "python manage.py migrate && uvicorn demo.asgi:application --host 0.0.0.0 --port 8000"]
# Pero gunicorn es más estable para Django sync
