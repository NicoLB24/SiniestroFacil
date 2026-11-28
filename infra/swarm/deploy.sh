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
docker stack deploy --compose-file docker-compose.yml --with-registry-auth --prune --detach=false sf
docker node ls
docker stack services sf
