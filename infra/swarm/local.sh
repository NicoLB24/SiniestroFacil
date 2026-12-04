#!/usr/bin/env bash
# Inicializa un Swarm local de un nodo, construye las imagenes y despliega el stack "sf".
# Uso (Git Bash o Linux, con Docker Desktop iniciado):
#   bash infra/swarm/local.sh            # despliega
#   bash infra/swarm/local.sh --bajar    # elimina el stack (conserva el volumen de MySQL)
set -euo pipefail
cd "$(dirname "$0")"
raiz=../..
aplicaciones=(ms-auth-usuarios ms-polizas ms-denuncias ms-talleres)

if [[ "${1:-}" == "--bajar" ]]; then
  docker stack rm sf
  exit 0
fi

export REGISTRY=local IMAGE_TAG="${IMAGE_TAG:-dev}" AWS_REGION=us-east-1 SQS_QUEUE_URL=""
export ROUTER_CONFIG_TAG MYSQL_CONFIG_TAG
ROUTER_CONFIG_TAG=$(sha256sum nginx.conf | cut -c1-16)
MYSQL_CONFIG_TAG=$(sha256sum mysql-init.sh | cut -c1-16)

# 1. Nodo manager: si Docker no esta en modo Swarm, lo inicializa
if [[ $(docker info --format '{{.Swarm.LocalNodeState}}') == inactive ]]; then
  docker swarm init >/dev/null
  echo "Swarm inicializado. Para unir otro nodo usa: docker swarm join-token worker"
fi
nodo=$(docker info --format '{{.Swarm.NodeID}}')
# MySQL se ubica en el nodo con la etiqueta siniestro_datos=true (ahi queda su volumen)
docker node update --label-add siniestro_datos=true --label-add siniestro_zona=manager "$nodo" >/dev/null

# 2. Imagenes de los microservicios (Dockerfile multi-etapa de cada carpeta)
for servicio in "${aplicaciones[@]}"; do
  echo "Construyendo $servicio..."
  docker build --quiet --tag "$REGISTRY/siniestrofacil-ev3/$servicio:$IMAGE_TAG" "$raiz/$servicio" >/dev/null
done

# 3. Secretos de Swarm: claves de MySQL, JWT y clave de los usuarios de prueba
for secreto in mysql_root db_auth db_polizas db_denuncias db_talleres jwt_secreto; do
  if ! docker secret inspect "$secreto" >/dev/null 2>&1; then
    printf '%s' "$(openssl rand -hex 24)" | docker secret create "$secreto" - >/dev/null
  fi
done
if ! docker secret inspect demo_clave >/dev/null 2>&1; then
  printf '%s' "${DEMO_PASSWORD:-Clave-Local-2026}" | docker secret create demo_clave - >/dev/null
fi

# 4. Despliegue del stack distribuido
docker stack deploy --compose-file docker-compose.yml --compose-file docker-compose.local.yml sf

echo "Esperando que las replicas esten listas (puede tardar 2-3 minutos)..."
for intento in $(seq 1 75); do
  listos=$(docker stack services sf --format '{{.Replicas}}' |
    awk -F/ '($1 + 0) == ($2 + 0) && $2 + 0 > 0 { n++ } END { print n + 0 }')
  [[ "$listos" == 6 ]] && break
  sleep 4
done
docker stack services sf
for servicio in auth polizas denuncias talleres; do
  printf '%-10s ' "$servicio"
  curl -s --retry 10 --retry-delay 3 --retry-all-errors "http://localhost:8080/ready/$servicio" || echo "sin respuesta"
  echo
done
echo "Router del stack: http://localhost:8080"
echo "Clave de los usuarios de prueba: la de DEMO_PASSWORD (por defecto Clave-Local-2026)"
