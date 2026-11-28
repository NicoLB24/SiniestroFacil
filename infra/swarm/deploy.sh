#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
export AWS_REGION=$1 REGISTRY=$2 IMAGE_TAG=$3 SQS_QUEUE_URL=$4
export ROUTER_CONFIG_TAG MYSQL_CONFIG_TAG
ROUTER_CONFIG_TAG=$(sha256sum nginx.conf | cut -c1-16)
MYSQL_CONFIG_TAG=$(sha256sum mysql-init.sh | cut -c1-16)
for secreto in mysql_root db_auth db_polizas db_denuncias db_talleres jwt_secreto; do
  if ! docker secret inspect "$secreto" >/dev/null 2>&1; then
    printf '%s' "$(openssl rand -hex 24)" | docker secret create "$secreto" - >/dev/null
  fi
done
if ! docker secret inspect demo_clave >/dev/null 2>&1; then
  clave=$(aws ssm get-parameter --region "$AWS_REGION" --name "$5" \
    --with-decryption --query Parameter.Value --output text)
  printf '%s' "$clave" | docker secret create demo_clave - >/dev/null
  unset clave
fi
export DOCKER_CONFIG
DOCKER_CONFIG=$(mktemp -d)
trap 'rm -rf -- "$DOCKER_CONFIG"' EXIT
aws ecr get-login-password --region "$AWS_REGION" | docker login --username AWS --password-stdin "$REGISTRY"
docker stack deploy --compose-file docker-compose.yml --with-registry-auth --prune sf

aplicaciones=(ms-auth-usuarios ms-polizas ms-denuncias ms-talleres)
for intento in $(seq 1 90); do
  servicios_listos=$(docker stack services sf --format '{{.Replicas}}' |
    awk -F/ '($1 + 0) == ($2 + 0) && $2 + 0 > 0 { listos++ } END { print listos + 0 }')
  if [[ "$servicios_listos" == 6 ]]; then
    versiones_listas=0
    for servicio in "${aplicaciones[@]}"; do
      tareas=$(docker service ps --filter desired-state=running \
        --format '{{.Image}} {{.CurrentState}}' "sf_$servicio")
      if awk -v etiqueta=":$IMAGE_TAG" 'index($1, etiqueta) == 0 || $2 != "Running" { fallo = 1 }
        END { exit NR == 0 || fallo }' <<< "$tareas"; then
        versiones_listas=$((versiones_listas + 1))
      fi
    done
    [[ "$versiones_listas" == "${#aplicaciones[@]}" ]] && break
  fi
  sleep 4
done
if [[ "$servicios_listos" != 6 || "${versiones_listas:-0}" != "${#aplicaciones[@]}" ]]; then
  docker stack services sf >&2
  docker stack ps --no-trunc sf >&2
  echo "Swarm no inicio todas las replicas con la version $IMAGE_TAG" >&2
  exit 1
fi
docker node ls
docker stack services sf
